extends "res://tests/framework/test_case.gd"
## Tur 2 AI tactics: threat vector memory + counter score, muster/cohesive
## advance, two-layer assault slots, local power retreat, hero emergency
## thresholds and honour-free difficulty profile axes.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func test_muster_gate_requires_75_percent_and_base_defense_cancels() -> void:
	assert_true(AiTacticsRules.should_hold_muster(74.0, 100.0, false), "below 75% holds")
	assert_false(AiTacticsRules.should_hold_muster(75.0, 100.0, false), "75% advances")
	assert_false(AiTacticsRules.should_hold_muster(10.0, 100.0, true), "base under attack cancels muster")
	assert_false(AiTacticsRules.should_hold_muster(10.0, 0.0, false), "no target power never holds")


func test_cohesive_marchers_hold_fast_units_to_slowest_pace() -> void:
	var entries: Array[Dictionary] = [
		{"entity_id": 1, "position": Vector3(0, 0, 20), "move_speed": 3.0},
		{"entity_id": 2, "position": Vector3(0, 0, 10), "move_speed": 6.0},
		{"entity_id": 3, "position": Vector3(0, 0, 19), "move_speed": 3.2},
	]
	assert_almost_eq(AiTacticsRules.group_speed_cap(entries), 3.0, 0.0001)
	var movers: Array[int] = AiTacticsRules.cohesive_marchers(entries, Vector3.ZERO)
	assert_true(movers.has(1), "slowest advances")
	assert_true(movers.has(3), "nearby unit advances")
	assert_false(movers.has(2), "fast unit far ahead waits for the pack")
	entries[1]["position"] = Vector3(0, 0, 16.0)
	var movers2: Array[int] = AiTacticsRules.cohesive_marchers(entries, Vector3.ZERO)
	assert_true(movers2.has(2), "fast unit moves once inside allowed lead")
	# A distant reinforcement cluster advances independently while the front
	# cluster keeps its own cohesion.
	entries[1]["position"] = Vector3(0, 0, 10.0)
	entries.append({"entity_id": 4, "position": Vector3(0, 0, 80.0), "move_speed": 4.0})
	var movers3: Array[int] = AiTacticsRules.cohesive_marchers(entries, Vector3.ZERO)
	assert_true(movers3.has(1), "front slow unit keeps moving despite distant reinforcement")
	assert_false(movers3.has(2), "front fast unit still waits inside its cluster")
	assert_true(movers3.has(4), "distant reinforcement advances toward the target")
	assert_eq(AiTacticsRules.cohesive_marchers([], Vector3.ZERO), [] as Array[int])


func test_assault_slots_place_ranged_and_siege_4_5m_behind_melee() -> void:
	var entries: Array[Dictionary] = [
		{"entity_id": 1, "role": &"infantry"},
		{"entity_id": 2, "role": &"cavalry"},
		{"entity_id": 3, "role": &"ranged"},
		{"entity_id": 4, "role": &"siege"},
	]
	var target := Vector3(0, 0, 0)
	var facing := Vector3(0, 0, 1)
	var slots: Dictionary = AiTacticsRules.assault_slots(entries, target, facing)
	assert_eq(slots.size(), 4, "all entries receive slots")
	var front_z: float = (slots[1] as Vector3).z
	assert_almost_eq(front_z, -AiTacticsRules.ASSAULT_FRONT_STANDOFF, 0.0001)
	assert_almost_eq((slots[2] as Vector3).z, front_z, 0.0001, "melee shares front rank")
	assert_almost_eq(
		(slots[3] as Vector3).z, front_z - AiTacticsRules.ASSAULT_REAR_OFFSET, 0.0001,
		"ranged sits 4.5 m behind melee"
	)
	assert_almost_eq(
		(slots[4] as Vector3).z, (slots[3] as Vector3).z, 0.0001, "siege shares rear rank"
	)
	var melee_a: Vector3 = slots[1] as Vector3
	var melee_b: Vector3 = slots[2] as Vector3
	var rear_a: Vector3 = slots[3] as Vector3
	var rear_b: Vector3 = slots[4] as Vector3
	assert_greater(absf(melee_a.x - melee_b.x), 0.5, "melee line spreads laterally")
	assert_almost_eq(melee_a.x, -melee_b.x, 0.0001, "melee slots symmetric")
	assert_greater(absf(rear_a.x - rear_b.x), 0.5, "rear line spreads laterally")
	assert_almost_eq(rear_a.x, -rear_b.x, 0.0001, "rear slots symmetric")


func test_local_power_retreat_and_shelter_picker() -> void:
	var own: Array[Dictionary] = [{"health": 100.0, "attack_damage": 10.0, "attack_interval": 1.0}]
	var enemy_strong: Array[Dictionary] = [{"health": 100.0, "attack_damage": 20.0, "attack_interval": 1.0}]
	var enemy_weak: Array[Dictionary] = [{"health": 100.0, "attack_damage": 5.0, "attack_interval": 1.0}]
	assert_almost_eq(AiTacticsRules.local_power_ratio(own, enemy_strong), 0.5, 0.0001)
	assert_true(AiTacticsRules.should_local_power_retreat(own, enemy_strong, true, true), "0.5 < 0.65 retreats")
	assert_false(AiTacticsRules.should_local_power_retreat(own, enemy_strong, false, true), "needs nearby shelter")
	assert_false(AiTacticsRules.should_local_power_retreat(own, enemy_strong, true, false), "disabled for Easy/Normal")
	assert_false(AiTacticsRules.should_local_power_retreat(own, enemy_weak, true, true), "winning ratio holds")
	var buildings: Array[Dictionary] = [
		{"entity_id": 1, "building_id": &"building.watchtower", "position": Vector3(40, 0, 0), "constructed": true, "alive": true},
		{"entity_id": 2, "building_id": &"building.watchtower", "position": Vector3(12, 0, 0), "constructed": true, "alive": true},
		{"entity_id": 3, "building_id": &"building.town_center", "position": Vector3(8, 0, 0), "constructed": false, "alive": true},
		{"entity_id": 4, "building_id": &"building.house", "position": Vector3(2, 0, 0), "constructed": true, "alive": true},
	]
	var shelter: Dictionary = AiTacticsRules.pick_retreat_shelter(buildings, Vector3.ZERO, 25.0)
	assert_eq(int(shelter.get("entity_id", 0)), 2, "nearest completed tower inside 25 m wins")
	assert_true(AiTacticsRules.pick_retreat_shelter(buildings, Vector3(100, 0, 0), 25.0).is_empty(), "outside radius none")


func test_hero_emergency_thresholds() -> void:
	assert_true(AiTacticsRules.should_hero_emergency(0.24, false), "below 25% without relic")
	assert_false(AiTacticsRules.should_hero_emergency(0.26, false), "26% no relic safe")
	assert_true(AiTacticsRules.should_hero_emergency(0.38, true), "below 40% with relic")
	assert_false(AiTacticsRules.should_hero_emergency(0.41, true), "41% with relic safe")
	assert_false(AiTacticsRules.should_hero_emergency(0.0, true), "dead hero not emergency")


func test_threat_vector_memory_window_and_weighted_ratios() -> void:
	var entries: Array[Dictionary] = []
	for index: int in range(6):
		entries.append({"entity_id": index + 1, "role": &"cavalry", "weight": 1.0})
	for index2: int in range(4):
		entries.append({"entity_id": index2 + 100, "role": &"ranged", "weight": 1.0})
	entries.append({"entity_id": 200, "role": &"infantry", "armor_type": &"heavy", "weight": 10.0})
	var memory: Dictionary = AiThreatVectorRules.update_memory({}, entries, 10.0)
	var ratios: Dictionary = AiThreatVectorRules.compute_ratios(memory, 10.0)
	assert_almost_eq(float(ratios.get(&"enemy_cav", 0.0)), 6.0 / 20.0, 0.0001, "cav share weighted")
	assert_almost_eq(float(ratios.get(&"enemy_ranged", 0.0)), 4.0 / 20.0, 0.0001)
	assert_almost_eq(float(ratios.get(&"enemy_heavy", 0.0)), 10.0 / 20.0, 0.0001)
	assert_eq(int(ratios.get("observed_count", 0)), 11)
	assert_eq(AiThreatVectorRules.dominant_category(ratios, 0.5), &"enemy_heavy")
	var retained: Dictionary = AiThreatVectorRules.compute_ratios(memory, 40.0)
	assert_eq(int(retained.get("observed_count", 0)), 11, "still remembered at exactly 30 s")
	var expired: Dictionary = AiThreatVectorRules.compute_ratios(memory, 40.1)
	assert_eq(int(expired.get("observed_count", 0)), 0, "expired after 30 s")
	assert_almost_eq(float(expired.get(&"enemy_cav", 0.0)), 0.0, 0.0001)
	var pruned: Dictionary = AiThreatVectorRules.update_memory(memory, [], 40.1)
	assert_true(pruned.is_empty(), "update_memory prunes stale records")


func test_threat_sync_memory_matches_update_memory() -> void:
	var first: Array[Dictionary] = [
		{"entity_id": 1, "role": &"cavalry", "value": 60.0, "health_ratio": 0.5},
		{"entity_id": 2, "role": &"ranged", "value": 50.0, "health_ratio": 1.0},
		{"entity_id": 3, "role": &"infantry", "weight": 4.0},
		{"entity_id": 4, "role": &"infantry"},
	]
	var expected: Dictionary = AiThreatVectorRules.update_memory({}, first, 10.0)
	var actual: Dictionary = {}
	AiThreatVectorRules.sync_memory(actual, first, 10.0)
	assert_eq(actual, expected, "fresh sync matches fresh update")
	var second: Array[Dictionary] = [
		{"entity_id": 2, "role": &"ranged", "value": 70.0, "health_ratio": 0.8},
		{"entity_id": 5, "armor_type": &"heavy", "weight": 3.0},
	]
	expected = AiThreatVectorRules.update_memory(expected, second, 20.0)
	AiThreatVectorRules.sync_memory(actual, second, 20.0)
	assert_eq(actual, expected, "refresh updates records in place")
	var third: Array[Dictionary] = [
		{"entity_id": 6, "role": &"siege", "weight": 2.0},
	]
	expected = AiThreatVectorRules.update_memory(expected, third, 45.0)
	AiThreatVectorRules.sync_memory(actual, third, 45.0)
	assert_eq(actual, expected, "stale records pruned with window")
	var expected_ratios: Dictionary = AiThreatVectorRules.compute_ratios(expected, 45.0)
	var actual_ratios: Dictionary = AiThreatVectorRules.compute_ratios(actual, 45.0)
	assert_almost_eq(
		float(actual_ratios[&"enemy_siege"]),
		float(expected_ratios[&"enemy_siege"]),
		0.0001,
		"ratios match after in-place sync"
	)


func test_counter_production_threat_vector_score_formula() -> void:
	var spearman: Dictionary = {&"unit_id": &"unit.spearman", &"role": &"infantry"}
	var archer: Dictionary = {&"unit_id": &"unit.archer", &"role": &"ranged"}
	var crossbow: Dictionary = {&"unit_id": &"unit.crossbowman", &"role": &"ranged"}
	var cav_vector: Dictionary = {&"enemy_cav": 0.6, &"enemy_ranged": 0.2, &"enemy_siege": 0.0, &"enemy_heavy": 0.0}
	var heavy_vector: Dictionary = {&"enemy_cav": 0.0, &"enemy_ranged": 0.0, &"enemy_siege": 0.0, &"enemy_heavy": 0.8}
	var spearman_ratio: float = CounterProduction.threat_vector_match_ratio(
		CounterProduction._normalize_candidate(spearman, CounterProduction._default_definitions()),
		cav_vector
	)
	assert_almost_eq(spearman_ratio, 0.6, 0.0001, "spearman matches cavalry ratio")
	assert_almost_eq(
		CounterProduction.threat_vector_score_multiplier(
			CounterProduction._normalize_candidate(spearman, CounterProduction._default_definitions()),
			cav_vector
		),
		1.0 + 1.5 * 0.6, 0.0001, "1.9x production score"
	)
	var crossbow_info: Dictionary = CounterProduction._normalize_candidate(
		crossbow, CounterProduction._default_definitions()
	)
	assert_almost_eq(
		CounterProduction.threat_vector_match_ratio(crossbow_info, heavy_vector), 0.8, 0.0001,
		"crossbow matches heavy ratio"
	)
	assert_true(CounterProduction.threat_vector_dominant(cav_vector, 0.5), "60% > 50% dominant")
	assert_false(CounterProduction.threat_vector_dominant({&"enemy_cav": 0.5}, 0.5), "exactly 50% not dominant")
	var ranked: Array[Dictionary] = CounterProduction.rank_counters(
		[{&"unit_id": &"unit.cavalry", &"role": &"cavalry"}],
		[&"unit.spearman", &"unit.archer", &"unit.militia"],
		null, {"threat_vector": cav_vector}
	)
	assert_eq(ranked[0]["unit_id"], &"unit.spearman", "spearman ranks top against cavalry vector")
	assert_eq(ranked[1]["unit_id"], &"unit.archer", "archer beats plain militia vs cavalry vector")


func test_difficulty_axes_distinguish_easy_normal_and_hard_brutal() -> void:
	var easy: AiProfileDefinition = AiProfileCatalog.get_profile(&"ai_profile.turtle_defender")
	var normal: AiProfileDefinition = AiProfileCatalog.get_profile(&"ai_profile.economic_boomer")
	var hard: AiProfileDefinition = AiProfileCatalog.get_profile(&"ai_profile.aggressive_rusher")
	var brutal: AiProfileDefinition = AiProfileCatalog.get_profile(&"ai_profile.magic_arcane")
	for profile: AiProfileDefinition in [easy, normal]:
		assert_almost_eq(AiDifficultyRules.threat_scan_interval(profile), 5.0, 0.0001)
		assert_almost_eq(AiDifficultyRules.worker_balance_efficiency(profile), 0.75, 0.0001)
		assert_almost_eq(AiDifficultyRules.hero_skill_trigger_chance(profile), 0.5, 0.0001)
		assert_false(AiDifficultyRules.retreat_enabled(profile))
		assert_false(AiDifficultyRules.repair_enabled(profile))
	for profile2: AiProfileDefinition in [hard, brutal]:
		assert_almost_eq(AiDifficultyRules.threat_scan_interval(profile2), 1.5, 0.0001)
		assert_almost_eq(AiDifficultyRules.worker_balance_efficiency(profile2), 1.0, 0.0001)
		assert_almost_eq(AiDifficultyRules.hero_skill_trigger_chance(profile2), 1.0, 0.0001)
		assert_true(AiDifficultyRules.retreat_enabled(profile2))
		assert_true(AiDifficultyRules.repair_enabled(profile2))
	var config := AiRuntimeConfig.new()
	config.use_profile_difficulty_axes = false
	config.threat_scan_interval_seconds = 4.0
	config.worker_balance_efficiency = 0.5
	config.hero_skill_trigger_chance = 0.25
	config.retreat_enabled = false
	config.repair_enabled = true
	assert_almost_eq(AiDifficultyRules.threat_scan_interval(hard, config), 4.0, 0.0001)
	assert_almost_eq(AiDifficultyRules.worker_balance_efficiency(hard, config), 0.5, 0.0001)
	assert_almost_eq(AiDifficultyRules.hero_skill_trigger_chance(hard, config), 0.25, 0.0001)
	assert_false(AiDifficultyRules.retreat_enabled(hard, config))
	assert_true(AiDifficultyRules.repair_enabled(hard, config))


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
	world.name = "AiTur2TacticsWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
		"starting_age_id": "age.feudal",
	}, null, &"ai_profile.aggressive_rusher")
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
			if world.is_position_blocked_for_unit(x, z, 3.0, &"land"):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func test_threat_vector_drives_anti_cavalry_production_share() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_not_null(controller, "AI controller exists")
	if controller == null:
		return
	var home: Vector3 = controller._get_own_town_center_position()
	var inventory: ResourceInventory = world._economies[2] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 5000)
	for building_id: StringName in [&"building.barracks", &"building.archery_range"]:
		var spot: Vector3 = _open_spot(world, home, 8.0, 34.0)
		assert_true(spot.is_finite(), "found open building spot")
		if spot.is_finite():
			world._spawn_building(2, building_id, spot, true)
	controller._elapsed = 120.0
	controller._assault_engaged = false
	controller._last_threat_evaluation = {"threat_level": 0.0, "hotspots": []}
	controller._last_plan = {
		"stance": StrategicPlanner.STANCE_BUILD_UP, "threat_level": 0.0,
		"attack": false, "defend": false, "retreat": false,
	}
	controller._observed_enemy_entries = [{
		"entity_id": 5001, "unit_id": &"unit.cavalry", "role": &"cavalry",
		"value": 100.0, "health_ratio": 1.0,
	}]
	controller._threat_vector_memory = AiThreatVectorRules.update_memory(
		{}, controller._observed_enemy_entries, 120.0
	)
	controller._threat_vector_ratios = AiThreatVectorRules.compute_ratios(
		controller._threat_vector_memory, 120.0
	)
	assert_true(
		float(controller._threat_vector_ratios.get(&"enemy_cav", 0.0)) > 0.5,
		"cavalry threat vector dominant"
	)
	var trained: Array[StringName] = []
	for _cycle: int in range(5):
		controller._invalidate_world_cache()
		controller._try_train_units()
		for building: BuildingEntity in world.get_buildings(2):
			if building == null or building.definition == null:
				continue
			if building.definition.building_id in [&"building.barracks", &"building.archery_range"]:
				var queue: Array[StringName] = world.get_production_queue(building.entity_id)
				for unit_id: StringName in queue:
					trained.append(unit_id)
				world._production_service.clear(building.entity_id)
	assert_greater(float(trained.size()), 2.0, "trained multiple units")
	var anti_cavalry: int = 0
	for index: int in range(mini(trained.size(), 5)):
		var unit_id2: StringName = trained[index]
		if unit_id2 == &"unit.spearman" or unit_id2 == &"unit.pikeman" or unit_id2 == &"unit.halberdier":
			anti_cavalry += 1
	assert_greater(anti_cavalry, 2.0, "at least 3 of first 5 productions answer cavalry")


func test_battle_contact_matches_brute_force() -> void:
	var radius: float = 18.0
	var contact_sq: float = radius * radius
	var cell_size: float = radius * 0.7
	var grid: Dictionary = {}
	var blocks: Dictionary = {}
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 424242
	var own_points: Array[Vector3] = []
	for index: int in range(260):
		var cluster: Vector3 = Vector3(-40.0, 0.0, 25.0)
		if index > 160:
			cluster = Vector3(15.0, 0.0, -30.0)
		elif index > 80:
			cluster = Vector3(0.0, 0.0, 0.0)
		var point: Vector3 = cluster + Vector3(
			rng.randf_range(-26.0, 26.0), 0.0, rng.randf_range(-26.0, 26.0)
		)
		own_points.append(point)
		AiTacticsRules.add_battle_position(grid, blocks, point, cell_size)
	var checked: int = 0
	for index: int in range(320):
		var sample: Vector3 = Vector3(
			rng.randf_range(-70.0, 45.0), 0.0, rng.randf_range(-60.0, 55.0)
		)
		var expected: bool = false
		for own_point: Vector3 in own_points:
			var ox: float = own_point.x - sample.x
			var oz: float = own_point.z - sample.z
			if ox * ox + oz * oz <= contact_sq:
				expected = true
				break
		var actual: bool = AiTacticsRules.battle_contact(
			grid, blocks, sample, cell_size, contact_sq
		)
		assert_eq(actual, expected, "contact matches brute force at %s" % str(sample))
		checked += 1
	assert_eq(checked, 320, "all samples checked")
