class_name DedicatedServer
extends Node3D
## Headless authoritative dedicated server for Bannerfall online rooms.
##
## Root of `res://scenes/server/dedicated_server.tscn`; child `Bridge` carries
## every RPC (`/root/DedicatedServer/Bridge`). The server is never a player: it
## owns the ENet listener, the [RoomRegistry], one [DuelRoomSimulation] per
## in-match room and all match results. It loads no camera, HUD or input.
##
## Launch: godot --headless --path <project> res://scenes/server/dedicated_server.tscn -- --port=7000 --max-rooms=16 [--reconnect-timeout=60] [--ready-file=/tmp/ready] [--verbose]
##
## Disconnect / reconnect policy (server-authoritative, see [ReconnectPolicy]):
## a transport-level disconnect of an in-match human pauses the room
## simulation, reserves the seat + reconnect token and starts a grace deadline
## on the server clock ([method advance_server_time]). Resuming with the token
## rebinds the seat to the new peer and lifts the pause once nobody is pending;
## deadline expiry converts the seat to AI ([DuelAiController]) and the match
## continues. Explicit `leave_room` during a match still forfeits immediately.

const EXTRA_LOBBY_SLOTS: int = 16
const DEFAULT_PLAYER_NAME: String = "Player"
const PAUSE_BROADCAST_INTERVAL_MS: int = 1000
const DEADLINE_KEY_FORMAT: String = "%s|%d"
const CHAT_NOTICE_RATE_LIMITED: String = "You are sending messages too fast."
const CHAT_NOTICE_UNAVAILABLE: String = "Chat is not available right now."
const CHAT_NOTICE_EMPTY: String = "Message is empty."
const CHAT_NOTICE_NO_TEAM: String = "No allies to message."
const CHAT_NOTICE_INVALID_CHANNEL: String = "Invalid channel."

## When false, `_ready` skips binding ENet so in-process tests can drive the
## server, bridge recorder and simulations without any transport.
var auto_start_network: bool = true

var _config: DedicatedServerConfig = null
var _bridge: DedicatedServerBridge = null
var _registry: RoomRegistry = null
var _peer: ENetMultiplayerPeer = null
var _listening: bool = false
var _simulations: Dictionary = {}   # room_id (String) -> DuelRoomSimulation | SkirmishRoomSimulation
var _peer_names: Dictionary = {}    # peer_id (int) -> sanitized display name
var _aborted: bool = false
var _clock_ms: int = 0
var _clock_accumulator_ms: float = 0.0
var _disconnect_deadlines: Dictionary = {}  # "room|slot" -> deadline record
var _pause_broadcast_ms: Dictionary = {}     # room_id (String) -> last broadcast clock ms


func _ready() -> void:
	_config = DedicatedServerConfig.from_user_args(OS.get_cmdline_user_args())
	_bridge = get_node_or_null(^"Bridge") as DedicatedServerBridge
	if _bridge == null:
		_bridge = DedicatedServerBridge.new()
		_bridge.name = "Bridge"
		add_child(_bridge)
	_registry = RoomRegistry.new(_config.max_rooms, _config.max_players_per_room)
	_connect_bridge_signals()
	if auto_start_network:
		_start_network()


func _exit_tree() -> void:
	stop_server()


func _physics_process(delta: float) -> void:
	if not _listening:
		return
	advance_server_time(delta)
	if _simulations.is_empty():
		return
	for room_id: String in _simulations.keys():
		var simulation: Variant = _simulations.get(room_id)
		if simulation == null or not is_instance_valid(simulation):
			_simulations.erase(room_id)
			continue
		simulation.advance(delta)


## Advances the authoritative server clock by [param delta_seconds] (called
## from `_physics_process`; tests and in-process harnesses drive it directly).
## Expires reconnect deadlines into AI takeover once their grace elapsed and
## re-broadcasts the pause countdown to remaining peers roughly once a second.
func advance_server_time(delta_seconds: float) -> void:
	if not is_finite(delta_seconds) or delta_seconds <= 0.0:
		return
	_clock_accumulator_ms += delta_seconds * 1000.0
	_clock_ms = int(floor(_clock_accumulator_ms))
	if _disconnect_deadlines.is_empty():
		return
	var keys: Array = _disconnect_deadlines.keys()
	keys.sort()
	for key: Variant in keys:
		if not _disconnect_deadlines.has(key):
			continue
		var record: Dictionary = _disconnect_deadlines[key] as Dictionary
		var room_id: String = String(record["room_id"])
		var slot: int = int(record["slot"])
		var left_ms: int = ReconnectPolicy.remaining_ms(int(record["deadline_ms"]), _clock_ms)
		if left_ms <= 0:
			_apply_ai_takeover(room_id, slot)
			continue
		if not _simulations.has(room_id):
			_disconnect_deadlines.erase(key)
			continue
		var last_ms: int = int(_pause_broadcast_ms.get(room_id, -PAUSE_BROADCAST_INTERVAL_MS - 1))
		if _clock_ms - last_ms >= PAUSE_BROADCAST_INTERVAL_MS:
			_broadcast_pause_state(room_id)


# --- Public API ----------------------------------------------------------------

func get_room_registry() -> RoomRegistry:
	return _registry


func get_bridge() -> DedicatedServerBridge:
	return _bridge


func get_config() -> DedicatedServerConfig:
	return _config


func get_server_port() -> int:
	return _config.port if _config != null else 0


func is_listening() -> bool:
	return _listening


## Legacy accessor: returns the duel simulation for [param room_id] (null for
## skirmish rooms or unknown ids). Internal handlers use [_get_room_sim].
func get_simulation(room_id: String) -> DuelRoomSimulation:
	var simulation: Variant = _simulations.get(room_id)
	if simulation is DuelRoomSimulation and is_instance_valid(simulation):
		return simulation as DuelRoomSimulation
	return null


func get_skirmish_simulation(room_id: String) -> SkirmishRoomSimulation:
	var simulation: Variant = _simulations.get(room_id)
	if simulation is SkirmishRoomSimulation and is_instance_valid(simulation):
		return simulation as SkirmishRoomSimulation
	return null


func _get_room_sim(room_id: String) -> Variant:
	var simulation: Variant = _simulations.get(room_id)
	if simulation == null or not is_instance_valid(simulation):
		return null
	return simulation


func _sim_max_slot(simulation: Variant) -> int:
	return MatchRoster.MAX_SLOTS if simulation is SkirmishRoomSimulation else DuelRoomSimulation.SLOT_TWO


func get_simulation_count() -> int:
	return _simulations.size()


## Authoritative server clock in milliseconds (advanced by the fixed tick).
func get_server_time_ms() -> int:
	return _clock_ms


## Number of pending disconnect grace deadlines (tests/diagnostics).
func get_pending_disconnect_count() -> int:
	return _disconnect_deadlines.size()


## True while [param room_id] has at least one disconnected human awaiting
## reconnect or AI takeover.
func is_room_waiting_for_reconnect(room_id: String) -> bool:
	for entry: Variant in _disconnect_deadlines.values():
		if String((entry as Dictionary)["room_id"]) == room_id:
			return true
	return false


## Current pause payload for [param room_id] (empty when nobody is pending).
func build_pause_state(room_id: String) -> Dictionary:
	var disconnected: Array[Dictionary] = []
	for entry: Variant in _disconnect_deadlines.values():
		var record: Dictionary = entry as Dictionary
		if String(record["room_id"]) != room_id:
			continue
		disconnected.append({
			"slot": int(record["slot"]),
			"name": String(record["player_name"]),
			"deadline_ms": int(record["deadline_ms"]),
			"grace_seconds": float(record["grace_seconds"]),
		})
	return ReconnectPolicy.build_pause_state(disconnected, _clock_ms)


## Stops the listener, frees every room simulation and clears transport state.
func stop_server() -> void:
	if _bridge != null and is_instance_valid(_bridge):
		_bridge.reset_transport_state()
	_disconnect_multiplayer_signals()
	for room_id: String in _simulations.keys():
		_free_simulation(room_id)
	_simulations.clear()
	_peer_names.clear()
	_disconnect_deadlines.clear()
	_pause_broadcast_ms.clear()
	_clock_ms = 0
	_clock_accumulator_ms = 0.0
	if _registry != null:
		_registry.reset()
	if _peer != null and is_instance_valid(_peer):
		_peer.close()
		_peer = null
		# Only clear the tree's peer when this server installed it; in-process
		# tests run with auto_start_network=false and must not disturb the
		# SceneTree's default OfflineMultiplayerPeer for later suites.
		if is_inside_tree() and multiplayer.has_multiplayer_peer():
			multiplayer.multiplayer_peer = null
	_listening = false


# --- Network startup -----------------------------------------------------------

func _start_network() -> void:
	var max_clients: int = _config.max_rooms * _config.max_players_per_room + EXTRA_LOBBY_SLOTS
	var peer := ENetMultiplayerPeer.new()
	var error: Error = peer.create_server(_config.port, max_clients)
	if error != OK:
		_listening = false
		printerr("[dedicated] failed to bind port %d (error %d)" % [_config.port, int(error)])
		call_deferred("_abort_startup")
		return
	_peer = peer
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_listening = true
	_write_ready_file()
	if _config.verbose:
		printerr("[dedicated] listening port=%d max_rooms=%d max_clients=%d" % [_config.port, _config.max_rooms, max_clients])


func _abort_startup() -> void:
	if _aborted:
		return
	_aborted = true
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.quit(1)


func _disconnect_multiplayer_signals() -> void:
	if not is_inside_tree():
		return
	if multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.disconnect(_on_peer_connected)
	if multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)


## Atomically publishes `ready port=<p> max_rooms=<n>` after a successful bind.
func _write_ready_file() -> void:
	if _config == null or _config.ready_file.is_empty():
		return
	var path: String = _config.ready_file
	var directory: String = path.get_base_dir()
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(directory)
	var temp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		printerr("[dedicated] could not open ready file '%s' for writing" % temp_path)
		return
	file.store_string("ready port=%d max_rooms=%d\n" % [_config.port, _config.max_rooms])
	file.close()
	var rename_error: Error = DirAccess.rename_absolute(temp_path, path)
	if rename_error != OK:
		printerr("[dedicated] could not publish ready file '%s' (error %d)" % [path, int(rename_error)])


# --- Bridge wiring -------------------------------------------------------------

func _connect_bridge_signals() -> void:
	_bridge.hello_received.connect(_on_hello_received)
	_bridge.room_list_requested.connect(_on_room_list_requested)
	_bridge.create_room_requested.connect(_on_create_room_requested)
	_bridge.join_room_requested.connect(_on_join_room_requested)
	_bridge.leave_room_requested.connect(_on_leave_room_requested)
	_bridge.ready_requested.connect(_on_ready_requested)
	_bridge.move_requested.connect(_on_move_requested)
	_bridge.stop_requested.connect(_on_stop_requested)
	_bridge.attack_requested.connect(_on_attack_requested)
	_bridge.resume_session_requested.connect(_on_resume_session_requested)
	_bridge.chat_requested.connect(_on_chat_requested)
	_bridge.chat_history_requested.connect(_on_chat_history_requested)
	_bridge.room_settings_requested.connect(_on_room_settings_requested)
	_bridge.skirmish_command_requested.connect(_on_skirmish_command_requested)
	_bridge.skirmish_ack_requested.connect(_on_skirmish_ack_requested)
	_bridge.skirmish_resync_requested.connect(_on_skirmish_resync_requested)
	_bridge.request_rejected.connect(_on_bridge_request_rejected)


func _on_peer_connected(peer_id: int) -> void:
	if peer_id <= 0 or peer_id == DedicatedServerBridge.SERVER_PEER_ID:
		return
	_bridge.register_peer(peer_id)
	if _config.verbose:
		printerr("[dedicated] peer connected id=%d" % peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if _bridge.is_peer_known(peer_id):
		if _is_peer_in_match(peer_id):
			_handle_match_disconnect(peer_id)
		else:
			_handle_leave(peer_id)
		_bridge.unregister_peer(peer_id)
	if not _has_pending_disconnect_for_name(peer_id):
		_peer_names.erase(peer_id)
	_broadcast_room_list()
	if _config.verbose:
		printerr("[dedicated] peer disconnected id=%d" % peer_id)


## Reserves the disconnected in-match human's seat and pauses the simulation
## until they reconnect or the grace window expires into AI takeover.
func _handle_match_disconnect(peer_id: int) -> Dictionary:
	var result: Dictionary = _registry.mark_disconnected(peer_id)
	if not bool(result.get("ok", false)):
		return _handle_leave(peer_id)
	var room_id: String = String(result["room_id"])
	var slot: int = int(result["slot"])
	var player: Dictionary = result.get("player", {}) as Dictionary
	var player_name: String = String(player.get("name", _name_for_peer(peer_id)))
	var simulation: Variant = _get_room_sim(room_id)
	if simulation != null:
		simulation.set_paused(true)
	var grace: float = ReconnectPolicy.sanitize_grace_seconds(_config.reconnect_grace_seconds if _config != null else ReconnectPolicy.DEFAULT_GRACE_SECONDS)
	var record: Dictionary = {
		"room_id": room_id, "slot": slot, "old_peer_id": peer_id,
		"player_name": player_name,
		"deadline_ms": ReconnectPolicy.deadline_ms(_clock_ms, grace),
		"grace_seconds": grace,
	}
	_disconnect_deadlines[_deadline_key(room_id, slot)] = record
	_broadcast_room_updated_to_room(room_id)
	_broadcast_pause_state(room_id)
	_broadcast_system_chat(room_id, "%s lost connection \u2014 game paused." % player_name)
	_broadcast_room_list()
	if _config != null and _config.verbose:
		printerr("[dedicated] match paused room=%s slot=%d peer=%d grace=%.1fs" % [room_id, slot, peer_id, grace])
	return result


## Applies AI takeover for an expired disconnect deadline (or directly in
## tests): registry seat -> AI, simulation AI controller enabled, announcement
## broadcast; unpauses when nobody else is pending or frees an all-AI room.
func _apply_ai_takeover(room_id: String, slot: int) -> Dictionary:
	var key: String = _deadline_key(room_id, slot)
	var record: Dictionary = _disconnect_deadlines.get(key, {}) as Dictionary
	_disconnect_deadlines.erase(key)
	var old_peer_id: int = int(record.get("old_peer_id", 0))
	var registry_result: Dictionary = _registry.apply_ai_takeover(old_peer_id)
	if old_peer_id > 0:
		_peer_names.erase(old_peer_id)
	if not bool(registry_result.get("ok", false)):
		# Seat no longer exists (left/finished): drop any stale state.
		_pause_broadcast_ms.erase(room_id)
		return registry_result
	var ai_name: String = String(registry_result.get("name", ""))
	var simulation: Variant = _get_room_sim(room_id)
	if simulation != null:
		simulation.enable_ai_for_slot(slot)
	var connected: Array = registry_result.get("connected_human_peers", []) as Array
	for peer_id: Variant in connected:
		_bridge.send_player_replaced_by_ai(int(peer_id), slot, ai_name)
	if not connected.is_empty():
		var takeover_base: String = ai_name
		if ReconnectPolicy.is_ai_name(takeover_base):
			takeover_base = takeover_base.substr(ReconnectPolicy.AI_NAME_PREFIX.length()).strip_edges()
		_broadcast_system_chat(room_id, "AI now controls %s's forces." % takeover_base)
	_broadcast_room_updated_to_room(room_id)
	if connected.is_empty():
		# Nobody left to play against the AI: drop the room and free the sim.
		_clear_room_deadlines(room_id)
		_pause_broadcast_ms.erase(room_id)
		_registry.close_room(room_id)
		_free_simulation(room_id)
		_broadcast_room_list()
		if _config != null and _config.verbose:
			printerr("[dedicated] room closed (all seats AI) room=%s slot=%d" % [room_id, slot])
		return registry_result
	if is_room_waiting_for_reconnect(room_id):
		_broadcast_pause_state(room_id)
	else:
		var room_state: Dictionary = _registry.get_room_state(room_id)
		var resumed_snapshot: Dictionary = {}
		if simulation != null and not simulation.is_finished():
			simulation.set_paused(false)
			resumed_snapshot = simulation.capture_snapshot()
			for peer_id: Variant in connected:
				_bridge.send_match_resumed(int(peer_id), room_state)
			_broadcast_snapshot_to_connected(room_id, simulation, resumed_snapshot)
		_pause_broadcast_ms.erase(room_id)
	_broadcast_room_list()
	if _config != null and _config.verbose:
		printerr("[dedicated] ai takeover room=%s slot=%d name=%s" % [room_id, slot, ai_name])
	return registry_result


## Handles `resume_session_requested(new_peer_id, token, display_name)`.
func _on_resume_session_requested(new_peer_id: int, token: String, display_name: String) -> void:
	if new_peer_id <= 0 or not _bridge.is_peer_known(new_peer_id):
		return
	var result: Dictionary = _registry.resume_session(token, new_peer_id, display_name)
	if not bool(result.get("ok", false)):
		var code: StringName = result.get("error", &"invalid_token") as StringName
		_bridge.send_resume_session_result(
			new_peer_id, false, {}, 0, {}, code,
			ReconnectPolicy.resume_error_message(code)
		)
		return
	var room_id: String = String(result["room_id"])
	var slot: int = int(result["slot"])
	var room_state: Dictionary = result["room_state"] as Dictionary
	var resumed_name: String = DEFAULT_PLAYER_NAME
	for entry: Variant in room_state.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player.get("slot", 0)) == slot:
			resumed_name = String(player.get("name", DEFAULT_PLAYER_NAME))
			_peer_names[new_peer_id] = resumed_name
			break
	var old_peer_id: int = int(result.get("old_peer_id", 0))
	if old_peer_id > 0 and old_peer_id != new_peer_id:
		_peer_names.erase(old_peer_id)
	_disconnect_deadlines.erase(_deadline_key(room_id, slot))
	var simulation: Variant = _get_room_sim(room_id)
	var snapshot: Dictionary = {}
	if simulation != null:
		simulation.rebind_slot_peer(slot, new_peer_id)
		if not simulation.is_finished():
			snapshot = (
				simulation.capture_snapshot_for_slot(slot)
				if simulation is SkirmishRoomSimulation else simulation.capture_snapshot()
			)
	_bridge.send_resume_session_result(new_peer_id, true, room_state, slot, snapshot, &"", "")
	if is_room_waiting_for_reconnect(room_id):
		_broadcast_pause_state(room_id)
	elif simulation != null and not simulation.is_finished():
		simulation.set_paused(false)
		_pause_broadcast_ms.erase(room_id)
		_broadcast_match_resumed(room_id, room_state)
		_broadcast_snapshot_to_connected(room_id, simulation, snapshot)
	_broadcast_system_chat(room_id, "%s reconnected." % resumed_name)
	_send_chat_history(room_id, new_peer_id)
	_broadcast_room_updated_to_room(room_id)
	if _config != null and _config.verbose:
		printerr("[dedicated] session resumed room=%s slot=%d new_peer=%d" % [room_id, slot, new_peer_id])


func _on_hello_received(peer_id: int, display_name: String) -> void:
	_peer_names[peer_id] = display_name
	_bridge.send_lobby_welcome(peer_id, _registry.get_room_summaries(), _config.server_name)


func _on_room_list_requested(peer_id: int) -> void:
	_bridge.send_lobby_rooms(peer_id, _registry.get_room_summaries())


func _on_create_room_requested(peer_id: int, room_name: String) -> void:
	var result: Dictionary = _registry.create_room(peer_id, _name_for_peer(peer_id), room_name)
	if not bool(result.get("ok", false)):
		_send_registry_error(peer_id, result.get("error", &""))
		return
	_bridge.send_room_joined(peer_id, result["room"] as Dictionary, int(result.get("assigned_slot", 1)))
	_bridge.send_session_token(peer_id, String(result.get("reconnect_token", "")))
	var created_room_id: String = String((result["room"] as Dictionary).get("room_id", ""))
	_broadcast_system_chat(created_room_id, "%s joined the room." % _name_for_peer(peer_id))
	_send_chat_history(created_room_id, peer_id)
	_broadcast_room_list()


func _on_join_room_requested(peer_id: int, room_id: String) -> void:
	var result: Dictionary = _registry.join_room(peer_id, _name_for_peer(peer_id), room_id)
	if not bool(result.get("ok", false)):
		_send_registry_error(peer_id, result.get("error", &""))
		_broadcast_room_list()
		return
	var room: Dictionary = result["room"] as Dictionary
	_bridge.send_room_joined(peer_id, room, int(result.get("assigned_slot", 0)))
	_bridge.send_session_token(peer_id, String(result.get("reconnect_token", "")))
	for other: Variant in result.get("peer_ids", []) as Array:
		var other_peer: int = int(other)
		if other_peer != peer_id:
			_bridge.send_room_updated(other_peer, room)
	var joined_room_id: String = String(room.get("room_id", ""))
	_broadcast_system_chat(joined_room_id, "%s joined the room." % _name_for_peer(peer_id))
	_send_chat_history(joined_room_id, peer_id)
	_broadcast_room_list()


func _on_leave_room_requested(peer_id: int) -> void:
	var result: Dictionary = _handle_leave(peer_id)
	if bool(result.get("ok", false)):
		_bridge.send_room_left(peer_id, &"left")
	else:
		_send_registry_error(peer_id, &"not_in_room")
	_broadcast_room_list()


func _on_ready_requested(peer_id: int, ready: bool) -> void:
	var result: Dictionary = _registry.set_ready(peer_id, ready)
	if not bool(result.get("ok", false)):
		_send_registry_error(peer_id, result.get("error", &""))
		return
	var room: Dictionary = result["room"] as Dictionary
	_broadcast_room_updated_to_room(String(room.get("room_id", "")))
	if bool(result.get("should_start", false)):
		_start_room(String(room.get("room_id", "")), result.get("slots", {}) as Dictionary, room)


func _on_move_requested(peer_id: int, destination: Vector3) -> void:
	var routing: Dictionary = _route_match_intent(peer_id)
	if routing.is_empty():
		return
	var simulation: DuelRoomSimulation = routing["sim"] as DuelRoomSimulation
	var accepted: bool = simulation.apply_move(int(routing["slot"]), destination)
	if _config.verbose:
		printerr("[dedicated] move peer=%d slot=%d to=(%.2f, %.2f, %.2f) accepted=%s" % [
			peer_id, int(routing["slot"]), destination.x, destination.y, destination.z, str(accepted),
		])


func _on_stop_requested(peer_id: int) -> void:
	var routing: Dictionary = _route_match_intent(peer_id)
	if routing.is_empty():
		return
	var simulation: DuelRoomSimulation = routing["sim"] as DuelRoomSimulation
	simulation.apply_stop(int(routing["slot"]))


func _on_attack_requested(peer_id: int, target_slot: int) -> void:
	var routing: Dictionary = _route_match_intent(peer_id)
	if routing.is_empty():
		return
	var simulation: DuelRoomSimulation = routing["sim"] as DuelRoomSimulation
	simulation.apply_attack(int(routing["slot"]), target_slot)


func _on_bridge_request_rejected(sender: int, reason: StringName) -> void:
	if sender <= 0 or not _bridge.is_peer_known(sender):
		return
	if reason == DedicatedServerBridge.REASON_RATE_LIMITED:
		if _is_peer_in_match(sender):
			_bridge.send_room_feedback(sender, DuelRoomSimulation.TOO_MANY_COMMANDS_FEEDBACK, true)
		else:
			_bridge.send_lobby_error(sender, &"rate_limited", "Too many requests - slow down.")
	elif reason == DedicatedServerBridge.REASON_INVALID_PAYLOAD:
		if _is_peer_in_match(sender):
			_bridge.send_room_feedback(sender, DuelRoomSimulation.INVALID_COMMAND_FEEDBACK, true)
		else:
			_bridge.send_lobby_error(sender, &"invalid_payload", "Invalid request.")


# --- Room lifecycle internals --------------------------------------------------

func _handle_leave(peer_id: int) -> Dictionary:
	var pre_room_id: String = _registry.get_room_id_for_peer(peer_id)
	var leaver_name: String = _peer_name_in_room(pre_room_id, peer_id)
	var result: Dictionary = _registry.leave_room(peer_id)
	if not bool(result.get("ok", false)):
		return result
	var room_id: String = String(result.get("room_id", ""))
	var closed: bool = bool(result.get("closed", false))
	var remaining: Array = result.get("remaining_peers", []) as Array
	var forfeit_result_text: String = ""
	var simulation: Variant = _get_room_sim(room_id)
	if closed or simulation != null:
		# Explicit leave cancels any pending reconnect deadline for the room.
		_clear_room_deadlines(room_id)
		_pause_broadcast_ms.erase(room_id)
		var final_snapshot: Dictionary = {}
		var forfeit_peer: int = int(result.get("forfeit_winner_peer_id", 0))
		var forfeit_slot: int = int(result.get("forfeit_winner_slot", 0))
		if simulation != null and not simulation.is_finished():
			final_snapshot = (
				(simulation as SkirmishRoomSimulation).capture_snapshot_for_slot(forfeit_slot)
				if simulation is SkirmishRoomSimulation else simulation.capture_snapshot()
			)
		if not closed and forfeit_peer > 0 and forfeit_slot > 0:
			# Explicit leave mid-match is a forfeit: announce the result in chat
			# like any other match end before the leave line.
			forfeit_result_text = _match_result_chat_text(room_id, forfeit_slot)
		_free_simulation(room_id)
		if closed:
			_registry.close_room(room_id)
		if forfeit_peer > 0 and not final_snapshot.is_empty():
			_bridge.send_room_match_ended(forfeit_peer, forfeit_slot, final_snapshot)
	if not closed:
		var room: Dictionary = result.get("room", {}) as Dictionary
		for remaining_peer: Variant in remaining:
			_bridge.send_room_updated(int(remaining_peer), room)
		if not forfeit_result_text.is_empty():
			_broadcast_system_chat(room_id, forfeit_result_text)
		_broadcast_system_chat(room_id, "%s left the room." % leaver_name)
	return result


func _start_room(room_id: String, slots: Dictionary, room_state: Dictionary) -> void:
	if _get_room_sim(room_id) != null:
		return
	# A fresh match never inherits stale pause/deadline bookkeeping.
	_clear_room_deadlines(room_id)
	_pause_broadcast_ms.erase(room_id)
	var slot_peers: Dictionary = {}
	var uses_skirmish: bool = _registry.room_uses_skirmish(room_id)
	var max_slot: int = MatchRoster.MAX_SLOTS if uses_skirmish else DuelRoomSimulation.SLOT_TWO
	for raw_peer: Variant in slots.keys():
		var peer_id: int = int(raw_peer)
		var slot: int = int(slots[raw_peer])
		if peer_id > 0 and slot >= 1 and slot <= max_slot:
			slot_peers[slot] = peer_id
	if uses_skirmish:
		var roster: MatchRoster = _registry.get_roster(room_id)
		var skirmish := SkirmishRoomSimulation.new()
		skirmish.name = "RoomSim_%s" % room_id.replace("-", "_")
		add_child(skirmish)
		_simulations[room_id] = skirmish
		skirmish.configure(
			room_id, slot_peers, roster, _on_simulation_snapshot,
			_on_simulation_event, _on_simulation_finished, _on_simulation_feedback,
			_registry.get_match_options(room_id)
		)
	else:
		var simulation := DuelRoomSimulation.new()
		simulation.name = "RoomSim_%s" % room_id.replace("-", "_")
		add_child(simulation)
		_simulations[room_id] = simulation
		simulation.configure(room_id, slot_peers, _on_simulation_snapshot, _on_simulation_finished, _on_simulation_feedback)
	var connected: Array[int] = _registry.get_connected_peers(room_id)
	for peer_id: int in connected:
		_bridge.send_room_match_starting(peer_id, room_state)
	for peer_id: int in connected:
		_bridge.send_room_started(peer_id, _registry.get_slot_for_peer(peer_id), room_state)
	_broadcast_system_chat(room_id, "Match started.")
	_broadcast_chat_history_to_room(room_id)
	_broadcast_room_list()
	if _config.verbose:
		printerr("[dedicated] match started room=%s slots=%s" % [room_id, str(slot_peers)])


func _on_simulation_snapshot(room_id: String, snapshot: Dictionary) -> void:
	var simulation: Variant = _get_room_sim(room_id)
	if simulation == null:
		return
	# Paused or AI-taken slots receive nothing: remaining humans keep streaming
	# while another seat is AI, and everyone waits silently while paused.
	if simulation.is_paused():
		return
	var skirmish: SkirmishRoomSimulation = get_skirmish_simulation(room_id)
	for slot: int in range(1, _sim_max_slot(simulation) + 1):
		if simulation.is_ai_slot(slot):
			continue
		var peer_id: int = simulation.get_peer_for_slot(slot)
		if peer_id <= 0:
			continue
		if skirmish != null:
			# Per-viewer fog-filtered compact envelopes (1..N chunks per tick).
			for envelope: Variant in snapshot.get(slot, []) as Array:
				if envelope is Dictionary:
					_bridge.send_room_snapshot(peer_id, room_id, envelope as Dictionary)
		else:
			_bridge.send_room_snapshot(peer_id, room_id, snapshot)


func _on_simulation_event(room_id: String, events: Variant) -> void:
	var simulation: Variant = _get_room_sim(room_id)
	if simulation == null or simulation.is_paused():
		return
	var skirmish: SkirmishRoomSimulation = get_skirmish_simulation(room_id)
	var batches_by_slot: Dictionary = (events as Dictionary) if events is Dictionary else {}
	for slot: int in range(1, _sim_max_slot(simulation) + 1):
		if simulation.is_ai_slot(slot):
			continue
		var peer_id: int = simulation.get_peer_for_slot(slot)
		if peer_id <= 0:
			continue
		if skirmish != null:
			# Per-viewer filtered event batches (≤ MAX_EVENTS_PER_PACKET each).
			for batch: Variant in batches_by_slot.get(slot, []) as Array:
				if batch is Array and not (batch as Array).is_empty():
					_bridge.send_room_events(peer_id, batch as Array)
		elif events is Array and not (events as Array).is_empty():
			_bridge.send_room_events(peer_id, events as Array)


func _on_simulation_feedback(peer_id: int, message: String, is_error: bool) -> void:
	_bridge.send_room_feedback(peer_id, message, is_error)


func _on_room_settings_requested(peer_id: int, settings: Dictionary) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	var result: Dictionary = _registry.apply_room_settings(peer_id, settings)
	if not bool(result.get("ok", false)):
		_send_registry_error(peer_id, result.get("error", &""))
		return
	var room_id: String = _registry.get_room_id_for_peer(peer_id)
	var room: Dictionary = result.get("room", {}) as Dictionary
	for other: int in _registry.get_connected_peers(room_id):
		_bridge.send_room_updated(other, room)
	_broadcast_system_chat(room_id, "Room settings updated.")
	_broadcast_room_list()
	if _config != null and _config.verbose:
		printerr("[dedicated] room settings updated room=%s" % room_id)


func _on_skirmish_command_requested(peer_id: int, request: Dictionary) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	var room_id: String = _registry.get_room_id_for_peer(peer_id)
	if room_id.is_empty():
		_bridge.send_lobby_error(peer_id, &"not_in_room", "Join a room first.")
		return
	var room: Dictionary = _registry.get_room_state(room_id)
	if (room.get("state", &"") as StringName) != RoomRegistry.STATE_IN_MATCH:
		_bridge.send_room_feedback(peer_id, "Match is not running.", true)
		return
	var simulation: SkirmishRoomSimulation = get_skirmish_simulation(room_id)
	if simulation == null:
		_bridge.send_room_feedback(peer_id, DuelRoomSimulation.INVALID_COMMAND_FEEDBACK, true)
		return
	var slot: int = simulation.get_slot_for_peer(peer_id)
	if slot == 0:
		_bridge.send_room_feedback(peer_id, DuelRoomSimulation.INVALID_COMMAND_FEEDBACK, true)
		return
	simulation.handle_command(slot, request)


func _on_skirmish_ack_requested(peer_id: int, room_id: String, seq: int) -> void:
	var simulation: SkirmishRoomSimulation = get_skirmish_simulation(room_id)
	if peer_id <= 0 or simulation == null or _registry.get_room_id_for_peer(peer_id) != room_id:
		return
	var slot: int = simulation.get_slot_for_peer(peer_id)
	if slot > 0:
		simulation.handle_ack(slot, seq)


func _on_skirmish_resync_requested(peer_id: int, room_id: String) -> void:
	var simulation: SkirmishRoomSimulation = get_skirmish_simulation(room_id)
	if peer_id <= 0 or simulation == null or _registry.get_room_id_for_peer(peer_id) != room_id:
		return
	var slot: int = simulation.get_slot_for_peer(peer_id)
	if slot > 0:
		simulation.handle_resync(slot)


func _on_simulation_finished(room_id: String, winner_slot: int, final_snapshot: Dictionary) -> void:
	var simulation: Variant = _get_room_sim(room_id)
	if simulation == null:
		return
	_simulations.erase(room_id)
	_clear_room_deadlines(room_id)
	_pause_broadcast_ms.erase(room_id)
	var result_text: String = _match_result_chat_text(room_id, winner_slot)
	_registry.finish_match(room_id, winner_slot)
	# AI-taken seats were just released by finish_match; send the result to the
	# connected human peers that remain seated (AI slots get no RPC).
	for peer_id: int in _registry.get_connected_peers(room_id):
		var peer_final: Dictionary = final_snapshot
		if simulation is SkirmishRoomSimulation:
			var viewer_slot: int = (simulation as SkirmishRoomSimulation).get_slot_for_peer(peer_id)
			if viewer_slot > 0:
				peer_final = (simulation as SkirmishRoomSimulation).capture_snapshot_for_slot(viewer_slot)
		_bridge.send_room_match_ended(peer_id, winner_slot, peer_final)
	if not result_text.is_empty() and _registry.has_room(room_id):
		_broadcast_system_chat(room_id, result_text)
	_broadcast_room_list()
	simulation.shutdown()
	if _config.verbose:
		printerr("[dedicated] match finished room=%s winner_slot=%d" % [room_id, winner_slot])


# --- Chat relay (server-authoritative) -----------------------------------------

func _on_chat_requested(peer_id: int, channel: StringName, text: String) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	var room_id: String = _registry.get_room_id_for_peer(peer_id)
	if room_id.is_empty():
		_bridge.send_chat_notice(peer_id, &"unavailable", CHAT_NOTICE_UNAVAILABLE)
		return
	# Every request counts against the per-peer throttle, including invalid ones.
	if not _bridge.get_chat_rate_limiter().try_consume(peer_id, _clock_ms):
		_bridge.send_chat_notice(peer_id, &"rate_limited", CHAT_NOTICE_RATE_LIMITED)
		return
	var result: Dictionary = _registry.add_chat_message(room_id, peer_id, channel, text, _clock_ms)
	if not bool(result.get("ok", false)):
		var error_code: StringName = result.get("error", &"") as StringName
		_send_chat_error_notice(peer_id, error_code)
		return
	_deliver_chat_result(result)


func _on_chat_history_requested(peer_id: int) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	var room_id: String = _registry.get_room_id_for_peer(peer_id)
	if room_id.is_empty():
		return
	_send_chat_history(room_id, peer_id)


func _send_chat_error_notice(peer_id: int, error_code: StringName) -> void:
	match error_code:
		ChatPolicy.ERROR_EMPTY:
			_bridge.send_chat_notice(peer_id, &"empty", CHAT_NOTICE_EMPTY)
		ChatPolicy.ERROR_NO_TEAM:
			_bridge.send_chat_notice(peer_id, &"no_team", CHAT_NOTICE_NO_TEAM)
		ChatPolicy.ERROR_INVALID_CHANNEL:
			_bridge.send_chat_notice(peer_id, &"invalid_channel", CHAT_NOTICE_INVALID_CHANNEL)
		_:
			_bridge.send_chat_notice(peer_id, &"unavailable", CHAT_NOTICE_UNAVAILABLE)


## Sends one stored entry to the connected peers the registry addressed.
func _deliver_chat_result(result: Dictionary) -> void:
	var entry: Dictionary = result.get("entry", {}) as Dictionary
	if entry.is_empty():
		return
	for peer_id: Variant in result.get("recipient_peers", []) as Array:
		_bridge.send_chat_entry(int(peer_id), entry)


## Stores a server-authored system line and delivers it to its recipients.
func _broadcast_system_chat(room_id: String, text: String, team_id: int = 0) -> Dictionary:
	var result: Dictionary = _registry.add_system_message(room_id, text, team_id, _clock_ms)
	if bool(result.get("ok", false)):
		_deliver_chat_result(result)
	return result


func _send_chat_history(room_id: String, peer_id: int) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	_bridge.send_chat_history(peer_id, _registry.get_chat_history_for(peer_id, room_id))


func _broadcast_chat_history_to_room(room_id: String) -> void:
	for peer_id: int in _registry.get_connected_peers(room_id):
		_send_chat_history(room_id, peer_id)


## Post-match system line: duel winner name, team result for roster rooms or a
## draw. Evaluated before finish_match (which releases AI seats).
func _match_result_chat_text(room_id: String, winner_slot: int) -> String:
	var team_room: bool = _registry.is_team_room(room_id)
	if winner_slot <= 0:
		return "The match ended in a draw." if team_room else "The duel ended in a draw."
	if team_room:
		return "Team %d wins the match." % _registry.get_slot_team_id(room_id, winner_slot)
	var winner_name: String = ""
	var room: Dictionary = _registry.get_room_state(room_id)
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player.get("slot", 0)) == winner_slot:
			winner_name = String(player.get("name", ""))
			break
	if ReconnectPolicy.is_ai_name(winner_name):
		var base_name: String = winner_name.substr(ReconnectPolicy.AI_NAME_PREFIX.length()).strip_edges()
		return "AI (%s) wins the duel." % base_name
	if winner_name.is_empty():
		winner_name = "Player"
	return "%s wins the duel." % winner_name


func _peer_name_in_room(room_id: String, peer_id: int) -> String:
	if not room_id.is_empty():
		var room: Dictionary = _registry.get_room_state(room_id)
		for entry: Variant in room.get("players", []) as Array:
			var player: Dictionary = entry as Dictionary
			if int(player.get("peer_id", 0)) == peer_id:
				return String(player.get("name", _name_for_peer(peer_id)))
	return _name_for_peer(peer_id)


func _route_match_intent(peer_id: int) -> Dictionary:
	var room_id: String = _registry.get_room_id_for_peer(peer_id)
	if room_id.is_empty():
		_bridge.send_lobby_error(peer_id, &"not_in_room", "Join a room first.")
		return {}
	var room: Dictionary = _registry.get_room_state(room_id)
	if (room.get("state", &"") as StringName) != RoomRegistry.STATE_IN_MATCH:
		_bridge.send_room_feedback(peer_id, "Match is not running.", true)
		return {}
	var simulation: DuelRoomSimulation = get_simulation(room_id)
	if simulation == null:
		if get_skirmish_simulation(room_id) != null:
			_bridge.send_room_feedback(peer_id, DuelRoomSimulation.INVALID_COMMAND_FEEDBACK, true)
		return {}
	var slot: int = simulation.get_slot_for_peer(peer_id)
	if slot == 0:
		return {}
	return {"sim": simulation, "slot": slot}


func _is_peer_in_match(peer_id: int) -> bool:
	var room_id: String = _registry.get_room_id_for_peer(peer_id)
	if room_id.is_empty():
		return false
	var room: Dictionary = _registry.get_room_state(room_id)
	return (room.get("state", &"") as StringName) == RoomRegistry.STATE_IN_MATCH


func _broadcast_room_list() -> void:
	if _bridge == null or not _listening or not is_inside_tree():
		return
	var summaries: Array[Dictionary] = _registry.get_room_summaries()
	for peer_id: int in multiplayer.get_peers():
		if _bridge.is_peer_known(peer_id):
			_bridge.send_lobby_rooms(peer_id, summaries)


func _free_simulation(room_id: String) -> void:
	var simulation: Variant = _simulations.get(room_id)
	_simulations.erase(room_id)
	if simulation != null and is_instance_valid(simulation):
		simulation.shutdown()


func _deadline_key(room_id: String, slot: int) -> String:
	return DEADLINE_KEY_FORMAT % [room_id, slot]


func _clear_room_deadlines(room_id: String) -> void:
	for key: Variant in _disconnect_deadlines.keys():
		if String((_disconnect_deadlines[key] as Dictionary)["room_id"]) == room_id:
			_disconnect_deadlines.erase(key)


## True while [param peer_id] is the old peer of a still-pending disconnected
## seat (its name mapping is kept until resume or takeover).
func _has_pending_disconnect_for_name(peer_id: int) -> bool:
	for entry: Variant in _disconnect_deadlines.values():
		if int((entry as Dictionary)["old_peer_id"]) == peer_id:
			return true
	return false


func _broadcast_room_updated_to_room(room_id: String) -> void:
	var room_state: Dictionary = _registry.get_room_state(room_id)
	if room_state.is_empty():
		return
	for peer_id: int in _registry.get_connected_peers(room_id):
		_bridge.send_room_updated(peer_id, room_state)


func _broadcast_pause_state(room_id: String) -> void:
	var pause_state: Dictionary = build_pause_state(room_id)
	if not bool(pause_state.get("paused", false)):
		return
	for peer_id: int in _registry.get_connected_peers(room_id):
		_bridge.send_match_paused(peer_id, pause_state)
	_pause_broadcast_ms[room_id] = _clock_ms


func _broadcast_match_resumed(room_id: String, room_state: Dictionary) -> void:
	for peer_id: int in _registry.get_connected_peers(room_id):
		_bridge.send_match_resumed(peer_id, room_state)


func _broadcast_snapshot_to_connected(room_id: String, simulation: Variant, snapshot: Dictionary) -> void:
	if simulation == null or snapshot.is_empty():
		return
	if simulation is SkirmishRoomSimulation:
		# Skirmish viewers keep their own fog-filtered streams: on resume/AI
		# takeover force a keyframe for everyone instead of broadcasting one
		# unfiltered legacy snapshot.
		(simulation as SkirmishRoomSimulation).request_keyframe_all()
		return
	for slot: int in range(1, _sim_max_slot(simulation) + 1):
		if simulation.is_ai_slot(slot):
			continue
		var peer_id: int = simulation.get_peer_for_slot(slot)
		if peer_id > 0:
			_bridge.send_room_snapshot(peer_id, room_id, snapshot)


func _name_for_peer(peer_id: int) -> String:
	return String(_peer_names.get(peer_id, DEFAULT_PLAYER_NAME))


func _send_registry_error(peer_id: int, error_value: Variant) -> void:
	var code: StringName = error_value if error_value is StringName else StringName(str(error_value))
	_bridge.send_lobby_error(peer_id, code, RoomRosterSupport.registry_error_message(code))
