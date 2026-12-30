extends "res://tests/framework/test_case.gd"
## Async loading-path parity tests: staged cooperative world start must produce
## the exact same starting entities/positions as the synchronous start path.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _snapshot_world(world: SkirmishWorld) -> Dictionary:
	var units: Array = []
	var unit_sum: Vector3 = Vector3.ZERO
	for player_id: int in [1, 2]:
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			var unit_id: StringName = unit.definition.unit_id if unit.definition != null else &""
			units.append([unit.entity_id, unit.owner_player_id, unit_id, unit.global_position])
			unit_sum += unit.global_position
	var resources: Array = []
	for resource: ResourceNodeEntity in world.get_resource_nodes():
		resources.append([
			resource.entity_id, resource.resource_kind, resource.get_remaining(),
			resource.global_position,
		])
	var buildings: Array = []
	for building: BuildingEntity in world.get_buildings(0):
		buildings.append([building.entity_id, building.owner_player_id, building.global_position])
	return {"units": units, "resources": resources, "buildings": buildings, "sum": unit_sum}


func _make_world(staged: bool) -> Dictionary:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AsyncLoadingWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": true, "fog_of_war_enabled": true,
		"heroes_enabled": true, "territory_enabled": false,
	})
	world.set_physics_process(false)
	if staged:
		await world.start_match_staged()
	else:
		world.start_match()
	var snapshot: Dictionary = _snapshot_world(world)
	world.queue_free()
	map.queue_free()
	await get_scene_tree().process_frame
	return snapshot


func test_staged_world_start_matches_sync_spawns() -> void:
	var sync_snapshot: Dictionary = await _make_world(false)
	var staged_snapshot: Dictionary = await _make_world(true)
	assert_eq(
		(staged_snapshot["units"] as Array).size(),
		(sync_snapshot["units"] as Array).size(),
		"unit count matches"
	)
	assert_eq(
		(staged_snapshot["resources"] as Array).size(),
		(sync_snapshot["resources"] as Array).size(),
		"resource node count matches"
	)
	assert_eq(staged_snapshot["sum"], sync_snapshot["sum"], "unit position sum matches")
	assert_eq(staged_snapshot["units"], sync_snapshot["units"], "unit ids/owners/types/positions match")
	assert_eq(
		staged_snapshot["resources"], sync_snapshot["resources"],
		"resource ids/kinds/amounts/positions match"
	)
	assert_eq(
		staged_snapshot["buildings"], sync_snapshot["buildings"],
		"starting building positions match"
	)
