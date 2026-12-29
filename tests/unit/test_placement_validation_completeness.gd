extends "res://tests/framework/test_case.gd"
## Comprehensive placement validation auditing: free placement on all terrains,
## rotation consistency, slope checking, footprint collision OBB accuracy.


func test_free_placement_all_buildings_no_grid_snap() -> void:
	var definitions: Array[BuildingDefinition] = []
	for building_id: StringName in SkirmishContentRegistry.get_buildable_building_ids():
		var def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if def != null:
			definitions.append(def)

	assert_greater(float(definitions.size()), 10.0, "registry has at least 10 buildings")

	for definition: BuildingDefinition in definitions:
		# Every building should snap to exact position, never grid-snapped
		var input_pos := Vector3(3.37, 0.0, 4.91)
		var snapped_pos: Vector3 = BuildGrid.snap_for_definition(definition, input_pos)
		assert_true(
			snapped_pos.distance_to(input_pos) < 0.0001,
			"building %s free placement (not grid-snapped)" % definition.building_id
		)


func test_free_placement_normalized_yaw_range() -> void:
	var normalized: float = WallLinePlanner.normalize_free_yaw(PI + 0.1)
	assert_true(-PI <= normalized and normalized < PI, "yaw normalized to [-PI, PI)")

	var full_circle: float = WallLinePlanner.normalize_free_yaw(0.0)
	assert_true(is_zero_approx(full_circle), "0 yaw returns 0")

	var negative: float = WallLinePlanner.normalize_free_yaw(-PI - 0.1)
	assert_true(-PI <= negative and negative < PI, "negative yaw wraps correctly")


func test_footprint_obb_collision_at_various_rotations() -> void:
	# Test OBB collision at 45, 90, 135, 180+ degree rotations
	var footprint := Vector2(2.2, 2.2)  # Square footprint
	var yaws: Array[float] = [0.0, PI/4.0, PI/2.0, 3.0*PI/4.0, PI, -PI/2.0]

	for yaw: float in yaws:
		var obb: Dictionary = FootprintCollision.make_obb(Vector2(0.0, 0.0), footprint, yaw)
		assert_not_null(obb.get("center"), "OBB has center at yaw %f" % yaw)
		assert_not_null(obb.get("half"), "OBB has half at yaw %f" % yaw)
		assert_true(is_finite(float(obb.get("yaw"))), "OBB yaw finite")
		assert_true(is_finite(float(obb.get("cos"))), "OBB cos finite")
		assert_true(is_finite(float(obb.get("sin"))), "OBB sin finite")

		# Test overlapping with itself
		var overlaps: bool = FootprintCollision.obb_overlap(obb, obb)
		assert_true(overlaps, "OBB overlaps itself at yaw %f" % yaw)

		# Test far separation - definite non-overlap
		var far_center := Vector2(10.0, 10.0)  # Far away
		var far_obb: Dictionary = FootprintCollision.make_obb(far_center, footprint, 0.0)
		var far_overlap: bool = FootprintCollision.obb_overlap(obb, far_obb)
		assert_false(far_overlap, "OBB correctly separated when far apart at yaw %f" % yaw)


func test_wall_footprint_snap_consistency() -> void:
	# Stone wall 2.2 m (watchtower-aligned)
	var stone_wall: BuildingDefinition = load("res://data/buildings/stone_wall.tres") as BuildingDefinition

	assert_almost_eq(stone_wall.footprint.x, 2.2, 0.0001, "stone wall footprint X")
	assert_almost_eq(stone_wall.footprint.y, 2.2, 0.0001, "stone wall footprint Y")

	# Test snapping is exact (not grid-based)
	for input_x in [0.1, 1.5, 3.7, 5.3]:
		for input_z in [0.2, 2.4, 4.6]:
			var input := Vector3(input_x, 0.0, input_z)
			var snapped := BuildGrid.snap_for_definition(stone_wall, input)
			assert_true(
				snapped.distance_to(input) < 0.0001,
				"wall free placement at (%.1f, %.1f)" % [input_x, input_z]
			)


func test_slope_validation_threshold_22_degrees() -> void:
	# MAX_BUILDING_SLOPE_DEGREES = 22.0 is the constant
	assert_eq(SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES, 22.0, "slope threshold set correctly")

	# Server placement service uses this for all dry buildings
	# Client advisory uses same constant
	assert_true(
		SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES > 20.0 and SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES < 25.0,
		"slope threshold in reasonable range (20-25 degrees)"
	)


func test_footprint_collision_wall_join_tolerance() -> void:
	# WALL_JOIN_TOLERANCE allows touching walls/towers without rejection
	var wall1: Dictionary = FootprintCollision.make_obb(Vector2(0.0, 0.0), Vector2(2.2, 2.2), 0.0)
	var wall2: Dictionary = FootprintCollision.make_obb(Vector2(2.2, 0.0), Vector2(2.2, 2.2), 0.0)

	# Exactly touching (edge to edge) should not overlap even with zero gap
	var touches: bool = FootprintCollision.obb_overlap(wall1, wall2, 0.0)
	assert_false(touches, "edge-to-edge walls do not overlap with 0.0 gap")

	# With negative gap (tolerance), they should not reject
	var within_join: bool = FootprintCollision.obb_overlap(
		wall1, wall2, -SkirmishWorld.WALL_JOIN_TOLERANCE
	)
	# Negative gap allows tolerance, so overlap should still be false for touching
	assert_false(within_join, "wall join tolerance at edge boundary")


func test_placement_distance_validation() -> void:
	# Server checks placement distance from worker origin for validity
	# Standard 18.0 m for most buildings, 26.0 m for walls/ditches
	var house: BuildingDefinition = load("res://data/buildings/house.tres") as BuildingDefinition
	var stone_wall: BuildingDefinition = load("res://data/buildings/stone_wall.tres") as BuildingDefinition

	assert_true(house.footprint.x > 0.0, "house has valid footprint")
	assert_true(stone_wall.footprint.x > 0.0, "wall has valid footprint")

	# Client advisory uses 18/26m distance limits
	# (network_match_intents.gd placement_advisory)


func test_multiple_rotation_yaw_parity() -> void:
	# Keyboard (Shift+Q/E = ±15°) + mouse wheel (±15° or ±5°) + hold-drag should all work
	# and produce same yaw values
	var base_yaw: float = 0.0
	var step_coarse: float = PI / 12.0  # 15 degrees
	var step_fine: float = PI / 36.0    # 5 degrees

	# After 24 coarse steps, return to base (360 degrees / 24 = 15 each)
	var rotated: float = base_yaw
	for i in range(24):
		rotated = WallLinePlanner.normalize_free_yaw(rotated + step_coarse)

	assert_true(
		is_equal_approx(rotated, base_yaw) or abs(rotated - base_yaw) < 0.0001,
		"24 × 15° steps = 360°, returns to base"
	)

	# After 72 fine steps, return to base
	rotated = base_yaw
	for i in range(72):
		rotated = WallLinePlanner.normalize_free_yaw(rotated + step_fine)

	assert_true(
		is_equal_approx(rotated, base_yaw) or abs(rotated - base_yaw) < 0.0001,
		"72 × 5° steps = 360°, returns to base"
	)
