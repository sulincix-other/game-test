extends "res://tests/framework/test_case.gd"
## Regression coverage for land units stalling at ditch edges and corners:
## push-out margin vs movement radius, rotated ditch corner routing, waypoint
## clearance, overlapping recovery, spacing stability, land-clear-cache
## fallback near ditches and completed bridge deck walkability.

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
	world.name = "DitchEdgeTestWorld"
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


func test_pushout_ignores_legal_ditch_edge_graze_and_clears_true_overlap() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 5.0)
	assert_true(spot.is_finite(), "found open ditch spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(22.5)
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, yaw)
	assert_not_null(ditch, "ditch spawned")
	if ditch == null:
		return
	var obb: Dictionary = world.get_building_obb(ditch)
	var center := Vector2(spot.x, spot.z)
	var edge: Vector2 = _local_to_world(center, yaw, 1.1 + 0.40, 0.25)
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia", Vector3(edge.x, world.get_land_ground_y(edge.x, edge.y), edge.y)
	)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	var before: Vector3 = unit.global_position
	assert_false(
		world.is_position_blocked_for_unit(edge.x, edge.y, BODY_RADIUS, &"land"),
		"0.40m ditch-edge point is legal movement space"
	)
	unit.order_move(Vector3(edge.x + 3.0, before.y, edge.y))
	unit.set_move_via([Vector3(edge.x + 2.0, before.y, edge.y)] as Array[Vector3])
	world._resolve_units_inside_solid_buildings()
	assert_true(
		unit.global_position.distance_to(before) <= 0.001,
		"legal 0.40m graze is not teleported by push-out"
	)
	assert_true(unit.has_move_via(), "legal graze does not clear route waypoints")
	var inside: Vector2 = _local_to_world(center, yaw, 0.8, 0.8)
	_teleport_unit(world, unit, inside)
	assert_true(
		FootprintCollision.circle_overlap(obb, inside, BODY_RADIUS),
		"teleported unit overlaps ditch"
	)
	world._resolve_units_inside_solid_buildings()
	var after := Vector2(unit.global_position.x, unit.global_position.z)
	assert_false(
		FootprintCollision.circle_overlap(obb, after, BODY_RADIUS),
		"overlapping unit is pushed outside the ditch"
	)
	assert_false(
		world.is_position_blocked_for_unit(after.x, after.y, BODY_RADIUS, &"land"),
		"recovered position is passable"
	)


func test_rotated_ditch_corner_route_completes_without_stall() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 5.0)
	assert_true(spot.is_finite(), "found open ditch spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(22.5)
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, yaw)
	assert_not_null(ditch, "rotated ditch spawned")
	if ditch == null:
		return
	var start: Vector3 = spot + Vector3(0.0, 0.0, 4.5)
	var target: Vector3 = spot + Vector3(-1.6, 0.0, -2.771281)
	var unit: SkirmishUnitEntity = world._spawn_unit(1, &"unit.militia", start)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	world.request_move(1, [unit.entity_id], target)
	var blocked_samples: int = 0
	var idle_tick: int = -1
	for tick: int in range(220):
		world.advance(1.0 / 30.0)
		var p := Vector2(unit.global_position.x, unit.global_position.z)
		if world.is_position_blocked_for_unit(p.x, p.y, BODY_RADIUS, &"land"):
			blocked_samples += 1
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_IDLE:
			idle_tick = tick
			break
	var endp := Vector2(unit.global_position.x, unit.global_position.z)
	assert_true(idle_tick >= 0, "move order around rotated ditch corner completes")
	assert_less_equal(
		endp.distance_to(Vector2(target.x, target.z)), 0.25,
		"unit reaches destination behind rotated ditch corner"
	)
	assert_eq(blocked_samples, 0, "unit never occupies a blocked position")


func test_ditch_route_clearance_and_edge_adjacent_target() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 6.0)
	assert_true(spot.is_finite(), "found open ditch spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(30.0)
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, yaw)
	assert_not_null(ditch, "rotated ditch spawned")
	if ditch == null:
		return
	var obb: Dictionary = world.get_building_obb(ditch)
	var center := Vector2(spot.x, spot.z)
	var from2 := Vector2(spot.x, spot.z - 5.0)
	var to2 := Vector2(spot.x, spot.z + 5.0)
	var route: Dictionary = world._find_unit_route(from2, to2)
	assert_true(bool(route.get("ok", false)), "route around ditch exists")
	var waypoints: Array = route.get("waypoints", []) as Array
	assert_greater(float(waypoints.size()), 0.0, "ditch crossing produces detour waypoints")
	var previous: Vector2 = from2
	for index: int in range(waypoints.size()):
		var waypoint: Vector3 = waypoints[index] as Vector3
		var current := Vector2(waypoint.x, waypoint.z)
		assert_false(
			world.is_position_blocked_for_unit(current.x, current.y, BODY_RADIUS, &"land"),
			"waypoint %d stays passable" % index
		)
		if index < waypoints.size() - 1:
			assert_greater(
				FootprintCollision.distance_to_point(obb, current),
				BODY_RADIUS + 0.10,
				"intermediate waypoint %d keeps ditch corner clearance" % index
			)
		var leg_clear: bool = true
		var distance: float = previous.distance_to(current)
		var steps: int = maxi(1, ceili(distance / 0.08))
		for step: int in range(steps + 1):
			var sample: Vector2 = previous.lerp(current, float(step) / float(steps))
			if world.is_position_blocked_for_unit(sample.x, sample.y, BODY_RADIUS, &"land"):
				leg_clear = false
				break
		assert_true(leg_clear, "route leg %d stays clear of ditch" % index)
		previous = current
	var route_target: Vector3 = route.get("target", Vector3.ZERO) as Vector3
	assert_less_equal(
		Vector2(route_target.x, route_target.z).distance_to(to2), 0.05,
		"route keeps exact reachable destination"
	)
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia", Vector3(from2.x, world.get_land_ground_y(from2.x, from2.y), from2.y)
	)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	world.request_move(1, [unit.entity_id], Vector3(to2.x, 0.0, to2.y))
	var crossing_tick: int = _advance_until_idle(world, unit, 220)
	assert_true(crossing_tick >= 0, "unit walks around ditch to opposite side")
	var endp := Vector2(unit.global_position.x, unit.global_position.z)
	assert_less_equal(endp.distance_to(to2), 0.25, "unit finishes opposite-side walk")
	var edge_target: Vector2 = _local_to_world(center, yaw, 1.1 + 0.30, 1.1 + 0.30)
	assert_false(
		world.is_position_blocked_for_unit(edge_target.x, edge_target.y, BODY_RADIUS, &"land"),
		"edge-adjacent corner target is reachable"
	)
	var resolved: Vector3 = world.resolve_reachable_destination(
		from2, edge_target, BODY_RADIUS, &"land"
	)
	assert_less_equal(
		Vector2(resolved.x, resolved.z).distance_to(edge_target), 0.01,
		"resolve_reachable_destination keeps the legal corner-edge target exact"
	)
	var start_edge: Vector3 = spot + Vector3(0.0, 0.0, 4.5)
	_teleport_unit(world, unit, Vector2(start_edge.x, start_edge.z))
	world.request_move(1, [unit.entity_id], Vector3(edge_target.x, 0.0, edge_target.y))
	var edge_tick: int = _advance_until_idle(world, unit, 220)
	assert_true(edge_tick >= 0, "unit reaches edge-adjacent corner target")
	var edge_end := Vector2(unit.global_position.x, unit.global_position.z)
	assert_less_equal(edge_end.distance_to(edge_target), 0.25, "unit stops at ditch corner edge target")


func test_overlap_recovery_and_spacing_stability_near_ditch() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 6.0)
	assert_true(spot.is_finite(), "found open ditch spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(30.0)
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, yaw)
	assert_not_null(ditch, "rotated ditch spawned")
	if ditch == null:
		return
	var obb: Dictionary = world.get_building_obb(ditch)
	var center := Vector2(spot.x, spot.z)
	var spawn_spot: Vector3 = spot + Vector3(-4.0, 0.0, 0.0)
	var unit_a: SkirmishUnitEntity = world._spawn_unit(1, &"unit.militia", spawn_spot)
	var unit_b: SkirmishUnitEntity = world._spawn_unit(1, &"unit.militia", spawn_spot + Vector3(1.0, 0.0, 0.0))
	var unit_c: SkirmishUnitEntity = world._spawn_unit(1, &"unit.militia", spawn_spot + Vector3(2.0, 0.0, 0.0))
	assert_not_null(unit_a, "unit A spawned")
	assert_not_null(unit_b, "unit B spawned")
	assert_not_null(unit_c, "unit C spawned")
	if unit_a == null or unit_b == null or unit_c == null:
		return
	var deep: Vector2 = _local_to_world(center, yaw, 0.6, 0.6)
	var edge_b: Vector2 = _local_to_world(center, yaw, 1.1 + 0.405, 0.0)
	var edge_c: Vector2 = _local_to_world(center, yaw, 1.1 + 0.405, 0.25)
	assert_false(world.is_position_blocked_for_unit(edge_b.x, edge_b.y, BODY_RADIUS, &"land"), "edge B legal")
	assert_false(world.is_position_blocked_for_unit(edge_c.x, edge_c.y, BODY_RADIUS, &"land"), "edge C legal")
	_teleport_unit(world, unit_a, deep)
	_teleport_unit(world, unit_b, edge_b)
	_teleport_unit(world, unit_c, edge_c)
	world.advance(1.0 / 30.0)
	var pa := Vector2(unit_a.global_position.x, unit_a.global_position.z)
	assert_false(
		world.is_position_blocked_for_unit(pa.x, pa.y, BODY_RADIUS, &"land"),
		"deeply overlapping unit escapes in one server tick"
	)
	assert_greater(
		FootprintCollision.distance_to_point(obb, pa), BODY_RADIUS,
		"recovered unit has ditch body clearance"
	)
	for _tick: int in range(70):
		world.advance(1.0 / 30.0)
	var units: Array[SkirmishUnitEntity] = [unit_a, unit_b, unit_c]
	var snapshot: Array[Vector2] = []
	for unit: SkirmishUnitEntity in units:
		snapshot.append(Vector2(unit.global_position.x, unit.global_position.z))
		var p := Vector2(unit.global_position.x, unit.global_position.z)
		assert_false(
			world.is_position_blocked_for_unit(p.x, p.y, BODY_RADIUS, &"land"),
			"crowded unit stays outside ditch"
		)
		assert_greater(
			FootprintCollision.distance_to_point(obb, p), BODY_RADIUS - 0.001,
			"crowded unit keeps ditch clearance"
		)
	for _tick: int in range(20):
		world.advance(1.0 / 30.0)
	for index: int in range(units.size()):
		var unit: SkirmishUnitEntity = units[index]
		var p := Vector2(unit.global_position.x, unit.global_position.z)
		assert_less_equal(
			p.distance_to(snapshot[index]), 0.02,
			"unit %d spacing settles without ditch-edge jitter" % index
		)


func test_land_clear_cache_falls_back_to_exact_predicate_around_ditch() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 5.0)
	assert_true(spot.is_finite(), "found open ditch spot")
	if not spot.is_finite():
		return
	var yaw: float = deg_to_rad(22.5)
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, yaw)
	assert_not_null(ditch, "rotated ditch spawned")
	if ditch == null:
		return
	var nav: SkirmishWorldNavigation = world._navigation
	nav.ensure_building_blocker_caches()
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition, "map definition available")
	if definition == null:
		return
	var obb: Dictionary = world.get_building_obb(ditch)
	var center := Vector2(spot.x, spot.z)
	var checked: int = 0
	var near_ditch: int = 0
	for iz: int in range(-10, 11):
		for ix: int in range(-10, 11):
			var point := Vector2(
				center.x + float(ix) * 0.15, center.y + float(iz) * 0.15
			)
			var cached: int = nav._land_clear_cache.classify_land_point(
				nav, definition, point.x, point.y
			)
			var exact_blocked: bool = nav._is_position_blocked_for_unit_exact(
				definition, point.x, point.y, BODY_RADIUS, &"land"
			)
			if cached == 1:
				assert_false(exact_blocked, "clear-certified cell must be passable at %s" % str(point))
			elif cached == 2:
				assert_true(exact_blocked, "blocked-certified cell must be blocked at %s" % str(point))
			assert_eq(
				world.is_position_blocked_for_unit(point.x, point.y, BODY_RADIUS, &"land"),
				exact_blocked, "cached predicate matches exact predicate at %s" % str(point)
			)
			if FootprintCollision.distance_to_point(obb, point) <= BODY_RADIUS - 0.02:
				near_ditch += 1
				assert_true(cached != 1, "cell overlapping ditch is never certified passable")
				assert_true(exact_blocked, "cell overlapping ditch is blocked")
			checked += 1
	assert_greater(float(checked), 300.0, "sampled grid around ditch")
	assert_greater(float(near_ditch), 20.0, "sampled overlapping ditch cells")


func test_completed_bridge_deck_over_ditch_is_walkable_and_shoulder_recovers() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 6.0)
	assert_true(spot.is_finite(), "found open ditch spot")
	if not spot.is_finite():
		return
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, 0.0)
	var bridge: BuildingEntity = world._spawn_building(
		1, &"building.wooden_bridge", spot, false, 0.0
	)
	assert_not_null(ditch, "ditch spawned")
	assert_not_null(bridge, "bridge site spawned")
	if ditch == null or bridge == null:
		return
	var center := Vector2(spot.x, spot.z)
	assert_true(
		world.is_position_blocked_for_unit(center.x, center.y, BODY_RADIUS, &"land"),
		"unfinished bridge site still blocks land over ditch"
	)
	assert_true(bridge.advance_construction(99.0), "bridge construction completes")
	world.handle_building_completed(bridge)
	assert_true(bridge.is_constructed(), "bridge is constructed")
	assert_false(
		world.is_position_blocked_for_unit(center.x, center.y, BODY_RADIUS, &"land"),
		"completed bridge deck is walkable over ditch"
	)
	var start2 := Vector2(spot.x - 4.0, spot.z)
	var goal2 := Vector2(spot.x + 4.0, spot.z)
	var route: Dictionary = world._find_unit_route(start2, goal2)
	assert_true(bool(route.get("ok", false)), "bridge deck route exists")
	assert_false(bool(route.get("no_path", false)), "bridge deck destination reachable")
	var route_target: Vector3 = route.get("target", Vector3.ZERO) as Vector3
	assert_less_equal(
		Vector2(route_target.x, route_target.z).distance_to(goal2), 0.05,
		"bridge route keeps exact destination"
	)
	var unit: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.militia", Vector3(start2.x, world.get_land_ground_y(start2.x, start2.y), start2.y)
	)
	assert_not_null(unit, "unit spawned")
	if unit == null:
		return
	world.request_move(1, [unit.entity_id], Vector3(goal2.x, 0.0, goal2.y))
	var crossing_tick: int = _advance_until_idle(world, unit, 200)
	assert_true(crossing_tick >= 0, "unit crosses completed bridge deck over ditch")
	var endp := Vector2(unit.global_position.x, unit.global_position.z)
	assert_less_equal(endp.distance_to(goal2), 0.25, "unit finishes bridge crossing")
	var deck_center := Vector2(spot.x, spot.z)
	_teleport_unit(world, unit, deck_center)
	var deck_before: Vector3 = unit.global_position
	world._resolve_units_inside_solid_buildings()
	assert_true(
		unit.global_position.distance_to(deck_before) <= 0.001,
		"land unit standing on deck center is not pushed off by ditch"
	)
	var shoulder := Vector2(spot.x, spot.z + 0.75 + 0.40)
	assert_true(
		world.is_position_blocked_for_unit(shoulder.x, shoulder.y, BODY_RADIUS, &"land"),
		"unsupported deck shoulder point beside bridge is blocked by ditch"
	)
	assert_false(
		world.is_position_on_bridge_deck(shoulder.x, shoulder.y, BODY_RADIUS),
		"deck shoulder is not supported at movement radius"
	)
	_teleport_unit(world, unit, shoulder)
	world.advance(1.0 / 30.0)
	var recovered := Vector2(unit.global_position.x, unit.global_position.z)
	assert_false(
		world.is_position_blocked_for_unit(recovered.x, recovered.y, BODY_RADIUS, &"land"),
		"unit overlapping ditch beside deck shoulder is pushed clear"
	)
