extends "res://tests/framework/test_case.gd"
## Tur 3: territory anti-snowball rules and AI capture-site crisis mode
## (hostile >=350 score or 2+ sites => freeze construction, 60% force to site).

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const BuildingVisualHydration = preload("res://scripts/presentation/buildings/building_visual_hydration.gd")

class HydrationStub:
	extends RefCounted
	var _visual_hydration_queued: bool = false
	var hydrated: int = 0

	func _hydrate_pending_visual() -> void:
		_visual_hydration_queued = false
		hydrated += 1


func test_anti_snowball_leader_score_rate_and_capture_bonus() -> void:
	var scores: Dictionary = {1: 460.0, 2: 300.0}
	assert_eq(TerritoryRules.leading_team(scores, [1, 2] as Array[int]), 1, "strict leader >=450")
	assert_eq(
		TerritoryRules.leading_team({1: 449.0, 2: 100.0} as Dictionary, [1, 2] as Array[int]), 0,
		"below 450 no leader penalty"
	)
	assert_eq(
		TerritoryRules.leading_team({1: 460.0, 2: 460.0} as Dictionary, [1, 2] as Array[int]), 0,
		"tied top not penalized"
	)
	assert_almost_eq(
		TerritoryRules.site_score_rate_for(1.35, 1, scores, [1, 2] as Array[int]),
		1.35 * 0.75, 0.0001, "leader site rate 1.35 -> ~1.0125"
	)
	assert_almost_eq(
		TerritoryRules.site_score_rate_for(1.35, 2, scores, [1, 2] as Array[int]),
		1.35, 0.0001, "trailing site rate unchanged"
	)
	assert_almost_eq(
		TerritoryRules.site_capture_bonus_for(2, 1, scores, [1, 2] as Array[int]),
		1.25, 0.0001, "trailing team captures leader site 25% faster"
	)
	assert_almost_eq(
		TerritoryRules.site_capture_bonus_for(1, 2, scores, [1, 2] as Array[int]),
		1.0, 0.0001, "no bonus against non-leader"
	)


func test_step_site_applies_capture_bonus() -> void:
	var definition: CaptureSiteDefinition = load("res://data/territory/crossroads.tres") as CaptureSiteDefinition
	assert_not_null(definition, "crossroads definition loads")
	if definition == null:
		return
	var state: Dictionary = TerritoryRules.make_state(Vector3.ZERO, 1)
	var normal: Dictionary = TerritoryRules.step_site(state, definition, {2: 1}, 1.0)
	var boosted: Dictionary = TerritoryRules.step_site(state, definition, {2: 1}, 1.0, {2: 1.25})
	var normal_progress: float = float(normal.get("progress", 0.0))
	var boosted_progress: float = float(boosted.get("progress", 0.0))
	assert_almost_eq(boosted_progress, normal_progress * 1.25, 0.0001, "capture speed bonus scales progress")


func test_site_crisis_rules_thresholds_and_selection() -> void:
	var sites: Array = [
		{"site_id": &"site.a", "position": Vector3(10, 0, 0), "owner_team": 0},
		{"site_id": &"site.b", "position": Vector3(40, 0, 0), "owner_team": 2},
		{"site_id": &"site.c", "position": Vector3(20, 0, 0), "owner_team": 2},
		{"site_id": &"site.d", "position": Vector3(5, 0, 0), "owner_team": 1},
	]
	var one_enemy_site: Array = [
		{"site_id": &"site.a", "position": Vector3(10, 0, 0), "owner_team": 0},
		{"site_id": &"site.b", "position": Vector3(40, 0, 0), "owner_team": 2},
	]
	assert_false(AiSiteCrisisRules.is_crisis(one_enemy_site, [2] as Array[int], {2: 349.9}), "score below 350")
	assert_true(AiSiteCrisisRules.is_crisis(one_enemy_site, [2] as Array[int], {2: 350.0}), "score 350 triggers")
	assert_true(AiSiteCrisisRules.is_crisis(sites, [2] as Array[int], {}), "2+ enemy sites trigger")
	assert_false(AiSiteCrisisRules.is_crisis(sites, [3] as Array[int], {3: 0.0}), "unrelated hostile no crisis")
	var target: Dictionary = AiSiteCrisisRules.select_crisis_site(
		sites, 1, [2] as Array[int], Vector3.ZERO
	)
	assert_eq(target.get("site_id", &""), &"site.c", "nearest enemy-owned site preferred over neutral")
	assert_eq(AiSiteCrisisRules.crisis_squad_size(10), 6, "60% of 10 fighters")
	assert_eq(AiSiteCrisisRules.crisis_squad_size(4), 3, "60% rounds up")
	assert_eq(AiSiteCrisisRules.crisis_squad_size(1), 1, "one fighter still sends one")
	assert_eq(AiSiteCrisisRules.crisis_squad_size(0), 0, "no fighters no squad")


func test_hydration_queue_processes_at_most_one_building_per_frame() -> void:
	BuildingVisualHydration.clear()
	var first := HydrationStub.new()
	var second := HydrationStub.new()
	BuildingVisualHydration.enqueue(first)
	BuildingVisualHydration.enqueue(second)
	assert_eq(BuildingVisualHydration.pending_count(), 2, "two buildings queued")
	assert_eq(BuildingVisualHydration.process_budget(1000000), 1, "one building per frame")
	assert_eq(first.hydrated, 1, "first hydrated")
	assert_eq(second.hydrated, 0, "second waits for next frame")
	assert_eq(BuildingVisualHydration.pending_count(), 1, "one pending remains")
	assert_eq(BuildingVisualHydration.process_budget(1000000), 1, "second frame hydrates next")
	assert_eq(second.hydrated, 1, "second hydrated")
	BuildingVisualHydration.clear()
	assert_eq(AiPlacementPlanner.MAX_CANDIDATES_PER_SCAN, 28, "placement candidate cap")
	assert_almost_eq(AiPlacementPlanner.FAILED_RETRY_SECONDS, 2.5, 0.0001, "75-tick failure cooldown")


func _make_world() -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "Tur3SiteCrisisWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": true,
		"starting_age_id": "age.feudal",
	}, null, &"ai_profile.aggressive_rusher")
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _open_spot_near(world: SkirmishWorld, origin: Vector3, min_radius: float, max_radius: float) -> Vector3:
	for ring: int in range(int(ceil(min_radius)), int(ceil(max_radius)) + 1):
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = origin.x + cos(angle) * float(ring)
			var z: float = origin.z + sin(angle) * float(ring)
			if not world.get_bounds().grow(-3.0).has_point(Vector2(x, z)):
				continue
			if world.is_position_blocked_for_unit(x, z, 1.5, &"land"):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func test_ai_crisis_sends_60_percent_squad_and_freezes_builds() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_not_null(controller, "AI controller exists")
	if controller == null:
		return
	var sites: Array[Dictionary] = world.get_capture_sites()
	if sites.is_empty():
		var defs: Array[CaptureSiteDefinition] = world._territory_service.get_definitions()
		world._territory_service.add_site(defs[0], Vector3(20, 0, 20), 0)
		sites = world.get_capture_sites()
	assert_false(sites.is_empty(), "capture site available")
	if sites.is_empty():
		return
	var site_id: StringName = sites[0].get("site_id", &"") as StringName
	var site_position: Vector3 = sites[0].get("position", Vector3.ZERO) as Vector3
	var hostile_team: int = world.get_player_team(1)
	world._territory_service._sites[site_id]["owner_team"] = hostile_team
	world._territory_service.add_team_score(hostile_team, 360.0)
	var home: Vector3 = controller._get_own_town_center_position()
	var fighters: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(2):
		if unit.is_alive() and not unit.is_worker() and not unit.is_naval():
			fighters.append(unit)
	while fighters.size() < 5:
		var spot: Vector3 = _open_spot_near(world, home, 6.0, 16.0)
		if not spot.is_finite():
			break
		var spawned: SkirmishUnitEntity = world._spawn_unit(2, &"unit.militia", spot)
		if spawned == null:
			break
		fighters.append(spawned)
	assert_eq(fighters.size(), 5, "five AI fighters available")
	controller._elapsed = 300.0
	controller._assault_engaged = false
	controller._home_defending = false
	controller._last_threat_evaluation = {"threat_level": 0.0, "hotspots": []}
	controller._last_plan = {
		"stance": StrategicPlanner.STANCE_BUILD_UP, "threat_level": 0.0,
		"attack": false, "defend": false, "retreat": false,
	}
	controller._invalidate_world_cache()
	controller._run_attack_step()
	assert_true(controller._site_crisis_mode, "crisis mode triggered by 350 enemy score")
	assert_eq(controller._site_crisis_site_id, site_id, "crisis target set")
	var ordered: int = 0
	for unit2: SkirmishUnitEntity in fighters:
		if unit2.get_task() == SkirmishUnitEntity.TASK_MOVE:
			var dist: float = Vector2(
				unit2.get_move_target().x - site_position.x,
				unit2.get_move_target().z - site_position.z
			).length()
			if dist <= 3.0:
				ordered += 1
	assert_greater(float(ordered), 0.0, "at least one crisis task force ordered to site")
	assert_true(ordered >= AiSiteCrisisRules.crisis_squad_size(5) - 1, "60% squad directed toward site")
	var buildings_before: int = world.get_buildings(2).size()
	for _index: int in range(3):
		controller._invalidate_world_cache()
		controller._strategy_director.stage_build()
	assert_eq(world.get_buildings(2).size(), buildings_before, "crisis freezes new construction")
