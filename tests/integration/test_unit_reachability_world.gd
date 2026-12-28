extends "res://tests/framework/test_case.gd"
## Integration tests for server-authoritative unit reachability, grid A*
## pathfinding around blockers, destination resolution and steering fallbacks.

const PLAYER: int = 1
const ENEMY: int = 2
const HEROES_ON: Dictionary = {"heroes_enabled": true}
const NATIONS: Dictionary = {PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"}


func _create_world(options: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "ReachabilityWorld"
	add_root_node(world)
	if options.is_empty():
		world.configure(map)
	else:
		world.configure(map, NATIONS, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _place(world: SkirmishWorld, unit: SkirmishUnitEntity, pos: Vector3) -> void:
	unit.global_position = Vector3(pos.x, world._ground_height_at(pos.x, pos.z), pos.z)
	world.snap_unit_to_ground(unit)


func _find_arena(world: SkirmishWorld, half: float = 6.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + half
	while z <= bounds.end.y - half:
		var x: float = bounds.position.x + half
		while x <= bounds.end.x - half:
			if _arena_is_clear(world, x, z, half):
				return Vector3(x, world._ground_height_at(x, z), z)
			x += 1.0
		z += 1.0
	return Vector3(INF, 0.0, 0.0)


func _arena_is_clear(world: SkirmishWorld, cx: float, cz: float, half: float) -> bool:
	var dx: float = -half
	while dx <= half:
		var dz: float = -half
		while dz <= half:
			if world.is_position_blocked_for_unit(cx + dx, cz + dz, 0.45, &"land"):
				return false
			dz += 1.0
		dx += 1.0
	for pid: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(pid):
			if Vector2(building.global_position.x - cx, building.global_position.z - cz).length() < half + 4.0:
				return false
		for unit: SkirmishUnitEntity in world.get_units(pid):
			if Vector2(unit.global_position.x - cx, unit.global_position.z - cz).length() < half + 2.0:
				return false
	return true


func _spawn_node(world: SkirmishWorld, kind: StringName, x: float, z: float, variant: StringName = &"pine") -> ResourceNodeEntity:
	return world._spawn_resource_node(kind, 100, Vector2(x, z), variant)


func _spawn_wall(world: SkirmishWorld, pos: Vector3) -> BuildingEntity:
	return world._spawn_building(PLAYER, &"building.wooden_wall", pos, true)


func _advance_for(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		world.advance(minf(step, remaining))
		remaining -= step


func _advance_until_idle(world: SkirmishWorld, unit: SkirmishUnitEntity, max_seconds: float, step: float = 0.1) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds and not world.is_match_over():
		world.advance(step)
		elapsed += step
		if unit.get_task() == &"idle":
			return true
	return unit.get_task() == &"idle"


func test_map_corner_is_reachable_and_resolved_safely() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 5.0)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var militia: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not unit.is_worker():
			militia = unit
			break
	assert_not_null(militia)
	if militia == null:
		return
	_place(world, militia, arena + Vector3(-4.0, 0.0, 0.0))
	var bounds: Rect2 = world.get_bounds()
	var corner := Vector2(bounds.position.x + 1.0, bounds.position.y + 1.0)
	var resolved: Vector3 = world.resolve_reachable_destination(
		Vector2(militia.global_position.x, militia.global_position.z),
		corner, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
	)
	assert_false(
		world.is_position_blocked_for_unit(resolved.x, resolved.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
		"resolved corner is reachable"
	)
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], resolved))
	var arrived: bool = _advance_until_idle(world, militia, 30.0)
	assert_true(arrived, "unit reaches map corner area")
	assert_less_equal(_planar(militia.global_position, resolved), 0.5, "unit settles at resolved corner")
	assert_false(
		world.is_position_blocked_for_unit(
			militia.global_position.x, militia.global_position.z,
			SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		),
		"final corner position is not inside a blocker"
	)


func test_unit_routes_around_forest_barrier_and_stone_pile() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var trees: Array[ResourceNodeEntity] = []
	for offset: float in [-2.4, -1.2, 0.0, 1.2, 2.4]:
		trees.append(_spawn_node(world, &"tree", arena.x, arena.z + offset, &"pine"))
	var militia: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", arena + Vector3(-4.5, 0.0, 0.0)
	)
	assert_not_null(militia)
	if militia == null:
		return
	var destination: Vector3 = arena + Vector3(4.5, 0.0, 0.0)
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], destination))
	var min_tree_clearance: float = INF
	var arrived: bool = false
	for _step: int in range(140):
		world.advance(0.1)
		for tree: ResourceNodeEntity in trees:
			var distance: float = _planar(militia.global_position, tree.global_position)
			min_tree_clearance = minf(min_tree_clearance, distance - tree.get_blocking_radius())
		if militia.get_task() == &"idle":
			arrived = true
			break
	assert_true(arrived, "unit arrives after detouring around forest barrier")
	assert_less_equal(_planar(militia.global_position, destination), 0.6, "unit settles near destination")
	assert_greater(min_tree_clearance, 0.3, "unit body never enters a tree trunk obstacle")
	# Stone pile directly on the line: detour around it too.
	var stone: ResourceNodeEntity = _spawn_node(world, &"stone", arena.x, arena.z - 4.5, &"")
	var second: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", arena + Vector3(-4.5, 0.0, -4.5)
	)
	var second_dest: Vector3 = arena + Vector3(4.5, 0.0, -4.5)
	assert_true(world.request_move(PLAYER, [second.entity_id] as Array[int], second_dest))
	assert_true(_advance_until_idle(world, second, 12.0), "unit routes around stone pile")
	assert_less_equal(_planar(second.global_position, second_dest), 0.6, "stone detour arrives")
	assert_greater(
		_planar(second.global_position, stone.global_position),
		stone.get_blocking_radius() + 0.3, "unit remains outside stone obstacle"
	)


func test_destination_inside_obstacle_resolves_to_nearest_free_edge() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var stone: ResourceNodeEntity = _spawn_node(world, &"stone", arena.x, arena.z, &"")
	var militia: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", arena + Vector3(-4.5, 0.0, 0.0)
	)
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], arena))
	assert_true(_advance_until_idle(world, militia, 8.0), "unit settles instead of spinning")
	var distance: float = _planar(militia.global_position, stone.global_position)
	assert_false(
		world.is_position_blocked_for_unit(
			militia.global_position.x, militia.global_position.z,
			SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		),
		"resolved stop point is clear"
	)
	assert_greater(distance, stone.get_blocking_radius() + 0.30, "unit stops outside the stone footprint")
	assert_less_equal(distance, stone.get_blocking_radius() + 2.4, "stop point is the nearest free edge")
	# Wall destination resolves outside the wall footprint.
	var wall: BuildingEntity = _spawn_wall(world, arena + Vector3(0.0, 0.0, 4.0))
	militia.global_position = arena + Vector3(-4.5, militia.global_position.y, 4.0)
	world.snap_unit_to_ground(militia)
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], wall.global_position))
	assert_true(_advance_until_idle(world, militia, 8.0), "wall-center order settles")
	assert_false(
		world.is_position_blocked_by_wall(militia.global_position.x, militia.global_position.z),
		"unit never overlaps wall footprint")
	# Building-center destination resolves to its outside edge.
	var camp: BuildingEntity = null
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			camp = building
			break
	assert_not_null(camp)
	if camp != null:
		var camp_radius: float = camp.get_footprint_radius()
		militia.global_position = camp.global_position + Vector3(camp_radius + 2.2, 0.0, 0.0)
		world.snap_unit_to_ground(militia)
		assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], camp.global_position))
		assert_true(_advance_until_idle(world, militia, 8.0), "town-center order settles at edge")
		assert_false(
			world.is_position_blocked_by_wall(militia.global_position.x, militia.global_position.z),
			"unit stops outside town-center footprint")
		assert_less_equal(_planar(militia.global_position, camp.global_position), camp_radius + 2.5)
	# Water-center destination resolves to the nearest shore point.
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition)
	if definition != null and definition.water_radius > 0.0:
		var center := Vector2(definition.water_center.x, definition.water_center.y)
		var shore := Vector2.INF
		for ring: int in range(6, 18):
			for slot: int in range(24):
				var angle: float = TAU * float(slot) / 24.0
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * (float(ring) * 0.75)
				if not world.get_bounds().has_point(candidate):
					continue
				if world.is_position_blocked_for_unit(candidate.x, candidate.y, 0.38, &"land"):
					continue
				shore = candidate
				break
			if is_finite(shore.x):
				break
		assert_true(is_finite(shore.x), "found dry shore point near lake")
		if is_finite(shore.x):
			militia.global_position = Vector3(shore.x, 0.0, shore.y)
			world.snap_unit_to_ground(militia)
			assert_true(world.request_move(
				PLAYER, [militia.entity_id] as Array[int], Vector3(center.x, 0.0, center.y)
			))
			assert_true(_advance_until_idle(world, militia, 12.0), "water-center order settles on shore")
			assert_false(
				world.is_water_position(militia.global_position.x, militia.global_position.z, 0.0),
				"land unit never settles inside water")
			assert_greater(
				_planar(militia.global_position, Vector3(center.x, 0.0, center.y)),
				definition.water_radius - 0.5,
				"unit stays outside lake water")


func test_enclosed_by_walls_reports_no_path_and_waits_outside() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	# 1.1 m tile walls need a closed 12-tile ring around the 2.2 m interior;
	# four separate tiles leave diagonal gaps wider than a unit body.
	var tile: float = BuildGrid.TILE_SIZE
	for ring_pos: Vector2 in [
		Vector2(-1.5, -1.5), Vector2(-0.5, -1.5), Vector2(0.5, -1.5), Vector2(1.5, -1.5),
		Vector2(-1.5, 1.5), Vector2(-0.5, 1.5), Vector2(0.5, 1.5), Vector2(1.5, 1.5),
		Vector2(-1.5, -0.5), Vector2(-1.5, 0.5), Vector2(1.5, -0.5), Vector2(1.5, 0.5),
	]:
		_spawn_wall(world, arena + Vector3(ring_pos.x * tile, 0.0, ring_pos.y * tile))
	world._invalidate_routes()
	var militia: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", arena + Vector3(-5.5, 0.0, 0.0)
	)
	var feedback: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feedback.append([player_id, message, is_error]))
	var start_pos: Vector3 = militia.global_position
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], arena))
	assert_true(
		feedback.has([PLAYER, "No path to destination.", true]),
		"no-path feedback emitted for enclosed target"
	)
	assert_true(_advance_until_idle(world, militia, 8.0), "unit settles outside enclosure")
	assert_false(
		world.is_position_blocked_by_wall(militia.global_position.x, militia.global_position.z),
		"unit waits outside wall ring")
	assert_true(
		_planar(militia.global_position, arena) > 1.0,
		"unit cannot enter the enclosed pocket center")
	assert_true(
		_planar(militia.global_position, arena) < _planar(start_pos, arena),
		"partial route approaches the nearest reachable edge"
	)


func test_group_of_five_units_routes_around_obstacle() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var stones: Array[ResourceNodeEntity] = []
	for offset: float in [-2.0, 0.0, 2.0]:
		stones.append(_spawn_node(world, &"stone", arena.x, arena.z + offset, &""))
	var group: Array[SkirmishUnitEntity] = []
	var ids: Array[int] = []
	for index: int in range(5):
		var unit: SkirmishUnitEntity = world._spawn_unit(
			PLAYER, &"unit.militia", arena + Vector3(-5.0, 0.0, -2.0 + float(index))
		)
		group.append(unit)
		ids.append(unit.entity_id)
	var destination: Vector3 = arena + Vector3(4.5, 0.0, 0.0)
	assert_true(world.request_move(PLAYER, ids, destination))
	var all_idle: bool = false
	for _step: int in range(160):
		world.advance(0.1)
		all_idle = true
		for unit: SkirmishUnitEntity in group:
			if unit.get_task() != &"idle":
				all_idle = false
			assert_false(
				world.is_position_blocked_for_unit(
					unit.global_position.x, unit.global_position.z,
					SkirmishWorld.UNIT_BODY_RADIUS, &"land"
				),
				"group member never enters an obstacle"
			)
		if all_idle:
			break
	assert_true(all_idle, "all five group members finish their orders")
	for unit: SkirmishUnitEntity in group:
		assert_less_equal(
			_planar(unit.global_position, destination), 3.35,
			"group member arrives near destination slot (formation radius + settle tolerance)"
		)


func test_worker_gathers_tree_behind_blocking_tree() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var front: ResourceNodeEntity = _spawn_node(world, &"tree", arena.x - 1.6, arena.z, &"oak")
	var back: ResourceNodeEntity = _spawn_node(world, &"tree", arena.x + 1.0, arena.z, &"oak")
	var worker: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			worker = unit
			break
	assert_not_null(worker)
	if worker == null:
		return
	_place(world, worker, arena + Vector3(-4.5, 0.0, 0.0))
	var back_id: int = back.entity_id
	assert_true(world.request_gather(PLAYER, [worker.entity_id] as Array[int], back_id))
	var gathered: bool = false
	for _step: int in range(120):
		world.advance(0.1)
		var current: ResourceNodeEntity = world.get_resource_node_by_id(back_id)
		if worker.get_carried_amount() > 0 or current == null or current.get_remaining() < 100:
			gathered = true
			break
	assert_true(gathered, "worker walks around front tree and starts harvesting back tree")
	assert_false(
		world.is_position_blocked_for_unit(
			worker.global_position.x, worker.global_position.z,
			SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		),
		"worker never stands inside a tree obstacle"
	)


func test_attack_target_behind_obstacle_approaches_and_damages() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	for offset: float in [-2.0, 0.0, 2.0]:
		_spawn_node(world, &"stone", arena.x, arena.z + offset, &"")
	var attacker: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", arena + Vector3(-4.5, 0.0, 0.0)
	)
	var target: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", arena + Vector3(4.5, 0.0, 0.0)
	)
	var before: float = target.get_health()
	assert_true(world.request_attack(PLAYER, [attacker.entity_id] as Array[int], target.entity_id))
	var damaged: bool = false
	for _step: int in range(140):
		world.advance(0.1)
		if not target.is_alive() or target.get_health() < before - 0.01:
			damaged = true
			break
	assert_true(damaged, "attacker routes around obstacle and reaches attack range")
	assert_false(
		world.is_position_blocked_for_unit(
			attacker.global_position.x, attacker.global_position.z,
			SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		),
		"attacker never enters an obstacle"
	)


func test_hero_rts_route_and_third_person_input_respect_blockers() -> void:
	var world: SkirmishWorld = await _create_world(HEROES_ON)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "nation hero spawned")
	if hero == null:
		return
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	for offset: float in [-1.5, 0.5, 2.5]:
		_spawn_node(world, &"stone", arena.x, arena.z + offset, &"")
	_place(world, hero, arena + Vector3(-4.5, 0.0, 0.5))
	assert_true(world.request_move(PLAYER, [hero.entity_id] as Array[int], arena + Vector3(4.5, 0.0, 0.5)))
	assert_true(_advance_until_idle(world, hero, 14.0), "hero RTS move routes around obstacles")
	assert_less_equal(
		_planar(hero.global_position, arena + Vector3(4.5, 0.0, 0.5)), 0.8,
		"hero reaches RTS destination"
	)
	# Third-person input must never let the hero pass through a tree trunk.
	var tree: ResourceNodeEntity = _spawn_node(world, &"tree", arena.x, arena.z - 3.0, &"oak")
	_place(world, hero, Vector3(tree.global_position.x - 1.2, 0.0, tree.global_position.z))
	for _step: int in range(12):
		world.request_hero_move_input(
			PLAYER, hero.entity_id, Vector3.RIGHT, Vector3.ZERO, 0.05
		)
		assert_greater(
			_planar(hero.global_position, tree.global_position),
			tree.get_blocking_radius() + SkirmishWorld.UNIT_BODY_RADIUS - 0.08,
			"hero-mode input never enters the tree obstacle"
		)
	assert_true(
		hero.global_position.x < tree.global_position.x,
		"hero cannot walk through the tree toward +X"
	)


func test_ship_routes_on_water_and_land_destination_is_rejected() -> void:
	var world: SkirmishWorld = await _create_world()
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition)
	if definition == null:
		return
	assert_true(definition.water_radius > 0.0, "test valley has a lake for naval tests")
	var center := Vector2(definition.water_center.x, definition.water_center.y)
	var start2 := Vector2.INF
	var dest2 := Vector2.INF
	var radius: float = definition.water_radius
	for sign_value: float in [1.0, -1.0]:
		for fraction: float in [0.45, 0.35, 0.25, 0.15]:
			var candidate: Vector2 = center + Vector2(radius * fraction * sign_value, 0.0)
			if not world.is_naval_water_position(candidate.x, candidate.y, 0.95):
				continue
			if not is_finite(start2.x):
				start2 = candidate
			elif candidate.distance_to(start2) > 1.5:
				dest2 = candidate
				break
		if is_finite(dest2.x):
			break
	assert_true(is_finite(start2.x) and is_finite(dest2.x), "found navigable lake points")
	if not is_finite(start2.x) or not is_finite(dest2.x):
		return
	var ship: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.merchant_cog", Vector3(start2.x, 0.0, start2.y)
	)
	assert_not_null(ship, "ship spawned")
	if ship == null:
		return
	assert_true(ship.is_naval(), "spawned ship is naval")
	var destination := Vector3(dest2.x, world.get_water_level(), dest2.y)
	assert_true(world.request_move(PLAYER, [ship.entity_id] as Array[int], destination))
	assert_true(_advance_until_idle(world, ship, 10.0), "ship reaches water destination")
	assert_less_equal(
		Vector2(ship.global_position.x, ship.global_position.z).distance_to(dest2), 0.5,
		"ship settles near water destination"
	)
	assert_true(
		world.is_naval_water_position(ship.global_position.x, ship.global_position.z, 0.0),
		"ship stays on water"
	)
	var feedback: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feedback.append([player_id, message, is_error]))
	assert_false(world.request_move(PLAYER, [ship.entity_id] as Array[int], Vector3.ZERO))
	assert_true(
		feedback.has([PLAYER, "Ships can only move on water.", true]),
		"land destination rejected for ships"
	)


func test_route_planning_is_deterministic_and_huge_map_is_bounded() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 5.0)
	if is_finite(arena.x):
		var bounds: Rect2 = world.get_bounds()
		var from2 := Vector2(arena.x, arena.z)
		var to2 := Vector2(bounds.end.x - 2.0, bounds.end.y - 2.0)
		var resolved: Vector3 = world.resolve_reachable_destination(
			from2, to2, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		)
		var goal2 := Vector2(resolved.x, resolved.z)
		var route_a: Dictionary = world._find_unit_route(from2, goal2, SkirmishWorld.UNIT_BODY_RADIUS, &"land")
		var route_b: Dictionary = world._find_unit_route(from2, goal2, SkirmishWorld.UNIT_BODY_RADIUS, &"land")
		var wps_a: Array = route_a["waypoints"] as Array
		var wps_b: Array = route_b["waypoints"] as Array
		assert_eq(wps_a.size(), wps_b.size(), "same world route waypoint count")
		for index: int in range(mini(wps_a.size(), wps_b.size())):
			assert_true(
				(wps_a[index] as Vector3).is_equal_approx(wps_b[index] as Vector3),
				"identical world route waypoint %d" % index
			)
	# Pure huge-grid performance sanity (164 x 150 m playable bounds).
	var huge_bounds := Rect2(0.0, 0.0, 164.0, 150.0)
	var planner := RoutePlanner.new()
	planner.configure(0.38, &"land", func(x: float, z: float) -> bool:
		return x >= 80.0 and x <= 83.0 and z >= 0.0 and z <= 100.0
	)
	var t_grid: int = Time.get_ticks_usec()
	planner.ensure_grid(1, huge_bounds, RoutePlanner.DEFAULT_CELL_SIZE, 0.3)
	var grid_usec: int = Time.get_ticks_usec() - t_grid
	var t_route: int = Time.get_ticks_usec()
	var route: Dictionary = planner.find_path(Vector2(5.0, 5.0), Vector2(160.0, 5.0))
	var route_usec: int = Time.get_ticks_usec() - t_route
	print("ROUTE_PERF huge_grid_build_usec=%d route_usec=%d expansions=%d edges=%d" % [
		grid_usec, route_usec, planner.last_expansions, planner.last_edge_checks
	])
	assert_true(bool(route["ok"]), "huge map route found")
	assert_false(bool(route["no_path"]), "gap in wall makes huge destination reachable")
	assert_less_equal(planner.last_expansions, RoutePlanner.MAX_EXPANSIONS)
	assert_true(grid_usec < 8_000_000, "huge grid build stays bounded")
	assert_true(route_usec < 8_000_000, "huge route query stays bounded")
	var second: Dictionary = planner.find_path(Vector2(5.0, 5.0), Vector2(160.0, 5.0))
	assert_eq(
		(second["waypoints"] as Array).size(), (route["waypoints"] as Array).size(),
		"huge route remains deterministic"
	)
