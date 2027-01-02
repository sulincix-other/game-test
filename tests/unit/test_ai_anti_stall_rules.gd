extends "res://tests/framework/test_case.gd"
## Deterministic late-FFA anti-stall rules and idle-fighter timeout integration.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func test_idle_timeout_and_escalation_thresholds() -> void:
	assert_false(
		AiAntiStallRules.should_force_idle_army(539.9, 500.0),
		"idle timeout disabled before 9:00"
	)
	assert_false(
		AiAntiStallRules.should_force_idle_army(540.0, 530.0),
		"10 s idle is below the 15 s timeout"
	)
	assert_true(
		AiAntiStallRules.should_force_idle_army(540.0, 525.0),
		"15 s idle forces an attack at 9:00"
	)
	assert_false(
		AiAntiStallRules.should_force_idle_army(540.0, 500.0, true, false),
		"home defense exempts idle fighters"
	)
	assert_false(
		AiAntiStallRules.should_force_idle_army(540.0, 500.0, false, true),
		"retreat exempts idle fighters"
	)
	assert_false(
		AiAntiStallRules.should_force_idle_army(NAN, 0.0),
		"non-finite elapsed rejected"
	)
	assert_eq(AiAntiStallRules.late_attack_min_force(3, 599.0), 3, "late push starts at 3")
	assert_eq(AiAntiStallRules.late_attack_min_force(3, 720.0), 2, "12:00 steps force down")
	assert_eq(AiAntiStallRules.late_attack_min_force(3, 780.0), 1, "13:00 commits last squads")
	assert_eq(AiAntiStallRules.late_attack_min_force(1, 780.0), 1, "force floor stays 1")
	assert_almost_eq(AiAntiStallRules.MUSTER_COMMIT_TIMEOUT_SECONDS, 20.0, 0.0001)
	assert_almost_eq(AiAntiStallRules.late_push_seconds(8), 510.0, 0.0001)
	assert_almost_eq(AiAntiStallRules.late_push_seconds(5), 510.0, 0.0001)
	assert_almost_eq(AiAntiStallRules.late_push_seconds(4), 600.0, 0.0001)
	assert_false(AiAntiStallRules.should_suppress_site_crisis(599.9, false))
	assert_true(AiAntiStallRules.should_suppress_site_crisis(600.0, false))
	assert_true(AiAntiStallRules.should_suppress_site_crisis(10.0, true), "pure reveal suppresses")
	assert_true(
		AiAntiStallRules.should_suppress_site_crisis(10.0, false, true),
		"late push suppresses site crisis"
	)
	assert_true(
		AiAntiStallRules.should_keep_reserved_target(560.0, 42, 565.0),
		"active FFA target reservation kept"
	)
	assert_false(
		AiAntiStallRules.should_keep_reserved_target(566.0, 42, 565.0),
		"expired reservation released"
	)
	assert_false(
		AiAntiStallRules.should_keep_reserved_target(560.0, 0, 565.0),
		"no target id means no reservation"
	)
	assert_false(
		AiAntiStallRules.should_keep_reserved_target(560.0, 42, NAN),
		"non-finite expiry rejected"
	)


func test_ffa_target_score_prefers_closer_weaker_town_center() -> void:
	var close: float = AiAntiStallRules.ffa_target_score(20.0, 8, 8, true)
	var far: float = AiAntiStallRules.ffa_target_score(90.0, 8, 8, true)
	assert_greater(close, far, "closer target scores higher")
	var weak: float = AiAntiStallRules.ffa_target_score(40.0, 8, 2, true)
	var strong: float = AiAntiStallRules.ffa_target_score(40.0, 8, 12, true)
	assert_greater(weak, strong, "weaker enemy army scores higher")
	var tc: float = AiAntiStallRules.ffa_target_score(40.0, 8, 4, true)
	var soft: float = AiAntiStallRules.ffa_target_score(40.0, 8, 4, false)
	assert_greater(tc, soft, "Town Center gets priority")
	assert_greater(
		AiAntiStallRules.ffa_target_score(40.0, 8, 4, true, 2),
		AiAntiStallRules.ffa_target_score(40.0, 8, 4, true, 0),
		"focus attackers add a small reservation bonus"
	)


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
	world.name = "AiAntiStallWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _spawn_fighters(world: SkirmishWorld, count: int) -> Array[int]:
	var home: Vector3 = world.get_ai_controller(2)._get_own_town_center_position()
	var ids: Array[int] = []
	for ring: int in range(6, 20):
		for step: int in range(16):
			if ids.size() >= count:
				return ids
			var angle: float = TAU * float(step) / 16.0
			var x: float = home.x + cos(angle) * float(ring)
			var z: float = home.z + sin(angle) * float(ring)
			if world.is_position_blocked_for_unit(x, z, 0.8, &"land"):
				continue
			var unit: SkirmishUnitEntity = world._spawn_unit(2, &"unit.militia", Vector3(x, 0.0, z))
			if unit != null:
				ids.append(unit.entity_id)
	return ids


func test_select_site_squad_caps_nearest_deterministic() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	controller.set_enabled(true)
	var ids: Array[int] = _spawn_fighters(world, 6)
	assert_eq(ids.size(), 6, "spawned six fighters")
	var actions: AiCombatTacticsActions = controller._combat_strategy._tactics_actions
	var target: Vector3 = controller._get_own_town_center_position() + Vector3(3.0, 0.0, 2.0)
	var expected: Array[Dictionary] = []
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
		expected.append({
			"id": entity_id,
			"distance": controller._planar_distance(unit.position, target),
		})
	expected.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a["distance"])
		var db: float = float(b["distance"])
		if absf(da - db) > 0.0001:
			return da < db
		return int(a["id"]) < int(b["id"]))
	var picked: Array[int] = actions.select_site_squad(ids, target, 3)
	assert_eq(picked.size(), 3, "site squad capped to requested size")
	for index: int in range(3):
		assert_eq(picked[index], int(expected[index]["id"]), "nearest deterministic pick")
	var reversed_ids: Array[int] = ids.duplicate()
	reversed_ids.reverse()
	assert_eq(
		actions.select_site_squad(reversed_ids, target, 3), picked,
		"input order does not affect deterministic top-K selection"
	)


func test_idle_fighters_forced_to_attack_after_nine_minutes() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	controller.set_enabled(true)
	var ids: Array[int] = _spawn_fighters(world, 2)
	assert_eq(ids.size(), 2, "spawned idle fighters")
	controller._elapsed = 600.0
	controller._home_defending = false
	controller._retreating = false
	controller._invalidate_world_cache()
	var actions: AiCombatTacticsActions = controller._combat_strategy._tactics_actions
	assert_eq(actions.force_idle_fighters(ids), 0, "first observation starts idle timer")
	controller._elapsed = 616.0
	controller._invalidate_world_cache()
	var forced: int = actions.force_idle_fighters(ids)
	assert_true(forced >= 1, "idle fighters forced to attack after 15 s")
	var attacking: int = 0
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
		if unit != null and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			attacking += 1
	assert_true(attacking >= 1, "forced fighter received an attack task")
