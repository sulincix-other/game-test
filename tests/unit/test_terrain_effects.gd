extends "res://tests/framework/test_case.gd"
## Pure tests for TerrainEffects: hilltop, forest stealth, swamp slow, fords.


func test_open_ground_has_no_modifiers() -> void:
	var map: MapDefinition = _flat_map()
	var result: Dictionary = TerrainEffects.evaluate(map, 0.0, 0.0)
	assert_eq(result["zone"], TerrainEffects.ZONE_OPEN)
	assert_almost_eq(float(result["move_speed_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(result["range_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(result["damage_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(result["stealth_factor"]), 1.0, 0.0001)
	assert_eq(result["tags"], [&"open"])
	assert_eq((result["effects"] as Array).size(), 0)
	assert_false(TerrainEffects.is_hilltop(map, 0.0, 0.0))
	assert_false(TerrainEffects.is_forest(map, 0.0, 0.0))


func test_hilltop_grants_range_and_damage_bonus() -> void:
	var map: MapDefinition = _flat_map()
	map.ridge_centers = PackedVector2Array([Vector2(6.0, 6.0)])
	map.ridge_radius = 1.5
	map.ridge_height = 2.0
	var height: float = TerrainShape.height_at(map, 6.0, 6.0)
	assert_greater(height, TerrainEffects.hilltop_threshold(map), "ridge peak is elevated")
	assert_true(TerrainEffects.is_hilltop(map, 6.0, 6.0), "ridge peak is a hilltop")
	assert_false(TerrainEffects.is_hilltop(map, 0.0, 0.0), "flat centre is not a hilltop")
	var result: Dictionary = TerrainEffects.evaluate(map, 6.0, 6.0)
	assert_eq(result["zone"], TerrainEffects.ZONE_HILLTOP)
	assert_almost_eq(float(result["range_multiplier"]), 1.10, 0.0001, "hilltop +10% range")
	assert_almost_eq(float(result["damage_multiplier"]), 1.10, 0.0001, "hilltop +10% damage")
	assert_almost_eq(float(result["move_speed_multiplier"]), 1.0, 0.0001)
	assert_true((result["tags"] as Array).has(&"high_ground"))
	var effect_names: Array[StringName] = []
	for entry: Dictionary in result["effects"] as Array:
		effect_names.append(entry["effect"] as StringName)
	assert_eq(effect_names, [&"hilltop_range", &"hilltop_damage"])
	assert_almost_eq(TerrainEffects.get_range_multiplier(map, 6.0, 6.0), 1.10, 0.0001)
	assert_almost_eq(TerrainEffects.get_damage_multiplier(map, 6.0, 6.0), 1.10, 0.0001)
	assert_almost_eq(float(TerrainEffects.get_hilltop_bonuses()["range_multiplier"]), 1.10, 0.0001)


func test_forest_grants_stealth_and_tags() -> void:
	var map: MapDefinition = _flat_map()
	map.forest_centers = PackedVector2Array([Vector2(-5.0, -4.0)])
	map.forest_radii = PackedFloat32Array([4.0])
	assert_true(TerrainEffects.is_forest(map, -5.0, -4.0), "inside forest radius")
	assert_true(TerrainEffects.is_forest(map, -2.0, -4.0), "inside forest edge")
	assert_false(TerrainEffects.is_forest(map, 5.0, 5.0), "outside forest radius")
	var result: Dictionary = TerrainEffects.evaluate(map, -5.0, -4.0)
	assert_eq(result["zone"], TerrainEffects.ZONE_FOREST)
	assert_almost_eq(float(result["stealth_factor"]), 0.5, 0.0001, "forest halves enemy detection radius")
	assert_almost_eq(TerrainEffects.get_stealth_factor(map, -5.0, -4.0), 0.5, 0.0001)
	assert_almost_eq(float(result["move_speed_multiplier"]), 0.9, 0.0001, "undergrowth slows slightly")
	var tags: Array[StringName] = result["tags"] as Array[StringName]
	assert_true(tags.has(&"forest") and tags.has(&"concealed"))
	var effect_names: Array[StringName] = []
	for entry: Dictionary in result["effects"] as Array:
		effect_names.append(entry["effect"] as StringName)
	assert_true(effect_names.has(&"forest_stealth"))
	assert_true(effect_names.has(&"forest_move"))
	var override_zones: Array[Dictionary] = [{"center": Vector2(3.0, 3.0), "radius": 2.0}]
	assert_true(TerrainEffects.is_forest(map, 3.5, 3.5, {"forest_zones": override_zones}))
	assert_false(TerrainEffects.is_forest(map, -5.0, -4.0, {"forest_zones": override_zones}))


func test_swamp_slows_movement_via_context_zones() -> void:
	var map: MapDefinition = _flat_map()
	var context: Dictionary = {"swamp_zones": [{"center": Vector2(1.0, 1.0), "radius": 3.0}]}
	assert_true(TerrainEffects.is_swamp(map, 1.0, 1.0, context))
	assert_false(TerrainEffects.is_swamp(map, 1.0, 1.0), "no swamp zones without context")
	var result: Dictionary = TerrainEffects.evaluate(map, 2.0, 1.5, context)
	assert_eq(result["zone"], TerrainEffects.ZONE_SWAMP)
	assert_almost_eq(float(result["move_speed_multiplier"]), 0.65, 0.0001, "swamp slow x0.65")
	assert_almost_eq(TerrainEffects.get_move_speed_multiplier(map, 2.0, 1.5, context), 0.65, 0.0001)
	var tags: Array[StringName] = result["tags"] as Array[StringName]
	assert_true(tags.has(&"swamp") and tags.has(&"slow"))
	assert_eq((result["effects"] as Array).size(), 1)
	var first_effect: Dictionary = (result["effects"] as Array)[0] as Dictionary
	assert_eq(first_effect["effect"], &"swamp_slow")
	assert_almost_eq(float(first_effect["multiplier"]), 0.65, 0.0001)
	var outside: Dictionary = TerrainEffects.evaluate(map, -2.0, 2.0, context)
	assert_eq(outside["zone"], TerrainEffects.ZONE_OPEN)


func test_ford_crossing_and_water_zone() -> void:
	var map: MapDefinition = _flat_map()
	map.river_points = PackedVector2Array([Vector2(-10.0, 0.0), Vector2(10.0, 0.0)])
	map.river_width = 4.0
	map.ford_points = PackedVector2Array([Vector2(4.0, 0.0)])
	map.ford_radius = 1.8
	assert_true(TerrainEffects.is_ford(map, 4.0, 0.0), "ford centre is a ford")
	assert_false(TerrainEffects.is_ford(map, -4.0, 0.0), "river away from ford is not a ford")
	var ford_result: Dictionary = TerrainEffects.evaluate(map, 4.0, 0.0)
	assert_eq(ford_result["zone"], TerrainEffects.ZONE_FORD)
	assert_almost_eq(float(ford_result["move_speed_multiplier"]), 0.8, 0.0001, "ford speed x0.8")
	assert_almost_eq(TerrainEffects.get_move_speed_multiplier(map, 4.0, 0.0), 0.8, 0.0001)
	var tags: Array[StringName] = ford_result["tags"] as Array[StringName]
	assert_true(tags.has(&"ford") and tags.has(&"crossing"))
	var water_result: Dictionary = TerrainEffects.evaluate(map, -4.0, 0.0)
	assert_eq(water_result["zone"], TerrainEffects.ZONE_WATER)
	assert_true((water_result["tags"] as Array[StringName]).has(&"water"))
	assert_true(TerrainEffects.is_water(map, -4.0, 0.0))
	assert_false(TerrainEffects.is_water(map, 4.0, 0.0), "fords are walkable land")


func test_zone_precedence_and_null_definition_are_safe() -> void:
	var map: MapDefinition = _flat_map()
	map.ridge_centers = PackedVector2Array([Vector2(0.0, 0.0)])
	map.ridge_radius = 2.0
	map.ridge_height = 2.0
	map.forest_centers = PackedVector2Array([Vector2(0.0, 0.0)])
	map.forest_radii = PackedFloat32Array([3.0])
	assert_eq(TerrainEffects.get_zone(map, 0.0, 0.0), TerrainEffects.ZONE_FOREST, "forest overrides hilltop")
	var context: Dictionary = {"swamp_zones": [{"center": Vector2(0.0, 0.0), "radius": 5.0}]}
	assert_eq(TerrainEffects.get_zone(map, 0.0, 0.0, context), TerrainEffects.ZONE_SWAMP, "swamp overrides forest")
	var null_result: Dictionary = TerrainEffects.evaluate(null, 0.0, 0.0)
	assert_eq(null_result["zone"], TerrainEffects.ZONE_OPEN)
	assert_false(TerrainEffects.is_hilltop(null, 0.0, 0.0))
	assert_false(TerrainEffects.is_forest(null, 0.0, 0.0))
	assert_false(TerrainEffects.is_swamp(null, 0.0, 0.0))
	var real_map: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_not_null(real_map)
	if real_map != null:
		var forest_center: Vector2 = real_map.forest_centers[0]
		assert_true(TerrainEffects.is_forest(real_map, forest_center.x, forest_center.y), "test valley forest centre")
		var ford: Vector2 = real_map.ford_points[0]
		assert_eq(TerrainEffects.get_zone(real_map, ford.x, ford.y), TerrainEffects.ZONE_FORD)
		var spawn: Vector3 = real_map.spawn_position
		assert_true(TerrainEffects.evaluate(real_map, spawn.x, spawn.z)["zone"] != &"")


func test_vector3_zone_centers_are_supported() -> void:
	var map: MapDefinition = _flat_map()
	var context: Dictionary = {"swamp_zones": [{"center": Vector3(2.0, 1.5, -3.0), "radius": 2.0}]}
	assert_true(TerrainEffects.is_swamp(map, 2.0, -3.0, context), "Vector3 centres use x/z")
	assert_false(TerrainEffects.is_swamp(map, 2.0, 0.0, context), "y is ignored for zone membership")
	assert_false(TerrainEffects.is_swamp(map, 2.0, -3.0, {"swamp_zones": [{"center": Vector2(2.0, -3.0), "radius": 0.0}]}), "zero radius ignored")
	assert_false(TerrainEffects.is_swamp(map, 2.0, -3.0, {"swamp_zones": "bad"}))


func _flat_map() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"map.test_flat"
	map.display_name = "Flat Test"
	map.ground_size = Vector2(40.0, 40.0)
	map.terrain_subdivisions = 8
	map.terrain_hill_height = 0.0
	map.terrain_seed = 7
	map.playable_bounds = Rect2(-16.0, -16.0, 32.0, 32.0)
	map.spawn_position = Vector3(0.0, 0.0, 0.0)
	return map
