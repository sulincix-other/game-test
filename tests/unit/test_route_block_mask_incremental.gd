extends "res://tests/framework/test_case.gd"
## Incremental route mask updates must equal a from-scratch rebuild, clear-cell
## flags must never hide a blocked point, and connectivity must match routes.

const MaskScript = preload("res://scripts/domain/world/route_block_mask.gd")
const BOUNDS := Rect2(-40.0, -40.0, 80.0, 80.0)
const CELL: float = 0.3
const RADIUS: float = 0.38


func _ocean_map() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.terrain_seed = 77
	definition.land_centers = PackedVector2Array([Vector2(-20.0, -18.0), Vector2(20.0, 18.0)])
	definition.land_radii = PackedFloat32Array([15.0, 15.0])
	return definition


func _river_map() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.terrain_seed = 41
	definition.water_center = Vector2(-22.0, 20.0)
	definition.water_radius = 7.0
	definition.extra_water_centers = PackedVector2Array([Vector2(24.0, 22.0)])
	definition.extra_water_radii = PackedFloat32Array([5.0])
	definition.mountain_centers = PackedVector2Array([Vector2(20.0, -26.0)])
	definition.mountain_radii = PackedFloat32Array([8.0])
	definition.mountain_heights = PackedFloat32Array([6.0])
	definition.river_points = PackedVector2Array([
		Vector2(-40.0, -10.0), Vector2(-14.0, -2.0), Vector2(6.0, -12.0), Vector2(22.0, 2.0), Vector2(40.0, 6.0),
	])
	definition.river_width = 4.0
	definition.ford_points = PackedVector2Array([Vector2(6.0, -12.0)])
	definition.ford_radius = 3.0
	return definition


func _mask(definition: MapDefinition, domain: StringName) -> MaskScript:
	var mask: MaskScript = MaskScript.new()
	mask.configure(definition, BOUNDS, CELL, 0.3, RADIUS, domain, 0.85)
	return mask


func _flat(entries: Array[Vector3]) -> PackedFloat32Array:
	var flat := PackedFloat32Array()
	for entry: Vector3 in entries:
		flat.append_array([entry.x, entry.y, entry.z])
	return flat


func _random_entry(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(-39.0, 39.0), rng.randf_range(-39.0, 39.0), rng.randf_range(0.2, 1.1))


func test_incremental_updates_equal_full_rebuild() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	for domain: StringName in [&"land", &"naval"]:
		var definition: MapDefinition = _ocean_map()
		var incremental: MaskScript = _mask(definition, domain)
		var entries: Array[Vector3] = []
		for _index: int in range(220):
			entries.append(_random_entry(rng))
		incremental.get_cells(1, _flat(entries), PackedFloat32Array())
		for version: int in range(2, 14):
			for _removal: int in range(rng.randi_range(0, 5)):
				entries.remove_at(rng.randi_range(0, entries.size() - 1))
			for _addition: int in range(rng.randi_range(0, 4)):
				entries.append(_random_entry(rng))
			var cells: PackedByteArray = incremental.get_cells(version, _flat(entries), PackedFloat32Array())
			var fresh: MaskScript = _mask(definition, domain)
			var expected: PackedByteArray = fresh.get_cells(1, _flat(entries), PackedFloat32Array())
			assert_true(cells == expected, "%s cells match at version %d" % [domain, version])
			assert_true(
				incremental.get_cell_flags() == fresh.get_cell_flags(),
				"%s flags match at version %d" % [domain, version]
			)
			for _sample: int in range(60):
				var x: float = rng.randf_range(-39.0, 39.0)
				var z: float = rng.randf_range(-39.0, 39.0)
				assert_eq(incremental.is_point_blocked(x, z), fresh.is_point_blocked(x, z), "point matches")


func test_clear_flags_never_hide_blocked_terrain() -> void:
	for sample: Array in [[_ocean_map(), &"land"], [_ocean_map(), &"naval"], [_river_map(), &"land"]]:
		var domain: StringName = sample[1]
		var mask: MaskScript = _mask(sample[0] as MapDefinition, domain)
		mask.get_cells(1, PackedFloat32Array(), PackedFloat32Array())
		var flags: PackedByteArray = mask.get_cell_flags()
		var cols: int = floori(BOUNDS.size.x / CELL)
		var hidden: int = 0
		var clear_cells: int = 0
		for index: int in range(flags.size()):
			if flags[index] != 0:
				continue
			clear_cells += 1
			var corner := BOUNDS.position + Vector2(float(index % cols), float(index / cols)) * CELL
			for offset: Vector2 in [Vector2.ZERO, Vector2(CELL, 0.0), Vector2(0.0, CELL), Vector2(CELL, CELL)]:
				var point: Vector2 = corner + offset
				if mask.terrain_blocked_at(point.x, point.y):
					hidden += 1
		assert_eq(hidden, 0, "%s clear cells contain no blocked corner" % domain)
		assert_true(clear_cells > 1000, "%s interior is certified clear (%d)" % [domain, clear_cells])


func test_connectivity_matches_route_search() -> void:
	var definition: MapDefinition = _ocean_map()
	for domain: StringName in [&"land", &"naval"]:
		var mask: MaskScript = _mask(definition, domain)
		var cells: PackedByteArray = mask.get_cells(1, PackedFloat32Array(), PackedFloat32Array())
		var planner := RoutePlanner.new()
		planner.configure(RADIUS, domain, Callable(mask, "is_point_blocked"))
		planner.ensure_grid(1, BOUNDS, CELL, 0.3, cells)
		planner.set_cell_flags(mask.get_cell_flags())
		var points: Array[Vector2] = [
			Vector2(-20.0, -18.0), Vector2(-14.0, -12.0), Vector2(20.0, 18.0),
			Vector2(-36.0, 34.0), Vector2(34.0, -34.0), Vector2(0.0, 0.0),
		]
		for from: Vector2 in points:
			for to: Vector2 in points:
				var route: Dictionary = planner.find_path(from, to)
				var reached: bool = bool(route["ok"]) and not bool(route["no_path"])
				assert_eq(planner.can_connect(from, to), reached, "%s %s -> %s" % [domain, from, to])


func test_coarse_ship_routes_are_clear_and_cheap() -> void:
	var mask: MaskScript = _mask(_ocean_map(), &"naval")
	var cells: PackedByteArray = mask.get_cells(1, PackedFloat32Array(), PackedFloat32Array())
	var planners: Array[RoutePlanner] = []
	for coarse: bool in [false, true]:
		var planner := RoutePlanner.new()
		planner.configure(RADIUS, &"naval", Callable(mask, "is_point_blocked"))
		planner.set_coarse_search(coarse)
		planner.ensure_grid(1, BOUNDS, CELL, 0.3, cells)
		planner.set_cell_flags(mask.get_cell_flags())
		planners.append(planner)
	var from := Vector2(-38.0, -38.0)
	var to := Vector2(38.0, 38.0)
	var exact: Dictionary = planners[0].find_path(from, to)
	var coarse_route: Dictionary = planners[1].find_path(from, to)
	assert_false(bool(coarse_route["no_path"]), "coarse search reaches the goal")
	var lengths: Array[float] = []
	for route: Dictionary in [exact, coarse_route]:
		var previous: Vector2 = from
		var length: float = 0.0
		for point: Vector3 in route["waypoints"] as Array[Vector3]:
			var flat := Vector2(point.x, point.z)
			assert_true(planners[0].line_clear(previous, flat), "leg %s -> %s is navigable" % [previous, flat])
			length += previous.distance_to(flat)
			previous = flat
		assert_true(previous.distance_to(to) < 0.1, "route ends at the goal")
		lengths.append(length)
	assert_true(lengths[1] <= lengths[0] * 1.15, "coarse route stays short (%.1f vs %.1f)" % [lengths[1], lengths[0]])
	assert_true(
		planners[1].last_expansions * 3 < planners[0].last_expansions,
		"coarse search expands far less (%d vs %d)" % [planners[1].last_expansions, planners[0].last_expansions]
	)


func test_river_queries_match_terrain_shape() -> void:
	var definition: MapDefinition = _river_map()
	var mask: MaskScript = _mask(definition, &"land")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var mismatches: int = 0
	for _index: int in range(6000):
		var x: float = rng.randf_range(-39.0, 39.0)
		var z: float = rng.randf_range(-39.0, 39.0)
		var expected: bool = (
			TerrainShape.is_water(definition, x, z, -0.25)
			or TerrainShape.is_terrain_blocked(definition, x, z, -RADIUS)
		)
		if mask.terrain_blocked_at(x, z) != expected:
			mismatches += 1
	assert_eq(mismatches, 0, "mask terrain equals TerrainShape")
