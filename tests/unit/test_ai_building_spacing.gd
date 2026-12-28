extends "res://tests/framework/test_case.gd"
## AI building placement keeps a clear walkable gap between structures instead
## of clumping them side-by-side against the Town Center.

const ENEMY: int = 2


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiSpacingWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func test_ai_placements_leave_spacing_from_town_center_and_each_other() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(tc, "enemy Town Center exists")
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai, "AI controller exists")
	if tc == null or ai == null:
		return
	assert_greater(
		SkirmishAiController.AI_BUILDING_SPACING_GAP, SkirmishWorld.PLACEMENT_GAP,
		"AI uses more breathing room than the bare world placement gap"
	)
	var definition: BuildingDefinition = world.get_building_definition(&"building.barracks")
	assert_not_null(definition)
	if definition == null:
		return
	var tc_obb: Dictionary = FootprintCollision.make_building_obb(
		tc.global_position, tc.definition.footprint, tc.get_yaw()
	)
	var placed: Array[Dictionary] = []
	for index: int in range(3):
		var spot: Vector3 = ai._find_placement(&"building.barracks")
		assert_true(is_finite(spot.x) and is_finite(spot.z), "AI finds placement %d near its base" % index)
		if not is_finite(spot.x):
			break
		var check: Dictionary = world.can_place_building(ENEMY, &"building.barracks", spot, false)
		assert_true(bool(check.get("ok", false)), "AI placement %d passes world validation: %s" % [index, str(check)])
		var snapped: Vector3 = BuildGrid.snap_for_definition(definition, spot)
		var candidate_obb: Dictionary = FootprintCollision.make_obb(
			Vector2(snapped.x, snapped.z), definition.footprint, 0.0
		)
		var required_gap: float = SkirmishAiController.AI_BUILDING_SPACING_GAP - 0.05
		assert_false(
			FootprintCollision.obb_overlap(candidate_obb, tc_obb, required_gap),
			"placement %d keeps AI spacing from the Town Center" % index
		)
		for previous: Dictionary in placed:
			assert_false(
				FootprintCollision.obb_overlap(
					candidate_obb, previous["obb"] as Dictionary, required_gap
				),
				"placement %d keeps AI spacing from earlier AI building %d" % [index, int(previous["index"])]
			)
		var spawned: BuildingEntity = world._spawn_building(
			ENEMY, &"building.barracks", snapped, true
		) as BuildingEntity
		assert_not_null(spawned, "spawned barracks fixture %d" % index)
		if spawned == null:
			break
		placed.append({
			"index": index,
			"obb": FootprintCollision.make_building_obb(
				spawned.global_position, spawned.definition.footprint, spawned.get_yaw()
			),
		})
	assert_eq(placed.size(), 3, "all three AI placements found and spawned")
