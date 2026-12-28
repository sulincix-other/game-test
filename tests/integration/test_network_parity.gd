extends "res://tests/framework/test_case.gd"
## Network parity wire/interest/event tests: compact entity-detail section
## round-trip + strict validation, researched-tech mask, per-viewer interior
## gating (enemy/allied secrecy), and owner-only under-attack alert events.

const ROOM_ID: String = "room-parity"


class SyncHarness extends RefCounted:
	var sim: SkirmishRoomSimulation
	var events: Array = []
	var frames: Array = []

	func make(roster: MatchRoster, peers: Dictionary, options: Dictionary, host: Object) -> void:
		sim = SkirmishRoomSimulation.new()
		host.call("add_root_node", sim)
		sim.configure(
			ROOM_ID, peers, roster,
			func(_rid: String, by_slot: Dictionary) -> void: frames.append(by_slot),
			func(_rid: String, batches_by_slot: Dictionary) -> void:
				for raw_slot: Variant in batches_by_slot.keys():
					for batch: Variant in batches_by_slot[raw_slot] as Array:
						for event: Variant in batch as Array:
							events.append({"slot": int(raw_slot), "event": (event as Dictionary).duplicate(true)}),
			func(_rid: String, _winner: int, _final: Dictionary) -> void: pass,
			func(_peer: int, _message: String, _is_error: bool) -> void: pass,
			options
		)

	func events_for_slot(slot: int, event_type: StringName = &"") -> Array[Dictionary]:
		var result: Array[Dictionary] = []
		for entry: Dictionary in events:
			if int(entry["slot"]) != slot:
				continue
			var event: Dictionary = entry["event"] as Dictionary
			if event_type == &"" or (event["type"] as StringName) == event_type:
				result.append(event)
		return result


class FakeEventBridge extends DedicatedServerBridge:
	var sent_acks: Array = []

	func is_connected_client() -> bool:
		return true

	func request_skirmish_ack(room_id: String, seq: int) -> Error:
		if room_id.is_empty() or seq <= 0:
			return ERR_INVALID_PARAMETER
		sent_acks.append(seq)
		return OK

	func request_skirmish_resync(_room_id: String) -> Error:
		return OK


func _meta(seq: int, base_seq: int = 0) -> Dictionary:
	return {
		"seq": seq, "tick": seq, "elapsed": float(seq) * 0.05, "viewer": 1,
		"has_winner": false, "winner_player": 0, "winner_team": 0, "territory": false,
		"base_seq": base_seq, "resource_upserts": [], "resource_removals": [],
	}


func _player(wood: int = 100, mask: int = 0) -> Dictionary:
	return {
		"wood": wood, "stone": 50, "gold": 20, "food": 60, "age": &"age.outpost",
		"score": 0, "eliminated": false, "pop_used": 1, "pop_cap": 10,
		"age_advancing": false, "age_progress": 0.0, "age_remaining": 0.0,
		"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0,
		"researched_mask": mask,
	}


func _detail_state() -> Dictionary:
	return {
		"players": {1: _player(100, 5), 2: _player(200, 0)},
		"entities": {
			10: {
				"id": 10, "kind": &"building", "owner": 1, "def_id": &"building.town_center",
				"x": 1.0, "y": 0.0, "z": 2.0, "health": 800.0, "max_health": 800.0,
				"state": &"complete", "construction": 1.0, "yaw": 0.0,
				"queue_count": 1, "queue_unit_id": &"unit.worker", "queue_progress": 0.25,
				"garrison_count": 2, "garrison_capacity": 10, "garrison_active": true,
				"garrison_danger": false, "garrison_calm_remaining": 4.3,
				"has_rally": true, "rally_x": 3.25, "rally_y": 0.0, "rally_z": -1.5,
			},
			11: {
				"id": 11, "kind": &"building", "owner": 1, "def_id": &"building.farm",
				"x": 5.0, "y": 0.0, "z": 2.0, "health": 300.0, "max_health": 300.0,
				"state": &"complete", "construction": 1.0, "yaw": 0.0,
				"passive_active": true, "passive_effective_rate": 0.525,
				"passive_condition_rate": 0.525, "passive_field_count": 2,
			},
			12: {
				"id": 12, "kind": &"unit", "owner": 1, "def_id": &"unit.transport_ship",
				"x": 9.0, "y": 0.0, "z": 9.0, "health": 260.0, "max_health": 260.0,
				"state": &"idle", "construction": 1.0, "yaw": 0.0,
				"cargo_count": 3, "cargo_capacity": 8,
			},
			13: {
				"id": 13, "kind": &"unit", "owner": 1, "def_id": &"unit.swordsman",
				"x": 2.0, "y": 0.0, "z": 2.0, "health": 100.0, "max_health": 100.0,
				"state": &"move", "construction": 1.0, "yaw": 0.0,
				"order_queue": [
					{"type": &"move", "formation": &"wedge", "target_id": 0},
					{"type": &"attack", "formation": &"", "target_id": 99},
					{"type": &"patrol", "formation": &"line", "target_id": 0},
				],
			},
		},
		"sites": {},
	}


func test_detail_wire_roundtrip_delta_research_mask_and_malformed() -> void:
	var state: Dictionary = _detail_state()
	var meta: Dictionary = _meta(1)
	var envs: Array[Dictionary] = SkirmishWire.encode(meta, state, {})
	assert_eq(envs.size(), 1, "detail keyframe fits one chunk")
	var header: Dictionary = SkirmishWire.validate_envelope(envs[0])
	assert_true(bool(header["extended"]), "detail frames use extended layout")
	var decoded: Dictionary = SkirmishWire.decode_payload(header, header["payload"] as PackedByteArray, {})
	assert_true(bool(decoded.get("ok", false)), "detail keyframe decodes: %s" % str(decoded.get("error", &"")))
	if not bool(decoded.get("ok", false)):
		return
	var out: Dictionary = decoded["state"] as Dictionary
	var tc: Dictionary = (out["entities"] as Dictionary)[10] as Dictionary
	assert_eq(int(tc["garrison_count"]), 2)
	assert_eq(int(tc["garrison_capacity"]), 10)
	assert_true(bool(tc["garrison_active"]))
	assert_almost_eq(float(tc["garrison_calm_remaining"]), 4.3, 0.06, "0.1 s calm quantum")
	assert_true(bool(tc["has_rally"]))
	assert_almost_eq(float(tc["rally_x"]), 3.25, 0.026)
	assert_almost_eq(float(tc["rally_z"]), -1.5, 0.026)
	var farm: Dictionary = (out["entities"] as Dictionary)[11] as Dictionary
	assert_true(bool(farm["passive_active"]))
	assert_almost_eq(float(farm["passive_effective_rate"]), 0.525, 0.006, "0.01/s rate quantum")
	assert_almost_eq(float(farm["passive_condition_rate"]), 0.525, 0.006)
	assert_eq(int(farm["passive_field_count"]), 2)
	var ship: Dictionary = (out["entities"] as Dictionary)[12] as Dictionary
	assert_eq(int(ship["cargo_count"]), 3)
	assert_eq(int(ship["cargo_capacity"]), 8)
	var squad: Dictionary = (out["entities"] as Dictionary)[13] as Dictionary
	var queue: Array = squad["order_queue"] as Array
	assert_eq(queue.size(), 3)
	assert_eq((queue[0] as Dictionary)["formation"], &"wedge")
	assert_eq((queue[1] as Dictionary)["type"], &"attack")
	assert_eq(int((queue[1] as Dictionary)["target_id"]), 99)
	assert_eq((out["players"] as Dictionary)[1]["researched_mask"], 5, "researched tech bitmask round-trips")
	assert_eq(int((out["players"] as Dictionary)[2]["researched_mask"]), 0)
	# Delta: change/clear details without touching base entity fields.
	var next: Dictionary = state.duplicate(true)
	var next_tc: Dictionary = (next["entities"] as Dictionary)[10]
	next_tc["garrison_count"] = 0
	next_tc["garrison_active"] = false
	next_tc["garrison_calm_remaining"] = 0.0
	next_tc["garrison_danger"] = false
	next_tc["has_rally"] = false
	next_tc["rally_x"] = 0.0
	next_tc["rally_z"] = 0.0
	var next_ship: Dictionary = (next["entities"] as Dictionary)[12]
	next_ship["cargo_count"] = 4
	var next_squad: Dictionary = (next["entities"] as Dictionary)[13]
	next_squad["order_queue"] = [] as Array
	(next["players"] as Dictionary)[1]["researched_mask"] = 7
	var delta_meta: Dictionary = _meta(2, 1)
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(delta_meta, next, out)
	assert_eq(delta_envs.size(), 1, "detail delta stays one chunk")
	var d_header: Dictionary = SkirmishWire.validate_envelope(delta_envs[0])
	var d_decoded: Dictionary = SkirmishWire.decode_payload(d_header, d_header["payload"] as PackedByteArray, out)
	assert_true(bool(d_decoded.get("ok", false)), "detail delta decodes: %s" % str(d_decoded.get("error", &"")))
	if not bool(d_decoded.get("ok", false)):
		return
	var merged_state: Dictionary = d_decoded["state"] as Dictionary
	var merged_tc: Dictionary = (merged_state["entities"] as Dictionary)[10]
	assert_eq(int(merged_tc["garrison_count"]), 0)
	assert_false(bool(merged_tc["garrison_active"]))
	assert_eq(int(merged_tc["garrison_capacity"]), 10, "unchanged garrison capacity preserved")
	assert_false(bool(merged_tc["has_rally"]), "cleared rally flag applied")
	assert_almost_eq(float(merged_tc["rally_x"]), 0.0, 0.001)
	assert_eq(int(((merged_state["entities"] as Dictionary)[12] as Dictionary)["cargo_count"]), 4)
	assert_true((((merged_state["entities"] as Dictionary)[13] as Dictionary)["order_queue"] as Array).is_empty(), "cleared order queue applied")
	assert_eq(int((merged_state["players"] as Dictionary)[1]["researched_mask"]), 7)
	# Plain/detail-free frames stay byte-identical to the old layout (no marker).
	var plain_state: Dictionary = {"players": {1: _player(100, 0)}, "entities": {
		20: {"id": 20, "kind": &"unit", "owner": 1, "def_id": &"unit.worker",
			"x": 0.0, "y": 0.0, "z": 0.0, "health": 45.0, "max_health": 45.0,
			"state": &"idle", "construction": 1.0},
	}, "sites": {}}
	var plain_envs: Array[Dictionary] = SkirmishWire.encode(_meta(3), plain_state, {})
	var plain_header: Dictionary = SkirmishWire.validate_envelope(plain_envs[0])
	var plain_payload: PackedByteArray = plain_header["payload"] as PackedByteArray
	assert_false(plain_payload.has(SkirmishWireDetails.DETAIL_MARKER), "no detail marker for default-only entities")
	var plain_decoded: Dictionary = SkirmishWire.decode_payload(plain_header, plain_payload, {})
	assert_true(bool(plain_decoded.get("ok", false)))
	var plain_worker: Dictionary = ((plain_decoded["state"] as Dictionary)["entities"] as Dictionary)[20]
	assert_eq(int(plain_worker["cargo_capacity"]), 0, "detail defaults applied")
	assert_eq((plain_worker["order_queue"] as Array).size(), 0)
	# Legacy format omits details even when present.
	var legacy_meta: Dictionary = _meta(4)
	legacy_meta["legacy_format"] = true
	var legacy_envs: Array[Dictionary] = SkirmishWire.encode(legacy_meta, state, {})
	var legacy_header: Dictionary = SkirmishWire.validate_envelope(legacy_envs[0])
	assert_false((legacy_header["payload"] as PackedByteArray).has(SkirmishWireDetails.DETAIL_MARKER))
	var legacy_decoded: Dictionary = SkirmishWire.decode_payload(legacy_header, legacy_header["payload"] as PackedByteArray, {})
	assert_eq(int(((legacy_decoded["state"] as Dictionary)["entities"] as Dictionary)[12]["cargo_capacity"]), 0)
	# Malformed detail payloads are rejected strictly.
	var good_bytes: PackedByteArray = header["payload"] as PackedByteArray
	var marker_index: int = good_bytes.rfind(SkirmishWireDetails.DETAIL_MARKER)
	assert_greater(float(marker_index), 0.0, "detail marker located")
	var truncated: PackedByteArray = good_bytes.slice(0, good_bytes.size() - 2)
	assert_eq(SkirmishWire.decode_payload(header, truncated, {}).get("error"), &"bad_details", "truncated detail record rejected")
	var bad_marker: PackedByteArray = good_bytes.duplicate()
	bad_marker[marker_index] = 0x55
	assert_eq(SkirmishWire.decode_payload(header, bad_marker, {}).get("error"), &"trailing_bytes", "unknown trailing marker rejected")
	var bad_count: PackedByteArray = good_bytes.duplicate()
	bad_count[marker_index + 1] = 0xFF
	bad_count[marker_index + 2] = 0xFF
	assert_eq(SkirmishWire.decode_payload(header, bad_count, {}).get("error"), &"bad_details", "oversized detail record count rejected")
	# Bad detail records: craft a minimal frame with one entity per failure case.
	var building_only: Dictionary = {"entities": {10: _detail_state()["entities"][10]}, "players": {1: _player()}, "sites": {}}
	var unit_only: Dictionary = {"entities": {12: _detail_state()["entities"][12]}, "players": {1: _player()}, "sites": {}}
	var b_envs: Array[Dictionary] = SkirmishWire.encode(_meta(5), building_only, {})
	var b_header: Dictionary = SkirmishWire.validate_envelope(b_envs[0])
	var b_payload: PackedByteArray = b_header["payload"] as PackedByteArray
	var b_marker: int = b_payload.rfind(SkirmishWireDetails.DETAIL_MARKER)
	assert_greater(float(b_marker), 0.0)
	var b_bad_mask: PackedByteArray = b_payload.duplicate()
	b_bad_mask[b_marker + 4] = 32  # first record mask: unknown bit 5
	assert_eq(SkirmishWire.decode_payload(b_header, b_bad_mask, {}).get("error"), &"bad_details", "unknown detail mask bit rejected")
	var b_cargo_on_building: PackedByteArray = b_payload.duplicate()
	b_cargo_on_building[b_marker + 4] = SkirmishWireDetails.MASK_CARGO
	assert_eq(SkirmishWire.decode_payload(b_header, b_cargo_on_building, {}).get("error"), &"bad_details", "cargo detail on building rejected")
	var b_zero_full: PackedByteArray = b_payload.duplicate()
	b_zero_full[b_marker + 4] = 0
	assert_eq(SkirmishWire.decode_payload(b_header, b_zero_full, {}).get("error"), &"bad_details", "mask-0 detail record in full frame rejected")
	# Delta mask-0 record is valid and clears details; duplicate eid rejected.
	var clear_state: Dictionary = building_only.duplicate(true)
	(clear_state["entities"] as Dictionary)[10]["garrison_capacity"] = 0
	(clear_state["entities"] as Dictionary)[10]["garrison_count"] = 0
	(clear_state["entities"] as Dictionary)[10]["garrison_active"] = false
	(clear_state["entities"] as Dictionary)[10]["garrison_calm_remaining"] = 0.0
	(clear_state["entities"] as Dictionary)[10]["has_rally"] = false
	var base_decoded: Dictionary = SkirmishWire.decode_payload(b_header, b_payload, {})
	var c_envs: Array[Dictionary] = SkirmishWire.encode(_meta(6, 5), clear_state, base_decoded["state"] as Dictionary)
	var c_header: Dictionary = SkirmishWire.validate_envelope(c_envs[0])
	var c_decoded: Dictionary = SkirmishWire.decode_payload(c_header, c_header["payload"] as PackedByteArray, base_decoded["state"] as Dictionary)
	assert_true(bool(c_decoded.get("ok", false)), "mask-0 delta clear record accepted")
	if bool(c_decoded.get("ok", false)):
		var cleared_tc: Dictionary = ((c_decoded["state"] as Dictionary)["entities"] as Dictionary)[10]
		assert_false(bool(cleared_tc["has_rally"]))
		assert_eq(int(cleared_tc["garrison_capacity"]), 0, "mask-0 clears all detail fields")
	# Corrupt cargo count > capacity on a unit frame.
	var u_envs: Array[Dictionary] = SkirmishWire.encode(_meta(7), unit_only, {})
	var u_header: Dictionary = SkirmishWire.validate_envelope(u_envs[0])
	var u_payload: PackedByteArray = u_header["payload"] as PackedByteArray
	var u_marker: int = u_payload.rfind(SkirmishWireDetails.DETAIL_MARKER)
	# record: marker, count u16, eid varint (1 byte for id 12), mask, count, cap
	var u_bad_cargo: PackedByteArray = u_payload.duplicate()
	u_bad_cargo[u_marker + 5] = 250
	assert_eq(SkirmishWire.decode_payload(u_header, u_bad_cargo, {}).get("error"), &"bad_details", "cargo count above capacity rejected")


func _create_world(fog_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "NetworkParityWorld"
	add_root_node(world)
	var roster: MatchRoster = MatchRoster.create_default(2, &"duel", 4242, MatchRoster.TEAM_MODE_FFA)
	world.configure(map, {}, {"fog_of_war_enabled": fog_enabled, "auto_attack_enabled": false}, roster)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _tc(world: SkirmishWorld, player_id: int = 1) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func test_server_interest_gates_interior_and_researched_mask() -> void:
	var world: SkirmishWorld = await _create_world(false)
	var roster: MatchRoster = world.get_roster()
	var tc: BuildingEntity = _tc(world)
	assert_not_null(tc)
	if tc == null:
		return
	var origin: Vector3 = tc.global_position
	var farm: BuildingEntity = world.call("_spawn_building", 1, &"building.farm", origin + Vector3(8.0, 0.0, 0.0), true) as BuildingEntity
	var field: BuildingEntity = world.call("_spawn_building", 1, &"building.field", origin + Vector3(11.0, 0.0, 0.0), true) as BuildingEntity
	assert_not_null(farm)
	assert_not_null(field)
	# Garrison alarm shelters starting workers; rally point on the TC.
	var alarm: Dictionary = world.request_garrison_alarm(1, [tc.entity_id], 1)
	assert_true(bool(alarm.get("ok", false)), "garrison alarm activated")
	assert_true(bool((world.request_set_rally_point(1, [tc.entity_id], origin + Vector3(6.0, 0.0, 3.0)) as Dictionary).get("ok", false)))
	# Transport ship with one embarked passenger.
	var water: Vector2 = world.get_map_definition().water_center
	var water_pos := Vector3(water.x, 0.0, water.y)
	var ship: SkirmishUnitEntity = world._spawn_unit(1, &"unit.transport_ship", water_pos) as SkirmishUnitEntity
	var passenger: SkirmishUnitEntity = world._spawn_unit(1, &"unit.swordsman", water_pos + Vector3(1.0, 0.0, 0.0)) as SkirmishUnitEntity
	assert_not_null(ship)
	assert_not_null(passenger)
	if ship == null or passenger == null:
		return
	assert_true(world.request_embark_unit(1, ship.entity_id, passenger.entity_id), "passenger embarked")
	# Busy unit with a pending Shift order queue.
	var soldier: SkirmishUnitEntity = world._spawn_unit(1, &"unit.swordsman", origin + Vector3(2.0, 0.0, 2.0)) as SkirmishUnitEntity
	assert_not_null(soldier)
	if soldier == null:
		return
	assert_true(world.request_move(1, [soldier.entity_id], origin + Vector3(7.0, 0.0, 2.0)))
	assert_true(world.request_move(1, [soldier.entity_id], origin + Vector3(9.0, 0.0, 5.0), &"wedge", true))
	assert_false(world.get_order_queue(soldier.entity_id).is_empty(), "pending order queue exists")
	# Enemy building far from viewer 2? Fog off: viewer 2 sees own entities only
	# plus enemies inside interest radius; test viewer 1 state for enemy gating by
	# inspecting public entries of viewer 2 (enemy) vs viewer 1 (owner).
	var shared: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	var own_state: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)
	var own_entities: Dictionary = own_state["entities"] as Dictionary
	var own_tc: Dictionary = own_entities[tc.entity_id] as Dictionary
	assert_eq(int(own_tc.get("garrison_count", -1)), 2, "owner receives garrison occupancy")
	assert_true(bool(own_tc.get("garrison_active", false)))
	assert_true(bool(own_tc.get("has_rally", false)))
	assert_almost_eq(float(own_tc.get("rally_x", 0.0)), origin.x + 6.0, 0.06)
	var own_farm: Dictionary = own_entities[farm.entity_id] as Dictionary
	assert_true(bool(own_farm.get("passive_active", false)), "owner receives active Farm passive")
	assert_almost_eq(float(own_farm.get("passive_effective_rate", 0.0)), 0.35, 0.01)
	assert_eq(int(own_farm.get("passive_field_count", 0)), 1)
	var own_ship: Dictionary = own_entities[ship.entity_id] as Dictionary
	assert_eq(int(own_ship.get("cargo_count", -1)), 1)
	assert_eq(int(own_ship.get("cargo_capacity", -1)), 5)
	var own_soldier: Dictionary = own_entities[soldier.entity_id] as Dictionary
	assert_eq((own_soldier.get("order_queue", []) as Array).size(), 1, "owner receives own order queue")
	assert_eq(((own_soldier["order_queue"] as Array)[0] as Dictionary).get("formation"), &"wedge")
	# Enemy public entry for the same TC (simulate viewer 2 seeing it via fog off
	# interest): no garrison/rally/passive/queue fields and queue summary zeroed.
	var enemy_view = world._spawn_unit(2, &"unit.worker", origin + Vector3(3.0, 0.0, 0.0)) as SkirmishUnitEntity
	assert_not_null(enemy_view)
	var shared_after: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	var enemy_state: Dictionary = SkirmishInterest.build_state(world, roster, 2, shared_after)
	var enemy_entities: Dictionary = enemy_state["entities"] as Dictionary
	if enemy_entities.has(tc.entity_id):
		var enemy_tc: Dictionary = enemy_entities[tc.entity_id] as Dictionary
		assert_eq(int(enemy_tc.get("garrison_count", -1)), -1, "enemy never receives garrison detail")
		assert_eq(int(enemy_tc.get("queue_count", -1)), 0, "enemy production queue summary gated")
		assert_eq(enemy_tc.get("order_queue", []), [] as Array, "enemy never receives order queue detail")
		assert_almost_eq(float(enemy_tc.get("passive_effective_rate", 0.0)), 0.0, 0.0001)
	# Encode viewer 2's frame: no own-TC garrison/rally/passive markers for enemy.
	var frames: Dictionary = SkirmishViewSync.new().build_frames(
		1, 1, 0.1, world, roster, [1, 2], 0, 0, false
	)
	assert_true(frames.has(1) and frames.has(2), "both viewers receive frames")
	var enemy_env: Dictionary = ((frames[2] as Array)[0] as Dictionary)
	var enemy_hdr: Dictionary = SkirmishWire.validate_envelope(enemy_env)
	var enemy_decoded: Dictionary = SkirmishWire.decode_payload(enemy_hdr, enemy_hdr["payload"] as PackedByteArray, {})
	assert_true(bool(enemy_decoded.get("ok", false)))
	var enemy_entries: Dictionary = (enemy_decoded["state"] as Dictionary)["entities"] as Dictionary
	if enemy_entries.has(tc.entity_id):
		var wire_tc: Dictionary = enemy_entries[tc.entity_id] as Dictionary
		assert_eq(int(wire_tc["garrison_capacity"]), 0, "enemy wire TC has no garrison capacity")
		assert_false(bool(wire_tc["has_rally"]))
		assert_false(bool(wire_tc["passive_active"]))
	var owner_decoded: Dictionary = SkirmishWire.decode_payload(
		SkirmishWire.validate_envelope((frames[1] as Array)[0]),
		(SkirmishWire.validate_envelope((frames[1] as Array)[0])["payload"] as PackedByteArray), {}
	)
	assert_true(bool(owner_decoded.get("ok", false)))
	var owner_wire_tc: Dictionary = ((owner_decoded["state"] as Dictionary)["entities"] as Dictionary)[tc.entity_id]
	assert_eq(int(owner_wire_tc["garrison_count"]), 2, "owner wire frame carries garrison count")
	# Researched tech mask is extracted from the authoritative world.
	assert_eq(SkirmishInterest._researched_mask(world, 1), 0)
	world.call("_spawn_building", 1, &"building.resource_camp", origin + Vector3(-9.0, 0.0, 0.0), true)
	world.grant_territory_income(1, {"wood": 500, "stone": 500, "gold": 500, "food": 500})
	assert_true(bool((world.request_research(1, &"tech.agriculture") as Dictionary).get("ok", false)), "research started for mask test")
	var steps: int = 0
	while not world.get_researched_technologies(1).has(&"tech.agriculture") and steps < 400:
		world.advance(0.1)
		steps += 1
	assert_true(world.get_researched_technologies(1).has(&"tech.agriculture"), "agriculture research completed")
	var tech_index: int = world.get_technology_ids().find(&"tech.agriculture")
	assert_eq(SkirmishInterest._researched_mask(world, 1), 1 << tech_index, "researched tech bitmask reflects completed research")
	world.queue_free()


func test_ally_interior_sharing_excludes_own_order_queue_and_dedups_events() -> void:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AllyGatingWorld"
	add_root_node(world)
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 4242, MatchRoster.TEAM_MODE_TWO)
	world.configure(map, {}, {"fog_of_war_enabled": false, "auto_attack_enabled": false}, roster)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	var ally_tc: BuildingEntity = _tc(world, 3)
	assert_not_null(ally_tc)
	if ally_tc == null:
		return
	assert_true(bool((world.request_garrison_alarm(3, [ally_tc.entity_id], 1) as Dictionary).get("ok", false)))
	var ally_unit: SkirmishUnitEntity = world._spawn_unit(3, &"unit.swordsman", ally_tc.global_position + Vector3(2.0, 0.0, 2.0)) as SkirmishUnitEntity
	assert_not_null(ally_unit)
	if ally_unit == null:
		return
	assert_true(world.request_move(3, [ally_unit.entity_id], ally_tc.global_position + Vector3(6.0, 0.0, 2.0)))
	assert_true(world.request_move(3, [ally_unit.entity_id], ally_tc.global_position + Vector3(8.0, 0.0, 4.0), &"wedge", true))
	var shared: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	assert_eq(int(roster.get_team_id(1)), int(roster.get_team_id(3)), "slots 1 and 3 are allies")
	var ally_view: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)["entities"] as Dictionary
	var ally_tc_view: Dictionary = ally_view[ally_tc.entity_id] as Dictionary
	assert_eq(int(ally_tc_view.get("garrison_count", -1)), 2, "ally receives garrison occupancy")
	assert_true(bool(ally_tc_view.get("garrison_active", false)))
	assert_eq(int((ally_view[ally_unit.entity_id] as Dictionary).get("order_queue", [] as Array).size()), 0, "ally never receives another player's own order queue")
	var own_view: Dictionary = SkirmishInterest.build_state(world, roster, 3, shared)["entities"] as Dictionary
	assert_eq((((own_view[ally_unit.entity_id] as Dictionary)["order_queue"]) as Array).size(), 1, "owner receives own order queue")
	# Client event dedup: repeated event seq is delivered once.
	var bridge := FakeEventBridge.new()
	bridge.name = "Bridge"
	add_root_node(bridge)
	var client := SkirmishRoomClient.new()
	client.configure(bridge)
	var state: Dictionary = {"room_id": ROOM_ID, "mode": &"skirmish", "max_players": 4, "state": &"in_match",
		"roster": roster.to_dict(), "players": [], "match_options": {}}
	bridge.room_joined_received.emit(state, 1)
	bridge.match_started_received.emit(1, state)
	var received: Array[Dictionary] = []
	client.event_received.connect(func(event: Dictionary) -> void: received.append(event))
	var alert_event: Dictionary = {
		"seq": 1, "tick": 2, "type": &"under_attack_alert", "owner": 1, "entity_id": ally_tc.entity_id,
		"def_id": &"building.town_center", "severity": &"building", "x": 0.0, "y": 0.0, "z": 0.0,
	}
	bridge.skirmish_events_received.emit([alert_event, alert_event])
	assert_eq(received.size(), 1, "duplicate alert seq delivered once")
	bridge.skirmish_events_received.emit([{"seq": 2, "tick": 3, "type": &"under_attack_alert", "owner": 1, "entity_id": 7, "def_id": &"building.town_center", "severity": &"building", "x": NAN, "y": 0.0, "z": 0.0}])
	assert_eq(received.size(), 1, "malformed alert event dropped before HUD")
	world.queue_free()


func test_under_attack_alert_event_is_owner_only_and_strict() -> void:
	var roster: MatchRoster = MatchRoster.create_default(2, &"duel", 4242, MatchRoster.TEAM_MODE_FFA)
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100, 2: 200}, {"fog_of_war_enabled": false, "auto_attack_enabled": false}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	var world: SkirmishWorld = sim.get_world()
	var tc: BuildingEntity = _tc(world, 1)
	assert_not_null(tc)
	if tc == null:
		sim.shutdown()
		return
	var pos := Vector3(tc.global_position.x, tc.global_position.y, tc.global_position.z)
	world.under_attack_alert.emit(1, tc.entity_id, pos, &"building")
	sim.advance(0.05)
	var slot1: Array[Dictionary] = harness.events_for_slot(1, &"under_attack_alert")
	var slot2: Array[Dictionary] = harness.events_for_slot(2, &"under_attack_alert")
	assert_eq(slot1.size(), 1, "owner receives under-attack alert event")
	assert_eq(slot2.size(), 0, "enemy never receives owner-only alert event")
	if not slot1.is_empty():
		var event: Dictionary = slot1[0]
		assert_eq(int(event.get("owner", 0)), 1)
		assert_eq(int(event.get("entity_id", 0)), tc.entity_id)
		assert_eq(event.get("def_id"), &"building.town_center")
		assert_eq(event.get("severity"), &"building")
		assert_almost_eq(float(event.get("x", 0.0)), snappedf(pos.x, 0.05), 0.001)
		assert_true(SkirmishSnapshot.sanitize_event(event) == event, "relayed alert is canonical")
	world.under_attack_alert.emit(2, 999999, pos, &"unit")
	sim.advance(0.05)
	assert_eq(harness.events_for_slot(2, &"under_attack_alert").size(), 0, "unknown entity alert dropped")
	# Event sanitizer rejects forged/invalid alert shapes and accepts valid ones.
	var valid: Dictionary = {
		"seq": 4, "tick": 9, "type": &"under_attack_alert", "owner": 1, "entity_id": 5,
		"def_id": &"building.town_center", "severity": &"building", "x": 1.0, "y": 0.0, "z": 2.0,
	}
	assert_false(SkirmishSnapshot.sanitize_event(valid).is_empty(), "valid alert event accepted")
	for bad: Dictionary in [
		{"seq": 4, "tick": 9, "type": &"under_attack_alert", "owner": 0, "entity_id": 5, "def_id": &"building.town_center", "severity": &"building", "x": 1.0, "y": 0.0, "z": 2.0},
		{"seq": 4, "tick": 9, "type": &"under_attack_alert", "owner": 1, "entity_id": 5, "def_id": &"building.town_center", "severity": &"nuke", "x": 1.0, "y": 0.0, "z": 2.0},
		{"seq": 4, "tick": 9, "type": &"under_attack_alert", "owner": 1, "entity_id": 5, "def_id": &"building.town_center", "severity": &"unit", "x": NAN, "y": 0.0, "z": 2.0},
		{"seq": 4, "tick": 9, "type": &"under_attack_alert", "owner": 1, "entity_id": 5, "def_id": &"", "severity": &"unit", "x": 1.0, "y": 0.0, "z": 2.0},
		{"seq": 4, "tick": 9, "type": &"under_attack_alert", "owner": 1, "entity_id": 5, "def_id": &"building.town_center", "severity": &"unit", "x": 1.0, "y": 0.0, "z": 2.0, "extra": 1},
	]:
		assert_true(SkirmishSnapshot.sanitize_event(bad).is_empty(), "malformed alert rejected")
	sim.shutdown()
