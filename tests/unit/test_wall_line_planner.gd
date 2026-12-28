extends "res://tests/framework/test_case.gd"
## Unit tests for tile-based WallLinePlanner: snapped 1.1 m tile cells,
## 4-connected supercover paths, straight 17-tile spans, diagonal staircases,
## yaw alignment, cap (64) and legacy helper compatibility.

const TILE: float = 1.1


func _definition(building_id: StringName) -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(building_id)


func _center(cell: Vector2i, y: float = 0.0) -> Vector3:
	return WallLinePlanner.get_cell_center(cell, y)


func test_wall_definitions_are_detected_and_use_tile_spacing() -> void:
	for wall_id: StringName in [
		&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall", &"building.great_wall",
		&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
	]:
		var definition: BuildingDefinition = _definition(wall_id)
		assert_not_null(definition, "%s loads" % String(wall_id))
		if definition == null:
			continue
		assert_true(WallLinePlanner.is_wall(definition), "%s is a wall" % String(wall_id))
		assert_almost_eq(WallLinePlanner.get_segment_spacing(definition), TILE, 0.001, "%s spacing equals its 1.1 m tile cell" % String(wall_id))
	var barracks: BuildingDefinition = _definition(&"building.barracks")
	assert_not_null(barracks)
	if barracks != null:
		assert_false(WallLinePlanner.is_wall(barracks), "Barracks is not a wall")
		assert_almost_eq(
			WallLinePlanner.get_segment_spacing(barracks),
			minf(barracks.footprint.x, barracks.footprint.y),
			0.001,
			"non-wall spacing stays the shorter footprint axis"
		)


func test_click_without_drag_plans_one_snapped_tile() -> void:
	var raw := Vector3(3.85, 0.5, -1.65)
	var cells: Array[Vector2i] = WallLinePlanner.plan_cells(raw, raw)
	assert_eq(cells.size(), 1, "zero-length drag is a single tile wall")
	assert_eq(cells[0], BuildGrid.get_tile_at(raw), "single wall snaps to the nearest tile cell")
	var segment: Dictionary = WallLinePlanner.plan_segments(raw, raw, TILE)[0]
	var center: Vector3 = segment.get("center", Vector3.ZERO) as Vector3
	assert_almost_eq(center.x, _center(cells[0]).x, 0.0001, "center is the tile cell center x")
	assert_almost_eq(center.z, _center(cells[0]).z, 0.0001, "center is the tile cell center z")
	assert_almost_eq(center.y, raw.y, 0.0001, "y is copied from the start point")
	var near: Array[Vector3] = WallLinePlanner.plan_centers(raw, raw + Vector3(0.2, 0.0, 0.2), TILE)
	assert_eq(near.size(), 1, "a drag within the same tile stays one segment")


func test_straight_drag_plans_exactly_one_segment_per_tile() -> void:
	var start_cell := Vector2i(2, 3)
	var end_cell := Vector2i(6, 3)
	var cells: Array[Vector2i] = WallLinePlanner.plan_cells(_center(start_cell), _center(end_cell))
	assert_eq(cells.size(), 5, "5-cell X span inclusive plans 5 tiles")
	for index: int in range(cells.size()):
		assert_eq(cells[index], Vector2i(2 + index, 3), "tile %d follows the straight row" % index)
	var centers: Array[Vector3] = WallLinePlanner.plan_centers(_center(start_cell), _center(end_cell), TILE)
	var segments: Array[Dictionary] = WallLinePlanner.plan_segments(_center(start_cell), _center(end_cell), TILE)
	assert_eq(segments.size(), 5)
	for index: int in range(centers.size()):
		assert_almost_eq(centers[index].x, _center(cells[index]).x, 0.0001, "center %d on the tile lattice" % index)
		assert_almost_eq(centers[index].z, _center(start_cell).z, 0.0001)
		var segment: Dictionary = segments[index]
		assert_eq(segment.get("cell", Vector2i.ZERO), cells[index], "segment carries its tile cell")
		assert_almost_eq(float(segment.get("yaw", -1.0)), 0.0, 0.0001, "X-row tiles stay axis aligned at yaw 0")
		if index > 0:
			assert_almost_eq(centers[index].x - centers[index - 1].x, TILE, 0.0001, "adjacent tile centers are exactly 1.1 m apart")


func test_straight_z_drag_plans_column_with_vertical_yaw() -> void:
	var start_cell := Vector2i(-1, 1)
	var end_cell := Vector2i(-1, 4)
	var cells: Array[Vector2i] = WallLinePlanner.plan_cells(_center(start_cell), _center(end_cell))
	assert_eq(cells.size(), 4, "4-cell Z span inclusive plans 4 tiles")
	for index: int in range(cells.size()):
		assert_eq(cells[index], Vector2i(-1, 1 + index))
		if index > 0:
			assert_true(WallLinePlanner.are_cells_edge_adjacent(cells[index - 1], cells[index]))
	var segments: Array[Dictionary] = WallLinePlanner.plan_segments(_center(start_cell), _center(end_cell), TILE)
	for index: int in range(segments.size()):
		var dyaw: float = float(segments[index].get("yaw", 0.0))
		assert_true(
			is_equal_approx(dyaw, 0.0) or is_equal_approx(dyaw, PI * 0.5),
			"Z-column tile yaw is axis aligned (0 or 90 deg), got %.3f" % dyaw
		)


func test_diagonal_drag_is_a_4_connected_staircase() -> void:
	var start_cell := Vector2i(0, 0)
	var end_cell := Vector2i(3, 3)
	var cells: Array[Vector2i] = WallLinePlanner.plan_cells(_center(start_cell), _center(end_cell))
	assert_eq(cells.size(), 7, "3x3 diagonal staircase takes Manhattan length + 1 = 7 cells")
	assert_eq(cells[0], start_cell, "starts on the start cell")
	assert_eq(cells[cells.size() - 1], end_cell, "ends on the end cell")
	assert_true(WallLinePlanner.is_contiguous_path(cells), "every consecutive pair shares a full tile edge")
	for index: int in range(1, cells.size()):
		var step: Vector2i = cells[index] - cells[index - 1]
		assert_eq(absi(step.x) + absi(step.y), 1, "step %d is a single orthogonal tile step, never diagonal-only" % index)
	var deterministic: Array[Vector2i] = WallLinePlanner.plan_cells(_center(start_cell), _center(end_cell))
	assert_eq(deterministic, cells, "tile path is deterministic")
	var segments: Array[Dictionary] = WallLinePlanner.plan_segments(_center(start_cell), _center(end_cell), TILE)
	for segment: Dictionary in segments:
		var yaw: float = float(segment.get("yaw", 0.0))
		assert_true(is_equal_approx(yaw, 0.0) or is_equal_approx(yaw, PI * 0.5), "staircase tile yaw never rotates 45 degrees")
	# Shallow diagonal: 4 cells across, 1 down.
	var shallow: Array[Vector2i] = WallLinePlanner.plan_cells(_center(Vector2i(0, 0)), _center(Vector2i(3, 1)))
	assert_true(WallLinePlanner.is_contiguous_path(shallow), "shallow diagonal is edge connected")
	assert_eq(shallow.size(), 5, "3x1 diagonal path covers 5 tiles")
	assert_eq(shallow[shallow.size() - 1], Vector2i(3, 1))


func test_long_drag_is_capped_to_batch_maximum() -> void:
	assert_eq(WallLinePlanner.MAX_SEGMENTS, 64, "tile wall batch cap raised to 64")
	assert_eq(WallLinePlanner.MAX_WALL_LINE_SEGMENTS, 64)
	var start := _center(Vector2i(0, 0))
	var end := _center(Vector2i(200, 0))
	var centers: Array[Vector3] = WallLinePlanner.plan_centers(start, end, TILE)
	assert_eq(centers.size(), WallLinePlanner.MAX_SEGMENTS, "drag never exceeds MAX_SEGMENTS")
	assert_almost_eq(centers[WallLinePlanner.MAX_SEGMENTS - 1].x, _center(Vector2i(63, 0)).x, 0.0001, "cap truncates to a contiguous prefix")
	var cells: Array[Vector2i] = WallLinePlanner.plan_cells(start, end)
	assert_true(WallLinePlanner.is_contiguous_path(cells), "capped prefix stays contiguous")
	var custom: Array[Vector3] = WallLinePlanner.plan_centers(start, _center(Vector2i(40, 0)), TILE, 3)
	assert_eq(custom.size(), 3, "explicit max_segments is respected")
	assert_almost_eq(custom[2].x, _center(Vector2i(2, 0)).x, 0.0001)
	assert_eq(WallLinePlanner.get_segment_count(start, end, TILE), WallLinePlanner.MAX_SEGMENTS)


func test_invalid_inputs_fall_back_safely() -> void:
	assert_eq(WallLinePlanner.get_segment_spacing(null), WallLinePlanner.DEFAULT_SPACING)
	assert_eq(WallLinePlanner.get_segment_spacing({"footprint": Vector2(3.0, 1.5)}), 1.5, "dictionary definitions work too")
	assert_eq(WallLinePlanner.get_segment_spacing({"footprint": "bad"}), WallLinePlanner.DEFAULT_SPACING)
	var start := _center(Vector2i(0, 0))
	assert_eq(WallLinePlanner.get_segment_count(start, Vector3(NAN, 0.0, 0.0), TILE), 1, "NaN endpoint yields one tile")
	assert_eq(WallLinePlanner.get_segment_count(start, start, TILE, 0), 1, "zero max still allows one tile")
	assert_true(WallLinePlanner.are_cells_edge_adjacent(Vector2i(0, 0), Vector2i(1, 0)))
	assert_false(WallLinePlanner.are_cells_edge_adjacent(Vector2i(0, 0), Vector2i(1, 1)), "touching corners is not edge adjacency")
	assert_false(WallLinePlanner.is_contiguous_path([Vector2i(0, 0), Vector2i(1, 1)] as Array[Vector2i]), "diagonal-only jump is rejected")


func test_yaw_helpers_remain_compatible() -> void:
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(0.0), 0.0, 0.0001)
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(PI * 0.25), PI * 0.25, 0.0001)
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(PI * 0.5), 0.0, 0.0001, "90 degrees equals 0 for a square tile")
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(PI * 0.75), PI * 0.25, 0.0001, "135 folds to 45")
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(-PI * 0.25), PI * 0.25, 0.0001, "negative folds positive")
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(NAN), 0.0, 0.0001, "NaN falls back to 0")
	assert_almost_eq(WallLinePlanner.get_yaw_for_direction(Vector2(1.0, 0.0)), 0.0, 0.0001, "east = 0")
	assert_almost_eq(WallLinePlanner.get_yaw_for_direction(Vector2(1.0, -1.0)), PI * 0.25, 0.0001, "line helper still reports 45")
	assert_almost_eq(WallLinePlanner.get_tile_step_yaw(Vector2i(0, 0), Vector2i(1, 0)), 0.0, 0.0001)
	assert_almost_eq(WallLinePlanner.get_tile_step_yaw(Vector2i(0, 0), Vector2i(0, 1)), PI * 0.5, 0.0001)
	assert_almost_eq(WallLinePlanner.get_tile_step_yaw(Vector2i(0, 0), Vector2i(1, 1)), 0.0, 0.0001, "diagonal step falls back axis aligned")
	assert_almost_eq(WallLinePlanner.normalize_tile_yaw(0.1), 0.0, 0.0001, "small yaw snaps to axis 0")
	assert_almost_eq(WallLinePlanner.normalize_tile_yaw(PI * 0.5 + 0.1), PI * 0.5, 0.0001, "near-90 yaw snaps to axis 90")
	assert_almost_eq(WallLinePlanner.normalize_tile_yaw(PI * 1.5), PI * 0.5, 0.0001, "270 degrees equals 90 for a tile")
	assert_almost_eq(WallLinePlanner.normalize_tile_yaw(NAN), 0.0, 0.0001)
