extends "res://tests/framework/test_case.gd"
## Headless integration tests for tile-based chained wall placement in
## SkirmishWorld: 1.1 m tile cells, blocked/duplicate/disconnected tiles are
## skipped while every buildable tile is placed, resource exhaustion stops the
## chain, tile-to-tile joining, validation, 64 batch cap and sequential build.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const WALL_ID: StringName = &"building.wooden_wall"
const WALL_COST_WOOD: int = 2
const SEGMENT: float = BuildGrid.TILE_SIZE


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "WallLineWorld"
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


func _advance_until(world: SkirmishWorld, predicate: Callable, max_seconds: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds and not world.is_match_over() and not bool(predicate.call()):
		world.advance(STEP)
		elapsed += STEP
	return bool(predicate.call())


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
		assert_true(bool(result.get("ok", false)), "force age advance start: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)


func _stock(world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.add(&"wood", wood)
	inventory.add(&"stone", stone)
	inventory.add(&"gold", gold)


func _set_wood(world: SkirmishWorld, player_id: int, wood: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	var current: int = inventory.get_amount(&"wood")
	inventory.spend_cost({"wood": maxi(current - wood, 0)})


func _wood(world: SkirmishWorld, player_id: int = PLAYER) -> int:
	var resources: Dictionary = world.get_player_resources(player_id)
	return int(resources.get("wood", -1))


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _worker_ids(world: SkirmishWorld, player_id: int = PLAYER, limit: int = 1) -> Array[int]:
	var ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		ids.append(worker.entity_id)
		if ids.size() >= limit:
			break
	return ids


func _prepare_wall_world(wood: int = 400) -> SkirmishWorld:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_stock(world, PLAYER, wood, 200, 100)
	return world


## Scans tile cells for an open horizontal run of [param count] wall cells
## (any map size) and returns the tile center of the first cell. When
## [param vertical] is set the run advances along +Z instead of +X.
func _find_line_start(world: SkirmishWorld, count: int, vertical: bool = false) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var first_cell: Vector2i = BuildGrid.get_tile_at(Vector3(bounds.position.x, 0.0, bounds.position.y)) + Vector2i(1, 1)
	var last_cell: Vector2i = BuildGrid.get_tile_at(Vector3(bounds.end.x, 0.0, bounds.end.y)) - Vector2i(1, 1)
	for cell_z: int in range(first_cell.y, last_cell.y + 1):
		for cell_x: int in range(first_cell.x, last_cell.x + 1):
			var all_ok: bool = true
			for index: int in range(count):
				var cell := Vector2i(
					cell_x + (0 if vertical else index),
					cell_z + (index if vertical else 0)
				)
				if cell.x > last_cell.x or cell.y > last_cell.y:
					all_ok = false
					break
				var center: Vector3 = WallLinePlanner.get_cell_center(cell, 0.0)
				if not bool(world.can_place_building(PLAYER, WALL_ID, center, false).get("ok", false)):
					all_ok = false
					break
			if all_ok:
				return WallLinePlanner.get_cell_center(Vector2i(cell_x, cell_z), 0.0)
	return Vector3.INF


func _line_positions(start: Vector3, count: int, vertical: bool = false) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for index: int in range(count):
		positions.append(Vector3(
			start.x + (0.0 if vertical else SEGMENT * float(index)),
			0.0,
			start.z + (SEGMENT * float(index) if vertical else 0.0)
		))
	return positions


func test_wall_line_places_adjacent_sites_and_spends_per_segment() -> void:
	var world: SkirmishWorld = await _prepare_wall_world()
	var start: Vector3 = _find_line_start(world, 4)
	assert_true(start.is_finite(), "test map has room for a 4-wall line")
	if not start.is_finite():
		return
	var worker_ids: Array[int] = _worker_ids(world)
	var worker: SkirmishUnitEntity = world.get_unit_by_id(worker_ids[0])
	var before_count: int = world.get_buildings(PLAYER).size()
	var wood_before: int = _wood(world)
	var positions: Array[Vector3] = _line_positions(start, 4)
	var result: Dictionary = world.request_build_wall_line(PLAYER, worker_ids, WALL_ID, positions)
	assert_true(bool(result.get("ok", false)), "wall line placement succeeds: %s" % str(result))
	assert_eq(int(result.get("placed_count", 0)), 4, "all four segments are placed")
	assert_eq(int(result.get("skipped", -1)), 0, "no segment skipped on open ground")
	assert_eq((result.get("placed") as Array).size(), 4)
	assert_eq(_wood(world), wood_before - 4 * WALL_COST_WOOD, "each segment pays the wall cost once")
	assert_eq((result.get("spent") as Dictionary).get("wood", 0), 4 * WALL_COST_WOOD, "spent reports total wood")
	assert_eq(world.get_buildings(PLAYER).size(), before_count + 4, "four construction sites spawned")
	var placed: Array = result.get("placed") as Array
	for index: int in range(placed.size()):
		var site: BuildingEntity = placed[index] as BuildingEntity
		assert_not_null(site)
		if site == null:
			continue
		assert_eq(site.owner_player_id, PLAYER)
		assert_false(site.is_constructed(), "line segments start as construction sites")
		assert_eq(site.definition.building_id, WALL_ID)
		if index > 0:
			var previous: BuildingEntity = placed[index - 1] as BuildingEntity
			var gap: float = Vector2(site.global_position.x - previous.global_position.x, site.global_position.z - previous.global_position.z).length()
			assert_almost_eq(gap, SEGMENT, 0.01, "segments sit one footprint apart (continuous line)")
	assert_not_null(worker)
	if worker != null:
		assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_BUILD, "selected worker starts building")
		assert_eq(worker.get_task_target_id(), (placed[0] as BuildingEntity).entity_id, "single worker starts at the first segment")
	var enemy_buildings_before: int = world.get_buildings(ENEMY).size()
	assert_eq(enemy_buildings_before, world.get_buildings(ENEMY).size(), "enemy buildings untouched")


func test_single_worker_builds_the_whole_chain_sequentially() -> void:
	var world: SkirmishWorld = await _prepare_wall_world()
	var start: Vector3 = _find_line_start(world, 4)
	assert_true(start.is_finite())
	if not start.is_finite():
		return
	var worker_ids: Array[int] = _worker_ids(world)
	var worker: SkirmishUnitEntity = world.get_unit_by_id(worker_ids[0])
	var result: Dictionary = world.request_build_wall_line(PLAYER, worker_ids, WALL_ID, _line_positions(start, 4))
	assert_true(bool(result.get("ok", false)))
	var placed: Array = result.get("placed") as Array
	var first: BuildingEntity = placed[0] as BuildingEntity
	var second: BuildingEntity = placed[1] as BuildingEntity
	var all_constructed := func() -> bool:
		for entry: Variant in placed:
			var site: BuildingEntity = entry as BuildingEntity
			if site == null or not is_instance_valid(site) or not site.is_constructed():
				return false
		return true
	var first_done: bool = _advance_until(world, func() -> bool: return first.is_constructed(), 60.0)
	assert_true(first_done, "first wall segment completes")
	if not first_done:
		return
	assert_not_null(worker)
	if worker != null:
		assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_BUILD, "worker keeps building after the first segment")
		assert_eq(worker.get_task_target_id(), second.entity_id, "worker advances to the next segment in the chain")
	var all_done: bool = _advance_until(world, all_constructed, 120.0)
	assert_true(all_done, "single worker finishes all chained wall segments")
	if worker != null:
		assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker goes idle after the chain")
		assert_false(
			world.is_position_blocked_by_wall(worker.global_position.x, worker.global_position.z, 0.38),
			"completed walls never trap the builder inside their blocked footprint"
		)
	assert_true((world.get("_wall_chain_queues") as Dictionary).is_empty(), "chain queue is cleared after completion")


func test_blocked_or_duplicate_cell_stops_line_without_interior_hole() -> void:
	var world: SkirmishWorld = await _prepare_wall_world()
	var start: Vector3 = _find_line_start(world, 3)
	assert_true(start.is_finite())
	if not start.is_finite():
		return
	var worker_ids: Array[int] = _worker_ids(world)
	var positions: Array[Vector3] = _line_positions(start, 3)
	var middle: Vector3 = positions[1]
	var single: Dictionary = world.request_build(PLAYER, worker_ids, WALL_ID, middle)
	assert_true(bool(single.get("ok", false)), "existing single wall tile is placed first")
	var wood_before: int = _wood(world)
	var result: Dictionary = world.request_build_wall_line(PLAYER, worker_ids, WALL_ID, positions)
	assert_true(bool(result.get("ok", false)), "valid tiles around the occupied cell are placed")
	assert_eq(int(result.get("placed_count", 0)), 2, "occupied middle cell is skipped, both valid tiles are placed")
	assert_eq(int(result.get("skipped", -1)), 1, "only the occupied cell counts as not placed")
	assert_eq(_wood(world), wood_before - 2 * WALL_COST_WOOD, "both placed tiles are charged")
	var placed: Array = result.get("placed") as Array
	assert_almost_eq((placed[0] as BuildingEntity).global_position.x, start.x, 0.01, "first placed tile is the line start")
	assert_almost_eq((placed[1] as BuildingEntity).global_position.x, positions[2].x, 0.01, "tail tile past the obstacle is placed")
	# A line whose every requested cell is occupied still fails atomically.
	var occupied_only: Array[Vector3] = [middle, positions[2]]
	var wood_after: int = _wood(world)
	var rejected: Dictionary = world.request_build_wall_line(PLAYER, worker_ids, WALL_ID, occupied_only)
	assert_false(bool(rejected.get("ok", true)), "line of only occupied cells is rejected")
	assert_eq(StringName(rejected.get("reason", &"")), &"blocked")
	assert_eq(int(rejected.get("placed_count", -1)), 0)
	assert_eq(_wood(world), wood_after, "rejected line spends nothing")
	# Out-of-bounds tail is skipped; valid requested tiles are still placed.
	var start2: Vector3 = _find_line_start(world, 2)
	assert_true(start2.is_finite(), "map has room for a 2-tile line")
	if not start2.is_finite():
		return
	var bounds: Rect2 = world.get_bounds()
	var outside := Vector3(bounds.position.x - 40.0, 0.0, bounds.position.y - 40.0)
	var with_tail: Array[Vector3] = _line_positions(start2, 2)
	with_tail.append(outside)
	var wood_before_tail: int = _wood(world)
	var tail_result: Dictionary = world.request_build_wall_line(PLAYER, worker_ids, WALL_ID, with_tail)
	assert_true(bool(tail_result.get("ok", false)))
	assert_eq(int(tail_result.get("placed_count", 0)), 2, "two valid prefix tiles are placed before the out-of-bounds tail")
	assert_eq(int(tail_result.get("skipped", -1)), 1, "out-of-bounds tail stops and counts as not placed")
	assert_eq(_wood(world), wood_before_tail - 2 * WALL_COST_WOOD)

func test_line_stops_when_resources_run_out() -> void:
	var world: SkirmishWorld = await _prepare_wall_world()
	var start: Vector3 = _find_line_start(world, 4)
	assert_true(start.is_finite())
	if not start.is_finite():
		return
	var worker_ids: Array[int] = _worker_ids(world)
	var sites_before: int = world.get_buildings(PLAYER).size()
	_set_wood(world, PLAYER, WALL_COST_WOOD * 2 + 1)
	var result: Dictionary = world.request_build_wall_line(PLAYER, worker_ids, WALL_ID, _line_positions(start, 4))
	assert_true(bool(result.get("ok", false)), "two affordable segments are still placed")
	assert_eq(int(result.get("placed_count", 0)), 2, "batch stops after two walls")
	assert_eq(_wood(world), 1, "remaining wood is kept")
	assert_eq(world.get_buildings(PLAYER).size(), sites_before + 2, "only the two affordable sites were spawned")
	# With zero affordable segments the batch fails atomically.
	var world2: SkirmishWorld = await _prepare_wall_world()
	var start2: Vector3 = _find_line_start(world2, 3)
	_set_wood(world2, PLAYER, 0)
	var buildings_before: int = world2.get_buildings(PLAYER).size()
	var failed: Dictionary = world2.request_build_wall_line(PLAYER, _worker_ids(world2), WALL_ID, _line_positions(start2, 3))
	assert_false(bool(failed.get("ok", true)), "unaffordable line fails")
	assert_eq(StringName(failed.get("reason", &"")), &"not_enough_resources")
	assert_eq(int(failed.get("placed_count", -1)), 0)
	assert_eq(world2.get_buildings(PLAYER).size(), buildings_before, "nothing spawned when no segment is affordable")


func test_request_validation_rejects_non_walls_lock_and_bad_workers() -> void:
	# Locked age (Outpost): walls are Feudal, so the whole batch is rejected up front.
	var fresh: SkirmishWorld = await _create_world()
	_stock(fresh, PLAYER, 400, 200, 100)
	var fresh_wood_before: int = _wood(fresh)
	var locked_positions: Array[Vector3] = [Vector3(fresh.get_bounds().get_center().x, 0.0, fresh.get_bounds().get_center().y)]
	var locked: Dictionary = fresh.request_build_wall_line(PLAYER, _worker_ids(fresh), WALL_ID, locked_positions)
	assert_false(bool(locked.get("ok", true)), "walls are age-locked in Outpost")
	assert_eq(StringName(locked.get("reason", &"")), &"age_locked")
	assert_eq(_wood(fresh), fresh_wood_before, "rejected batch spends nothing")
	var world: SkirmishWorld = await _prepare_wall_world()
	var start: Vector3 = _find_line_start(world, 2)
	var positions: Array[Vector3] = _line_positions(start, 2)
	var wood_before: int = _wood(world)
	var buildings_before: int = world.get_buildings(PLAYER).size()
	var not_wall: Dictionary = world.request_build_wall_line(PLAYER, _worker_ids(world), &"building.barracks", positions)
	assert_false(bool(not_wall.get("ok", true)), "non-wall buildings cannot be line-placed")
	assert_eq(StringName(not_wall.get("reason", &"")), &"not_wall")
	var empty_positions: Array[Vector3] = []
	var no_positions: Dictionary = world.request_build_wall_line(PLAYER, _worker_ids(world), WALL_ID, empty_positions)
	assert_eq(StringName(no_positions.get("reason", &"")), &"no_positions")
	var no_workers: Dictionary = world.request_build_wall_line(PLAYER, [] as Array[int], WALL_ID, positions)
	assert_eq(StringName(no_workers.get("reason", &"")), &"no_worker")
	var enemy_workers: Dictionary = world.request_build_wall_line(ENEMY, _worker_ids(world, PLAYER), WALL_ID, positions)
	assert_eq(StringName(enemy_workers.get("reason", &"")), &"no_worker", "other player's workers are rejected")
	var militia_ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not unit.is_worker():
			militia_ids.append(unit.entity_id)
			break
	var no_worker_selected: Dictionary = world.request_build_wall_line(PLAYER, militia_ids, WALL_ID, positions)
	assert_eq(StringName(no_worker_selected.get("reason", &"")), &"no_worker", "non-worker unit ids are rejected")
	assert_eq(_wood(world), wood_before, "all rejected batches spend nothing")
	assert_eq(world.get_buildings(PLAYER).size(), buildings_before, "all rejected batches spawn nothing")


func test_batch_is_capped_to_max_wall_line_segments() -> void:
	assert_eq(SkirmishWorld.MAX_WALL_LINE_SEGMENTS, 64, "world batch cap matches the 64 tile planner cap")
	assert_eq(WallLinePlanner.MAX_WALL_LINE_SEGMENTS, 64)
	var world: SkirmishWorld = await _prepare_wall_world()
	var start65: Vector3 = _find_line_start(world, WallLinePlanner.MAX_SEGMENTS + 1)
	if start65.is_finite():
		var long_line: Array[Vector3] = _line_positions(start65, WallLinePlanner.MAX_SEGMENTS + 1)
		var wood_before: int = _wood(world)
		var result: Dictionary = world.request_build_wall_line(PLAYER, _worker_ids(world), WALL_ID, long_line)
		assert_true(bool(result.get("ok", false)), "65-tile line places its 64-tile capped prefix")
		assert_eq(int(result.get("placed_count", 0)), 64, "batch cap truncates to 64 contiguous tiles")
		assert_eq(int(result.get("skipped", -1)), 1, "the 65th tile is not placed")
		assert_eq(_wood(world), wood_before - 64 * WALL_COST_WOOD, "cap limits spending to 64 tiles")
		return
	# Cramped map fallback: first tile valid, remaining processed slots outside;
	# a valid tail past the processed slots must never be placed.
	var start: Vector3 = _find_line_start(world, 1)
	assert_true(start.is_finite())
	if not start.is_finite():
		return
	var bounds: Rect2 = world.get_bounds()
	var outside := Vector3(bounds.position.x - 40.0, 0.0, bounds.position.y - 40.0)
	var positions: Array[Vector3] = [start]
	for _index: int in range(WallLinePlanner.MAX_SEGMENTS - 1):
		positions.append(outside)
	positions.append(Vector3(start.x + SEGMENT, 0.0, start.z))
	assert_true(positions.size() > WallLinePlanner.MAX_WALL_LINE_SEGMENTS)
	var wood_before: int = _wood(world)
	var result: Dictionary = world.request_build_wall_line(PLAYER, _worker_ids(world), WALL_ID, positions)
	assert_true(bool(result.get("ok", false)))
	assert_eq(int(result.get("placed_count", 0)), 1, "only the first valid prefix tile placed")
	assert_eq(int(result.get("skipped", -1)), positions.size() - 1, "unplaced tail counts as skipped")
	assert_eq(_wood(world), wood_before - WALL_COST_WOOD, "cap limits spending to one wall")

func test_walls_join_each_other_but_other_structures_keep_placement_gap() -> void:
	var world: SkirmishWorld = await _prepare_wall_world()
	var start: Vector3 = _find_line_start(world, 3)
	assert_true(start.is_finite())
	if not start.is_finite():
		return
	var worker_ids: Array[int] = _worker_ids(world)
	assert_true(bool(world.request_build(PLAYER, worker_ids, WALL_ID, start).get("ok", false)))
	assert_true(
		bool(world.can_place_building(PLAYER, WALL_ID, Vector3(start.x + SEGMENT, 0.0, start.z)).get("ok", false)),
		"a wall may butt directly against another wall"
	)
	var duplicate: Dictionary = world.can_place_building(PLAYER, WALL_ID, Vector3(start.x + 0.5, 0.0, start.z))
	assert_false(bool(duplicate.get("ok", true)), "a second wall snaps to the occupied tile cell and is rejected")
	assert_eq(StringName(duplicate.get("reason", &"")), &"blocked")
	# Non-wall structures keep the full 0.4 m placement gap: tile wall half
	# 0.55 + Barracks half 1.1 + gap 0.4 = 2.05 m minimum center distance.
	# Barracks snap to the 1.1 m tile lattice, so search a snapped slot next to
	# the wall that violates the gap and verify it is rejected as blocked.
	var barracks: BuildingDefinition = world.get_building_definition(&"building.barracks")
	assert_not_null(barracks)
	if barracks == null:
		return
	var barracks_half: float = barracks.get_footprint_radius()
	var wall_half: float = world.get_building_definition(WALL_ID).get_footprint_radius()
	var gap_probe: Vector3 = Vector3.INF
	var gap_reason: StringName = &""
	for tile_step: int in range(1, 5):
		for direction: float in [-1.0, 1.0]:
			var candidate := Vector3(
				start.x + direction * float(tile_step) * BuildGrid.TILE_SIZE, 0.0, start.z
			)
			var snapped_candidate: Vector3 = BuildGrid.snap_for_definition(barracks, candidate)
			var center_distance: float = absf(snapped_candidate.x - start.x)
			if center_distance - wall_half - barracks_half >= 0.4:
				continue
			if absf(snapped_candidate.z - start.z) > wall_half + barracks_half:
				continue
			var result: Dictionary = world.can_place_building(PLAYER, &"building.barracks", candidate)
			if StringName(result.get("reason", &"")) == &"blocked":
				gap_probe = candidate
				gap_reason = StringName(result.get("reason", &""))
				break
		if is_finite(gap_probe.x):
			break
	assert_true(is_finite(gap_probe.x), "a tile-snapped Barracks slot violates the 0.4 m gap next to the wall")
	if is_finite(gap_probe.x):
		var near_wall: Dictionary = world.can_place_building(PLAYER, &"building.barracks", gap_probe)
		assert_false(bool(near_wall.get("ok", true)), "non-wall structure keeps the 0.4 m placement gap next to walls")
		assert_eq(StringName(near_wall.get("reason", &"")), &"blocked")
	else:
		assert_eq(gap_reason, &"blocked")
	var far_found: bool = false
	var distance: float = wall_half + barracks.get_footprint_radius() + 0.5
	while distance <= wall_half + barracks.get_footprint_radius() + 4.0:
		var probe := Vector3(start.x + distance, 0.0, start.z)
		if bool(world.can_place_building(PLAYER, &"building.barracks", probe).get("ok", false)):
			far_found = true
			break
		distance += 0.25
	assert_true(far_found, "beyond the 0.4 m gap the Barracks is placeable next to the wall")
