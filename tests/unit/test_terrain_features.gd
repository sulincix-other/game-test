extends "res://tests/framework/test_case.gd"
## Pure tests for natural terrain features: MapDefinition mountain/hill fields,
## TerrainShape height profiles, blocking predicates, slope helper and
## validation rules. No scene, renderer or physics dependency.

const MAP_PATH: String = "res://data/maps/test_valley.tres"


func test_empty_feature_fields_keep_legacy_heights_bit_identical() -> void:
	var authored: MapDefinition = load(MAP_PATH) as MapDefinition
	assert_not_null(authored, "test_valley.tres loads")
	if authored == null:
		return
	# Authored Test Valley now carries sample mountains/hills; legacy parity is
	# verified on a feature-cleared copy so the authored sample stays intact.
	var map: MapDefinition = authored.duplicate(true) as MapDefinition
	MapMountainLayout.clear(map)
	assert_false(map.has_mountains(), "feature-cleared copy has no mountains")
	assert_false(map.has_hills(), "feature-cleared copy has no hills")
	assert_eq(TerrainShape.mountain_count(map), 0)
	assert_eq(TerrainShape.hill_count(map), 0)
	assert_eq(TerrainShape.get_mountain_blockers(map).size(), 0)
	assert_false(TerrainShape.is_mountain(map, 0.0, 0.0), "no mountain predicate on legacy map")
	assert_false(TerrainShape.is_terrain_blocked(map, 0.0, 0.0), "no terrain block on legacy map")
	assert_almost_eq(TerrainShape.mountain_distance(map, 0.0, 0.0), TerrainShape.NO_MOUNTAIN_DISTANCE, 0.0)
	assert_almost_eq(TerrainShape.hill_distance(map, 0.0, 0.0), TerrainShape.NO_HILL_DISTANCE, 0.0)
	var bounds: Rect2 = map.playable_bounds
	for iz: int in range(17):
		for ix: int in range(17):
			var x: float = lerpf(bounds.position.x, bounds.end.x, float(ix) / 16.0)
			var z: float = lerpf(bounds.position.y, bounds.end.y, float(iz) / 16.0)
			var legacy: float = _legacy_height(map, x, z)
			var current: float = TerrainShape.height_at(map, x, z)
			assert_eq(current, legacy, "legacy height must be bit-identical at %.2f, %.2f" % [x, z])


func test_mountain_peak_profile_monotonic_and_deterministic() -> void:
	var map: MapDefinition = _feature_map()
	var plain: MapDefinition = _feature_map()
	plain.mountain_centers = PackedVector2Array()
	plain.mountain_radii = PackedFloat32Array()
	plain.mountain_heights = PackedFloat32Array()
	plain.hill_centers = PackedVector2Array()
	plain.hill_radii = PackedFloat32Array()
	plain.hill_heights = PackedFloat32Array()
	var center: Vector2 = map.mountain_centers[0]
	var peak: float = map.mountain_heights[0]
	var delta_center: float = TerrainShape.height_at(map, center.x, center.y) - TerrainShape.height_at(plain, center.x, center.y)
	assert_almost_eq(delta_center, peak, 0.0001, "mountain peak rise equals mountain_heights[0]")
	var first: float = TerrainShape.height_at(map, center.x + 1.7, center.y - 2.3)
	assert_eq(first, TerrainShape.height_at(map, center.x + 1.7, center.y - 2.3), "deterministic height")
	var radius: float = map.mountain_radii[0]
	var core_radius: float = radius * TerrainShape.MOUNTAIN_CORE_FRACTION
	# Monotonic falloff along 8 compass directions from the peak to the rim.
	for direction_index: int in range(8):
		var angle: float = TAU * float(direction_index) / 8.0
		var dir := Vector2(cos(angle), sin(angle))
		var previous_delta: float = INF
		var steps: int = 24
		for step: int in range(steps + 1):
			var dist: float = radius * 1.2 * float(step) / float(steps)
			var sample := center + dir * dist
			var rise: float = TerrainShape.height_at(map, sample.x, sample.y) - TerrainShape.height_at(plain, sample.x, sample.y)
			assert_true(rise <= previous_delta + 0.00001, "mountain rise must not increase outward at dir %d dist %.2f" % [direction_index, dist])
			if dist > radius * 1.12 + 0.2:
				assert_almost_eq(rise, 0.0, 0.00001, "no mountain rise outside the footprint")
			previous_delta = rise
		assert_almost_eq(previous_delta, 0.0, 0.00001, "profile reaches zero at the rim")
	var edge: float = map.mountain_radii[0] * 1.12
	assert_almost_eq(TerrainShape.height_at(map, center.x, center.y + edge + 0.5) - TerrainShape.height_at(plain, center.x, center.y + edge + 0.5), 0.0, 0.00001)
	# Core stays steep (rocky cliffs) and the skirt is clearly above the walk limit.
	var core_mid: float = TerrainShape.get_slope_degrees(map, center.x, center.y + core_radius * 0.5)
	assert_greater(core_mid, 25.0, "mountain core slope is steep")
	var skirt_slope: float = TerrainShape.get_slope_degrees(map, center.x, center.y + core_radius + 0.25)
	assert_greater(skirt_slope, 30.0, "mountain cliff skirt exceeds the nav slope limit")
	var footprint_rise: float = TerrainShape.height_at(map, center.x, center.y + radius * 1.1) - TerrainShape.height_at(plain, center.x, center.y + radius * 1.1)
	assert_almost_eq(footprint_rise, 0.0, 0.00001, "wobbled footprint stays inside the 1.11 * radius bound")
	var shoulder_delta: float = (
		TerrainShape.height_at(map, center.x, center.y + core_radius)
		- TerrainShape.height_at(plain, center.x, center.y + core_radius)
	)
	assert_almost_eq(shoulder_delta, peak * TerrainShape.MOUNTAIN_SHOULDER_FRACTION, 0.002, "cliff shoulder sits at the core edge")


func test_mountain_blocking_predicate_and_blockers() -> void:
	var map: MapDefinition = _feature_map()
	var center: Vector2 = map.mountain_centers[0]
	var radius: float = map.mountain_radii[0]
	var blocking_radius: float = radius * TerrainShape.MOUNTAIN_CORE_FRACTION
	assert_true(TerrainShape.is_mountain(map, center.x, center.y), "centre is inside the core")
	assert_true(TerrainShape.is_terrain_blocked(map, center.x, center.y), "centre is blocked")
	assert_true(TerrainShape.is_mountain(map, center.x + blocking_radius * 0.97, center.y), "just inside the core edge")
	assert_false(TerrainShape.is_mountain(map, center.x + blocking_radius * 1.03, center.y), "just outside the core edge")
	assert_true(TerrainShape.is_mountain(map, center.x + blocking_radius * 1.03, center.y, -0.5), "negative margin expands the core")
	assert_false(TerrainShape.is_mountain(map, center.x + blocking_radius * 0.97, center.y, 0.5), "positive margin shrinks the core")
	assert_false(TerrainShape.is_mountain(map, 30.0, -24.0), "far ground is passable")
	assert_false(TerrainShape.is_terrain_blocked(map, 30.0, -24.0), "far ground is unblocked")
	assert_true(TerrainShape.is_mountain_cell(map, center.x, center.y), "cell inside footprint")
	assert_true(TerrainShape.is_mountain_cell(map, center.x + blocking_radius * 1.1, center.y), "cell on the skirt counts for meshes")
	assert_false(TerrainShape.is_mountain_cell(map, 30.0, -24.0), "far cell outside footprint")
	assert_almost_eq(TerrainShape.mountain_core_distance(map, center.x, center.y), -blocking_radius, 0.0001)
	var center_foot_d: float = TerrainShape.mountain_distance(map, center.x, center.y)
	assert_true(center_foot_d < -radius * 0.85 and center_foot_d > -radius * 1.12, "centre sits inside the wobbled footprint edge")
	assert_true(TerrainShape.mountain_distance(map, center.x + radius * 0.95, center.y) < 0.0, "inside footprint near the edge")
	assert_true(TerrainShape.mountain_distance(map, center.x + radius * 1.15, center.y) > 0.0, "outside footprint past the edge")
	assert_almost_eq(TerrainShape.mountain_distance(map, center.x + radius * 1.15, center.y), radius * 1.15 - TerrainShape.mountain_edge_radius(map, 0, 0.0), 0.0001, "signed distance uses the wobbled edge radius")
	var blockers: Array[Dictionary] = TerrainShape.get_mountain_blockers(map)
	assert_eq(blockers.size(), TerrainShape.mountain_count(map))
	assert_eq(blockers.size(), 2)
	var first: Dictionary = blockers[0]
	assert_eq(first["center"], center)
	assert_almost_eq(float(first["radius"]), radius, 0.0001)
	assert_almost_eq(float(first["blocking_radius"]), blocking_radius, 0.0001)
	assert_almost_eq(float(first["height"]), map.mountain_heights[0], 0.0001)
	assert_false(TerrainShape.is_mountain(map, 30.0, -24.0, -5.0), "small negative margin stays local")


func test_hill_raises_ground_walkably() -> void:
	var map: MapDefinition = _feature_map()
	var plain: MapDefinition = _feature_map()
	plain.hill_centers = PackedVector2Array()
	plain.hill_radii = PackedFloat32Array()
	plain.hill_heights = PackedFloat32Array()
	var center: Vector2 = map.hill_centers[0]
	var radius: float = map.hill_radii[0]
	var rise: float = map.hill_heights[0]
	assert_eq(TerrainShape.hill_count(map), 2, "two hills configured")
	assert_true(TerrainShape.is_hill(map, center.x, center.y), "hill centre inside footprint")
	assert_true(TerrainShape.is_hill(map, center.x + radius * 0.9, center.y, 0.0), "hill shoulder inside footprint")
	assert_false(TerrainShape.is_hill(map, center.x + radius + 0.2, center.y), "outside hill footprint")
	assert_false(TerrainShape.is_hill(map, center.x + radius * 0.95, center.y, 0.5), "positive margin shrinks the hill")
	assert_almost_eq(TerrainShape.hill_distance(map, center.x, center.y), -radius, 0.0001)
	var peak_delta: float = TerrainShape.height_at(map, center.x, center.y) - TerrainShape.height_at(plain, center.x, center.y)
	assert_almost_eq(peak_delta, rise, 0.0001, "hill peak rise equals hill_heights[0]")
	assert_almost_eq(TerrainShape.height_at(map, center.x + radius * 0.5, center.y) - TerrainShape.height_at(plain, center.x + radius * 0.5, center.y), rise * 0.5, 0.0001, "cosine bell midpoint")
	assert_almost_eq(TerrainShape.height_at(map, center.x + radius + 0.3, center.y) - TerrainShape.height_at(plain, center.x + radius + 0.3, center.y), 0.0, 0.0001, "hill falls to zero at the rim")
	assert_false(TerrainShape.is_terrain_blocked(map, center.x, center.y), "hills stay walkable")
	assert_almost_eq(TerrainShape.hill_distance(plain, 30.0, -24.0), TerrainShape.NO_HILL_DISTANCE, 0.0, "no-hill map returns the sentinel")
	assert_false(TerrainShape.is_hill(plain, 30.0, -24.0))
	# Slope across the walkable hill stays under the 30 degree navigation limit.
	var steepest: float = 0.0
	for step: int in range(25):
		var angle: float = TAU * float(step) / 25.0
		for ring: int in range(1, 10):
			var dist: float = radius * float(ring) / 10.0
			var sample: Vector2 = center + Vector2(cos(angle), sin(angle)) * dist
			steepest = maxf(steepest, TerrainShape.get_slope_degrees(map, sample.x, sample.y))
	assert_less_equal(steepest, map.nav_agent_max_slope, "hill slopes stay navigable (%.2f deg)" % steepest)
	var tallest_hill: float = 0.0
	for index: int in range(TerrainShape.hill_count(map)):
		var index_radius: float = map.hill_radii[index]
		if index_radius <= 0.0:
			continue
		var ratio: float = map.hill_heights[index] / index_radius
		assert_less_equal(ratio, 0.25, "authored hill ratio stays gentle")
		tallest_hill = maxf(tallest_hill, map.hill_heights[index])
	assert_greater(tallest_hill, 0.5, "hills are visible elevations")


func test_feature_heights_stay_finite_and_snapped_height_works() -> void:
	var map: MapDefinition = _feature_map()
	var bounds: Rect2 = map.playable_bounds
	var ground_half: Vector2 = map.ground_size * 0.5
	for iz: int in range(33):
		for ix: int in range(33):
			var x: float = lerpf(-ground_half.x, ground_half.x, float(ix) / 32.0)
			var z: float = lerpf(-ground_half.y, ground_half.y, float(iz) / 32.0)
			var height: float = TerrainShape.height_at(map, x, z)
			assert_true(is_finite(height), "height finite at %.1f, %.1f" % [x, z])
			var slope: float = TerrainShape.get_slope_degrees(map, x, z)
			assert_true(is_finite(slope) and slope >= 0.0 and slope < 90.0, "slope within [0, 90) at %.1f, %.1f" % [x, z])
			if ix % 4 == 0 and iz % 4 == 0:
				assert_true(is_finite(TerrainShape.height_at(map, bounds.position.x + bounds.size.x * 0.5, bounds.position.y + bounds.size.y * 0.5)))
	var far_point := Vector3(500.0, 0.0, -500.0)
	assert_almost_eq(
		TerrainShape.snapped_height_at(map, far_point),
		TerrainShape.height_at(map, ground_half.x, -ground_half.y),
		0.0001,
		"snapped_height_at clamps outside ground even with mountains"
	)
	var peak_sample: Vector2 = map.mountain_centers[0] + Vector2(map.mountain_radii[0] * 0.9, 0.0)
	assert_greater(TerrainShape.get_slope_degrees(map, peak_sample.x, peak_sample.y), 30.0, "mountain flank slope exceeds nav limit")


func test_suppression_near_spawn_and_water_keeps_pad_flat_and_lake_wet() -> void:
	var plain: MapDefinition = _feature_map()
	plain.hill_centers = PackedVector2Array()
	plain.hill_radii = PackedFloat32Array()
	plain.hill_heights = PackedFloat32Array()
	var map: MapDefinition = _feature_map()
	map.water_center = Vector2(2.0, 2.0)
	map.water_radius = 3.2
	map.water_depth = 0.65
	map.water_level = -0.35
	# Hill reaching into the spawn clearing from 9 m away: the flat pad wins.
	var hill_center := Vector2(map.spawn_position.x + 9.0, map.spawn_position.z)
	map.hill_centers = PackedVector2Array([hill_center])
	map.hill_radii = PackedFloat32Array([6.0])
	map.hill_heights = PackedFloat32Array([1.4])
	assert_eq(map.validate(), PackedStringArray(), "hill near spawn still validates: %s" % str(map.validate()))
	assert_almost_eq(TerrainShape.height_at(map, map.spawn_position.x, map.spawn_position.z), 0.0, 0.0001, "spawn pad stays exactly flat")
	assert_almost_eq(TerrainShape.height_at(map, map.spawn_position.x + 1.5, map.spawn_position.z - 1.0), 0.0, 0.0001, "inner clearing stays flat under a hill")
	# Lake remains a basin and the lake query still reports water.
	assert_true(TerrainShape.is_lake(map, 2.0, 2.0), "lake centre is water")
	assert_almost_eq(TerrainShape.height_at(map, 2.0, 2.0), map.water_level - map.water_depth, 0.001, "lake basin stays at full depth")
	var shore_x: float = 2.0 + TerrainShape.water_edge_radius(map, 0.0) + 0.95
	assert_almost_eq(TerrainShape.height_at(map, shore_x, 2.0), map.water_level - 0.10, 0.001, "lake shoulder keeps the shoreline band")
	var hill_rise: float = TerrainShape.height_at(map, hill_center.x, hill_center.y) - TerrainShape.height_at(plain, hill_center.x, hill_center.y)
	assert_greater(hill_rise, 0.2, "the same hill still rises outside the clearing")


func test_map_definition_validation_rejects_bad_feature_arrays() -> void:
	assert_eq(_feature_map().validate(), PackedStringArray(), "valid feature map validates")
	var cases: Array[Dictionary] = [
		{"field": "mountain_radii", "expect": "mountain_radii", "apply": func(m: MapDefinition) -> void: m.mountain_radii = PackedFloat32Array([8.0])},
		{"field": "mountain_heights", "expect": "mountain_heights", "apply": func(m: MapDefinition) -> void: m.mountain_heights = PackedFloat32Array([8.0, 0.0])},
		{"field": "mountain_radius_negative", "expect": "mountain_radii", "apply": func(m: MapDefinition) -> void: m.mountain_radii = PackedFloat32Array([-4.0, 6.5])},
		{"field": "mountain_radius_small", "expect": "mountain_radii", "apply": func(m: MapDefinition) -> void: m.mountain_radii = PackedFloat32Array([1.0, 6.5])},
		{"field": "mountain_height_negative", "expect": "mountain_heights", "apply": func(m: MapDefinition) -> void: m.mountain_heights = PackedFloat32Array([-3.0, 7.0])},
		{"field": "mountain_height_too_tall", "expect": "mountain_heights", "apply": func(m: MapDefinition) -> void: m.mountain_heights = PackedFloat32Array([99.0, 7.0])},
		{"field": "mountain_center_outside", "expect": "mountain_centers", "apply": func(m: MapDefinition) -> void: m.mountain_centers = PackedVector2Array([Vector2(80.0, 18.0), Vector2(-14.0, 10.0)])},
		{"field": "mountain_too_many", "expect": "at most 12", "apply": func(m: MapDefinition) -> void:
			m.mountain_centers = PackedVector2Array()
			m.mountain_radii = PackedFloat32Array()
			m.mountain_heights = PackedFloat32Array()
			for i: int in range(13):
				m.mountain_centers.append(Vector2(-28.0 + float(i % 7) * 9.0, 20.0 + float(i / 7) * 6.0))
				m.mountain_radii.append(3.0)
				m.mountain_heights.append(5.0)},
		{"field": "mountain_on_spawn", "expect": "spawn flat clearing", "apply": func(m: MapDefinition) -> void:
			m.mountain_centers = PackedVector2Array([Vector2(m.spawn_position.x + 7.0, m.spawn_position.z), Vector2(-14.0, 10.0)])},
		{"field": "mountain_in_lake", "expect": "overlaps water", "apply": func(m: MapDefinition) -> void:
			m.water_center = Vector2(2.0, 2.0)
			m.water_radius = 3.0
			m.mountain_centers = PackedVector2Array([Vector2(2.0, 7.0), Vector2(-14.0, 10.0)])},
		{"field": "hill_radii_mismatch", "expect": "hill_radii", "apply": func(m: MapDefinition) -> void: m.hill_radii = PackedFloat32Array([6.0])},
		{"field": "hill_heights_negative", "expect": "hill_heights", "apply": func(m: MapDefinition) -> void: m.hill_heights = PackedFloat32Array([1.2, -0.5])},
		{"field": "hill_radius_too_big", "expect": "hill_radii", "apply": func(m: MapDefinition) -> void: m.hill_radii = PackedFloat32Array([400.0, 7.0])},
		{"field": "hill_height_too_tall", "expect": "hill_heights", "apply": func(m: MapDefinition) -> void: m.hill_heights = PackedFloat32Array([1.2, 30.0])},
		{"field": "hill_too_many", "expect": "at most 16", "apply": func(m: MapDefinition) -> void:
			m.hill_centers = PackedVector2Array()
			m.hill_radii = PackedFloat32Array()
			m.hill_heights = PackedFloat32Array()
			for i: int in range(17):
				m.hill_centers.append(Vector2(-28.0 + float(i % 8) * 7.5, 22.0 + float(i / 8) * 4.0))
				m.hill_radii.append(3.0)
				m.hill_heights.append(1.0)},
	]
	for entry: Dictionary in cases:
		var map: MapDefinition = _feature_map()
		(entry["apply"] as Callable).call(map)
		assert_true(_has_error(map, String(entry["expect"])), "validation rejects %s (errors: %s)" % [String(entry["field"]), str(map.validate())])
	# If mountains are present, all three mountain arrays must be complete.
	var partial: MapDefinition = _feature_map()
	partial.mountain_radii = PackedFloat32Array()
	assert_true(_has_error(partial, "mountain_radii"))
	partial = _feature_map()
	partial.mountain_centers = PackedVector2Array()
	assert_true(_has_error(partial, "mountain_radii"), "radii without centers are also rejected")


func _feature_map() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"map.terrain_features_test"
	map.display_name = "Terrain Features Test"
	map.ground_size = Vector2(72.0, 66.0)
	map.terrain_subdivisions = 24
	map.terrain_hill_height = 0.6
	map.playable_bounds = Rect2(-32.0, -29.0, 64.0, 58.0)
	map.spawn_position = Vector3(-19.0, 0.0, -14.0)
	map.opposing_spawn = Vector3(20.0, 0.0, 14.0)
	map.mountain_centers = PackedVector2Array([Vector2(2.0, 17.0), Vector2(21.0, -9.0)])
	map.mountain_radii = PackedFloat32Array([8.0, 6.5])
	map.mountain_heights = PackedFloat32Array([8.0, 7.0])
	map.hill_centers = PackedVector2Array([Vector2(-5.0, 2.0), Vector2(-16.0, 15.0)])
	map.hill_radii = PackedFloat32Array([7.0, 6.0])
	map.hill_heights = PackedFloat32Array([1.2, 1.0])
	return map


func _has_error(map: MapDefinition, fragment: String) -> bool:
	for error: String in map.validate():
		if error.contains(fragment):
			return true
	return false


## Replicates the pre-feature height formula exactly to prove legacy maps are
## unchanged when mountain/hill arrays are empty.
func _legacy_height(definition: MapDefinition, x: float, z: float) -> float:
	var half_x: float = definition.ground_size.x * 0.5
	var half_z: float = definition.ground_size.y * 0.5
	var nx: float = clampf(x / half_x, -1.0, 1.0)
	var nz: float = clampf(z / half_z, -1.0, 1.0)
	var phase: float = float(definition.terrain_seed % 997) * 0.013
	var rolling: float = (
		sin(nx * 2.7 + phase) * cos(nz * 2.3 - phase * 0.6)
		+ 0.45 * sin((nx + nz) * 3.6 + phase * 1.4)
	) / 1.45
	var border: float = maxf(absf(nx), absf(nz))
	var edge_damping: float = 1.0 - smoothstep(0.82, 1.0, border)
	var hill_offset: Vector2 = Vector2(x, z) - TerrainShape.CENTRAL_HILL_CENTER
	var hill: float = TerrainShape.CENTRAL_HILL_HEIGHT * exp(
		-hill_offset.length_squared() / (2.0 * TerrainShape.CENTRAL_HILL_RADIUS * TerrainShape.CENTRAL_HILL_RADIUS)
	)
	var ridges: float = 0.0
	if not definition.ridge_centers.is_empty() and definition.ridge_height > 0.0:
		var sigma_sq: float = maxf(definition.ridge_radius * definition.ridge_radius, 0.0001)
		for center: Vector2 in definition.ridge_centers:
			ridges += definition.ridge_height * exp(-((x - center.x) * (x - center.x) + (z - center.y) * (z - center.y)) / (2.0 * sigma_sq))
	var spawn_offset: Vector2 = Vector2(x - definition.spawn_position.x, z - definition.spawn_position.z)
	var spawn_damping: float = smoothstep(TerrainShape.SPAWN_FLAT_INNER_RADIUS, TerrainShape.SPAWN_FLAT_OUTER_RADIUS, spawn_offset.length())
	var base: float = (rolling * definition.terrain_hill_height * edge_damping + hill + ridges) * spawn_damping
	if not definition.pass_points.is_empty():
		var pass_factor: float = 1.0
		for pass_point: Vector2 in definition.pass_points:
			pass_factor = minf(pass_factor, smoothstep(TerrainShape.PASS_FLAT_INNER_RADIUS, TerrainShape.PASS_FLAT_OUTER_RADIUS, Vector2(x, z).distance_to(pass_point)))
		base *= pass_factor
	if definition.has_ocean():
		base = TerrainShape._apply_ocean(definition, x, z, base)
	if definition.water_radius > 0.0:
		var lake_distance: float = TerrainShape.lake_signed_distance(definition, x, z)
		var lake_shoulder: float = 1.0 - smoothstep(0.9, TerrainShape.LAKE_SHOULDER_END, lake_distance)
		if lake_shoulder > 0.0:
			base = lerpf(base, definition.water_level - 0.10, lake_shoulder)
		var lake_weight: float = 1.0 - smoothstep(-1.2, 0.9, lake_distance)
		if lake_weight > 0.0:
			base = lerpf(base, definition.water_level - definition.water_depth, lake_weight)
	if definition.has_ponds():
		var pond_d: float = TerrainShape.pond_distance(definition, x, z)
		var pond_shoulder: float = 1.0 - smoothstep(0.8, TerrainShape.POND_SHOULDER_END, pond_d)
		if pond_shoulder > 0.0:
			base = lerpf(base, definition.water_level - 0.10, pond_shoulder)
		var pond_weight: float = 1.0 - smoothstep(-1.0, 0.8, pond_d)
		if pond_weight > 0.0:
			base = lerpf(base, definition.water_level - definition.water_depth, pond_weight)
	if definition.river_points.size() >= 2:
		var river_d: float = TerrainShape.river_distance(definition, x, z)
		var river_shoulder: float = 1.0 - smoothstep(definition.river_width * 0.5 + 1.0, definition.river_width * 0.5 + TerrainShape.RIVER_SHOULDER_END, river_d)
		if river_shoulder > 0.0:
			base = lerpf(base, definition.water_level - 0.10, river_shoulder)
		base = TerrainShape._apply_river(definition, x, z, base)
	base = TerrainShape._apply_ford_shoulders(definition, x, z, base, spawn_damping)
	var clearing_weight: float = smoothstep(TerrainShape.SPAWN_FLAT_INNER_RADIUS, TerrainShape.SPAWN_CLEARING_OUTER_RADIUS, spawn_offset.length())
	var clearing_target: float = 0.0
	if definition.has_ocean():
		clearing_target = definition.water_level + definition.land_elevation
	base = lerpf(clearing_target, base, clearing_weight)
	return base
