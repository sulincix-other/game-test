extends "res://tests/framework/test_case.gd"
## Parity tests for the per-frame shared extraction used by
## SkirmishViewSync.build_frames: legacy per-viewer state/resources must match
## exactly (including encoded keyframe/delta frame bytes) and hidden enemy fog
## information must never leak to a viewer.


func _create_world(fog_enabled: bool = true) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "SharedInterestWorld"
	add_root_node(world)
	var roster: MatchRoster = MatchRoster.create_default(2, &"duel", 4242, MatchRoster.TEAM_MODE_FFA)
	world.configure(map, {}, {"fog_of_war_enabled": fog_enabled, "auto_attack_enabled": true}, roster)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _frames_equal(left: Array, right: Array) -> bool:
	if left.size() != right.size():
		return false
	for index: int in range(left.size()):
		var a: Dictionary = left[index] as Dictionary
		var b: Dictionary = right[index] as Dictionary
		var fa: PackedByteArray = a.get("f", PackedByteArray()) as PackedByteArray
		var fb: PackedByteArray = b.get("f", PackedByteArray()) as PackedByteArray
		if String(a.get("kind", "")) != String(b.get("kind", "")) or fa != fb:
			return false
	return true


func _assert_state_and_resources_parity(
	world: SkirmishWorld, roster: MatchRoster, expect_fog_hidden: bool = true
) -> void:
	var shared: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	for slot: int in [1, 2]:
		var legacy_state: Dictionary = SkirmishInterest.build_state(world, roster, slot)
		var shared_state: Dictionary = SkirmishInterest.build_state(world, roster, slot, shared)
		assert_true(
			JSON.stringify(legacy_state) == JSON.stringify(shared_state),
			"slot %d shared state equals legacy state" % slot
		)
		var legacy_resources: Array = SkirmishInterest.collect_resource_records(world, slot)
		var shared_resources: Array = SkirmishInterest.collect_resource_records(world, slot, shared)
		assert_true(
			JSON.stringify(legacy_resources) == JSON.stringify(shared_resources),
			"slot %d shared resource records equal legacy records" % slot
		)
		if slot == 1 and expect_fog_hidden:
			var records: Array = shared["resources"] as Array
			assert_true(shared_resources.size() < records.size(), "fog hides some resource nodes from viewer 1")
			for record: Dictionary in shared_resources:
				var position: Vector3 = _resource_position(world, int(record["id"]))
				assert_true(world.is_position_explored_to(1, position), "visible resource record is explored")


func _resource_position(world: SkirmishWorld, node_id: int) -> Vector3:
	var node: ResourceNodeEntity = world.get_resource_node_by_id(node_id)
	return node.global_position if node != null else Vector3.ZERO


func test_shared_extraction_hides_enemy_fog_and_matches_states() -> void:
	var world: SkirmishWorld = await _create_world()
	var roster: MatchRoster = world.get_roster() if world.has_method("get_roster") else MatchRoster.create_default(2, &"duel", 4242, MatchRoster.TEAM_MODE_FFA)
	var hidden_id: int = 0
	for player_id: int in [2]:
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if not world.is_entity_visible_to(1, unit):
				hidden_id = unit.entity_id
				break
		if hidden_id > 0:
			break
		for building: BuildingEntity in world.get_buildings(player_id):
			if not world.is_entity_visible_to(1, building):
				hidden_id = building.entity_id
				break
		if hidden_id > 0:
			break
	assert_greater(float(hidden_id), 0.0, "found an enemy entity hidden by fog from viewer 1")
	var shared: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	var viewer_state: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)
	var entities: Dictionary = viewer_state["entities"] as Dictionary
	assert_false(entities.has(hidden_id), "hidden enemy entity never leaks into viewer state")
	for raw_entry: Variant in entities.values():
		var entry: Dictionary = raw_entry as Dictionary
		var owner_id: int = int(entry.get("owner", 0))
		if owner_id != 1:
			var entity: Node3D = world.get_entity_by_id(int(entry.get("id", 0))) as Node3D
			if entity != null:
				assert_true(world.is_entity_visible_to(1, entity), "only fog-visible enemies appear in viewer state")
	_assert_state_and_resources_parity(world, roster)
	world.queue_free()
	var clear_world: SkirmishWorld = await _create_world(false)
	_assert_state_and_resources_parity(clear_world, roster, false)
	clear_world.queue_free()


func test_shared_extraction_frame_bytes_match_legacy_keyframe_and_delta() -> void:
	var world: SkirmishWorld = await _create_world()
	var roster: MatchRoster = MatchRoster.create_default(2, &"duel", 4242, MatchRoster.TEAM_MODE_FFA)
	var slots: Array[int] = [1, 2]
	var legacy_sync := SkirmishViewSync.new()
	var shared_sync := SkirmishViewSync.new()
	var elapsed: float = world.get_match_elapsed_seconds()
	var legacy_key: Dictionary = {}
	for slot: int in slots:
		legacy_key[slot] = legacy_sync.call(
			"_build_slot_frames", slot, 1, 100, elapsed, world, roster, 0, 0, false
		)
	var shared_key: Dictionary = shared_sync.build_frames(1, 100, elapsed, world, roster, slots, 0, 0, false)
	for slot: int in slots:
		assert_true(
			_frames_equal(legacy_key[slot] as Array, shared_key[slot] as Array),
			"slot %d keyframe bytes match legacy extraction" % slot
		)
		legacy_sync.handle_ack(slot, 1)
		shared_sync.handle_ack(slot, 1)
	world.advance(1.0 / 30.0)
	var next_elapsed: float = world.get_match_elapsed_seconds()
	var legacy_delta: Dictionary = {}
	for slot: int in slots:
		legacy_delta[slot] = legacy_sync.call(
			"_build_slot_frames", slot, 2, 101, next_elapsed, world, roster, 0, 0, false
		)
	var shared_delta: Dictionary = shared_sync.build_frames(2, 101, next_elapsed, world, roster, slots, 0, 0, false)
	for slot: int in slots:
		assert_true(
			_frames_equal(legacy_delta[slot] as Array, shared_delta[slot] as Array),
			"slot %d delta frame bytes match legacy extraction" % slot
		)
	world.queue_free()
