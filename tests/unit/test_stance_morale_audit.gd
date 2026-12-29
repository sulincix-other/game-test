extends "res://tests/framework/test_case.gd"
## Domain tests for stance system, morale rules, and tactical modifiers.
## Verifies server-authoritative stance/morale behavior and formation bonuses.

class _TestState:
	var morale_value: float
	var morale_state: StringName
	var stance: StringName
	
	func _init(m: float, s: StringName, stance: StringName = CombatStance.AGGRESSIVE) -> void:
		morale_value = m
		morale_state = s
		self.stance = stance


func test_morale_states_steady_shaken_routed() -> void:
	var steady: Dictionary = MoraleRules.resolve_state_transition(MoraleRules.STATE_STEADY, 70.0)
	assert_eq(steady["state"], MoraleRules.STATE_STEADY)
	assert_false(steady["became_routed"])
	
	var shaken: Dictionary = MoraleRules.resolve_state_transition(MoraleRules.STATE_STEADY, 40.0)
	assert_eq(shaken["state"], MoraleRules.STATE_SHAKEN)
	assert_false(shaken["became_routed"])
	
	var routed: Dictionary = MoraleRules.resolve_state_transition(MoraleRules.STATE_STEADY, 15.0)
	assert_eq(routed["state"], MoraleRules.STATE_ROUTED)
	assert_true(routed["became_routed"])


func test_morale_rout_hysteresis_recovery_threshold() -> void:
	# Once routed, unit stays routed until RECOVERY_THRESHOLD
	var state: StringName = MoraleRules.STATE_ROUTED
	
	# Below recovery threshold, stays routed
	var stays_routed: Dictionary = MoraleRules.resolve_state_transition(state, 45.0)
	assert_eq(stays_routed["state"], MoraleRules.STATE_ROUTED)
	assert_false(stays_routed["recovered"])
	
	# At recovery threshold, escapes rout
	var escapes: Dictionary = MoraleRules.resolve_state_transition(state, 50.0)
	assert_eq(escapes["state"], MoraleRules.STATE_STEADY)
	assert_true(escapes["recovered"])


func test_morale_tick_out_of_combat_recovery() -> void:
	# Out of combat: regenerate morale passively
	var before: float = 60.0
	var delta: float = 1.0
	var tick: Dictionary = MoraleRules.tick_morale(before, MoraleRules.STATE_STEADY, delta, false)
	
	assert_true(tick["morale"] > before, "morale should increase out of combat")
	assert_eq(tick["state"], MoraleRules.STATE_STEADY)
	
	# In combat: no passive regeneration
	tick = MoraleRules.tick_morale(before, MoraleRules.STATE_STEADY, delta, true)
	assert_eq(tick["morale"], before, "morale should not change in combat")


func test_morale_routed_recovery_faster() -> void:
	# Routed units recover faster (3.0/s vs 2.0/s)
	var delta: float = 1.0
	var routed_tick: Dictionary = MoraleRules.tick_morale(25.0, MoraleRules.STATE_ROUTED, delta, false)
	var steady_tick: Dictionary = MoraleRules.tick_morale(25.0, MoraleRules.STATE_STEADY, delta, false)
	
	# Routed should gain more morale per second
	assert_greater(routed_tick["morale"], steady_tick["morale"], "routed recovery should be faster")


func test_morale_apply_delta_event() -> void:
	var current: float = 70.0
	var current_state: StringName = MoraleRules.STATE_STEADY
	
	# Ally died: -10 morale
	var ally_died: Dictionary = MoraleRules.apply_delta(current, current_state, -10.0)
	assert_eq(ally_died["morale"], 60.0)
	assert_eq(ally_died["state"], MoraleRules.STATE_STEADY)
	
	# Leader died: -20 morale (70 - 20 = 50, which is >= SHAKEN_THRESHOLD so STEADY)
	var leader_died: Dictionary = MoraleRules.apply_delta(current, current_state, -20.0)
	assert_eq(leader_died["morale"], 50.0)
	assert_eq(leader_died["state"], MoraleRules.STATE_STEADY)
	
	# Heavy shock: -30 morale (70 - 30 = 40, which is < SHAKEN_THRESHOLD so SHAKEN)
	var heavy_shock: Dictionary = MoraleRules.apply_delta(current, current_state, -30.0)
	assert_eq(heavy_shock["morale"], 40.0)
	assert_eq(heavy_shock["state"], MoraleRules.STATE_SHAKEN)
	
	# Victory: +15 morale
	var victory: Dictionary = MoraleRules.apply_delta(current, current_state, 15.0)
	assert_eq(victory["morale"], 85.0)
	assert_eq(victory["state"], MoraleRules.STATE_STEADY)


func test_morale_clamped_0_to_100() -> void:
	assert_eq(MoraleRules.clamp_morale(-50.0), 0.0)
	assert_eq(MoraleRules.clamp_morale(0.0), 0.0)
	assert_eq(MoraleRules.clamp_morale(50.0), 50.0)
	assert_eq(MoraleRules.clamp_morale(100.0), 100.0)
	assert_eq(MoraleRules.clamp_morale(150.0), 100.0)
	# INF returns default morale (70.0) when not finite
	var inf_result: float = MoraleRules.clamp_morale(INF)
	assert_eq(inf_result, MoraleRules.DEFAULT_MORALE)


func test_stance_cycle_aggressive_defend_patrol_hold() -> void:
	assert_eq(CombatStance.cycle(CombatStance.AGGRESSIVE), CombatStance.DEFEND)
	assert_eq(CombatStance.cycle(CombatStance.DEFEND), CombatStance.PATROL)
	assert_eq(CombatStance.cycle(CombatStance.PATROL), CombatStance.HOLD)
	assert_eq(CombatStance.cycle(CombatStance.HOLD), CombatStance.AGGRESSIVE)
	assert_eq(CombatStance.cycle(&"unknown"), CombatStance.DEFEND)


func test_stance_controller_register_unregister() -> void:
	var controller := StanceController.new()
	
	assert_true(controller.register_unit(1, CombatStance.AGGRESSIVE, Vector3.ZERO))
	assert_true(controller.has_unit(1))
	assert_eq(controller.get_stance(1), CombatStance.AGGRESSIVE)
	
	controller.unregister_unit(1)
	assert_false(controller.has_unit(1))
	assert_eq(controller.get_stance(1), &"")


func test_stance_controller_set_defend_anchor() -> void:
	var controller := StanceController.new()
	var anchor: Vector3 = Vector3(10.0, 0.0, 10.0)
	
	controller.register_unit(1, CombatStance.AGGRESSIVE, Vector3.ZERO)
	assert_true(controller.set_stance(1, CombatStance.DEFEND, anchor))
	assert_eq(controller.get_stance(1), CombatStance.DEFEND)


func test_stance_controller_cycle_stance() -> void:
	var controller := StanceController.new()
	controller.register_unit(1, CombatStance.AGGRESSIVE, Vector3.ZERO)
	
	var next: StringName = controller.cycle_stance(1)
	assert_eq(next, CombatStance.DEFEND)
	assert_eq(controller.get_stance(1), CombatStance.DEFEND)


func test_stance_controller_decide_aggressive_target() -> void:
	var controller := StanceController.new()
	var unit_pos: Vector3 = Vector3.ZERO
	var anchor: Vector3 = Vector3.ZERO
	
	controller.register_unit(1, CombatStance.AGGRESSIVE, anchor)
	
	var hostile: Dictionary = {
		"id": 2,
		"position": Vector3(5.0, 0.0, 0.0),
		"alive": true,
		"hostile": true,
	}
	
	var decision: Dictionary = controller.decide(1, unit_pos, [hostile])
	assert_eq(decision["mode"], StanceController.MODE_ENGAGE)
	assert_eq(decision["target_id"], 2)
	assert_true(decision["has_move"])


func test_stance_controller_defend_returns_to_anchor() -> void:
	var controller := StanceController.new()
	var anchor: Vector3 = Vector3(10.0, 0.0, 10.0)
	var unit_pos: Vector3 = Vector3(20.0, 0.0, 20.0)
	
	controller.register_unit(1, CombatStance.DEFEND, anchor)
	
	var decision: Dictionary = controller.decide(1, unit_pos, [])
	# Should move back to anchor when idle and far from it
	assert_eq(decision["mode"], StanceController.MODE_RETURN)
	assert_true(decision["has_move"])


func test_unit_stance_modifiers_formation_detection() -> void:
	var allies: Array[int] = [1, 2, 3, 4]
	
	# Less than 3: not a formation
	assert_false(UnitStanceModifiers.is_in_formation(1, [1, 2]))
	
	# 3+: is a formation
	assert_true(UnitStanceModifiers.is_in_formation(1, allies))
	assert_true(UnitStanceModifiers.is_in_formation(2, allies))


func test_unit_stance_modifiers_damage_multiplier() -> void:
	# Aggressive: +5% damage
	var agg: float = UnitStanceModifiers.get_stance_damage_modifier(
		CombatStance.AGGRESSIVE,
		false,
		MoraleRules.STATE_STEADY
	)
	assert_almost_eq(agg, 1.05)
	
	# Defend: 1.0x (no bonus)
	var def: float = UnitStanceModifiers.get_stance_damage_modifier(
		CombatStance.DEFEND,
		false,
		MoraleRules.STATE_STEADY
	)
	assert_almost_eq(def, 1.0)
	
	# Patrol: -10% damage
	var patrol: float = UnitStanceModifiers.get_stance_damage_modifier(
		CombatStance.PATROL,
		false,
		MoraleRules.STATE_STEADY
	)
	assert_almost_eq(patrol, 0.90)


func test_unit_stance_modifiers_formation_damage_bonus() -> void:
	# In formation: +8% damage multiplier stacked
	var in_formation: float = UnitStanceModifiers.get_stance_damage_modifier(
		CombatStance.AGGRESSIVE,
		true,
		MoraleRules.STATE_STEADY
	)
	assert_almost_eq(in_formation, 1.05 * 1.08, 0.001)


func test_unit_stance_modifiers_defense_multiplier() -> void:
	# Defend: damage reduction active
	var def_mult: float = UnitStanceModifiers.get_defense_modifier(
		CombatStance.DEFEND,
		false,
		false
	)
	assert_less_equal(def_mult, 1.0, "defense mode should reduce damage taken")
	
	# Aggressive: no defense bonus
	var agg_mult: float = UnitStanceModifiers.get_defense_modifier(
		CombatStance.AGGRESSIVE,
		false,
		false
	)
	assert_almost_eq(agg_mult, 1.0)


func test_unit_stance_modifiers_formation_defense_bonus() -> void:
	# In formation: additional damage reduction
	var standalone: float = UnitStanceModifiers.get_defense_modifier(
		CombatStance.DEFEND,
		false,
		false
	)
	var grouped: float = UnitStanceModifiers.get_defense_modifier(
		CombatStance.DEFEND,
		true,
		false
	)
	assert_less_equal(grouped, standalone, "grouped defense should be better than standalone")


func test_unit_stance_modifiers_tactical_morale_bonus() -> void:
	# No bonuses with no formation
	var no_bonus: float = UnitStanceModifiers.get_tactical_morale_bonus(
		CombatStance.AGGRESSIVE,
		false,
		0,
		false
	)
	assert_eq(no_bonus, 0.0)
	
	# Grouped units: +5 per ally (capped at 20)
	var grouped_bonus: float = UnitStanceModifiers.get_tactical_morale_bonus(
		CombatStance.AGGRESSIVE,
		true,
		3,
		false
	)
	assert_eq(grouped_bonus, 15.0)
	
	# Defending own building: +8
	var defend_bonus: float = UnitStanceModifiers.get_tactical_morale_bonus(
		CombatStance.DEFEND,
		false,
		0,
		true
	)
	assert_eq(defend_bonus, 8.0)


func test_unit_stance_modifiers_morale_state_penalties() -> void:
	# Shaken: 95% move speed, 90% damage
	var shaken: Dictionary = UnitStanceModifiers.get_full_modifiers(
		1,
		CombatStance.AGGRESSIVE,
		40.0,
		MoraleRules.STATE_SHAKEN,
		false,
		0,
		false
	)
	assert_almost_eq(shaken["movement_speed_multiplier"], 0.95)
	assert_almost_eq(shaken["damage_multiplier"], 1.05 * 0.9, 0.001)
	assert_true(shaken["can_act"])
	
	# Routed: 80% move speed, 50% damage, cannot act
	var routed: Dictionary = UnitStanceModifiers.get_full_modifiers(
		1,
		CombatStance.AGGRESSIVE,
		15.0,
		MoraleRules.STATE_ROUTED,
		false,
		0,
		false
	)
	assert_almost_eq(routed["movement_speed_multiplier"], 0.8)
	assert_almost_eq(routed["damage_multiplier"], 1.05 * 0.5, 0.001)
	assert_false(routed["can_act"])


func test_morale_get_event_delta_defaults() -> void:
	assert_eq(MoraleRules.get_event_delta(&"ally_died"), -10.0)
	assert_eq(MoraleRules.get_event_delta(&"leader_died"), -20.0)
	assert_eq(MoraleRules.get_event_delta(&"objective_captured"), 10.0)
	assert_eq(MoraleRules.get_event_delta(&"victory"), 15.0)
	assert_eq(MoraleRules.get_event_delta(&"unknown"), 0.0)


func test_morale_get_event_delta_override() -> void:
	# Explicit amount overrides table
	assert_eq(MoraleRules.get_event_delta(&"ally_died", 7.0), 7.0)
	assert_eq(MoraleRules.get_event_delta(&"unknown", -5.0), -5.0)


func test_combat_stance_rules_select_acquire_target() -> void:
	var unit_pos: Vector3 = Vector3.ZERO
	var anchor: Vector3 = Vector3.ZERO
	
	var candidates: Array[Dictionary] = [
		{"id": 1, "position": Vector3(3.0, 0.0, 0.0), "alive": true, "hostile": true},
		{"id": 2, "position": Vector3(5.0, 0.0, 0.0), "alive": true, "hostile": true},
	]
	
	var target: int = CombatStanceRules.select_acquire_target(
		CombatStance.AGGRESSIVE,
		unit_pos,
		anchor,
		candidates,
		8.0,
		-1.0
	)
	
	# Should pick nearest (id 1 at 3m)
	assert_eq(target, 1)


func test_combat_stance_rules_clamp_chase_destination_defend() -> void:
	var anchor: Vector3 = Vector3(10.0, 0.0, 10.0)
	var target_pos: Vector3 = Vector3(20.0, 0.0, 20.0)
	var leash: float = 5.0
	
	var clamped: Vector3 = CombatStanceRules.clamp_chase_destination(
		CombatStance.DEFEND,
		anchor,
		target_pos,
		leash
	)
	
	# Should clamp to 5m from anchor
	var distance: float = anchor.distance_to(clamped)
	assert_almost_eq(distance, leash, 0.1)


func test_morale_state_modifiers_comprehensive() -> void:
	var steady_mods: Dictionary = MoraleRules.get_unit_modifiers(70.0)
	assert_eq(steady_mods["state"], MoraleRules.STATE_STEADY)
	assert_almost_eq(steady_mods["move_speed_multiplier"], 1.0)
	assert_almost_eq(steady_mods["damage_multiplier"], 1.0)
	assert_true(steady_mods["can_act"])
	
	var shaken_mods: Dictionary = MoraleRules.get_unit_modifiers(40.0)
	assert_eq(shaken_mods["state"], MoraleRules.STATE_SHAKEN)
	assert_almost_eq(shaken_mods["move_speed_multiplier"], 0.95)
	assert_almost_eq(shaken_mods["damage_multiplier"], 0.9)
	assert_true(shaken_mods["can_act"])
	
	var routed_mods: Dictionary = MoraleRules.get_unit_modifiers(15.0)
	assert_eq(routed_mods["state"], MoraleRules.STATE_ROUTED)
	assert_almost_eq(routed_mods["move_speed_multiplier"], 0.8)
	assert_almost_eq(routed_mods["damage_multiplier"], 0.5)
	assert_false(routed_mods["can_act"])
