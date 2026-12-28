extends "res://tests/framework/test_case.gd"
## Focused contract tests for the precomputed route blocker mask + planner
## precomputed-grid/pocket-probe integration (pure domain, no scene boot).

const RouteBlockMask = preload("res://scripts/domain/world/route_block_mask.gd")


func _make_definition() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.ground_size = Vector2(80.0, 60.0)
	definition.playable_bounds = Rect2(-40.0, -30.0, 80.0, 60.0)
	definition.terrain_seed = 7
	definition.water_center = Vector2(-15.0, 0.0)
	definition.water_radius = 6.0
	definition.water_level = -0.35
	definition.water_depth = 0.65
	definition.mountain_centers = PackedVector2Array([Vector2(18.0, 8.0)])
	definition.mountain_radii = PackedFloat32Array([5.0])
	definition.mountain_heights = PackedFloat32Array([3.0])
	return definition


func _append_obb(flat: PackedFloat32Array, center: Vector2, half: Vector2, yaw: float) -> void:
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	flat.append(center.x)
	flat.append(center.y)
	flat.append(half.x)
	flat.append(half.y)
	flat.append(c)
	flat.append(s)
	flat.append(half.x * absf(c) + half.y * absf(s))
	flat.append(half.x * absf(s) + half.y * absf(c))


func _make_mask() -> Variant:
	var mask: Variant = RouteBlockMask.new()
	mask.configure(_make_definition(), Rect2(-40.0, -30.0, 80.0, 60.0), 0.3, 0.3, 0.38, &"land", 0.85)
	return mask


func test_mask_terrain_obstacle_and_obb_cells_and_points() -> void:
	var mask: Variant = _make_mask()
	var obstacles := PackedFloat32Array([10.0, 0.0, 0.55])
	var obbs := PackedFloat32Array()
	_append_obb(obbs, Vector2(0.0, 12.0), Vector2(1.0, 0.5), 0.0)
	var cells: PackedByteArray = mask.get_cells(1, obstacles, obbs)
	var cols: int = mask._cols
	var rows: int = mask._rows
	assert_eq(cells.size(), cols * rows, "cell mask covers full grid")
	# Grid border cells outside the move inset are blocked; open interior cells passable.
	assert_eq(cells[0], 2, "corner border cell blocked")
	assert_eq(cells[(rows / 2) * cols + cols / 2], 1, "open centre cell passable")
	# Exact terrain blockers: lake centre, mountain core, obstacle disc, OBB centre.
	assert_true(mask.terrain_blocked_at(-15.0, 0.0), "lake centre blocked")
	assert_true(mask.terrain_blocked_at(18.0, 8.0), "mountain core blocked")
	assert_true(mask.is_point_blocked(-15.0, 0.0), "lake point blocked")
	assert_true(mask.is_point_blocked(18.0, 8.0), "mountain point blocked")
	assert_true(mask.is_point_blocked(10.0, 0.0), "natural obstacle point blocked")
	assert_true(mask.is_point_blocked(10.8, 0.0), "expanded obstacle radius blocks")
	assert_false(mask.is_point_blocked(11.2, 0.0), "outside expanded obstacle radius clear")
	assert_true(mask.is_point_blocked(0.0, 12.0), "OBB centre blocked")
	assert_true(mask.is_point_blocked(1.3, 12.0), "OBB + body radius blocks")
	assert_false(mask.is_point_blocked(1.6, 12.0), "outside OBB + body radius clear")
	# Cell centres agree with the exact point predicate across sampled cells.
	for index: int in range(0, cells.size(), 97):
		var row: int = index / cols
		var col: int = index % cols
		var x: float = mask._origin.x + (float(col) + 0.5) * mask._cell_size
		var z: float = mask._origin.y + (float(row) + 0.5) * mask._cell_size
		var passable: bool = cells[index] == 1
		var expected: bool = mask._safe_rect.has_point(Vector2(x, z)) and not mask.is_point_blocked(x, z)
		assert_eq(passable, expected, "cell parity at %d,%d" % [col, row])


func test_mask_version_update_keeps_static_and_updates_dynamic_blockers() -> void:
	var mask: Variant = _make_mask()
	var obstacles := PackedFloat32Array([10.0, 0.0, 0.55])
	var obbs := PackedFloat32Array()
	var cells_v1: PackedByteArray = mask.get_cells(1, obstacles, obbs)
	assert_true(mask.matches_version(1), "version recorded")
	assert_true(mask.is_point_blocked(10.0, 0.0), "obstacle blocks before removal")
	var cells_v2: PackedByteArray = mask.get_cells(2, PackedFloat32Array(), PackedFloat32Array())
	assert_true(mask.matches_version(2), "version advanced")
	assert_false(mask.is_point_blocked(10.0, 0.0), "removed obstacle clears point")
	assert_true(mask.is_point_blocked(-15.0, 0.0), "static lake remains blocked")
	var cols: int = mask._cols
	var tree_col: int = floori((10.0 - mask._origin.x) / mask._cell_size)
	var tree_row: int = floori((0.0 - mask._origin.y) / mask._cell_size)
	var tree_idx: int = tree_row * cols + tree_col
	assert_eq(cells_v1[tree_idx], 2, "obstacle cell blocked in v1")
	assert_eq(cells_v2[tree_idx], 1, "obstacle cell passable in v2")
	assert_eq(cells_v1.size(), cells_v2.size(), "grid size stable across versions")
	assert_true(mask.last_static_ms >= 0.0 and mask.last_dynamic_ms >= 0.0, "diagnostics recorded")


func test_precomputed_planner_routes_around_blockers_and_rejects_pocket() -> void:
	var mask: Variant = _make_mask()
	var obstacles := PackedFloat32Array([10.0, 0.0, 0.55])
	var obbs := PackedFloat32Array()
	# Closed four-wall box around (0, -16) made of four thick OBB sides.
	_append_obb(obbs, Vector2(0.0, -18.0), Vector2(2.5, 0.4), 0.0)
	_append_obb(obbs, Vector2(0.0, -14.0), Vector2(2.5, 0.4), 0.0)
	_append_obb(obbs, Vector2(-2.5, -16.0), Vector2(0.4, 2.0), 0.0)
	_append_obb(obbs, Vector2(2.5, -16.0), Vector2(0.4, 2.0), 0.0)
	var cells: PackedByteArray = mask.get_cells(1, obstacles, obbs)
	var planner := RoutePlanner.new()
	planner.configure(0.38, &"land", Callable(mask, "is_point_blocked"))
	planner.ensure_grid(1, Rect2(-40.0, -30.0, 80.0, 60.0), 0.3, 0.3, cells)
	var route: Dictionary = planner.find_path(Vector2(-25.0, 0.0), Vector2(25.0, 0.0))
	assert_true(bool(route["ok"]), "precomputed route ok")
	assert_false(bool(route["no_path"]), "route around blockers exists")
	var waypoints: Array = route["waypoints"] as Array
	assert_greater(float(waypoints.size()), 0.0, "route detours around blocked cells")
	var prev := Vector2(-25.0, 0.0)
	for raw_point: Variant in waypoints:
		var point: Vector3 = raw_point as Vector3
		var next := Vector2(point.x, point.z)
		var steps: int = maxi(1, ceili(prev.distance_to(next) / 0.1))
		for step: int in range(steps + 1):
			var sample: Vector2 = prev.lerp(next, float(step) / float(steps))
			assert_false(mask.is_point_blocked(sample.x, sample.y), "leg stays clear of blockers")
		prev = next
	# Closed pocket at (0,-16): unreachable result must stay bounded and partial.
	var pocket_route: Dictionary = planner.find_path(Vector2(-10.0, -16.0), Vector2(0.0, -16.0))
	assert_true(bool(pocket_route["ok"]), "pocket returns partial route")
	assert_true(bool(pocket_route["no_path"]), "enclosed pocket reports no_path")
	assert_true(bool(pocket_route["adjusted"]), "pocket target adjusted")
	assert_less_equal(
		float(planner.last_expansions), float(RoutePlanner.UNREACHABLE_PARTIAL_EXPANSIONS),
		"pocket search bounded by partial expansion cap"
	)
	var second: Dictionary = planner.find_path(Vector2(-10.0, -16.0), Vector2(0.0, -16.0))
	assert_eq(
		(second["waypoints"] as Array).size(), (pocket_route["waypoints"] as Array).size(),
		"pocket partial route deterministic"
	)
	assert_false(planner.is_position_passable(Vector2(60.0, 60.0)), "out-of-bounds position rejected")
