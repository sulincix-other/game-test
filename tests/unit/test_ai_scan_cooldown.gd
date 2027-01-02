extends "res://tests/framework/test_case.gd"
## Deterministic AI scan cooldown tests: the shared minimum-interval scan gate,
## threat/plan refresh reuse between scans, placement failure retry backoff,
## maintenance scan throttle and ThreatAssessor world fast-path parity.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const ScanGateScript = preload("res://scripts/ai/ai_scan_gate.gd")


func _make_world(ai_enabled: bool) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiScanCooldownWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": true, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	return world


func test_scan_gate_enforces_minimum_interval() -> void:
	var gate: RefCounted = ScanGateScript.new()
	assert_true(gate.is_ready("threat", 0.0), "fresh key is ready")
	assert_almost_eq(gate.remaining("threat", 0.0), 0.0, 0.0001)
	assert_true(gate.try_begin("threat", 10.0, 2.0), "first scan allowed")
	assert_eq(gate.run_count("threat"), 1, "one recorded run")
	assert_false(gate.try_begin("threat", 11.5, 2.0), "repeated request inside cooldown blocked")
	assert_eq(gate.run_count("threat"), 1, "blocked request does not scan")
	assert_almost_eq(gate.remaining("threat", 11.5), 0.5, 0.0001)
	assert_false(gate.try_begin("threat", 11.999, 2.0), "still blocked before minimum")
	assert_true(gate.try_begin("threat", 12.0, 2.0), "allowed once minimum elapsed")
	assert_eq(gate.run_count("threat"), 2)
	assert_true(gate.try_begin("other_scan", 10.5, 2.0), "keys are independent")
	gate.extend("threat", 12.0, 5.0)
	assert_false(gate.try_begin("threat", 15.0, 2.0), "extended failure backoff blocks")
	assert_eq(gate.run_count("threat"), 2, "extend is not a run")
	assert_true(gate.try_begin("threat", 17.0, 2.0), "allowed after extended cooldown")
	gate.record_run("forced", 3.0, 1.0)
	assert_eq(gate.run_count("forced"), 1, "forced run counted")
	gate.reset()
	assert_eq(gate.run_count("threat"), 0, "reset clears counters")
	assert_true(gate.is_ready("threat", 0.0), "reset clears cooldowns")


func test_threat_scan_reuses_cached_evaluation_inside_cooldown() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	controller._elapsed = 100.0
	controller._evaluate_home_threat()
	var assessor: ThreatAssessor = controller._ensure_threat_assessor()
	assert_eq(assessor.get_evaluation_count(), 1, "first threat request scans")
	assert_eq(controller._scan_gate().run_count("threat_scan"), 1)
	var interval: float = AiDifficultyRules.threat_scan_interval(
		controller._profile, world.get_ai_runtime_config()
	)
	assert_almost_eq(interval, 1.5, 0.0001, "default Hard profile scans every 1.5 s")
	controller._elapsed = 100.0 + interval - 0.1
	controller._evaluate_home_threat()
	assert_eq(assessor.get_evaluation_count(), 1, "request inside cooldown reuses cache")
	assert_eq(controller._scan_gate().run_count("threat_scan"), 1)
	# Hero defense lookup shares the same gated evaluation (no bypass scan).
	controller._find_hero_defense_target(Vector3.ZERO)
	assert_eq(assessor.get_evaluation_count(), 1, "hero defense scan is gated too")
	controller._elapsed = 100.0 + interval
	controller._evaluate_home_threat()
	assert_eq(assessor.get_evaluation_count(), 2, "scan resumes after minimum interval")
	assert_eq(controller._scan_gate().run_count("threat_scan"), 2)


func test_plan_refresh_reuses_cached_plan_inside_cooldown() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	controller._elapsed = 100.0
	controller._refresh_strategic_plan()
	assert_false(controller.get_last_plan().is_empty(), "first plan built")
	assert_eq(controller.get_planner().get_tick_count(), 1)
	controller._elapsed = 101.5
	controller._refresh_strategic_plan()
	assert_eq(controller.get_planner().get_tick_count(), 1, "plan scan throttled inside cooldown")
	controller._elapsed = 102.0
	controller._refresh_strategic_plan()
	assert_eq(controller.get_planner().get_tick_count(), 2, "plan refreshes after cooldown")


func test_aura_placement_failure_retry_and_minimum_scan_cooldown() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var definition: BuildingDefinition = world.get_building_definition(&"building.farm")
	if definition == null:
		return
	controller._elapsed = 100.0
	var anchor: Vector3 = controller._get_own_town_center_position()
	# An impossibly small aura radius guarantees a failed ring scan.
	var first: Vector3 = controller._find_placement_in_aura(anchor, definition, 0.05)
	assert_false(is_finite(first.x), "tiny aura scan fails")
	var scan_key: String = "aura:%s:%.1f,%.1f" % [
		String(definition.building_id), snappedf(anchor.x, 1.0), snappedf(anchor.z, 1.0),
	]
	assert_eq(controller._scan_gate().run_count(scan_key), 1)
	controller._find_placement_in_aura(anchor, definition, 0.05)
	assert_eq(controller._scan_gate().run_count(scan_key), 1, "same-time retry skipped")
	controller._elapsed = 100.6
	controller._find_placement_in_aura(anchor, definition, 0.05)
	assert_eq(controller._scan_gate().run_count(scan_key), 1, "failed scan backoff blocks retry")
	controller._elapsed = 105.2
	controller._find_placement_in_aura(anchor, definition, 0.05)
	assert_eq(controller._scan_gate().run_count(scan_key), 2, "retried after backoff window")


func test_maintenance_scans_are_cooldown_gated() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	controller._elapsed = 100.0
	controller._try_repair_damaged_building()
	assert_eq(controller._scan_gate().run_count("repair_scan"), 1)
	controller._elapsed = 101.5
	controller._try_repair_damaged_building()
	assert_eq(controller._scan_gate().run_count("repair_scan"), 1, "repair scan gated")
	controller._elapsed = 102.0
	controller._try_repair_damaged_building()
	assert_eq(controller._scan_gate().run_count("repair_scan"), 2)
	controller._elapsed = 200.0
	controller._try_cancel_unsafe_assets()
	assert_eq(controller._scan_gate().run_count("cancel_assets_scan"), 1)
	controller._elapsed = 201.0
	controller._try_cancel_unsafe_assets()
	assert_eq(controller._scan_gate().run_count("cancel_assets_scan"), 1, "cancel scan gated")
	controller._elapsed = 202.0
	controller._try_cancel_unsafe_assets()
	assert_eq(controller._scan_gate().run_count("cancel_assets_scan"), 2)


func test_threat_assessor_world_fast_path_matches_snapshot_path() -> void:
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var home: Vector3 = world.get_buildings(2)[0].global_position if not world.get_buildings(2).is_empty() else Vector3.ZERO
	for index: int in range(4):
		world._spawn_unit(2, &"unit.militia", home + Vector3(4.0 + float(index), 0.0, 2.0))
		world._spawn_unit(1, &"unit.militia", home + Vector3(10.0 + float(index), 0.0, 2.0))
	var fast: ThreatAssessor = ThreatAssessor.new()
	fast.configure(2, {"smoothing": 1.0, "publish_enabled": false})
	var slow: ThreatAssessor = ThreatAssessor.new()
	slow.configure(2, {"smoothing": 1.0, "publish_enabled": false})
	var fast_eval: Dictionary = fast.evaluate_world(world, [1] as Array[int])
	var slow_eval: Dictionary = slow._evaluate_world_snapshot(world, [1] as Array[int])
	assert_almost_eq(
		float(fast_eval.get("threat_level", 0.0)), float(slow_eval.get("threat_level", 0.0)),
		0.0001, "threat level parity"
	)
	assert_almost_eq(
		float(fast_eval.get("raw_threat_level", 0.0)), float(slow_eval.get("raw_threat_level", 0.0)),
		0.0001, "raw threat parity"
	)
	assert_almost_eq(
		float(fast_eval.get("enemy_value_near", 0.0)), float(slow_eval.get("enemy_value_near", 0.0)),
		0.001, "near enemy value parity"
	)
	assert_almost_eq(
		float(fast_eval.get("enemy_value_total", 0.0)), float(slow_eval.get("enemy_value_total", 0.0)),
		0.001, "total enemy value parity"
	)
	assert_eq(
		int(fast_eval.get("hotspot_count", 0)), int(slow_eval.get("hotspot_count", 0)),
		"hotspot count parity"
	)
	var fast_hotspots: Array = fast_eval.get("hotspots", []) as Array
	var slow_hotspots: Array = slow_eval.get("hotspots", []) as Array
	assert_eq(fast_hotspots.size(), slow_hotspots.size(), "same hotspot list size")
	for index: int in range(mini(fast_hotspots.size(), slow_hotspots.size())):
		var a: Dictionary = fast_hotspots[index] as Dictionary
		var b: Dictionary = slow_hotspots[index] as Dictionary
		assert_almost_eq(float(a.get("threat", 0.0)), float(b.get("threat", 0.0)), 0.0001)
		assert_eq(int(a.get("enemy_count", 0)), int(b.get("enemy_count", 0)))
		var pos_a: Vector3 = a.get("position", Vector3.ZERO) as Vector3
		var pos_b: Vector3 = b.get("position", Vector3.ZERO) as Vector3
		assert_almost_eq(pos_a.x, pos_b.x, 0.001)
		assert_almost_eq(pos_a.z, pos_b.z, 0.001)
