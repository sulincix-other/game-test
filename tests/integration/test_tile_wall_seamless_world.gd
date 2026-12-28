extends "res://tests/framework/test_case.gd"
## Integration tests for seamless tile walls (run after the world patch in
## docs/integration/tile_walls_world_patch.md): a 17-tile span places exactly
## 17 contiguous 1.1 m wall cells with no gap, blocked/duplicate cells stop the
## line without interior holes, resources stop a contiguous prefix, the batch
## cap is 64, and per-tile costs/HP/upgrades/gate passability hold.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const WALL_ID: StringName = &"building.wooden_wall"
const GATE_ID: StringName = &"building.wooden_gate"
const TILE: float = BuildGrid.TILE_SIZE


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TileWallSeamlessWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0001 and not world.is_match_over():
		world.advance(minf(STEP, remaining))
		remaining -= STEP


func _force_feudal(world: SkirmishWorld) -> void:
	_stock(world, 5000, 5000, 5000)
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(PLAYER) < 2 and guard < 4:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(PLAYER)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		if not bool(age_service.start_advance(PLAYER, completed).get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)
	_stock(world, 5000, 5000, 5000)


func _stock(world: SkirmishWorld, wood: int, stone: int, gold: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.spend(inventory.get_snapshot())
	inventory.add(&"wood", wood)
	inventory.add(&"stone", stone)
	inventory.add(&"gold", gold)
	inventory.add(&"food", 500)


func _worker_ids(world: SkirmishWorld) -> Array[int]:
	var ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			ids.append(unit.entity_id)
			if ids.size() >= 2:
				break
	return ids


func _cell_center(cell: Vector2i) -> Vector3:
	return WallLinePlanner.get_cell_center(cell, 0.0)


func _find_line_start(world: SkirmishWorld, count: int) -> Vector3:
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
				if not bool(world.can_place_building(PLAYER, WALL_ID, _cell_center(cell), false).get("ok", false)):
					all_ok = false
					break
			if all_ok:
				return _cell_center(Vector2i(cell_x, cell_z))
	return Vector3.INF


func _line_positions(start: Vector3, count: int) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for index: int in range(count):
		positions.append(Vector3(start.x + TILE * float(index), 0.0, start.z))
	return positions


func _complete_all(world: SkirmishWorld, sites: Array) -> void:
	for entry: Variant in sites:
		var site: BuildingEntity = entry as BuildingEntity
		if site == null or not site.is_alive():
			continue
		if not site.advance_construction(60.0):
			continue
		world.handle_building_completed(site)


func test_seventeen_tile_line_places_exactly_seventeen_seamless_walls() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_feudal(world)
	_stock(world, 400, 200, 100)
	var start: Vector3 = _find_line_start(world, 17)
	assert_true(start.is_finite(), "map has an open 17-tile strip")
	if not start.is_finite():
		return
	var positions: Array[Vector3] = _line_positions(start, 17)
	var wood_before: int = int(world.get_player_resources(PLAYER).get("wood", -1))
	var result: Dictionary = world.request_build_wall_line(PLAYER, _worker_ids(world), WALL_ID, positions)
	assert_true(bool(result.get("ok", false)), "17-tile wall line placed: %s" % str(result))
	assert_eq(int(result.get("placed_count", 0)), 17, "17-tile span places exactly 17 wall segments")
	assert_eq(int(result.get("skipped", -1)), 0, "no tile skipped on open ground")
	assert_eq(int(world.get_player_resources(PLAYER).get("wood", -1)), wood_before - 17 * 2, "17 wooden tile walls cost 34 wood")
	var placed: Array = result.get("placed", []) as Array
	assert_eq(placed.size(), 17)
	var cells: Array[Vector2i] = []
	for index: int in range(placed.size()):
		var site: BuildingEntity = placed[index] as BuildingEntity
		assert_not_null(site)
		if site == null:
			continue
		assert_almost_eq(site.global_position.x, positions[index].x, 0.01, "segment %d sits on its planned tile center" % index)
		assert_almost_eq(site.global_position.z, positions[index].z, 0.01)
		var cell: Vector2i = BuildGrid.get_tile_at(site.global_position)
		cells.append(cell)
		assert_eq(BuildGrid.get_occupied_tiles(site.global_position, site.definition.footprint), [cell] as Array[Vector2i], "segment %d covers exactly one 1x1 tile cell" % index)
	assert_eq(cells.size(), 17)
	assert_true(WallLinePlanner.is_contiguous_path(cells), "17 walls form one edge-connected chain with no gaps")
	for index: int in range(1, cells.size()):
		assert_true(WallLinePlanner.are_cells_edge_adjacent(cells[index - 1], cells[index]), "cells %d/%d share a full edge" % [index - 1, index])
	var first_bounds: Rect2 = BuildGrid.get_tile_bounds(cells[0])
	var last_bounds: Rect2 = BuildGrid.get_tile_bounds(cells[cells.size() - 1])
	assert_almost_eq(last_bounds.end.x - first_bounds.position.x, 17.0 * TILE, 0.0001, "17 cells span exactly 18.7 m continuously")
	_complete_all(world, placed)
	for index: int in range(cells.size()):
		var center: Vector3 = _cell_center(cells[index])
		assert_true(world.is_position_blocked_by_wall(center.x, center.z, 0.05), "completed cell %d blocks its center" % index)
		if index > 0:
			var boundary_x: float = BuildGrid.get_tile_bounds(cells[index]).position.x
			assert_true(
				world.is_position_blocked_by_wall(boundary_x, center.z, SkirmishWorld.UNIT_BODY_RADIUS),
				"unit body cannot fit through shared edge %d (no gap)" % index
			)
	# Continuous strip sweep: no unblocked sample anywhere between the ends.
	var left_x: float = BuildGrid.get_tile_bounds(cells[0]).position.x + 0.02
	var right_x: float = BuildGrid.get_tile_bounds(cells[cells.size() - 1]).end.x - 0.02
	var probe_x: float = left_x
	while probe_x <= right_x:
		assert_true(world.is_position_blocked_by_wall(probe_x, start.z, 0.05), "strip point %.2f is covered by a wall" % probe_x)
		probe_x += 0.1


func test_obstacle_duplicate_and_resource_stops_leave_no_interior_hole() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_feudal(world)
	_stock(world, 400, 200, 100)
	var start: Vector3 = _find_line_start(world, 9)
	assert_true(start.is_finite(), "map has an open 9-tile strip")
	if not start.is_finite():
		return
	var workers: Array[int] = _worker_ids(world)
	var line: Array[Vector3] = _line_positions(start, 9)
	var obstacle_index: int = 4
	assert_true(bool(world.request_build(PLAYER, workers, WALL_ID, line[obstacle_index]).get("ok", false)), "existing single wall tile placed at index 4")
	var wood_before: int = int(world.get_player_resources(PLAYER).get("wood", -1))
	var result: Dictionary = world.request_build_wall_line(PLAYER, workers, WALL_ID, line)
	assert_true(bool(result.get("ok", false)), "valid tiles around the obstacle are placed")
	assert_eq(int(result.get("placed_count", 0)), 8, "occupied cell is skipped; all eight valid tiles are placed")
	assert_eq(int(result.get("skipped", -1)), 1, "only the occupied cell counts as not placed")
	assert_eq(int(world.get_player_resources(PLAYER).get("wood", -1)), wood_before - 8 * 2, "every placed tile is charged")
	var placed: Array = result.get("placed", []) as Array
	assert_eq(placed.size(), 8, "placed sites match valid cell count")
	for placed_index: int in range(placed.size()):
		var plan_index: int = placed_index if placed_index < obstacle_index else placed_index + 1
		var site: BuildingEntity = placed[placed_index] as BuildingEntity
		assert_almost_eq(site.global_position.x, line[plan_index].x, 0.01, "placed tile %d matches plan cell %d" % [placed_index, plan_index])
	# Re-requesting the already occupied cells places nothing and spends nothing.
	var wood_after: int = int(world.get_player_resources(PLAYER).get("wood", -1))
	var rejected: Dictionary = world.request_build_wall_line(PLAYER, workers, WALL_ID, [line[obstacle_index], line[obstacle_index + 1]] as Array[Vector3])
	assert_false(bool(rejected.get("ok", true)), "line of already occupied/blocked cells is rejected")
	assert_eq(int(rejected.get("placed_count", -1)), 0)
	assert_eq(int(world.get_player_resources(PLAYER).get("wood", -1)), wood_after, "rejected batch spends nothing")
	# Resource stop places only the affordable contiguous prefix.
	var world2: SkirmishWorld = await _create_world()
	_force_feudal(world2)
	_stock(world2, 7, 50, 50)
	var start2: Vector3 = _find_line_start(world2, 5)
	assert_true(start2.is_finite(), "second map has an open 5-tile strip")
	if not start2.is_finite():
		return
	var position_line: Array[Vector3] = _line_positions(start2, 5)
	var stopped: Dictionary = world2.request_build_wall_line(PLAYER, _worker_ids(world2), WALL_ID, position_line)
	assert_true(bool(stopped.get("ok", false)), "affordable prefix still placed")
	assert_eq(int(stopped.get("placed_count", 0)), 3, "7 wood affords exactly three 2-wood tile walls")
	assert_eq(int(stopped.get("skipped", -1)), 2, "two tail tiles were not placed")
	assert_eq(int(world2.get_player_resources(PLAYER).get("wood", -1)), 1, "remaining wood kept")
	var stopped_placed: Array = stopped.get("placed", []) as Array
	for index: int in range(stopped_placed.size()):
		var site: BuildingEntity = stopped_placed[index] as BuildingEntity
		assert_almost_eq(site.global_position.x, position_line[index].x, 0.01, "affordable prefix stays contiguous")


func test_batch_cap_and_tile_wall_data_stats() -> void:
	assert_eq(SkirmishWorld.MAX_WALL_LINE_SEGMENTS, 64, "world wall-line cap is 64 tile cells")
	var expectations: Dictionary = {
		&"building.wooden_wall": [120.0, 2, 0, 0, 1.5],
		&"building.stone_wall": [260.0, 0, 3, 0, 2.5],
		&"building.reinforced_wall": [420.0, 0, 4, 0, 3.5],
		&"building.great_wall": [660.0, 0, 5, 3, 4.0],
		&"building.wooden_gate": [120.0, 5, 0, 0, 2.0],
		&"building.stone_gate": [260.0, 8, 5, 0, 3.0],
		&"building.reinforced_gate": [420.0, 9, 9, 3, 4.0],
		&"building.great_gate": [660.0, 10, 11, 4, 4.5],
	}
	for building_id: StringName in expectations.keys():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_not_null(definition, "%s loads" % String(building_id))
		if definition == null:
			continue
		var row: Array = expectations[building_id] as Array
		assert_eq(definition.footprint, Vector2(1.1, 1.1), "%s is a 1x1 tile cell" % String(building_id))
		assert_almost_eq(definition.max_health, float(row[0]), 0.001, "%s per-tile HP" % String(building_id))
		assert_eq(definition.get_cost(), {"wood": int(row[1]), "stone": int(row[2]), "gold": int(row[3])}, "%s per-tile cost" % String(building_id))
		assert_almost_eq(definition.build_time_seconds, float(row[4]), 0.001, "%s per-tile build time" % String(building_id))
	var world: SkirmishWorld = await _create_world()
	_force_feudal(world)
	_stock(world, 400, 200, 100)
	var start65: Vector3 = _find_line_start(world, 65)
	if start65.is_finite():
		var long_line: Array[Vector3] = _line_positions(start65, 65)
		var result: Dictionary = world.request_build_wall_line(PLAYER, _worker_ids(world), WALL_ID, long_line)
		assert_true(bool(result.get("ok", false)), "65-tile request places its 64-tile prefix")
		assert_eq(int(result.get("placed_count", 0)), 64, "batch cap truncates to 64 contiguous tile walls")
		assert_eq(int(result.get("skipped", -1)), 1, "65th tile is not placed")


func test_tile_wall_to_gate_upgrade_keeps_tile_and_opens_closed_for_units() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_feudal(world)
	_stock(world, 400, 200, 100)
	var start: Vector3 = _find_line_start(world, 1)
	assert_true(start.is_finite(), "open tile for gate upgrade")
	if not start.is_finite():
		return
	var wall: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, start, true, 0.0)
	assert_not_null(wall)
	if wall == null:
		return
	var wall_id: int = wall.entity_id
	var gate_def: BuildingDefinition = world.get_upgrade_target_definition(wall_id)
	assert_not_null(gate_def)
	if gate_def == null:
		return
	assert_eq(gate_def.building_id, GATE_ID, "wooden wall upgrades to wooden gate")
	assert_eq(gate_def.footprint, Vector2(1.1, 1.1), "gate is a 1x1 tile cell")
	var upgrade: Dictionary = world.request_upgrade_building(PLAYER, wall_id)
	assert_true(bool(upgrade.get("ok", false)), "wall -> gate upgrade started: %s" % str(upgrade))
	_simulate(world, gate_def.build_time_seconds + 0.2)
	assert_eq(wall.definition.building_id, GATE_ID, "same entity converted to gate")
	assert_eq(wall.entity_id, wall_id, "entity id preserved")
	assert_eq(BuildGrid.get_tile_at(wall.global_position), BuildGrid.get_tile_at(start), "gate stays on the same tile cell")
	assert_eq(BuildGrid.get_occupied_tiles(wall.global_position, wall.definition.footprint).size(), 1, "gate covers one tile cell")
	# Park every unit at the farthest map corner so the gate starts closed and
	# only our probe triggers it.
	var bounds: Rect2 = world.get_bounds()
	var corners: Array[Vector3] = [
		Vector3(bounds.position.x + 2.0, 0.0, bounds.position.y + 2.0),
		Vector3(bounds.end.x - 2.0, 0.0, bounds.position.y + 2.0),
		Vector3(bounds.position.x + 2.0, 0.0, bounds.end.y - 2.0),
		Vector3(bounds.end.x - 2.0, 0.0, bounds.end.y - 2.0),
	]
	var gate_center: Vector3 = wall.global_position
	var far: Vector3 = corners[0]
	for corner: Vector3 in corners:
		if Vector2(corner.x - gate_center.x, corner.z - gate_center.z).length() > Vector2(far.x - gate_center.x, far.z - gate_center.z).length():
			far = corner
	var far_position := Vector3(far.x, world._ground_height_at(far.x, far.z), far.z)
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit != null and unit.is_alive() and not unit.is_naval():
			unit.global_position = far_position
	for unit: SkirmishUnitEntity in world.get_units(ENEMY):
		if unit != null and unit.is_alive() and not unit.is_naval():
			unit.global_position = far_position
	_simulate(world, 0.2)
	assert_eq(world.get_gate_state(wall_id), SkirmishWorld.GATE_STATE_CLOSED, "converted tile gate is closed")
	assert_true(world.is_position_blocked_by_wall(wall.global_position.x, wall.global_position.z, 0.35), "closed tile gate blocks like a wall")
	var trigger: float = gate_def.gate_trigger_radius
	var friend: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", wall.global_position + Vector3(trigger - 0.3, 0.0, 0.0))
	assert_not_null(friend)
	if friend == null:
		return
	world.advance(STEP)
	assert_eq(world.get_gate_state(wall_id), SkirmishWorld.GATE_STATE_OPENING, "friendly within trigger radius starts opening")
	_simulate(world, gate_def.gate_open_seconds + 0.2)
	assert_eq(world.get_gate_state(wall_id), SkirmishWorld.GATE_STATE_OPEN, "tile gate opens after gate_open_seconds")
	assert_false(world.is_position_blocked_by_wall(wall.global_position.x, wall.global_position.z, 0.35), "open 1.1 m tile gate lets units pass")
	friend.global_position = far_position
	world.advance(STEP)
	_simulate(world, gate_def.gate_close_seconds + 0.3)
	assert_eq(world.get_gate_state(wall_id), SkirmishWorld.GATE_STATE_CLOSED, "tile gate closes after friendly leaves")
	assert_true(world.is_position_blocked_by_wall(wall.global_position.x, wall.global_position.z, 0.35), "closed tile gate blocks again")
