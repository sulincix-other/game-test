extends "res://tests/framework/test_case.gd"
## In-process integration tests for server-authoritative reconnect flow:
## DedicatedServer + RoomRegistry + DuelRoomSimulation + a recording bridge
## (no ENet transport). Drives server handlers via bridge signals and the
## server clock via advance_server_time().

const MAX_WAIT_FRAMES: int = 1200


class RecordingBridge extends DedicatedServerBridge:
	var sent: Array[Dictionary] = []

	func _rec(kind: String, peer_id: int, payload: Dictionary) -> Error:
		sent.append({"kind": kind, "peer": peer_id, "payload": payload})
		return OK

	func send_lobby_welcome(peer_id: int, rooms: Array, server_name: String) -> Error:
		return _rec("lobby_welcome", peer_id, {"rooms": rooms, "server_name": server_name})

	func send_lobby_rooms(peer_id: int, rooms: Array) -> Error:
		return _rec("lobby_rooms", peer_id, {"rooms": rooms})

	func send_lobby_error(peer_id: int, code: StringName, message: String) -> Error:
		return _rec("lobby_error", peer_id, {"code": code, "message": message})

	func send_room_joined(peer_id: int, room_state: Dictionary, assigned_slot: int) -> Error:
		return _rec("room_joined", peer_id, {"room_state": room_state, "slot": assigned_slot})

	func send_room_updated(peer_id: int, room_state: Dictionary) -> Error:
		return _rec("room_updated", peer_id, {"room_state": room_state})

	func send_room_left(peer_id: int, reason: StringName) -> Error:
		return _rec("room_left", peer_id, {"reason": reason})

	func send_room_match_starting(peer_id: int, room_state: Dictionary) -> Error:
		return _rec("room_match_starting", peer_id, {"room_state": room_state})

	func send_room_started(peer_id: int, assigned_slot: int, room_state: Dictionary) -> Error:
		return _rec("room_started", peer_id, {"slot": assigned_slot, "room_state": room_state})

	func send_room_feedback(peer_id: int, message: String, is_error: bool) -> Error:
		return _rec("room_feedback", peer_id, {"message": message, "is_error": is_error})

	func send_room_match_ended(peer_id: int, winner_slot: int, final_snapshot: Dictionary) -> Error:
		return _rec("room_match_ended", peer_id, {"winner_slot": winner_slot, "final_snapshot": final_snapshot})

	func send_room_snapshot(peer_id: int, room_id: String, snapshot: Dictionary) -> Error:
		return _rec("room_snapshot", peer_id, {"room_id": room_id, "snapshot": snapshot})

	func send_room_closed(peer_id: int, reason: StringName) -> Error:
		return _rec("room_closed", peer_id, {"reason": reason})

	func send_server_notice(peer_id: int, message: String) -> Error:
		return _rec("server_notice", peer_id, {"message": message})

	func send_session_token(peer_id: int, token: String) -> Error:
		return _rec("session_token", peer_id, {"token": token})

	func send_match_paused(peer_id: int, pause_state: Dictionary) -> Error:
		return _rec("match_paused", peer_id, {"pause_state": pause_state})

	func send_match_resumed(peer_id: int, room_state: Dictionary) -> Error:
		return _rec("match_resumed", peer_id, {"room_state": room_state})

	func send_player_replaced_by_ai(peer_id: int, slot: int, player_name: String) -> Error:
		return _rec("player_replaced_by_ai", peer_id, {"slot": slot, "player_name": player_name})

	func send_resume_session_result(peer_id: int, ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> Error:
		return _rec("resume_session_result", peer_id, {
			"ok": ok, "room_state": room_state, "slot": assigned_slot,
			"snapshot": snapshot, "error_code": error_code, "message": message,
		})


func _calls(bridge: RecordingBridge, kind: String, peer_id: int = -1) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in bridge.sent:
		if String(entry["kind"]) != kind:
			continue
		if peer_id >= 0 and int(entry["peer"]) != peer_id:
			continue
		result.append(entry["payload"] as Dictionary)
	return result


func _last_call(bridge: RecordingBridge, kind: String, peer_id: int = -1) -> Dictionary:
	var calls: Array[Dictionary] = _calls(bridge, kind, peer_id)
	if calls.is_empty():
		return {}
	return calls[calls.size() - 1]


func _start_duel(grace: float = 60.0) -> Dictionary:
	var server := DedicatedServer.new()
	server.auto_start_network = false
	var bridge := RecordingBridge.new()
	bridge.name = "Bridge"
	server.add_child(bridge)
	add_root_node(server)
	server.get_config().reconnect_grace_seconds = grace
	bridge.register_peer(10)
	bridge.hello_received.emit(10, "Alice")
	bridge.register_peer(20)
	bridge.hello_received.emit(20, "Bob")
	bridge.create_room_requested.emit(10, "Duel")
	var registry: RoomRegistry = server.get_room_registry()
	var room_id: String = registry.get_room_id_for_peer(10)
	bridge.join_room_requested.emit(20, room_id)
	var token_a: String = registry.get_token_for_peer(10)
	var token_b: String = registry.get_token_for_peer(20)
	bridge.ready_requested.emit(10, true)
	bridge.ready_requested.emit(20, true)
	bridge.sent.clear()
	return {
		"server": server, "bridge": bridge, "registry": registry,
		"room_id": room_id, "sim": server.get_simulation(room_id),
		"token_a": token_a, "token_b": token_b,
	}


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for _index: int in range(max_frames):
		if bool(predicate.call()):
			return true
		await wait_physics_frames(1)
	return bool(predicate.call())


func test_disconnect_pauses_and_resume_within_grace() -> void:
	var ctx: Dictionary = _start_duel(10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	var sim: DuelRoomSimulation = ctx["sim"] as DuelRoomSimulation
	var token_b: String = String(ctx["token_b"])
	assert_true(ReconnectPolicy.is_valid_token(token_b))
	assert_not_null(sim)
	if sim == null:
		return
	assert_false(sim.is_paused())
	var pos_before: Vector3 = sim.get_hero(2).global_position
	var pos_a_before: Vector3 = sim.get_hero(1).global_position
	# In-match transport drop: paused, seat reserved, pause state broadcast.
	server._on_peer_disconnected(20)
	assert_true(sim.is_paused())
	assert_eq(server.get_pending_disconnect_count(), 1)
	assert_true(server.is_room_waiting_for_reconnect(room_id))
	assert_eq(registry.get_room(room_id)["state"], &"in_match")
	assert_false(registry.get_room(room_id)["players"][1]["connected"])
	assert_eq(registry.get_connected_peers(room_id), [10] as Array[int])
	assert_false(bridge.is_peer_known(20))
	assert_true(_calls(bridge, "room_match_ended").is_empty(), "disconnect must not forfeit")
	var paused_calls: Array[Dictionary] = _calls(bridge, "match_paused", 10)
	assert_eq(paused_calls.size(), 1)
	var pause_payload: Dictionary = paused_calls[0]["pause_state"] as Dictionary
	assert_true(pause_payload["paused"])
	assert_eq(pause_payload["min_remaining_ms"], 10000)
	var paused_players: Array = pause_payload["players"] as Array
	assert_eq(paused_players.size(), 1)
	assert_eq(paused_players[0]["slot"], 2)
	assert_eq(paused_players[0]["name"], "Bob")
	assert_almost_eq(float(paused_players[0]["remaining_seconds"]), 10.0)
	assert_eq(pause_payload["label"], "Waiting for Bob to reconnect (0:10)\u2026")
	# Update broadcast to the remaining human reflects disconnected state.
	var updated: Dictionary = _last_call(bridge, "room_updated", 10)
	assert_false(updated.is_empty())
	assert_false(updated["room_state"]["players"][1]["connected"])
	# Paused simulation does not move, emit snapshots or accept commands.
	var snapshots_before: int = _calls(bridge, "room_snapshot").size()
	for _step: int in range(10):
		sim.advance(0.05)
	assert_eq(_calls(bridge, "room_snapshot").size(), snapshots_before)
	assert_eq(sim.get_hero(2).global_position, pos_before)
	assert_eq(sim.get_hero(1).global_position, pos_a_before)
	bridge.move_requested.emit(10, Vector3(0.0, 0.0, 0.0))
	var feedback: Dictionary = _last_call(bridge, "room_feedback", 10)
	assert_false(feedback.is_empty())
	assert_eq(feedback["message"], DuelRoomSimulation.MATCH_PAUSED_FEEDBACK)
	# Pause broadcasts are throttled to ~1 Hz with fresh remaining time.
	server.advance_server_time(0.5)
	assert_eq(_calls(bridge, "match_paused", 10).size(), 1, "no broadcast before 1 s")
	server.advance_server_time(0.6)
	var throttled: Array[Dictionary] = _calls(bridge, "match_paused", 10)
	assert_eq(throttled.size(), 2)
	var second: Dictionary = throttled[1]["pause_state"] as Dictionary
	assert_eq(second["min_remaining_ms"], 8900)
	# Resume within grace: rebind slot, send snapshot, unpause for both peers.
	bridge.register_peer(30)
	bridge.resume_session_requested.emit(30, token_b, "Bob Reborn")
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_false(sim.is_paused())
	assert_eq(sim.get_peer_for_slot(2), 30)
	assert_eq(sim.get_slot_for_peer(30), 2)
	assert_eq(sim.get_slot_for_peer(20), 0)
	var result: Dictionary = _last_call(bridge, "resume_session_result", 30)
	assert_true(result["ok"])
	assert_eq(result["slot"], 2)
	assert_eq((result["room_state"] as Dictionary)["state"], &"in_match")
	assert_eq((result["room_state"] as Dictionary)["players"][1]["peer_id"], 30)
	assert_eq((result["room_state"] as Dictionary)["players"][1]["name"], "Bob Reborn")
	assert_true((result["room_state"] as Dictionary)["players"][1]["connected"])
	var resumed_snapshot: Dictionary = result["snapshot"] as Dictionary
	var parsed_resume: Dictionary = DuelSnapshot.parse(resumed_snapshot, {1: 1000.0, 2: 1000.0})
	assert_false(parsed_resume.is_empty())
	var resume_seq: int = int(parsed_resume.get("seq", 0))
	for peer_id: int in [10, 30]:
		var resumed_call: Dictionary = _last_call(bridge, "match_resumed", peer_id)
		assert_false(resumed_call.is_empty(), "match_resumed sent to peer %d" % peer_id)
		assert_eq((resumed_call["room_state"] as Dictionary)["state"], &"in_match")
		var snap_call: Dictionary = _last_call(bridge, "room_snapshot", peer_id)
		assert_false(snap_call.is_empty(), "fresh snapshot sent to peer %d" % peer_id)
		var parsed_snap: Dictionary = DuelSnapshot.parse(snap_call["snapshot"], {1: 1000.0, 2: 1000.0})
		assert_eq(int(parsed_snap.get("seq", -1)), resume_seq)
	assert_true(_calls(bridge, "player_replaced_by_ai").is_empty())
	# Snapshots now route to the new peer id, never the old one.
	var before_advance_30: int = _calls(bridge, "room_snapshot", 30).size()
	sim.advance(0.1)
	assert_greater(float(_calls(bridge, "room_snapshot", 30).size()), float(before_advance_30))
	assert_true(_calls(bridge, "room_snapshot", 20).is_empty(), "old peer never receives snapshots")
	var latest: Dictionary = DuelSnapshot.parse(_last_call(bridge, "room_snapshot", 30)["snapshot"], {1: 1000.0, 2: 1000.0})
	assert_greater(float(int(latest["seq"])), float(resume_seq))
	# Reconnect tokens never leak into any client-bound payload.
	for entry: Dictionary in bridge.sent:
		if String(entry["kind"]) == "session_token":
			continue
		assert_false(str(entry["payload"]).contains(token_b), "token leaked in %s" % String(entry["kind"]))
		assert_false(str(entry["payload"]).contains(String(ctx["token_a"])), "token leaked in %s" % String(entry["kind"]))


func test_grace_expiry_triggers_ai_takeover_and_late_resume_rejected() -> void:
	var ctx: Dictionary = _start_duel()
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	var sim: DuelRoomSimulation = ctx["sim"] as DuelRoomSimulation
	var token_b: String = String(ctx["token_b"])
	assert_almost_eq(server.get_config().reconnect_grace_seconds, 60.0)
	server._on_peer_disconnected(20)
	assert_true(sim.is_paused())
	assert_eq(_last_call(bridge, "match_paused", 10)["pause_state"]["min_remaining_ms"], 60000)
	server.advance_server_time(59.9)
	assert_eq(server.get_pending_disconnect_count(), 1, "still inside the 60 s grace")
	assert_true(sim.is_paused())
	assert_true(_calls(bridge, "player_replaced_by_ai").is_empty())
	server.advance_server_time(0.2)
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_false(sim.is_paused(), "match continues with AI")
	assert_true(sim.is_ai_slot(2))
	var room: Dictionary = registry.get_room(room_id)
	assert_eq(room["state"], &"in_match")
	var ai_entry: Dictionary = room["players"][1]
	assert_true(ai_entry["is_ai"])
	assert_true(ai_entry["connected"])
	assert_eq(ai_entry["peer_id"], 0)
	assert_eq(ai_entry["name"], "AI \u00b7 Bob")
	assert_eq(room["players"][0]["name"], "Alice")
	assert_eq(registry.get_connected_peers(room_id), [10] as Array[int])
	assert_eq(registry.get_token_for_peer(10).length(), 32)
	assert_eq(registry.get_room_for_token(token_b), {})
	var takeover: Array[Dictionary] = _calls(bridge, "player_replaced_by_ai")
	assert_eq(takeover.size(), 1)
	assert_eq(int(takeover[0]["slot"]), 2)
	assert_eq(takeover[0]["player_name"], "AI \u00b7 Bob")
	var resumed: Dictionary = _last_call(bridge, "match_resumed", 10)
	assert_false(resumed.is_empty())
	var resumed_room: Dictionary = resumed["room_state"] as Dictionary
	assert_true(resumed_room["players"][1]["is_ai"])
	assert_eq(resumed_room["players"][1]["name"], "AI \u00b7 Bob")
	assert_true(_calls(bridge, "match_resumed", 20).is_empty())
	var snapshot_call: Dictionary = _last_call(bridge, "room_snapshot", 10)
	assert_false(snapshot_call.is_empty(), "fresh snapshot sent on takeover resume")
	assert_false(DuelSnapshot.parse(snapshot_call["snapshot"], {1: 1000.0, 2: 1000.0}).is_empty())
	assert_true(_calls(bridge, "room_snapshot", 20).is_empty())
	var count_10_before: int = _calls(bridge, "room_snapshot", 10).size()
	sim.advance(0.1)
	assert_greater(float(_calls(bridge, "room_snapshot", 10).size()), float(count_10_before))
	assert_true(_calls(bridge, "room_snapshot", 20).is_empty(), "AI slot receives no snapshots")
	# Late reconnect after takeover is rejected with reconnect_expired.
	bridge.register_peer(40)
	bridge.resume_session_requested.emit(40, token_b, "Bob")
	var late: Dictionary = _last_call(bridge, "resume_session_result", 40)
	assert_false(late["ok"])
	assert_eq(late["error_code"], ReconnectPolicy.REASON_RECONNECT_EXPIRED)
	assert_eq(late["message"], "Reconnect window expired. AI now controls your forces.")
	assert_eq(late["slot"], 0)
	assert_true((late["room_state"] as Dictionary).is_empty())
	assert_true((late["snapshot"] as Dictionary).is_empty())
	assert_eq(registry.get_room_id_for_peer(40), "")
	assert_true(sim.is_ai_slot(2))
	# The takeover AI actually plays: place its hero in engage range of the
	# idle human (maps are now 4x larger, so walking across the whole map would
	# dominate this reconnect-flow fixture) and confirm it attacks/damages.
	var hero_one: HeroEntity = sim.get_hero(1)
	var hero_two: HeroEntity = sim.get_hero(2)
	hero_two.global_position = hero_one.global_position + Vector3(2.0, 0.0, 0.0)
	sim.auto_tick = true
	var state_one: HeroState = hero_one.get_hero_state()
	var initial_health: float = state_one.get_current_health()
	var damaged: bool = await _wait_until(func() -> bool:
		return state_one.get_current_health() <= initial_health - 20.0
	, MAX_WAIT_FRAMES)
	sim.auto_tick = false
	assert_true(damaged, "AI-controlled slot should damage the remaining human")
	assert_false(registry.get_room(room_id).is_empty(), "match is still running after AI acts")


func test_double_disconnect_keeps_paused_until_both_resolved() -> void:
	var ctx: Dictionary = _start_duel(10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var sim: DuelRoomSimulation = ctx["sim"] as DuelRoomSimulation
	var token_a: String = String(ctx["token_a"])
	var token_b: String = String(ctx["token_b"])
	server._on_peer_disconnected(10)
	server._on_peer_disconnected(20)
	assert_eq(server.get_pending_disconnect_count(), 2)
	assert_true(sim.is_paused())
	assert_eq(_calls(bridge, "match_paused", 20).size(), 1, "second player saw the first pause")
	server.advance_server_time(0.4)
	bridge.register_peer(30)
	bridge.resume_session_requested.emit(30, token_a, "Alice")
	var first_resume: Dictionary = _last_call(bridge, "resume_session_result", 30)
	assert_true(first_resume["ok"])
	assert_eq(first_resume["slot"], 1)
	assert_false(DuelSnapshot.parse(first_resume["snapshot"], {1: 1000.0, 2: 1000.0}).is_empty())
	assert_eq(server.get_pending_disconnect_count(), 1)
	assert_true(sim.is_paused(), "still paused while the other seat is pending")
	assert_true(_calls(bridge, "match_resumed").is_empty())
	assert_true(_calls(bridge, "room_snapshot", 30).is_empty(), "no snapshot stream while still paused")
	var pause_to_30: Dictionary = _last_call(bridge, "match_paused", 30)
	assert_false(pause_to_30.is_empty())
	var paused_players: Array = pause_to_30["pause_state"]["players"] as Array
	assert_eq(paused_players.size(), 1)
	assert_eq(paused_players[0]["slot"], 2)
	assert_true(int(pause_to_30["pause_state"]["min_remaining_ms"]) <= 9600)
	bridge.register_peer(40)
	bridge.resume_session_requested.emit(40, token_b, "Bob")
	var second_resume: Dictionary = _last_call(bridge, "resume_session_result", 40)
	assert_true(second_resume["ok"])
	assert_eq(second_resume["slot"], 2)
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_false(sim.is_paused())
	assert_eq(sim.get_peer_for_slot(1), 30)
	assert_eq(sim.get_peer_for_slot(2), 40)
	for peer_id: int in [30, 40]:
		assert_false(_last_call(bridge, "match_resumed", peer_id).is_empty(), "match_resumed to %d" % peer_id)
		assert_false(_last_call(bridge, "room_snapshot", peer_id).is_empty(), "resume snapshot to %d" % peer_id)
	sim.advance(0.1)
	assert_false(_last_call(bridge, "room_snapshot", 30).is_empty())
	assert_false(_last_call(bridge, "room_snapshot", 40).is_empty())


func test_all_humans_gone_frees_room_and_simulation() -> void:
	var ctx: Dictionary = _start_duel(5.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	var token_a: String = String(ctx["token_a"])
	var token_b: String = String(ctx["token_b"])
	server._on_peer_disconnected(10)
	server._on_peer_disconnected(20)
	assert_eq(server.get_pending_disconnect_count(), 2)
	server.advance_server_time(5.1)
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_eq(registry.get_room_count(), 0, "room with no connected humans is freed")
	assert_eq(server.get_simulation_count(), 0)
	assert_null(server.get_simulation(room_id))
	assert_true(_calls(bridge, "player_replaced_by_ai").is_empty(), "nobody is left to notify")
	assert_true(_calls(bridge, "match_resumed").is_empty())
	server.advance_server_time(2.0)
	bridge.register_peer(50)
	bridge.resume_session_requested.emit(50, token_a, "Alice")
	var late_a: Dictionary = _last_call(bridge, "resume_session_result", 50)
	assert_false(late_a["ok"])
	assert_eq(late_a["error_code"], ReconnectPolicy.REASON_INVALID_TOKEN)
	assert_eq(registry.get_room_count(), 0)
	bridge.register_peer(51)
	bridge.resume_session_requested.emit(51, token_b, "Bob")
	var late_b: Dictionary = _last_call(bridge, "resume_session_result", 51)
	assert_false(late_b["ok"])
	assert_eq(registry.get_room_id_for_peer(51), "")


func test_explicit_leave_still_forfeits_and_cancels_deadlines() -> void:
	var ctx: Dictionary = _start_duel(10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	bridge.leave_room_requested.emit(20)
	assert_eq(registry.get_room(room_id)["state"], &"waiting")
	assert_eq((registry.get_room(room_id)["players"] as Array).size(), 1)
	assert_null(server.get_simulation(room_id), "explicit leave frees the simulation")
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_eq(_last_call(bridge, "room_left", 20)["reason"], &"left")
	var ended: Dictionary = _last_call(bridge, "room_match_ended", 10)
	assert_false(ended.is_empty())
	assert_eq(ended["winner_slot"], 1)
	assert_false(DuelSnapshot.parse(ended["final_snapshot"], {1: 1000.0, 2: 1000.0}).is_empty())
	assert_eq(_last_call(bridge, "room_updated", 10)["room_state"]["state"], &"waiting")
	# Explicit leave of the last connected human while the opponent is
	# disconnected forfeits nothing to anyone and frees the dead room.
	var ctx_b: Dictionary = _start_duel(10.0)
	var server_b: DedicatedServer = ctx_b["server"] as DedicatedServer
	var bridge_b: RecordingBridge = ctx_b["bridge"] as RecordingBridge
	var registry_b: RoomRegistry = ctx_b["registry"] as RoomRegistry
	var token_b: String = String(ctx_b["token_b"])
	server_b._on_peer_disconnected(20)
	assert_eq(server_b.get_pending_disconnect_count(), 1)
	server_b.advance_server_time(0.5)
	bridge_b.leave_room_requested.emit(10)
	assert_eq(registry_b.get_room_count(), 0)
	assert_eq(server_b.get_pending_disconnect_count(), 0)
	assert_eq(server_b.get_simulation_count(), 0)
	assert_eq(_last_call(bridge_b, "room_left", 10)["reason"], &"left")
	assert_true(_calls(bridge_b, "room_match_ended").is_empty())
	assert_true(_calls(bridge_b, "player_replaced_by_ai").is_empty())
	assert_true(_calls(bridge_b, "match_resumed").is_empty())
	bridge_b.register_peer(60)
	bridge_b.resume_session_requested.emit(60, token_b, "Bob")
	assert_false(_last_call(bridge_b, "resume_session_result", 60)["ok"])


func test_resume_rejections_invalid_already_in_room_and_not_running() -> void:
	var ctx: Dictionary = _start_duel(10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	var token_b: String = String(ctx["token_b"])
	bridge.register_peer(50)
	bridge.resume_session_requested.emit(50, "f".repeat(32), "Mallory")
	var unknown: Dictionary = _last_call(bridge, "resume_session_result", 50)
	assert_false(unknown["ok"])
	assert_eq(unknown["error_code"], ReconnectPolicy.REASON_INVALID_TOKEN)
	assert_eq(unknown["message"], "Reconnect token is invalid.")
	bridge.resume_session_requested.emit(50, "short", "Mallory")
	var short: Dictionary = _last_call(bridge, "resume_session_result", 50)
	assert_false(short["ok"])
	assert_eq(short["error_code"], ReconnectPolicy.REASON_INVALID_TOKEN)
	assert_eq(registry.get_room_id_for_peer(50), "")
	server._on_peer_disconnected(20)
	bridge.resume_session_requested.emit(10, token_b, "Bob")
	var busy: Dictionary = _last_call(bridge, "resume_session_result", 10)
	assert_false(busy["ok"])
	assert_eq(busy["error_code"], RoomRegistry.ERROR_ALREADY_IN_ROOM)
	assert_eq(registry.get_room_id_for_peer(10), room_id, "existing seat is not disturbed")
	registry.finish_match(room_id, 1)
	bridge.register_peer(61)
	bridge.resume_session_requested.emit(61, token_b, "Bob")
	var not_running: Dictionary = _last_call(bridge, "resume_session_result", 61)
	assert_false(not_running["ok"])
	assert_eq(not_running["error_code"], RoomRegistry.ERROR_NOT_FOUND)
	assert_eq(not_running["message"], "That match is no longer running.")
	assert_eq(registry.get_room_id_for_peer(61), "")


func _start_skirmish_four(grace: float = 10.0) -> Dictionary:
	var server := DedicatedServer.new()
	server.auto_start_network = false
	var bridge := RecordingBridge.new()
	bridge.name = "Bridge"
	server.add_child(bridge)
	add_root_node(server)
	server.get_config().reconnect_grace_seconds = grace
	for peer_id: int in [10, 20, 30]:
		bridge.register_peer(peer_id)
		bridge.hello_received.emit(peer_id, "P%d" % peer_id)
	bridge.create_room_requested.emit(10, "Skirmish")
	var registry: RoomRegistry = server.get_room_registry()
	var room_id: String = registry.get_room_id_for_peer(10)
	bridge.room_settings_requested.emit(10, {
		"map_size": "four", "seed": 7, "team_mode": "ffa",
		"fog_of_war_enabled": true, "slots": {4: {"kind": "ai"}},
	})
	bridge.join_room_requested.emit(20, room_id)
	bridge.join_room_requested.emit(30, room_id)
	var token_c: String = registry.get_token_for_peer(30)
	bridge.ready_requested.emit(10, true)
	bridge.ready_requested.emit(20, true)
	bridge.ready_requested.emit(30, true)
	bridge.sent.clear()
	return {
		"server": server, "bridge": bridge, "registry": registry, "room_id": room_id,
		"sim": server.get_skirmish_simulation(room_id), "token_c": token_c,
		"token_a": registry.get_token_for_peer(10), "token_b": registry.get_token_for_peer(20),
	}


func test_skirmish_slot_three_disconnect_reconnects_with_fog_filtered_snapshot() -> void:
	var ctx: Dictionary = _start_skirmish_four(10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	var sim: SkirmishRoomSimulation = ctx["sim"] as SkirmishRoomSimulation
	var token_c: String = String(ctx["token_c"])
	assert_not_null(sim, "4-seat skirmish room uses SkirmishRoomSimulation")
	if sim == null:
		return
	assert_eq(registry.get_room(room_id)["state"], &"in_match")
	# Initial streaming: peer 30 (slot 3) gets compact envelopes tagged viewer 3.
	sim.advance(0.1)
	assert_greater(float(_calls(bridge, "room_snapshot", 30).size()), 0.0, "slot 3 receives compact frames")
	var env30: Dictionary = _last_call(bridge, "room_snapshot", 30)["snapshot"] as Dictionary
	var hdr30: Dictionary = SkirmishWire.validate_envelope(env30)
	assert_false(hdr30.is_empty(), "streamed frame is a strict compact envelope")
	assert_eq(int(hdr30["viewer"]), 3)
	# Transport drop of slot 3 pauses the skirmish room and reserves the seat.
	server._on_peer_disconnected(30)
	assert_true(sim.is_paused())
	assert_eq(server.get_pending_disconnect_count(), 1)
	assert_true(server.is_room_waiting_for_reconnect(room_id))
	assert_eq(registry.get_room(room_id)["state"], &"in_match")
	assert_eq(registry.get_connected_peers(room_id), [10, 20] as Array[int])
	assert_false(_calls(bridge, "match_paused", 10).is_empty())
	assert_false(_calls(bridge, "match_paused", 20).is_empty())
	var paused_c: int = _calls(bridge, "room_snapshot", 30).size()
	for _step: int in range(5):
		sim.advance(0.05)
	assert_eq(_calls(bridge, "room_snapshot", 30).size(), paused_c, "paused skirmish sim emits no frames")
	assert_true(_calls(bridge, "room_match_ended").is_empty(), "disconnect must not forfeit slot 3")
	# Resume on a fresh peer within grace: rebind slot 3 + filtered full snapshot.
	bridge.register_peer(33)
	bridge.resume_session_requested.emit(33, token_c, "Gamma Reborn")
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_false(sim.is_paused())
	assert_eq(sim.get_peer_for_slot(3), 33)
	assert_eq(sim.get_slot_for_peer(33), 3)
	assert_eq(sim.get_slot_for_peer(30), 0)
	assert_eq(registry.get_slot_for_peer(33), 3)
	var result: Dictionary = _last_call(bridge, "resume_session_result", 33)
	assert_true(result["ok"], "slot 3 resume accepted")
	assert_eq(result["slot"], 3)
	var resumed_state: Dictionary = result["room_state"] as Dictionary
	assert_eq(resumed_state["state"], &"in_match")
	var slot3_player: Dictionary = {}
	for raw: Variant in resumed_state["players"] as Array:
		if int((raw as Dictionary).get("slot", 0)) == 3:
			slot3_player = raw as Dictionary
	assert_eq(int(slot3_player.get("peer_id", 0)), 33)
	assert_eq(String(slot3_player.get("name", "")), "Gamma Reborn")
	assert_true(bool(slot3_player.get("connected", false)))
	var resume_snapshot: Dictionary = result["snapshot"] as Dictionary
	var parsed_resume: Dictionary = SkirmishSnapshot.parse(resume_snapshot)
	assert_false(parsed_resume.is_empty(), "resume snapshot is a strict legacy skirmish full snapshot")
	var resume_seq: int = int(parsed_resume["seq"])
	# Fog on + FFA: slot 3's full snapshot carries only its own entities; players are global.
	assert_true((parsed_resume["entities"] as Array).size() >= 4, "own units + town center present")
	for raw: Variant in parsed_resume["entities"] as Array:
		assert_eq(int((raw as Dictionary)["owner"]), 3, "fog-filtered resume snapshot hides other players")
	var resume_players: Dictionary = parsed_resume["players"] as Dictionary
	assert_true(resume_players.has(1) and resume_players.has(2) and resume_players.has(4))
	# Remaining humans + reconnected peer get match_resumed; skirmish requests keyframes
	# instead of broadcasting one unfiltered legacy snapshot.
	for peer_id: int in [10, 20, 33]:
		assert_false(_last_call(bridge, "match_resumed", peer_id).is_empty(), "match_resumed sent to peer %d" % peer_id)
	assert_true(_calls(bridge, "room_snapshot", 33).is_empty(), "no immediate legacy broadcast on skirmish resume")
	var before_33: int = _calls(bridge, "room_snapshot", 33).size()
	sim.advance(0.05)
	var calls_33: Array[Dictionary] = _calls(bridge, "room_snapshot", 33)
	assert_greater(float(calls_33.size()), float(before_33), "compact stream resumes to new peer 33")
	assert_eq(_calls(bridge, "room_snapshot", 30).size(), paused_c, "old peer 30 never receives frames after resume")
	var first_env33: Dictionary = calls_33[before_33]["snapshot"] as Dictionary
	var hdr33: Dictionary = SkirmishWire.validate_envelope(first_env33)
	assert_false(hdr33.is_empty())
	assert_false(bool(hdr33["delta"]), "first frame after reconnect is a full keyframe")
	assert_eq(int(hdr33["viewer"]), 3)
	assert_eq(int(hdr33["seq"]), resume_seq + 1)
	assert_eq(int(hdr33["base_seq"]), 0)
	# Other viewers keep their own viewer-tagged frames across the reconnect.
	var hdr10: Dictionary = SkirmishWire.validate_envelope(_last_call(bridge, "room_snapshot", 10)["snapshot"] as Dictionary)
	var hdr20: Dictionary = SkirmishWire.validate_envelope(_last_call(bridge, "room_snapshot", 20)["snapshot"] as Dictionary)
	assert_eq(int(hdr10["viewer"]), 1)
	assert_eq(int(hdr20["viewer"]), 2)
	# Reconnect tokens never leak into client-bound payloads.
	for entry: Dictionary in bridge.sent:
		if String(entry["kind"]) == "session_token":
			continue
		assert_false(str(entry["payload"]).contains(token_c), "token leaked in %s" % String(entry["kind"]))


func test_skirmish_three_humans_explicit_leave_reports_result_to_all_remaining() -> void:
	var ctx: Dictionary = _start_skirmish_four(10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var room_id: String = String(ctx["room_id"])
	var sim: SkirmishRoomSimulation = ctx["sim"] as SkirmishRoomSimulation
	assert_not_null(sim)
	if sim == null:
		return
	sim.advance(0.1)
	assert_true(_calls(bridge, "room_match_ended").is_empty())
	# Peer 20 (slot 2) explicitly leaves mid-match -> forfeit to slot 1.
	bridge.leave_room_requested.emit(20)
	assert_eq(registry.get_room(room_id)["state"], &"waiting", "room returns to waiting after forfeit")
	assert_null(server.get_skirmish_simulation(room_id), "simulation released after forfeit")
	assert_eq(registry.get_room_id_for_peer(20), "", "leaver removed from room")
	# Both remaining humans (winner slot 1 and third human slot 3) receive the
	# result with their own fog-filtered final snapshot.
	assert_true(_calls(bridge, "room_match_ended", 20).is_empty(), "leaver receives no result RPC")
	var winner_results: Array[Dictionary] = _calls(bridge, "room_match_ended", 10)
	var third_results: Array[Dictionary] = _calls(bridge, "room_match_ended", 30)
	assert_eq(winner_results.size(), 1, "remaining human 1 receives match result")
	assert_eq(third_results.size(), 1, "remaining human 3 receives match result even though it is not the forfeit winner")
	for entry: Dictionary in [winner_results[0], third_results[0]]:
		assert_eq(int(entry["winner_slot"]), 1, "consistent winner slot across remaining peers")
	var winner_final: Dictionary = SkirmishSnapshot.parse(winner_results[0]["final_snapshot"] as Dictionary)
	var third_final: Dictionary = SkirmishSnapshot.parse(third_results[0]["final_snapshot"] as Dictionary)
	assert_false(winner_final.is_empty(), "winner final snapshot is a strict legacy skirmish snapshot")
	assert_false(third_final.is_empty(), "third human final snapshot is a strict legacy skirmish snapshot")
	assert_true((winner_final["entities"] as Array).size() >= 4)
	assert_true((third_final["entities"] as Array).size() >= 4)
	for raw: Variant in winner_final["entities"] as Array:
		assert_eq(int((raw as Dictionary)["owner"]), 1, "winner final snapshot stays fog-filtered (own entities only, FFA)")
	for raw: Variant in third_final["entities"] as Array:
		assert_eq(int((raw as Dictionary)["owner"]), 3, "third human final snapshot stays fog-filtered for its own viewer")
	var winner_players: Dictionary = winner_final["players"] as Dictionary
	assert_true(winner_players.has(1) and winner_players.has(2) and winner_players.has(3) and winner_players.has(4), "final snapshot keeps global players")
	# Remaining peers also receive room_updated returning to waiting.
	for peer_id: int in [10, 30]:
		var updated: Dictionary = _last_call(bridge, "room_updated", peer_id)
		assert_false(updated.is_empty(), "room_updated sent to peer %d" % peer_id)
		assert_eq((updated["room_state"] as Dictionary)["state"], &"waiting")
		assert_true(_last_call(bridge, "match_resumed", peer_id).is_empty(), "no pause/resume on explicit leave")
	# Winner peer (10) stays host/owner after the leaver is removed.
	assert_eq(int(registry.get_host_peer_id(room_id)), 10)
	assert_eq(registry.get_slot_for_peer(30), 3)
