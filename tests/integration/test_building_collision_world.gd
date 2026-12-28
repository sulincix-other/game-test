extends "res://tests/framework/test_case.gd"
## Integration tests for the tile-grid placement and square/OBB footprint
## collision rules in SkirmishWorld: snapped building centers, 1x1 tile wall
## cells, placement gap vs wall join tolerance, square-corner checks instead of
## circle approximations, resource circle-vs-rect, rotated OBB world bounds,
## and OBB-based unit push-out when a wall completes.

const PLAYER: int = 1
const STEP: float = 0.1
const WALL_ID: StringName = &"building.wooden_wall"
const HOUSE_ID: StringName = &"building.house"
const PLACEMENT_GAP: float = 0.4


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "BuildingCollisionWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0001 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _stock(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 5000)


func _force_imperial(world: SkirmishWorld) -> void:
	_stock(world)
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(PLAYER) < 4 and guard < 5:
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
	_stock(world)


## Finds a position where [param building_id] is valid at [param position] plus
## every probe offset (all checked with the authoritative candidate placement).
func _find_spot_with_probes(
	world: SkirmishWorld,
	building_id: StringName,
	probe_offsets: Array[Vector3],
	yaw: float = 0.0
) -> Vector3:
	var definition: BuildingDefinition = world.get_building_definition(building_id)
	if definition == null:
		return Vector3.INF
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + 2.0
	while z <= bounds.end.y - 2.0:
		var x: float = bounds.position.x + 2.0
		while x <= bounds.end.x - 2.0:
			var candidate := Vector3(x, 0.0, z + 0.37)
			var snapped: Vector3 = BuildGrid.snap_for_definition(definition, candidate)
			var all_ok: bool = true
			for offset: Vector3 in probe_offsets:
				var probe: Vector3 = snapped + offset
				if not bool(
					world.can_place_building(PLAYER, building_id, probe, false, yaw).get("ok", false)
				):
					all_ok = false
					break
			if all_ok:
				return snapped
			x += 1.37
		z += 1.37
	return Vector3.INF


func _offsets(points: Array[Vector2]) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for point: Vector2 in points:
		result.append(Vector3(point.x, 0.0, point.y))
	return result


func test_request_build_snaps_to_tiles_and_walls_stay_exact() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var house_def: BuildingDefinition = world.get_building_definition(HOUSE_ID)
	var wall_def: BuildingDefinition = world.get_building_definition(WALL_ID)
	assert_not_null(house_def)
	assert_not_null(wall_def)
	if house_def == null or wall_def == null:
		return
	assert_false(BuildGrid.is_exempt(house_def), "house is a tile-grid building")
	assert_false(BuildGrid.is_exempt(wall_def), "walls are no longer exempt from tile snapping")
	assert_true(BuildGrid.is_normalized_footprint(house_def.footprint), "house footprint is whole tiles")
	assert_true(BuildGrid.is_normalized_footprint(wall_def.footprint), "wall footprint is a whole tile multiple")
	assert_eq(BuildGrid.get_definition_tiles(wall_def), Vector2i(1, 1), "wall is a 1x1 tile cell")
	# Every buildable footprint is a whole tile multiple.
	var checked: int = 0
	for raw_definition: Variant in SkirmishContentRegistry.get_building_definitions().values():
		var definition: BuildingDefinition = raw_definition as BuildingDefinition
		if definition == null or not definition.buildable:
			continue
		checked += 1
		assert_true(
			BuildGrid.is_normalized_footprint(definition.footprint),
			"%s footprint %s is a whole tile multiple" % [String(definition.building_id), str(definition.footprint)]
		)
	assert_true(checked > 0, "checked buildable grid buildings")

	# House: request an off-grid position; server snaps before spawning.
	var raw_house: Vector3 = _find_spot_with_probes(
		world, HOUSE_ID, _offsets([Vector2.ZERO, Vector2(0.2, -0.17)])
	)
	assert_true(raw_house.is_finite(), "open house spot")
	if not raw_house.is_finite():
		return
	var grid_raw: Vector3 = raw_house + Vector3(0.2, 0.0, -0.17)
	var worker: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.worker", raw_house + Vector3(4.0, 0.0, 0.0)
	)
	assert_not_null(worker)
	if worker == null:
		return
	var expected_house: Vector3 = BuildGrid.snap_for_definition(house_def, grid_raw)
	var house_result: Dictionary = world.request_build(
		PLAYER, [worker.entity_id] as Array[int], HOUSE_ID, grid_raw
	)
	assert_true(bool(house_result.get("ok", false)), "house request accepted: %s" % str(house_result))
	var house: BuildingEntity = house_result.get("building") as BuildingEntity
	assert_not_null(house)
	if house == null:
		return
	assert_almost_eq(house.global_position.x, expected_house.x, 0.001, "house x snapped to tile lattice")
	assert_almost_eq(house.global_position.z, expected_house.z, 0.001, "house z snapped to tile lattice")
	var half: Vector2 = house_def.footprint * 0.5
	var min_tile_x: float = (house.global_position.x - half.x) / BuildGrid.TILE_SIZE
	var min_tile_z: float = (house.global_position.z - half.y) / BuildGrid.TILE_SIZE
	assert_almost_eq(min_tile_x, roundf(min_tile_x), 0.001, "min tile edge aligned on X")
	assert_almost_eq(min_tile_z, roundf(min_tile_z), 0.001, "min tile edge aligned on Z")
	var tiles: Array[Vector2i] = BuildGrid.get_occupied_tiles(house.global_position, house_def.footprint)
	assert_eq(tiles.size(), 4, "house covers 2x2 whole tiles")

	# Wall: exact off-grid position is preserved (no snapping).
	var wall_spot: Vector3 = _find_spot_with_probes(
		world, WALL_ID, _offsets([Vector2.ZERO, Vector2(0.13, -0.19)])
	)
	assert_true(wall_spot.is_finite(), "open wall spot")
	if not wall_spot.is_finite():
		return
	var exact_raw: Vector3 = wall_spot + Vector3(0.13, 0.0, -0.19)
	var expected_wall: Vector3 = BuildGrid.snap_for_definition(wall_def, exact_raw)
	var wall_result: Dictionary = world.request_build(
		PLAYER, [worker.entity_id] as Array[int], WALL_ID, exact_raw
	)
	assert_true(bool(wall_result.get("ok", false)), "wall request accepted: %s" % str(wall_result))
	var wall: BuildingEntity = wall_result.get("building") as BuildingEntity
	assert_not_null(wall)
	if wall != null:
		assert_almost_eq(wall.global_position.x, expected_wall.x, 0.001, "wall x snaps to tile center")
		assert_almost_eq(wall.global_position.z, expected_wall.z, 0.001, "wall z snaps to tile center")
		assert_eq(BuildGrid.get_occupied_tiles(wall.global_position, wall_def.footprint), [BuildGrid.get_tile_at(expected_wall)] as Array[Vector2i], "wall covers exactly one tile cell")
		assert_eq(BuildGrid.get_definition_tiles(wall_def), Vector2i(1, 1), "walls are 1x1 tile cells")


func test_placement_gap_square_corners_and_wall_join_tolerance() -> void:
	var tile: float = BuildGrid.TILE_SIZE
	var probe_offsets: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(0.5 * tile, 0.0), Vector2(1.5 * tile, 0.0), Vector2(2.5 * tile, 0.0),
		Vector2(0.5 * tile, 0.5 * tile), Vector2(2.5 * tile, 1.5 * tile), Vector2(2.5 * tile, 2.5 * tile),
		Vector2(-0.5 * tile, 0.0), Vector2(0.0, -0.5 * tile),
	]
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_spot_with_probes(world, HOUSE_ID, _offsets(probe_offsets))
	assert_true(spot.is_finite(), "open area for gap/corner probes")
	if not spot.is_finite():
		return
	var house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, spot, true)
	assert_not_null(house)
	if house == null:
		return
	var house_center: Vector3 = BuildGrid.snap_for_definition(world.get_building_definition(HOUSE_ID), spot)
	# Tile wall cells are 1.1 m; House spans 2x2 tiles (half 1.1 m). The wall
	# cells at +0.5 and +1.5 tiles touch/overlap the House (gap 0 < 0.4) and
	# are blocked; the cell at +2.5 tiles leaves a full 1.1 m gap and is clear.
	var touching: Dictionary = world.can_place_building(PLAYER, WALL_ID, house_center + Vector3(1.5 * tile, 0.0, 0.0), false)
	assert_false(bool(touching.get("ok", true)), "wall tile with 0 m gap to house edge is blocked")
	assert_eq(StringName(touching.get("reason", &"")), &"blocked")
	var corner_touch: Dictionary = world.can_place_building(PLAYER, WALL_ID, house_center + Vector3(1.5 * tile, 0.0, 1.5 * tile), false)
	assert_false(bool(corner_touch.get("ok", true)), "wall tile with 0 m gap at the house corner is blocked")
	assert_eq(StringName(corner_touch.get("reason", &"")), &"blocked")
	var corner_clear: Dictionary = world.can_place_building(PLAYER, WALL_ID, house_center + Vector3(2.5 * tile, 0.0, 2.5 * tile), false)
	assert_true(bool(corner_clear.get("ok", false)), "wall tile past the 0.4 m gap diagonally is clear: %s" % str(corner_clear))
	# Walls join each other edge-to-edge on adjacent 1.1 m tile cells.
	var join_offsets: Array[Vector2] = [Vector2.ZERO, Vector2(tile, 0.0), Vector2(-tile, 0.0)]
	var join_spot: Vector3 = _find_spot_with_probes(world, WALL_ID, _offsets(join_offsets))
	assert_true(join_spot.is_finite(), "open area for wall join probes")
	if not join_spot.is_finite():
		return
	var first_wall: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, join_spot, true, 0.0)
	assert_not_null(first_wall)
	if first_wall == null:
		return
	var adjacent: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, join_spot + Vector3(tile, 0.0, 0.0), false
	)
	assert_true(bool(adjacent.get("ok", false)), "walls join edge-to-edge on adjacent 1.1 m tiles: %s" % str(adjacent))
	var duplicate: Dictionary = world.can_place_building(PLAYER, WALL_ID, join_spot + Vector3(0.4, 0.0, 0.0), false)
	assert_false(bool(duplicate.get("ok", true)), "a wall snapping onto the occupied tile cell is rejected")
	assert_eq(StringName(duplicate.get("reason", &"")), &"blocked")

func test_resource_node_uses_circle_against_tile_wall_edge() -> void:
	var tile: float = BuildGrid.TILE_SIZE
	var scan_offsets: Array[Vector3] = _offsets([
		Vector2.ZERO, Vector2(tile, 0.0), Vector2(-tile, 0.0), Vector2(2.0 * tile, 0.0),
		Vector2(-2.0 * tile, 0.0), Vector2(tile, tile), Vector2(-tile, tile),
		Vector2(tile, -tile), Vector2(-tile, -tile), Vector2(2.0 * tile, 2.0 * tile),
		Vector2(-2.0 * tile, 2.0 * tile),
	])
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_spot_with_probes(world, WALL_ID, scan_offsets)
	assert_true(spot.is_finite(), "open area for resource circle-vs-tile probes")
	if not spot.is_finite():
		return
	var node: ResourceNodeEntity = world._spawn_resource_node(&"wood", 200, Vector2(spot.x, spot.z))
	assert_not_null(node)
	if node == null:
		return
	var radius: float = node.get_blocking_radius()
	assert_true(radius > 0.5, "resource node has a positive blocking radius")
	var blocked_edge: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(tile, 0.0, 0.0), false
	)
	assert_false(bool(blocked_edge.get("ok", true)), "adjacent tile wall overlapping the resource node circle is blocked")
	assert_eq(StringName(blocked_edge.get("reason", &"")), &"blocked")
	var clear_edge: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(2.0 * tile, 0.0, 0.0), false
	)
	assert_true(bool(clear_edge.get("ok", false)), "wall tile past the node clearance is clear: %s" % str(clear_edge))
	var corner_blocked: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(tile, 0.0, tile), false
	)
	assert_false(bool(corner_blocked.get("ok", true)), "diagonal tile wall overlapping the node corner clearance is blocked")
	assert_eq(StringName(corner_blocked.get("reason", &"")), &"blocked")
	var corner_clear: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(2.0 * tile, 0.0, 2.0 * tile), false
	)
	assert_true(bool(corner_clear.get("ok", false)), "diagonal tile wall clear of the node is allowed: %s" % str(corner_clear))

func test_bounds_check_uses_full_and_rotated_obb_extents() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var bounds: Rect2 = world.get_bounds()
	var mid_x: float = (bounds.position.x + bounds.end.x) * 0.5
	var mid_z: float = (bounds.position.y + bounds.end.y) * 0.5
	var wall_def: BuildingDefinition = world.get_building_definition(WALL_ID)
	assert_not_null(wall_def)
	if wall_def == null:
		return
	# Far-outside raw positions snap only onto nearby tile cells and still fail bounds.
	for out_raw: Vector3 in [
		Vector3(bounds.position.x - 10.0, 0.0, mid_z),
		Vector3(bounds.end.x + 10.0, 0.0, mid_z),
		Vector3(mid_x, 0.0, bounds.position.y - 10.0),
		Vector3(mid_x, 0.0, bounds.end.y + 10.0),
	]:
		var outside: Dictionary = world.can_place_building(PLAYER, WALL_ID, out_raw, false, 0.0)
		assert_false(bool(outside.get("ok", true)), "wall outside bounds at %s rejected" % str(out_raw))
		assert_eq(StringName(outside.get("reason", &"")), &"out_of_bounds")
	# A tile center comfortably inside the left bound passes the bounds check.
	var inside_center: Vector3 = BuildGrid.snap_for_definition(
		wall_def, Vector3(bounds.position.x + 2.0, 0.0, mid_z)
	)
	var inside: Dictionary = world.can_place_building(PLAYER, WALL_ID, inside_center, false, 0.0)
	assert_true(
		StringName(inside.get("reason", &"")) != &"out_of_bounds",
		"tile wall inside bounds passes the bounds check: %s" % str(inside)
	)
	# Synthetic edge probe: 0.60 m inside the left bound fits the axis-aligned
	# 1.1 m tile wall (half 0.55 m) but not a 45-degree rotated wall whose AABB
	# half extent grows to 0.55 * sqrt(2) = 0.778 m.
	var edge_point := Vector3(bounds.position.x + 0.60, 0.0, mid_z)
	var axis_obb: Dictionary = world._definition_obb(wall_def, edge_point, 0.0)
	var rotated_obb: Dictionary = world._definition_obb(wall_def, edge_point, PI * 0.25)
	var axis_bounds: Rect2 = FootprintCollision.obb_bounds(axis_obb)
	var rotated_bounds: Rect2 = FootprintCollision.obb_bounds(rotated_obb)
	assert_almost_eq(axis_bounds.size.x, BuildGrid.TILE_SIZE, 0.001, "axis tile wall AABB width is 1.1 m")
	assert_true(rotated_bounds.size.x > BuildGrid.TILE_SIZE + 0.3, "45-degree wall AABB grows to ~1.56 m")
	assert_true(world._placement_within_bounds(axis_obb), "axis wall 0.60 m from bound fits")
	assert_false(world._placement_within_bounds(rotated_obb), "45-degree wall 0.60 m from bound exceeds bounds")
	# House bounds use its full 2.2 m footprint half extents after grid snapping.
	var house_def: BuildingDefinition = world.get_building_definition(HOUSE_ID)
	assert_not_null(house_def)
	if house_def != null:
		var raw := Vector3(bounds.position.x + 0.3, 0.0, mid_z)
		var snapped: Vector3 = BuildGrid.snap_for_definition(house_def, raw)
		var rect: Rect2 = FootprintCollision.obb_bounds(
			FootprintCollision.make_obb(Vector2(snapped.x, snapped.z), house_def.footprint, 0.0)
		)
		var expected_outside: bool = (
			rect.position.x < bounds.position.x - 0.001
			or rect.end.x > bounds.end.x + 0.001
			or rect.position.y < bounds.position.y - 0.001
			or rect.end.y > bounds.end.y + 0.001
		)
		var house_check: Dictionary = world.can_place_building(PLAYER, HOUSE_ID, raw, false)
		if expected_outside:
			assert_false(bool(house_check.get("ok", true)), "house whose full footprint crosses bound is rejected")
			assert_eq(StringName(house_check.get("reason", &"")), &"out_of_bounds")
		else:
			assert_true(
				StringName(house_check.get("reason", &"")) != &"out_of_bounds",
				"house fully inside bounds not rejected for bounds: %s" % str(house_check)
			)

func test_completed_wall_pushes_overlapping_units_out_along_obb() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_spot_with_probes(
		world, WALL_ID, _offsets([Vector2.ZERO, Vector2(4.0, 0.0), Vector2(-4.0, 0.0)])
	)
	assert_true(spot.is_finite(), "open area for push-out test")
	if not spot.is_finite():
		return
	var wall: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, spot, true, 0.0)
	assert_not_null(wall)
	if wall == null:
		return
	var trapped: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", spot)
	assert_not_null(trapped)
	if trapped == null:
		return
	# Production spawns nudge out of blockers; teleport inside to exercise push-out.
	trapped.global_position.x = spot.x
	trapped.global_position.z = spot.z
	var obb: Dictionary = world.get_building_obb(wall)
	assert_true(
		FootprintCollision.point_in_obb(
			obb, Vector2(trapped.global_position.x, trapped.global_position.z), 0.01
		),
		"worker starts inside the wall footprint"
	)
	world._push_units_out_of_completed_wall(wall)
	var after_point := Vector2(trapped.global_position.x, trapped.global_position.z)
	assert_false(
		FootprintCollision.point_in_obb(obb, after_point, world.UNIT_BODY_RADIUS - 0.02),
		"pushed worker clears the wall by its body radius"
	)
	assert_true(
		FootprintCollision.distance_to_point(obb, after_point) >= world.UNIT_BODY_RADIUS + 0.04,
		"worker is outside the OBB + body radius margin"
	)
	# A rotated wall pushes along its local face too.
	var second_spot: Vector3 = _find_spot_with_probes(
		world, WALL_ID, _offsets([Vector2(0.0, 5.0)]), PI * 0.25
	)
	assert_true(second_spot.is_finite(), "second open area for rotated push-out")
	if not second_spot.is_finite():
		return
	var rotated_wall: BuildingEntity = world._spawn_building(
		PLAYER, WALL_ID, second_spot, true, PI * 0.25
	)
	assert_not_null(rotated_wall)
	if rotated_wall == null:
		return
	var trapped_rotated: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", second_spot)
	assert_not_null(trapped_rotated)
	if trapped_rotated == null:
		return
	trapped_rotated.global_position.x = second_spot.x
	trapped_rotated.global_position.z = second_spot.z
	var rotated_obb: Dictionary = world.get_building_obb(rotated_wall)
	world._push_units_out_of_completed_wall(rotated_wall)
	var rotated_after := Vector2(trapped_rotated.global_position.x, trapped_rotated.global_position.z)
	assert_false(
		FootprintCollision.point_in_obb(rotated_obb, rotated_after, world.UNIT_BODY_RADIUS - 0.02),
		"pushed worker clears the rotated wall by its body radius"
	)
