extends "res://tests/framework/test_case.gd"
## AI tactical brain world integration: profile-driven counter-production,
## capture-site contest after Feudal, morale retreat thresholds, damaged
## building repair via request_repair and unsafe construction cancellation.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func _create_world(
	profile_id: StringName = &"ai_profile.aggressive_rusher",
	options: Dictionary = {},
	ai_enabled: bool = true
) -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiTacticsWorld"
	add_root_node(world)
	world.configure(map, {}, options, null, profile_id)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _force_advance_age(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 4:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		var result: Dictionary = age_service.start_advance(player_id, completed)
		assert_true(bool(result.get("ok", false)), "force age start: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_advance(world, next_age.advance_time_seconds + 0.2)


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _spawn_army(world: SkirmishWorld, player_id: int, count: int, center: Vector3) -> Array[SkirmishUnitEntity]:
	var units: Array[SkirmishUnitEntity] = []
	for index: int in range(count):
		var angle: float = TAU * float(index) / float(maxi(count, 1))
		var spot := Vector3(center.x + cos(angle) * 2.0, 0.0, center.z + sin(angle) * 2.0)
		var unit: SkirmishUnitEntity = world._spawn_unit(player_id, &"unit.militia", spot) as SkirmishUnitEntity
		if unit != null:
			units.append(unit)
	return units


func _open_spot_near(world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3) -> Vector3:
	for ring: int in range(1, 14):
		for slot: int in range(16):
			var angle: float = TAU * float(slot) / 16.0
			var radius: float = 4.5 + float(ring) * 1.6
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			var check: Dictionary = world.can_place_building(player_id, building_id, candidate, false)
			if bool(check.get("ok", false)):
				return candidate
	return center + Vector3(7.0, 0.0, 7.0)


func test_counter_production_ranks_observed_enemy_composition_and_trains_counter() -> void:
	var world: SkirmishWorld = await _create_world(&"ai_profile.aggressive_rusher")
	var tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(tc)
	if tc == null:
		return
	var barracks_spot: Vector3 = _open_spot_near(world, ENEMY, &"building.barracks", tc.global_position)
	var barracks: BuildingEntity = world._spawn_building(ENEMY, &"building.barracks", barracks_spot, true) as BuildingEntity
	assert_not_null(barracks, "fixture barracks spawned")
	if barracks == null:
		return
	world.deposit_resource(ENEMY, &"wood", 2000)
	world.deposit_resource(ENEMY, &"stone", 2000)
	world.deposit_resource(ENEMY, &"gold", 2000)
	world.deposit_resource(ENEMY, &"food", 2000)
	# Strike force already at the minimum wave size so counter-production
	# ordering is active (opening rotation builds the first 5 fighters).
	_spawn_army(world, ENEMY, 5, tc.global_position + Vector3(4.5, 0.0, 0.0))
	# Observed hostile cavalry (fog is off in the legacy test world so every
	# hostile unit counts as observed for counter ranking).
	var player_spawn: Vector3 = world._spawn_position_for_player(PLAYER)
	var cavalry: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.cavalry", player_spawn) as SkirmishUnitEntity
	assert_not_null(cavalry)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	var trained: Array[StringName] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == ENEMY and unit.definition != null and not unit.is_worker():
			trained.append(unit.definition.unit_id))
	_advance(world, 35.0)
	assert_true(trained.size() >= 1, "AI trained a land fighter from the barracks")
	if trained.is_empty():
		return
	var candidates: Array[StringName] = []
	for unit_id: StringName in barracks.definition.trains:
		if unit_id != &"unit.priest" and world.is_unit_unlocked(ENEMY, unit_id):
			candidates.append(unit_id)
	var expected_ranked: Array[Dictionary] = CounterProduction.rank_counters(
		[{"unit_id": &"unit.cavalry", "definition": world.get_unit_definition(&"unit.cavalry")}],
		candidates, ai.get_profile(), {"has_water": world.has_water()}
	)
	assert_greater(float(expected_ranked.size()), 0.0, "counter ranking has candidates")
	if expected_ranked.is_empty():
		return
	var expected_top: StringName = expected_ranked[0]["unit_id"] as StringName
	assert_true(expected_top != &"unit.militia", "observed cavalry does not rank default militia first")
	assert_eq(trained[0], expected_top, "first trained fighter matches profile counter-production ranking")
	assert_true(ai._observed_enemy_entries.size() >= 1, "controller captured observed enemy composition")


func test_capture_site_contest_after_feudal_sends_squad_and_makes_progress() -> void:
	var options: Dictionary = {"territory_enabled": true, "score_target": 600, "auto_attack_enabled": false}
	var world: SkirmishWorld = await _create_world(&"ai_profile.aggressive_rusher", options, false)
	_force_advance_age(world, ENEMY, 2)
	world.set_ai_enabled(true)
	var tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(tc)
	if tc == null:
		return
	var sites: Array[Dictionary] = world.get_capture_sites()
	assert_true(sites.size() >= 1, "territory sites placed")
	if sites.is_empty():
		return
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	var fighters: Array[SkirmishUnitEntity] = _spawn_army(world, ENEMY, 2, tc.global_position + Vector3(4.0, 0.0, 0.0))
	assert_eq(fighters.size(), 2)
	# Opening delay 2s + attack timer 4s; 9s guarantees the attack step ran.
	_advance(world, 9.0)
	var selected_id: StringName = ai._site_target_site_id
	assert_true(String(selected_id) != "", "AI selected a capture site to contest after Feudal")
	var moving_to_site: int = 0
	var selected_pos: Vector3 = ai._site_target_position
	for fighter: SkirmishUnitEntity in fighters:
		if not fighter.is_alive():
			continue
		if (
			fighter.get_task() == SkirmishUnitEntity.TASK_MOVE
			and Vector2(fighter.get_move_target().x - selected_pos.x, fighter.get_move_target().z - selected_pos.z).length() <= 2.0
		):
			moving_to_site += 1
	assert_greater(float(moving_to_site), 0.0, "site squad received a move order to the selected site")
	# Keep simulating until a site shows capture progress (or is owned).
	var progress_seen: bool = false
	var guard: int = 0
	while guard < 60 and not world.is_match_over():
		world.advance(0.1)
		guard += 1
		for site: Dictionary in world.get_capture_sites():
			if float(site.get("progress", 0.0)) > 0.0 or int(site.get("owner_team", 0)) > 0:
				progress_seen = true
				break
		if progress_seen:
			break
	assert_true(progress_seen, "AI squad captures/contests a site (progress or owner recorded)")


func test_morale_retreat_is_profile_and_option_aware() -> void:
	# Turtle (morale threshold 40) retreats at average morale 30; aggressive
	# (threshold 18) holds; morale-disabled legacy world reports 100 and holds.
	var turtle_world: SkirmishWorld = await _create_world(
		&"ai_profile.turtle_defender", {"combat_morale_enabled": true}
	)
	var aggressive_world: SkirmishWorld = await _create_world(
		&"ai_profile.aggressive_rusher", {"combat_morale_enabled": true}
	)
	var legacy_world: SkirmishWorld = await _create_world(&"ai_profile.turtle_defender", {})
	assert_true(turtle_world.is_combat_morale_enabled())
	assert_false(legacy_world.is_combat_morale_enabled())
	var tc_turtle: BuildingEntity = _town_center(turtle_world, ENEMY)
	var tc_aggressive: BuildingEntity = _town_center(aggressive_world, ENEMY)
	var tc_legacy: BuildingEntity = _town_center(legacy_world, ENEMY)
	turtle_world.deposit_resource(ENEMY, &"food", 0)
	var spot_offset := Vector3(12.0, 0.0, 0.0)
	var turtle_army: Array[SkirmishUnitEntity] = _spawn_army(turtle_world, ENEMY, 5, tc_turtle.global_position + spot_offset)
	var aggressive_army: Array[SkirmishUnitEntity] = _spawn_army(aggressive_world, ENEMY, 5, tc_aggressive.global_position + spot_offset)
	var legacy_army: Array[SkirmishUnitEntity] = _spawn_army(legacy_world, ENEMY, 5, tc_legacy.global_position + spot_offset)
	for world_units: Array in [
		[turtle_world, turtle_army], [aggressive_world, aggressive_army], [legacy_world, legacy_army],
	]:
		var world: SkirmishWorld = world_units[0] as SkirmishWorld
		var resolver: SkirmishCombatResolver = world.get_combat_resolver()
		for unit: SkirmishUnitEntity in world_units[1] as Array[SkirmishUnitEntity]:
			resolver.apply_morale_delta(unit.entity_id, -40.0, &"test_shock")
	var turtle_ai: SkirmishAiController = turtle_world.get_ai_controller(ENEMY)
	var aggressive_ai: SkirmishAiController = aggressive_world.get_ai_controller(ENEMY)
	var legacy_ai: SkirmishAiController = legacy_world.get_ai_controller(ENEMY)
	assert_not_null(turtle_ai)
	assert_not_null(aggressive_ai)
	assert_not_null(legacy_ai)
	if turtle_ai == null or aggressive_ai == null or legacy_ai == null:
		return
	for entry: Array in [[turtle_ai, 15.0], [aggressive_ai, 15.0], [legacy_ai, 15.0]]:
		var ai: SkirmishAiController = entry[0] as SkirmishAiController
		ai._elapsed = float(entry[1])
		ai._refresh_strategic_plan()
	assert_true(bool(turtle_ai.get_last_plan().get("retreat", false)), "turtle retreats at morale 30 (threshold 40)")
	assert_eq(turtle_ai.get_last_plan().get("retreat_reason"), &"morale")
	assert_false(bool(aggressive_ai.get_last_plan().get("retreat", false)), "aggressive holds at morale 30 (threshold 18)")
	assert_false(bool(legacy_ai.get_last_plan().get("retreat", false)), "morale-disabled world never morale-retreats")
	assert_almost_eq(float(legacy_ai._last_morale_summary.get("average_morale", 0.0)), 100.0, 0.001)
	# Retreat orders move fighters toward home instead of attacking.
	var home: Vector3 = tc_turtle.global_position
	turtle_ai._run_attack_step()
	assert_true(turtle_ai._retreating, "triggered retreat latches regroup state")
	var retreating_orders: int = 0
	for unit: SkirmishUnitEntity in turtle_army:
		if not unit.is_alive():
			continue
		if unit.get_task() == SkirmishUnitEntity.TASK_MOVE and Vector2(
			unit.get_move_target().x - home.x, unit.get_move_target().z - home.z
		).length() <= 8.0:
			retreating_orders += 1
	assert_greater(float(retreating_orders), 0.0, "retreating fighters receive a move order toward home")
	assert_eq(turtle_ai._assault_engaged, false)


func test_repair_damaged_town_center_with_worker_and_wood() -> void:
	var world: SkirmishWorld = await _create_world(&"ai_profile.aggressive_rusher")
	var tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(tc)
	if tc == null:
		return
	world.deposit_resource(ENEMY, &"wood", 2000)
	world.deposit_resource(ENEMY, &"stone", 2000)
	world.deposit_resource(ENEMY, &"gold", 2000)
	world.deposit_resource(ENEMY, &"food", 2000)
	var max_health: float = tc.get_max_health()
	tc.get_state().apply_damage(max_health * 0.5)
	var damaged_health: float = tc.get_health()
	assert_true(damaged_health < max_health * 0.6, "fixture Town Center damaged to ~50%")
	_advance(world, 5.0)
	assert_true(world.is_building_being_repaired(tc.entity_id), "AI started repair through request_repair")
	var repairing_workers: int = 0
	for unit: SkirmishUnitEntity in world.get_units(ENEMY):
		if unit.is_alive() and unit.is_worker() and unit.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR:
			repairing_workers += 1
	assert_greater(float(repairing_workers), 0.0, "spare Worker assigned to TASK_REPAIR")
	_advance(world, 6.0)
	assert_greater(tc.get_health(), damaged_health, "repair work heals the Town Center")


func test_unsafe_construction_site_is_canceled_for_refund() -> void:
	var world: SkirmishWorld = await _create_world(&"ai_profile.aggressive_rusher")
	var tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(tc)
	if tc == null:
		return
	var spot: Vector3 = _open_spot_near(world, ENEMY, &"building.barracks", tc.global_position)
	var site: BuildingEntity = world._spawn_building(ENEMY, &"building.barracks", spot, false) as BuildingEntity
	assert_not_null(site, "fixture construction site spawned")
	if site == null:
		return
	site.get_state().apply_damage(site.get_max_health() * 0.55)
	# Hostile military beside the unfinished site triggers cancel-for-refund.
	world._spawn_unit(PLAYER, &"unit.militia", site.global_position + Vector3(2.0, 0.0, 0.0))
	var canceled: Array = []
	world.building_construction_canceled.connect(func(entity_id: int, refund: Dictionary) -> void:
		if entity_id == site.entity_id:
			canceled.append(refund))
	_advance(world, 5.0)
	assert_false(site.is_alive(), "unsafe construction site canceled")
	assert_eq(canceled.size(), 1, "cancel emitted once")
	if canceled.size() == 1:
		var refund: Dictionary = canceled[0] as Dictionary
		assert_greater(float(refund.get("wood", 0)), 0.0, "cancel returned the wood placement cost")


func test_defend_home_under_threat_uses_defend_stance_and_engages_incursion() -> void:
	var world: SkirmishWorld = await _create_world(&"ai_profile.aggressive_rusher")
	var tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(tc)
	if tc == null:
		return
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	var defenders: Array[SkirmishUnitEntity] = _spawn_army(world, ENEMY, 8, tc.global_position + Vector3(3.0, 0.0, 0.0))
	var intruders: Array[SkirmishUnitEntity] = _spawn_army(world, PLAYER, 7, tc.global_position + Vector3(6.0, 0.0, 0.0))
	var intruder_ids: Array[int] = []
	for unit: SkirmishUnitEntity in intruders:
		intruder_ids.append(unit.entity_id)
	assert_eq(defenders.size(), 8)
	assert_eq(intruder_ids.size(), 7)
	ai._elapsed = 8.0
	ai._refresh_strategic_plan()
	var plan: Dictionary = ai.get_last_plan()
	assert_greater(float(plan.get("threat_level", 0.0)), 0.6, "large incursion near Town Center raises assessed threat")
	assert_eq(plan.get("stance"), &"defend", "planner switches to defend under home threat")
	ai._run_attack_step()
	var engaging: int = 0
	for unit: SkirmishUnitEntity in defenders:
		if not unit.is_alive():
			continue
		if unit.get_task() == SkirmishUnitEntity.TASK_ATTACK and intruder_ids.has(unit.get_task_target_id()):
			engaging += 1
	assert_greater(float(engaging), 0.0, "defenders receive public attack orders against the home intruders")


func test_deterministic_tactical_run_same_profile() -> void:
	var snapshots: Array[Dictionary] = []
	for run_index: int in range(2):
		var world: SkirmishWorld = await _create_world(&"ai_profile.aggressive_rusher")
		var tc: BuildingEntity = _town_center(world, ENEMY)
		assert_not_null(tc)
		if tc == null:
			return
		_spawn_army(world, ENEMY, 2, tc.global_position + Vector3(3.2, 0.0, 0.0))
		var player_tc: BuildingEntity = _town_center(world, PLAYER)
		_spawn_army(world, PLAYER, 1, player_tc.global_position + Vector3(-3.2, 0.0, 0.0))
		_advance(world, 12.0)
		var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
		assert_not_null(ai)
		if ai == null:
			return
		var plan: Dictionary = ai.get_last_plan()
		var worker_tasks: Array = []
		for unit: SkirmishUnitEntity in world.get_units(ENEMY):
			if unit.is_worker():
				worker_tasks.append([unit.get_specialization(), unit.get_worker_task()])
		snapshots.append({
			"resources": world.get_player_resources(ENEMY),
			"profile": plan.get("profile_id"),
			"stance": plan.get("stance"),
			"reasons": plan.get("reasons"),
			"threat": plan.get("threat_level"),
			"worker_tasks": worker_tasks,
			"army": ai._army_fighter_ids().size(),
		})
	assert_eq(snapshots.size(), 2)
	if snapshots.size() == 2:
		assert_eq(snapshots[0], snapshots[1], "identical profile/world runs produce identical tactical snapshots")
