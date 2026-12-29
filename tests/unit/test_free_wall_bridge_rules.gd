extends "res://tests/framework/test_case.gd"
## Pure logic tests for free-placed walls/gates/wooden bridges:
## BuildGrid free classification + snap bypass, WallLinePlanner free segment
## planning/yaw wrapping, FootprintCollision join tolerance, and RouteBlockMask
## land bridge deck carving. No scenes or world instances required.

const RouteBlockMaskScript = preload("res://scripts/domain/world/route_block_mask.gd")


func _load_building(path: String) -> BuildingDefinition:
	return load(path) as BuildingDefinition


func _make_flat_obb(center: Vector2, half: Vector2, yaw: float) -> PackedFloat32Array:
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	var ac: float = absf(c)
	var as_: float = absf(s)
	var flat := PackedFloat32Array()
	flat.append(center.x)
	flat.append(center.y)
	flat.append(half.x)
	flat.append(half.y)
	flat.append(c)
	flat.append(s)
	flat.append(half.x * ac + half.y * as_)
	flat.append(half.x * as_ + half.y * ac)
	return flat


func _make_lake_map(radius: float = 10.0) -> MapDefinition:
	var map_def := MapDefinition.new()
	map_def.map_id = &"map.test_free_wall_bridge_lake"
	map_def.ground_size = Vector2(60.0, 60.0)
	map_def.playable_bounds = Rect2(-30.0, -30.0, 60.0, 60.0)
	map_def.water_center = Vector2.ZERO
	map_def.water_radius = radius
	map_def.water_level = -0.35
	return map_def


func test_build_grid_free_placement_flags_walls_gates_bridges() -> void:
	var wall: BuildingDefinition = _load_building("res://data/buildings/wooden_wall.tres")
	var gate: BuildingDefinition = _load_building("res://data/buildings/stone_gate.tres")
	var bridge: BuildingDefinition = _load_building("res://data/buildings/wooden_bridge.tres")
	var house: BuildingDefinition = _load_building("res://data/buildings/house.tres")
	assert_not_null(wall, "wooden wall definition loads")
	assert_not_null(gate, "stone gate definition loads")
	assert_not_null(bridge, "wooden bridge definition loads")
	assert_not_null(house, "house definition loads")
	if wall == null or gate == null or bridge == null or house == null:
		return
	assert_true(BuildGrid.is_free_placement(wall), "walls are free-placed")
	assert_true(BuildGrid.is_free_placement(gate), "gates are free-placed")
	assert_true(BuildGrid.is_free_placement(bridge), "wooden bridges are free-placed")
	assert_false(BuildGrid.is_free_placement(house), "ordinary house stays on the tile grid")
	assert_false(BuildGrid.is_free_placement(null), "null definition is not free-placed")
	assert_false(BuildGrid.is_free_placement(42), "unsupported scalar definition is not free-placed")
	assert_true(BuildGrid.is_exempt(wall), "is_exempt aliases free placement for walls")
	assert_true(BuildGrid.is_exempt(bridge), "is_exempt aliases free placement for bridges")
	assert_false(BuildGrid.is_exempt(house), "is_exempt is false for ordinary house")
	assert_true(
		BuildGrid.is_free_placement({"blocks_movement": true}),
		"dictionary wall flag (blocks_movement) is free-placed"
	)
	assert_true(
		BuildGrid.is_free_placement({"is_bridge": true}),
		"dictionary bridge flag (is_bridge) is free-placed"
	)
	assert_false(BuildGrid.is_free_placement({}), "empty dictionary is not free-placed")
	assert_false(
		BuildGrid.is_free_placement({"blocks_movement": false, "is_bridge": false}),
		"dictionary without free flags is not free-placed"
	)


func test_snap_for_definition_keeps_free_positions_for_all_buildings() -> void:
	var wall: BuildingDefinition = _load_building("res://data/buildings/wooden_wall.tres")
	var gate: BuildingDefinition = _load_building("res://data/buildings/stone_gate.tres")
	var bridge: BuildingDefinition = _load_building("res://data/buildings/wooden_bridge.tres")
	var house: BuildingDefinition = _load_building("res://data/buildings/house.tres")
	assert_not_null(wall)
	assert_not_null(gate)
	assert_not_null(bridge)
	assert_not_null(house)
	if wall == null or gate == null or bridge == null or house == null:
		return
	var raw := Vector3(3.37, 1.25, 4.91)
	assert_eq(BuildGrid.snap_for_definition(wall, raw), raw, "wall position unchanged")
	assert_eq(BuildGrid.snap_for_definition(gate, raw), raw, "gate position unchanged")
	assert_eq(BuildGrid.snap_for_definition(bridge, raw), raw, "bridge position unchanged")
	assert_eq(
		BuildGrid.snap_for_definition({"blocks_movement": true, "footprint": Vector2(1.1, 1.1)}, raw),
		raw,
		"dictionary free definition position unchanged"
	)
	assert_eq(BuildGrid.snap_for_definition(null, raw), raw, "null definition returns position")
	var free_raw := Vector3(5.05, 0.4, 0.55)
	assert_eq(BuildGrid.snap_for_definition(wall, free_raw), free_raw, "free snap preserves exact pos")
	# Grid removed: ordinary buildings also keep the exact cursor position.
	var snapped: Vector3 = BuildGrid.snap_for_definition(house, raw)
	assert_eq(snapped, raw, "house keeps exact free position (no tile grid)")
	assert_almost_eq(snapped.y, raw.y, 0.0001, "exact position preserves Y")
	var dict_house_snap: Vector3 = BuildGrid.snap_for_definition(
		{"blocks_movement": false, "is_bridge": false, "footprint": Vector2(2.2, 2.2)}, raw
	)
	assert_eq(dict_house_snap, raw, "dictionary house also keeps exact free position")


func test_plan_free_segments_spacing_endpoints_and_yaw_alignment() -> void:
	var wall: BuildingDefinition = _load_building("res://data/buildings/wooden_wall.tres")
	assert_not_null(wall)
	if wall == null:
		return
	assert_almost_eq(WallLinePlanner.get_segment_spacing(wall), 1.1, 0.0001, "wall spacing reference")
	for degrees: float in [20.0, 30.0, 45.0, 63.0]:
		var angle: float = deg_to_rad(degrees)
		var start := Vector3(10.0, 0.5, -4.0)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var length: float = 5.37
		var end: Vector3 = start + direction * length
		var segments: Array[Dictionary] = WallLinePlanner.plan_free_segments(start, end, 20.0)
		assert_greater(float(segments.size()), 1.0, "drag %.0f deg spans multiple wall segments" % degrees)
		var first_center: Vector3 = segments[0]["center"] as Vector3
		var last_center: Vector3 = segments[segments.size() - 1]["center"] as Vector3
		assert_true(first_center.is_equal_approx(start), "start endpoint inclusive (%.0f deg)" % degrees)
		assert_true(last_center.is_equal_approx(end), "end endpoint inclusive (%.0f deg)" % degrees)
		var expected_yaw: float = WallLinePlanner.get_free_yaw_for_direction(Vector2(direction.x, direction.z))
		var previous: Vector3 = first_center
		for index: int in range(segments.size()):
			var center: Vector3 = segments[index]["center"] as Vector3
			var yaw: float = float(segments[index]["yaw"])
			assert_almost_eq(yaw, expected_yaw, 0.0001, "segment yaw follows drag (%.0f deg)" % degrees)
			assert_true(yaw >= -PI - 0.0001 and yaw < PI + 0.0001, "yaw wrapped in [-PI, PI)")
			var forward: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, yaw)
			assert_almost_eq(forward.dot(direction), 1.0, 0.0001, "local +X aligns with drag direction")
			if index > 0:
				var spacing: float = previous.distance_to(center)
				assert_greater(spacing, 0.0001, "segments strictly advance")
				assert_less_equal(spacing, WallLinePlanner.MAX_FREE_SPACING + 0.0001, "spacing <= 1.1 m")
			previous = center


func test_plan_free_segments_cap_and_degenerate_inputs() -> void:
	var start := Vector3(2.0, 0.25, 3.0)
	var same: Array[Dictionary] = WallLinePlanner.plan_free_segments(start, start, 1.1)
	assert_eq(same.size(), 1, "zero-length drag yields one segment")
	assert_true((same[0]["center"] as Vector3).is_equal_approx(start), "zero-length keeps start")
	assert_almost_eq(float(same[0]["yaw"]), 0.0, 0.0001, "zero-length yaw is 0")
	var long_end: Vector3 = start + Vector3(200.0, 0.0, 0.0)
	var capped: Array[Dictionary] = WallLinePlanner.plan_free_segments(long_end, start, 1.1)
	assert_eq(capped.size(), WallLinePlanner.MAX_SEGMENTS, "default max cap applied")
	assert_eq(WallLinePlanner.MAX_WALL_LINE_SEGMENTS, WallLinePlanner.MAX_SEGMENTS, "alias matches")
	assert_true((capped[0]["center"] as Vector3).is_equal_approx(long_end), "capped includes start")
	assert_true((capped[capped.size() - 1]["center"] as Vector3).is_equal_approx(start), "capped includes end")
	var small_cap: Array[Dictionary] = WallLinePlanner.plan_free_segments(
		start, start + Vector3(10.0, 0.0, 0.0), 1.1, 3
	)
	assert_eq(small_cap.size(), 3, "explicit max_segments cap respected")
	assert_true((small_cap[0]["center"] as Vector3).is_equal_approx(start), "cap 3 start inclusive")
	assert_true((small_cap[2]["center"] as Vector3).is_equal_approx(start + Vector3(10.0, 0.0, 0.0)), "cap 3 end inclusive")
	var single: Array[Dictionary] = WallLinePlanner.plan_free_segments(long_end, start, 1.1, 1)
	assert_eq(single.size(), 1, "max_segments 1 yields single segment")
	assert_true((single[0]["center"] as Vector3).is_equal_approx(long_end), "single keeps start")
	for bad_spacing: float in [0.0, -2.0, NAN, INF]:
		var fallback: Array[Dictionary] = WallLinePlanner.plan_free_segments(
			start, start + Vector3(4.0, 0.0, 0.0), bad_spacing
		)
		assert_eq(fallback.size(), 5, "invalid spacing falls back to 1.1 m spacing")
		for index: int in range(1, fallback.size()):
			var spacing: float = (fallback[index - 1]["center"] as Vector3).distance_to(
				fallback[index]["center"] as Vector3
			)
			assert_less_equal(spacing, WallLinePlanner.MAX_FREE_SPACING + 0.0001, "fallback spacing <= 1.1 m")
	var dense: Array[Dictionary] = WallLinePlanner.plan_free_segments(
		start, start + Vector3(2.0, 0.0, 0.0), 0.1
	)
	assert_eq(dense.size(), 5, "spacing clamps to MIN_SPACING (0.5 m)")
	assert_almost_eq(
		(dense[0]["center"] as Vector3).distance_to(dense[1]["center"] as Vector3), 0.5, 0.0001,
		"clamped spacing is 0.5 m"
	)
	var invalid: Array[Dictionary] = WallLinePlanner.plan_free_segments(
		Vector3(NAN, 0.0, 0.0), Vector3(1.0, 0.0, 1.0), 1.1
	)
	assert_eq(invalid.size(), 0, "non-finite start returns empty")
	var invalid_end: Array[Dictionary] = WallLinePlanner.plan_free_segments(
		Vector3.ZERO, Vector3(1.0, INF, 1.0), 1.1
	)
	assert_eq(invalid_end.size(), 0, "non-finite end returns empty")


func test_plan_free_segments_diagonal_continuity() -> void:
	var angle: float = deg_to_rad(45.0)
	var start := Vector3(-3.0, 0.0, 2.0)
	var direction := Vector3(cos(angle), 0.0, sin(angle))
	var end: Vector3 = start + direction * 3.3
	var segments: Array[Dictionary] = WallLinePlanner.plan_free_segments(start, end, 1.1)
	assert_greater(float(segments.size()), 1.0, "diagonal drag has multiple segments")
	var expected_yaw: float = float(segments[0]["yaw"])
	assert_almost_eq(absf(expected_yaw), PI * 0.25, 0.001, "45 degree diagonal keeps full yaw")
	for index: int in range(1, segments.size()):
		var prev: Vector3 = segments[index - 1]["center"] as Vector3
		var curr: Vector3 = segments[index]["center"] as Vector3
		var step := Vector2(curr.x - prev.x, curr.z - prev.z)
		var step_dir: Vector2 = step.normalized()
		var expected_dir := Vector2(direction.x, direction.z)
		assert_almost_eq(step_dir.dot(expected_dir), 1.0, 0.0001, "diagonal step collinear with drag")
		assert_less_equal(step.length(), WallLinePlanner.MAX_FREE_SPACING + 0.0001, "diagonal spacing <= 1.1 m")
		var obb_a: Dictionary = FootprintCollision.make_building_obb(prev, Vector2(1.1, 1.1), expected_yaw)
		var local_b: Vector2 = FootprintCollision.to_local(obb_a, Vector2(curr.x, curr.z))
		assert_almost_eq(local_b.y, 0.0, 0.001, "adjacent segment centered on wall line")
		assert_less_equal(absf(local_b.x), 1.1 + 0.0001, "no translational gap along rotated wall axis")
		var forward: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, expected_yaw)
		assert_almost_eq(forward.dot(direction), 1.0, 0.0001, "diagonal wall rotation aligns +X with drag")


func test_normalize_free_yaw_wraps_and_invalid_values() -> void:
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(0.0), 0.0, 0.00001, "zero")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(0.75), 0.75, 0.00001, "in-range unchanged")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(-0.75), -0.75, 0.00001, "negative in-range unchanged")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(PI), -PI, 0.00001, "PI wraps to -PI")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(-PI), -PI, 0.00001, "-PI stays -PI")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(PI + 0.25), -PI + 0.25, 0.00001, "PI+eps wraps")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(PI * 1.5), -PI * 0.5, 0.00001, "3PI/2 wraps to -PI/2")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(TAU), 0.0, 0.00001, "TAU wraps to 0")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(-TAU), 0.0, 0.00001, "-TAU wraps to 0")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(TAU * 3.0 + 0.4), 0.4, 0.00001, "multi-turn wraps")
	for raw: float in [-20.0, -7.0, -3.2, 3.2, 7.0, 20.0, 123.456]:
		var wrapped: float = WallLinePlanner.normalize_free_yaw(raw)
		assert_true(wrapped >= -PI - 0.00001 and wrapped < PI + 0.00001, "wrapped into [-PI, PI)")
		assert_almost_eq(wrapf(wrapped - raw, -PI, PI), 0.0, 0.0001, "wrap preserves angle modulo 2PI")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(NAN), 0.0, 0.00001, "NAN falls back to 0")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(INF), 0.0, 0.00001, "INF falls back to 0")
	assert_almost_eq(WallLinePlanner.normalize_free_yaw(-INF), 0.0, 0.00001, "-INF falls back to 0")
	var dir_yaw: float = WallLinePlanner.get_free_yaw_for_direction(Vector2(1.0, 0.0))
	assert_almost_eq(dir_yaw, 0.0, 0.00001, "+X direction yaw 0")
	var dir_yaw_z: float = WallLinePlanner.get_free_yaw_for_direction(Vector2(0.0, 1.0))
	assert_almost_eq(dir_yaw_z, -PI * 0.5, 0.00001, "+Z direction yaw -PI/2 (local +X follows)")
	assert_almost_eq(WallLinePlanner.get_free_yaw_for_direction(Vector2.ZERO), 0.0, 0.00001, "zero direction yaw 0")
	assert_almost_eq(WallLinePlanner.get_free_yaw_for_direction(Vector2(NAN, 1.0)), 0.0, 0.00001, "NAN direction yaw 0")


func test_footprint_collision_touching_and_wall_join_tolerance() -> void:
	var a: Dictionary = FootprintCollision.make_building_obb(Vector3(0.0, 0.0, 0.0), Vector2(1.1, 1.1), 0.0)
	var touching: Dictionary = FootprintCollision.make_building_obb(Vector3(1.1, 0.0, 0.0), Vector2(1.1, 1.1), 0.0)
	var overlap: Dictionary = FootprintCollision.make_building_obb(Vector3(1.0, 0.0, 0.0), Vector2(1.1, 1.1), 0.0)
	assert_false(FootprintCollision.obb_overlap(a, touching, 0.0), "exact touching allowed at gap 0")
	assert_true(FootprintCollision.obb_overlap(a, overlap, 0.0), "0.1 m overlap blocked at gap 0")
	assert_almost_eq(SkirmishWorld.WALL_JOIN_TOLERANCE, 0.05, 0.0001, "wall join tolerance contract")
	assert_true(
		FootprintCollision.obb_overlap(a, overlap, -SkirmishWorld.WALL_JOIN_TOLERANCE),
		"0.1 m wall overlap rejected beyond 0.05 m join tolerance"
	)
	var tiny_overlap: Dictionary = FootprintCollision.make_building_obb(
		Vector3(1.085, 0.0, 0.0), Vector2(1.1, 1.1), 0.0
	)
	assert_false(
		FootprintCollision.obb_overlap(a, tiny_overlap, -SkirmishWorld.WALL_JOIN_TOLERANCE),
		"0.015 m wall overlap accepted within join tolerance"
	)
	assert_true(
		FootprintCollision.obb_overlap(a, touching, 0.4),
		"positive placement gap keeps 0.4 m clearance from ordinary buildings"
	)
	var yaw_a: float = deg_to_rad(30.0)
	var dir := Vector2(cos(yaw_a), -sin(yaw_a))
	var rotated_a: Dictionary = FootprintCollision.make_building_obb(
		Vector3(5.0, 0.0, 5.0), Vector2(1.1, 1.1), yaw_a
	)
	var rotated_touch_center: Vector3 = Vector3(5.0 + dir.x * 1.1, 0.0, 5.0 + dir.y * 1.1)
	var rotated_touch: Dictionary = FootprintCollision.make_building_obb(
		rotated_touch_center, Vector2(1.1, 1.1), yaw_a
	)
	assert_false(FootprintCollision.obb_overlap(rotated_a, rotated_touch, 0.0), "rotated walls touch exactly")
	var rotated_small_gap: Dictionary = FootprintCollision.make_building_obb(
		Vector3(5.0 + dir.x * 1.11, 0.0, 5.0 + dir.y * 1.11), Vector2(1.1, 1.1), yaw_a
	)
	assert_false(FootprintCollision.obb_overlap(rotated_a, rotated_small_gap, 0.0), "1 cm clearance allowed at gap 0")
	assert_true(
		FootprintCollision.obb_overlap(rotated_a, rotated_small_gap, 0.05),
		"1 cm clearance rejected when gap requires 5 cm"
	)


func test_route_block_mask_land_bridge_carves_water_crossing() -> void:
	var map_def: MapDefinition = _make_lake_map(10.0)
	var bounds := Rect2(-30.0, -30.0, 60.0, 60.0)
	var cell_size: float = 0.5
	var inset: float = 1.0
	var mask_base = RouteBlockMaskScript.new()
	mask_base.configure(map_def, bounds, cell_size, inset, 0.38, &"land", 0.85)
	assert_true(mask_base.terrain_blocked_at(0.0, 0.0), "lake center is blocked water terrain")
	assert_false(mask_base.terrain_blocked_at(14.0, 0.0), "far shore is dry land terrain")
	assert_true(mask_base.terrain_blocked_at(-10.0, 0.0) or mask_base.terrain_blocked_at(10.0, 0.0), "lake edge water blocked")
	var cells_base: PackedByteArray = mask_base.get_cells(1, PackedFloat32Array(), PackedFloat32Array())
	mask_base.get_cells(1, PackedFloat32Array(), PackedFloat32Array())
	var planner_base := RoutePlanner.new()
	planner_base.configure(0.38, &"land", Callable(mask_base, "is_point_blocked"))
	planner_base.ensure_grid(1, bounds, cell_size, inset, cells_base)
	assert_true(mask_base.is_point_blocked(0.0, 0.0), "point query blocks lake center without bridge")
	assert_false(planner_base.is_cell_passable(planner_base.world_to_cell(Vector2.ZERO)), "lake center cell blocked")
	assert_false(
		planner_base.line_clear(Vector2(-14.0, 0.0), Vector2(14.0, 0.0)),
		"straight shore-to-shore line crosses blocked lake without a bridge"
	)
	var route_base: Dictionary = planner_base.find_path(Vector2(-14.0, 0.0), Vector2(14.0, 0.0))
	assert_true(bool(route_base["ok"]), "land route detours around the lake")
	assert_greater(float((route_base["waypoints"] as Array).size()), 0.0, "unbridged lake crossing requires detour")
	var deck_flat: PackedFloat32Array = _make_flat_obb(Vector2.ZERO, Vector2(12.5, 1.0), 0.0)
	var mask_bridge = RouteBlockMaskScript.new()
	mask_bridge.configure(map_def, bounds, cell_size, inset, 0.38, &"land", 0.85)
	var cells_bridge: PackedByteArray = mask_bridge.get_cells(
		1, PackedFloat32Array(), PackedFloat32Array(), deck_flat
	)
	var planner_bridge := RoutePlanner.new()
	planner_bridge.configure(0.38, &"land", Callable(mask_bridge, "is_point_blocked"))
	planner_bridge.ensure_grid(1, bounds, cell_size, inset, cells_bridge)
	assert_false(mask_bridge.is_point_blocked(0.0, 0.0), "bridge deck point carves lake water passable")
	assert_true(mask_bridge.is_point_blocked(0.0, 4.0), "lake water outside deck remains blocked")
	assert_true(planner_bridge.is_cell_passable(planner_bridge.world_to_cell(Vector2.ZERO)), "bridge deck cell passable")
	assert_true(
		planner_bridge.line_clear(Vector2(-14.0, 0.0), Vector2(14.0, 0.0)),
		"straight shore-to-shore line passes over carved bridge deck"
	)
	var route_bridge: Dictionary = planner_bridge.find_path(Vector2(-14.0, 0.0), Vector2(14.0, 0.0))
	assert_true(bool(route_bridge["ok"]) and not bool(route_bridge["no_path"]), "bridged crossing route ok")
	assert_eq((route_bridge["waypoints"] as Array).size(), 0, "bridged straight crossing needs no detour")
	var rotated_flat: PackedFloat32Array = _make_flat_obb(Vector2.ZERO, Vector2(6.0, 1.05), 0.4)
	var mask_rot = RouteBlockMaskScript.new()
	mask_rot.configure(map_def, bounds, cell_size, inset, 0.38, &"land", 0.85)
	mask_rot.get_cells(2, PackedFloat32Array(), PackedFloat32Array(), rotated_flat)
	assert_false(mask_rot.is_point_blocked(0.0, 0.0), "rotated bridge deck carves lake center")
	assert_false(
		mask_rot.is_point_blocked(5.0 * cos(0.4), -5.0 * sin(0.4)),
		"rotated bridge deck carves along its rotated long axis"
	)
	assert_true(mask_rot.is_point_blocked(0.0, 4.0), "water off rotated deck stays blocked")
	assert_true(mask_rot.is_point_blocked(4.0, 0.0), "water off rotated deck short axis stays blocked")


func test_stone_tier_widths_and_chain_spacing() -> void:
	var watchtower: BuildingDefinition = _load_building("res://data/buildings/watchtower.tres")
	var stone_wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	var reinforced_wall: BuildingDefinition = _load_building("res://data/buildings/reinforced_wall.tres")
	var great_wall: BuildingDefinition = _load_building("res://data/buildings/great_wall.tres")
	var wooden_wall: BuildingDefinition = _load_building("res://data/buildings/wooden_wall.tres")
	var stone_gate: BuildingDefinition = _load_building("res://data/buildings/stone_gate.tres")
	var reinforced_gate: BuildingDefinition = _load_building("res://data/buildings/reinforced_gate.tres")
	var great_gate: BuildingDefinition = _load_building("res://data/buildings/great_gate.tres")
	assert_not_null(watchtower)
	assert_not_null(stone_wall)
	assert_not_null(reinforced_wall)
	assert_not_null(great_wall)
	assert_not_null(wooden_wall)
	assert_not_null(stone_gate)
	assert_not_null(reinforced_gate)
	assert_not_null(great_gate)
	if stone_wall == null or wooden_wall == null or stone_gate == null or watchtower == null:
		return
	assert_almost_eq(stone_wall.footprint.x, watchtower.footprint.x, 0.0001, "stone wall width matches watchtower")
	assert_almost_eq(stone_wall.footprint.y, watchtower.footprint.y, 0.0001, "stone wall depth matches watchtower")
	assert_almost_eq(reinforced_wall.footprint.x, 2.2, 0.0001, "reinforced wall width 2.2")
	assert_almost_eq(great_wall.footprint.x, 2.2, 0.0001, "great wall width 2.2")
	assert_almost_eq(wooden_wall.footprint.x, 1.1, 0.0001, "wooden wall stays 1.1")
	assert_true(stone_gate.footprint.is_equal_approx(Vector2(4.4, 2.2)), "stone gate spans two 2.2 walls")
	assert_true(reinforced_gate.footprint.is_equal_approx(Vector2(4.4, 2.2)), "reinforced gate spans two walls")
	assert_true(great_gate.footprint.is_equal_approx(Vector2(4.4, 2.2)), "great gate spans two walls")
	assert_almost_eq(WallLinePlanner.get_segment_spacing(stone_wall), 2.2, 0.0001, "stone wall chain spacing 2.2")
	assert_almost_eq(WallLinePlanner.get_segment_spacing(reinforced_wall), 2.2, 0.0001, "reinforced spacing 2.2")
	assert_almost_eq(WallLinePlanner.get_segment_spacing(great_wall), 2.2, 0.0001, "great spacing 2.2")
	assert_almost_eq(WallLinePlanner.get_segment_spacing(stone_gate), 2.2, 0.0001, "gate chain spacing 2.2")
	assert_almost_eq(WallLinePlanner.get_segment_spacing(wooden_wall), 1.1, 0.0001, "wooden spacing 1.1")
	var start := Vector3(0.0, 0.0, 0.0)
	var segments: Array[Dictionary] = WallLinePlanner.plan_free_segments(start, start + Vector3(8.8, 0.0, 0.0), 2.2)
	assert_eq(segments.size(), 5, "8.8m stone line yields 5 flush 2.2m segments")
	for index: int in range(1, segments.size()):
		var a: Vector3 = segments[index - 1]["center"] as Vector3
		var b: Vector3 = segments[index]["center"] as Vector3
		assert_almost_eq(a.distance_to(b), 2.2, 0.0001, "stone segments flush")
	var obb_a: Dictionary = FootprintCollision.make_building_obb(start, stone_wall.footprint, 0.0)
	var obb_b: Dictionary = FootprintCollision.make_building_obb(Vector3(2.2, 0.0, 0.0), stone_wall.footprint, 0.0)
	assert_false(FootprintCollision.obb_overlap(obb_a, obb_b, 0.0), "2.2m stone segments touch exactly")


func test_find_wall_snap_end_and_branch_targets() -> void:
	var stone_wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	var wooden_wall: BuildingDefinition = _load_building("res://data/buildings/wooden_wall.tres")
	var bridge: BuildingDefinition = _load_building("res://data/buildings/wooden_bridge.tres")
	assert_not_null(stone_wall)
	assert_not_null(wooden_wall)
	assert_not_null(bridge)
	if stone_wall == null or wooden_wall == null or bridge == null:
		return
	var existing: Array = [
		WallLinePlanner.make_wall_snap_descriptor(Vector3.ZERO, 0.0, Vector2(2.2, 2.2))
	]
	var free_result: Dictionary = WallLinePlanner.find_wall_snap(
		stone_wall, Vector3(20.0, 0.0, 20.0), 0.4, existing
	)
	assert_false(bool(free_result["snapped"]), "no nearby wall keeps free placement")
	assert_true((free_result["position"] as Vector3).is_equal_approx(Vector3(20.0, 0.0, 20.0)), "free position preserved")
	assert_almost_eq(float(free_result["yaw"]), 0.4, 0.0001, "free yaw preserved")
	var end_snap: Dictionary = WallLinePlanner.find_wall_snap(
		stone_wall, Vector3(2.6, 0.0, 0.3), 0.2, existing
	)
	assert_true(bool(end_snap["snapped"]), "near wall end snaps")
	assert_true((end_snap["position"] as Vector3).is_equal_approx(Vector3(2.2, 0.0, 0.0)), "snaps flush end-to-end at 2.2")
	assert_almost_eq(float(end_snap["yaw"]), 0.0, 0.0001, "snap aligns yaw")
	var branch_snap: Dictionary = WallLinePlanner.find_wall_snap(
		wooden_wall, Vector3(0.1, 0.0, 1.2), 0.1, existing
	)
	assert_true(bool(branch_snap["snapped"]), "near wall side snaps T/branch")
	var branch_pos: Vector3 = branch_snap["position"] as Vector3
	assert_almost_eq(branch_pos.z, 1.1 + 0.55, 0.0001, "wooden branch flush to 2.2 wall side")
	assert_almost_eq(absf(branch_pos.x), 0.0, 0.0001, "branch centered on wall face")
	assert_almost_eq(absf(float(branch_snap["yaw"])), PI * 0.5, 0.0001, "branch yaw perpendicular")
	assert_false(bool(WallLinePlanner.find_wall_snap(
		bridge, Vector3(2.6, 0.0, 0.3), 0.2, existing
	)["snapped"]), "bridges do not use wall snap")
	var far_snap: Dictionary = WallLinePlanner.find_wall_snap(
		stone_wall, Vector3(5.0, 0.0, 0.0), 0.0, existing
	)
	assert_false(bool(far_snap["snapped"]), "outside modest snap radius stays free")


func test_wall_gate_pair_geometry_four_wall_line() -> void:
	var support: Array = [
		WallLinePlanner.make_wall_snap_descriptor(Vector3(-2.2, 0.0, 0.0), 0.0, Vector2(2.2, 2.2)),
		WallLinePlanner.make_wall_snap_descriptor(Vector3(0.0, 0.0, 0.0), 0.0, Vector2(2.2, 2.2)),
		WallLinePlanner.make_wall_snap_descriptor(Vector3(2.2, 0.0, 0.0), 0.0, Vector2(2.2, 2.2)),
		WallLinePlanner.make_wall_snap_descriptor(Vector3(4.4, 0.0, 0.0), 0.0, Vector2(2.2, 2.2)),
	]
	# Interior pair (selected B at x=0, neighbor C at x=2.2): valid, gate at 1.1.
	var neighbors_b: Array = [support[2]]
	var pair_b: Dictionary = WallLinePlanner.find_wall_gate_pair(
		Vector3(0.0, 0.0, 0.0), 0.0, Vector2(2.2, 2.2), neighbors_b, support
	)
	assert_true(bool(pair_b["ok"]), "interior wall B has valid gate pair")
	assert_true((pair_b["center"] as Vector3).is_equal_approx(Vector3(1.1, 0.0, 0.0)), "gate centered between B and C")
	# Pair (A,B) at the line start is allowed (2-/3-wall lines can hold gates).
	var pair_a: Dictionary = WallLinePlanner.find_wall_gate_pair(
		Vector3(-2.2, 0.0, 0.0), 0.0, Vector2(2.2, 2.2), [support[1]], support
	)
	assert_true(bool(pair_a["ok"]), "line end pair A+B may become a gate")
	assert_true((pair_a["center"] as Vector3).is_equal_approx(Vector3(-1.1, 0.0, 0.0)), "end gate centered between A and B")
	# Interior pair wins over an end pair when both neighbors are eligible.
	var pair_both: Dictionary = WallLinePlanner.find_wall_gate_pair(
		Vector3(0.0, 0.0, 0.0), 0.0, Vector2(2.2, 2.2), [support[0], support[2]], support
	)
	assert_true((pair_both["center"] as Vector3).is_equal_approx(Vector3(1.1, 0.0, 0.0)), "interior pair preferred")
	# Evenly spaced overlapping drag segments (1.65 m) still pair with the
	# nearest neighbor, never skipping one.
	var overlap: Array = []
	for index: int in range(4):
		overlap.append(WallLinePlanner.make_wall_snap_descriptor(Vector3(1.65 * index, 0.0, 0.0), 0.0, Vector2(2.2, 2.2)))
	var near: Dictionary = WallLinePlanner.find_collinear_wall_neighbor(overlap[1], overlap, 1.0)
	assert_true((near["position"] as Vector3).is_equal_approx(Vector3(3.3, 0.0, 0.0)), "overlapping neighbor is the adjacent segment")
	var stacked: Array = [WallLinePlanner.make_wall_snap_descriptor(Vector3(0.3, 0.0, 0.0), 0.0, Vector2(2.2, 2.2))]
	assert_true(WallLinePlanner.find_collinear_wall_neighbor(support[1], stacked, 1.0).is_empty(), "stacked wall is not a neighbor")
	# Corner/T perpendicular wall touching is rejected as non-collinear.
	var corner_support: Array = [
		support[1],
		WallLinePlanner.make_wall_snap_descriptor(Vector3(0.0, 0.0, 2.2), -PI * 0.5, Vector2(2.2, 2.2)),
	]
	var pair_branch: Dictionary = WallLinePlanner.find_wall_gate_pair(
		Vector3(0.0, 0.0, 0.0), 0.0, Vector2(2.2, 2.2), [corner_support[1]], support
	)
	assert_false(bool(pair_branch["ok"]), "T/branch neighbor is not collinear")
