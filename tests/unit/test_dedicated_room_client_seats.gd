extends "res://tests/framework/test_case.gd"
## Seat-agnostic DedicatedRoomClient / DedicatedConnectionState tests:
## room context for 2..8 seats, snapshot acceptance for duel (legacy),
## skirmish legacy full (resume/final) and compact skirmish envelopes, and
## reconnect/resume for skirmish slot 3+ while keeping duel behavior intact.

const ROOM_ID: String = "room-seats"
const VALID_TOKEN: String = "0123456789abcdef0123456789abcdef"


class FakeSeatBridge extends DedicatedServerBridge:
	var chat_history_requests: int = 0

	func is_connected_client() -> bool:
		return true

	func request_chat_history() -> Error:
		chat_history_requests += 1
		return OK


func _room_state(room_id: String = ROOM_ID, seat_count: int = 6, state: StringName = &"in_match") -> Dictionary:
	var players: Array = []
	for slot: int in range(1, seat_count + 1):
		players.append({
			"peer_id": 100 + slot, "name": "P%d" % slot, "slot": slot,
			"ready": true, "connected": true, "is_ai": false,
		})
	return {
		"room_id": room_id, "name": "Seats", "mode": &"skirmish",
		"max_players": 8, "state": state, "players": players,
		"owner_peer_id": 101, "host_peer_id": 101,
		"roster": {"size_id": "four", "seed": 7, "team_mode": "ffa", "slots": []},
	}


func _make_client() -> Dictionary:
	var bridge := FakeSeatBridge.new()
	bridge.name = "Bridge"
	add_root_node(bridge)
	var client := DedicatedRoomClient.new()
	var log: Dictionary = {
		"accepted": [], "resumed": [], "reconnect_failed": [], "state_changes": 0,
	}
	client.snapshot_accepted.connect(func(room_id: String, parsed: Dictionary) -> void:
		log["accepted"].append({"room_id": room_id, "snapshot": parsed})
	)
	client.resumed_from_reconnect.connect(func(snapshot: Dictionary) -> void:
		log["resumed"].append(snapshot)
	)
	client.reconnect_failed.connect(func(reason: StringName, message: String) -> void:
		log["reconnect_failed"].append({"reason": reason, "message": message})
	)
	client.state_changed.connect(func() -> void: log["state_changes"] += 1)
	client.configure(bridge)
	return {"bridge": bridge, "client": client, "log": log}


func _skirmish_legacy(seq: int, owner_ids: Array[int], viewer_owner: int = 3) -> Dictionary:
	var players: Dictionary = {}
	for pid: int in range(1, 9):
		players[pid] = SkirmishSnapshot.make_player_entry(
			200, 100, 50, 100, &"age.outpost", pid * 10, false
		)
	var entities: Array = []
	for index: int in range(owner_ids.size()):
		var owner_id: int = owner_ids[index]
		entities.append(SkirmishSnapshot.make_entity_entry(
			owner_id * 100 + index, &"unit" if index > 0 else &"building", owner_id,
			&"unit.worker" if index > 0 else &"building.town_center",
			Vector3(float(index), 0.0, float(owner_id)), 80.0, 100.0, &"idle", 1.0
		))
	if viewer_owner <= 0:
		return SkirmishSnapshot.build(seq, seq, float(seq) * 0.1, players, entities)
	return SkirmishSnapshot.build(seq, seq, float(seq) * 0.1, players, entities)


func _compact_envelopes(seq: int, viewer: int, x: float = 1.0, base_state: Dictionary = {}, base_seq: int = 0) -> Array[Dictionary]:
	var state: Dictionary = {
		"players": {3: {"wood": 123, "stone": 100, "gold": 50, "food": 100, "age": &"age.outpost", "score": 30, "eliminated": false}},
		"entities": {
			301: {
				"id": 301, "kind": &"unit", "owner": 3, "def_id": &"unit.worker",
				"x": x, "y": 0.0, "z": 2.0, "health": 78.0, "max_health": 100.0,
				"state": &"move", "construction": 1.0,
			},
		},
		"sites": {},
	}
	var meta: Dictionary = {
		"seq": seq, "tick": seq, "elapsed": float(seq) * 0.05, "viewer": viewer,
		"base_seq": base_seq, "has_winner": false, "winner_player": 0, "winner_team": 0,
		"territory": false, "resource_upserts": [], "resource_removals": [],
	}
	return SkirmishWire.encode(meta, state, base_state)


func _duel_snapshot(seq: int) -> Dictionary:
	return DuelSnapshot.build(seq, [
		DuelSnapshot.make_hero_entry(1, Vector3(0.0, 0.0, 0.0), 0.0, 100.0),
		DuelSnapshot.make_hero_entry(2, Vector3(2.0, 0.0, 1.0), 0.5, 100.0),
	])


func test_connection_state_room_context_supports_eight_seats() -> void:
	DedicatedConnectionState.reset()
	assert_false(DedicatedConnectionState.has_room_context())
	for slot: int in [1, 2, 3, 4, 5, 6, 7, 8]:
		var input: Dictionary = {"room_id": "room-%d" % slot, "state": &"in_match"}
		DedicatedConnectionState.remember_room(input, slot)
		assert_true(DedicatedConnectionState.has_room_context(), "slot %d room context valid" % slot)
		assert_eq(DedicatedConnectionState.local_slot, slot, "slot %d preserved" % slot)
		assert_eq(DedicatedConnectionState.room_id, "room-%d" % slot)
		assert_true(DedicatedConnectionState.connected_before_scene_change)
		input["room_id"] = "mutated"
		assert_eq(DedicatedConnectionState.room_id, "room-%d" % slot, "remember_room copies room_id/state")
	DedicatedConnectionState.remember_room({"room_id": "room-high", "state": &"in_match"}, 9)
	assert_eq(DedicatedConnectionState.local_slot, 8, "slot clamps to MAX_SLOTS (8)")
	DedicatedConnectionState.remember_room({"room_id": "room-zero", "state": &"waiting"}, 0)
	assert_false(DedicatedConnectionState.has_room_context(), "slot 0 is not a valid context")
	DedicatedConnectionState.remember_room({"room_id": "", "state": &"waiting"}, 4)
	assert_false(DedicatedConnectionState.has_room_context(), "empty room id is not a valid context")
	DedicatedConnectionState.remember_room({"room_id": "room-3", "state": &"in_match"}, 3)
	DedicatedConnectionState.reset()
	assert_false(DedicatedConnectionState.has_room_context())
	assert_eq(DedicatedConnectionState.local_slot, 0)
	assert_eq(DedicatedConnectionState.room_id, "")


func test_room_client_accepts_duel_legacy_skirmish_and_compact_envelopes() -> void:
	DedicatedConnectionState.reset()
	var setup: Dictionary = _make_client()
	var bridge: FakeSeatBridge = setup["bridge"] as FakeSeatBridge
	var client: DedicatedRoomClient = setup["client"] as DedicatedRoomClient
	var log: Dictionary = setup["log"] as Dictionary
	var state: Dictionary = _room_state(ROOM_ID, 6)
	bridge.room_joined_received.emit(state, 5)
	assert_eq(client.get_local_slot(), 5, "room join accepts slot 5")
	assert_eq(client.get_phase(), DedicatedRoomClient.Phase.IN_ROOM)
	bridge.match_started_received.emit(5, state)
	assert_eq(client.get_phase(), DedicatedRoomClient.Phase.IN_MATCH)
	assert_eq(client.get_local_slot(), 5)
	# Legacy duel snapshot (2 heroes) still accepted.
	bridge.snapshot_received.emit(ROOM_ID, _duel_snapshot(3))
	assert_eq(client.get_last_snapshot_seq(), 3)
	assert_true(client.get_last_snapshot().has("heroes"), "duel snapshot stored")
	assert_eq((log["accepted"] as Array).size(), 1)
	# Legacy full skirmish snapshot (resume/final format) accepted and stored.
	var legacy: Dictionary = _skirmish_legacy(4, [3, 3, 3])
	bridge.snapshot_received.emit(ROOM_ID, legacy)
	assert_eq(client.get_last_snapshot_seq(), 4)
	assert_eq(client.get_last_snapshot()["kind"], "skirmish")
	assert_eq((client.get_last_snapshot()["entities"] as Array).size(), 3)
	assert_eq((log["accepted"] as Array).size(), 2)
	# Stale/duplicate skirmish snapshot ignored.
	bridge.snapshot_received.emit(ROOM_ID, legacy)
	assert_eq((log["accepted"] as Array).size(), 2)
	# Compact skirmish envelopes accepted as validated header summaries.
	var compact: Array[Dictionary] = _compact_envelopes(5, 5)
	assert_false(compact.is_empty())
	bridge.snapshot_received.emit(ROOM_ID, compact[0])
	assert_eq(client.get_last_snapshot_seq(), 5)
	var summary: Dictionary = client.get_last_snapshot()
	assert_eq(summary["kind"], "skirmish2")
	assert_eq(int(summary["seq"]), 5)
	assert_eq(int(summary["viewer"]), 5)
	assert_false(bool(summary["delta"]))
	assert_false(summary.has("payload"), "compact payload bytes are not retained by DedicatedRoomClient")
	assert_less_equal(float(summary.keys().size()), 12.0)
	assert_eq((log["accepted"] as Array).size(), 3)
	# Duplicate compact frame ignored; malformed compact frame rejected.
	bridge.snapshot_received.emit(ROOM_ID, compact[0])
	assert_eq((log["accepted"] as Array).size(), 3)
	var malformed: Dictionary = compact[0].duplicate(true)
	var bad_frame: PackedByteArray = malformed["f"] as PackedByteArray
	bad_frame[1] = 99
	malformed["f"] = bad_frame
	bridge.snapshot_received.emit(ROOM_ID, malformed)
	assert_eq(client.get_last_snapshot_seq(), 5, "malformed compact envelope rejected")
	# Compact delta summary carries base_seq/delta flag.
	var base_state: Dictionary = {
		"players": {3: {"wood": 123, "stone": 100, "gold": 50, "food": 100, "age": &"age.outpost", "score": 30, "eliminated": false}},
		"entities": {301: {"id": 301, "kind": &"unit", "owner": 3, "def_id": &"unit.worker", "x": 1.0, "y": 0.0, "z": 2.0, "health": 78.0, "max_health": 100.0, "state": &"move", "construction": 1.0}},
		"sites": {},
	}
	var delta: Array[Dictionary] = _compact_envelopes(6, 5, 2.5, base_state, 5)
	bridge.snapshot_received.emit(ROOM_ID, delta[0])
	assert_eq(client.get_last_snapshot_seq(), 6)
	var delta_summary: Dictionary = client.get_last_snapshot()
	assert_true(bool(delta_summary["delta"]))
	assert_eq(int(delta_summary["base_seq"]), 5)
	# Wrong room id / unknown format still rejected.
	bridge.snapshot_received.emit("other-room", _duel_snapshot(7))
	bridge.snapshot_received.emit(ROOM_ID, {"kind": "bogus", "seq": 8})
	assert_eq(client.get_last_snapshot_seq(), 6)
	assert_eq((log["accepted"] as Array).size(), 4)


func test_room_client_resume_reconnect_supports_slot3_to_8() -> void:
	DedicatedConnectionState.reset()
	for slot: int in [3, 8]:
		var setup: Dictionary = _make_client()
		var bridge: FakeSeatBridge = setup["bridge"] as FakeSeatBridge
		var client: DedicatedRoomClient = setup["client"] as DedicatedRoomClient
		var log: Dictionary = setup["log"] as Dictionary
		var state: Dictionary = _room_state(ROOM_ID, 8)
		bridge.room_joined_received.emit(state, slot)
		bridge.match_started_received.emit(slot, state)
		bridge.session_token_received.emit(VALID_TOKEN)
		assert_true(client._can_auto_reconnect(), "slot %d may auto-reconnect" % slot)
		var before_compact: Array[Dictionary] = _compact_envelopes(2, slot, 1.5)
		bridge.snapshot_received.emit(ROOM_ID, before_compact[0])
		assert_eq(client.get_last_snapshot_seq(), 2)
		# Transport drop -> auto reconnect state, then server resume result.
		client._begin_reconnect()
		assert_true(client.is_reconnecting(), "slot %d reconnecting" % slot)
		assert_eq(client.get_resume_status(), &"reconnecting")
		# Resume snapshot: legacy full skirmish filtered for the viewer (own only).
		var resume_snapshot: Dictionary = _skirmish_legacy(10, [slot, slot, slot], slot)
		bridge.resume_session_result_received.emit(true, state, slot, resume_snapshot, &"", "")
		assert_false(client.is_reconnecting(), "slot %d resumed" % slot)
		assert_eq(client.get_resume_status(), &"resumed")
		assert_eq(client.get_phase(), DedicatedRoomClient.Phase.IN_MATCH)
		assert_eq(client.get_local_slot(), slot)
		assert_eq(client.get_last_snapshot_seq(), 10, "resume snapshot sequence applied")
		var stored_resume: Dictionary = client.get_last_resume_snapshot()
		assert_false(stored_resume.is_empty(), "slot %d keeps skirmish resume snapshot" % slot)
		assert_eq(stored_resume["kind"], "skirmish")
		assert_eq(int(stored_resume["seq"]), 10)
		assert_eq((stored_resume["entities"] as Array).size(), 3)
		assert_true((stored_resume["players"] as Dictionary).has(1), "global player state present")
		assert_eq((log["resumed"] as Array).size(), 1, "resumed_from_reconnect emitted once")
		assert_eq(((log["resumed"] as Array)[0] as Dictionary)["kind"], "skirmish")
		# Next compact keyframe (seq 11) continues streaming after the resume.
		var next_frame: Array[Dictionary] = _compact_envelopes(11, slot, 3.0)
		bridge.snapshot_received.emit(ROOM_ID, next_frame[0])
		assert_eq(client.get_last_snapshot_seq(), 11)
		assert_eq(client.get_last_snapshot()["kind"], "skirmish2")
	# Invalid seat numbers in a resume result are rejected (still reconnecting).
	var bad_setup: Dictionary = _make_client()
	var bad_bridge: FakeSeatBridge = bad_setup["bridge"] as FakeSeatBridge
	var bad_client: DedicatedRoomClient = bad_setup["client"] as DedicatedRoomClient
	var bad_log: Dictionary = bad_setup["log"] as Dictionary
	var bad_state: Dictionary = _room_state(ROOM_ID, 8)
	bad_bridge.room_joined_received.emit(bad_state, 4)
	bad_bridge.match_started_received.emit(4, bad_state)
	bad_bridge.session_token_received.emit(VALID_TOKEN)
	bad_client._begin_reconnect()
	bad_bridge.resume_session_result_received.emit(true, bad_state, 9, _skirmish_legacy(5, [4, 4]), &"", "")
	assert_true(bad_client.is_reconnecting(), "slot 9 resume rejected")
	assert_true(bad_client.get_last_resume_snapshot().is_empty())
	assert_true((bad_log["resumed"] as Array).is_empty())
	assert_eq(bad_client.get_resume_status(), &"reconnecting")


func test_restore_room_context_supports_slots_1_to_8_and_rejects_invalid() -> void:
	DedicatedConnectionState.reset()
	for slot: int in [1, 3, 5, 8]:
		var setup: Dictionary = _make_client()
		var bridge: FakeSeatBridge = setup["bridge"] as FakeSeatBridge
		var client: DedicatedRoomClient = setup["client"] as DedicatedRoomClient
		DedicatedConnectionState.remember_room(_room_state(ROOM_ID, 8), slot)
		DedicatedConnectionState.remember_token(VALID_TOKEN)
		client.restore_room_context(DedicatedConnectionState.room_state, slot)
		assert_eq(client.get_local_slot(), slot, "restore accepts slot %d" % slot)
		assert_eq(client.get_phase(), DedicatedRoomClient.Phase.IN_MATCH)
		assert_eq(client.get_room_id(), ROOM_ID)
		assert_eq(client.get_reconnect_token(), VALID_TOKEN, "token restored from connection state")
		assert_eq(bridge.chat_history_requests, 1, "restored context refreshes chat history")
	# Invalid slots and empty state are ignored without mutating the client.
	var bad_setup: Dictionary = _make_client()
	var bad_client: DedicatedRoomClient = bad_setup["client"] as DedicatedRoomClient
	var bad_bridge: FakeSeatBridge = bad_setup["bridge"] as FakeSeatBridge
	bad_client.restore_room_context(_room_state(ROOM_ID, 8), 0)
	bad_client.restore_room_context(_room_state(ROOM_ID, 8), 9)
	bad_client.restore_room_context({}, 3)
	assert_eq(bad_client.get_local_slot(), 0)
	assert_eq(bad_client.get_room_id(), "")
	assert_eq(bad_client.get_phase(), DedicatedRoomClient.Phase.DISCONNECTED)
	assert_eq(bad_bridge.chat_history_requests, 0)
	# Duel 2-seat context still works unchanged (phase in_room for waiting).
	var duel_setup: Dictionary = _make_client()
	var duel_client: DedicatedRoomClient = duel_setup["client"] as DedicatedRoomClient
	var duel_state: Dictionary = _room_state("room-duel", 2, &"in_match")
	duel_client.restore_room_context(duel_state, 2)
	assert_eq(duel_client.get_local_slot(), 2)
	assert_eq(duel_client.get_phase(), DedicatedRoomClient.Phase.IN_MATCH)
	# Context-aware slot updates while a handed-off room context is active.
	var ctx_setup: Dictionary = _make_client()
	var ctx_bridge: FakeSeatBridge = ctx_setup["bridge"] as FakeSeatBridge
	var ctx_client: DedicatedRoomClient = ctx_setup["client"] as DedicatedRoomClient
	DedicatedConnectionState.reset()
	DedicatedConnectionState.remember_room(_room_state("room-ctx", 8), 6)
	DedicatedConnectionState.remember_token(VALID_TOKEN)
	ctx_client.restore_room_context(DedicatedConnectionState.room_state, 6)
	ctx_bridge.match_started_received.emit(6, _room_state("room-ctx", 8))
	assert_eq(DedicatedConnectionState.local_slot, 6, "match start keeps remembered slot 6")
	var updated_state: Dictionary = _room_state("room-ctx", 8)
	updated_state["host_peer_id"] = 106
	ctx_bridge.room_joined_received.emit(updated_state, 7)
	assert_eq(ctx_client.get_local_slot(), 7)
	assert_eq(DedicatedConnectionState.local_slot, 7, "room join updates remembered slot for 2..8 seats")
	assert_eq(DedicatedConnectionState.room_id, "room-ctx")
	DedicatedConnectionState.reset()
