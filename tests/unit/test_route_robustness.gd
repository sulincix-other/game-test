extends "res://tests/framework/test_case.gd"
## Bounded disconnected-pocket robustness for RoutePlanner (#19):
## large walled arenas, separated islands on the huge 352x324 grid, long
## reachable detours and deterministic partial-approach fallback.

const CELL: float = 0.3
const INSET: float = 0.3


func _make_planner(req_cols: int, req_rows: int, is_blocked_cell: Callable) -> RoutePlanner:
	var cs: float = CELL
	var bounds := Rect2(0.0, 0.0, float(req_cols) * cs, float(req_rows) * cs)
	var cols: int = maxi(1, floori(bounds.size.x / cs))
	var rows: int = maxi(1, floori(bounds.size.y / cs))
	var cells := PackedByteArray()
	cells.resize(cols * rows)
	var safe := Rect2(INSET, INSET, bounds.size.x - INSET * 2.0, bounds.size.y - INSET * 2.0)
	for r: int in range(rows):
		var z: float = (float(r) + 0.5) * cs
		var row_base: int = r * cols
		for c: int in range(cols):
			var x: float = (float(c) + 0.5) * cs
			if not safe.has_point(Vector2(x, z)) or bool(is_blocked_cell.call(c, r)):
				cells[row_base + c] = 2
			else:
				cells[row_base + c] = 1
	var planner := RoutePlanner.new()
	planner.configure(0.38, &"land", func(x: float, z: float) -> bool:
		var gc: int = floori(x / cs)
		var gr: int = floori(z / cs)
		if gc < 0 or gr < 0 or gc >= cols or gr >= rows:
			return true
		return cells[gr * cols + gc] == 2
	)
	planner.ensure_grid(1, bounds, cs, INSET, cells)
	return planner


func _cell_center(c: int, r: int) -> Vector2:
	return Vector2((float(c) + 0.5) * CELL, (float(r) + 0.5) * CELL)


func _wall_ring(c: int, r: int) -> bool:
	var left: bool = c >= 100 and c < 108
	var right: bool = c >= 292 and c < 300
	var top: bool = r >= 100 and r < 108
	var bottom: bool = r >= 292 and r < 300
	if left or right:
		return r >= 100 and r < 300
	if top or bottom:
		return c >= 100 and c < 300
	return false


func test_large_walled_pocket_unreachable_is_bounded_partial_and_deterministic() -> void:
	var cols: int = 400
	var rows: int = 400
	var planner: RoutePlanner = _make_planner(cols, rows, _wall_ring)
	var from: Vector2 = _cell_center(20, 20)
	var inside: Vector2 = _cell_center(200, 200)
	assert_true(planner.is_cell_passable(planner.world_to_cell(inside)), "arena interior is large passable space")
	var start_usec: int = Time.get_ticks_usec()
	var route: Dictionary = planner.find_path(from, inside)
	var elapsed_ms: float = float(Time.get_ticks_usec() - start_usec) / 1000.0
	assert_true(bool(route["ok"]), "unreachable large pocket still returns a partial route")
	assert_true(bool(route["no_path"]), "large walled arena reports no_path")
	assert_true(bool(route["adjusted"]), "large walled arena adjusts target")
	assert_less_equal(float(planner.last_expansions), float(RoutePlanner.UNREACHABLE_PARTIAL_EXPANSIONS), "large pocket expansions stay bounded")
	assert_less_equal(elapsed_ms, 250.0, "large pocket query stays low-ms (%.1f ms)" % elapsed_ms)
	var waypoints: Array = route["waypoints"] as Array
	assert_greater(float(waypoints.size()), 0.0, "partial route leads toward the arena edge")
	var target: Vector3 = route["target"] as Vector3
	var target2 := Vector2(target.x, target.z)
	assert_true(planner.is_position_passable(target2), "partial target is a clear reachable cell")
	assert_true(planner.is_cell_passable(planner.world_to_cell(inside)), "goal cell itself is passable inside the sealed arena")
	var second: Dictionary = planner.find_path(from, inside)
	assert_eq(planner.last_expansions, int(RoutePlanner.UNREACHABLE_PARTIAL_EXPANSIONS), "repeat bounded expansions")
	assert_eq((second["waypoints"] as Array).size(), waypoints.size(), "repeat partial waypoint count deterministic")
	assert_true((second["target"] as Vector3).is_equal_approx(target), "repeat partial target deterministic")
	var fresh: RoutePlanner = _make_planner(cols, rows, _wall_ring)
	var fresh_route: Dictionary = fresh.find_path(from, inside)
	assert_eq(fresh.last_expansions, RoutePlanner.UNREACHABLE_PARTIAL_EXPANSIONS, "fresh planner bounded expansions")
	assert_true((fresh_route["target"] as Vector3).is_equal_approx(target), "fresh planner partial target deterministic")
	for i: int in range(waypoints.size()):
		assert_true((waypoints[i] as Vector3).is_equal_approx((second["waypoints"] as Array)[i] as Vector3), "partial waypoint %d deterministic" % i)


func test_separated_large_islands_on_huge_grid_reject_fast() -> void:
	var cs: float = CELL
	var bounds := Rect2(0.0, 0.0, 352.0, 324.0)
	var cols: int = maxi(1, floori(bounds.size.x / cs))
	var rows: int = maxi(1, floori(bounds.size.y / cs))
	var cells := PackedByteArray()
	cells.resize(cols * rows)
	cells.fill(1)
	for r: int in range(rows):
		var row_base: int = r * cols
		for c: int in range(580, 592):
			cells[row_base + c] = 2
		if r == 0 or r == rows - 1:
			for c: int in range(cols):
				cells[row_base + c] = 2
	for r: int in range(rows):
		cells[r * cols] = 2
		cells[r * cols + cols - 1] = 2
	var planner := RoutePlanner.new()
	planner.configure(0.38, &"land", func(x: float, z: float) -> bool:
		var gc: int = floori(x / cs)
		var gr: int = floori(z / cs)
		if gc < 0 or gr < 0 or gc >= cols or gr >= rows:
			return true
		return cells[gr * cols + gc] == 2
	)
	planner.ensure_grid(1, bounds, cs, INSET, cells)
	var from: Vector2 = _cell_center(120, 120)
	var to: Vector2 = _cell_center(cols - 60, rows - 60)
	var start_usec: int = Time.get_ticks_usec()
	var route: Dictionary = planner.find_path(from, to)
	var elapsed_ms: float = float(Time.get_ticks_usec() - start_usec) / 1000.0
	assert_true(bool(route["no_path"]), "separated huge landmasses report no_path")
	assert_true(bool(route["ok"]), "separated islands return partial approach")
	assert_less_equal(float(planner.last_expansions), float(RoutePlanner.UNREACHABLE_PARTIAL_EXPANSIONS), "separated island expansions bounded")
	assert_less_equal(elapsed_ms, 250.0, "huge separated-island query stays low-ms (%.1f ms)" % elapsed_ms)
	assert_true(planner.is_position_passable(Vector2((route["target"] as Vector3).x, (route["target"] as Vector3).z)), "separated island partial target is clear")
	assert_true(planner.last_component_build_ms >= 0.0 and planner.last_component_build_ms < 250.0, "run-length component build stays bounded")


func test_long_reachable_detour_across_map_still_succeeds() -> void:
	var cols: int = 453
	var rows: int = 413
	var planner: RoutePlanner = _make_planner(cols, rows, _wall_ring)
	var from: Vector2 = _cell_center(60, 60)
	var to: Vector2 = _cell_center(390, 360)
	var route: Dictionary = planner.find_path(from, to)
	assert_true(bool(route["ok"]), "long detour route ok")
	assert_false(bool(route["no_path"]), "long detour around the walled arena is reachable")
	var waypoints: Array = route["waypoints"] as Array
	assert_greater(float(waypoints.size()), 0.0, "long detour emits waypoints")
	var previous: Vector2 = from
	for raw_point: Variant in waypoints:
		var point: Vector3 = raw_point as Vector3
		var next := Vector2(point.x, point.z)
		var steps: int = maxi(1, ceili(previous.distance_to(next) / 0.1))
		for step: int in range(steps + 1):
			var sample: Vector2 = previous.lerp(next, float(step) / float(steps))
			assert_true(planner.is_clear_at(sample), "long detour leg stays clear of blockers")
		previous = next
	var last: Vector3 = waypoints[waypoints.size() - 1] as Vector3
	assert_less_equal(Vector2(last.x, last.z).distance_to(to), 0.1, "long detour ends at requested target")
	assert_less_equal(float(planner.last_expansions), float(RoutePlanner.MAX_EXPANSIONS), "long detour stays within expansion cap")
	var first_expansions: int = planner.last_expansions
	var repeat: Dictionary = planner.find_path(from, to)
	assert_eq(planner.last_expansions, first_expansions, "repeat long detour expansion count deterministic")
	assert_false(bool(repeat["no_path"]), "repeat long detour reachable")
	assert_eq((repeat["waypoints"] as Array).size(), waypoints.size(), "long detour deterministic waypoint count")
	for i: int in range(waypoints.size()):
		assert_true((waypoints[i] as Vector3).is_equal_approx((repeat["waypoints"] as Array)[i] as Vector3), "long detour waypoint %d deterministic" % i)
