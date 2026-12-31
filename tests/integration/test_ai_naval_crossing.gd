extends "res://tests/framework/test_case.gd"
## End-to-end AI troop transport on a generated sea map: boarding, sailing,
## landing as a squad, fighting on the right island and pickup of stragglers.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const TICK: float = 1.0 / 30.0
const AI_ID: int = 2


func _make_sea_world(
	planning_seed: int = 0, size_id: StringName = &"duel", islands: int = 2
) -> SkirmishWorld:
	var map: TestValleyMap = (load(MAP_SCENE_PATH) as PackedScene).instantiate() as TestValleyMap
	map.definition = MapGenerator.generate_for_match(4242, size_id, islands, null, &"sea")
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": true, "fog_of_war_enabled": false,
		"heroes_enabled": true, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(true)
	world.start_match()
	if planning_seed > 0:
		var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
		ai._variety.reset(planning_seed)
		ai._naval_crossing.reset()
	return world


func _shore_point(ai: SkirmishAiController, angle_offset: float, domain: String) -> Vector3:
	var crossing: AiNavalCrossing = ai._naval_crossing
	var home: int = crossing.home_island()
	for step: int in range(48):
		var pair: Dictionary = crossing._shore_pair(home, angle_offset + TAU * float(step) / 48.0)
		if not pair.is_empty():
			return pair[domain] as Vector3
	return Vector3.INF


func _spawn_squad(world: SkirmishWorld, center: Vector3, count: int) -> Array[int]:
	var ids: Array[int] = []
	for index: int in range(count):
		var angle: float = TAU * float(index) / float(count)
		var spot: Vector3 = world.resolve_reachable_destination(
			Vector2(center.x, center.z), Vector2(center.x + cos(angle) * 2.5, center.z + sin(angle) * 2.5)
		)
		ids.append(world._spawn_unit(AI_ID, &"unit.militia", spot).entity_id)
	return ids


func _spawn_transport(world: SkirmishWorld, ai: SkirmishAiController, angle: float) -> int:
	var water: Vector3 = _shore_point(ai, angle, "water")
	assert_true(water.is_finite(), "home coast has a usable berth")
	return world._spawn_unit(AI_ID, ai.TRANSPORT_SHIP_ID, water).entity_id


## Runs until [param count] landings happened; returns the landing payloads.
func _run_until_landed(world: SkirmishWorld, count: int, seconds: float) -> Array[Dictionary]:
	var landings: Array[Dictionary] = []
	var listener := func(payload: Dictionary) -> void:
		if int(payload.get("entity_id", 0)) > 0:
			payload["time"] = world._world_sim_time
			landings.append(payload)
	world.amphibious_landing.connect(listener)
	for _tick: int in range(int(seconds / TICK)):
		world.advance(TICK)
		if landings.size() >= count or world.is_match_over():
			break
	world.amphibious_landing.disconnect(listener)
	return landings


func test_ai_ferries_a_whole_squad_to_the_enemy_island() -> void:
	var world: SkirmishWorld = await _make_sea_world()
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	assert_true(ai._requires_naval_crossing(), "sea map needs a crossing")
	_spawn_squad(world, ai._get_own_town_center_position() + Vector3(5.0, 0.0, 5.0), 5)
	_spawn_transport(world, ai, 0.0)
	var landings: Array[Dictionary] = _run_until_landed(world, 4, 150.0)
	assert_true(landings.size() >= 4, "a squad landed (%d)" % landings.size())
	if landings.size() < 4:
		return
	assert_true(
		float(landings[3]["time"]) - float(landings[0]["time"]) < 3.0, "the squad lands together"
	)
	var spots: Dictionary = {}
	for landing: Dictionary in landings:
		var position: Vector3 = landing["position"] as Vector3
		spots[Vector2(position.x, position.z).snapped(Vector2.ONE * 0.1)] = true
		assert_eq(
			ai._naval_crossing.island_of(position), ai._naval_crossing.get_target_island(),
			"landed on the target island"
		)
	assert_true(spots.size() >= 3, "soldiers land spread out, not stacked (%d)" % spots.size())


func test_home_army_is_never_ordered_across_the_sea() -> void:
	var world: SkirmishWorld = await _make_sea_world()
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	var home: int = ai._naval_crossing.home_island()
	var enemy_base: Vector3 = world.get_buildings(1)[0].global_position
	# One squad already fights abroad, another waits at home without a ship.
	var abroad: Array[int] = _spawn_squad(world, enemy_base + Vector3(-7.0, 0.0, 7.0), 3)
	var waiting: Array[int] = _spawn_squad(
		world, ai._get_own_town_center_position() + Vector3(5.0, 0.0, 5.0), 4
	)
	var fought: bool = false
	for tick: int in range(int(30.0 / TICK)):
		world.advance(TICK)
		if tick % 10 != 0:
			continue
		for entity_id: int in waiting:
			var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
			if unit != null and unit.get_task() == SkirmishUnitEntity.TASK_MOVE:
				assert_eq(ai._naval_crossing.island_of(unit.get_move_target()), home, "stays on its island")
			if unit != null and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
				var target: Node3D = world.get_entity_by_id(unit.get_task_target_id())
				if target != null:
					assert_eq(ai._naval_crossing.island_of(target.global_position), home, "no overseas attack")
		for entity_id: int in abroad:
			var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
			if unit != null and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
				fought = true
	assert_true(fought, "the landed squad attacks on its own island")


func test_voyage_survives_losing_the_ship() -> void:
	var world: SkirmishWorld = await _make_sea_world()
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	_spawn_squad(world, ai._get_own_town_center_position() + Vector3(5.0, 0.0, 5.0), 5)
	var first: SkirmishUnitEntity = world.get_unit_by_id(_spawn_transport(world, ai, 0.0))
	for _tick: int in range(int(60.0 / TICK)):
		world.advance(TICK)
		if not ai._naval_crossing.get_voyage_snapshot().is_empty() and (
			not (ai._naval_crossing.get_voyage_snapshot()[0]["boarding"] as Array).is_empty()
		):
			break
	first.get_state().apply_damage(100000.0)
	world.advance(TICK)
	_spawn_transport(world, ai, 1.0)
	_spawn_squad(world, ai._get_own_town_center_position() + Vector3(5.0, 0.0, 5.0), 3)
	var landings: Array[Dictionary] = _run_until_landed(world, 3, 150.0)
	assert_true(landings.size() >= 3, "a replacement ship carries on (%d)" % landings.size())


func test_landing_place_varies_between_matches_but_replays_identically() -> void:
	var places: Dictionary = {}
	var first_run: Array[Vector3] = []
	for planning_seed: int in [11, 11, 12, 13, 14]:
		var world: SkirmishWorld = await _make_sea_world(planning_seed)
		var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
		_spawn_squad(world, ai._get_own_town_center_position() + Vector3(5.0, 0.0, 5.0), 5)
		_spawn_transport(world, ai, 0.0)
		var landings: Array[Dictionary] = _run_until_landed(world, 1, 150.0)
		assert_false(landings.is_empty(), "seed %d lands" % planning_seed)
		if not landings.is_empty():
			var position: Vector3 = landings[0]["position"] as Vector3
			if planning_seed == 11:
				first_run.append(position)
			places[position.snapped(Vector3.ONE * 2.0)] = true
		cleanup_root_nodes()
		await get_scene_tree().process_frame
	assert_eq(first_run.size(), 2, "seed 11 landed twice")
	if first_run.size() == 2:
		assert_eq(first_run[0], first_run[1], "same seed lands at the same place")
	assert_true(places.size() >= 2, "different seeds use different beaches (%d)" % places.size())


func test_boarding_units_approach_distinct_spots_without_piling() -> void:
	var world: SkirmishWorld = await _make_sea_world()
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	var center: Vector3 = ai._get_own_town_center_position() + Vector3(5.0, 0.0, 5.0)
	var squad: Array[int] = _spawn_squad(world, center, 5)
	_spawn_transport(world, ai, 0.0)
	var targets: Array[Vector3] = []
	var max_concurrent: int = 0
	var boarding_ids: Array[int] = []
	for _tick: int in range(int(90.0 / TICK)):
		world.advance(TICK)
		var snapshot: Array[Dictionary] = ai._naval_crossing.get_voyage_snapshot()
		for voyage: Dictionary in snapshot:
			var boarding: Array = voyage.get("boarding", []) as Array
			if boarding.size() > max_concurrent:
				max_concurrent = boarding.size()
			if boarding.size() >= 2:
				boarding_ids.clear()
				for raw_id: Variant in boarding:
					boarding_ids.append(int(raw_id))
		if boarding_ids.size() >= 2:
			for entity_id: int in boarding_ids:
				var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
				if unit != null and unit.get_task() == SkirmishUnitEntity.TASK_MOVE:
					targets.append(unit.get_move_target())
			if targets.size() >= 2:
				break
	assert_true(max_concurrent <= AiNavalBoarding.MAX_CONCURRENT_BOARDERS, "boarding is capped in waves")
	assert_greater(float(targets.size()), 1.0, "at least two boarders received distinct approach orders")
	var unique_targets: Dictionary = {}
	for raw_target: Vector3 in targets:
		unique_targets[raw_target.snapped(Vector3.ONE * 0.1)] = true
	assert_greater(float(unique_targets.size()), 1.0, "boarders do not all pile on the same land point")
	var landings: Array[Dictionary] = _run_until_landed(world, 4, 150.0)
	assert_true(landings.size() >= 4, "spread boarding still loads and lands the squad (%d)" % landings.size())
	assert_eq(squad.size(), 5, "squad present")


func test_transport_picks_up_soldiers_stranded_on_an_empty_island() -> void:
	var world: SkirmishWorld = await _make_sea_world(0, &"four", 4)
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	var crossing: AiNavalCrossing = ai._naval_crossing
	ai._update_naval_crossing_target()
	var empty_island: int = -1
	for island: int in range(world.get_map_definition().land_centers.size()):
		if island != crossing.home_island() and not crossing._hostile_islands().has(island):
			empty_island = island
	assert_true(empty_island >= 0, "map has an unoccupied island")
	var center: Vector2 = world.get_map_definition().land_centers[empty_island]
	_spawn_squad(world, Vector3(center.x, 0.0, center.y), 3)
	_spawn_transport(world, ai, 0.0)
	var landings: Array[Dictionary] = _run_until_landed(world, 3, 240.0)
	assert_true(landings.size() >= 3, "stranded squad was ferried on (%d)" % landings.size())
	assert_true(
		(crossing.fighters_by_island().get(empty_island, []) as Array).is_empty(),
		"nobody is left on the empty island"
	)


func _land_point(world: SkirmishWorld, island: int, offset: Vector2) -> Vector3:
	var center: Vector2 = world.get_map_definition().land_centers[island]
	var desired: Vector2 = center + offset
	return world.resolve_reachable_destination(desired, desired)


func test_colonists_land_and_finish_a_resource_camp() -> void:
	var world: SkirmishWorld = await _make_sea_world(0, &"four", 4)
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	var crossing: AiNavalCrossing = ai._naval_crossing
	crossing._update_naval_crossing_target()
	var home: int = crossing.home_island()
	var target: int = -1
	for island: int in range(world.get_map_definition().land_centers.size()):
		if island != home and not crossing.hostile_building_islands().has(island):
			target = island
			break
	assert_true(target >= 0, "an empty island is available")
	if target < 0:
		return
	var dock_definition: BuildingDefinition = world.get_building_definition(&"building.dock")
	var dock_spot: Vector3 = ai._placement_planner._find_dock_placement(dock_definition)
	assert_true(dock_spot.is_finite(), "home coast has a dock spot")
	world._spawn_building(AI_ID, &"building.dock", dock_spot, true)
	var home_center: Vector3 = ai._get_own_town_center_position()
	var party: Array[int] = []
	var all_workers: Array[int] = []
	for index: int in range(8):
		var spot: Vector3 = world.resolve_reachable_destination(
			Vector2(home_center.x, home_center.z),
			Vector2(home_center.x + cos(float(index)) * 3.0, home_center.z + sin(float(index)) * 3.0)
		)
		all_workers.append(world._spawn_unit(AI_ID, &"unit.worker", spot).entity_id)
	party = all_workers.slice(0, 3)
	_spawn_transport(world, ai, 0.0)
	ai._colony_planner._expedition = {"island": target, "worker_ids": party}
	var camps: Array[BuildingEntity] = []
	var listener := func(building: Variant) -> void:
		var built: BuildingEntity = building as BuildingEntity
		if (
			built != null and built.owner_player_id == AI_ID and built.definition != null
			and built.definition.building_id == &"building.resource_camp"
			and crossing.island_of(built.global_position) == target
		):
			camps.append(built)
	world.building_completed.connect(listener)
	# Lambdas capture integers by value: collect landings in an array.
	var settler_landings: Array[int] = []
	var landing_listener := func(payload: Dictionary) -> void:
		if int(payload.get("owner_player_id", 0)) == AI_ID:
			var unit: SkirmishUnitEntity = world.get_unit_by_id(int(payload.get("entity_id", 0)))
			if unit != null and unit.is_worker():
				settler_landings.append(unit.entity_id)
	world.amphibious_landing.connect(landing_listener)
	for _tick: int in range(int(300.0 / TICK)):
		world.advance(TICK)
		if not camps.is_empty() and settler_landings.size() >= 2:
			break
	world.building_completed.disconnect(listener)
	world.amphibious_landing.disconnect(landing_listener)
	assert_true(settler_landings.size() >= 2, "settlers landed on the colony island (%d)" % settler_landings.size())
	assert_false(camps.is_empty(), "the colony Resource Camp was completed")
	var present: int = 0
	for worker: SkirmishUnitEntity in ai._query_cache._own_colonists():
		if crossing.island_of(worker.global_position) == target:
			present += 1
	assert_true(present >= 2, "colonists stay on the colony island (%d)" % present)


func test_ai_never_orders_land_units_across_the_sea() -> void:
	var world: SkirmishWorld = await _make_sea_world(0, &"four", 4)
	var ai: SkirmishAiController = world.get_ai_controller(AI_ID)
	var crossing: AiNavalCrossing = ai._naval_crossing
	var home: int = crossing.home_island()
	var center: Vector2 = world.get_map_definition().land_centers[home]
	# Enemy structures/units on home and on another island used to disable the
	# crossing mode, after which every squad (siege weapons included) was sent
	# marching over open water.
	var enemy_camp: Vector3 = _land_point(world, home, Vector2(7.0, 7.0))
	world._spawn_building(1, &"building.resource_camp", enemy_camp, true)
	for offset: Vector2 in [Vector2(-6.0, 4.0), Vector2(-4.0, 6.0)]:
		world._spawn_unit(1, &"unit.militia", _land_point(world, home, offset))
	var other: int = (home + 1) % world.get_map_definition().land_centers.size()
	var siege: Array[int] = []
	for index: int in range(2):
		var spot: Vector3 = _land_point(world, home, Vector2(float(index) * 1.6 - 2.0, 9.0))
		siege.append(world._spawn_unit(AI_ID, &"unit.catapult", spot).entity_id)
		world._spawn_unit(AI_ID, &"unit.militia", _land_point(world, home, Vector2(float(index) * 1.6 - 3.0, 11.0)))
	for index: int in range(3):
		world._spawn_unit(AI_ID, &"unit.militia", _land_point(world, other, Vector2(float(index), 2.0)))
	world._spawn_unit(AI_ID, &"unit.catapult", _land_point(world, other, Vector2(4.0, 4.0)))
	for index: int in range(2):
		world._spawn_unit(1, &"unit.militia", _land_point(world, other, Vector2(float(index) + 2.0, 5.0)))
	var violations: int = 0
	for _tick: int in range(int(90.0 / TICK)):
		world.advance(TICK)
		if world.is_match_over():
			break
		for unit: SkirmishUnitEntity in world.get_units(AI_ID):
			if not unit.is_alive() or unit.is_worker() or unit.is_naval():
				continue
			var unit_island: int = crossing.island_of(unit.global_position)
			if unit.get_task() == SkirmishUnitEntity.TASK_MOVE:
				if crossing.island_of(unit.get_move_target()) != unit_island:
					violations += 1
			elif unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
				var target: Node3D = world.get_entity_by_id(unit.get_task_target_id())
				if target != null and crossing.island_of(target.global_position) != unit_island:
					violations += 1
		for raw_voyage: Variant in crossing._voyages.values():
			var voyage: AiNavalCrossing.Voyage = raw_voyage as AiNavalCrossing.Voyage
			for raw_id: Variant in voyage.boarding.keys():
				var rider: SkirmishUnitEntity = world.get_unit_by_id(int(raw_id))
				if rider == null or not TransportRules.can_embark_unit(rider.definition):
					violations += 1
	assert_eq(violations, 0, "no land unit ordered across water and no siege unit boards a ship")
	assert_eq(siege.size(), 2, "siege units were present on the home island")
