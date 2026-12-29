extends "res://tests/framework/test_case.gd"
## Regression coverage for land units (soldiers and workers) stalling or
## jittering on / at solid building edges, corners, construction sites, wall
## lines and gates. Mirrors the ditch-edge navigation contract: push-out must
## use the exact movement body radius (never teleport legal edge grazes or
## strip route waypoints every tick) and route waypoints around all solid land
## blockers must keep deterministic slide clearance around rotated corners.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const BODY_RADIUS: float = SkirmishWorld.UNIT_BODY_RADIUS


func _make_world(start_match: bool = false) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map, "test valley instantiates")
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "BuildingEdgeTestWorld"
	add_root_node(world)
	world.configure(map, {}, {"auto_attack_enabled": false, "fog_of_war_enabled": false})
	world.set_physics_process(false)
	if start_match:
		world.set_ai_enabled(false)
		world.start_match()
	return world


func _find_open_spot(world: SkirmishWorld, clearance: float) -> Vector3:
	for ring: int in range(0, 48):
		var radius: float = float(ring)
		for step: int in range(0, 32):
			var angle: float = TAU * float(step) / 32.0
			var x: float = cos(angle) * radius
			var z: float = sin(angle) * radius
			if world.is_position_blocked_for_unit(x, z, clearance, &"land"):
				continue
			var bounds: Rect2 = world.get_bounds().grow(-clearance)
			if bounds.size.x <= 0.0 or not bounds.has_point(Vector2(x, z)):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func _local_to_world(center: Vector2, yaw: float, lx: float, lz: float) -> Vector2:
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return Vector2(center.x + lx * c + lz * s, center.y - lx * s + lz * c)


func _teleport_unit(world: SkirmishWorld, unit: SkirmishUnitEntity, point: Vector2) -> void:
	unit.global_position = Vector3(
		point.x, world.get_land_ground_y(point.x, point.y), point.y
	)


func _advance_until_idle(
	world: SkirmishWorld, unit: SkirmishUnitEntity, max_ticks: int
) -> int:
	for tick: int in range(max_ticks):
		world.advance(1.0 / 30.0)
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_IDLE:
			return tick
	return -1


func _assert_leg_clear(world: SkirmishWorld, from: Vector2, to: Vector2, label: String) -> void:
	var distance: float = from.distance_to(to)
	var steps: int = maxi(1, ceili(distance / 0.08))
	for step: int in range(steps + 1):
		var sample: Vector2 = from.lerp(to, float(step) / float(steps))
		assert_false(
			world.is_position_blocked_for_unit(sample.x, sample.y, BODY_RADIUS, &"land"),
			"%s stays clear at sample %d" % [label, step]
		)


func test_pushout_ignores_legal_building_edge_and_corner_graze() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 5.0)
	assert_true(spot.is_finite(), "found open building spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(22.5)
	var house: BuildingEntity = world._spawn_building(1, &"building.house", spot, true, yaw)
	assert_not_null(house, "house spawned")
	if house == null:
		return
	var obb: Dictionary = world.get_building_obb(house)
	var center := Vector2(spot.x, spot.z)
	var half: Vector2 = house.definition.footprint * 0.5
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia", spot + Vector3(0.0, 0.0, 5.0)
	)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	var edge_graze: Vector2 = _local_to_world(center, yaw, half.x + BODY_RADIUS + 0.015, 0.3)
	assert_false(
		world.is_position_blocked_for_unit(edge_graze.x, edge_graze.y, BODY_RADIUS, &"land"),
		"legal building-edge graze is passable movement space"
	)
	_teleport_unit(world, unit, edge_graze)
	var before: Vector3 = unit.global_position
	unit.order_move(Vector3(edge_graze.x, before.y, edge_graze.y + 3.0))
	unit.set_move_via([Vector3(edge_graze.x + 0.5, before.y, edge_graze.y + 2.0)] as Array[Vector3])
	world._resolve_units_inside_solid_buildings()
	assert_true(
		unit.global_position.distance_to(before) <= 0.001,
		"legal 0.395m building-edge graze is not teleported by push-out"
	)
	assert_true(unit.has_move_via(), "legal building-edge graze does not clear route waypoints")
	var corner_graze: Vector2 = _local_to_world(
		center, yaw, half.x + BODY_RADIUS + 0.03, half.y + BODY_RADIUS + 0.03
	)
	assert_false(
		world.is_position_blocked_for_unit(corner_graze.x, corner_graze.y, BODY_RADIUS, &"land"),
		"legal rounded building-corner graze is passable movement space"
	)
	_teleport_unit(world, unit, corner_graze)
	var corner_before: Vector3 = unit.global_position
	world._resolve_units_inside_solid_buildings()
	assert_true(
		unit.global_position.distance_to(corner_before) <= 0.001,
		"legal rounded corner graze is not teleported by push-out"
	)
	var inside: Vector2 = _local_to_world(center, yaw, 0.5, 0.3)
	_teleport_unit(world, unit, inside)
	assert_true(
		FootprintCollision.circle_overlap(obb, inside, BODY_RADIUS),
		"teleported unit overlaps house"
	)
	world._resolve_units_inside_solid_buildings()
	var after := Vector2(unit.global_position.x, unit.global_position.z)
	assert_false(
		FootprintCollision.circle_overlap(obb, after, BODY_RADIUS),
		"overlapping unit is pushed outside the house"
	)
	assert_false(
		world.is_position_blocked_for_unit(after.x, after.y, BODY_RADIUS, &"land"),
		"recovered position is passable"
	)


func test_unit_moving_along_building_edge_keeps_route_without_jitter() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 6.0)
	assert_true(spot.is_finite(), "found open building spot")
	if not spot.is_finite():
		return
	var house: BuildingEntity = world._spawn_building(1, &"building.house", spot, true, 0.0)
	assert_not_null(house, "house spawned")
	if house == null:
		return
	var center := Vector2(spot.x, spot.z)
	var start: Vector2 = center + Vector2(1.1 + BODY_RADIUS + 0.02, -2.5)
	var goal: Vector2 = center + Vector2(1.1 + BODY_RADIUS + 0.02, 2.5)
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia",
		Vector3(start.x, world.get_land_ground_y(start.x, start.y), start.y)
	)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	world.request_move(1, [unit.entity_id], Vector3(goal.x, 0.0, goal.y))
	var idle_tick: int = -1
	var max_jump: float = 0.0
	var prev := start
	for tick: int in range(240):
		var had_via: bool = unit.has_move_via()
		world.advance(1.0 / 30.0)
		var p := Vector2(unit.global_position.x, unit.global_position.z)
		var jump: float = p.distance_to(prev)
		if jump > max_jump:
			max_jump = jump
		assert_false(
			world.is_position_blocked_for_unit(p.x, p.y, BODY_RADIUS, &"land"),
			"edge slide tick %d stays unblocked" % tick
		)
		if had_via and not unit.has_move_via() and p.distance_to(goal) > 0.5:
			fail("route waypoints cleared mid-edge at tick %d pos %s" % [tick, str(p)])
			break
		prev = p
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_IDLE:
			idle_tick = tick
			break
	assert_true(idle_tick >= 0, "unit sliding along building edge reaches destination")
	var endp := Vector2(unit.global_position.x, unit.global_position.z)
	assert_less_equal(endp.distance_to(goal), 0.25, "unit finishes edge-slide move")
	assert_less_equal(max_jump, 1.0, "no push-out teleport jump along building edge")


func test_rotated_building_corner_route_completes_without_stall() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 6.0)
	assert_true(spot.is_finite(), "found open building spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(25.0)
	var house: BuildingEntity = world._spawn_building(1, &"building.house", spot, true, yaw)
	assert_not_null(house, "rotated house spawned")
	if house == null:
		return
	var start: Vector2 = Vector2(spot.x, spot.z) + Vector2(0.0, 4.5)
	var target: Vector2 = Vector2(spot.x, spot.z) + Vector2(-1.6, -2.9)
	var route: Dictionary = world._find_unit_route(start, target)
	assert_true(bool(route.get("ok", false)), "route around rotated house exists")
	assert_false(bool(route.get("no_path", false)), "behind-house destination reachable")
	var waypoints: Array = route.get("waypoints", []) as Array
	assert_greater(float(waypoints.size()), 0.0, "blocked destination requires detour waypoints")
	var previous: Vector2 = start
	for index: int in range(waypoints.size()):
		var waypoint: Vector3 = waypoints[index] as Vector3
		var current := Vector2(waypoint.x, waypoint.z)
		assert_false(
			world.is_position_blocked_for_unit(current.x, current.y, BODY_RADIUS, &"land"),
			"house waypoint %d stays passable" % index
		)
		_assert_leg_clear(world, previous, current, "house route leg %d" % index)
		previous = current
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia",
		Vector3(start.x, world.get_land_ground_y(start.x, start.y), start.y)
	)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	world.request_move(1, [unit.entity_id], Vector3(target.x, 0.0, target.y))
	var blocked_samples: int = 0
	var idle_tick: int = -1
	for tick: int in range(260):
		world.advance(1.0 / 30.0)
		var p := Vector2(unit.global_position.x, unit.global_position.z)
		if world.is_position_blocked_for_unit(p.x, p.y, BODY_RADIUS, &"land"):
			blocked_samples += 1
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_IDLE:
			idle_tick = tick
			break
	var endp := Vector2(unit.global_position.x, unit.global_position.z)
	assert_true(idle_tick >= 0, "move order around rotated house completes")
	assert_less_equal(endp.distance_to(target), 0.25, "unit reaches destination behind rotated house")
	assert_eq(blocked_samples, 0, "unit never occupies a blocked position")


func test_rotated_wall_line_route_clearance_and_crossing() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 7.0)
	assert_true(spot.is_finite(), "found open wall spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(30.0)
	var center := Vector2(spot.x, spot.z)
	var wall_start: BuildingEntity = world._spawn_building(
		1, &"building.stone_wall", Vector3(center.x, spot.y, center.y), true, yaw
	)
	var mid_xz: Vector2 = _local_to_world(center, yaw, 2.2, 0.0)
	var wall_mid: BuildingEntity = world._spawn_building(
		1, &"building.stone_wall", Vector3(mid_xz.x, spot.y, mid_xz.y), true, yaw
	)
	if wall_start == null or wall_mid == null:
		fail("wall segments spawn failed")
		return
	var obb_start: Dictionary = world.get_building_obb(wall_start)
	var obb_mid: Dictionary = world.get_building_obb(wall_mid)
	var from2: Vector2 = _local_to_world(center, yaw, 1.1, -4.0)
	var to2: Vector2 = _local_to_world(center, yaw, 1.1, 4.0)
	var route: Dictionary = world._find_unit_route(from2, to2)
	assert_true(bool(route.get("ok", false)), "route around wall line exists")
	assert_false(bool(route.get("no_path", false)), "wall line is traversable")
	var waypoints: Array = route.get("waypoints", []) as Array
	assert_greater(float(waypoints.size()), 0.0, "wall crossing requires detour waypoints")
	var previous: Vector2 = from2
	for index: int in range(waypoints.size()):
		var waypoint: Vector3 = waypoints[index] as Vector3
		var current := Vector2(waypoint.x, waypoint.z)
		assert_false(
			world.is_position_blocked_for_unit(current.x, current.y, BODY_RADIUS, &"land"),
			"wall waypoint %d stays passable" % index
		)
		if index < waypoints.size() - 1:
			assert_greater(
				FootprintCollision.distance_to_point(obb_start, current),
				BODY_RADIUS + 0.10,
				"intermediate wall waypoint %d keeps corner slide clearance" % index
			)
			assert_greater(
				FootprintCollision.distance_to_point(obb_mid, current),
				BODY_RADIUS + 0.10,
				"intermediate wall waypoint %d clears both wall segments" % index
			)
		_assert_leg_clear(world, previous, current, "wall route leg %d" % index)
		previous = current
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia",
		Vector3(from2.x, world.get_land_ground_y(from2.x, from2.y), from2.y)
	)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	world.request_move(1, [unit.entity_id], Vector3(to2.x, 0.0, to2.y))
	var idle_tick: int = _advance_until_idle(world, unit, 260)
	var endp := Vector2(unit.global_position.x, unit.global_position.z)
	assert_true(idle_tick >= 0, "move order across rotated wall line completes")
	assert_less_equal(endp.distance_to(to2), 0.25, "unit finishes wall-line detour")


func test_building_edge_adjacent_target_is_exact_and_reachable() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 6.0)
	assert_true(spot.is_finite(), "found open building spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(30.0)
	var house: BuildingEntity = world._spawn_building(1, &"building.house", spot, true, yaw)
	assert_not_null(house, "rotated house spawned")
	if house == null:
		return
	var center := Vector2(spot.x, spot.z)
	var half: Vector2 = house.definition.footprint * 0.5
	var edge_target: Vector2 = _local_to_world(
		center, yaw, half.x + BODY_RADIUS + 0.008, 0.35
	)
	assert_false(
		world.is_position_blocked_for_unit(edge_target.x, edge_target.y, BODY_RADIUS, &"land"),
		"edge-adjacent building target is legal"
	)
	var start: Vector2 = center + Vector2(0.0, 4.5)
	var resolved: Vector3 = world.resolve_reachable_destination(
		start, edge_target, BODY_RADIUS, &"land"
	)
	assert_less_equal(
		Vector2(resolved.x, resolved.z).distance_to(edge_target), 0.01,
		"resolve_reachable_destination keeps legal edge-adjacent target exact"
	)
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia",
		Vector3(start.x, world.get_land_ground_y(start.x, start.y), start.y)
	)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	world.request_move(1, [unit.entity_id], Vector3(edge_target.x, 0.0, edge_target.y))
	var blocked_samples: int = 0
	var idle_tick: int = -1
	for tick: int in range(260):
		world.advance(1.0 / 30.0)
		var p := Vector2(unit.global_position.x, unit.global_position.z)
		if world.is_position_blocked_for_unit(p.x, p.y, BODY_RADIUS, &"land"):
			blocked_samples += 1
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_IDLE:
			idle_tick = tick
			break
	var endp := Vector2(unit.global_position.x, unit.global_position.z)
	assert_true(idle_tick >= 0, "edge-adjacent building target move completes")
	assert_less_equal(endp.distance_to(edge_target), 0.25, "unit stops at edge-adjacent target")
	assert_eq(blocked_samples, 0, "unit never occupies a blocked position near edge target")


func test_land_route_relaxation_preserves_narrow_corridor_center() -> void:
	var obbs := PackedFloat32Array()
	_append_flat_obb(obbs, Vector2(-1.05, 0.0), Vector2(0.55, 2.0), 0.0)
	_append_flat_obb(obbs, Vector2(1.05, 0.0), Vector2(0.55, 2.0), 0.0)
	var center_point := Vector2(0.0, 0.0)
	var route := {
		"waypoints": [Vector3(center_point.x, 0.0, center_point.y), Vector3(0.0, 0.0, 5.0)],
	}
	var relaxed: Dictionary = SkirmishLandRouteRelaxation.relax_route_waypoints(
		route, obbs, BODY_RADIUS, Callable(), Vector2(0.0, -5.0)
	)
	var waypoints: Array = relaxed.get("waypoints", []) as Array
	assert_true(
		(waypoints[0] as Vector3).is_equal_approx(Vector3(0.0, 0.0, 0.0)),
		"narrow wall corridor waypoint is not shifted toward either wall"
	)


func _append_flat_obb(
	flat: PackedFloat32Array, center: Vector2, half: Vector2, yaw: float
) -> void:
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	var ac: float = absf(c)
	var as_: float = absf(s)
	flat.append(center.x)
	flat.append(center.y)
	flat.append(half.x)
	flat.append(half.y)
	flat.append(c)
	flat.append(s)
	flat.append(half.x * ac + half.y * as_)
	flat.append(half.x * as_ + half.y * ac)


func test_worker_builds_site_around_blocking_building() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 7.0)
	assert_true(spot.is_finite(), "found open build spot")
	if not spot.is_finite():
		return
	var center := Vector2(spot.x, spot.z)
	var site: BuildingEntity = world._spawn_building(
		1, &"building.house",
		Vector3(center.x, spot.y, center.y), false, deg_to_rad(-15.0)
	)
	var blocker_xz: Vector2 = center + Vector2(2.9, 0.0)
	var blocker: BuildingEntity = world._spawn_building(
		1, &"building.house",
		Vector3(blocker_xz.x, spot.y, blocker_xz.y), true, deg_to_rad(20.0)
	)
	if site == null or blocker == null:
		fail("site/blocker spawn failed")
		return
	var start_xz: Vector2 = center + Vector2(6.0, 0.0)
	var worker: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.worker",
		Vector3(start_xz.x, world.get_land_ground_y(start_xz.x, start_xz.y), start_xz.y)
	)
	assert_not_null(worker, "worker spawned")
	if worker == null:
		return
	worker.order_build(site.entity_id)
	var completed_tick: int = -1
	var blocked_samples: int = 0
	for tick: int in range(640):
		world.advance(1.0 / 30.0)
		var p := Vector2(worker.global_position.x, worker.global_position.z)
		if world.is_position_blocked_for_unit(p.x, p.y, BODY_RADIUS, &"land"):
			blocked_samples += 1
		if site.is_constructed():
			completed_tick = tick
			break
	var worker_pos := Vector2(worker.global_position.x, worker.global_position.z)
	assert_true(completed_tick >= 0, "worker routes around blocker and completes house site")
	assert_eq(blocked_samples, 0, "worker never occupies a blocked position")
	assert_false(
		world.is_position_blocked_for_unit(worker_pos.x, worker_pos.y, BODY_RADIUS, &"land"),
		"builder pushed clear of completed site"
	)


func test_crowded_units_near_building_edge_settle_without_jitter() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 6.0)
	assert_true(spot.is_finite(), "found open building spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(30.0)
	var house: BuildingEntity = world._spawn_building(1, &"building.house", spot, true, yaw)
	assert_not_null(house, "rotated house spawned")
	if house == null:
		return
	var obb: Dictionary = world.get_building_obb(house)
	var center := Vector2(spot.x, spot.z)
	var half: Vector2 = house.definition.footprint * 0.5
	var spawn_spot: Vector3 = spot + Vector3(-4.0, 0.0, 0.0)
	var units: Array[SkirmishUnitEntity] = []
	for index: int in range(3):
		var unit: SkirmishUnitEntity = world._spawn_unit(
			1, &"unit.militia", spawn_spot + Vector3(float(index), 0.0, 0.0)
		)
		assert_not_null(unit, "crowded unit %d spawned" % index)
		if unit == null:
			return
		units.append(unit)
	var deep: Vector2 = _local_to_world(center, yaw, 0.4, 0.4)
	var edge_b: Vector2 = _local_to_world(center, yaw, half.x + BODY_RADIUS + 0.015, 0.0)
	var edge_c: Vector2 = _local_to_world(center, yaw, half.x + BODY_RADIUS + 0.015, 0.3)
	_teleport_unit(world, units[0], deep)
	_teleport_unit(world, units[1], edge_b)
	_teleport_unit(world, units[2], edge_c)
	world.advance(1.0 / 30.0)
	for index: int in range(units.size()):
		var p := Vector2(units[index].global_position.x, units[index].global_position.z)
		assert_false(
			world.is_position_blocked_for_unit(p.x, p.y, BODY_RADIUS, &"land"),
			"crowded unit %d escapes overlap in one tick" % index
		)
	for _tick: int in range(70):
		world.advance(1.0 / 30.0)
	var snapshot: Array[Vector2] = []
	for index: int in range(units.size()):
		var p := Vector2(units[index].global_position.x, units[index].global_position.z)
		snapshot.append(p)
		assert_false(
			world.is_position_blocked_for_unit(p.x, p.y, BODY_RADIUS, &"land"),
			"crowded unit %d stays outside house" % index
		)
		assert_greater(
			FootprintCollision.distance_to_point(obb, p), BODY_RADIUS - 0.001,
			"crowded unit %d keeps house clearance" % index
		)
	for _tick: int in range(20):
		world.advance(1.0 / 30.0)
	for index: int in range(units.size()):
		var p := Vector2(units[index].global_position.x, units[index].global_position.z)
		assert_less_equal(
			p.distance_to(snapshot[index]), 0.02,
			"crowded unit %d settles without building-edge jitter" % index
		)


func test_open_gate_is_walkable_and_closed_gate_detours_cleanly() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 7.0)
	assert_true(spot.is_finite(), "found open gate spot")
	if not spot.is_finite():
		return
	var gate: BuildingEntity = world._spawn_building(1, &"building.stone_gate", spot, true, 0.0)
	assert_not_null(gate, "stone gate spawned")
	if gate == null:
		return
	var center := Vector2(spot.x, spot.z)
	var south: Vector2 = center + Vector2(0.0, -3.2)
	var north: Vector2 = center + Vector2(0.0, 3.2)
	var closed_route: Dictionary = world._find_unit_route(south, north)
	assert_true(bool(closed_route.get("ok", false)), "closed gate has detour route")
	assert_greater(
		float((closed_route.get("waypoints", []) as Array).size()), 0.0,
		"closed gate forces detour waypoints"
	)
	var closed_prev: Vector2 = south
	for raw_point: Variant in closed_route.get("waypoints", []) as Array:
		var point: Vector3 = raw_point as Vector3
		var current := Vector2(point.x, point.z)
		assert_false(
			world.is_position_blocked_for_unit(current.x, current.y, BODY_RADIUS, &"land"),
			"closed-gate waypoint stays passable"
		)
		_assert_leg_clear(world, closed_prev, current, "closed-gate detour leg")
		closed_prev = current
	world._set_gate_state(gate, SkirmishWorld.GATE_STATE_OPEN, 1.0)
	var open_route: Dictionary = world._find_unit_route(south, north)
	assert_true(bool(open_route.get("ok", false)), "open gate route ok")
	assert_false(bool(open_route.get("no_path", false)), "open gate route reaches north side")
	assert_eq(
		(open_route.get("waypoints", []) as Array).size(), 0,
		"open gate allows straight pass-through"
	)
	var start_xz: Vector2 = center + Vector2(0.0, -1.8)
	var goal_xz: Vector2 = center + Vector2(0.0, 3.5)
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia",
		Vector3(start_xz.x, world.get_land_ground_y(start_xz.x, start_xz.y), start_xz.y)
	)
	assert_not_null(unit, "gate walker spawned")
	if unit == null:
		return
	world.request_move(1, [unit.entity_id], Vector3(goal_xz.x, 0.0, goal_xz.y))
	var idle_tick: int = _advance_until_idle(world, unit, 180)
	var endp := Vector2(unit.global_position.x, unit.global_position.z)
	assert_true(idle_tick >= 0, "friendly unit walks through open gate without stall")
	assert_less_equal(endp.distance_to(goal_xz), 0.25, "unit finishes open-gate walk")
