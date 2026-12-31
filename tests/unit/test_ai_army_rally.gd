extends "res://tests/framework/test_case.gd"
## AI army rally point: land military producers receive a safe rally point near
## the home Town Center and idle fighters gather around it in spread formation
## slots instead of piling on one position.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const AI_ID: int = 2


func _make_world() -> Dictionary:
	var map: TestValleyMap = (load(MAP_SCENE_PATH) as PackedScene).instantiate() as TestValleyMap
	map.definition = MapGenerator.generate_for_match(4242, &"duel", 2, null, &"mainland")
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(true)
	world.start_match()
	return {"world": world, "map": map}


func test_rally_point_set_on_land_producer_not_town_center() -> void:
	var context: Dictionary = await _make_world()
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	ai._elapsed = 30.0
	var tc: BuildingEntity = ai._get_own_town_center()
	assert_not_null(tc, "AI town center exists")
	if tc == null:
		return
	var barracks_spot: Vector3 = world.resolve_reachable_destination(
		Vector2(tc.position.x, tc.position.z),
		Vector2(tc.position.x + 7.0, tc.position.z + 2.0)
	)
	var barracks: BuildingEntity = world._spawn_building(
		AI_ID, &"building.barracks", barracks_spot, true
	)
	assert_not_null(barracks, "AI barracks exists")
	ai._invalidate_world_cache()
	ai._army_rally.update()
	var rally: Vector3 = ai._army_rally.get_rally_point()
	assert_true(rally.is_finite(), "AI chooses a finite rally point")
	assert_true(world.has_rally_point(barracks.entity_id), "barracks rally point is set")
	assert_almost_eq(
		world.get_rally_point(barracks.entity_id).distance_to(rally), 0.0, 0.05,
		"stored barracks rally point matches AI rally point"
	)
	assert_false(world.has_rally_point(tc.entity_id), "Town Center keeps worker training unpulled")
	assert_less_equal(
		Vector2(rally.x - tc.position.x, rally.z - tc.position.z).length(), 10.0,
		"rally point stays near home town center"
	)
	assert_false(
		world.is_position_blocked_for_unit(rally.x, rally.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
		"rally point is walkable land"
	)


func test_gather_fighters_uses_distinct_formation_slots() -> void:
	var context: Dictionary = await _make_world()
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	ai._elapsed = 30.0
	var tc: Vector3 = ai._get_own_town_center_position()
	var barracks_spot: Vector3 = world.resolve_reachable_destination(
		Vector2(tc.x, tc.z), Vector2(tc.x + 7.0, tc.z + 2.0)
	)
	world._spawn_building(AI_ID, &"building.barracks", barracks_spot, true)
	ai._invalidate_world_cache()
	ai._army_rally.update()
	var fighters: Array[int] = []
	for index: int in range(6):
		var spot: Vector3 = world.resolve_reachable_destination(
			Vector2(tc.x, tc.z),
			Vector2(tc.x + 1.0 + float(index % 3), tc.z + 1.0 + float(index / 3))
		)
		fighters.append(world._spawn_unit(AI_ID, &"unit.militia", spot).entity_id)
	ai._invalidate_world_cache()
	var issued: int = ai._army_rally.gather_fighters(fighters)
	assert_greater(float(issued), 0.0, "gather orders issued")
	var targets: Array[Vector3] = []
	for entity_id: int in fighters:
		var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
		assert_not_null(unit, "fighter alive")
		if unit == null:
			continue
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_MOVE, "fighter ordered to rally")
		var target: Vector3 = unit.get_move_target()
		targets.append(target)
		var rally: Vector3 = ai._army_rally.get_rally_point()
		assert_less_equal(
			Vector2(target.x - rally.x, target.z - rally.z).length(),
			9.0, "formation slot stays near rally point"
		)
	var distinct: Dictionary = {}
	for target: Vector3 in targets:
		distinct[target.snapped(Vector3.ONE * 0.25)] = true
	assert_greater(float(distinct.size()), 3.0, "fighters gather on distinct spread slots")
