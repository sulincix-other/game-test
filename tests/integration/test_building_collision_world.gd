extends "res://tests/framework/test_case.gd"
## Integration tests for the tile-grid placement and square/OBB footprint
## collision rules in SkirmishWorld: snapped building centers, wall exemptions,
## placement gap vs wall join tolerance, square-corner checks instead of circle
## approximations, resource circle-vs-rect, rotated OBB world bounds, and
## OBB-based unit push-out when a wall completes.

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
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + 2.0
	while z <= bounds.end.y - 2.0:
		var x: float = bounds.position.x + 2.0
		while x <= bounds.end.x - 2.0:
			var candidate := Vector3(x, 0.0, z + 0.37)
			var all_ok: bool = true
			for offset: Vector3 in probe_offsets:
				var probe: Vector3 = candidate + offset
				if not bool(
					world.can_place_building(PLAYER, building_id, probe, false, yaw).get("ok", false)
				):
					all_ok = false
					break
			if all_ok:
				return candidate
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
	assert_true(BuildGrid.is_exempt(wall_def), "walls are exempt from tile snapping")
	assert_true(BuildGrid.is_normalized_footprint(house_def.footprint), "house footprint is whole tiles")
	# Every buildable non-wall/gate footprint is a whole tile multiple.
	var checked: int = 0
	for raw_definition: Variant in SkirmishContentRegistry.get_building_definitions().values():
		var definition: BuildingDefinition = raw_definition as BuildingDefinition
		if definition == null or not definition.buildable or BuildGrid.is_exempt(definition):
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
	var wall_result: Dictionary = world.request_build(
		PLAYER, [worker.entity_id] as Array[int], WALL_ID, exact_raw
	)
	assert_true(bool(wall_result.get("ok", false)), "wall request accepted: %s" % str(wall_result))
	var wall: BuildingEntity = wall_result.get("building") as BuildingEntity
	assert_not_null(wall)
	if wall != null:
		assert_almost_eq(wall.global_position.x, exact_raw.x, 0.001, "wall x stays exact")
		assert_almost_eq(wall.global_position.z, exact_raw.z, 0.001, "wall z stays exact")
		assert_eq(BuildGrid.get_definition_tiles(wall_def), Vector2i.ZERO, "walls have no tile footprint")


func test_placement_gap_square_corners_and_wall_join_tolerance() -> void:
	var house_half: float = 1.1
	var wall_half: float = 1.0
	var offsets: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(house_half + wall_half + PLACEMENT_GAP - 0.05, 0.0),
		Vector2(house_half + wall_half + PLACEMENT_GAP + 0.05, 0.0),
		Vector2(house_half + wall_half + 0.25, house_half + wall_half + 0.25),
		Vector2(house_half + wall_half + PLACEMENT_GAP + 0.05, house_half + wall_half + PLACEMENT_GAP + 0.05),
		Vector2(house_half + wall_half + 0.25, 3.1),
		Vector2(-2.6, 0.0),
		Vector2(0.0, 2.6),
	]
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_spot_with_probes(world, WALL_ID, _offsets(offsets))
	assert_true(spot.is_finite(), "open area for gap/corner probes")
	if not spot.is_finite():
		return
	var house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, spot, true)
	assert_not_null(house)
	if house == null:
		return
	# Flat edge: ordinary buildings keep PLACEMENT_GAP of 0.4 m from walls.
	var too_close: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(house_half + wall_half + PLACEMENT_GAP - 0.05, 0.0, 0.0), false
	)
	assert_false(bool(too_close.get("ok", true)), "wall 0.35 m from house edge is blocked")
	assert_eq(StringName(too_close.get("reason", &"")), &"blocked")
	var just_clear: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(house_half + wall_half + PLACEMENT_GAP + 0.05, 0.0, 0.0), false
	)
	assert_true(bool(just_clear.get("ok", false)), "wall 0.45 m from house edge is clear: %s" % str(just_clear))

	# Square corner: axis gap 0.25 < 0.4 blocks even though the euclidean center
	# distance (3.32 m) is far beyond a circle-radius approximation (2.5 m).
	var corner_raw: Vector3 = spot + Vector3(house_half + wall_half + 0.25, 0.0, house_half + wall_half + 0.25)
	var corner_blocked: Dictionary = world.can_place_building(PLAYER, WALL_ID, corner_raw, false)
	assert_false(bool(corner_blocked.get("ok", true)), "diagonal placement with 0.25 m axis gap is blocked")
	assert_eq(StringName(corner_blocked.get("reason", &"")), &"blocked")
	var corner_clear: Dictionary = world.can_place_building(
		PLAYER,
		WALL_ID,
		spot + Vector3(house_half + wall_half + PLACEMENT_GAP + 0.05, 0.0, house_half + wall_half + PLACEMENT_GAP + 0.05),
		false
	)
	assert_true(bool(corner_clear.get("ok", false)), "diagonal placement past the 0.4 m square gap is clear: %s" % str(corner_clear))

	# Walls join each other with the negative tolerance (edge-to-edge allowed).
	var join_offsets: Array[Vector2] = [Vector2.ZERO, Vector2(2.0, 0.0), Vector2(1.9, 0.0), Vector2(-2.0, 0.0)]
	var join_spot: Vector3 = _find_spot_with_probes(world, WALL_ID, _offsets(join_offsets))
	assert_true(join_spot.is_finite(), "open area for wall join probes")
	if not join_spot.is_finite():
		return
	var first_wall: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, join_spot, true, 0.0)
	assert_not_null(first_wall)
	if first_wall == null:
		return
	var adjacent: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, join_spot + Vector3(2.0, 0.0, 0.0), false
	)
	assert_true(bool(adjacent.get("ok", false)), "walls join edge-to-edge at 2.0 m: %s" % str(adjacent))
	var overlapping: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, join_spot + Vector3(1.9, 0.0, 0.0), false
	)
	assert_false(bool(overlapping.get("ok", true)), "walls overlapping by 0.1 m are blocked")


func test_resource_node_uses_circle_against_rotated_rect_edge() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var assumed_radius: float = 1.4
	var near_dx: float = 1.0 + assumed_radius + PLACEMENT_GAP - 0.1
	var far_dx: float = 1.0 + assumed_radius + PLACEMENT_GAP + 0.2
	var diag_blocked_d: float = 1.0 + (assumed_radius + PLACEMENT_GAP - 0.05) / sqrt(2.0)
	var diag_clear_d: float = 1.0 + (assumed_radius + PLACEMENT_GAP + 0.15) / sqrt(2.0)
	var scan_offsets: Array[Vector3] = _offsets([
		Vector2.ZERO,
		Vector2(far_dx, 0.0), Vector2(-far_dx, 0.0), Vector2(0.0, far_dx), Vector2(0.0, -far_dx),
		Vector2(diag_clear_d, diag_clear_d), Vector2(-diag_clear_d, diag_clear_d),
		Vector2(diag_clear_d, -diag_clear_d), Vector2(-diag_clear_d, -diag_clear_d),
		Vector2(3.2, 3.2), Vector2(-3.2, 3.2),
	])
	var spot: Vector3 = _find_spot_with_probes(world, WALL_ID, scan_offsets)
	assert_true(spot.is_finite(), "open area for resource circle-vs-rect probes")
	if not spot.is_finite():
		return
	var node: ResourceNodeEntity = world._spawn_resource_node(&"wood", 200, Vector2(spot.x, spot.z))
	assert_not_null(node)
	if node == null:
		return
	var radius: float = node.get_blocking_radius()
	assert_true(radius > 0.5, "resource node has a positive blocking radius")
	var blocked_dx: float = 1.0 + radius + PLACEMENT_GAP - 0.1
	var clear_dx: float = 1.0 + radius + PLACEMENT_GAP + 0.2
	var blocked_edge: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(blocked_dx, 0.0, 0.0), false
	)
	assert_false(bool(blocked_edge.get("ok", true)), "wall within 0.4 m of resource node edge is blocked")
	assert_eq(StringName(blocked_edge.get("reason", &"")), &"blocked")
	var clear_edge: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(clear_dx, 0.0, 0.0), false
	)
	assert_true(bool(clear_edge.get("ok", false)), "wall past 0.4 m clearance from node edge is clear: %s" % str(clear_edge))
	# Diagonal near the square corner: rect-edge distance is inside the circle
	# grown by the gap, while the center distance is far outside the old
	# center-to-center circle approximation.
	var diag_blocked: float = 1.0 + (radius + PLACEMENT_GAP - 0.05) / sqrt(2.0)
	var diag_clear: float = 1.0 + (radius + PLACEMENT_GAP + 0.15) / sqrt(2.0)
	var corner_blocked: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(diag_blocked, 0.0, diag_blocked), false
	)
	assert_false(bool(corner_blocked.get("ok", true)), "circle overlapping the rect corner is blocked")
	assert_eq(StringName(corner_blocked.get("reason", &"")), &"blocked")
	var corner_clear: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, spot + Vector3(diag_clear, 0.0, diag_clear), false
	)
	assert_true(bool(corner_clear.get("ok", false)), "circle clear of the rect corner is allowed: %s" % str(corner_clear))


func test_bounds_check_uses_full_and_rotated_obb_extents() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var bounds: Rect2 = world.get_bounds()
	var mid_x: float = (bounds.position.x + bounds.end.x) * 0.5
	var mid_z: float = (bounds.position.y + bounds.end.y) * 0.5
	# Axis-aligned wall half extent is 1.0 on both axes.
	var left_out: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, Vector3(bounds.position.x + 0.5, 0.0, mid_z), false, 0.0
	)
	assert_false(bool(left_out.get("ok", true)), "wall 0.5 m from left bound does not fit")
	assert_eq(StringName(left_out.get("reason", &"")), &"out_of_bounds", "full 1.0 m half extent reported as out_of_bounds")
	var right_out: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, Vector3(bounds.end.x - 0.5, 0.0, mid_z), false, 0.0
	)
	assert_eq(StringName(right_out.get("reason", &"")), &"out_of_bounds", "right bound checked too")
	var top_out: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, Vector3(mid_x, 0.0, bounds.position.y + 0.5), false, 0.0
	)
	assert_eq(StringName(top_out.get("reason", &"")), &"out_of_bounds", "top bound checked too")
	var bottom_out: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, Vector3(mid_x, 0.0, bounds.end.y - 0.5), false, 0.0
	)
	assert_eq(StringName(bottom_out.get("reason", &"")), &"out_of_bounds", "bottom bound checked too")
	var left_inside: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, Vector3(bounds.position.x + 1.15, 0.0, mid_z), false, 0.0
	)
	assert_true(
		StringName(left_inside.get("reason", &"")) != &"out_of_bounds",
		"axis-aligned wall 1.15 m inside the bound passes the bounds check: %s" % str(left_inside)
	)
	# Rotated 45 degrees the wall's AABB half extent grows to 1.414 m, so a
	# center 1.2 m inside the edge no longer fits even though yaw 0 does.
	var rotated_out: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, Vector3(bounds.position.x + 1.2, 0.0, mid_z), false, PI * 0.25
	)
	assert_false(bool(rotated_out.get("ok", true)), "45-degree wall 1.2 m from bound exceeds bounds")
	assert_eq(StringName(rotated_out.get("reason", &"")), &"out_of_bounds", "rotated OBB bounds checked")
	var rotated_inside: Dictionary = world.can_place_building(
		PLAYER, WALL_ID, Vector3(bounds.position.x + 1.5, 0.0, mid_z), false, PI * 0.25
	)
	assert_true(
		StringName(rotated_inside.get("reason", &"")) != &"out_of_bounds",
		"45-degree wall 1.5 m inside the bound passes the bounds check: %s" % str(rotated_inside)
	)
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
