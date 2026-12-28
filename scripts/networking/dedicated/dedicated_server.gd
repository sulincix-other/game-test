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
const ACK_REQUESTS_PER_SECOND: int = 60
const DEFAULT_PLAYER_NAME: String = "Player"
const PAUSE_BROADCAST_INTERVAL_MS: int = 1000
const DEADLINE_KEY_FORMAT: String = "%s|%d"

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
var _ack_limiter: CommandRateLimiter = CommandRateLimiter.new(ACK_REQUESTS_PER_SECOND, 1.0)
var _ops: DedicatedServerOps = null
var _log: DedicatedServerLog = null
var _kick_cooldowns: Dictionary = {}        # kicked peer_id -> expiry clock ms


func _ready() -> void:
	_config = DedicatedServerConfig.from_user_args(OS.get_cmdline_user_args())
	_ops = DedicatedServerOps.new()
	_log = DedicatedServerLog.new()
	_log.configure(_config.log_file, _config.log_max_bytes, _config.log_max_backups)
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
	if _ops != null:
		_ops.increment("ticks")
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
## Per-peer throttle for unreliable skirmish snapshot acknowledgements.
func get_ack_rate_limiter() -> CommandRateLimiter:
	return _ack_limiter
func get_server_port() -> int:
	return _config.port if _config != null else 0
func is_listening() -> bool:
	return _listening


## Enters graceful-drain mode: new rooms and joins are rejected with the
## `draining` lobby error, connected room peers get a server notice/system chat,
## and existing rooms keep running unless [param close_existing_rooms] is true
## (then every room is closed with reason `draining`). Idempotent.
func request_drain(reason: String = "", close_existing_rooms: bool = false) -> Dictionary:
	if _ops == null:
		return {}
	var state: Dictionary = _ops.request_drain(reason, _clock_ms)
	var drain_reason: String = String(state.get("reason", DedicatedServerOps.DEFAULT_DRAIN_REASON))
	var notice: String = DedicatedServerOps.drain_notice_text(drain_reason)
	_ops.record_audit("drain_requested", {"reason": drain_reason, "close": close_existing_rooms, "rooms": _registry.get_room_count()}, _clock_ms)
	_log.write_event("drain_requested", {"reason": drain_reason, "rooms": _registry.get_room_count()}, _clock_ms)
	if _registry != null:
		var room_ids: Array[String] = _registry.get_room_ids()
		for room_id: String in room_ids:
			for peer_id: int in _registry.get_connected_peers(room_id):
				_bridge.send_server_notice(peer_id, notice)
			_broadcast_system_chat(room_id, notice)
		if close_existing_rooms:
			_close_rooms_for_drain()
	_broadcast_room_list()
	return state


## Leaves drain mode and notifies connected room peers.
func cancel_drain() -> Dictionary:
	if _ops == null:
		return {}
	var state: Dictionary = _ops.cancel_drain()
	_ops.record_audit("drain_cancelled", {}, _clock_ms)
	_log.write_event("drain_cancelled", {}, _clock_ms)
	if _registry != null:
		for room_id: String in _registry.get_room_ids():
			for peer_id: int in _registry.get_connected_peers(room_id):
				_bridge.send_server_notice(peer_id, DedicatedServerOps.drain_cancelled_text())
			_broadcast_system_chat(room_id, DedicatedServerOps.drain_cancelled_text())
	_broadcast_room_list()
	return state


func is_draining() -> bool:
	return _ops != null and _ops.is_draining()
func get_drain_state() -> Dictionary:
	return _ops.get_drain_state() if _ops != null else {}


## Flat integer metrics snapshot (peers, rooms by state, counters, drain state,
## audit size). Contains no names, tokens or free-text values.
func get_metrics() -> Dictionary:
	if _ops == null or _registry == null:
		return {}
	var connected: int = _bridge.get_known_peer_count() if _bridge != null else 0
	var max_players: int = _config.max_players_per_room if _config != null else RoomRegistry.MAX_PLAYERS_PER_ROOM
	return _ops.build_metrics(_registry, connected, _disconnect_deadlines.size(), _simulations.size(), _clock_ms, max_players)


## Copy of the capped, sanitized in-memory audit log (oldest first).
func get_audit_log(limit: int = 0) -> Array[Dictionary]:
	return _ops.get_audit_log(limit) if _ops != null else []
func clear_audit_log() -> void:
	if _ops != null:
		_ops.clear_audit_log()
func get_log() -> DedicatedServerLog:
	return _log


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
	return simulation if simulation != null and is_instance_valid(simulation) else null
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
	_kick_cooldowns.clear()
	_ack_limiter.clear()
	_clock_ms = 0
	_clock_accumulator_ms = 0.0
	if _ops != null:
		_ops.reset()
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
	DedicatedServerReadiness.write_ready_file(_config.ready_file, _config.port, _config.max_rooms)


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
	_bridge.kick_player_requested.connect(_on_kick_player_requested)
	_bridge.transfer_host_requested.connect(_on_transfer_host_requested)
	_bridge.skirmish_command_requested.connect(_on_skirmish_command_requested)
	_bridge.skirmish_ack_requested.connect(_on_skirmish_ack_requested)
	_bridge.skirmish_resync_requested.connect(_on_skirmish_resync_requested)
	_bridge.request_rejected.connect(_on_bridge_request_rejected)


func _on_peer_connected(peer_id: int) -> void:
	if peer_id <= 0 or peer_id == DedicatedServerBridge.SERVER_PEER_ID:
		return
	_bridge.register_peer(peer_id)
	_ack_limiter.reset(peer_id)
	if _config.verbose:
		printerr("[dedicated] peer connected id=%d" % peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if _bridge.is_peer_known(peer_id):
		_ops.increment("disconnects")
		_ops.record_audit("peer_disconnected", {"actor": peer_id, "room": _registry.get_room_id_for_peer(peer_id)}, _clock_ms)
		if _is_peer_in_match(peer_id):
			_handle_match_disconnect(peer_id)
		else:
			_handle_leave(peer_id)
		_bridge.unregister_peer(peer_id)
	_ack_limiter.reset(peer_id)
	if not _has_pending_disconnect_for_name(peer_id):
		_peer_names.erase(peer_id)
	_broadcast_room_list()
	if _config.verbose:
		printerr("[dedicated] peer disconnected id=%d" % peer_id)


func _handle_match_disconnect(peer_id: int) -> Dictionary:
	return DedicatedServerReconnectFlow.handle_match_disconnect(self, peer_id)


func _apply_ai_takeover(room_id: String, slot: int) -> Dictionary:
	return DedicatedServerReconnectFlow.apply_ai_takeover(self, room_id, slot)


func _on_resume_session_requested(new_peer_id: int, token: String, display_name: String) -> void:
	DedicatedServerReconnectFlow.resume_session_requested(self, new_peer_id, token, display_name)


func _on_hello_received(peer_id: int, display_name: String) -> void:
	_peer_names[peer_id] = display_name
	_bridge.send_lobby_welcome(peer_id, _registry.get_room_summaries(), _config.server_name)
	if _ops.is_draining():
		_bridge.send_server_notice(peer_id, DedicatedServerOps.drain_notice_text(_ops.get_drain_reason()))


func _on_room_list_requested(peer_id: int) -> void:
	_bridge.send_lobby_rooms(peer_id, _registry.get_room_summaries())
	if _ops.is_draining():
		_bridge.send_server_notice(peer_id, DedicatedServerOps.drain_notice_text(_ops.get_drain_reason()))


func _on_create_room_requested(peer_id: int, room_name: String) -> void:
	if _ops.is_draining():
		_reject_draining(peer_id, "room_create")
		return
	var result: Dictionary = _registry.create_room(peer_id, _name_for_peer(peer_id), room_name)
	if not bool(result.get("ok", false)):
		_send_registry_error(peer_id, result.get("error", &""))
		return
	_bridge.send_room_joined(peer_id, result["room"] as Dictionary, int(result.get("assigned_slot", 1)))
	_bridge.send_session_token(peer_id, String(result.get("reconnect_token", "")))
	var created_room_id: String = String((result["room"] as Dictionary).get("room_id", ""))
	_ops.increment("rooms_created")
	_ops.increment("joins")
	_ops.record_audit("room_created", {"actor": peer_id, "room": created_room_id}, _clock_ms)
	_log.write_event("room_created", {"actor": peer_id, "room": created_room_id}, _clock_ms)
	_broadcast_system_chat(created_room_id, "%s joined the room." % _name_for_peer(peer_id))
	_send_chat_history(created_room_id, peer_id)
	_broadcast_room_list()


func _on_join_room_requested(peer_id: int, room_id: String) -> void:
	if _ops.is_draining():
		_reject_draining(peer_id, "room_join")
		_broadcast_room_list()
		return
	if _kick_cooldown_remaining_ms(peer_id) > 0:
		_ops.increment("joins_rejected")
		_ops.record_audit("join_cooldown_reject", {"actor": peer_id, "room": room_id}, _clock_ms)
		_bridge.send_lobby_error(peer_id, &"kicked_cooldown", "You were removed from a room recently. Wait a moment before joining again.")
		_broadcast_room_list()
		return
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
	_ops.increment("joins")
	_ops.record_audit("room_joined", {"actor": peer_id, "room": joined_room_id, "slot": int(result.get("assigned_slot", 0))}, _clock_ms)
	_log.write_event("room_joined", {"actor": peer_id, "room": joined_room_id, "slot": int(result.get("assigned_slot", 0))}, _clock_ms)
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
	if not routing.is_empty():
		(routing["sim"] as DuelRoomSimulation).apply_stop(int(routing["slot"]))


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
		_ops.increment("rate_limited")
		_ops.record_audit("rate_limited", {"actor": sender}, _clock_ms)
		if _is_peer_in_match(sender):
			_bridge.send_room_feedback(sender, DuelRoomSimulation.TOO_MANY_COMMANDS_FEEDBACK, true)
		else:
			_bridge.send_lobby_error(sender, &"rate_limited", "Too many requests - slow down.")
	elif reason == DedicatedServerBridge.REASON_INVALID_PAYLOAD:
		_ops.increment("invalid_payloads")
		_ops.record_audit("invalid_payload", {"actor": sender}, _clock_ms)
		if _is_peer_in_match(sender):
			_bridge.send_room_feedback(sender, DuelRoomSimulation.INVALID_COMMAND_FEEDBACK, true)
		else:
			_bridge.send_lobby_error(sender, &"invalid_payload", "Invalid request.")


## Host-only kick intent: target must be another seated human in a waiting or
## finished room (see [RoomModerationSupport.kick_player]). The kicked peer is
## removed from the registry, told `room_left(kicked)` + a notice, and given a
## short rejoin cooldown; remaining peers get the refreshed room and room list.
func _on_kick_player_requested(peer_id: int, target_slot: int) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	var result: Dictionary = _registry.kick_player(peer_id, target_slot)
	if not bool(result.get("ok", false)):
		_send_registry_error(peer_id, result.get("error", &""))
		return
	var room_id: String = String(result.get("room_id", ""))
	var target_peer: int = int(result.get("target_peer_id", 0))
	var target_name: String = String(result.get("target_name", DEFAULT_PLAYER_NAME))
	_ops.increment("kicks")
	_ops.record_audit("host_kick", {"actor": peer_id, "target": target_peer, "slot": target_slot, "room": room_id}, _clock_ms)
	_log.write_event("host_kick", {"actor": peer_id, "target": target_peer, "target_slot": target_slot, "room": room_id}, _clock_ms)
	if target_peer > 0:
		_peer_names.erase(target_peer)
		_clear_peer_kick_state(target_peer)
		if _config != null and _config.kick_rejoin_cooldown_seconds > 0.0:
			_kick_cooldowns[target_peer] = _clock_ms + int(round(_config.kick_rejoin_cooldown_seconds * 1000.0))
		if _bridge.is_peer_known(target_peer):
			_bridge.send_room_left(target_peer, &"kicked")
			_bridge.send_server_notice(target_peer, "You were removed from the room by the host.")
	_broadcast_room_updated_to_room(room_id)
	_broadcast_system_chat(room_id, "%s was removed from the room." % target_name)
	_broadcast_room_list()


## Host-only transfer intent: hands host ownership to another seated human.
func _on_transfer_host_requested(peer_id: int, target_slot: int) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	var result: Dictionary = _registry.transfer_host(peer_id, target_slot)
	if not bool(result.get("ok", false)):
		_send_registry_error(peer_id, result.get("error", &""))
		return
	var room_id: String = String(result.get("room_id", ""))
	var new_host: int = int(result.get("new_host_peer_id", 0))
	var new_host_name: String = String(result.get("new_host_name", DEFAULT_PLAYER_NAME))
	_ops.increment("host_transfers")
	_ops.record_audit("host_transfer", {"actor": peer_id, "target": new_host, "slot": target_slot, "room": room_id}, _clock_ms)
	_log.write_event("host_transfer", {"actor": peer_id, "target": new_host, "target_slot": target_slot, "room": room_id}, _clock_ms)
	_broadcast_room_updated_to_room(room_id)
	_broadcast_system_chat(room_id, "%s is now the room host." % new_host_name)
	_broadcast_room_list()


# --- Room lifecycle internals (delegated to DedicatedServerRoomFlow) ------------

func _handle_leave(peer_id: int) -> Dictionary:
	return DedicatedServerRoomFlow.handle_leave(self, peer_id)


func _start_room(room_id: String, slots: Dictionary, room_state: Dictionary) -> void:
	DedicatedServerRoomFlow.start_room(self, room_id, slots, room_state)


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
					_ops.increment("snapshots_sent")
		else:
			_bridge.send_room_snapshot(peer_id, room_id, snapshot)
			_ops.increment("snapshots_sent")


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
	DedicatedServerRoomFlow.room_settings_requested(self, peer_id, settings)


func _on_skirmish_command_requested(peer_id: int, request: Dictionary) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	var room_id: String = _registry.get_room_id_for_peer(peer_id)
	if room_id.is_empty():
		_ops.increment("commands_rejected")
		_bridge.send_lobby_error(peer_id, &"not_in_room", "Join a room first.")
		return
	var room: Dictionary = _registry.get_room_state(room_id)
	if (room.get("state", &"") as StringName) != RoomRegistry.STATE_IN_MATCH:
		_ops.increment("commands_rejected")
		_bridge.send_room_feedback(peer_id, "Match is not running.", true)
		return
	var simulation: SkirmishRoomSimulation = get_skirmish_simulation(room_id)
	if simulation == null:
		_ops.increment("commands_rejected")
		_bridge.send_room_feedback(peer_id, DuelRoomSimulation.INVALID_COMMAND_FEEDBACK, true)
		return
	var slot: int = simulation.get_slot_for_peer(peer_id)
	if slot == 0:
		_ops.increment("commands_rejected")
		_bridge.send_room_feedback(peer_id, DuelRoomSimulation.INVALID_COMMAND_FEEDBACK, true)
		return
	_ops.increment("commands_accepted")
	simulation.handle_command(slot, request)


func _on_skirmish_ack_requested(peer_id: int, room_id: String, seq: int) -> void:
	if peer_id <= 0 or not _bridge.is_peer_known(peer_id):
		return
	if not _ack_limiter.allow(peer_id, float(_clock_ms) / 1000.0):
		_ops.increment("rate_limited")
		_ops.record_audit("ack_rate_limited", {"actor": peer_id, "room": room_id}, _clock_ms)
		return
	var simulation: SkirmishRoomSimulation = get_skirmish_simulation(room_id)
	if simulation == null or _registry.get_room_id_for_peer(peer_id) != room_id:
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
	DedicatedServerRoomFlow.simulation_finished(self, room_id, winner_slot, final_snapshot)


# --- Chat relay (server-authoritative; dispatch in DedicatedServerChat) --------

func _on_chat_requested(peer_id: int, channel: StringName, text: String) -> void:
	var outcome: int = DedicatedServerChat.handle_chat_request(
		_registry, _bridge, _bridge.get_chat_rate_limiter(), _clock_ms, peer_id, channel, text
	)
	if outcome == DedicatedServerChat.OUTCOME_ACCEPTED:
		_ops.increment("chat_messages")
	elif outcome == DedicatedServerChat.OUTCOME_REJECTED:
		_ops.increment("chat_rejected")
		_ops.record_audit("chat_rejected", {"actor": peer_id, "room": _registry.get_room_id_for_peer(peer_id)}, _clock_ms)


func _on_chat_history_requested(peer_id: int) -> void:
	DedicatedServerChat.handle_chat_history_request(_registry, _bridge, peer_id)


func _broadcast_system_chat(room_id: String, text: String, team_id: int = 0) -> Dictionary:
	return DedicatedServerChat.broadcast_system_chat(_registry, _bridge, room_id, text, team_id, _clock_ms)


func _send_chat_history(room_id: String, peer_id: int) -> void:
	DedicatedServerChat.send_chat_history(_registry, _bridge, room_id, peer_id)


func _broadcast_chat_history_to_room(room_id: String) -> void:
	DedicatedServerChat.broadcast_chat_history_to_room(_registry, _bridge, room_id)


## Post-match system line: duel winner name, team result for roster rooms or a
## draw. Evaluated before finish_match (which releases AI seats).
func _match_result_chat_text(room_id: String, winner_slot: int) -> String:
	return RoomRosterSupport.match_result_chat_text(_registry, room_id, winner_slot)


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
		_ops.increment("commands_rejected")
		_bridge.send_lobby_error(peer_id, &"not_in_room", "Join a room first.")
		return {}
	var room: Dictionary = _registry.get_room_state(room_id)
	if (room.get("state", &"") as StringName) != RoomRegistry.STATE_IN_MATCH:
		_ops.increment("commands_rejected")
		_bridge.send_room_feedback(peer_id, "Match is not running.", true)
		return {}
	var simulation: DuelRoomSimulation = get_simulation(room_id)
	if simulation == null:
		_ops.increment("commands_rejected")
		if get_skirmish_simulation(room_id) != null:
			_bridge.send_room_feedback(peer_id, DuelRoomSimulation.INVALID_COMMAND_FEEDBACK, true)
		return {}
	var slot: int = simulation.get_slot_for_peer(peer_id)
	if slot == 0:
		_ops.increment("commands_rejected")
		return {}
	_ops.increment("commands_accepted")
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


func _reject_draining(peer_id: int, action_kind: String) -> void:
	_ops.increment("joins_rejected")
	_ops.record_audit("drain_reject", {"actor": peer_id, "reason": action_kind}, _clock_ms)
	_bridge.send_lobby_error(peer_id, &"draining", DedicatedServerOps.drain_notice_text(_ops.get_drain_reason()))


func _close_rooms_for_drain() -> void:
	for room_id: String in _registry.get_room_ids():
		for peer_id: int in _registry.get_connected_peers(room_id):
			_bridge.send_room_closed(peer_id, &"draining")
		_clear_room_deadlines(room_id)
		_pause_broadcast_ms.erase(room_id)
		_free_simulation(room_id)
		_registry.close_room(room_id)
		_ops.record_audit("room_closed_drain", {"room": room_id}, _clock_ms)
	_broadcast_room_list()


## Clears any stale reconnect/kick bookkeeping for a freshly kicked peer.
func _clear_peer_kick_state(peer_id: int) -> void:
	for key: Variant in _disconnect_deadlines.keys():
		if int((_disconnect_deadlines[key] as Dictionary).get("old_peer_id", 0)) == peer_id:
			_disconnect_deadlines.erase(key)


func _kick_cooldown_remaining_ms(peer_id: int) -> int:
	var expiry: int = int(_kick_cooldowns.get(peer_id, 0))
	if expiry <= _clock_ms:
		if _kick_cooldowns.has(peer_id):
			_kick_cooldowns.erase(peer_id)
		return 0
	return expiry - _clock_ms


func _name_for_peer(peer_id: int) -> String:
	return String(_peer_names.get(peer_id, DEFAULT_PLAYER_NAME))


func _send_registry_error(peer_id: int, error_value: Variant) -> void:
	var code: StringName = error_value if error_value is StringName else StringName(str(error_value))
	_bridge.send_lobby_error(peer_id, code, RoomRosterSupport.registry_error_message(code))
