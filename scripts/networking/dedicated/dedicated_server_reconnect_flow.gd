class_name DedicatedServerReconnectFlow
extends RefCounted
## Disconnect-grace, resume and AI-takeover orchestration extracted from
## [DedicatedServer] to keep the composition root inside the script size budget.
## Uses the server's authoritative registry, deadlines and simulations; the
## server RPC handlers delegate here unchanged.


## Reserves the disconnected in-match human's seat and pauses the simulation
## until they reconnect or the grace window expires into AI takeover.
static func handle_match_disconnect(server: DedicatedServer, peer_id: int) -> Dictionary:
	var result: Dictionary = server._registry.mark_disconnected(peer_id)
	if not bool(result.get("ok", false)):
		return server._handle_leave(peer_id)
	var room_id: String = String(result["room_id"])
	var slot: int = int(result["slot"])
	var player: Dictionary = result.get("player", {}) as Dictionary
	var player_name: String = String(player.get("name", server._name_for_peer(peer_id)))
	var simulation: Variant = server._get_room_sim(room_id)
	if simulation != null:
		simulation.set_paused(true)
	var grace: float = ReconnectPolicy.sanitize_grace_seconds(
		server._config.reconnect_grace_seconds if server._config != null else ReconnectPolicy.DEFAULT_GRACE_SECONDS
	)
	var record: Dictionary = {
		"room_id": room_id, "slot": slot, "old_peer_id": peer_id,
		"player_name": player_name,
		"deadline_ms": ReconnectPolicy.deadline_ms(server._clock_ms, grace),
		"grace_seconds": grace,
	}
	server._disconnect_deadlines[server._deadline_key(room_id, slot)] = record
	server._broadcast_room_updated_to_room(room_id)
	server._broadcast_pause_state(room_id)
	server._broadcast_system_chat(room_id, "%s lost connection \u2014 game paused." % player_name)
	server._broadcast_room_list()
	if server._config != null and server._config.verbose:
		printerr("[dedicated] match paused room=%s slot=%d peer=%d grace=%.1fs" % [room_id, slot, peer_id, grace])
	return result


## Applies AI takeover for an expired disconnect deadline (or directly in
## tests): registry seat -> AI, simulation AI controller enabled, announcement
## broadcast; unpauses when nobody else is pending or frees an all-AI room.
static func apply_ai_takeover(server: DedicatedServer, room_id: String, slot: int) -> Dictionary:
	var key: String = server._deadline_key(room_id, slot)
	var record: Dictionary = server._disconnect_deadlines.get(key, {}) as Dictionary
	server._disconnect_deadlines.erase(key)
	var old_peer_id: int = int(record.get("old_peer_id", 0))
	var registry_result: Dictionary = server._registry.apply_ai_takeover(old_peer_id)
	if old_peer_id > 0:
		server._peer_names.erase(old_peer_id)
	if not bool(registry_result.get("ok", false)):
		# Seat no longer exists (left/finished): drop any stale state.
		server._pause_broadcast_ms.erase(room_id)
		return registry_result
	var ai_name: String = String(registry_result.get("name", ""))
	var simulation: Variant = server._get_room_sim(room_id)
	if simulation != null:
		simulation.enable_ai_for_slot(slot)
	var connected: Array = registry_result.get("connected_human_peers", []) as Array
	for peer_id: Variant in connected:
		server._bridge.send_player_replaced_by_ai(int(peer_id), slot, ai_name)
	if not connected.is_empty():
		var takeover_base: String = ai_name
		if ReconnectPolicy.is_ai_name(takeover_base):
			takeover_base = takeover_base.substr(ReconnectPolicy.AI_NAME_PREFIX.length()).strip_edges()
		server._broadcast_system_chat(room_id, "AI now controls %s's forces." % takeover_base)
	server._broadcast_room_updated_to_room(room_id)
	if connected.is_empty():
		# Nobody left to play against the AI: drop the room and free the sim.
		server._clear_room_deadlines(room_id)
		server._pause_broadcast_ms.erase(room_id)
		server._registry.close_room(room_id)
		server._free_simulation(room_id)
		server._broadcast_room_list()
		if server._config != null and server._config.verbose:
			printerr("[dedicated] room closed (all seats AI) room=%s slot=%d" % [room_id, slot])
		return registry_result
	if server.is_room_waiting_for_reconnect(room_id):
		server._broadcast_pause_state(room_id)
	else:
		var room_state: Dictionary = server._registry.get_room_state(room_id)
		var resumed_snapshot: Dictionary = {}
		if simulation != null and not simulation.is_finished():
			simulation.set_paused(false)
			resumed_snapshot = simulation.capture_snapshot()
			for peer_id: Variant in connected:
				server._bridge.send_match_resumed(int(peer_id), room_state)
			server._broadcast_snapshot_to_connected(room_id, simulation, resumed_snapshot)
		server._pause_broadcast_ms.erase(room_id)
	server._broadcast_room_list()
	if server._config != null and server._config.verbose:
		printerr("[dedicated] ai takeover room=%s slot=%d name=%s" % [room_id, slot, ai_name])
	return registry_result


## Handles `resume_session_requested(new_peer_id, token, display_name)`.
static func resume_session_requested(server: DedicatedServer, new_peer_id: int, token: String, display_name: String) -> void:
	if new_peer_id <= 0 or not server._bridge.is_peer_known(new_peer_id):
		return
	var result: Dictionary = server._registry.resume_session(token, new_peer_id, display_name)
	if not bool(result.get("ok", false)):
		var code: StringName = result.get("error", &"invalid_token") as StringName
		server._bridge.send_resume_session_result(
			new_peer_id, false, {}, 0, {}, code,
			ReconnectPolicy.resume_error_message(code)
		)
		return
	var room_id: String = String(result["room_id"])
	var slot: int = int(result["slot"])
	var room_state: Dictionary = result["room_state"] as Dictionary
	var resumed_name: String = DedicatedServer.DEFAULT_PLAYER_NAME
	for entry: Variant in room_state.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player.get("slot", 0)) == slot:
			resumed_name = String(player.get("name", DedicatedServer.DEFAULT_PLAYER_NAME))
			server._peer_names[new_peer_id] = resumed_name
			break
	var old_peer_id: int = int(result.get("old_peer_id", 0))
	if old_peer_id > 0 and old_peer_id != new_peer_id:
		server._peer_names.erase(old_peer_id)
	server._disconnect_deadlines.erase(server._deadline_key(room_id, slot))
	var simulation: Variant = server._get_room_sim(room_id)
	var snapshot: Dictionary = {}
	if simulation != null:
		simulation.rebind_slot_peer(slot, new_peer_id)
		if not simulation.is_finished():
			snapshot = (
				simulation.capture_snapshot_for_slot(slot)
				if simulation is SkirmishRoomSimulation else simulation.capture_snapshot()
			)
	server._bridge.send_resume_session_result(new_peer_id, true, room_state, slot, snapshot, &"", "")
	server._ops.increment("reconnects")
	server._ops.record_audit("session_resumed", {"actor": new_peer_id, "room": room_id, "slot": slot}, server._clock_ms)
	server._log.write_event("session_resumed", {"actor": new_peer_id, "room": room_id, "slot": slot}, server._clock_ms)
	if server.is_room_waiting_for_reconnect(room_id):
		server._broadcast_pause_state(room_id)
	elif simulation != null and not simulation.is_finished():
		simulation.set_paused(false)
		server._pause_broadcast_ms.erase(room_id)
		server._broadcast_match_resumed(room_id, room_state)
		server._broadcast_snapshot_to_connected(room_id, simulation, snapshot)
	server._broadcast_system_chat(room_id, "%s reconnected." % resumed_name)
	server._send_chat_history(room_id, new_peer_id)
	server._broadcast_room_updated_to_room(room_id)
	if server._config != null and server._config.verbose:
		printerr("[dedicated] session resumed room=%s slot=%d new_peer=%d" % [room_id, slot, new_peer_id])
