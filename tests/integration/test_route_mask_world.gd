extends "res://tests/framework/test_case.gd"
## Integration tests for the precomputed world route mask: exact parity with the
## authoritative blocker predicate, water/mountain/wall/tree detours, dynamic
## blocker invalidation, bounded unreachable pockets and playable bounds.

const PLAYER: int = 1
const BODY: float = SkirmishWorld.UNIT_BODY_RADIUS


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "RouteMaskWorld"
	add_root_node(world)
	world.configure(map, {}, {"fog_of_war_enabled": true, "auto_attack_enabled": true})
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _find_arena(world: SkirmishWorld, half: float = 7.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + half
	while z <= bounds.end.y - half:
		var x: float = bounds.position.x + half
		while x <= bounds.end.x - half:
			if _arena_clear(world, x, z, half):
				return Vector3(x, world._ground_height_at(x, z), z)
			x += 1.0
		z += 1.0
	return Vector3(INF, 0.0, 0.0)


func _arena_clear(world: SkirmishWorld, cx: float, cz: float, half: float) -> bool:
	var dx: float = -half
	while dx <= half:
		var dz: float = -half
		while dz <= half:
			if world.is_position_blocked_for_unit(cx + dx, cz + dz, 0.45, &"land"):
				return false
			dz += 1.0
		dx += 1.0
	for pid: int in [1, 2]:
		for building: BuildingEntity in world.get_buildings(pid):
			if Vector2(building.global_position.x - cx, building.global_position.z - cz).length() < half + 4.0:
				return false
		for unit: SkirmishUnitEntity in world.get_units(pid):
			if Vector2(unit.global_position.x - cx, unit.global_position.z - cz).length() < half + 2.0:
				return false
	return true


func _assert_route_clear(world: SkirmishWorld, from: Vector2, waypoints: Array) -> void:
	var previous: Vector2 = from
	for raw_point: Variant in waypoints:
		var point: Vector3 = raw_point as Vector3
		var next := Vector2(point.x, point.z)
		var steps: int = maxi(1, ceili(previous.distance_to(next) / 0.1))
		for step: int in range(steps + 1):
			var sample: Vector2 = previous.lerp(next, float(step) / float(steps))
			assert_false(
				world.is_position_blocked_for_unit(sample.x, sample.y, BODY, &"land"),
				"route sample clear of water/mountains/walls/trees/buildings"
			)
		previous = next


func test_world_route_mask_matches_blocker_predicate() -> void:
	var world: SkirmishWorld = await _create_world()
	var planner: RoutePlanner = world._get_route_planner(BODY, &"land")
	var cols: int = planner.get_cols()
	var rows: int = planner.get_rows()
	var safe: Rect2 = world.get_bounds().grow(-SkirmishWorld.MOVE_BOUNDS_INSET)
	assert_true(cols * rows >= 200000, "2p grid covers the full 211k-cell parity contract")
	var mismatches: int = 0
	for index: int in range(cols * rows):
		var row: int = index / cols
		var col: int = index % cols
		var cell := Vector2i(col, row)
		var center: Vector2 = planner.cell_to_world(cell)
		var expected: bool = safe.has_point(center) and not world.is_position_blocked_for_unit(
			center.x, center.y, BODY, &"land"
		)
		if planner.is_cell_passable(cell) != expected:
			mismatches += 1
	assert_eq(mismatches, 0, "precomputed cell mask matches world blocker predicate")
	var point_mismatches: int = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 99117
	var bounds: Rect2 = world.get_bounds()
	for _i: int in range(400):
		var point := Vector2(
			rng.randf_range(bounds.position.x + 1.0, bounds.end.x - 1.0),
			rng.randf_range(bounds.position.y + 1.0, bounds.end.y - 1.0)
		)
		var fast_clear: bool = planner.is_clear_at(point)
		var exact_clear: bool = not world.is_position_blocked_for_unit(point.x, point.y, BODY, &"land")
		if fast_clear != exact_clear:
			point_mismatches += 1
	for node: ResourceNodeEntity in world.get_resource_nodes():
		for angle_index: int in range(8):
			var angle: float = TAU * float(angle_index) / 8.0
			var probe := Vector2(
				node.global_position.x + cos(angle) * 0.9,
				node.global_position.z + sin(angle) * 0.9
			)
			if planner.is_clear_at(probe) != not world.is_position_blocked_for_unit(
				probe.x, probe.y, BODY, &"land"
			):
				point_mismatches += 1
	assert_eq(point_mismatches, 0, "fast point query matches exact world blocker predicate")
	world.queue_free()


func test_real_map_route_avoids_water_mountains_and_natural_obstacles() -> void:
	var world: SkirmishWorld = await _create_world()
	var map: TestValleyMap = world.get("_map") as TestValleyMap
	assert_not_null(map)
	if map == null:
		world.queue_free()
		return
	var start: Vector3 = map.get_spawn_position()
	var goal: Vector3 = map.get_opposing_spawn_position()
	var resolved_from: Vector3 = world.resolve_reachable_destination(
		Vector2(start.x, start.z), Vector2(start.x, start.z), BODY, &"land"
	)
	var resolved_goal: Vector3 = world.resolve_reachable_destination(
		Vector2(goal.x, goal.z), Vector2(goal.x, goal.z), BODY, &"land"
	)
	var from2 := Vector2(resolved_from.x, resolved_from.z)
	var to2 := Vector2(resolved_goal.x, resolved_goal.z)
	var route: Array[Vector3] = world.plan_land_route(from2, to2)
	assert_greater(float(route.size()), 0.0, "cross-map route detours around authored terrain blockers")
	_assert_route_clear(world, from2, route as Array)
	if route.is_empty():
		world.queue_free()
		return
	var planner: RoutePlanner = world._get_route_planner(BODY, &"land")
	var resolved: Dictionary = world._find_unit_route(from2, to2, BODY, &"land")
	assert_true(bool(resolved.get("ok", false)), "cross-map route resolves")
	assert_false(bool(resolved.get("no_path", true)), "cross-map route reaches destination")
	assert_less_equal(float(planner.last_expansions), float(RoutePlanner.MAX_EXPANSIONS), "expansions bounded")
	world.queue_free()


func test_dynamic_blockers_invalidate_and_unreachable_pocket_stays_bounded() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 7.0)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		world.queue_free()
		return
	var from2 := Vector2(arena.x - 5.0, arena.z)
	var to2 := Vector2(arena.x + 5.0, arena.z)
	var stone: ResourceNodeEntity = world._spawn_resource_node(&"stone", 100, Vector2(arena.x, arena.z), &"")
	assert_not_null(stone)
	world._invalidate_routes()
	var blocked_route: Array[Vector3] = world.plan_land_route(from2, to2)
	assert_greater(float(blocked_route.size()), 0.0, "natural obstacle forces a detour route")
	_assert_route_clear(world, from2, blocked_route as Array)
	assert_true(
		world.is_position_blocked_for_unit(arena.x, arena.z, BODY, &"land"),
		"stone blocks its own footprint"
	)
	world.handle_resource_node_depleted(stone, 0)
	world._invalidate_routes()
	var clear_route: Array[Vector3] = world.plan_land_route(from2, to2)
	assert_eq(clear_route.size(), 0, "removed stone restores straight clear route")
	# Constructed wall between start and destination must also be routed around.
	var wall: BuildingEntity = world._spawn_building(
		PLAYER, &"building.wooden_wall", Vector3(arena.x, 0.0, arena.z), true
	)
	assert_not_null(wall)
	world._invalidate_routes()
	var wall_route: Array[Vector3] = world.plan_land_route(from2, to2)
	assert_greater(float(wall_route.size()), 0.0, "constructed wall forces a detour route")
	_assert_route_clear(world, from2, wall_route as Array)
	world._ensure_building_blocker_caches()
	var wall_planner: RoutePlanner = world._get_route_planner(BODY, &"land")
	var wall_probe := Vector2(wall.global_position.x, wall.global_position.z)
	assert_false(wall_planner.is_clear_at(wall_probe), "wall point blocked in fast route query")
	# Ring of 8 touching 1x1 walls around a 1-tile pocket: route must reject fast.
	var pocket_center := Vector2(arena.x, arena.z + 4.0)
	for dz: int in range(-2, 3):
		for dx: int in range(-2, 3):
			if maxi(absi(dx), absi(dz)) != 2:
				continue
			var wall_pos := Vector3(
				pocket_center.x + float(dx) * 1.1, 0.0, pocket_center.y + float(dz) * 1.1
			)
			world._spawn_building(PLAYER, &"building.wooden_wall", wall_pos, true)
	world._invalidate_routes()
	var planner: RoutePlanner = world._get_route_planner(BODY, &"land")
	assert_true(planner.is_cell_passable(planner.world_to_cell(pocket_center)), "pocket centre cell is free")
	var pocket_route: Dictionary = world._find_unit_route(
		Vector2(arena.x - 4.0, arena.z + 4.0), pocket_center, BODY, &"land"
	)
	assert_true(bool(pocket_route.get("ok", false)), "pocket request returns a partial route")
	assert_true(bool(pocket_route.get("no_path", false)), "enclosed pocket reports no_path")
	assert_less_equal(
		float(planner.last_expansions), float(RoutePlanner.UNREACHABLE_PARTIAL_EXPANSIONS),
		"unreachable pocket expansion bounded"
	)
	var bounds: Rect2 = world.get_bounds()
	var outside := Vector2(bounds.end.x + 40.0, bounds.end.y + 40.0)
	assert_false(planner.is_position_passable(outside), "outside-bounds point rejected")
	var resolved: Vector3 = world.resolve_reachable_destination(
		from2, outside, BODY, &"land"
	)
	assert_true(bounds.grow(-SkirmishWorld.MOVE_BOUNDS_INSET + 0.01).has_point(Vector2(resolved.x, resolved.z)), "resolved destination clamped inside bounds")
	assert_false(world.is_position_blocked_for_unit(resolved.x, resolved.z, BODY, &"land"), "resolved destination is clear")
	world.queue_free()
