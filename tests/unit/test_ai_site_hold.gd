extends "res://tests/framework/test_case.gd"
## Deterministic AI capture-site hold / anti-ping-pong tests (pure rules and a
## real headless SkirmishWorld controller flow).

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func test_site_mission_selection_holds_owned_site_with_hysteresis() -> void:
	var own_site: Dictionary = {
		"site_id": &"site.a", "position": Vector3(0.0, 0.0, 40.0),
		"owner_team": 1, "capturing_team": 0, "contested": false,
	}
	var enemy_site: Dictionary = {
		"site_id": &"site.b", "position": Vector3(0.0, 0.0, 5.0),
		"owner_team": 2, "capturing_team": 0, "contested": false,
	}
	var sites: Array = [own_site, enemy_site]
	# Without a current target the closer enemy site (priority 4) wins over the
	# owned guard post (priority 3.5).
	var fresh: Dictionary = AiTacticsRules.select_site_mission(
		sites, 1, Vector3.ZERO, 2, 0.0, false, &"", 2, 0.5, true
	)
	assert_eq(fresh.get("site_id", &""), &"site.b", "fresh mission contests enemy site")
	assert_eq(fresh.get("mode", &""), &"contest")
	# With the owned site as current, the sticky margin (4.25 > 4.0) keeps the
	# squad guarding it instead of thrashing to the enemy site.
	var held: Dictionary = AiTacticsRules.select_site_mission(
		sites, 1, Vector3.ZERO, 2, 0.0, false, &"site.a", 2, 0.5, true
	)
	assert_eq(held.get("site_id", &""), &"site.a", "current owned site is sticky")
	assert_eq(held.get("mode", &""), &"hold")
	assert_almost_eq(float(held.get("priority", 0.0)), AiTacticsRules.SITE_HOLD_PRIORITY, 0.001)
	# Contested own site ranks priority 5 and flips the same site to defend mode.
	var contested_site: Dictionary = own_site.duplicate(true)
	contested_site["contested"] = true
	contested_site["capturing_team"] = 2
	var defend: Dictionary = AiTacticsRules.select_site_mission(
		[contested_site, enemy_site], 1, Vector3.ZERO, 2, 0.0, false, &"site.a", 2, 0.5, true
	)
	assert_eq(defend.get("site_id", &""), &"site.a")
	assert_eq(defend.get("mode", &""), &"defend")
	# Safety gates: retreating, early age and real home threat block mission.
	assert_true(AiTacticsRules.select_site_mission(
		sites, 1, Vector3.ZERO, 2, 0.0, true, &"site.a"
	).is_empty(), "retreating blocks site mission")
	assert_true(AiTacticsRules.select_site_mission(
		sites, 1, Vector3.ZERO, 1, 0.0, false, &"site.a"
	).is_empty(), "early age blocks site mission")
	assert_true(AiTacticsRules.select_site_mission(
		sites, 1, Vector3.ZERO, 2, 0.5, false, &"site.a"
	).is_empty(), "home threat blocks site mission")
	# Hold disabled (legacy contest-only behavior) skips owned sites.
	var no_hold: Dictionary = AiTacticsRules.select_site_mission(
		[own_site], 1, Vector3.ZERO, 2, 0.0, false, &"", 2, 0.5, false
	)
	assert_true(no_hold.is_empty(), "hold_owned=false skips owned site")
	# Legacy select_contest_site keeps ignoring owned uncontested sites.
	var legacy: Dictionary = AiTacticsRules.select_contest_site(
		[own_site], 1, Vector3.ZERO, 2, 0.0, false
	)
	assert_true(legacy.is_empty(), "select_contest_site still ignores owned safe site")


func test_home_defense_hysteresis_requires_real_hotspot() -> void:
	# Global threat near a distant site squad with no home hotspot never recalls.
	assert_false(AiTacticsRules.should_hold_home_defense(true, false, 0.95, 0.5, false))
	assert_false(AiTacticsRules.should_hold_home_defense(true, false, 0.95, 0.5, true))
	# Entry needs home-hotspot threshold; a planner DEFEND stance caused by a
	# distant fight plus a tiny home hotspot must not recall the squad.
	assert_false(AiTacticsRules.should_hold_home_defense(false, true, 0.49, 0.5, false))
	assert_true(AiTacticsRules.should_hold_home_defense(false, true, 0.5, 0.5, false))
	assert_false(AiTacticsRules.should_hold_home_defense(true, true, 0.1, 0.5, false))
	assert_false(AiTacticsRules.should_hold_home_defense(true, true, 0.0, 0.5, false))
	# Staying has a lower release floor around the threshold.
	assert_true(AiTacticsRules.should_hold_home_defense(false, true, 0.3, 0.5, true))
	assert_true(AiTacticsRules.should_hold_home_defense(false, true, 0.25, 0.5, true))
	assert_false(AiTacticsRules.should_hold_home_defense(false, true, 0.2, 0.5, true))
	assert_false(AiTacticsRules.should_hold_home_defense(true, true, 0.1, 0.5, true))


func test_site_hold_and_guard_radii() -> void:
	assert_almost_eq(AiTacticsRules.site_hold_radius(5.0), 3.0, 0.001)
	assert_almost_eq(AiTacticsRules.site_hold_radius(0.1), 0.3, 0.001)
	assert_almost_eq(AiTacticsRules.site_guard_engage_radius(5.0), 10.0, 0.001)
	assert_almost_eq(AiTacticsRules.site_guard_engage_radius(1.0), 9.0, 0.001)


func _make_world() -> SkirmishWorld:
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
	world.name = "AiSiteHoldWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": true,
		"starting_age_id": "age.feudal",
	})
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


func _far_open_spot(world: SkirmishWorld, home: Vector3, enemy_home: Vector3) -> Vector3:
	for ring: int in range(34, 60):
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = home.x + cos(angle) * float(ring)
			var z: float = home.z + sin(angle) * float(ring)
			if not world.get_bounds().grow(-6.0).has_point(Vector2(x, z)):
				continue
			if Vector2(x - enemy_home.x, z - enemy_home.z).length() < 20.0:
				continue
			if world.is_position_blocked_for_unit(x, z, 4.0, &"land"):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func _spawn_ai_fighters(world: SkirmishWorld, home: Vector3) -> Array[SkirmishUnitEntity]:
	var militia: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world._unit_entities:
		if unit.owner_player_id == 2 and not unit.is_worker() and not unit.is_naval() and unit.is_alive():
			militia.append(unit)
	for _index: int in range(3 - militia.size()):
		var spot: Vector3 = _open_spot_near(world, home, 6.0, 16.0)
		assert_true(spot.is_finite(), "found open spawn spot near home")
		if not spot.is_finite():
			break
		var spawned: SkirmishUnitEntity = world._spawn_unit(2, &"unit.militia", spot)
		assert_not_null(spawned, "spawned extra AI militia")
		if spawned != null:
			militia.append(spawned)
	return militia


func _set_plan(controller: SkirmishAiController, stance: StringName, threat: float) -> void:
	controller._last_plan = {
		"stance": stance, "threat_level": threat,
		"attack": stance == StrategicPlanner.STANCE_ATTACK,
		"defend": stance == StrategicPlanner.STANCE_DEFEND,
		"retreat": stance == StrategicPlanner.STANCE_RETREAT,
	}


func _tick_attack(controller: SkirmishAiController) -> void:
	controller._invalidate_world_cache()
	controller._run_attack_step()


func test_ai_holds_captured_site_and_never_ping_pongs_home() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_not_null(controller, "AI controller exists for player 2")
	if controller == null:
		return
	var home: Vector3 = controller._get_own_town_center_position()
	var p1_tc: BuildingEntity = null
	for building: BuildingEntity in world._building_entities:
		if building.owner_player_id == 1 and building.definition != null \
				and building.definition.building_id == &"building.town_center":
			p1_tc = building
			break
	var enemy_home: Vector3 = p1_tc.global_position if p1_tc != null else Vector3.ZERO
	var site_pos: Vector3 = _far_open_spot(world, home, enemy_home)
	assert_true(site_pos.is_finite(), "found far open capture site spot")
	if not site_pos.is_finite():
		return
	world._territory_service.configure(world, true, {})
	var definition: CaptureSiteDefinition = world._territory_service.get_definitions()[0]
	assert_not_null(definition, "registry capture site definition exists")
	if definition == null:
		return
	var site_id: StringName = definition.site_id
	assert_true(world._territory_service.add_site(definition, site_pos, 0), "test site added")
	var militia: Array[SkirmishUnitEntity] = _spawn_ai_fighters(world, home)
	assert_eq(militia.size(), 3, "three AI fighters available for the site squad")
	controller._elapsed = 300.0
	controller._assault_engaged = false
	controller._home_defending = false
	controller._last_threat_evaluation = {"threat_level": 0.0, "hotspots": []}
	_set_plan(controller, StrategicPlanner.STANCE_BUILD_UP, 0.0)
	_tick_attack(controller)
	assert_eq(controller._site_target_site_id, site_id, "neutral site chosen")
	for unit: SkirmishUnitEntity in militia:
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_MOVE, "fighter ordered to site")
		assert_almost_eq(unit.get_move_target().x, site_pos.x, 1.5, "move target x is site")
		assert_almost_eq(unit.get_move_target().z, site_pos.z, 1.5, "move target z is site")
	# Simulate arrival and real territory capture at the site.
	for unit: SkirmishUnitEntity in militia:
		unit.global_position = Vector3(site_pos.x, world.get_land_ground_y(site_pos.x, site_pos.z), site_pos.z)
	for _tick: int in range(40):
		world._territory_service.tick(0.1)
	var snapshot: Dictionary = world.get_capture_site(site_id)
	assert_eq(int(snapshot.get("owner_team", 0)), 2, "site captured by AI team")
	# Old bug: global threat from combat near the distant site + planner DEFEND
	# recalled the whole squad to the Town Center. Threat hotspots near the site
	# are not home hotspots, so the squad must hold the captured site.
	var site_hotspot: Dictionary = {
		"position": site_pos, "threat": 0.9, "enemy_ids": [],
	}
	controller._last_threat_evaluation = {"threat_level": 0.9, "hotspots": [site_hotspot]}
	_set_plan(controller, StrategicPlanner.STANCE_DEFEND, 0.9)
	for tick_index: int in range(8):
		var stance: StringName = (
			StrategicPlanner.STANCE_DEFEND if tick_index % 2 == 0 else StrategicPlanner.STANCE_ATTACK
		)
		_set_plan(controller, stance, 0.9 if tick_index % 2 == 0 else 0.05)
		var hotspot_now: Dictionary = site_hotspot if tick_index % 2 == 0 else {}
		controller._last_threat_evaluation = {
			"threat_level": float(controller._last_plan["threat_level"]),
			"hotspots": [hotspot_now] if not hotspot_now.is_empty() else [],
		}
		_tick_attack(controller)
		assert_eq(controller._site_target_site_id, site_id, "site mission kept")
		assert_false(controller._home_defending, "no phantom home defense")
		for unit: SkirmishUnitEntity in militia:
			if unit.get_task() != SkirmishUnitEntity.TASK_MOVE:
				continue
			var target: Vector3 = unit.get_move_target()
			var to_home: float = Vector2(target.x - home.x, target.z - home.z).length()
			assert_greater(to_home, 12.0, "held squad never ordered home")
	# A hostile near the captured site is engaged from the site post.
	var enemy_spot := Vector3(site_pos.x + 3.0, 0.0, site_pos.z)
	enemy_spot.y = world.get_land_ground_y(enemy_spot.x, enemy_spot.z)
	var enemy: SkirmishUnitEntity = world._spawn_unit(1, &"unit.militia", enemy_spot)
	assert_not_null(enemy, "spawned hostile near site")
	if enemy != null:
		_set_plan(controller, StrategicPlanner.STANCE_BUILD_UP, 0.2)
		controller._last_threat_evaluation = {"threat_level": 0.2, "hotspots": []}
		_tick_attack(controller)
		var attacking: int = 0
		for unit: SkirmishUnitEntity in militia:
			if unit.get_task() == SkirmishUnitEntity.TASK_ATTACK \
					and unit.get_task_target_id() == enemy.entity_id:
				attacking += 1
		assert_greater(float(attacking), 0.0, "site guard attacks nearby hostile")
	# Genuine home incursion still recalls the squad to the home hotspot.
	var home_hotspot: Dictionary = {
		"position": home + Vector3(5.0, 0.0, 0.0), "threat": 0.9, "enemy_ids": [],
	}
	controller._last_threat_evaluation = {"threat_level": 0.9, "hotspots": [home_hotspot]}
	_set_plan(controller, StrategicPlanner.STANCE_DEFEND, 0.9)
	_tick_attack(controller)
	assert_true(controller._home_defending, "real home threat latches home defense")
	var home_defend_point: Vector3 = home_hotspot["position"] as Vector3
	for unit: SkirmishUnitEntity in militia:
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_MOVE, "recalled to defend home")
		var to_defend: float = Vector2(
			unit.get_move_target().x - home_defend_point.x,
			unit.get_move_target().z - home_defend_point.z
		).length()
		assert_less_equal(to_defend, 3.0, "defend point is the home hotspot")
	# Once the home hotspot clears, the squad returns to its owned site guard
	# post instead of staying parked at home.
	if enemy != null:
		enemy.global_position += Vector3(60.0, 0.0, 0.0)
	controller._last_threat_evaluation = {"threat_level": 0.0, "hotspots": []}
	_set_plan(controller, StrategicPlanner.STANCE_BUILD_UP, 0.0)
	_tick_attack(controller)
	assert_false(controller._home_defending, "home defense releases when safe")
	assert_eq(controller._site_target_site_id, site_id, "site mission restored")
	for unit: SkirmishUnitEntity in militia:
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_MOVE, "guard returns to site post")
		var to_site: float = Vector2(
			unit.get_move_target().x - site_pos.x, unit.get_move_target().z - site_pos.z
		).length()
		assert_less_equal(to_site, 1.5, "guard post is the owned capture site")
