extends "res://tests/framework/test_case.gd"
## Integration + pure geometry tests for wall yaw on the tile grid: yaw folding
## into 0-90 degrees, axis-aligned WallLinePlanner tile yaws, world tile-center
## snapping/spawn, 1.1 m tile joining and OBB collision on rotated footprints.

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


func test_plan_segments_returns_tile_cells_with_axis_yaws() -> void:
	var start: Vector3 = WallLinePlanner.get_cell_center(Vector2i(0, 0), 0.0)
	var end: Vector3 = WallLinePlanner.get_cell_center(Vector2i(3, 3), 0.0)
	var segments: Array[Dictionary] = WallLinePlanner.plan_segments(start, end, BuildGrid.TILE_SIZE)
	assert_eq(segments.size(), 7, "3x3 tile diagonal staircase plans 7 edge-connected cells")
	var cells: Array[Vector2i] = []
	for index: int in range(segments.size()):
		var segment: Dictionary = segments[index]
		var cell: Vector2i = segment.get("cell", Vector2i.ZERO) as Vector2i
		cells.append(cell)
		var center: Vector3 = segment.get("center", Vector3.ZERO) as Vector3
		var expected: Vector3 = WallLinePlanner.get_cell_center(cell, 0.0)
		assert_almost_eq(center.x, expected.x, 0.0001, "segment %d center x on tile cell" % index)
		assert_almost_eq(center.z, expected.z, 0.0001, "segment %d center z on tile cell" % index)
		var yaw: float = float(segment.get("yaw", -1.0))
		assert_true(is_equal_approx(yaw, 0.0) or is_equal_approx(yaw, PI * 0.5), "segment %d yaw stays axis aligned" % index)
	assert_true(WallLinePlanner.is_contiguous_path(cells), "consecutive tile cells share a full edge")
	# Straight X drag yaws at 0; straight Z drag uses the 90-degree axis yaw.
	var x_segments: Array[Dictionary] = WallLinePlanner.plan_segments(
		WallLinePlanner.get_cell_center(Vector2i(0, 0), 0.0),
		WallLinePlanner.get_cell_center(Vector2i(4, 0), 0.0), BuildGrid.TILE_SIZE
	)
	for segment: Dictionary in x_segments:
		assert_almost_eq(float(segment.get("yaw", -1.0)), 0.0, 0.0001, "east line uses yaw 0")
	var z_segments: Array[Dictionary] = WallLinePlanner.plan_segments(
		WallLinePlanner.get_cell_center(Vector2i(0, 0), 0.0),
		WallLinePlanner.get_cell_center(Vector2i(0, 4), 0.0), BuildGrid.TILE_SIZE
	)
	for segment: Dictionary in z_segments:
		assert_almost_eq(float(segment.get("yaw", -1.0)), PI * 0.5, 0.0001, "south line uses 90-degree axis yaw")

func test_world_snaps_walls_to_tile_centers_and_folds_yaw() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_stock(world, PLAYER)
	var spot: Vector3 = _find_open_spot(world, 0.0)
	assert_true(spot.is_finite(), "test map has an open wall tile")
	if not spot.is_finite():
		return
	var wall_def: BuildingDefinition = world.get_building_definition(WALL_ID)
	var raw := spot + Vector3(0.31, 0.0, -0.17)
	var expected_position: Vector3 = BuildGrid.snap_for_definition(wall_def, raw)
	var yaw_in: float = PI * 0.25 + PI * 0.5 + TAU
	var validation: Dictionary = world.can_place_building(PLAYER, WALL_ID, raw, true, yaw_in)
	assert_true(bool(validation.get("ok", false)), "rotated wall placement accepted: %s" % str(validation))
	assert_almost_eq((validation.get("position", Vector3.ZERO) as Vector3).x, expected_position.x, 0.0001, "walls snap to tile center x")
	assert_almost_eq((validation.get("position", Vector3.ZERO) as Vector3).z, expected_position.z, 0.0001, "walls snap to tile center z")
	assert_eq(BuildGrid.get_occupied_tiles(expected_position, wall_def.footprint).size(), 1, "wall covers exactly one tile cell")
	assert_almost_eq(float(validation.get("yaw", -1.0)), PI * 0.25, 0.0001, "yaw folds 0-90")
	var result: Dictionary = world.request_build(PLAYER, _worker_ids(world), WALL_ID, raw, yaw_in)
	assert_true(bool(result.get("ok", false)), "rotated wall build request accepted: %s" % str(result))
	var wall: BuildingEntity = result.get("building") as BuildingEntity
	assert_not_null(wall)
	if wall == null:
		return
	assert_almost_eq(wall.get_yaw(), PI * 0.25, 0.0001, "spawned wall stores folded yaw")
	assert_almost_eq(wall.global_position.x, expected_position.x, 0.001, "wall spawns at snapped tile center x")
	assert_almost_eq(wall.global_position.z, expected_position.z, 0.001, "wall spawns at snapped tile center z")
	assert_almost_eq(wall.get_footprint_half_extents().x, 0.55, 0.001, "wall half extent is 1.1 m / 2")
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


func test_tile_wall_join_and_rotated_wall_obb_collision() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_stock(world, PLAYER)
	var start: Vector3 = _find_open_spot(world, 0.0)
	assert_true(start.is_finite(), "open wall tile for collision probes")
	if not start.is_finite():
		return
	var start_center: Vector3 = WallLinePlanner.get_cell_center(BuildGrid.get_tile_at(start), 0.0)
	var wall: BuildingEntity = world.request_build(PLAYER, _worker_ids(world), WALL_ID, start_center, 0.0).get("building") as BuildingEntity
	assert_not_null(wall)
	if wall == null:
		return
	# Adjacent 1.1 m tile cells join edge-to-edge on both axes (axis-aligned).
	var adjacent_x: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, start_center + Vector3(BuildGrid.TILE_SIZE, 0.0, 0.0), false, 0.0
	)
	assert_true(bool(adjacent_x.get("ok", false)), "neighbouring tile cell joins on +X: %s" % str(adjacent_x))
	var adjacent_z: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, start_center + Vector3(0.0, 0.0, BuildGrid.TILE_SIZE), false, PI * 0.5
	)
	assert_true(bool(adjacent_z.get("ok", false)), "neighbouring tile cell joins on +Z with 90-degree yaw: %s" % str(adjacent_z))
	var duplicate: Dictionary = world.can_place_building(PLAYER, WALL_ID, start_center, false, 0.0)
	assert_false(bool(duplicate.get("ok", true)), "same tile cell is occupied")
	assert_eq(StringName(duplicate.get("reason", &"")), &"blocked")
	# A standalone 45-degree wall keeps its rotated OBB; neighbouring tile
	# placements are rejected because the rotated square overflows its cell.
	world._on_building_died(wall)
	var rotated_wall: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, start_center, true, PI * 0.25)
	assert_not_null(rotated_wall)
	if rotated_wall == null:
		return
	assert_almost_eq(rotated_wall.get_yaw(), PI * 0.25, 0.0001, "standalone rotated wall keeps folded 45-degree yaw")
	var neighbor_rotated: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, start_center + Vector3(BuildGrid.TILE_SIZE, 0.0, 0.0), false, PI * 0.25
	)
	assert_false(bool(neighbor_rotated.get("ok", true)), "diagonal yaw on a neighbouring tile overlaps and is rejected")
	assert_eq(StringName(neighbor_rotated.get("reason", &"")), &"blocked")

func test_tile_wall_line_batch_places_with_axis_and_snapped_yaws() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_stock(world, PLAYER)
	var start: Vector3 = _find_tile_line_start(world, 4)
	assert_true(start.is_finite(), "open tile strip for a 4-wall line")
	if not start.is_finite():
		return
	var positions: Array[Vector3] = []
	for index: int in range(4):
		positions.append(Vector3(start.x + BuildGrid.TILE_SIZE * float(index), 0.0, start.z))
	var result: Dictionary = world.request_build_wall_line(PLAYER, _worker_ids(world), WALL_ID, positions)
	assert_true(bool(result.get("ok", false)), "tile wall line placed: %s" % str(result))
	assert_eq(int(result.get("placed_count", 0)), 4, "all four tile cells placed with auto yaw")
	assert_almost_eq(float(result.get("skipped", -1)), 0.0, 0.0)
	var placed: Array = result.get("placed", []) as Array
	for entry: Variant in placed:
		var wall: BuildingEntity = entry as BuildingEntity
		assert_not_null(wall)
		if wall != null:
			assert_almost_eq(wall.get_yaw(), 0.0, 0.0001, "tile line auto yaw folds axis-aligned to 0")
			assert_eq(BuildGrid.get_occupied_tiles(wall.global_position, wall.definition.footprint).size(), 1)
	# Explicit diagonal/90-degree yaws are snapped to a right angle and folded 0.
	var second_start: Vector3 = _find_tile_line_start(world, 2)
	if second_start.is_finite():
		var explicit: Array[Vector3] = [
			second_start, second_start + Vector3(BuildGrid.TILE_SIZE, 0.0, 0.0)
		]
		var explicit_result: Dictionary = world.request_build_wall_line(
			PLAYER, _worker_ids(world), WALL_ID, explicit, [PI * 0.25, PI * 0.5 + 0.001]
		)
		assert_true(bool(explicit_result.get("ok", false)), "explicit-yaw tile line placed: %s" % str(explicit_result))
		var explicit_placed: Array = explicit_result.get("placed", []) as Array
		assert_eq(explicit_placed.size(), 2)
		for entry: Variant in explicit_placed:
			var wall: BuildingEntity = entry as BuildingEntity
			if wall != null:
				assert_almost_eq(wall.get_yaw(), 0.0, 0.0001, "tile line yaw snaps to a right angle and folds to 0")

func _find_tile_line_start(world: SkirmishWorld, count: int) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var first_cell: Vector2i = BuildGrid.get_tile_at(Vector3(bounds.position.x, 0.0, bounds.position.y)) + Vector2i(1, 1)
	var last_cell: Vector2i = BuildGrid.get_tile_at(Vector3(bounds.end.x, 0.0, bounds.end.y)) - Vector2i(1, 1)
	for cell_z: int in range(first_cell.y, last_cell.y + 1):
		for cell_x: int in range(first_cell.x, last_cell.x + 1):
			var all_ok: bool = true
			for index: int in range(count):
				var cell := Vector2i(cell_x + index, cell_z)
				if cell.x > last_cell.x:
					all_ok = false
					break
				var center: Vector3 = WallLinePlanner.get_cell_center(cell, 0.0)
				if not bool(world.can_place_building(PLAYER, WALL_ID, center, false).get("ok", false)):
					all_ok = false
					break
			if all_ok:
				return WallLinePlanner.get_cell_center(Vector2i(cell_x, cell_z), 0.0)
	return Vector3.INF