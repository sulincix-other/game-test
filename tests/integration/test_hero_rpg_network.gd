extends "res://tests/framework/test_case.gd"
## Network tests for hero RPG progression/relic replication: optional FLAG_HERO_RPG
## wire section round-trip/delta/legacy compatibility/malformed rejection,
## real SkirmishRoomSimulation snapshot + reliable events, client getter, HUD
## adapter getter and 8-player chunk/frame budget.

const ROOM_ID: String = "room-hero-rpg"


class FakeNetBridge extends DedicatedServerBridge:
	var sent_acks: Array[int] = []

	func is_connected_client() -> bool:
		return true

	func request_skirmish_ack(room_id: String, seq: int) -> Error:
		if room_id.is_empty() or seq <= 0:
			return ERR_INVALID_PARAMETER
		sent_acks.append(seq)
		return OK

	func request_skirmish_resync(_room_id: String) -> Error:
		return OK


class SyncHarness extends RefCounted:
	var sim: SkirmishRoomSimulation
	var frames: Array = []
	var events: Array = []
	var feedback: Array = []
	var max_frame_bytes: int = 0

	func make(roster: MatchRoster, peers: Dictionary, options: Dictionary, host: Object) -> void:
		sim = SkirmishRoomSimulation.new()
		host.call("add_root_node", sim)
		sim.configure(
			ROOM_ID, peers, roster,
			func(_rid: String, by_slot: Dictionary) -> void: _on_frames(by_slot),
			func(_rid: String, batches_by_slot: Dictionary) -> void: _on_events(batches_by_slot),
			func(_rid: String, _winner: int, _final: Dictionary) -> void: pass,
			func(peer: int, message: String, is_error: bool) -> void:
				feedback.append({"peer": peer, "message": message, "is_error": is_error}),
			options
		)

	func _on_frames(by_slot: Dictionary) -> void:
		var frames_by_slot: Dictionary = {}
		for raw_slot: Variant in by_slot.keys():
			var envelopes: Array = by_slot[raw_slot] as Array
			for env: Variant in envelopes:
				var frame: PackedByteArray = (env as Dictionary).get("f", PackedByteArray()) as PackedByteArray
				max_frame_bytes = maxi(max_frame_bytes, frame.size())
			frames_by_slot[int(raw_slot)] = envelopes.duplicate(true)
		frames.append(frames_by_slot)

	func _on_events(batches_by_slot: Dictionary) -> void:
		for raw_slot: Variant in batches_by_slot.keys():
			for batch: Variant in batches_by_slot[raw_slot] as Array:
				for event: Variant in batch as Array:
					events.append({"slot": int(raw_slot), "event": (event as Dictionary).duplicate(true)})

	func last_frames(slot: int) -> Array:
		for index: int in range(frames.size() - 1, -1, -1):
			var by_slot: Dictionary = frames[index] as Dictionary
			if by_slot.has(slot):
				return by_slot[slot] as Array
		return []

	func events_for_slot(slot: int, event_type: StringName = &"") -> Array[Dictionary]:
		var result: Array[Dictionary] = []
		for entry: Dictionary in events:
			if int(entry["slot"]) != slot:
				continue
			var event: Dictionary = entry["event"] as Dictionary
			if event_type == &"" or (event["type"] as StringName) == event_type:
				result.append(event)
		return result


func _make_roster() -> MatchRoster:
	var roster: MatchRoster = MatchRoster.create_lobby(100, "Alice", MapSizePreset.ID_DUEL)
	roster.set_seed(7)
	roster.set_player_kind(2, MatchRoster.KIND_HUMAN, 200, "Bob")
	roster.apply_team_mode(MatchRoster.TEAM_MODE_FFA)
	roster.set_slot_nation(1, &"nation.aurelith")
	roster.set_slot_nation(2, &"nation.ironvale")
	return roster


func _room_state() -> Dictionary:
	var slots: Array = []
	for index: int in range(1, 9):
		slots.append({
			"kind": "human" if index <= 2 else "closed", "peer_id": 100 * index if index <= 2 else 0,
			"name": "P%d" % index if index <= 2 else "", "nation_id": "", "team_id": index, "ready": false,
		})
	return {
		"room_id": ROOM_ID, "name": "Hero RPG", "mode": &"skirmish", "max_players": 2,
		"state": &"in_match",
		"players": [
			{"peer_id": 100, "name": "P1", "slot": 1, "ready": true, "connected": true, "is_ai": false},
			{"peer_id": 200, "name": "P2", "slot": 2, "ready": true, "connected": true, "is_ai": false},
		],
		"owner_peer_id": 100, "host_peer_id": 100,
		"roster": {"size_id": "duel", "seed": 7, "team_mode": "ffa", "slots": slots},
	}


func _make_client(slot: int) -> Dictionary:
	var bridge := FakeNetBridge.new()
	bridge.name = "Bridge"
	add_root_node(bridge)
	var client := SkirmishRoomClient.new()
	client.configure(bridge)
	var state: Dictionary = _room_state()
	bridge.room_joined_received.emit(state, slot)
	bridge.match_started_received.emit(slot, state)
	return {"bridge": bridge, "client": client}


func _player_entry(level: int, xp: int, relic_id: StringName, wood: int = 100) -> Dictionary:
	return {
		"wood": wood, "stone": 50, "gold": 20, "food": 60,
		"age": &"age.outpost", "score": 0, "eliminated": false,
		"pop_used": 1, "pop_cap": 10, "age_advancing": false,
		"age_progress": 0.0, "age_remaining": 0.0,
		"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0,
		"hero_level": level, "hero_xp": xp, "hero_relic_id": relic_id,
	}


func _hero_state(level1: int = 2, xp1: int = 60, relic1: StringName = &"relic.sunstone") -> Dictionary:
	return {
		"players": {
			1: _player_entry(level1, xp1, relic1, 120),
			2: _player_entry(1, 0, &"relic.iron_seal", 200),
		},
		"entities": {
			10: {
				"id": 10, "kind": &"unit", "owner": 1, "def_id": &"hero.aurelith_dawnmarshal",
				"x": 1.0, "y": 0.0, "z": 2.0, "health": 500.0, "max_health": 532.0,
				"state": &"idle", "construction": 1.0, "yaw": 0.0, "mounted": false,
			},
		},
		"sites": {},
	}


func _meta(seq: int, base_seq: int = 0) -> Dictionary:
	return {
		"seq": seq, "tick": seq, "elapsed": float(seq) * 0.05, "viewer": 1,
		"has_winner": false, "winner_player": 0, "winner_team": 0, "territory": false,
		"base_seq": base_seq, "resource_upserts": [], "resource_removals": [],
	}


func test_hero_rpg_wire_roundtrip_delta_legacy_and_malformed() -> void:
	var state: Dictionary = _hero_state()
	var meta: Dictionary = _meta(1)
	var envelopes: Array[Dictionary] = SkirmishWire.encode(meta, state, {})
	assert_eq(envelopes.size(), 1, "small hero state fits one chunk")
	var header: Dictionary = SkirmishWire.validate_envelope(envelopes[0])
	assert_true(bool(header.get("extended", false)))
	assert_true(bool(header.get("hero_rpg", false)), "hero fields advertise the optional flag")
	var decoded: Dictionary = SkirmishWire.decode_payload(
		header, header["payload"] as PackedByteArray, {}
	)
	assert_true(bool(decoded.get("ok", false)), "hero frame decodes: %s" % str(decoded.get("error", &"")))
	var out: Dictionary = decoded["state"] as Dictionary
	var players: Dictionary = out["players"] as Dictionary
	assert_eq(int((players[1] as Dictionary)["hero_level"]), 2)
	assert_eq(int((players[1] as Dictionary)["hero_xp"]), 60)
	assert_eq((players[1] as Dictionary)["hero_relic_id"], &"relic.sunstone")
	assert_eq(int((players[2] as Dictionary)["hero_level"]), 1)
	assert_eq((players[2] as Dictionary)["hero_relic_id"], &"relic.iron_seal")
	assert_eq(int((players[1] as Dictionary)["wood"]), 120, "core player fields preserved")

	# Delta: level/xp/relic change plus a core economy change.
	var next: Dictionary = state.duplicate(true)
	(next["players"] as Dictionary)[1]["hero_level"] = 3
	(next["players"] as Dictionary)[1]["hero_xp"] = 15
	(next["players"] as Dictionary)[1]["hero_relic_id"] = &"relic.ancient_crown"
	(next["players"] as Dictionary)[1]["wood"] = 140
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(_meta(2, 1), next, out)
	assert_eq(delta_envs.size(), 1)
	var delta_header: Dictionary = SkirmishWire.validate_envelope(delta_envs[0])
	assert_true(bool(delta_header.get("delta", false)))
	assert_true(bool(delta_header.get("hero_rpg", false)))
	var delta_decoded: Dictionary = SkirmishWire.decode_payload(
		delta_header, delta_header["payload"] as PackedByteArray, out
	)
	assert_true(bool(delta_decoded.get("ok", false)), "delta decodes: %s" % str(delta_decoded.get("error", &"")))
	var merged: Dictionary = (delta_decoded["state"] as Dictionary)["players"] as Dictionary
	var p1: Dictionary = merged[1] as Dictionary
	assert_eq(int(p1["hero_level"]), 3)
	assert_eq(int(p1["hero_xp"]), 15)
	assert_eq(p1["hero_relic_id"], &"relic.ancient_crown")
	assert_eq(int(p1["wood"]), 140)
	var p2: Dictionary = merged[2] as Dictionary
	assert_eq(int(p2["hero_level"]), 1, "unchanged hero fields preserved through delta")
	assert_eq(p2["hero_relic_id"], &"relic.iron_seal")
	var delta_rpc: int = var_to_bytes([ROOM_ID, delta_envs[0]]).size()
	assert_less_equal(float(delta_rpc), 400.0, "hero RPG delta stays compact")

	# Legacy state without hero fields keeps the old layout and no flag.
	var plain_state: Dictionary = state.duplicate(true)
	for raw_id: Variant in (plain_state["players"] as Dictionary).keys():
		(plain_state["players"] as Dictionary)[raw_id].erase("hero_level")
		(plain_state["players"] as Dictionary)[raw_id].erase("hero_xp")
		(plain_state["players"] as Dictionary)[raw_id].erase("hero_relic_id")
	var plain_envs: Array[Dictionary] = SkirmishWire.encode(_meta(3), plain_state, {})
	var plain_header: Dictionary = SkirmishWire.validate_envelope(plain_envs[0])
	assert_false(bool(plain_header.get("hero_rpg", true)), "state without hero fields omits the flag")
	assert_true((plain_envs[0]["f"] as PackedByteArray).size() < (envelopes[0]["f"] as PackedByteArray).size())
	var plain_decoded: Dictionary = SkirmishWire.decode_payload(
		plain_header, plain_header["payload"] as PackedByteArray, {}
	)
	assert_true(bool(plain_decoded.get("ok", false)))
	var plain_players: Dictionary = (plain_decoded["state"] as Dictionary)["players"] as Dictionary
	assert_eq(int((plain_players[1] as Dictionary)["hero_level"]), 0, "legacy frame defaults level 0")
	assert_eq(int((plain_players[1] as Dictionary)["hero_xp"]), 0)
	assert_eq((plain_players[1] as Dictionary)["hero_relic_id"], &"")

	# legacy_format also omits the hero section even when fields are present.
	var legacy_meta: Dictionary = _meta(4)
	legacy_meta["legacy_format"] = true
	var legacy_envs: Array[Dictionary] = SkirmishWire.encode(legacy_meta, state, {})
	var legacy_header: Dictionary = SkirmishWire.validate_envelope(legacy_envs[0])
	assert_false(bool(legacy_header.get("extended", true)))
	assert_false(bool(legacy_header.get("hero_rpg", true)))
	var legacy_decoded: Dictionary = SkirmishWire.decode_payload(
		legacy_header, legacy_header["payload"] as PackedByteArray, {}
	)
	assert_true(bool(legacy_decoded.get("ok", false)))
	assert_eq(
		int((((legacy_decoded["state"] as Dictionary)["players"] as Dictionary)[1] as Dictionary)["hero_level"]),
		0
	)

	# Strict rejection of malformed hero section bytes.
	var payload: PackedByteArray = header["payload"] as PackedByteArray
	# Hero section is 1 count byte + 2 players x (pid, level, xp varint, relic index) = 9 bytes.
	var hero_start: int = payload.size() - 9
	var bad_relic: PackedByteArray = payload.duplicate()
	bad_relic[payload.size() - 1] = 250
	assert_eq(
		SkirmishWire.decode_payload(header, bad_relic, {}).get("error"),
		&"bad_hero_rpg", "invalid relic string index rejected"
	)
	var bad_level: PackedByteArray = payload.duplicate()
	bad_level[hero_start + 2] = 255
	assert_eq(
		SkirmishWire.decode_payload(header, bad_level, {}).get("error"),
		&"bad_hero_rpg", "out-of-range hero level rejected"
	)
	var bad_count: PackedByteArray = payload.duplicate()
	bad_count[hero_start] = 250
	assert_eq(
		SkirmishWire.decode_payload(header, bad_count, {}).get("error"),
		&"bad_hero_rpg", "oversized hero meta count rejected"
	)
	var truncated: PackedByteArray = payload.slice(0, payload.size() - 2)
	assert_eq(
		SkirmishWire.decode_payload(header, truncated, {}).get("ok", true),
		false, "truncated hero section rejected"
	)
	var trailing: PackedByteArray = payload.duplicate()
	trailing.append(0)
	assert_false(bool(SkirmishWire.decode_payload(header, trailing, {}).get("ok", true)))

	# Event sanitizer accepts the new hero RPG events and rejects malformed copies.
	var level_event: Dictionary = SkirmishSnapshot.sanitize_event({
		"seq": 1, "tick": 2, "type": &"hero_leveled_up", "owner": 1, "level": 2,
	})
	assert_eq(level_event.get("type"), &"hero_leveled_up")
	assert_eq(int(level_event.get("level", 0)), 2)
	var relic_event: Dictionary = SkirmishSnapshot.sanitize_event({
		"seq": 2, "tick": 2, "type": &"relic_picked_up", "owner": 1, "relic_id": &"relic.sunstone",
	})
	assert_eq(relic_event.get("relic_id"), &"relic.sunstone")
	var drop_event: Dictionary = SkirmishSnapshot.sanitize_event({
		"seq": 3, "tick": 2, "type": &"relic_dropped", "owner": 2, "relic_id": &"relic.sunstone",
	})
	assert_eq(drop_event.get("type"), &"relic_dropped")
	assert_true(SkirmishSnapshot.sanitize_event({
		"seq": 4, "tick": 2, "type": &"hero_leveled_up", "owner": 1, "level": 0,
	}).is_empty(), "level 0 rejected")
	assert_true(SkirmishSnapshot.sanitize_event({
		"seq": 5, "tick": 2, "type": &"relic_picked_up", "owner": 1, "relic_id": &"",
	}).is_empty(), "empty relic id rejected")
	assert_true(SkirmishSnapshot.sanitize_event({
		"seq": 6, "tick": 2, "type": &"relic_dropped", "owner": 1, "relic_id": &"relic.sunstone", "extra": 1,
	}).is_empty(), "extra key rejected")


func test_room_simulation_snapshot_events_client_getter_and_hud_adapter() -> void:
	var roster: MatchRoster = _make_roster()
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100, 2: 200}, {"heroes_enabled": true}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	var world: SkirmishWorld = sim.get_world()
	assert_not_null(world)
	if world == null:
		return
	var client_setup: Dictionary = _make_client(1)
	var client: SkirmishRoomClient = client_setup["client"] as SkirmishRoomClient
	var bridge: FakeNetBridge = client_setup["bridge"] as FakeNetBridge
	sim.advance(0.05)
	for env: Variant in harness.last_frames(1):
		bridge.snapshot_received.emit(ROOM_ID, env)
	assert_true(client.get_last_snapshot_seq() >= 1)
	var initial: Dictionary = client.get_hero_progression(1)
	assert_eq(int(initial.get("level", 0)), 1)
	assert_eq(int(initial.get("xp", -1)), 0)
	assert_eq(initial.get("relic_id"), &"relic.sunstone")
	assert_eq(int(initial.get("max_level", 0)), 10)
	var frame_header: Dictionary = SkirmishWire.validate_envelope(harness.last_frames(1)[0])
	assert_true(bool(frame_header.get("hero_rpg", false)), "world snapshot advertises hero_rpg")
	for env: Variant in harness.last_frames(1):
		var env_frame: PackedByteArray = (env as Dictionary).get("f", PackedByteArray()) as PackedByteArray
		assert_less_equal(float(env_frame.size()), float(SkirmishWire.MAX_FRAME_BYTES), "frame <= 1064 B")

	# Award XP to level 2 -> snapshot + reliable level-up event.
	world.award_hero_xp(1, 100, HeroRpgRules.SOURCE_OBJECTIVE)
	sim.advance(0.05)
	for env: Variant in harness.last_frames(1):
		bridge.snapshot_received.emit(ROOM_ID, env)
	var after_level: Dictionary = client.get_hero_progression(1)
	assert_eq(int(after_level.get("level", 0)), 2)
	assert_eq(int(after_level.get("xp", -1)), 0)
	assert_eq(int(after_level.get("xp_to_next", 0)), 135)
	assert_eq(int(after_level.get("total_xp", 0)), 100)
	assert_true(client.get_player_economy_state(1).has("hero_level"))
	var level_events: Array[Dictionary] = harness.events_for_slot(1, &"hero_leveled_up")
	assert_false(level_events.is_empty(), "hero_leveled_up reliable event queued")
	if not level_events.is_empty():
		assert_eq(int(level_events[0].get("owner", 0)), 1)
		assert_eq(int(level_events[0].get("level", 0)), 2)

	# Pick up a relic via the world -> snapshot fields + reliable pickup event.
	var hero: SkirmishUnitEntity = world.get_hero_unit(1)
	assert_not_null(hero)
	if hero == null:
		return
	var pickup: Dictionary = {}
	for raw: Dictionary in world.get_relic_pickups():
		if raw.get("relic_id") == &"relic.ancient_crown":
			pickup = raw
			break
	assert_false(pickup.is_empty())
	if not pickup.is_empty():
		hero.global_position = pickup.get("position", Vector3.ZERO) as Vector3
		var picked: Dictionary = world.request_pickup_relic(1, int(pickup.get("entity_id", 0)), hero.entity_id)
		assert_true(bool(picked.get("ok", false)), "crown picked up: %s" % str(picked))
		sim.advance(0.05)
		for env: Variant in harness.last_frames(1):
			bridge.snapshot_received.emit(ROOM_ID, env)
		var picked_events: Array[Dictionary] = harness.events_for_slot(1, &"relic_picked_up")
		assert_false(picked_events.is_empty(), "relic_picked_up event queued")
		if not picked_events.is_empty():
			assert_eq(picked_events[0].get("relic_id"), &"relic.ancient_crown")

		# HUD adapter enriches the snapshot-backed progression from definitions.
		var hud_world := NetworkHudWorld.new()
		add_root_node(hud_world)
		var mirror := NetworkMatchMirror.new()
		mirror.configure(_room_state(), 1, 1)
		mirror.apply_snapshot(client.get_last_snapshot())
		hud_world.configure(mirror, client, _room_state(), 1)
		var enriched: Dictionary = hud_world.get_hero_progression(1)
		assert_eq(int(enriched.get("level", 0)), 2)
		assert_eq(str(enriched.get("relic_name", "")), "Sunstone")
		assert_true(str(enriched.get("relic_summary", "")).contains("+10% gold income"))
		assert_false((enriched.get("next_unlock", {}) as Dictionary).is_empty())
		var hud_relic: Dictionary = hud_world.get_hero_relic(1)
		assert_eq(hud_relic.get("relic_id"), &"relic.sunstone")
		assert_true(str(hud_relic.get("relic_summary", "")).contains("gold income"))

	# Death at home drops relics -> drop event + snapshot clears equipped relic.
	hero.global_position = world._spawn_position_for_player(1)
	world._apply_damage_to_entity(hero, 100000.0, null)
	sim.advance(0.05)
	for env: Variant in harness.last_frames(1):
		bridge.snapshot_received.emit(ROOM_ID, env)
	var after_death: Dictionary = client.get_hero_progression(1)
	assert_eq(int(after_death.get("level", 0)), 2, "level survives hero death")
	assert_eq(after_death.get("relic_id"), &"", "dropped relic clears the replicated relic id")
	var drop_events: Array[Dictionary] = harness.events_for_slot(1, &"relic_dropped")
	assert_false(drop_events.is_empty(), "relic_dropped event queued")

	# Legacy full snapshot yields stable defaults from the client getter.
	var legacy_players: Dictionary = {
		1: SkirmishSnapshot.make_player_entry(10, 20, 30, 40, &"age.outpost", 5, false),
	}
	var legacy: Dictionary = SkirmishSnapshot.build(
		99, 99, 999.0, legacy_players, [], 0, 0
	)
	bridge.snapshot_received.emit(ROOM_ID, legacy)
	assert_true(client.get_hero_progression(1).is_empty(), "legacy snapshot has no hero fields")


func test_8p_hero_rpg_frame_budget_and_chunk_bounds() -> void:
	var players: Dictionary = {}
	for pid: int in range(1, 9):
		players[pid] = _player_entry(
			(pid % 5) + 1, pid * 10, &"relic.sunstone" if pid % 2 == 0 else &"relic.iron_seal"
		)
	var entities: Dictionary = {}
	var next_id: int = 1
	for pid: int in range(1, 9):
		for index: int in range(14):
			entities[next_id] = {
				"id": next_id, "kind": &"building" if index == 0 else &"unit", "owner": pid,
				"def_id": &"building.town_center" if index == 0 else &"unit.militia",
				"x": float(pid * 10) + float(index) * 0.75, "y": 0.0, "z": -float(pid * 7),
				"health": 500.0 if index == 0 else 70.0, "max_health": 600.0 if index == 0 else 100.0,
				"state": &"complete" if index == 0 else &"idle", "construction": 1.0,
			}
			next_id += 1
	var state: Dictionary = {"players": players, "entities": entities, "sites": {}}
	var meta: Dictionary = _meta(1)
	var envs: Array[Dictionary] = SkirmishWire.encode(meta, state, {})
	assert_true(envs.size() >= 2, "112-entity hero keyframe is chunked")
	for env: Dictionary in envs:
		var frame: PackedByteArray = env.get("f", PackedByteArray()) as PackedByteArray
		assert_less_equal(float(frame.size()), float(SkirmishWire.MAX_FRAME_BYTES), "chunk <= 1064 B frame budget")
		var rpc_bytes: int = var_to_bytes([ROOM_ID, env]).size()
		assert_less_equal(float(rpc_bytes), 1400.0, "chunk RPC under 1400 B")
	var header: Dictionary = SkirmishWire.validate_envelope(envs[0])
	var payload := PackedByteArray()
	for env: Dictionary in envs:
		payload.append_array(SkirmishWire.validate_envelope(env)["payload"] as PackedByteArray)
	var decoded: Dictionary = SkirmishWire.decode_payload(header, payload, {})
	assert_true(bool(decoded.get("ok", false)), "8p keyframe decodes")
	var decoded_players: Dictionary = (decoded["state"] as Dictionary)["players"] as Dictionary
	assert_eq(decoded_players.size(), 8)
	for pid: int in range(1, 9):
		var entry: Dictionary = decoded_players[pid] as Dictionary
		assert_eq(int(entry["hero_level"]), (pid % 5) + 1)
		assert_eq(int(entry["hero_xp"]), pid * 10)
		assert_eq(
			entry["hero_relic_id"],
			&"relic.sunstone" if pid % 2 == 0 else &"relic.iron_seal"
		)
	# Delta after small entity movement stays one compact packet.
	var next_state: Dictionary = state.duplicate(true)
	for pid: int in range(1, 9):
		var entity_id: int = (pid - 1) * 14 + 2
		(next_state["entities"] as Dictionary)[entity_id]["x"] = float(pid * 10) + 1.5
	var decoded_state: Dictionary = decoded["state"] as Dictionary
	var base: Dictionary = {
		"players": decoded_state.get("players", {}),
		"entities": decoded_state.get("entities", {}),
		"sites": {},
	}
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(_meta(2, 1), next_state, base)
	assert_eq(delta_envs.size(), 1, "small 8p hero delta fits one chunk")
	var delta_rpc: int = var_to_bytes([ROOM_ID, delta_envs[0]]).size()
	assert_less_equal(float(delta_rpc), 400.0, "8p small hero delta under 400 B")
	var d_header: Dictionary = SkirmishWire.validate_envelope(delta_envs[0])
	assert_true(bool(d_header.get("delta", false)) and bool(d_header.get("hero_rpg", false)))
	var d_decoded: Dictionary = SkirmishWire.decode_payload(
		d_header, d_header["payload"] as PackedByteArray, decoded_state
	)
	assert_true(bool(d_decoded.get("ok", false)), "8p hero delta decodes")
	var d_players: Dictionary = (d_decoded["state"] as Dictionary)["players"] as Dictionary
	assert_eq(int((d_players[1] as Dictionary)["hero_level"]), (1 % 5) + 1)
	assert_eq((d_players[2] as Dictionary)["hero_relic_id"], &"relic.sunstone")
