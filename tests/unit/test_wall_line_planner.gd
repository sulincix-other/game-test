extends "res://tests/framework/test_case.gd"
## Unit tests for WallLinePlanner: drag-to-wall-line spacing, caps and walls.

const SPACING: float = 2.0


func _definition(building_id: StringName) -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(building_id)


func test_wall_definitions_are_detected_and_use_footprint_spacing() -> void:
	for wall_id: StringName in [&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall", &"building.great_wall"]:
		var definition: BuildingDefinition = _definition(wall_id)
		assert_not_null(definition, "%s loads" % String(wall_id))
		if definition == null:
			continue
		assert_true(WallLinePlanner.is_wall(definition), "%s is a wall" % String(wall_id))
		assert_almost_eq(WallLinePlanner.get_segment_spacing(definition), 2.0, 0.001, "%s spacing equals its 2 m footprint" % String(wall_id))
	var barracks: BuildingDefinition = _definition(&"building.barracks")
	assert_not_null(barracks)
	if barracks != null:
		assert_false(WallLinePlanner.is_wall(barracks), "Barracks is not a wall")
		assert_almost_eq(
			WallLinePlanner.get_segment_spacing(barracks),
			minf(barracks.footprint.x, barracks.footprint.y),
			0.001,
			"non-wall spacing falls back to the shorter footprint axis"
		)


func test_click_without_drag_plans_one_segment_at_start() -> void:
	var start := Vector3(4.0, 0.5, -2.0)
	var centers: Array[Vector3] = WallLinePlanner.plan_centers(start, start, SPACING)
	assert_eq(centers.size(), 1, "zero-length drag is a single wall")
	assert_true(centers[0].is_equal_approx(start), "single wall sits on the clicked point")
	var near: Array[Vector3] = WallLinePlanner.plan_centers(start, start + Vector3(1.9, 0.0, 0.0), SPACING)
	assert_eq(near.size(), 1, "a drag shorter than one spacing still plans one segment")


func test_drag_plans_evenly_spaced_centers_along_the_line() -> void:
	var start := Vector3(0.0, 0.0, 0.0)
	var end := Vector3(5.0, 0.0, 0.0)
	var centers: Array[Vector3] = WallLinePlanner.plan_centers(start, end, SPACING)
	assert_eq(centers.size(), 3, "5 m drag with 2 m spacing plans 3 walls (0, 2, 4)")
	for index: int in range(centers.size()):
		assert_almost_eq(centers[index].x, float(index) * SPACING, 0.001)
		assert_almost_eq(centers[index].z, 0.0, 0.001)
	# An exact 6 m multiple ends on the endpoint: centers at 0, 2, 4 and 6.
	var exact: Array[Vector3] = WallLinePlanner.plan_centers(start, Vector3(6.0, 0.0, 0.0), SPACING)
	assert_eq(exact.size(), 4, "6 m drag plans 4 walls including the endpoint anchor")
	assert_almost_eq(exact[3].x, 6.0, 0.001)


func test_diagonal_drag_keeps_step_distance_and_direction() -> void:
	var start := Vector3(1.0, 2.0, 3.0)
	var end := Vector3(5.0, 2.0, 7.0)
	var centers: Array[Vector3] = WallLinePlanner.plan_centers(start, end, SPACING)
	assert_eq(centers.size(), 3, "5.66 m diagonal plans 3 walls")
	assert_true(centers[0].is_equal_approx(start))
	assert_almost_eq(centers[0].y, 2.0, 0.001, "y is copied from the start point")
	var first_step: float = Vector2(centers[1].x - centers[0].x, centers[1].z - centers[0].z).length()
	var second_step: float = Vector2(centers[2].x - centers[1].x, centers[2].z - centers[1].z).length()
	assert_almost_eq(first_step, SPACING, 0.001, "diagonal step length equals spacing")
	assert_almost_eq(second_step, SPACING, 0.001)
	assert_almost_eq(centers[1].x - centers[0].x, centers[1].z - centers[0].z, 0.001, "diagonal advances on both axes equally")


func test_long_drag_is_capped_to_the_batch_maximum() -> void:
	var start := Vector3.ZERO
	var end := Vector3(500.0, 0.0, 0.0)
	var centers: Array[Vector3] = WallLinePlanner.plan_centers(start, end, SPACING)
	assert_eq(centers.size(), WallLinePlanner.MAX_SEGMENTS, "drag never exceeds MAX_SEGMENTS")
	var custom: Array[Vector3] = WallLinePlanner.plan_centers(start, Vector3(40.0, 0.0, 0.0), SPACING, 3)
	assert_eq(custom.size(), 3, "explicit max_segments is respected")
	assert_almost_eq(custom[2].x, 4.0, 0.001)
	assert_eq(WallLinePlanner.get_segment_count(start, end, SPACING), WallLinePlanner.MAX_SEGMENTS)


func test_invalid_inputs_fall_back_safely() -> void:
	assert_eq(WallLinePlanner.get_segment_spacing(null), WallLinePlanner.DEFAULT_SPACING)
	assert_eq(WallLinePlanner.get_segment_spacing({"footprint": Vector2(3.0, 1.5)}), 1.5, "dictionary definitions work too")
	assert_eq(WallLinePlanner.get_segment_spacing({"footprint": "bad"}), WallLinePlanner.DEFAULT_SPACING)
	var start := Vector3.ZERO
	assert_eq(WallLinePlanner.get_segment_count(start, Vector3(10.0, 0.0, 0.0), 0.0), 6, "zero spacing falls back to default 2 m")
	assert_eq(WallLinePlanner.get_segment_count(start, Vector3(10.0, 0.0, 0.0), NAN), 6, "NaN spacing falls back")
	assert_eq(WallLinePlanner.get_segment_count(start, Vector3(NAN, 0.0, 0.0), SPACING), 1, "NaN endpoint yields one segment")
	assert_eq(WallLinePlanner.get_segment_count(start, start, SPACING, 0), 1, "zero max still allows one segment")
	var centers: Array[Vector3] = WallLinePlanner.plan_centers(start, Vector3(4.0, 0.0, 0.0), SPACING)
	assert_eq(centers.size(), 3)
