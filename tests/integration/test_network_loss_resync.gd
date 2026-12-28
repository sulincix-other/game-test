extends "res://tests/framework/test_case.gd"
## Deterministic packet-loss / latency / resync resilience tests (no real
## network, no sleeps): drops, duplicates, reordering, truncated chunk streams,
## dropped ACKs, missing delta baselines, keyframe recovery, strict rejection of
## trailing/bad detail bytes and multi-viewer convergence to authoritative
## fog-filtered snapshots.

const ROOM_ID: String = "room-loss"


class LossyBridge extends DedicatedServerBridge:
	var slot: int = 0
	var sim: SkirmishRoomSimulation = null
	var deliver_ack_to_sim: bool = true
	var deliver_resync_to_sim: bool = true
	var sent_acks: Array[int] = []
	var sent_resyncs: Array[String] = []
	var sent_commands: Array[Dictionary] = []

	func is_connected_client() -> bool:
		return true

	func request_skirmish_ack(room_id: String, seq: int) -> Error:
		if room_id.is_empty() or seq <= 0 or seq > SkirmishSnapshot.MAX_ID:
			return ERR_INVALID_PARAMETER
		sent_acks.append(seq)
		if deliver_ack_to_sim and sim != null and is_instance_valid(sim):
			sim.handle_ack(slot, seq)
		return OK

	func request_skirmish_resync(room_id: String) -> Error:
		if room_id.is_empty():
			return ERR_INVALID_PARAMETER
		sent_resyncs.append(room_id)
		if deliver_resync_to_sim and sim != null and is_instance_valid(sim):
			sim.handle_resync(slot)
		return OK

	func request_skirmish_command(request: Dictionary) -> Error:
		var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
		if safe.is_empty():
			return ERR_INVALID_PARAMETER
		sent_commands.append(safe)
		return OK


func _room_state() -> Dictionary:
	var slots: Array = []
	for index: int in range(1, 9):
		slots.append({
			"kind": "human" if index <= 4 else "closed", "peer_id": 100 * index if index <= 4 else 0,
			"name": "P%d" % index if index <= 4 else "", "nation_id": "",
			"team_id": index, "ready": false,
		})
	var players: Array = []
	for index: int in range(1, 5):
		players.append({"peer_id": 100 * index, "name": "P%d" % index, "slot": index, "ready": true, "connected": true, "is_ai": false})
	return {
		"room_id": ROOM_ID, "name": "Loss", "mode": &"skirmish", "max_players": 4,
		"state": &"in_match", "players": players, "owner_peer_id": 100, "host_peer_id": 100,
		"roster": {"size_id": "four", "seed": 7, "team_mode": "ffa", "slots": slots},
	}


func _make_client(slot: int, sim: SkirmishRoomSimulation = null) -> Dictionary:
	var bridge := LossyBridge.new()
	bridge.name = "LossyBridge%d" % slot
	bridge.slot = slot
	bridge.sim = sim
	add_root_node(bridge)
	var client := SkirmishRoomClient.new()
	var log: Dictionary = {"snapshots": [], "finished": [], "feedback": []}
	client.snapshot_accepted.connect(func(snapshot: Dictionary) -> void: (log["snapshots"] as Array).append(snapshot.duplicate(true)))
	client.match_finished.connect(func(winner: int, team: int, snapshot: Dictionary) -> void:
		(log["finished"] as Array).append({"winner": winner, "team": team, "snapshot": snapshot})
	)
	client.feedback_received.connect(func(message: String, is_error: bool) -> void:
		(log["feedback"] as Array).append({"message": message, "is_error": is_error})
	)
	client.configure(bridge)
	var state: Dictionary = _room_state()
	bridge.room_joined_received.emit(state, slot)
	bridge.match_started_received.emit(slot, state)
	return {"bridge": bridge, "client": client, "log": log}


func _make_sim() -> Dictionary:
	var roster: MatchRoster = MatchRoster.create_lobby(100, "P1", MapSizePreset.ID_FOUR)
	roster.set_seed(7)
	for slot: int in range(2, 5):
		roster.set_player_kind(slot, MatchRoster.KIND_HUMAN, 100 * slot, "P%d" % slot)
	roster.apply_team_mode(MatchRoster.TEAM_MODE_FFA)
	var sim := SkirmishRoomSimulation.new()
	sim.name = "LossSim"
	add_root_node(sim)
	var capture: Dictionary = {"frames": [], "events": [], "finished": [], "feedback": []}
	sim.configure(
		ROOM_ID, {1: 100, 2: 200, 3: 300, 4: 400}, roster,
		func(_rid: String, by_slot: Dictionary) -> void:
			(capture["frames"] as Array).append(by_slot.duplicate(true)),
		func(_rid: String, batches: Dictionary) -> void: (capture["events"] as Array).append(batches.duplicate(true)),
		func(_rid: String, winner: int, final_snapshot: Dictionary) -> void:
			(capture["finished"] as Array).append({"winner": winner, "final": final_snapshot}),
		func(peer: int, message: String, is_error: bool) -> void:
			(capture["feedback"] as Array).append({"peer": peer, "message": message, "is_error": is_error}),
		{"fog_of_war_enabled": true, "heroes_enabled": false, "territory_enabled": false}
	)
	return {"sim": sim, "roster": roster, "capture": capture}


func _latest_frames(capture: Dictionary, slot: int) -> Array:
	var history: Array = capture["frames"] as Array
	if history.is_empty():
		return []
	var by_slot: Dictionary = (history[history.size() - 1] as Dictionary)
	if not by_slot.has(slot):
		return []
	return by_slot[slot] as Array


func _deliver(bridge: LossyBridge, envelopes: Array) -> void:
	for raw: Variant in envelopes:
		bridge.snapshot_received.emit(ROOM_ID, raw as Dictionary)


func _frame_meta(envelopes: Array) -> Dictionary:
	if envelopes.is_empty():
		return {}
	return SkirmishWire.validate_envelope(envelopes[0])


func _assert_mirror_matches_world(client: SkirmishRoomClient, world: SkirmishWorld, roster: MatchRoster, slot: int, label: String) -> void:
	var snapshot: Dictionary = client.get_last_snapshot()
	assert_false(snapshot.is_empty(), label + ": snapshot not empty")
	var expected: Dictionary = SkirmishInterest.build_state(world, roster, slot)
	var expected_entities: Dictionary = expected["entities"] as Dictionary
	var expected_ids: Array = expected_entities.keys()
	expected_ids.sort()
	var actual_entities: Array = snapshot.get("entities", []) as Array
	var actual_ids: Array = []
	for raw: Variant in actual_entities:
		actual_ids.append(int((raw as Dictionary)["id"]))
	actual_ids.sort()
	assert_eq(actual_ids, expected_ids, label + ": mirror entity ids converge to authoritative fog state")
	for raw: Variant in actual_entities:
		var entry: Dictionary = raw as Dictionary
		var eid: int = int(entry["id"])
		var authoritative: Dictionary = expected_entities[eid] as Dictionary
		assert_eq(int(entry["owner"]), int(authoritative["owner"]), label + ": owner")
		assert_eq(entry["def_id"], authoritative["def_id"], label + ": def_id")
		assert_almost_eq(float(entry["x"]), float(authoritative["x"]), 0.026, label + ": x quantized")
		assert_almost_eq(float(entry["z"]), float(authoritative["z"]), 0.026, label + ": z quantized")
	var expected_players: Dictionary = expected["players"] as Dictionary
	var actual_players: Dictionary = snapshot["players"] as Dictionary
	assert_eq(actual_players.keys().size(), expected_players.keys().size(), label + ": player table size")
	for raw_pid: Variant in expected_players.keys():
		var pid: int = int(raw_pid)
		assert_true(actual_players.has(pid), label + ": player %d present" % pid)
		for key: String in ["wood", "stone", "gold", "food", "score", "age", "eliminated"]:
			assert_eq(actual_players[pid][key], expected_players[pid][key], label + ": player %d %s" % [pid, key])


func _synthetic_state(player_count: int, entities_per_player: int) -> Dictionary:
	var players: Dictionary = {}
	var entities: Dictionary = {}
	var next_id: int = 1
	for pid: int in range(1, player_count + 1):
		players[pid] = {
			"wood": 200, "stone": 100, "gold": 50, "food": 100,
			"age": &"age.outpost", "score": pid * 11, "eliminated": false,
		}
		for index: int in range(entities_per_player):
			var is_building: bool = index == 0
			entities[next_id] = {
				"id": next_id, "kind": &"building" if is_building else &"unit",
				"owner": pid,
				"def_id": &"building.town_center" if is_building else (&"unit.worker" if index % 2 == 0 else &"unit.militia"),
				"x": float(pid * 10) + float(index) * 0.75, "y": 0.0, "z": -float(pid * 7) + float(index) * 0.5,
				"health": 500.0 if is_building else 40.0 + float(index),
				"max_health": 600.0 if is_building else 100.0,
				"state": &"complete" if is_building else &"idle", "construction": 1.0,
			}
			next_id += 1
	var sites: Dictionary = {
		&"site.keep": {"site_id": &"site.keep", "x": 0.0, "z": 0.0, "owner_team": 0, "capturing_team": 1, "progress": 0.3, "contested": false},
	}
	return {"players": players, "entities": entities, "sites": sites}


func _synthetic_meta(seq: int, base_seq: int = 0) -> Dictionary:
	return {
		"seq": seq, "tick": seq, "elapsed": float(seq) * 0.05, "viewer": 1,
		"base_seq": base_seq, "has_winner": false, "winner_player": 0, "winner_team": 0,
		"territory": true, "resource_upserts": [], "resource_removals": [],
	}


func test_dropped_deltas_duplicates_reorder_ack_loss_and_keyframe_recovery() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var roster: MatchRoster = built["roster"] as MatchRoster
	var capture: Dictionary = built["capture"] as Dictionary
	var world: SkirmishWorld = sim.get_world()
	var setup: Dictionary = _make_client(1, sim)
	var bridge: LossyBridge = setup["bridge"] as LossyBridge
	var client: SkirmishRoomClient = setup["client"] as SkirmishRoomClient
	var log: Dictionary = setup["log"] as Dictionary
	# seq 1: keyframe delivered + acked.
	sim.advance(0.05)
	var env1: Array = _latest_frames(capture, 1)
	var meta1: Dictionary = _frame_meta(env1)
	assert_false(bool(meta1["delta"]), "first frame is keyframe")
	assert_eq(int(meta1["base_seq"]), 0)
	_deliver(bridge, env1)
	assert_eq(client.get_last_snapshot_seq(), 1)
	assert_eq(bridge.sent_acks, [1] as Array[int])
	assert_true(sim.handle_ack(1, 1) == false, "auto-forwarded ack already advanced server")
	_assert_mirror_matches_world(client, world, roster, 1, "seq1")
	# seq 2 and seq 3 deltas dropped entirely: server ack stays at 1.
	sim.advance(0.05)
	var env2: Array = _latest_frames(capture, 1)
	assert_true(bool(_frame_meta(env2)["delta"]) and int(_frame_meta(env2)["base_seq"]) == 1)
	sim.advance(0.05)
	var env3: Array = _latest_frames(capture, 1)
	assert_true(bool(_frame_meta(env3)["delta"]) and int(_frame_meta(env3)["base_seq"]) == 1)
	# seq 4 (still base 1) arrives: applies from cached history without replay.
	sim.advance(0.05)
	var env4: Array = _latest_frames(capture, 1)
	var meta4: Dictionary = _frame_meta(env4)
	assert_true(bool(meta4["delta"]) and int(meta4["base_seq"]) == 1 and int(meta4["seq"]) == 4)
	_deliver(bridge, env4)
	assert_eq(client.get_last_snapshot_seq(), 4, "delta from older cached base applies")
	assert_eq(bridge.sent_acks.back(), 4)
	_assert_mirror_matches_world(client, world, roster, 1, "seq4 after dropped frames")
	# Out-of-order stale seq 3 and duplicate seq 4 are ignored without state change.
	var snapshots_before: int = (log["snapshots"] as Array).size()
	_deliver(bridge, env3)
	_deliver(bridge, env4)
	assert_eq(client.get_last_snapshot_seq(), 4, "stale/duplicate frames ignored")
	assert_eq((log["snapshots"] as Array).size(), snapshots_before)
	var stats_after_stale: Dictionary = client.get_sync_stats()
	assert_true(int(stats_after_stale.get("stale_frames", 0)) >= 1)
	assert_true(int(stats_after_stale.get("duplicate_frames", 0)) >= 1)
	# ACK loss: deliver seq 5..7 against base 4 while acks are dropped.
	bridge.deliver_ack_to_sim = false
	for expected_seq: int in [5, 6, 7]:
		sim.advance(0.05)
		var env: Array = _latest_frames(capture, 1)
		var meta: Dictionary = _frame_meta(env)
		assert_eq(int(meta["seq"]), expected_seq)
		assert_true(bool(meta["delta"]) and int(meta["base_seq"]) == 4, "delta baseline stays at last acked seq 4")
		_deliver(bridge, env)
		assert_eq(client.get_last_snapshot_seq(), expected_seq)
	assert_eq(int(sim.get_sync_stats(1)["acked_seq"]), 4, "lost acks did not advance server baseline")
	# Reordered stale frame arrives after seq 7 -> ignored.
	var env6: Array = []
	for raw_entry: Variant in capture["frames"] as Array:
		var by_slot: Dictionary = (raw_entry as Dictionary)
		if by_slot.has(1):
			var hdr: Dictionary = SkirmishWire.validate_envelope((by_slot[1] as Array)[0])
			if int(hdr["seq"]) == 6:
				env6 = by_slot[1] as Array
	_deliver(bridge, env6)
	assert_eq(client.get_last_snapshot_seq(), 7)
	# True ACK loss for >MAX_UNACKED_FRAMES forces an automatic keyframe.
	var keyframe_due: bool = false
	var forced_keyframe_seq: int = -1
	for _step: int in range(1, 20):
		sim.advance(0.05)
		var env: Array = _latest_frames(capture, 1)
		var meta: Dictionary = _frame_meta(env)
		var seq: int = int(meta["seq"])
		_deliver(bridge, env)
		if not bool(meta["delta"]):
			forced_keyframe_seq = seq
			assert_eq(int(meta["base_seq"]), 0)
			keyframe_due = true
			break
		assert_eq(int(meta["base_seq"]), 4, "delta base stays at last acked seq 4")
	assert_true(keyframe_due, "keyframe recovery occurred after ack loss")
	assert_true(forced_keyframe_seq > 7 and forced_keyframe_seq <= 18, "forced keyframe near unacked threshold")
	bridge.deliver_ack_to_sim = true
	var recovered_seq: int = client.get_last_snapshot_seq()
	assert_true(sim.handle_ack(1, recovered_seq), "recovered ack accepted")
	assert_false(bool(sim.get_sync_stats(1)["needs_keyframe"]))
	assert_true(int(client.get_sync_stats()["keyframes"]) >= 2, "client saw initial + recovery keyframe")
	_assert_mirror_matches_world(client, world, roster, 1, "after keyframe recovery")
	# ACK for a sequence already evicted from the 48-entry server history forces keyframe.
	sim.handle_ack(1, recovered_seq)
	for _step: int in range(SkirmishViewSync.HISTORY_SIZE + 6):
		sim.advance(0.05)
	var latest_seq: int = int(_frame_meta(_latest_frames(capture, 2))["seq"])
	var evicted_seq: int = latest_seq - SkirmishViewSync.HISTORY_SIZE - 2
	assert_less_equal(float(evicted_seq), float(latest_seq))
	assert_true(sim.handle_ack(2, maxi(evicted_seq, 1)), "ack for evicted sequence accepted and flags keyframe")
	assert_true(bool(sim.get_sync_stats(2).get("needs_keyframe", false)), "evicted ack requires next keyframe")
	sim.advance(0.05)
	var next_meta: Dictionary = _frame_meta(_latest_frames(capture, 2))
	assert_false(bool(next_meta["delta"]), "frame after evicted baseline ack is a keyframe")
	assert_eq(int(next_meta["base_seq"]), 0)


func test_missing_base_resync_truncated_chunks_and_trailing_bad_details_rejected() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var roster: MatchRoster = built["roster"] as MatchRoster
	var capture: Dictionary = built["capture"] as Dictionary
	var world: SkirmishWorld = sim.get_world()
	var active: Dictionary = _make_client(1, sim)
	var active_bridge: LossyBridge = active["bridge"] as LossyBridge
	var active_client: SkirmishRoomClient = active["client"] as SkirmishRoomClient
	sim.advance(0.05)
	_deliver(active_bridge, _latest_frames(capture, 1))
	for _step: int in range(2):
		sim.advance(0.05)
		_deliver(active_bridge, _latest_frames(capture, 1))
	assert_eq(active_client.get_last_snapshot_seq(), 3)
	assert_eq(int(sim.get_sync_stats(1)["acked_seq"]), 3)
	# Fresh client loses its local mirror (no history) while server acked seq 3.
	var fresh: Dictionary = _make_client(1, sim)
	var fresh_bridge: LossyBridge = fresh["bridge"] as LossyBridge
	var fresh_client: SkirmishRoomClient = fresh["client"] as SkirmishRoomClient
	sim.advance(0.05)
	var delta4: Array = _latest_frames(capture, 1)
	var meta4: Dictionary = _frame_meta(delta4)
	assert_true(bool(meta4["delta"]) and int(meta4["base_seq"]) == 3, "server sends delta from acked base 3")
	_deliver(fresh_bridge, delta4)
	assert_eq(fresh_client.get_last_snapshot_seq(), 0, "delta without local base rejected")
	assert_eq(fresh_bridge.sent_resyncs.size(), 1, "missing baseline requests one resync")
	assert_eq(int(fresh_client.get_sync_stats()["missing_base"]), 1)
	assert_true(bool(sim.get_sync_stats(1)["needs_keyframe"]), "server flags keyframe after resync request")
	assert_false(sim.handle_resync(1), "resync request is throttled by cooldown")
	sim.advance(0.05)
	var keyframe5: Array = _latest_frames(capture, 1)
	var meta5: Dictionary = _frame_meta(keyframe5)
	assert_false(bool(meta5["delta"]), "resync produces full keyframe")
	assert_eq(int(meta5["base_seq"]), 0)
	_deliver(fresh_bridge, keyframe5)
	assert_eq(fresh_client.get_last_snapshot_seq(), 5, "fresh client recovers on keyframe")
	assert_true(fresh_bridge.sent_acks.has(5), "fresh client acked recovery keyframe seq 5")
	assert_eq(int(sim.get_sync_stats(1)["acked_seq"]), 5)
	assert_true(int(fresh_client.get_sync_stats()["keyframes"]) >= 1, "fresh client keyframe count")
	_assert_mirror_matches_world(fresh_client, world, roster, 1, "resynced fresh mirror")
	# --- Synthetic 8-player 112-entity chunked stream (independent of world map).
	var state: Dictionary = _synthetic_state(8, 14)
	var meta1: Dictionary = _synthetic_meta(1)
	var env1: Array[Dictionary] = SkirmishWire.encode(meta1, state, {})
	assert_true(env1.size() >= 2, "112-entity keyframe is chunked")
	for env: Dictionary in env1:
		assert_less_equal(float((env["f"] as PackedByteArray).size()), float(SkirmishWire.MAX_FRAME_BYTES))
		var rpc_size: int = var_to_bytes([ROOM_ID, env]).size()
		assert_less_equal(float(rpc_size), 1400.0, "chunk RPC <= MTU budget")
	var chunk_client_info: Dictionary = _make_client(1)
	var chunk_bridge: LossyBridge = chunk_client_info["bridge"] as LossyBridge
	var chunk_client: SkirmishRoomClient = chunk_client_info["client"] as SkirmishRoomClient
	chunk_bridge.snapshot_received.emit(ROOM_ID, env1[0])
	assert_eq(chunk_client.get_last_snapshot_seq(), 0, "partial first chunk not applied")
	assert_true(chunk_bridge.sent_acks.is_empty(), "no ack for incomplete chunk stream")
	chunk_bridge.snapshot_received.emit(ROOM_ID, env1[0])
	assert_eq(chunk_client.get_last_snapshot_seq(), 0, "duplicate partial chunk stays pending")
	# Deliver every chunk except the last, then a truncated final chunk: decode
	# rejects the complete-but-truncated payload without corrupting state.
	for env_index: int in range(1, env1.size() - 1):
		chunk_bridge.snapshot_received.emit(ROOM_ID, env1[env_index])
	assert_eq(chunk_client.get_last_snapshot_seq(), 0, "partial middle chunks not applied")
	var truncated: Dictionary = env1[env1.size() - 1].duplicate(true)
	var frame_bytes: PackedByteArray = truncated["f"] as PackedByteArray
	truncated["f"] = frame_bytes.slice(0, frame_bytes.size() - 2)
	chunk_bridge.snapshot_received.emit(ROOM_ID, truncated)
	assert_eq(chunk_client.get_last_snapshot_seq(), 0, "truncated chunk stream rejected")
	assert_true(chunk_bridge.sent_acks.is_empty(), "no ack for truncated chunk stream")
	assert_true(int(chunk_client.get_sync_stats()["invalid_frames"]) >= 1, "truncated chunk increments invalid_frames")
	# Full chunk retry reassembles cleanly after the bad attempt.
	for env: Dictionary in env1:
		chunk_bridge.snapshot_received.emit(ROOM_ID, env)
	assert_eq(chunk_client.get_last_snapshot_seq(), 1, "chunks reassemble after retry")
	assert_eq(chunk_client.get_entity_count(), 112)
	assert_eq(chunk_bridge.sent_acks, [1] as Array[int])
	# Multi-chunk delta seq2 touching every entity; chunks delivered reversed.
	var state2: Dictionary = state.duplicate(true)
	for raw_id: Variant in (state2["entities"] as Dictionary).keys():
		var entry: Dictionary = (state2["entities"] as Dictionary)[raw_id] as Dictionary
		entry["x"] = float(entry["x"]) + 0.5
		entry["health"] = float(entry["health"]) - 1.0
		entry["state"] = &"move" if int(raw_id) % 2 == 0 else &"idle"
	var base1: Dictionary = {
		"players": state["players"], "entities": state["entities"], "sites": state["sites"],
	}
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(_synthetic_meta(2, 1), state2, base1)
	assert_true(delta_envs.size() >= 2, "full 112-entity delta is chunked")
	var reversed: Array[Dictionary] = delta_envs.duplicate()
	reversed.reverse()
	for env_index: int in range(reversed.size()):
		chunk_bridge.snapshot_received.emit(ROOM_ID, reversed[env_index])
		if env_index < reversed.size() - 1:
			assert_eq(chunk_client.get_last_snapshot_seq(), 1, "out-of-order delta chunks wait for completion")
	assert_eq(chunk_client.get_last_snapshot_seq(), 2)
	assert_eq(chunk_client.get_entity_count(), 112)
	assert_almost_eq(float(chunk_client.get_entity_state(2)["x"]), float((state2["entities"] as Dictionary)[2]["x"]), 0.026)
	assert_eq(chunk_client.get_entity_state(2)["state"], &"move")
	assert_eq(chunk_bridge.sent_acks, [1, 2] as Array[int])
	# Stale/duplicate seq1 chunks after seq2 ignored; malformed envelope rejected.
	for env: Dictionary in env1:
		chunk_bridge.snapshot_received.emit(ROOM_ID, env)
	assert_eq(chunk_client.get_last_snapshot_seq(), 2, "stale keyframe chunks ignored")
	var stale_events: int = (chunk_client_info["log"]["snapshots"] as Array).size()
	assert_eq(stale_events, 2)
	chunk_bridge.snapshot_received.emit(ROOM_ID, {"kind": "skirmish2", "v": 1, "f": PackedByteArray([1, 2, 3])})
	assert_eq(chunk_client.get_last_snapshot_seq(), 2, "malformed frame leaves state intact")
	assert_true(int(chunk_client.get_sync_stats()["invalid_frames"]) >= 2)
	# Strict wire detail/trailing rejection corpus.
	var detail_state: Dictionary = _synthetic_state(1, 2)
	(detail_state["entities"] as Dictionary)[2]["cargo_count"] = 1
	(detail_state["entities"] as Dictionary)[2]["cargo_capacity"] = 4
	var detail_envs: Array[Dictionary] = SkirmishWire.encode(_synthetic_meta(1), detail_state, {})
	assert_eq(detail_envs.size(), 1)
	var detail_header: Dictionary = SkirmishWire.validate_envelope(detail_envs[0])
	var detail_payload: PackedByteArray = detail_header["payload"] as PackedByteArray
	var valid_detail: Dictionary = SkirmishWire.decode_payload(detail_header, detail_payload, {})
	assert_true(bool(valid_detail.get("ok", false)), "detail frame decodes")
	assert_eq(int(((valid_detail["state"] as Dictionary)["entities"] as Dictionary)[2]["cargo_count"]), 1)
	assert_eq(detail_payload[detail_payload.size() - 7], SkirmishWireDetails.DETAIL_MARKER)
	var bad_details: PackedByteArray = detail_payload.duplicate()
	bad_details[detail_payload.size() - 6] = 0xFF
	bad_details[detail_payload.size() - 5] = 0xFF
	assert_eq(SkirmishWire.decode_payload(detail_header, bad_details, {}).get("error", &""), &"bad_details")
	var trailing: PackedByteArray = detail_payload.duplicate()
	trailing.append(0)
	assert_eq(SkirmishWire.decode_payload(detail_header, trailing, {}).get("error", &""), &"trailing_bytes")
	var truncated_detail: Dictionary = SkirmishWire.decode_payload(
		detail_header, detail_payload.slice(0, detail_payload.size() - 3), {}
	)
	assert_false(bool(truncated_detail.get("ok", false)), "truncated detail section rejected")
	assert_eq(truncated_detail.get("error", &""), &"bad_details")
	# Valid keyframe seq3 recovers the chunk client after malformed input.
	var state3: Dictionary = state2.duplicate(true)
	(state3["players"] as Dictionary)[1]["wood"] = 123
	var env3: Array[Dictionary] = SkirmishWire.encode(_synthetic_meta(3), state3, {})
	for env: Dictionary in env3:
		chunk_bridge.snapshot_received.emit(ROOM_ID, env)
	assert_eq(chunk_client.get_last_snapshot_seq(), 3, "valid keyframe recovers after malformed frames")
	assert_eq(int(chunk_client.get_player_state(1)["wood"]), 123)


func test_deterministic_latency_loss_reorder_converges_four_fog_viewers() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var roster: MatchRoster = built["roster"] as MatchRoster
	var capture: Dictionary = built["capture"] as Dictionary
	var world: SkirmishWorld = sim.get_world()
	var clients: Dictionary = {}
	for slot: int in range(1, 5):
		clients[slot] = _make_client(slot, sim)
	var queues: Dictionary = {}
	var last_delivered_seq: Dictionary = {}
	var dropped: int = 0
	var out_of_order: int = 0
	var delivered: int = 0
	var ticks: int = 50
	for tick: int in range(1, ticks + 1):
		sim.advance(0.05)
		for slot: int in range(1, 5):
			var frames: Array = _latest_frames(capture, slot)
			if frames.is_empty():
				continue
			var meta: Dictionary = _frame_meta(frames)
			var seq: int = int(meta["seq"])
			var phishing: bool = tick < ticks - 5
			var drop: bool = phishing and slot == 2 and (seq % 9 == 4 or seq == 1)
			if drop:
				dropped += 1
				continue
			var latency: int = 0 if not phishing else (1 if (seq + slot) % 2 == 0 else 3)
			var queue: Array = queues.get(slot, []) as Array
			queue.append({"due": tick + latency, "seq": seq, "envelopes": frames})
			queues[slot] = queue
		# Deliver every due entry deterministically, newest seq first for same due tick
		# (simulates reordering); stale frames are ignored by the client.
		var due_entries: Array = []
		for slot: int in range(1, 5):
			for entry: Variant in queues.get(slot, []) as Array:
				if int((entry as Dictionary)["due"]) <= tick:
					due_entries.append({"slot": slot, "entry": entry as Dictionary})
		due_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ea: Dictionary = a["entry"] as Dictionary
			var eb: Dictionary = b["entry"] as Dictionary
			var da: int = int(ea["due"])
			var db: int = int(eb["due"])
			if da != db:
				return da < db
			if int(ea["seq"]) != int(eb["seq"]):
				return int(ea["seq"]) > int(eb["seq"])
			return int(a["slot"]) < int(b["slot"])
		)
		for raw_due: Variant in due_entries:
			var due_item: Dictionary = raw_due as Dictionary
			var slot_key: int = int(due_item["slot"])
			var entry_data: Dictionary = due_item["entry"] as Dictionary
			var queue: Array = queues.get(slot_key, []) as Array
			queue.erase(entry_data)
			var seq_key: int = int(entry_data["seq"])
			if last_delivered_seq.has(slot_key) and seq_key < int(last_delivered_seq[slot_key]):
				out_of_order += 1
			if not last_delivered_seq.has(slot_key) or seq_key > int(last_delivered_seq[slot_key]):
				last_delivered_seq[slot_key] = seq_key
			var info: Dictionary = clients[slot_key] as Dictionary
			_deliver(info["bridge"] as LossyBridge, entry_data["envelopes"] as Array)
			delivered += 1
	assert_true(dropped > 0, "deterministic loss dropped frames for slot 2")
	assert_true(out_of_order > 0, "deterministic latency produced out-of-order deliveries")
	assert_true(delivered >= 100, "frames delivered across viewers")
	# Flush any remaining queued entries (none should remain after final no-delay ticks).
	for slot: int in range(1, 5):
		var queue: Array = queues.get(slot, []) as Array
		for entry: Variant in queue:
			var entry_data: Dictionary = entry as Dictionary
			var info: Dictionary = clients[slot] as Dictionary
			_deliver(info["bridge"] as LossyBridge, entry_data["envelopes"] as Array)
		(queue as Array).clear()
	var final_seq: int = int(sim.get_sync_stats(1)["last_sent_seq"])
	for slot: int in range(1, 5):
		var info: Dictionary = clients[slot] as Dictionary
		var client: SkirmishRoomClient = info["client"] as SkirmishRoomClient
		var bridge: LossyBridge = info["bridge"] as LossyBridge
		var log: Dictionary = info["log"] as Dictionary
		assert_eq(client.get_last_snapshot_seq(), final_seq, "slot %d mirror converged to final seq" % slot)
		assert_true(bridge.sent_acks.has(final_seq), "slot %d acked final seq" % slot)
		assert_true((log["snapshots"] as Array).size() > 0, "slot %d accepted snapshots" % slot)
		for raw_snapshot: Variant in log["snapshots"] as Array:
			var snapshot: Dictionary = raw_snapshot as Dictionary
			for raw_entity: Variant in snapshot["entities"] as Array:
				var entity: Dictionary = raw_entity as Dictionary
				assert_eq(int(entity["owner"]), slot, "slot %d never saw hidden hostile entity" % slot)
		_assert_mirror_matches_world(client, world, roster, slot, "latency/loss viewer %d" % slot)
	# Server received all final acks and needs no keyframe.
	for slot: int in range(1, 5):
		assert_eq(int(sim.get_sync_stats(slot)["acked_seq"]), final_seq, "server ack converged for slot %d" % slot)
		assert_false(bool(sim.get_sync_stats(slot)["needs_keyframe"]))



