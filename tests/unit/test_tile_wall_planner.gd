extends "res://tests/framework/test_case.gd"
## Focused tile-wall planner proof: a 17-tile drag fills exactly 17 contiguous
## 1.1 m tile cells on X and Z with no gaps, snapping and 4-connectivity hold
## for arbitrary drag endpoints, and 64 is the hard batch cap.

const TILE: float = 1.1


func _center(cell: Vector2i) -> Vector3:
	return WallLinePlanner.get_cell_center(cell, 0.0)


func test_seventeen_tile_x_span_yields_exactly_seventeen_contiguous_cells() -> void:
	var start_cell := Vector2i(-3, 5)
	var end_cell := Vector2i(13, 5)
	assert_eq(absi(end_cell.x - start_cell.x) + 1, 17, "span is 17 tiles inclusive")
	var segments: Array[Dictionary] = WallLinePlanner.plan_segments(_center(start_cell), _center(end_cell), TILE)
	assert_eq(segments.size(), 17, "17-tile area yields exactly 17 wall segments")
	var bounds: Rect2 = Rect2()
	var cells: Array[Vector2i] = []
	for index: int in range(segments.size()):
		var segment: Dictionary = segments[index]
		var cell: Vector2i = segment.get("cell", Vector2i.ZERO) as Vector2i
		cells.append(cell)
		assert_eq(cell, Vector2i(start_cell.x + index, start_cell.y), "cell %d fills the row in order" % index)
		var center: Vector3 = segment.get("center", Vector3.ZERO) as Vector3
		var cell_rect: Rect2 = BuildGrid.get_tile_bounds(cell)
		assert_true(cell_rect.has_point(Vector2(center.x, center.z)), "center %d sits inside its tile bounds" % index)
		assert_eq(BuildGrid.get_tile_at(center), cell, "center maps back to the same tile cell")
		if index == 0:
			bounds = cell_rect
		else:
			bounds = bounds.merge(cell_rect)
			var previous: Vector3 = (segments[index - 1] as Dictionary).get("center", Vector3.ZERO) as Vector3
			assert_almost_eq(Vector2(center.x - previous.x, center.z - previous.z).length(), TILE, 0.0001, "adjacent centers are 1.1 m apart")
	assert_true(WallLinePlanner.is_contiguous_path(cells), "all 17 cells form one unbroken edge-connected chain")
	assert_almost_eq(bounds.size.x, 17.0 * TILE, 0.0001, "covered span is exactly 17 * 1.1 m (18.7 m) with zero gaps")
	assert_almost_eq(bounds.size.y, TILE, 0.0001, "row is exactly one tile deep")
	for index: int in range(1, cells.size()):
		var prev_bounds: Rect2 = BuildGrid.get_tile_bounds(cells[index - 1])
		var next_bounds: Rect2 = BuildGrid.get_tile_bounds(cells[index])
		assert_almost_eq(prev_bounds.end.x, next_bounds.position.x, 0.0001, "neighbours meet on their shared vertical edge with zero gap")
		assert_almost_eq(prev_bounds.position.y, next_bounds.position.y, 0.0001, "row cells share the same z span")
		assert_almost_eq(prev_bounds.size.y, TILE, 0.0001, "shared vertical edge spans the full tile height")


func test_seventeen_tile_z_span_yields_exactly_seventeen_contiguous_cells() -> void:
	var start_cell := Vector2i(4, -8)
	var end_cell := Vector2i(4, 8)
	var segments: Array[Dictionary] = WallLinePlanner.plan_segments(_center(start_cell), _center(end_cell), TILE)
	assert_eq(segments.size(), 17, "17-tile Z span yields exactly 17 wall segments")
	var cells: Array[Vector2i] = []
	var bounds: Rect2 = Rect2()
	for index: int in range(segments.size()):
		var segment: Dictionary = segments[index]
		var cell: Vector2i = segment.get("cell", Vector2i.ZERO) as Vector2i
		cells.append(cell)
		assert_eq(cell, Vector2i(4, start_cell.y + index), "cell %d fills the column in order" % index)
		var cell_rect: Rect2 = BuildGrid.get_tile_bounds(cell)
		bounds = cell_rect if index == 0 else bounds.merge(cell_rect)
		var yaw: float = float(segment.get("yaw", 0.0))
		assert_true(is_equal_approx(yaw, 0.0) or is_equal_approx(yaw, PI * 0.5), "column tile yaw stays axis aligned")
	assert_true(WallLinePlanner.is_contiguous_path(cells), "Z line is edge-connected")
	assert_almost_eq(bounds.size.y, 17.0 * TILE, 0.0001, "covered span is exactly 17 * 1.1 m with zero gaps")
	assert_almost_eq(bounds.size.x, TILE, 0.0001)


func test_world_points_snap_to_nearest_tile_cells_and_include_both_ends() -> void:
	# Raw drag endpoints inside the 17-cell row snap to its first/last cells.
	var first_center := _center(Vector2i(2, 2))
	var last_center := _center(Vector2i(18, 2))
	var raw_start := first_center + Vector3(0.41, 0.0, -0.37)
	var raw_end := last_center + Vector3(-0.42, 0.0, 0.31)
	assert_eq(BuildGrid.get_tile_at(raw_start), Vector2i(2, 2), "start snaps to nearest tile cell")
	assert_eq(BuildGrid.get_tile_at(raw_end), Vector2i(18, 2), "end snaps to nearest tile cell")
	var cells: Array[Vector2i] = WallLinePlanner.plan_cells(raw_start, raw_end)
	assert_eq(cells.size(), 17, "raw endpoints across 17 snapped cells plan 17 segments")
	assert_eq(cells[0], Vector2i(2, 2), "start cell included")
	assert_eq(cells[cells.size() - 1], Vector2i(18, 2), "end cell included")
	assert_true(WallLinePlanner.is_contiguous_path(cells))
	var snap_center: Vector3 = BuildGrid.snap_for_definition(
		SkirmishContentRegistry.get_building_definition(&"building.wooden_wall"), raw_start
	)
	assert_almost_eq(snap_center.x, first_center.x, 0.0001, "server snap moves wall x to tile center")
	assert_almost_eq(snap_center.z, first_center.z, 0.0001, "server snap moves wall z to tile center")


func test_general_drag_is_edge_connected_with_no_corner_gaps() -> void:
	var cases: Array[Array] = [
		[Vector2i(0, 0), Vector2i(5, 2)],
		[Vector2i(0, 0), Vector2i(-5, 2)],
		[Vector2i(3, 3), Vector2i(-2, -4)],
		[Vector2i(7, -2), Vector2i(1, 9)],
	]
	for case: Array in cases:
		var start_cell: Vector2i = case[0] as Vector2i
		var end_cell: Vector2i = case[1] as Vector2i
		var cells: Array[Vector2i] = WallLinePlanner.plan_cells(_center(start_cell), _center(end_cell))
		var expected_min: int = absi(end_cell.x - start_cell.x) + absi(end_cell.y - start_cell.y) + 1
		assert_eq(cells.size(), expected_min, "path %s -> %s uses Manhattan minimum cells" % [str(start_cell), str(end_cell)])
		assert_eq(cells[0], start_cell, "starts at snapped start cell")
		assert_eq(cells[cells.size() - 1], end_cell, "ends at snapped end cell")
		assert_true(WallLinePlanner.is_contiguous_path(cells), "path is 4-connected with no corner-only steps")
		var unique: Dictionary = {}
		for cell: Vector2i in cells:
			unique[cell] = true
		assert_eq(unique.size(), cells.size(), "path never repeats a cell")


func test_paths_are_deterministic_and_capped_at_sixty_four() -> void:
	var a: Array[Vector2i] = WallLinePlanner.plan_cells(_center(Vector2i(-4, 1)), _center(Vector2i(9, 6)))
	var b: Array[Vector2i] = WallLinePlanner.plan_cells(_center(Vector2i(-4, 1)), _center(Vector2i(9, 6)))
	assert_eq(a, b, "identical inputs produce identical tile paths")
	var long_x: Array[Dictionary] = WallLinePlanner.plan_segments(_center(Vector2i(0, 0)), _center(Vector2i(100, 0)), TILE)
	assert_eq(long_x.size(), 64, "long straight drag caps at 64 segments")
	var capped_cells: Array[Vector2i] = WallLinePlanner.plan_cells(_center(Vector2i(0, 0)), _center(Vector2i(100, 0)))
	assert_eq(capped_cells.size(), 64)
	assert_true(WallLinePlanner.is_contiguous_path(capped_cells), "capped path stays unbroken prefix")
	var diagonal_long: Array[Dictionary] = WallLinePlanner.plan_segments(_center(Vector2i(0, 0)), _center(Vector2i(80, 80)), TILE)
	assert_eq(diagonal_long.size(), 64, "long diagonal drag also caps at 64")
	var diagonal_cells: Array[Vector2i] = WallLinePlanner.plan_cells(_center(Vector2i(0, 0)), _center(Vector2i(80, 80)))
	assert_true(WallLinePlanner.is_contiguous_path(diagonal_cells), "capped diagonal stays 4-connected")
	assert_almost_eq(float(diagonal_cells[0].x), 0.0, 0.0)
	assert_true(diagonal_cells[63].x <= 32 and diagonal_cells[63].y <= 32, "capped diagonal stops at 64th Manhattan step")
