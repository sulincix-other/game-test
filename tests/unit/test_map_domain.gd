extends "res://tests/framework/test_case.gd"
## Pure data tests for MapDefinition and the deterministic TerrainShape height field.

const MAP_PATH: String = "res://data/maps/test_valley.tres"


func test_test_valley_definition_loads_and_is_valid() -> void:
	var map: MapDefinition = load(MAP_PATH) as MapDefinition
	assert_not_null(map, "test_valley.tres should load as MapDefinition")
	if map == null:
		return
	assert_eq(map.map_id, &"map.test_valley")
	assert_eq(map.map_size_id, &"duel")
	assert_eq(map.ground_size, Vector2(144.0, 132.0))
	assert_eq(map.playable_bounds, Rect2(-72.0, -66.0, 144.0, 132.0), "playable bounds cover the full terrain ground")
	assert_eq(Rect2(-map.ground_size * 0.5, map.ground_size), map.playable_bounds, "no hidden ground rim before the black void")
	assert_true(map.is_valid(), "test valley should validate: %s" % str(map.validate()))
	var ground_rect := Rect2(-map.ground_size * 0.5, map.ground_size)
	assert_true(ground_rect.encloses(map.playable_bounds), "playable bounds must stay on the ground")


## Authored Test Valley is an open-field map: open central plain, compact
## edge-biased woods, low off-centre ridges and wide multiple fords.
func test_test_valley_is_open_field() -> void:
	var map: MapDefinition = load(MAP_PATH) as MapDefinition
	if map == null:
		return
	assert_eq(map.ford_points.size(), MapGenerator.ford_count_for_preset(MapSizePreset.ID_DUEL), "duel has 2 fords")
	assert_true(map.ford_radius >= 2.6, "duel fords are wide")
	assert_true(map.ridge_centers.size() == 2 and map.pass_points.size() == 1, "one low ridge pair")
	assert_true(map.ridge_height <= 0.75 + 0.001 and map.ridge_radius <= 6.4 + 0.001, "ridge is low and scaled with the expanded map")
	var profile: Dictionary = MapBiomeProfile.tree_profile(map.biome, map.map_type_id)
	assert_eq(map.forest_centers.size(), MapBiomeProfile.zones_per_player(profile) * map.get_spawn_count(), "duel keeps 3 woodline zones per spawn (6 total)")
	for radius: float in map.forest_radii:
		assert_true(radius <= MapGenerator.FOREST_RADIUS_EDGE.y + 0.001, "forest zones stay compact on expanded map (%.2f)" % radius)
	assert_true(map.has_mountains() and map.has_hills(), "authored valley carries mountains and hills")
	assert_true(map.mountain_centers.size() >= 2 and map.hill_centers.size() >= 2, "seed-317 sample keeps mirrored peak/hill pair")
	var metrics: Dictionary = MapOpenness.metrics(map)
	assert_greater(float(metrics["open_area_fraction"]), 0.83, "test valley open area (mountains excluded from open ground)")
	assert_greater(float(metrics["central_plain_open_fraction"]), 0.999, "central plain fully open")
	assert_greater(float(metrics["min_spawn_lane_width"]), 12.0, "wide spawn lane")
	assert_true(float(metrics["forest_coverage_fraction"]) < 0.11, "forests stay a small fraction")
	var open_space: PackedStringArray = MapOpenness.validate_open_space(map)
	assert_eq(open_space, PackedStringArray(), "authored valley meets expanded open-space thresholds: %s" % str(open_space))
	var buildable: Dictionary = MapOpenness.buildable_space(map)
	assert_true(float(buildable["min_clearing_open_fraction"]) >= 0.80, "spawn clearing open")
	assert_true(int(buildable["min_clearing_build_slots"]) >= 30, "spawn clearing holds settlement slots")
	assert_eq(int(metrics["ford_count"]), 2, "metric sees 2 fords")
	assert_almost_eq(float(metrics["min_ford_width"]), map.ford_radius * 2.0, 0.001, "ford width metric")


func test_map_definition_validation_rejects_bad_layouts() -> void:
	var map: MapDefinition = _valid_map()
	map.map_id = &""
	assert_true(_has_error(map, "map_id"))

	map = _valid_map()
	map.ground_size = Vector2(0.0, 10.0)
	assert_true(_has_error(map, "ground_size"))

	map = _valid_map()
	map.terrain_subdivisions = 1
	assert_true(_has_error(map, "terrain_subdivisions"))

	map = _valid_map()
	map.terrain_hill_height = -1.0
	assert_true(_has_error(map, "terrain_hill_height"))

	map = _valid_map()
	map.playable_bounds = Rect2(-40.0, -40.0, 80.0, 80.0)
	assert_true(_has_error(map, "inside ground_size"))

	map = _valid_map()
	map.spawn_position = Vector3(100.0, 0.0, 0.0)
	assert_true(_has_error(map, "inside playable_bounds"))


func test_spawn_area_is_flat_and_height_is_deterministic() -> void:
	var map: MapDefinition = load(MAP_PATH) as MapDefinition
	if map == null:
		return
	var first: float = TerrainShape.height_at(map, map.spawn_position.x, map.spawn_position.z)
	var second: float = TerrainShape.height_at(map, map.spawn_position.x, map.spawn_position.z)
	assert_almost_eq(first, 0.0, 0.0001, "spawn must sit on flat ground")
	assert_almost_eq(first, second, 0.0, "height field must be deterministic")
	var near_x: float = map.spawn_position.x + 1.5
	var near_z: float = map.spawn_position.z - 1.0
	assert_almost_eq(TerrainShape.height_at(map, near_x, near_z), 0.0, 0.0001, "inner clearing stays flat")


func test_heights_stay_bounded_inside_playable_bounds() -> void:
	var map: MapDefinition = load(MAP_PATH) as MapDefinition
	if map == null:
		return
	var bounds: Rect2 = map.playable_bounds
	# Lake bed can dip to water_level - water_depth; ridges stack on legacy hills.
	var minimum_allowed: float = minf(-map.terrain_hill_height, map.water_level - map.water_depth) - 0.001
	var feature_heights: float = 0.0
	for height: float in map.mountain_heights:
		feature_heights += height
	for height: float in map.hill_heights:
		feature_heights += height
	var maximum_allowed: float = (
		map.terrain_hill_height + TerrainShape.CENTRAL_HILL_HEIGHT
		+ map.ridge_height * float(maxi(map.ridge_centers.size(), 1)) + feature_heights + 0.001
	)
	var sample_minimum: float = INF
	var sample_maximum: float = -INF
	for iz: int in range(17):
		for ix: int in range(17):
			var x: float = lerpf(bounds.position.x, bounds.end.x, float(ix) / 16.0)
			var z: float = lerpf(bounds.position.y, bounds.end.y, float(iz) / 16.0)
			var height: float = TerrainShape.height_at(map, x, z)
			sample_minimum = minf(sample_minimum, height)
			sample_maximum = maxf(sample_maximum, height)
			assert_true(is_finite(height), "height must be finite at %f, %f" % [x, z])
			assert_greater(height, minimum_allowed, "height below allowed range at %f, %f" % [x, z])
			assert_less_equal(height, maximum_allowed, "height above allowed range at %f, %f" % [x, z])
	assert_greater(sample_maximum - sample_minimum, 0.2, "terrain should have gentle relief, not be flat")


func test_terrain_slopes_stay_navigable() -> void:
	var map: MapDefinition = load(MAP_PATH) as MapDefinition
	if map == null:
		return
	var bounds: Rect2 = map.playable_bounds
	var step: float = 0.5
	var maximum_slope_degrees: float = 0.0
	var z: float = bounds.position.y
	while z <= bounds.end.y:
		var x: float = bounds.position.x
		while x < bounds.end.x:
			if TerrainShape.mountain_distance(map, x, z) < 1.5:
				x += step
				continue
			var h0: float = TerrainShape.height_at(map, x, z)
			var h1: float = TerrainShape.height_at(map, x + step, z)
			var slope: float = rad_to_deg(atan(absf(h1 - h0) / step))
			maximum_slope_degrees = maxf(maximum_slope_degrees, slope)
			x += step
		z += step
	assert_less_equal(
		maximum_slope_degrees,
		map.nav_agent_max_slope,
		"steepest sampled slope %.2f should stay within navigation slope limit" % maximum_slope_degrees
	)


func test_snapped_height_clamps_outside_ground() -> void:
	var map: MapDefinition = load(MAP_PATH) as MapDefinition
	if map == null:
		return
	var far_point := Vector3(500.0, 0.0, -500.0)
	var snapped: float = TerrainShape.snapped_height_at(map, far_point)
	var edge: float = TerrainShape.height_at(map, map.ground_size.x * 0.5, -map.ground_size.y * 0.5)
	assert_almost_eq(snapped, edge, 0.0001)


func _valid_map() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"map.test"
	map.display_name = "Test"
	map.ground_size = Vector2(40.0, 40.0)
	map.terrain_subdivisions = 8
	map.playable_bounds = Rect2(-16.0, -16.0, 32.0, 32.0)
	map.spawn_position = Vector3(0.0, 0.0, 0.0)
	return map


func _has_error(map: MapDefinition, fragment: String) -> bool:
	for error: String in map.validate():
		if error.contains(fragment):
			return true
	return false
