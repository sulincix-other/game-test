extends "res://tests/framework/test_case.gd"
## Tur 8 AI doctrine, land forward-base and threat-sector wall planner tests:
## profile openings/budgets plus real headless SkirmishWorld placement chains.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_world(profile_id: StringName, age_id: String) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiDoctrineWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
		"starting_age_id": age_id,
	}, null, profile_id)
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _open_spot(world: SkirmishWorld, origin: Vector3, min_radius: float, max_radius: float) -> Vector3:
	for ring: int in range(int(ceil(min_radius)), int(ceil(max_radius)) + 1):
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = origin.x + cos(angle) * float(ring)
			var z: float = origin.z + sin(angle) * float(ring)
			if not world.get_bounds().grow(-4.0).has_point(Vector2(x, z)):
				continue
			if world.is_position_blocked_for_unit(x, z, 2.0, &"land"):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func _spawn_extra_workers(world: SkirmishWorld, home: Vector3, count: int) -> void:
	for index: int in range(count):
		var spot: Vector3 = _open_spot(world, home, 4.0 + float(index), 9.0 + float(index))
		if spot.is_finite():
			world._spawn_unit(2, &"unit.worker", spot)


func _tick_until(world: SkirmishWorld, predicate: Callable, max_ticks: int = 1200) -> bool:
	for _tick: int in range(max_ticks):
		if bool(predicate.call()):
			return true
		world.advance(0.1)
	return bool(predicate.call())


func _own_building_near(
	world: SkirmishWorld, anchor: Vector3, building_id: StringName, radius: float = 15.0
) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(2):
		if building == null or building.definition == null:
			continue
		if building.definition.building_id != building_id:
			continue
		if Vector2(building.position.x - anchor.x, building.position.z - anchor.z).length() <= radius:
			return building
	return null


func test_doctrine_profiles_have_distinct_openings_and_budgets() -> void:
	var profiles: Dictionary = AiProfileCatalog.get_profiles()
	var rush: AiProfileDefinition = profiles.get(&"ai_profile.aggressive_rusher") as AiProfileDefinition
	var boom: AiProfileDefinition = profiles.get(&"ai_profile.economic_boomer") as AiProfileDefinition
	var turtle: AiProfileDefinition = profiles.get(&"ai_profile.turtle_defender") as AiProfileDefinition
	var naval: AiProfileDefinition = profiles.get(&"ai_profile.naval_dominator") as AiProfileDefinition
	var magic: AiProfileDefinition = profiles.get(&"ai_profile.magic_arcane") as AiProfileDefinition
	assert_not_null(rush, "rush profile exists")
	assert_not_null(boom, "boom profile exists")
	assert_not_null(turtle, "turtle profile exists")
	assert_not_null(naval, "naval profile exists")
	assert_not_null(magic, "magic profile exists")
	if rush == null or boom == null or turtle == null or naval == null or magic == null:
		return
	var rush_opening: Array[StringName] = AiDoctrineRules.opening_prefix(
		rush.profile_id, false, _plan_ids()
	)
	assert_eq(
		rush_opening,
		[&"building.resource_camp", &"building.barracks"] as Array[StringName],
		"rush keeps the legacy Resource Camp -> Barracks anchor"
	)
	var boom_opening: Array[StringName] = AiDoctrineRules.opening_prefix(
		boom.profile_id, false, _plan_ids()
	)
	assert_eq(boom_opening[1], &"building.market", "boom opens Market before army")
	assert_eq(boom_opening[2], &"building.farm", "boom opens Farm early")
	var naval_water: Array[StringName] = AiDoctrineRules.opening_prefix(
		naval.profile_id, true, _plan_ids()
	)
	assert_eq(naval_water[1], &"building.dock", "naval water opening rushes Dock")
	var naval_land: Array[StringName] = AiDoctrineRules.opening_prefix(
		naval.profile_id, false, _plan_ids()
	)
	assert_true(naval_land.find(&"building.dock") < 0, "land map drops Dock from opening")
	var magic_opening: Array[StringName] = AiDoctrineRules.opening_prefix(
		magic.profile_id, false, _plan_ids()
	)
	assert_true(magic_opening.has(&"building.university"), "magic opening reaches University")
	assert_true(magic_opening.has(&"building.healing_shrine"), "magic opening reaches Shrine")
	var turtle_opening: Array[StringName] = AiDoctrineRules.opening_prefix(
		turtle.profile_id, false, _plan_ids()
	)
	assert_eq(turtle_opening[1], &"building.barracks")
	assert_eq(AiDoctrineRules.max_forward_bases(boom.profile_id, boom), 2, "boom supports 2 forward bases")
	assert_eq(AiDoctrineRules.max_forward_bases(magic.profile_id, magic), 2, "magic supports 2 forward bases")
	assert_eq(AiDoctrineRules.max_forward_bases(rush.profile_id, rush), 1, "rush keeps one forward base")
	assert_eq(
		AiDoctrineRules.max_forward_bases_for_match(boom.profile_id, boom, 8), 1,
		"8p boom expansion capped to one base"
	)
	assert_eq(
		AiDoctrineRules.max_forward_bases_for_match(boom.profile_id, boom, 4), 2,
		"4p boom keeps two bases"
	)
	assert_true(
		AiDoctrineRules.forward_base_start_seconds(boom.profile_id, boom)
		< AiDoctrineRules.forward_base_start_seconds(rush.profile_id, rush),
		"boom expands earlier than rush"
	)
	assert_eq(AiDoctrineRules.max_wall_segments(turtle.profile_id, turtle), 16, "turtle wall budget 16")
	assert_eq(AiDoctrineRules.max_wall_segments(boom.profile_id, boom), 8, "boom wall budget 8")
	assert_eq(AiDoctrineRules.max_wall_segments(rush.profile_id, rush), 4, "rush wall budget 4")
	assert_eq(
		AiDoctrineRules.max_wall_segments_for_match(turtle.profile_id, turtle, 8), 10,
		"8p turtle wall cap tightened to 10 segments"
	)
	assert_eq(
		AiDoctrineRules.max_wall_segments_for_match(turtle.profile_id, turtle, 4), 16,
		"smaller matches keep the 16-segment cap"
	)
	assert_almost_eq(
		AiDoctrineRules.late_expansion_stop_seconds(8), 540.0, 0.0001,
		"8p expansion freezes at 9:00"
	)
	assert_almost_eq(
		AiDoctrineRules.late_expansion_stop_seconds(5), 540.0, 0.0001,
		"5p expansion freezes at 9:00"
	)
	assert_almost_eq(
		AiDoctrineRules.late_expansion_stop_seconds(4), 600.0, 0.0001,
		"4p expansion waits until 10:00"
	)
	assert_eq(AiDoctrineRules.wall_start_age_order(turtle.profile_id, turtle), 2, "turtle walls start Feudal")
	assert_eq(AiDoctrineRules.wall_start_age_order(rush.profile_id, rush), 3, "rush walls start Castle")
	assert_eq(AiDoctrineRules.max_towers(turtle.profile_id, turtle), 4, "turtle tower cap 4")
	assert_eq(AiDoctrineRules.max_towers(rush.profile_id, rush), 2, "rush tower cap 2")
	assert_eq(rush.target_workers, 4, "rush keeps enough workers for a two-worker expansion party")
	var rush_order: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		11, rush.profile_id, [] as Array[StringName], false, _plan_ids(), rush.build_priorities
	)
	var boom_order: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		11, boom.profile_id, [] as Array[StringName], false, _plan_ids(), boom.build_priorities
	)
	assert_eq(rush_order[0], &"building.resource_camp")
	assert_eq(rush_order[1], &"building.barracks")
	assert_true(boom_order.find(&"building.market") < boom_order.find(&"building.barracks"),
		"boom runtime build order places Market before Barracks")
	assert_true(rush_order != boom_order, "profiles produce different runtime build orders")


func _plan_ids() -> Array[StringName]:
	return [
		&"building.resource_camp", &"building.barracks", &"building.blacksmith",
		&"building.farm", &"building.field", &"building.market",
		&"building.archery_range", &"building.stable", &"building.workshop",
		&"building.castle", &"building.healing_shrine", &"building.university",
		&"building.dock", &"building.campfire",
	]


func test_forward_base_chain_camp_tower_town_center_and_worker_lock() -> void:
	var world: SkirmishWorld = await _make_world(&"ai_profile.economic_boomer", "age.castle")
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_not_null(controller, "AI controller exists")
	if controller == null:
		return
	var home: Vector3 = controller._get_own_town_center_position()
	_spawn_extra_workers(world, home, 2)
	var inventory: ResourceInventory = world._economies[2] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 4000)
	controller._elapsed = 330.0
	controller._forward_base_planner._next_new_base_time = 0.0
	controller._invalidate_world_cache()
	controller._forward_base_planner.step()
	assert_eq(controller._forward_base_planner.base_count(), 1, "forward base founded")
	var snapshot: Array[Dictionary] = controller._forward_base_planner.get_snapshot()
	assert_eq(snapshot.size(), 1, "snapshot has the founded base")
	if snapshot.is_empty():
		return
	var anchor: Vector3 = snapshot[0]["anchor"] as Vector3
	assert_greater(
		Vector2(anchor.x - home.x, anchor.z - home.z).length(), 27.9,
		"forward base lies >= 28 m from home Town Center"
	)
	var party: Array = snapshot[0]["worker_ids"] as Array
	assert_eq(party.size(), 2, "two forward workers locked")
	for raw_id: Variant in party:
		assert_true(controller._forward_base_planner.is_locked_worker(int(raw_id)),
			"party worker %d locked to forward base" % int(raw_id))
	var camp: BuildingEntity = _own_building_near(world, anchor, &"building.resource_camp")
	assert_not_null(camp, "Resource Camp site raised at the forward anchor")
	if camp == null:
		return
	assert_true(_tick_until(world, func() -> bool: return camp.is_constructed(), 1400),
		"forward party walks out and completes the Resource Camp")
	assert_false(controller._own_workers().is_empty(), "workers remain alive")
	controller._invalidate_world_cache()
	controller._assign_idle_workers()
	controller._forward_base_planner.maintain_workers()
	controller._invalidate_world_cache()
	controller._forward_base_planner.maintain_workers()
	for raw_id: Variant in party:
		var worker: SkirmishUnitEntity = world.get_unit_by_id(int(raw_id))
		assert_not_null(worker, "forward worker alive after camp")
		if worker != null:
			var task: StringName = worker.get_worker_task()
			assert_true(
				task == SkirmishUnitEntity.TASK_GATHER
				or task == SkirmishUnitEntity.TASK_DELIVER,
				"forward worker gathers near camp instead of returning home"
			)
			if task == SkirmishUnitEntity.TASK_GATHER:
				var node: ResourceNodeEntity = world.get_resource_node_by_id(worker.get_task_target_id())
				assert_not_null(node, "forward gather target exists")
				if node != null:
					assert_less_equal(
						Vector2(node.position.x - anchor.x, node.position.z - anchor.z).length(),
						26.0, "forward gather node stays near the base"
					)
	controller._elapsed = 430.0
	var tower: BuildingEntity = null
	for attempt: int in range(5):
		controller._invalidate_world_cache()
		controller._forward_base_planner.step()
		tower = _own_building_near(world, anchor, &"building.watchtower")
		if tower != null:
			break
		controller._elapsed += 6.0
	assert_not_null(tower, "Watchtower site follows the camp")
	if tower == null:
		return
	assert_true(_tick_until(world, func() -> bool: return tower.is_constructed(), 1200),
		"forward party completes the Watchtower")
	controller._elapsed = 520.0
	var second_tc: BuildingEntity = null
	for attempt: int in range(5):
		controller._invalidate_world_cache()
		controller._forward_base_planner.step()
		second_tc = _own_building_near(world, anchor, &"building.town_center")
		if second_tc != null:
			break
		controller._elapsed += 6.0
	assert_not_null(second_tc, "Castle-age second Town Center site follows the tower")
	if second_tc == null:
		return
	assert_true(_tick_until(world, func() -> bool: return second_tc.is_constructed(), 1600),
		"forward party completes the second Town Center")
	assert_true(controller._forward_base_planner.is_locked_worker(int(party[0])),
		"forward worker stays locked through the settlement chain")


func test_turtle_profile_builds_open_flank_walls_with_central_gap() -> void:
	var world: SkirmishWorld = await _make_world(&"ai_profile.turtle_defender", "age.feudal")
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_not_null(controller, "AI controller exists")
	if controller == null:
		return
	var home: Vector3 = controller._get_own_town_center_position()
	_spawn_extra_workers(world, home, 2)
	var inventory: ResourceInventory = world._economies[2] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 4000)
	controller._elapsed = 300.0
	controller._wall_planner._next_plan_time = 0.0
	controller._invalidate_world_cache()
	var placed: bool = controller._wall_planner.step()
	assert_true(placed, "turtle wall planner submits the first wing chunk")
	var first_walls: Array[BuildingEntity] = _own_walls(world)
	assert_true(first_walls.size() >= 3, "first short wall chunk has segments")
	for wall: BuildingEntity in first_walls:
		assert_eq(wall.definition.building_id, &"building.wooden_wall", "Feudal turtle uses wooden palisades")
	var center_dir: Vector3 = _walls_direction(home, first_walls)
	var center_line: Vector3 = home + center_dir * 11.5
	for worker: SkirmishUnitEntity in world.get_units(2):
		if worker == null or not worker.is_alive() or not worker.is_worker():
			continue
		assert_true(
			world.can_land_reach(
				Vector2(home.x, home.z), Vector2(worker.position.x, worker.position.z)
			),
			"wall chunk leaves every own worker reachable to home"
		)
	assert_false(
		world.is_position_blocked_for_unit(center_line.x, center_line.z, 0.6, &"land"),
		"central 2.8 m corridor remains open"
	)
	var nearest_tangent: float = INF
	var tangent := Vector3(-center_dir.z, 0.0, center_dir.x)
	for wall: BuildingEntity in first_walls:
		var offset: Vector3 = wall.position - center_line
		nearest_tangent = minf(nearest_tangent, absf(offset.dot(tangent)))
	assert_true(nearest_tangent >= 1.2, "wall wings stay clear of the center corridor")
	assert_true(_tick_until(world, func() -> bool:
		for wall: BuildingEntity in first_walls:
			if is_instance_valid(wall) and not wall.is_constructed():
				return false
		return true
	, 1200), "wall chain completes all first-chunk segments")
	controller._elapsed = 330.0
	controller._wall_planner._next_plan_time = 0.0
	controller._invalidate_world_cache()
	assert_true(controller._wall_planner.step(), "turtle extends wall wings in a second chunk")
	assert_true(_own_walls(world).size() >= 6, "turtle reaches 6+ wall segments")
	for wall: BuildingEntity in _own_walls(world):
		assert_true(WallLinePlanner.is_wall(wall.definition), "only wall/gate segments counted")


func _own_walls(world: SkirmishWorld) -> Array[BuildingEntity]:
	var result: Array[BuildingEntity] = []
	for building: BuildingEntity in world.get_buildings(2):
		if building != null and building.is_alive() and building.definition != null \
				and WallLinePlanner.is_wall(building.definition):
			result.append(building)
	return result


func _walls_direction(home: Vector3, walls: Array[BuildingEntity]) -> Vector3:
	var sum := Vector3.ZERO
	for wall: BuildingEntity in walls:
		sum += wall.position
	var avg: Vector3 = sum / float(maxi(walls.size(), 1))
	var dir := Vector3(avg.x - home.x, 0.0, avg.z - home.z)
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3(1.0, 0.0, 0.0)
