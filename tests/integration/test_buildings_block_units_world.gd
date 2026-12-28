extends "res://tests/framework/test_case.gd"
## Integration tests for solid land-building footprints: completed Town
## Centers/houses/barracks block land units on faces/corners/diagonals, A*
## routes around building clusters, destinations inside footprints clamp to the
## nearest free edge, formations arrive outside, hero RTS/third-person input
## cannot enter, melee attackers stop at the footprint edge, workers
## build/deliver from outside, trained units spawn outside, per-tick push-out
## is deterministic and jitter-free, gates/destroyed buildings behave, and
## livestock/ships/Docks keep their domain rules.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const NATIONS: Dictionary = {PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"}
const HEROES_ON: Dictionary = {"heroes_enabled": true}
const HOUSE_ID: StringName = &"building.house"
const BARRACKS_ID: StringName = &"building.barracks"
const TC_ID: StringName = &"building.town_center"
const WALL_ID: StringName = &"building.wooden_wall"
const GATE_ID: StringName = &"building.wooden_gate"
const BODY: float = SkirmishWorld.UNIT_BODY_RADIUS


func _create_world(options: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "BuildingsBlockUnitsWorld"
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


func _stock(world: SkirmishWorld) -> void:
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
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


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0001 and not world.is_match_over():
		world.advance(minf(STEP, remaining))
		remaining -= STEP


func _obs(world: SkirmishWorld, building: BuildingEntity) -> Dictionary:
	return world.get_building_obb(building)


func _body_in_building(world: SkirmishWorld, building: BuildingEntity, pos: Vector3, margin: float = BODY - 0.03) -> bool:
	return FootprintCollision.circle_overlap(
		_obs(world, building), Vector2(pos.x, pos.z), margin
	)


func _arena_is_clear(world: SkirmishWorld, cx: float, cz: float, half: float) -> bool:
	var dx: float = -half
	while dx <= half:
		var dz: float = -half
		while dz <= half:
			if world.is_position_blocked_for_unit(cx + dx, cz + dz, 0.5, &"land"):
				return false
			dz += 1.0
		dx += 1.0
	for player_id: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(player_id):
			if _planar(building.global_position, Vector3(cx, 0.0, cz)) < half + 6.0:
				return false
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if unit.is_alive() and _planar(unit.global_position, Vector3(cx, 0.0, cz)) < half + 2.0:
				return false
		for node: ResourceNodeEntity in world.get_resource_nodes():
			if node.is_alive() and _planar(node.global_position, Vector3(cx, 0.0, cz)) < half + 2.0:
				return false
	return true


func _find_arena(world: SkirmishWorld, half: float = 8.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + half + 1.5
	while z <= bounds.end.y - half - 1.0:
		var x: float = bounds.position.x + half + 1.5
		while x <= bounds.end.x - half - 1.0:
			if _arena_is_clear(world, x, z, half):
				return Vector3(x, world._ground_height_at(x, z), z)
			x += 1.0
		z += 1.0
	return Vector3(INF, 0.0, 0.0)


func _advance_until_idle(world: SkirmishWorld, unit: SkirmishUnitEntity, max_seconds: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds and not world.is_match_over():
		world.advance(STEP)
		elapsed += STEP
		if unit.get_task() == &"idle":
			return true
	return unit.get_task() == &"idle"


func _place(world: SkirmishWorld, unit: SkirmishUnitEntity, pos: Vector3) -> void:
	unit.global_position = Vector3(pos.x, world._ground_height_at(pos.x, pos.z), pos.z)
	world.snap_unit_to_ground(unit)


func _ids(unit: SkirmishUnitEntity) -> Array[int]:
	return [unit.entity_id] as Array[int]


func _assert_outside_buildings(world: SkirmishWorld, unit: SkirmishUnitEntity, label: String) -> void:
	var pos: Vector3 = unit.global_position
	assert_true(is_finite(pos.x) and is_finite(pos.z), "%s position finite" % label)
	for player_id: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(player_id):
			if not world._building_blocks_land_units(building):
				continue
			assert_false(
				_body_in_building(world, building, pos, BODY - 0.03),
				"%s body never enters %s footprint (%.2f,%.2f)" % [
					label, String(building.definition.building_id), pos.x, pos.z
				]
			)


func test_completed_buildings_block_faces_corners_and_diagonals() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 9.0)
	assert_true(is_finite(arena.x), "open arena found")
	if not is_finite(arena.x):
		return
	var house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, arena + Vector3(-4.0, 0.0, 0.0), true)
	var barracks: BuildingEntity = world._spawn_building(PLAYER, BARRACKS_ID, arena, true)
	var tc: BuildingEntity = world._spawn_building(PLAYER, TC_ID, arena + Vector3(5.5, 0.0, 0.0), true)
	assert_not_null(house)
	assert_not_null(barracks)
	assert_not_null(tc)
	if house == null or barracks == null or tc == null:
		return
	for building: BuildingEntity in [house, barracks, tc]:
		var center: Vector2 = Vector2(building.global_position.x, building.global_position.z)
		var half: Vector2 = building.get_footprint_half_extents()
		var name: String = String(building.definition.building_id)
		var obb: Dictionary = _obs(world, building)
		assert_true(world.is_position_blocked_by_building(center.x, center.y, BODY), "%s centre blocks a body" % name)
		assert_true(world.is_position_blocked_for_unit(center.x, center.y, BODY, &"land"), "%s centre blocks land units" % name)
		# Face probes: just inside the edge + body radius blocks; just outside clears.
		for axis_dir: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var half_extent: float = half.x if absf(axis_dir.x) > 0.5 else half.y
			var inside_point: Vector2 = center + axis_dir * (half_extent + BODY - 0.12)
			var outside_point: Vector2 = center + axis_dir * (half_extent + BODY + 0.12)
			assert_true(world.is_position_blocked_for_unit(inside_point.x, inside_point.y, BODY, &"land"), "%s %s face blocks touching body" % [name, str(axis_dir)])
			assert_false(world.is_position_blocked_for_unit(outside_point.x, outside_point.y, BODY, &"land"), "%s %s face clears outside body" % [name, str(axis_dir)])
			assert_true(FootprintCollision.circle_overlap(obb, center + axis_dir * (half_extent - 0.05), 0.01), "%s OBB contains face interior" % name)
		# Diagonal corner probes: square corners, not circle approximations.
		var corner_dir: Vector2 = Vector2(1, 1).normalized()
		var corner_block: Vector2 = center + corner_dir * ((half.x + BODY / sqrt(2.0) - 0.06) * sqrt(2.0))
		var corner_clear: Vector2 = center + corner_dir * ((half.x + BODY / sqrt(2.0) + 0.15) * sqrt(2.0))
		assert_true(world.is_position_blocked_for_unit(corner_block.x, corner_block.y, BODY, &"land"), "%s diagonal corner blocks" % name)
		assert_false(world.is_position_blocked_for_unit(corner_clear.x, corner_clear.y, BODY, &"land"), "%s diagonal corner clears outside" % name)
	# Raw steering into a house center from a diagonal never enters the OBB.
	var house_obb: Dictionary = _obs(world, house)
	var house_center: Vector3 = house.global_position
	var probe: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", house_center + Vector3(2.4, 0.0, 2.4))
	assert_not_null(probe)
	if probe == null:
		return
	for _step: int in range(80):
		probe.advance_towards(house_center, 0.0, 0.05)
		assert_false(
			FootprintCollision.circle_overlap(house_obb, Vector2(probe.global_position.x, probe.global_position.z), BODY - 0.03),
			"steering diagonally into the house never squeezes inside"
		)
	assert_greater(
		FootprintCollision.distance_to_point(house_obb, Vector2(probe.global_position.x, probe.global_position.z)),
		BODY - 0.08,
		"probe stops outside the house OBB edge"
	)
	# A body spawned inside a completed building is pushed out on the next tick.
	var victim: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", arena + Vector3(5.5, 0.0, 0.0))
	assert_not_null(victim)
	if victim == null:
		return
	# Production spawns nudge out of blockers; teleport inside to exercise push-out.
	victim.global_position.x = tc.global_position.x
	victim.global_position.z = tc.global_position.z
	assert_true(FootprintCollision.point_in_obb(_obs(world, tc), Vector2(victim.global_position.x, victim.global_position.z), 0.0), "victim starts inside TC footprint")
	world.advance(STEP)
	_assert_outside_buildings(world, victim, "pushed worker")
	var pushed_pos: Vector3 = victim.global_position
	for _step: int in range(10):
		world.advance(STEP)
		_assert_outside_buildings(world, victim, "settled worker")
	assert_less_equal(pushed_pos.distance_to(victim.global_position), 0.05, "push-out has no jitter")


func test_route_around_building_cluster_clamps_destinations_and_group_formation() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 9.0)
	assert_true(is_finite(arena.x), "open arena found")
	if not is_finite(arena.x):
		return
	# Three touching houses form a 2.2 x 6.6 m wall across the straight line.
	var houses: Array[BuildingEntity] = []
	for offset_z: float in [-2.2, 0.0, 2.2]:
		var h: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, arena + Vector3(0.0, 0.0, offset_z), true)
		assert_not_null(h, "cluster house spawned")
		houses.append(h)
	var from_pos: Vector3 = arena + Vector3(-6.0, 0.0, 0.0)
	var to_pos: Vector3 = arena + Vector3(6.0, 0.0, 0.0)
	var route: Array[Vector3] = world.plan_land_route(Vector2(from_pos.x, from_pos.z), Vector2(to_pos.x, to_pos.z))
	assert_true(not route.is_empty(), "A* route detours around the building row")
	for waypoint: Vector3 in route:
		assert_false(
			world.is_position_blocked_for_unit(waypoint.x, waypoint.z, BODY, &"land"),
			"route waypoint stays outside every building footprint"
		)
	var walker: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", from_pos)
	assert_not_null(walker)
	if walker == null:
		return
	assert_true(world.request_move(PLAYER, _ids(walker), to_pos))
	var arrived: bool = _advance_until_idle(world, walker, 16.0)
	assert_true(arrived, "unit reaches destination behind the building cluster")
	assert_less_equal(_planar(walker.global_position, to_pos), 0.7, "unit settles near the far-side destination")
	_assert_outside_buildings(world, walker, "cluster walker")
	# Destination inside a building clamps to the nearest free edge.
	var target_house: BuildingEntity = houses[1]
	_place(world, walker, arena + Vector3(-5.0, 0.0, 7.5))
	assert_true(world.request_move(PLAYER, _ids(walker), target_house.global_position))
	assert_true(_advance_until_idle(world, walker, 10.0), "building-center order settles at edge")
	_assert_outside_buildings(world, walker, "clamped walker")
	assert_less_equal(
		_planar(walker.global_position, target_house.global_position), 3.6,
		"clamped destination is the nearest reachable edge, not across the map"
	)
	# Group move: five units route around the row and all settle outside.
	var group: Array[SkirmishUnitEntity] = []
	var group_ids: Array[int] = []
	for index: int in range(5):
		var member: SkirmishUnitEntity = world._spawn_unit(
			PLAYER, &"unit.militia", arena + Vector3(-7.0, 0.0, -2.0 + float(index))
		)
		group.append(member)
		group_ids.append(member.entity_id)
	assert_true(world.request_move(PLAYER, group_ids, arena + Vector3(7.0, 0.0, 0.0)))
	var all_idle: bool = false
	for _step: int in range(200):
		world.advance(STEP)
		all_idle = true
		for member: SkirmishUnitEntity in group:
			if member.get_task() != &"idle":
				all_idle = false
			_assert_outside_buildings(world, member, "group member")
		if all_idle:
			break
	assert_true(all_idle, "every group member settles after detouring around buildings")
	for member: SkirmishUnitEntity in group:
		assert_less_equal(
			_planar(member.global_position, arena + Vector3(7.0, 0.0, 0.0)), 3.35,
			"group member arrives near the group destination slot (formation radius + settle tolerance)"
		)
	# AI-owned units use the same request_move pathing and also route around.
	var enemy_walker: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", arena + Vector3(6.0, 0.0, 5.0))
	assert_true(world.request_move(ENEMY, _ids(enemy_walker), arena + Vector3(-6.0, 0.0, -5.0)))
	assert_true(_advance_until_idle(world, enemy_walker, 18.0), "enemy unit routes around buildings")
	_assert_outside_buildings(world, enemy_walker, "enemy walker")


func test_hero_rts_and_third_person_input_cannot_enter_building() -> void:
	var world: SkirmishWorld = await _create_world(HEROES_ON)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "hero spawned")
	if hero == null:
		return
	var arena: Vector3 = _find_arena(world, 8.0)
	assert_true(is_finite(arena.x), "open arena found")
	if not is_finite(arena.x):
		return
	var house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, arena, true)
	assert_not_null(house)
	if house == null:
		return
	var obb: Dictionary = _obs(world, house)
	# RTS move ordered into the house center: hero clamps/stops outside.
	_place(world, hero, arena + Vector3(-4.0, 0.0, 0.0))
	assert_true(world.request_move(PLAYER, _ids(hero), house.global_position))
	for _step: int in range(80):
		world.advance(STEP)
		assert_false(
			FootprintCollision.circle_overlap(obb, Vector2(hero.global_position.x, hero.global_position.z), BODY - 0.03),
			"hero RTS move never enters the house footprint"
		)
		if hero.get_task() == &"idle":
			break
	assert_less_equal(
		FootprintCollision.distance_to_point(obb, Vector2(hero.global_position.x, hero.global_position.z)),
		3.0, "hero settles at the house edge"
	)
	# Third-person WASD input cannot walk through the house wall.
	_place(world, hero, arena + Vector3(-1.1 - BODY - 0.8, 0.0, 0.0))
	for _step: int in range(30):
		world.request_hero_move_input(PLAYER, hero.entity_id, Vector3.RIGHT, Vector3.ZERO, 0.05)
		assert_false(
			FootprintCollision.circle_overlap(obb, Vector2(hero.global_position.x, hero.global_position.z), BODY - 0.04),
			"hero-mode input never pushes inside the house wall"
		)
	assert_less_equal(
		hero.global_position.x, house.global_position.x - 1.1 - BODY + 0.12,
		"hero remains on the near side of the wall"
	)
	# Even if scripted inside, the next hero input pushes the hero out cleanly.
	hero.global_position = Vector3(house.global_position.x, hero.global_position.y, house.global_position.z)
	world.request_hero_move_input(PLAYER, hero.entity_id, Vector3.LEFT, Vector3.ZERO, 0.05)
	_assert_outside_buildings(world, hero, "hero pushed out")


func test_melee_attack_building_stops_at_edge_not_inside() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 8.0)
	assert_true(is_finite(arena.x), "open arena found")
	if not is_finite(arena.x):
		return
	var house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, arena, true)
	assert_not_null(house)
	if house == null:
		return
	# Enemy building to attack from outside.
	var enemy_house: BuildingEntity = world._spawn_building(ENEMY, HOUSE_ID, arena + Vector3(4.0, 0.0, 0.0), true)
	assert_not_null(enemy_house)
	var attacker: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", arena + Vector3(1.5, 0.0, 0.0))
	# Move attacker to the left side of the enemy house first.
	_place(world, attacker, enemy_house.global_position + Vector3(-4.0, 0.0, 0.0))
	var obb: Dictionary = _obs(world, enemy_house)
	var health_before: float = enemy_house.get_health()
	assert_true(world.request_attack(PLAYER, _ids(attacker), enemy_house.entity_id), "attack order accepted")
	var approached_inside: bool = false
	for _step: int in range(120):
		world.advance(STEP)
		if FootprintCollision.circle_overlap(obb, Vector2(attacker.global_position.x, attacker.global_position.z), BODY - 0.03):
			approached_inside = true
		if enemy_house.get_health() < health_before:
			break
	assert_false(approached_inside, "melee attacker never steps inside the target footprint")
	assert_true(
		enemy_house.get_health() < health_before - 0.01,
		"melee attacker damages the building from the footprint edge"
	)
	assert_greater(
		FootprintCollision.distance_to_point(obb, Vector2(attacker.global_position.x, attacker.global_position.z)),
		BODY - 0.08,
		"melee attacker body stays outside the target OBB"
	)
	# Same from a diagonal corner approach.
	var second: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", enemy_house.global_position + Vector3(3.5, 0.0, 3.5))
	assert_true(world.request_attack(PLAYER, _ids(second), enemy_house.entity_id), "diagonal attack order accepted")
	var before2: float = enemy_house.get_health()
	for _step: int in range(120):
		world.advance(STEP)
		assert_false(
			FootprintCollision.circle_overlap(obb, Vector2(second.global_position.x, second.global_position.z), BODY - 0.03),
			"diagonal attacker never steps inside the target footprint"
		)
		if enemy_house.get_health() < before2:
			break
	assert_true(enemy_house.get_health() < before2 - 0.01, "diagonal attacker also damages from the corner edge")


func test_worker_builds_and_delivers_outside_and_trained_unit_spawns_outside() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var arena: Vector3 = _find_arena(world, 9.0)
	assert_true(is_finite(arena.x), "open arena found")
	if not is_finite(arena.x):
		return
	# Worker builds a house while standing outside its footprint.
	var site_raw: Vector3 = arena + Vector3(0.0, 0.0, 0.0)
	var worker: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", arena + Vector3(-5.0, 0.0, -2.0))
	assert_not_null(worker)
	if worker == null:
		return
	var result: Dictionary = world.request_build(PLAYER, _ids(worker), HOUSE_ID, site_raw)
	assert_true(bool(result.get("ok", false)), "house build accepted: %s" % str(result))
	var house: BuildingEntity = result.get("building") as BuildingEntity
	assert_not_null(house)
	if house == null:
		return
	# Under-construction sites are walkable until completion (documented policy).
	assert_false(world.is_position_blocked_by_building(house.global_position.x, house.global_position.z, BODY), "unfinished house site does not block yet")
	var house_obb: Dictionary = _obs(world, house)
	var inside_site_center: bool = false
	var completed: bool = false
	for _step: int in range(900):
		world.advance(STEP)
		if FootprintCollision.point_in_obb(house_obb, Vector2(worker.global_position.x, worker.global_position.z), 0.0):
			inside_site_center = true
		if house.is_constructed():
			completed = true
			break
	assert_true(completed, "worker completes the house")
	assert_false(inside_site_center, "builder never stands inside the house footprint while building")
	assert_true(world.is_position_blocked_by_building(house.global_position.x, house.global_position.z, BODY), "completed house starts blocking")
	_assert_outside_buildings(world, worker, "post-build worker")
	# Worker gathers wood beside the Town Center and delivers from outside its footprint.
	var tc: BuildingEntity = null
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			tc = building
			break
	assert_not_null(tc, "town center exists")
	if tc == null:
		return
	var tc_obb: Dictionary = _obs(world, tc)
	var tc_half: float = tc.get_footprint_radius()
	var gather_spot := Vector3.INF
	for step: int in range(24):
		var angle: float = TAU * float(step) / 24.0
		var candidate: Vector3 = tc.global_position + Vector3(cos(angle), 0.0, sin(angle)) * (tc_half + 4.2)
		if not world.is_position_blocked_for_unit(candidate.x, candidate.z, 0.6, &"land"):
			if world._is_resource_position_dry(candidate.x, candidate.z):
				gather_spot = candidate
				break
	assert_true(is_finite(gather_spot.x), "gather spot near Town Center found")
	if not is_finite(gather_spot.x):
		return
	var wood_node: ResourceNodeEntity = world._spawn_resource_node(&"wood", 200, Vector2(gather_spot.x, gather_spot.z))
	var gatherer: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", gather_spot + Vector3(1.1, 0.0, 0.0))
	var wood_before: int = world.get_player_resources(PLAYER).get("wood", 0)
	assert_true(world.request_gather(PLAYER, _ids(gatherer), wood_node.entity_id), "gather order accepted")
	var delivered: bool = false
	var inside_tc: bool = false
	for _step: int in range(600):
		world.advance(STEP)
		if FootprintCollision.point_in_obb(tc_obb, Vector2(gatherer.global_position.x, gatherer.global_position.z), 0.0):
			inside_tc = true
		if int(world.get_player_resources(PLAYER).get("wood", 0)) > wood_before:
			delivered = true
			break
	assert_true(delivered, "worker delivers wood to the Town Center")
	assert_false(inside_tc, "worker never steps inside the Town Center footprint while delivering")
	assert_false(
		FootprintCollision.circle_overlap(tc_obb, Vector2(gatherer.global_position.x, gatherer.global_position.z), BODY - 0.03),
		"worker body stays outside the Town Center footprint on delivery"
	)
	# Trained unit spawns outside the barracks (and every other building).
	var barracks: BuildingEntity = world._spawn_building(PLAYER, BARRACKS_ID, arena + Vector3(6.0, 0.0, -5.0), true)
	assert_not_null(barracks)
	if barracks == null:
		return
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == PLAYER:
			trained.append(unit))
	var train_result: Dictionary = world.request_train(PLAYER, barracks.entity_id, &"unit.militia")
	assert_true(bool(train_result.get("ok", false)), "train request accepted: %s" % str(train_result))
	var guard: int = 0
	while trained.is_empty() and guard < 200:
		world.advance(STEP)
		guard += 1
	assert_true(not trained.is_empty(), "militia trained")
	if trained.is_empty():
		return
	var spawned: SkirmishUnitEntity = trained[0]
	_assert_outside_buildings(world, spawned, "trained militia")
	assert_greater(
		FootprintCollision.distance_to_point(_obs(world, barracks), Vector2(spawned.global_position.x, spawned.global_position.z)),
		BODY - 0.05,
		"trained unit body clears the barracks footprint"
	)


func test_gate_closed_open_destroyed_and_unfinished_site_policies() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 8.0)
	assert_true(is_finite(arena.x), "open arena found")
	if not is_finite(arena.x):
		return
	# Gate: closed blocks, friendly proximity opens it, open passes, then closes.
	var gate: BuildingEntity = world._spawn_building(PLAYER, GATE_ID, arena, true, 0.0)
	assert_not_null(gate)
	if gate == null:
		return
	var gate_center: Vector3 = gate.global_position
	assert_true(world.is_position_blocked_by_wall(gate_center.x, gate_center.z, BODY), "closed gate blocks land bodies")
	assert_eq(world.get_gate_state(gate.entity_id), SkirmishWorld.GATE_STATE_CLOSED, "gate starts closed")
	var mover: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", arena + Vector3(-4.0, 0.0, 0.0))
	var trigger: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.worker",
		gate_center + Vector3(0.0, 0.0, maxf(gate.definition.gate_trigger_radius - 0.4, 1.2))
	)
	assert_not_null(mover)
	assert_not_null(trigger)
	if mover == null or trigger == null:
		return
	assert_true(world.request_move(PLAYER, _ids(mover), arena + Vector3(4.0, 0.0, 0.0)))
	for _step: int in range(30):
		world.advance(STEP)
	assert_eq(world.get_gate_state(gate.entity_id), SkirmishWorld.GATE_STATE_OPEN, "gate opens for nearby friendly")
	assert_false(world.is_position_blocked_by_wall(gate_center.x, gate_center.z, BODY), "open gate lets units pass")
	# While the gate is open the mover crosses the gateway line.
	assert_true(_advance_until_idle(world, mover, 10.0), "mover finishes crossing open gate")
	assert_greater(mover.global_position.x, gate_center.x + 1.0, "mover passes through the open gateway")
	_assert_outside_buildings(world, mover, "gate crosser")
	# Leave the trigger radius: the gate closes again and blocks movement.
	_place(world, trigger, gate_center + Vector3(0.0, 0.0, -7.0))
	_simulate(world, 4.0)
	assert_eq(world.get_gate_state(gate.entity_id), SkirmishWorld.GATE_STATE_CLOSED, "gate closes after friendly leaves")
	assert_true(world.is_position_blocked_by_wall(gate_center.x, gate_center.z, BODY), "closed gate blocks again")
	# Destroyed house becomes walkable immediately and on the next tick.
	var house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, arena + Vector3(0.0, 0.0, 5.5), true)
	assert_not_null(house)
	if house == null:
		return
	var house_center: Vector3 = house.global_position
	assert_true(world.is_position_blocked_by_building(house_center.x, house_center.z, BODY), "house blocks while alive")
	house.get_state().apply_damage(house.get_health() + 10.0)
	world.advance(STEP)
	assert_null(world.get_building_by_id(house.entity_id), "destroyed house removed")
	assert_false(world.is_position_blocked_by_building(house_center.x, house_center.z, BODY), "destroyed house footprint is walkable next tick")
	_place(world, mover, house_center + Vector3(-3.0, 0.0, 0.0))
	assert_true(world.request_move(PLAYER, _ids(mover), house_center + Vector3(3.0, 0.0, 0.0)))
	assert_true(_advance_until_idle(world, mover, 8.0), "unit crosses the destroyed house site")
	_assert_outside_buildings(world, mover, "post-destroy walker")
	assert_greater(mover.global_position.x, house_center.x + 1.0, "unit crosses through where the house stood")
	# Under-construction house site is walkable until completed, then pushes out.
	var site: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, arena + Vector3(0.0, 0.0, -5.5), false)
	assert_not_null(site)
	if site == null:
		return
	var site_center: Vector3 = site.global_position
	assert_false(world.is_position_blocked_by_building(site_center.x, site_center.z, BODY), "construction site is walkable")
	_place(world, mover, site_center)
	world.advance(STEP)
	assert_true(_planar(mover.global_position, site_center) < 0.05, "walkable site does not push idle units")
	assert_true(site.advance_construction(10.0), "site construction completes")
	world.handle_building_completed(site)
	assert_true(world.is_position_blocked_by_building(site_center.x, site_center.z, BODY), "site blocks once completed")
	_assert_outside_buildings(world, mover, "pushed builder on completion")


func test_push_out_between_adjacent_walls_is_stable_and_bounds_safe() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 7.0)
	assert_true(is_finite(arena.x), "open arena found")
	if not is_finite(arena.x):
		return
	var half_tile: float = BuildGrid.TILE_SIZE * 0.5
	var first: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, arena + Vector3(0.0, 0.0, -half_tile), true, 0.0)
	var second: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, arena + Vector3(0.0, 0.0, half_tile), true, 0.0)
	assert_not_null(first)
	assert_not_null(second)
	if first == null or second == null:
		return
	# Inside the second wall near the shared edge: the naive push toward -Z
	# would land inside the first wall, so the nearest *free* exit is chosen.
	var trapped: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", arena + Vector3(0.0, 0.0, half_tile * 0.6))
	assert_not_null(trapped)
	if trapped == null:
		return
	world.advance(STEP)
	_assert_outside_buildings(world, trapped, "wall-pair victim")
	var bounds: Rect2 = world.get_bounds()
	assert_true(bounds.grow(-0.5).has_point(Vector2(trapped.global_position.x, trapped.global_position.z)), "pushed unit stays inside bounds")
	var settled: Vector3 = trapped.global_position
	for _step: int in range(12):
		world.advance(STEP)
		_assert_outside_buildings(world, trapped, "wall-pair settled")
	assert_less_equal(settled.distance_to(trapped.global_position), 0.05, "adjacent-wall push-out never oscillates")
	# A rotated wall also pushes along its true local axes.
	var rotated: BuildingEntity = world._spawn_building(PLAYER, WALL_ID, arena + Vector3(3.5, 0.0, 0.0), true, PI * 0.25)
	assert_not_null(rotated)
	if rotated == null:
		return
	var rotated_victim: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", rotated.global_position)
	world.advance(STEP)
	_assert_outside_buildings(world, rotated_victim, "rotated wall victim")


func test_livestock_drive_clamps_and_ships_docks_fields_ignore_land_blockers() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 8.0)
	assert_true(is_finite(arena.x), "open arena found")
	if not is_finite(arena.x):
		return
	var house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, arena, true)
	assert_not_null(house)
	if house == null:
		return
	var house_obb: Dictionary = _obs(world, house)
	# Driving a sheep into a building clamps the target to the outside edge.
	var sheep: ResourceNodeEntity = world._spawn_resource_node(&"sheep", 110, Vector2(arena.x - 4.0, arena.z))
	assert_not_null(sheep)
	if sheep == null:
		return
	world._apply_livestock_owner(sheep, PLAYER)
	assert_true(world.request_move_livestock(PLAYER, [sheep.entity_id] as Array[int], house.global_position), "livestock drive order accepted")
	var sheep_target: Vector3 = sheep.get_livestock_move_target()
	assert_false(
		FootprintCollision.point_in_obb(house_obb, Vector2(sheep_target.x, sheep_target.z), BODY),
		"livestock target is clamped outside the building footprint"
	)
	var sheep_inside: bool = false
	for _step: int in range(100):
		world.advance(STEP)
		if FootprintCollision.circle_overlap(house_obb, Vector2(sheep.global_position.x, sheep.global_position.z), BODY - 0.03):
			sheep_inside = true
		if not world.is_livestock_moving(sheep.entity_id):
			break
	assert_false(sheep_inside, "driven sheep never enters the building footprint")
	assert_false(
		FootprintCollision.point_in_obb(house_obb, Vector2(sheep.global_position.x, sheep.global_position.z), BODY - 0.03),
		"sheep settles outside the building body clearance"
	)
	# Docks and Fields never block land units (even when directly spawned).
	var dock_def: BuildingDefinition = world.get_building_definition(&"building.dock")
	var field_def: BuildingDefinition = world.get_building_definition(&"building.field")
	assert_not_null(dock_def)
	assert_not_null(field_def)
	if dock_def != null:
		assert_false(world._definition_blocks_land_units(dock_def), "Dock definition is not a land blocker")
		var dock: BuildingEntity = world._spawn_building(PLAYER, &"building.dock", arena + Vector3(4.5, 0.0, 4.5), true)
		assert_not_null(dock)
		if dock != null:
			assert_false(world.is_position_blocked_by_building(dock.global_position.x, dock.global_position.z, BODY), "spawned Dock does not block land units")
	if field_def != null:
		assert_false(world._definition_blocks_land_units(field_def), "Field definition is not a land blocker")
	# Ships ignore land buildings; a house overlapping a lake point does not
	# block the naval domain.
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition)
	if definition != null and definition.water_radius > 0.0:
		var water_center := Vector2(definition.water_center.x, definition.water_center.y)
		var water_point := Vector2.INF
		for ring: int in range(2, 12):
			for slot: int in range(16):
				var angle: float = TAU * float(slot) / 16.0
				var candidate: Vector2 = water_center + Vector2(cos(angle), sin(angle)) * (float(ring) * 0.7)
				if world.is_naval_water_position(candidate.x, candidate.y, 0.95):
					water_point = candidate
					break
			if is_finite(water_point.x):
				break
		assert_true(is_finite(water_point.x), "navigable lake point found")
		if is_finite(water_point.x):
			var lake_house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, Vector3(water_point.x, 0.0, water_point.y), true)
			assert_not_null(lake_house)
			assert_true(world.is_position_blocked_by_building(water_point.x, water_point.y, BODY), "land building blocker reports the house")
			assert_false(
				world.is_position_blocked_for_unit(water_point.x, water_point.y, BODY, &"naval"),
				"ships are never blocked by land-building footprints"
			)
