extends "res://tests/framework/test_case.gd"
## Shared incremental resource index parity: spawn/remove/reclassify/carry
## updates, category lists and spatial rect collection against the live world.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_world() -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "ResourceIndexTestWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	world._tick_resource_nodes(1.0 / 30.0)
	return world


func _manual_eligible(world: SkirmishWorld) -> Array[ResourceNodeEntity]:
	var result: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in world._resource_node_entities:
		if node != null and is_instance_valid(node) and node.is_alive() \
				and node.get_remaining() > 0 and not node.is_carried():
			result.append(node)
	return result


func test_initial_index_matches_world_entities_and_categories() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var manual: Array[ResourceNodeEntity] = _manual_eligible(world)
	var indexed: Array[ResourceNodeEntity] = world.get_ai_resource_nodes()
	assert_eq(indexed.size(), manual.size(), "eligible count matches manual scan")
	for index: int in range(mini(indexed.size(), manual.size())):
		assert_eq(indexed[index], manual[index], "registration order preserved at %d" % index)
	var category_total: int = 0
	for category: StringName in [&"wood", &"stone", &"gold", &"food", &"fish", &"iron"]:
		for node: ResourceNodeEntity in world.get_resource_nodes_by_category(category):
			assert_true(world._world3_entity_hooks.get_resource_nodes_by_category(category).has(node))
			category_total += 1
	assert_eq(category_total, indexed.size(), "every eligible node belongs to one category")
	assert_true(world.get_resource_nodes_by_category(&"wood").size() > 0, "map has wood nodes")


func test_spawn_remove_and_reclassify_update_index_incrementally() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var wood_before: int = world.get_resource_nodes_by_category(&"wood").size()
	var bounds: Rect2 = world.get_bounds()
	var center := Vector3(
		bounds.position.x + bounds.size.x * 0.5, 0.0,
		bounds.position.y + bounds.size.y * 0.5
	)
	var circle: float = 6.0
	for angle_step: int in range(8):
		var angle: float = TAU * float(angle_step) / 8.0
		var probe := center + Vector3(cos(angle) * circle, 0.0, sin(angle) * circle)
		if world.is_position_blocked_for_unit(probe.x, probe.z, 0.3, &"land") \
				or world.is_naval_water_position(probe.x, probe.z, 0.2) \
				or world._is_mountain_blocked(probe.x, probe.z, 0.5):
			continue
		center = probe
		break
	var tree: ResourceNodeEntity = world._spawn_resource_node(&"tree", 30, Vector2(center.x, center.z), &"pine")
	assert_not_null(tree, "tree spawned")
	assert_true(world.get_ai_resource_nodes().has(tree), "spawned tree indexed")
	assert_true(world.get_resource_nodes_by_category(&"wood").has(tree), "spawned tree categorized as wood")
	var logs: ResourceNodeEntity = world.handle_tree_felled(tree)
	assert_not_null(logs, "tree felled into logs")
	assert_false(world.get_ai_resource_nodes().has(tree), "felled tree removed")
	assert_true(world.get_resource_nodes_by_category(&"wood").has(logs), "log pile added to wood")
	assert_eq(
		world.get_resource_nodes_by_category(&"wood").size(), wood_before + 1,
		"tree replaced by one log pile"
	)
	var stone: ResourceNodeEntity = world._spawn_resource_node(&"stone", 200, Vector2(center.x + 2.0, center.z + 2.0))
	assert_not_null(stone, "stone spawned")
	assert_true(world.get_resource_nodes_by_category(&"stone").has(stone), "stone categorized")
	world._unregister_entity(stone.entity_id, stone)
	stone.queue_free()
	assert_false(world.get_ai_resource_nodes().has(stone), "unregistered stone removed")


func test_carry_and_regrow_state_changes_update_index() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var bounds: Rect2 = world.get_bounds()
	var spot: Vector2 = Vector2(bounds.position.x + bounds.size.x * 0.5, bounds.position.y + bounds.size.y * 0.5)
	var worker: SkirmishUnitEntity = world._spawn_unit(1, &"unit.worker", Vector3(spot.x, 0.0, spot.y))
	var sheep: ResourceNodeEntity = world._spawn_resource_node(&"sheep", 110, spot + Vector2(3.0, 0.0))
	assert_not_null(sheep, "sheep spawned")
	assert_true(world.get_resource_nodes_by_category(&"food").has(sheep), "live sheep is food")
	sheep.set_carried_by(worker)
	world.notify_resource_node_state_changed(sheep)
	assert_false(world.get_ai_resource_nodes().has(sheep), "carried sheep excluded")
	assert_false(world.get_resource_nodes_by_category(&"food").has(sheep), "carried sheep removed from food")
	sheep.clear_carried_by()
	world.notify_resource_node_state_changed(sheep)
	assert_true(world.get_resource_nodes_by_category(&"food").has(sheep), "dropped sheep restored")
	var berry: ResourceNodeEntity = world._spawn_resource_node(&"berry", 1, spot + Vector2(-3.0, 0.0))
	assert_true(world.get_resource_nodes_by_category(&"food").has(berry), "ripe berry is food")
	assert_eq(berry.take(1), 1, "berry picked clean")
	berry.begin_regrow()
	world.notify_resource_node_state_changed(berry)
	assert_false(world.get_resource_nodes_by_category(&"food").has(berry), "regrowing berry excluded")
	berry.advance_behavior(999.0, [], {})
	world._world3_entity_hooks._on_berry_bush_regrown(berry)
	assert_true(world.get_resource_nodes_by_category(&"food").has(berry), "regrown berry restored")


func test_rect_collection_finds_static_and_dynamic_nodes() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var rect: Rect2 = world.get_bounds()
	var bounds_rect := Rect2(rect.position + Vector2(1.0, 1.0), rect.size - Vector2(2.0, 2.0))
	var collected: Array[ResourceNodeEntity] = []
	world.collect_resource_nodes_in_rect(bounds_rect, collected, true)
	assert_true(collected.size() > 0, "broad rect collects map resource nodes")
	var seen: Dictionary = {}
	for node: ResourceNodeEntity in collected:
		assert_false(seen.has(node.entity_id), "node %d appears once" % node.entity_id)
		seen[node.entity_id] = true
		assert_true(bounds_rect.has_point(Vector2(node.position.x, node.position.z)), "node inside rect")
	var manual: Array[ResourceNodeEntity] = _manual_eligible(world)
	for node: ResourceNodeEntity in manual:
		if bounds_rect.has_point(Vector2(node.position.x, node.position.z)):
			assert_true(seen.has(node.entity_id), "eligible node %d collected" % node.entity_id)
