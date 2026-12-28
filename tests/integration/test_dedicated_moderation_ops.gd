extends "res://tests/framework/test_case.gd"
## In-process integration tests for dedicated-server ops & host moderation:
## real DedicatedServer + RoomRegistry + RecordingBridge (no ENet transport):
## 8-seat kick/transfer/rejoin cooldown/disconnect, drain notices & rejection/
## close, metrics counters, capped audit log, privacy log output and the
## extracted room lifecycle (skirmish start/command/snapshot/forfeit).

const LOG_DIR: String = "/tmp/opencode/ops_integration_test"


class RecordingBridge extends DedicatedServerBridge:
	var sent: Array[Dictionary] = []

	func _rec(kind: String, peer_id: int, payload: Dictionary) -> Error:
		sent.append({"kind": kind, "peer": peer_id, "payload": payload})
		return OK

	func send_lobby_welcome(peer_id: int, rooms: Array, server_name: String) -> Error:
		return _rec("lobby_welcome", peer_id, {"rooms": rooms, "server_name": server_name})

	func send_lobby_rooms(peer_id: int, rooms: Array) -> Error: return _rec("lobby_rooms", peer_id, {"rooms": rooms})
	func send_lobby_error(peer_id: int, code: StringName, message: String) -> Error: return _rec("lobby_error", peer_id, {"code": code, "message": message})
	func send_room_joined(peer_id: int, room_state: Dictionary, assigned_slot: int) -> Error: return _rec("room_joined", peer_id, {"room_state": room_state, "slot": assigned_slot})
	func send_room_updated(peer_id: int, room_state: Dictionary) -> Error: return _rec("room_updated", peer_id, {"room_state": room_state})
	func send_room_left(peer_id: int, reason: StringName) -> Error: return _rec("room_left", peer_id, {"reason": reason})
	func send_room_closed(peer_id: int, reason: StringName) -> Error: return _rec("room_closed", peer_id, {"reason": reason})
	func send_server_notice(peer_id: int, message: String) -> Error: return _rec("server_notice", peer_id, {"message": message})
	func send_session_token(peer_id: int, token: String) -> Error: return _rec("session_token", peer_id, {"token": token})
	func send_room_feedback(peer_id: int, message: String, is_error: bool) -> Error: return _rec("room_feedback", peer_id, {"message": message, "is_error": is_error})
	func send_room_match_starting(peer_id: int, room_state: Dictionary) -> Error: return _rec("room_match_starting", peer_id, {"room_state": room_state})
	func send_room_started(peer_id: int, assigned_slot: int, room_state: Dictionary) -> Error: return _rec("room_started", peer_id, {"slot": assigned_slot, "room_state": room_state})
	func send_room_match_ended(peer_id: int, winner_slot: int, final_snapshot: Dictionary) -> Error: return _rec("room_match_ended", peer_id, {"winner_slot": winner_slot, "final_snapshot": final_snapshot})
	func send_room_snapshot(peer_id: int, room_id: String, snapshot: Dictionary) -> Error: return _rec("room_snapshot", peer_id, {"room_id": room_id, "snapshot": snapshot})
	func send_room_events(peer_id: int, events: Array) -> Error: return _rec("room_events", peer_id, {"events": events})
	func send_chat_entry(peer_id: int, entry: Dictionary) -> Error: return _rec("chat_entry", peer_id, {"entry": entry})
	func send_chat_entries(peer_id: int, entries: Array) -> Error: return _rec("chat_entries", peer_id, {"entries": entries})
	func send_chat_history(peer_id: int, entries: Array) -> Error: return _rec("chat_history", peer_id, {"entries": entries})
	func send_chat_notice(peer_id: int, code: StringName, message: String) -> Error: return _rec("chat_notice", peer_id, {"code": code, "message": message})
	func send_match_paused(peer_id: int, pause_state: Dictionary) -> Error: return _rec("match_paused", peer_id, {"pause_state": pause_state})
	func send_match_resumed(peer_id: int, room_state: Dictionary) -> Error: return _rec("match_resumed", peer_id, {"room_state": room_state})
	func send_player_replaced_by_ai(peer_id: int, slot: int, player_name: String) -> Error: return _rec("player_replaced_by_ai", peer_id, {"slot": slot, "player_name": player_name})
	func send_resume_session_result(peer_id: int, ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> Error:
		return _rec("resume_session_result", peer_id, {"ok": ok, "room_state": room_state, "slot": assigned_slot, "error_code": error_code, "message": message})


func before_each() -> void:
	_cleanup_logs()


func after_each() -> void:
	_cleanup_logs()


func _cleanup_logs() -> void:
	var dir: DirAccess = DirAccess.open(LOG_DIR)
	if dir == null:
		return
	for name: String in dir.get_files():
		DirAccess.remove_absolute(LOG_DIR.path_join(name))
	DirAccess.remove_absolute(LOG_DIR)


func _build_server(peers: Array[int], enable_log: bool = false) -> Dictionary:
	var server := DedicatedServer.new()
	server.auto_start_network = false
	var bridge := RecordingBridge.new()
	bridge.name = "Bridge"
	server.add_child(bridge)
	add_root_node(server)
	if enable_log:
		server.get_log().configure(LOG_DIR.path_join("server.log"), 2048, 2)
	var names: Dictionary = {}
	for index: int in range(peers.size()):
		var peer_id: int = peers[index]
		names[peer_id] = "P%d" % (index + 1)
		bridge.register_peer(peer_id)
		bridge.hello_received.emit(peer_id, String(names[peer_id]))
	bridge.sent.clear()
	return {"server": server, "bridge": bridge, "registry": server.get_room_registry(), "names": names}


func _add_peer(ctx: Dictionary, peer_id: int, display_name: String) -> void:
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	(ctx["names"] as Dictionary)[peer_id] = display_name
	bridge.register_peer(peer_id)
	bridge.hello_received.emit(peer_id, display_name)


func _calls(bridge: RecordingBridge, kind: String, peer_id: int = -1, since: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for index: int in range(since, bridge.sent.size()):
		var entry: Dictionary = bridge.sent[index]
		if String(entry["kind"]) != kind:
			continue
		if peer_id >= 0 and int(entry["peer"]) != peer_id:
			continue
		out.append(entry["payload"] as Dictionary)
	return out


func _sent_peers(bridge: RecordingBridge, kind: String, since: int = 0) -> Array[int]:
	var peers: Array[int] = []
	for index: int in range(since, bridge.sent.size()):
		var entry: Dictionary = bridge.sent[index]
		if String(entry["kind"]) == kind and not peers.has(int(entry["peer"])):
			peers.append(int(entry["peer"]))
	peers.sort()
	return peers


func _audit_events(server: DedicatedServer) -> Array[String]:
	var events: Array[String] = []
	for entry: Dictionary in server.get_audit_log():
		events.append(String(entry["event"]))
	return events


func test_8seat_kick_transfer_rejoin_cooldown_disconnect_metrics_audit_log() -> void:
	var ctx: Dictionary = _build_server([201, 202, 203, 204, 205, 206], true)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	bridge.create_room_requested.emit(201, "Ops Eight")
	var room_id: String = registry.get_room_id_for_peer(201)
	assert_eq(room_id, "room-1")
	assert_true(bool(registry.apply_room_settings(201, {"map_size": "eight"})["ok"]))
	bridge.room_settings_requested.emit(201, {"map_size": "eight"})
	for peer_id: int in [202, 203, 204, 205]:
		bridge.join_room_requested.emit(peer_id, room_id)
	bridge.room_settings_requested.emit(201, {"slots": {6: {"kind": "ai"}}})
	assert_eq(registry.get_slot_for_peer(202), 2)
	assert_eq(registry.get_slot_for_peer(205), 5)
	var roster_slots: Array = (registry.get_room(room_id)["roster"] as Dictionary)["slots"] as Array
	assert_eq(str((roster_slots[5] as Dictionary)["kind"]), "ai")
	var kicked_token: String = registry.get_token_for_peer(202)
	assert_true(ReconnectPolicy.is_valid_token(kicked_token))
	bridge.sent.clear()
	# Non-host kick is rejected with the explicit not_host error.
	bridge.kick_player_requested.emit(202, 3)
	assert_eq(str((_calls(bridge, "lobby_error", 202).back() as Dictionary)["code"]), "not_host")
	assert_eq(server.get_metrics()["kicks"], 0)
	# Host transfers host to slot 3 (peer 203).
	var mark: int = bridge.sent.size()
	bridge.transfer_host_requested.emit(201, 3)
	assert_eq(registry.get_host_peer_id(room_id), 203)
	assert_eq(registry.get_room(room_id)["owner_peer_id"], 203)
	assert_eq(_sent_peers(bridge, "room_updated", mark), [201, 202, 203, 204, 205] as Array[int])
	assert_eq(int(((_calls(bridge, "room_updated", 202, mark).back() as Dictionary)["room_state"] as Dictionary)["host_peer_id"]), 203)
	assert_eq(server.get_metrics()["host_transfers"], 1)
	# Old host lost moderation authority.
	bridge.kick_player_requested.emit(201, 2)
	assert_eq(str((_calls(bridge, "lobby_error", 201).back() as Dictionary)["code"]), "not_host")
	# New host 203 kicks 202 (slot 2): target notified, seat freed, token invalid.
	mark = bridge.sent.size()
	bridge.kick_player_requested.emit(203, 2)
	assert_eq(registry.get_room_id_for_peer(202), "")
	assert_true(registry.get_room_for_token(kicked_token).is_empty())
	assert_eq(str((_calls(bridge, "room_left", 202, mark).back() as Dictionary)["reason"]), "kicked")
	assert_true((_calls(bridge, "server_notice", 202, mark).back() as Dictionary)["message"].contains("removed"))
	assert_eq(int(((_calls(bridge, "room_updated", 201, mark).back() as Dictionary)["room_state"] as Dictionary)["host_peer_id"]), 203)
	var slots: Array = (registry.get_room(room_id)["roster"] as Dictionary)["slots"] as Array
	assert_eq(str((slots[1] as Dictionary)["kind"]), "open")
	assert_eq(str((slots[5] as Dictionary)["kind"]), "ai")
	assert_eq(server.get_metrics()["kicks"], 1)
	# Rejoin cooldown rejects the kicked peer immediately, then expires on the clock.
	bridge.join_room_requested.emit(202, room_id)
	assert_eq(str((_calls(bridge, "lobby_error", 202).back() as Dictionary)["code"]), "kicked_cooldown")
	assert_eq(server.get_metrics()["joins_rejected"], 1)
	# Another peer can take the freed lowest open seat immediately.
	bridge.join_room_requested.emit(206, room_id)
	assert_eq(registry.get_slot_for_peer(206), 2)
	server.advance_server_time(3.5)
	bridge.join_room_requested.emit(202, room_id)
	assert_eq(registry.get_slot_for_peer(202), 7, "kicked peer rejoins the next open seat after cooldown")
	# Host-only invalid target errors are explicit.
	bridge.kick_player_requested.emit(203, 9)
	assert_eq(str((_calls(bridge, "lobby_error", 203).back() as Dictionary)["code"]), "invalid_target")
	bridge.kick_player_requested.emit(203, 6)
	assert_eq(str((_calls(bridge, "lobby_error", 203).back() as Dictionary)["code"]), "invalid_target")
	# Player chat + rejected chat + rejected bridge payloads feed metrics/audit.
	bridge.chat_requested.emit(201, &"all", "hello room")
	bridge.chat_requested.emit(201, &"all", "")
	bridge.request_rejected.emit(201, DedicatedServerBridge.REASON_RATE_LIMITED)
	bridge.request_rejected.emit(201, DedicatedServerBridge.REASON_INVALID_PAYLOAD)
	assert_eq(server.get_metrics()["chat_messages"], 1)
	assert_eq(server.get_metrics()["chat_rejected"], 1)
	assert_eq(server.get_metrics()["rate_limited"], 1)
	assert_eq(server.get_metrics()["invalid_payloads"], 1)
	# Waiting-room disconnect frees the seat via the extracted leave flow.
	server._on_peer_disconnected(204)
	assert_eq(registry.get_room_id_for_peer(204), "")
	assert_eq(server.get_metrics()["disconnects"], 1)
	var metrics: Dictionary = server.get_metrics()
	assert_eq(int(metrics["connected_peers"]), 5)
	assert_eq(int(metrics["rooms"]), 1)
	assert_eq(int(metrics["rooms_waiting"]), 1)
	assert_eq(int(metrics["rooms_in_match"]), 0)
	assert_eq(int(metrics["rooms_finished"]), 0)
	assert_eq(int(metrics["simulations"]), 0)
	assert_eq(int(metrics["joins"]), 7)
	assert_eq(int(metrics["rooms_created"]), 1)
	assert_eq(int(metrics["room_settings_updates"]), 2)
	assert_eq(int(metrics["leaves"]), 1)
	assert_true(int(metrics["ticks"]) >= 1)
	assert_eq(int(metrics["draining"]), 0)
	for key: Variant in metrics.keys():
		assert_eq(typeof(metrics[key]), TYPE_INT, "metrics[%s] is an int" % String(key))
	# Audit trail is populated, capped-format and free of tokens/names.
	var events: Array[String] = _audit_events(server)
	for expected: String in ["room_created", "room_joined", "room_settings_updated", "host_transfer", "host_kick", "join_cooldown_reject", "chat_rejected", "rate_limited", "invalid_payload", "room_leave", "peer_disconnected"]:
		assert_true(events.has(expected), "audit contains %s" % expected)
	var audit_dump: String = str(server.get_audit_log())
	assert_false(audit_dump.contains(kicked_token), "audit never stores reconnect tokens")
	for display_name: Variant in ctx["names"]:
		assert_false(audit_dump.contains(" %s" % String(ctx["names"][display_name])), "audit never stores player names")
	for entry: Dictionary in server.get_audit_log():
		var fields: Dictionary = entry["fields"] as Dictionary
		for key: String in fields.keys():
			assert_false(key.contains("token") or key.contains("name") or key.contains("password"), "audit key %s is safe" % key)
	server.clear_audit_log()
	assert_eq(server.get_audit_log().size(), 0)
	assert_eq(int(server.get_metrics()["audit_entries"]), 0)
	# Optional privacy-conscious log file contains operational events only.
	var log_text: String = FileAccess.get_file_as_string(LOG_DIR.path_join("server.log"))
	assert_true(log_text.contains("event=host_kick"))
	assert_true(log_text.contains("event=host_transfer"))
	assert_false(log_text.contains(kicked_token))
	for display_name: Variant in ctx["names"]:
		assert_false(log_text.contains(String(ctx["names"][display_name])))
	await cleanup_root_nodes()


func test_drain_rejects_new_rooms_keeps_existing_and_closes_with_reason() -> void:
	var ctx: Dictionary = _build_server([301, 302, 303, 304])
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	bridge.create_room_requested.emit(301, "Drain Room")
	bridge.join_room_requested.emit(302, "room-1")
	bridge.sent.clear()
	var state: Dictionary = server.request_drain("Maintenance window", false)
	assert_true(server.is_draining())
	assert_true(bool(state["draining"]))
	assert_eq(String(state["reason"]), "Maintenance window")
	assert_eq(int(state["started_ms"]), 0)
	assert_eq(server.get_metrics()["draining"], 1)
	assert_eq(_sent_peers(bridge, "server_notice"), [301, 302] as Array[int])
	assert_true((_calls(bridge, "server_notice", 301).back() as Dictionary)["message"].contains("Maintenance window"))
	assert_true(str(_calls(bridge, "chat_entry", 301).back()).contains("draining"))
	# Late peer gets a notice after hello and is rejected for create/join.
	_add_peer(ctx, 303, "Late")
	assert_eq(_calls(bridge, "server_notice", 303).size(), 1)
	bridge.sent.clear()
	bridge.create_room_requested.emit(303, "Blocked")
	assert_eq(str((_calls(bridge, "lobby_error", 303).back() as Dictionary)["code"]), "draining")
	bridge.join_room_requested.emit(303, "room-1")
	assert_eq(str((_calls(bridge, "lobby_error", 303).back() as Dictionary)["code"]), "draining")
	assert_eq(registry.get_room_count(), 1)
	assert_eq(server.get_metrics()["joins_rejected"], 2)
	# Existing rooms keep working during drain: transfer host + settings.
	bridge.transfer_host_requested.emit(301, 2)
	assert_eq(registry.get_host_peer_id("room-1"), 302)
	assert_true(bool(registry.apply_room_settings(302, {"seed": 321})["ok"]))
	bridge.kick_player_requested.emit(302, 1)
	assert_eq(registry.get_room_id_for_peer(301), "")
	assert_eq(registry.get_connected_peers("room-1"), [302] as Array[int])
	# Escalated drain closes existing rooms with reason `draining`.
	bridge.sent.clear()
	var closed_state: Dictionary = server.request_drain("Shutdown window", true)
	assert_eq(String(closed_state["reason"]), "Shutdown window")
	assert_eq(int(closed_state["started_ms"]), 0)
	assert_eq(registry.get_room_count(), 0)
	assert_eq(server.get_metrics()["rooms"], 0)
	assert_eq(str((_calls(bridge, "room_closed", 302).back() as Dictionary)["reason"]), "draining")
	var events: Array[String] = _audit_events(server)
	assert_true(events.has("drain_requested"))
	assert_true(events.has("drain_reject"))
	assert_true(events.has("room_closed_drain"))
	# Cancel drain reopens the server for new rooms.
	bridge.sent.clear()
	var cancelled: Dictionary = server.cancel_drain()
	assert_false(server.is_draining())
	assert_false(bool(cancelled["draining"]))
	assert_eq(int(server.get_metrics()["draining"]), 0)
	_add_peer(ctx, 304, "After")
	bridge.create_room_requested.emit(304, "Fresh Room")
	assert_eq(registry.get_room_count(), 1)
	assert_false(registry.get_room_id_for_peer(304).is_empty(), "new room accepted after cancel_drain")
	assert_true(_audit_events(server).has("drain_cancelled"))
	assert_false(server.request_drain("Maintenance", false).is_empty())
	assert_eq(String(server.get_drain_state()["reason"]), "Maintenance")
	server.cancel_drain()
	await cleanup_root_nodes()


func test_skirmish_room_flow_metrics_commands_snapshots_and_forfeit() -> void:
	var ctx: Dictionary = _build_server([401, 402])
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	bridge.create_room_requested.emit(401, "Skirmish Ops")
	bridge.join_room_requested.emit(402, "room-1")
	bridge.sent.clear()
	bridge.ready_requested.emit(401, true)
	bridge.ready_requested.emit(402, true)
	assert_eq(String(registry.get_room("room-1")["state"]), "in_match")
	assert_eq(String(registry.get_room("room-1")["mode"]), "skirmish")
	var sim: SkirmishRoomSimulation = server.get_skirmish_simulation("room-1")
	assert_not_null(sim, "room starts a SkirmishRoomSimulation")
	assert_eq(server.get_metrics()["matches_started"], 1)
	assert_eq(server.get_metrics()["rooms_in_match"], 1)
	assert_eq(server.get_metrics()["simulations"], 1)
	# Accepted skirmish intent + rejected intents feed counters.
	server._on_skirmish_command_requested(401, {"request_id": 1, "action": &"stop", "entity_ids": [1]})
	assert_eq(server.get_metrics()["commands_accepted"], 1)
	_add_peer(ctx, 403, "Outsider")
	bridge.register_peer(403)
	server._on_skirmish_command_requested(403, {"request_id": 1, "action": &"stop", "entity_ids": [1]})
	assert_eq(server.get_metrics()["commands_rejected"], 1)
	# Advancing the simulation emits compact per-viewer snapshots to both peers.
	if sim != null:
		sim.advance(0.12)
	assert_true(int(server.get_metrics()["snapshots_sent"]) >= 2, "snapshots streamed to both peers")
	var snap_401: Array[Dictionary] = _calls(bridge, "room_snapshot", 401)
	var snap_402: Array[Dictionary] = _calls(bridge, "room_snapshot", 402)
	assert_true(snap_401.size() >= 1 and snap_402.size() >= 1)
	if not snap_401.is_empty():
		var hdr: Dictionary = SkirmishWire.validate_envelope((snap_401[0] as Dictionary)["snapshot"] as Dictionary)
		assert_false(hdr.is_empty(), "streamed frame is a strict compact envelope")
		assert_eq(int(hdr["viewer"]), 1)
	# Explicit leave mid-match forfeits: opponent gets the result, sim freed.
	bridge.leave_room_requested.emit(402)
	var ended: Array[Dictionary] = _calls(bridge, "room_match_ended", 401)
	assert_eq(ended.size(), 1)
	assert_eq(int((ended[0] as Dictionary)["winner_slot"]), 1)
	assert_false(SkirmishSnapshot.parse((ended[0] as Dictionary)["final_snapshot"]).is_empty(), "final snapshot is a strict skirmish snapshot")
	assert_eq(server.get_simulation_count(), 0)
	assert_eq(String(registry.get_room("room-1")["state"]), "waiting")
	assert_eq(registry.get_connected_peers("room-1"), [401] as Array[int])
	assert_eq(server.get_metrics()["leaves"], 1)
	assert_eq(server.get_metrics()["simulations"], 0)
	server._on_skirmish_command_requested(401, {"request_id": 2, "action": &"stop", "entity_ids": [1]})
	assert_eq(server.get_metrics()["commands_rejected"], 2, "waiting-room command rejected")
	var events: Array[String] = _audit_events(server)
	assert_true(events.has("match_started"))
	assert_true(events.has("room_leave"))
	await cleanup_root_nodes()
