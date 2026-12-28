extends "res://tests/framework/test_case.gd"
## Pure deterministic grid route planner tests (no scene/world required).


func _make_planner(blocked_cells: Array[Vector2i], cell_size: float = 0.8, bounds: Rect2 = Rect2(0, 0, 16, 16)) -> RoutePlanner:
	var planner := RoutePlanner.new()
	planner.configure(0.38, &"land", func(x: float, z: float) -> bool:
		var cell := Vector2i(floori(x / cell_size), floori(z / cell_size))
		return cell in blocked_cells
	)
	planner.ensure_grid(1, bounds, cell_size, 0.3)
	return planner


func test_direct_clear_route_has_no_waypoints_and_target_is_exact() -> void:
	var planner: RoutePlanner = _make_planner([])
	var from := Vector2(1.0, 1.0)
	var to := Vector2(14.0, 14.0)
	var route: Dictionary = planner.find_path(from, to)
	assert_true(bool(route["ok"]), "route ok")
	assert_false(bool(route["no_path"]), "direct path found")
	assert_false(bool(route["adjusted"]), "destination unchanged")
	assert_eq((route["waypoints"] as Array).size(), 0, "clear straight line needs no intermediate waypoints")
	assert_true((route["target"] as Vector3).is_equal_approx(Vector3(14.0, 0.0, 14.0)))


func test_wall_barrier_is_detoured_and_waypoints_stay_clear() -> void:
	# Vertical barrier column at cell x=10 from z=0..12 except a 1-cell gap near z=14.
	var blocked: Array[Vector2i] = []
	for z: int in range(0, 11):
		blocked.append(Vector2i(10, z))
	var planner: RoutePlanner = _make_planner(blocked)
	var from := Vector2(4.0, 4.0)
	var to := Vector2(12.0, 4.0)
	var route: Dictionary = planner.find_path(from, to)
	assert_true(bool(route["ok"]), "detour route exists")
	assert_false(bool(route["no_path"]), "gap makes destination reachable")
	var waypoints: Array = route["waypoints"] as Array
	assert_greater(float(waypoints.size()), 0.0, "detour has waypoints")
	var prev := from
	for point: Variant in waypoints:
		var vec: Vector3 = point as Vector3
		var p2 := Vector2(vec.x, vec.z)
		var distance: float = prev.distance_to(p2)
		var steps: int = maxi(1, ceili(distance / 0.2))
		for step: int in range(steps + 1):
			var sample: Vector2 = prev.lerp(p2, float(step) / float(steps))
			assert_true(planner.is_clear_at(sample), "waypoint leg never crosses a blocker")
		prev = p2
	var last: Vector3 = waypoints[waypoints.size() - 1] as Vector3
	assert_less_equal(Vector2(last.x, last.z).distance_to(to), 0.05, "ends at requested target")


func test_enclosed_destination_reports_no_path_and_returns_nearest_edge() -> void:
	# Fully enclose cell (10,10) with a 1-cell ring of blockers (8 surrounding cells).
	var blocked: Array[Vector2i] = []
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx != 0 or dz != 0:
				blocked.append(Vector2i(10 + dx, 10 + dz))
	var planner: RoutePlanner = _make_planner(blocked)
	var from := Vector2(2.0, 2.0)
	var to := Vector2(8.4, 8.4)  # centre of enclosed cell (10,10)
	var route: Dictionary = planner.find_path(from, to)
	assert_true(bool(route["no_path"]), "enclosed destination reports no_path")
	assert_true(bool(route["adjusted"]), "target adjusted to reachable edge")
	var target: Vector3 = route["target"] as Vector3
	var target2 := Vector2(target.x, target.z)
	assert_true(planner.is_clear_at(target2), "partial path target is clear")
	assert_less_equal(target2.distance_to(to), 4.0, "nearest edge cell is close to the enclosed pocket")
	assert_greater(float((route["waypoints"] as Array).size()), 0.0, "partial path still leads to nearest edge")


func test_identical_inputs_produce_identical_paths() -> void:
	var blocked: Array[Vector2i] = []
	for z: int in range(2, 15):
		blocked.append(Vector2i(8, z))
		blocked.append(Vector2i(12, z))
	var planner_a: RoutePlanner = _make_planner(blocked)
	var planner_b: RoutePlanner = _make_planner(blocked)
	var route_a: Dictionary = planner_a.find_path(Vector2(3.0, 3.0), Vector2(15.0, 13.0))
	var route_b: Dictionary = planner_b.find_path(Vector2(3.0, 3.0), Vector2(15.0, 13.0))
	assert_eq(planner_a.last_expansions, planner_b.last_expansions, "same expansion count")
	var wps_a: Array = route_a["waypoints"] as Array
	var wps_b: Array = route_b["waypoints"] as Array
	assert_eq(wps_a.size(), wps_b.size(), "same waypoint count")
	for index: int in range(mini(wps_a.size(), wps_b.size())):
		assert_true((wps_a[index] as Vector3).is_equal_approx(wps_b[index] as Vector3), "same waypoint %d" % index)


func test_nearest_passable_cell_is_deterministic_and_bounded() -> void:
	var blocked: Array[Vector2i] = []
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			blocked.append(Vector2i(5 + dx, 5 + dz))
	var planner: RoutePlanner = _make_planner(blocked)
	var first: Vector2i = planner.nearest_passable_cell(Vector2i(5, 5), 8)
	var second: Vector2i = planner.nearest_passable_cell(Vector2i(5, 5), 8)
	assert_eq(first, second, "nearest cell is deterministic")
	assert_true(planner.is_cell_passable(first), "nearest result cell is passable")
	assert_true(absi(first.x - 5) <= 2 and absi(first.y - 5) <= 2, "nearest ring found")
	var far: Vector2i = planner.nearest_passable_cell(Vector2i(-50, -50), 3)
	assert_eq(far, Vector2i(-1, -1), "out-of-grid search returns sentinel when bounded")


func test_naval_domain_uses_same_planner_with_water_blocker() -> void:
	var water := Rect2(2.0, 2.0, 12.0, 12.0)
	var planner := RoutePlanner.new()
	planner.configure(0.38, &"naval", func(x: float, z: float) -> bool:
		return not water.has_point(Vector2(x, z))
	)
	planner.ensure_grid(1, Rect2(0, 0, 16, 16), 0.8, 0.3)
	var route: Dictionary = planner.find_path(Vector2(4.0, 4.0), Vector2(12.0, 12.0))
	assert_true(bool(route["ok"]), "naval route ok")
	assert_false(bool(route["no_path"]), "naval destination on water reachable")
	for point: Variant in route["waypoints"] as Array:
		var vec: Vector3 = point as Vector3
		assert_true(water.has_point(Vector2(vec.x, vec.z)), "naval waypoint stays on water")
