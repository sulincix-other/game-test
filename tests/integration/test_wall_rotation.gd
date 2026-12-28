extends "res://tests/framework/test_case.gd"
## Integration + pure geometry tests for rotated diagonal walls: yaw folding
## into 0-90 degrees, WallLinePlanner segment yaws, world placement/spawn with
## rotation, tile exemption and OBB collision on rotated footprints.

const PLAYER: int = 1
const STEP: float = 0.1
const WALL_ID: StringName = &"building.wooden_wall"


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "WallRotationWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _force_advance_age(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 4:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		var result: Dictionary = age_service.start_advance(player_id, completed)
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)


func _stock(world: SkirmishWorld, player_id: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.add(&"wood", 5000)
	inventory.add(&"stone", 5000)
	inventory.add(&"gold", 5000)


func _worker_ids(world: SkirmishWorld, player_id: int = PLAYER) -> Array[int]:
	var ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			ids.append(unit.entity_id)
			if ids.size() >= 1:
				break
	return ids


func _find_open_spot(world: SkirmishWorld, yaw: float = 0.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + 4.0
	while z <= bounds.end.y - 4.0:
		var x: float = bounds.position.x + 4.0
		while x <= bounds.end.x - 4.0:
			var candidate := Vector3(x, 0.0, z)
			if bool(world.can_place_building(PLAYER, WALL_ID, candidate, false, yaw).get("ok", false)):
				return candidate
			x += 1.3
		z += 1.3
	return Vector3.INF


func test_wall_yaw_helpers_fold_into_zero_to_ninety_degrees() -> void:
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(0.0), 0.0, 0.0001)
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(PI * 0.25), PI * 0.25, 0.0001)
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(PI * 0.5), 0.0, 0.0001, "90 degrees equals 0 for a square wall")
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(PI * 0.75), PI * 0.25, 0.0001, "135 folds to 45")
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(-PI * 0.25), PI * 0.25, 0.0001, "negative folds positive")
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(-PI * 0.5), 0.0, 0.0001)
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(TAU + PI * 0.25), PI * 0.25, 0.0001)
	assert_almost_eq(WallLinePlanner.normalize_wall_yaw(NAN), 0.0, 0.0001, "NaN falls back to 0")
	assert_almost_eq(WallLinePlanner.get_yaw_for_direction(Vector2(1.0, 0.0)), 0.0, 0.0001, "east = 0")
	assert_almost_eq(WallLinePlanner.get_yaw_for_direction(Vector2(0.0, -1.0)), 0.0, 0.0001, "north folds to 0")
	assert_almost_eq(WallLinePlanner.get_yaw_for_direction(Vector2(1.0, -1.0)), PI * 0.25, 0.0001, "north-east = 45")
	assert_almost_eq(WallLinePlanner.get_yaw_for_direction(Vector2(1.0, 1.0)), PI * 0.25, 0.0001, "south-east folds to 45")
	assert_almost_eq(WallLinePlanner.get_yaw_for_direction(Vector2.ZERO), 0.0, 0.0001)


func test_plan_segments_returns_centers_with_line_yaw() -> void:
	var start := Vector3(0.0, 0.0, 0.0)
	var end := Vector3(6.0, 0.0, -6.0)
	var spacing: float = 2.0
	var segments: Array[Dictionary] = WallLinePlanner.plan_segments(start, end, spacing)
	assert_eq(segments.size(), 5, "8.49 m diagonal at 2 m spacing plans 5 walls")
	var expected_yaw: float = WallLinePlanner.get_line_yaw(start, end)
	assert_almost_eq(expected_yaw, PI * 0.25, 0.0001, "45 degree drag yaw")
	for index: int in range(segments.size()):
		var segment: Dictionary = segments[index]
		var center: Vector3 = segment.get("center", Vector3.ZERO) as Vector3
		assert_almost_eq(float(segment.get("yaw", -1.0)), expected_yaw, 0.0001, "segment %d carries line yaw" % index)
		if index > 0:
			var previous: Vector3 = (segments[index - 1] as Dictionary).get("center", Vector3.ZERO) as Vector3
			assert_almost_eq(Vector2(center.x - previous.x, center.z - previous.z).length(), spacing, 0.001, "centers are one footprint apart")


func test_world_places_and_spawns_rotated_wall_without_snapping() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_stock(world, PLAYER)
	var spot: Vector3 = _find_open_spot(world, PI * 0.25)
	assert_true(spot.is_finite(), "test map has an open diagonal wall spot")
	if not spot.is_finite():
		return
	var raw := spot + Vector3(0.31, 0.0, -0.17)
	var yaw_in: float = PI * 0.25 + PI * 0.5 + TAU
	var validation: Dictionary = world.can_place_building(PLAYER, WALL_ID, raw, true, yaw_in)
	assert_true(bool(validation.get("ok", false)), "rotated wall placement accepted: %s" % str(validation))
	assert_almost_eq((validation.get("position", Vector3.ZERO) as Vector3).x, raw.x, 0.0001, "walls are exempt from tile snapping (x)")
	assert_almost_eq((validation.get("position", Vector3.ZERO) as Vector3).z, raw.z, 0.0001, "walls are exempt from tile snapping (z)")
	assert_almost_eq(float(validation.get("yaw", -1.0)), PI * 0.25, 0.0001, "yaw folds 0-90")
	var result: Dictionary = world.request_build(PLAYER, _worker_ids(world), WALL_ID, raw, yaw_in)
	assert_true(bool(result.get("ok", false)), "rotated wall build request accepted: %s" % str(result))
	var wall: BuildingEntity = result.get("building") as BuildingEntity
	assert_not_null(wall)
	if wall == null:
		return
	assert_almost_eq(wall.get_yaw(), PI * 0.25, 0.0001, "spawned wall stores folded yaw")
	assert_almost_eq(wall.global_position.x, raw.x, 0.001)
	assert_almost_eq(wall.global_position.z, raw.z, 0.001)
	assert_almost_eq(wall.get_footprint_half_extents().x, 1.0, 0.001)
	# Ordinary buildings ignore yaw and snap to the tile grid instead.
	var house_pos: Vector3 = _find_grid_spot(world, &"building.house")
	assert_true(house_pos.is_finite(), "test map has an open house tile spot")
	if not house_pos.is_finite():
		return
	var house_result: Dictionary = world.request_build(
		PLAYER, _worker_ids(world), &"building.house", house_pos, PI * 0.25
	)
	assert_true(bool(house_result.get("ok", false)), "house placement near open spot accepted: %s" % str(house_result))
	var house: BuildingEntity = house_result.get("building") as BuildingEntity
	assert_not_null(house)
	if house != null:
		assert_almost_eq(house.get_yaw(), 0.0, 0.0001, "ordinary buildings never rotate")
		var snapped: Vector3 = BuildGrid.snap_for_definition(
			world.get_building_definition(&"building.house"), house_pos
		)
		assert_almost_eq(house.global_position.x, snapped.x, 0.001, "house spawned on snapped tile centre")
		assert_almost_eq(house.global_position.z, snapped.z, 0.001)


func _find_grid_spot(world: SkirmishWorld, building_id: StringName) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + 4.0
	while z <= bounds.end.y - 4.0:
		var x: float = bounds.position.x + 4.0
		while x <= bounds.end.x - 4.0:
			# Offset by 0.2 m so snapping is exercised; require the snapped
			# placement itself to be valid.
			var candidate := Vector3(x + 0.2, 0.0, z + 0.2)
			if bool(world.can_place_building(PLAYER, building_id, candidate, false).get("ok", false)):
				return candidate
			x += 1.1
		z += 1.1
	return Vector3.INF


func test_rotated_wall_obb_collision_differs_from_axis_aligned() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_stock(world, PLAYER)
	var spot: Vector3 = _find_collision_test_spot(world)
	assert_true(spot.is_finite(), "open wall spot for collision probes")
	if not spot.is_finite():
		return
	var wall: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, spot, true, 0.0)
	assert_not_null(wall)
	if wall == null:
		return
	# A diagonal offset of (1.8, 1.8) overlaps an axis-aligned 2x2 neighbor
	# (1.8 < 2.0 on both axes) but a 45-degree rotated wall clears SAT there
	# (center projection on its local Z axis is 2.55 > 1 + 1.414).
	var raw: Vector3 = spot + Vector3(1.8, 0.0, 1.8)
	var axis_blocked: Dictionary = world.can_place_building(PLAYER, WALL_ID, raw, true, 0.0)
	assert_false(bool(axis_blocked.get("ok", true)), "axis-aligned neighbor at 1.8/1.8 overlaps")
	assert_eq(StringName(axis_blocked.get("reason", &"")), &"blocked")
	var rotated_ok: Dictionary = world.can_place_building(PLAYER, WALL_ID, raw, true, PI * 0.25)
	assert_true(bool(rotated_ok.get("ok", false)), "45-degree wall at same offset is clear: %s" % str(rotated_ok))
	var closer: Vector3 = spot + Vector3(1.5, 0.0, 1.5)
	var rotated_blocked: Dictionary = world.can_place_building(PLAYER, WALL_ID, closer, true, PI * 0.25)
	assert_false(bool(rotated_blocked.get("ok", true)), "closer diagonal position still overlaps the rotated wall")
	# Rotated walls join collinearly along their local X axis at 2 m spacing
	# once the first rotated wall actually exists at the probe position.
	var rotated_wall: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, raw, true, PI * 0.25)
	assert_not_null(rotated_wall)
	if rotated_wall == null:
		return
	var local_step := Vector2(cos(PI * 0.25), -sin(PI * 0.25)) * 2.0
	var join_pos: Vector3 = raw + Vector3(local_step.x, 0.0, local_step.y)
	var join: Dictionary = world.can_place_building(PLAYER, WALL_ID, join_pos, true, PI * 0.25)
	assert_true(bool(join.get("ok", false)), "rotated walls join edge-to-edge at 2 m along the line: %s" % str(join))
	var join_too_close: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, raw + Vector3(local_step.x, 0.0, local_step.y) * 0.95, true, PI * 0.25
	)
	assert_false(bool(join_too_close.get("ok", true)), "overlapping rotated join is rejected")


## Open ground where the wall spot and all collision-probe neighbours are free
## of terrain, buildings and resource nodes before the wall is spawned.
func _find_collision_test_spot(world: SkirmishWorld) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var dir := Vector2(1.0, -1.0).normalized() * 2.0
	var probes: Array[Vector3] = [
		Vector3(1.8, 0.0, 1.8), Vector3(1.5, 0.0, 1.5), Vector3(dir.x, 0.0, dir.y),
	]
	var z: float = bounds.position.y + 6.0
	while z <= bounds.end.y - 6.0:
		var x: float = bounds.position.x + 6.0
		while x <= bounds.end.x - 6.0:
			var spot := Vector3(x, 0.0, z)
			var all_ok: bool = bool(world.can_place_building(PLAYER, WALL_ID, spot, false, 0.0).get("ok", false))
			if all_ok:
				for probe: Vector3 in probes:
					if world.is_water_position(spot.x + probe.x, spot.z + probe.z):
						all_ok = false
						break
					# Probe ground must be completely free before spawning: valid
					# for a wall at both 0 and 45 degrees (no nearby nodes or
					# buildings, dry, flat, in bounds).
					if not bool(world.can_place_building(PLAYER, WALL_ID, spot + probe, false, 0.0).get("ok", false)):
						all_ok = false
						break
					if not bool(world.can_place_building(PLAYER, WALL_ID, spot + probe, false, PI * 0.25).get("ok", false)):
						all_ok = false
						break
			if all_ok:
				return spot
			x += 1.7
		z += 1.7
	return Vector3.INF


func test_rotated_wall_line_batch_places_with_auto_and_explicit_yaws() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_stock(world, PLAYER)
	var start: Vector3 = _find_diagonal_line_start(world, 4)
	assert_true(start.is_finite(), "open diagonal strip for a 4-wall line")
	if not start.is_finite():
		return
	var dir := Vector2(1.0, -1.0).normalized()
	var positions: Array[Vector3] = []
	for index: int in range(4):
		positions.append(start + Vector3(dir.x, 0.0, dir.y) * (2.0 * float(index)))
	var result: Dictionary = world.request_build_wall_line(
		PLAYER, _worker_ids(world), WALL_ID, positions
	)
	assert_true(bool(result.get("ok", false)), "diagonal wall line placed: %s" % str(result))
	assert_eq(int(result.get("placed_count", 0)), 4, "all four diagonal segments placed with auto yaw")
	assert_almost_eq(float(result.get("skipped", -1)), 0.0, 0.0)
	var placed: Array = result.get("placed", []) as Array
	for entry: Variant in placed:
		var wall: BuildingEntity = entry as BuildingEntity
		assert_not_null(wall)
		if wall != null:
			assert_almost_eq(wall.get_yaw(), PI * 0.25, 0.0001, "auto line yaw follows the drag direction")
	# Explicit per-segment yaws override the auto orientation.
	var second_start: Vector3 = _find_diagonal_line_start(world, 2)
	if second_start.is_finite():
		var explicit: Array[Vector3] = [second_start, second_start + Vector3(0.0, 0.0, -2.0)]
		var explicit_result: Dictionary = world.request_build_wall_line(
			PLAYER, _worker_ids(world), WALL_ID, explicit, [PI * 0.5, PI * 0.25 + PI * 0.5]
		)
		if bool(explicit_result.get("ok", false)):
			var explicit_placed: Array = explicit_result.get("placed", []) as Array
			if explicit_placed.size() == 2:
				assert_almost_eq((explicit_placed[0] as BuildingEntity).get_yaw(), 0.0, 0.0001, "explicit 90 deg folds to 0")
				assert_almost_eq((explicit_placed[1] as BuildingEntity).get_yaw(), PI * 0.25, 0.0001, "explicit 135 deg folds to 45")


func _find_diagonal_line_start(world: SkirmishWorld, count: int) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var dir := Vector2(1.0, -1.0).normalized()
	var z: float = bounds.position.y + 4.0
	while z <= bounds.end.y - 4.0:
		var x: float = bounds.position.x + 4.0
		while x <= bounds.end.x - 4.0:
			var all_ok: bool = true
			for index: int in range(count):
				var p := Vector3(x, 0.0, z) + Vector3(dir.x, 0.0, dir.y) * (2.0 * float(index))
				if not bounds.has_point(Vector2(p.x, p.z)):
					all_ok = false
					break
				if not bool(world.can_place_building(PLAYER, WALL_ID, p, false, PI * 0.25).get("ok", false)):
					all_ok = false
					break
			if all_ok:
				return Vector3(x, 0.0, z)
			x += 1.5
		z += 1.5
	return Vector3.INF
