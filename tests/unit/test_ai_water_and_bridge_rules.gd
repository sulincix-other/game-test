extends "res://tests/framework/test_case.gd"
## AI naval water-size gate and wooden-bridge crossing rules: small incidental
## ponds/rivers must not trigger AI Docks/fleets, while short water gaps remain
## bridgeable even when naval play is disabled.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const AI_ID: int = 2


func _make_world(map_type: StringName, seed_value: int = 4242) -> Dictionary:
	var map: TestValleyMap = (load(MAP_SCENE_PATH) as PackedScene).instantiate() as TestValleyMap
	map.definition = MapGenerator.generate_for_match(seed_value, &"duel", 2, null, map_type)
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


func test_meaningful_naval_water_threshold() -> void:
	var small := MapDefinition.new()
	small.playable_bounds = Rect2(-30.0, -30.0, 60.0, 60.0)
	small.ground_size = Vector2(60.0, 60.0)
	small.water_center = Vector2.ZERO
	small.water_radius = 6.0
	assert_almost_eq(MapBiomeProfile.navigable_water_area(small), PI * 36.0, 0.01)
	assert_false(MapBiomeProfile.has_meaningful_naval_water(small), "tiny lake is not meaningful naval water")
	var large := MapDefinition.new()
	large.playable_bounds = Rect2(-30.0, -30.0, 60.0, 60.0)
	large.ground_size = Vector2(60.0, 60.0)
	large.water_center = Vector2.ZERO
	large.water_radius = 12.0
	assert_true(MapBiomeProfile.has_meaningful_naval_water(large), "large lake qualifies for naval")
	var two_ponds := MapDefinition.new()
	two_ponds.playable_bounds = Rect2(-40.0, -40.0, 80.0, 80.0)
	two_ponds.ground_size = Vector2(80.0, 80.0)
	two_ponds.extra_water_centers = PackedVector2Array([Vector2(-12.0, 0.0), Vector2(12.0, 0.0)])
	two_ponds.extra_water_radii = PackedFloat32Array([10.0, 10.0])
	assert_true(MapBiomeProfile.has_meaningful_naval_water(two_ponds), "two large ponds exceed threshold")
	var ocean := MapDefinition.new()
	ocean.playable_bounds = Rect2(-30.0, -30.0, 60.0, 60.0)
	ocean.ground_size = Vector2(60.0, 60.0)
	ocean.land_centers = PackedVector2Array([Vector2.ZERO])
	ocean.land_radii = PackedFloat32Array([8.0])
	assert_true(MapBiomeProfile.has_meaningful_naval_water(ocean), "ocean maps always qualify")


func test_archetype_water_gate_matches_generated_maps() -> void:
	for map_type: StringName in [&"badlands", &"riverlands", &"highlands", &"woodland", &"black_forest"]:
		var map_definition: MapDefinition = MapGenerator.generate_for_match(4242, &"duel", 2, null, map_type)
		assert_not_null(map_definition, "%s generated" % map_type)
		if map_definition == null:
			continue
		assert_false(
			MapBiomeProfile.has_meaningful_naval_water(map_definition),
			"%s incidental water is below meaningful naval size" % map_type
		)
	for map_type2: StringName in [&"ponds", &"marshlands", &"twin_lakes", &"sea", &"island"]:
		var map_definition2: MapDefinition = MapGenerator.generate_for_match(4242, &"duel", 2, null, map_type2)
		assert_not_null(map_definition2, "%s generated" % map_type2)
		if map_definition2 == null:
			continue
		assert_true(
			MapBiomeProfile.has_meaningful_naval_water(map_definition2),
			"%s has meaningful naval water" % map_type2
		)


func test_ai_skips_dock_and_ships_on_small_water_map() -> void:
	var context: Dictionary = await _make_world(&"badlands")
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	assert_false(world.has_meaningful_naval_water(), "badlands water is too small for naval")
	assert_false(ai._has_meaningful_naval_water(), "AI sees small-water gate")
	var dock_definition: BuildingDefinition = world.get_building_definition(&"building.dock")
	assert_not_null(dock_definition, "dock definition exists")
	if dock_definition != null:
		var dock_spot: Vector3 = ai._placement_planner._find_dock_placement(dock_definition)
		assert_false(is_finite(dock_spot.x), "AI refuses dock placement on small water")
	ai._elapsed = 120.0
	assert_false(ai._construction_planner._try_start_dock_if_feudal(), "no dock rush on small water")
	assert_false(ai._production_planner._needs_first_ship(), "no first-ship saving on small water")


func test_ai_allows_naval_on_meaningful_water_map() -> void:
	var context: Dictionary = await _make_world(&"ponds")
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	assert_true(world.has_meaningful_naval_water(), "ponds map has meaningful naval water")
	assert_true(ai._has_meaningful_naval_water(), "AI sees meaningful water gate")
	var dock_definition: BuildingDefinition = world.get_building_definition(&"building.dock")
	if dock_definition != null:
		var dock_spot: Vector3 = ai._placement_planner._find_dock_placement(dock_definition)
		assert_true(is_finite(dock_spot.x), "AI can still place a dock on meaningful water")


func test_bridge_planner_finds_crossing_over_river() -> void:
	var map_definition: MapDefinition = MapGenerator.generate_for_match(4242, &"duel", 2, null, &"riverlands")
	assert_not_null(map_definition, "riverlands map generated")
	if map_definition == null:
		return
	var bounds: Rect2 = map_definition.playable_bounds
	var from_xz: Vector2 = map_definition.spawn_points[0]
	var to_xz: Vector2 = map_definition.spawn_points[1]
	var crossing: Dictionary = AiBridgePlanner.plan_crossing(map_definition, bounds, from_xz, to_xz)
	assert_false(crossing.is_empty(), "riverlands crossing found")
	if crossing.is_empty():
		return
	var segments: Array = crossing["segments"] as Array
	assert_greater(float(segments.size()), 1.0, "river crossing needs a bridge chain")
	assert_less_equal(float(segments.size()), float(AiBridgePlanner.MAX_SEGMENTS), "bridge chain capped")
	var yaw: float = float(crossing["yaw"])
	var expected_yaw: float = WallLinePlanner.get_free_yaw_for_direction(crossing["direction"] as Vector2)
	assert_almost_eq(yaw, expected_yaw, 0.001, "bridge yaw aligns with crossing direction")
	for raw_segment: Variant in segments:
		var position: Vector3 = (raw_segment as Dictionary)["position"] as Vector3
		assert_true(
			TerrainShape.is_water(map_definition, position.x, position.z, 0.0),
			"bridge segment center sits over water"
		)
		assert_true(bounds.has_point(Vector2(position.x, position.z)), "segment inside map bounds")


func test_bridge_planner_rejects_ocean_wide_lake_and_ford() -> void:
	var bounds := Rect2(-30.0, -30.0, 60.0, 60.0)
	var wide := MapDefinition.new()
	wide.playable_bounds = bounds
	wide.ground_size = Vector2(60.0, 60.0)
	wide.water_center = Vector2.ZERO
	wide.water_radius = 12.0
	assert_true(
		AiBridgePlanner.plan_crossing(wide, bounds, Vector2(-15.0, 0.0), Vector2(15.0, 0.0)).is_empty(),
		"lake wider than max bridge span is rejected"
	)
	var ford_map := MapDefinition.new()
	ford_map.playable_bounds = bounds
	ford_map.ground_size = Vector2(60.0, 60.0)
	ford_map.water_center = Vector2.ZERO
	ford_map.water_radius = 3.0
	ford_map.ford_points = PackedVector2Array([Vector2.ZERO])
	ford_map.ford_radius = 3.0
	assert_true(
		AiBridgePlanner.plan_crossing(ford_map, bounds, Vector2(-8.0, 0.0), Vector2(8.0, 0.0)).is_empty(),
		"shallow ford crossing needs no bridge"
	)
	var ocean_map: MapDefinition = MapGenerator.generate_for_match(4242, &"duel", 2, null, &"sea")
	assert_true(
		AiBridgePlanner.plan_crossing(
			ocean_map, ocean_map.playable_bounds, Vector2(-10.0, 0.0), Vector2(10.0, 0.0)
		).is_empty(),
		"ocean maps use ships rather than long bridge chains"
	)


func test_bridge_planner_builds_chain_and_opens_deck() -> void:
	var context: Dictionary = await _make_world(&"riverlands")
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	ai._elapsed = 30.0
	var tc: Vector3 = ai._get_own_town_center_position()
	for index: int in range(3):
		var spot: Vector3 = world.resolve_reachable_destination(
			Vector2(tc.x, tc.z), Vector2(tc.x + 2.0 + float(index), tc.z + 1.0)
		)
		world._spawn_unit(AI_ID, &"unit.militia", spot)
	var inventory: ResourceInventory = world._economies.get(AI_ID) as ResourceInventory
	if inventory != null:
		inventory.add(&"wood", 600)
		inventory.add(&"stone", 300)
		inventory.add(&"gold", 300)
		inventory.add(&"food", 300)
	ai._invalidate_world_cache()
	var target: Vector3 = world.get_buildings(1)[0].position
	var crossing: Dictionary = AiBridgePlanner.plan_crossing(
		world.get_map_definition(), world.get_bounds(),
		Vector2(tc.x, tc.z), Vector2(target.x, target.z)
	)
	assert_false(crossing.is_empty(), "AI target crossing exists")
	if crossing.is_empty():
		return
	assert_true(ai._bridge_planner.step(), "bridge planner starts bridge chain")
	var sites: Array[BuildingEntity] = []
	for building: BuildingEntity in world.get_buildings(AI_ID):
		if building.definition != null and building.definition.is_bridge:
			sites.append(building)
	assert_eq(sites.size(), (crossing["segments"] as Array).size(), "all bridge segments placed")
	for _tick: int in range(int(90.0 / (1.0 / 30.0))):
		world.advance(1.0 / 30.0)
		if ai._bridge_planner.get_completed_count() > 0:
			break
	assert_eq(ai._bridge_planner.get_completed_count(), 1, "bridge chain completed")
	for raw_segment: Variant in (crossing["segments"] as Array):
		var position: Vector3 = (raw_segment as Dictionary)["position"] as Vector3
		assert_true(
			world.is_position_on_bridge_deck(position.x, position.z, 0.2),
			"completed bridge deck covers each segment center"
		)
