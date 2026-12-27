extends "res://tests/framework/test_case.gd"
## Unit tests for MoraleRules (0..100, rout, recovery, penalties) and the
## TacticsService morale/formation EventBus topics.

var _events: Array[Dictionary] = []


func before_each() -> void:
	EventBus.reset()
	_events.clear()
	EventBus.subscribe(&"morale_changed", func(payload: Dictionary) -> void:
		_events.append({"topic": &"morale_changed", "payload": payload.duplicate(true)})
	)
	EventBus.subscribe(&"unit_routed", func(payload: Dictionary) -> void:
		_events.append({"topic": &"unit_routed", "payload": payload.duplicate(true)})
	)


func after_each() -> void:
	EventBus.reset()
	_events.clear()


func _events_for(topic: StringName, unit_id: int = -1) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: Dictionary in _events:
		if StringName(event.get("topic", &"")) != topic:
			continue
		var payload: Dictionary = event.get("payload", {}) as Dictionary
		if unit_id > 0 and int(payload.get("unit_id", 0)) != unit_id:
			continue
		result.append(payload)
	return result


func test_morale_clamp_states_and_thresholds() -> void:
	assert_almost_eq(MoraleRules.MIN_MORALE, 0.0)
	assert_almost_eq(MoraleRules.MAX_MORALE, 100.0)
	assert_almost_eq(MoraleRules.clamp_morale(-20.0), 0.0)
	assert_almost_eq(MoraleRules.clamp_morale(150.0), 100.0)
	assert_almost_eq(MoraleRules.clamp_morale(55.0), 55.0)
	assert_almost_eq(MoraleRules.clamp_morale(NAN), MoraleRules.DEFAULT_MORALE)
	assert_eq(MoraleRules.get_state(100.0), &"steady")
	assert_eq(MoraleRules.get_state(70.0), &"steady")
	assert_eq(MoraleRules.get_state(45.0), &"steady")
	assert_eq(MoraleRules.get_state(44.9), &"shaken")
	assert_eq(MoraleRules.get_state(20.1), &"shaken")
	assert_eq(MoraleRules.get_state(20.0), &"routed")
	assert_eq(MoraleRules.get_state(5.0), &"routed")
	assert_eq(MoraleRules.get_state(0.0), &"routed")


func test_rout_threshold_and_hysteresis_recovery() -> void:
	var shaken: Dictionary = MoraleRules.resolve_state_transition(&"steady", 30.0)
	assert_eq(shaken["state"], &"shaken")
	assert_true(bool(shaken["changed"]))
	assert_false(bool(shaken["routed"]))
	assert_false(bool(shaken["became_routed"]))

	var rout: Dictionary = MoraleRules.resolve_state_transition(&"steady", 20.0)
	assert_eq(rout["state"], &"routed")
	assert_true(bool(rout["became_routed"]))
	assert_true(bool(rout["routed"]))
	assert_false(bool(rout["recovered"]))

	var stuck: Dictionary = MoraleRules.resolve_state_transition(&"routed", 35.0)
	assert_eq(stuck["state"], &"routed", "routed units stay routed below the recovery threshold")
	assert_false(bool(stuck["recovered"]))
	assert_false(bool(stuck["changed"]))

	var still_stuck: Dictionary = MoraleRules.resolve_state_transition(&"routed", 49.9)
	assert_eq(still_stuck["state"], &"routed")

	var recovered: Dictionary = MoraleRules.resolve_state_transition(&"routed", 50.0)
	assert_eq(recovered["state"], &"steady")
	assert_true(bool(recovered["recovered"]))
	assert_false(bool(recovered["routed"]))
	assert_true(bool(recovered["changed"]))

	var almost: Dictionary = MoraleRules.resolve_state_transition(&"routed", 47.0)
	assert_eq(almost["state"], &"routed", "hysteresis holds until 50 even above the shaken band")
	assert_false(bool(almost["recovered"]))
	var to_shaken: Dictionary = MoraleRules.resolve_state_transition(&"routed", 51.0)
	assert_eq(to_shaken["state"], &"steady")
	assert_true(bool(to_shaken["recovered"]))


func test_apply_change_and_event_deltas() -> void:
	assert_almost_eq(MoraleRules.apply_change(70.0, -15.0), 55.0)
	assert_almost_eq(MoraleRules.apply_change(70.0, 50.0), 100.0)
	assert_almost_eq(MoraleRules.apply_change(10.0, -50.0), 0.0)
	assert_almost_eq(MoraleRules.apply_change(42.0, NAN), 42.0)
	assert_almost_eq(MoraleRules.get_event_delta(&"ally_died"), -10.0)
	assert_almost_eq(MoraleRules.get_event_delta(&"leader_died"), -20.0)
	assert_almost_eq(MoraleRules.get_event_delta(&"enemy_died"), 6.0)
	assert_almost_eq(MoraleRules.get_event_delta(&"objective_captured"), 10.0)
	assert_almost_eq(MoraleRules.get_event_delta(&"unknown_event"), 0.0)
	assert_almost_eq(MoraleRules.get_event_delta(&"ally_died", -4.0), -4.0, 0.0001, "explicit amount overrides table")
	var transition: Dictionary = MoraleRules.apply_delta(25.0, &"shaken", -10.0)
	assert_eq(transition["state"], &"routed")
	assert_true(bool(transition["became_routed"]))
	assert_almost_eq(float(transition["morale"]), 15.0)


func test_state_penalties_for_speed_and_attack() -> void:
	assert_almost_eq(MoraleRules.get_move_speed_multiplier(&"steady"), 1.0)
	assert_almost_eq(MoraleRules.get_damage_multiplier(&"steady"), 1.0)
	assert_true(MoraleRules.can_act(&"steady"))
	assert_almost_eq(MoraleRules.get_move_speed_multiplier(&"shaken"), 0.95)
	assert_almost_eq(MoraleRules.get_damage_multiplier(&"shaken"), 0.9)
	assert_true(MoraleRules.can_act(&"shaken"))
	assert_almost_eq(MoraleRules.get_move_speed_multiplier(&"routed"), 0.8)
	assert_almost_eq(MoraleRules.get_damage_multiplier(&"routed"), 0.5)
	assert_false(MoraleRules.can_act(&"routed"))
	assert_almost_eq(MoraleRules.get_move_speed_multiplier(&"bogus"), 1.0)
	var steady: Dictionary = MoraleRules.get_unit_modifiers(80.0)
	assert_eq(steady["state"], &"steady")
	assert_true(bool(steady["can_act"]))
	var routed_view: Dictionary = MoraleRules.get_unit_modifiers(10.0)
	assert_eq(routed_view["state"], &"routed")
	assert_true(bool(routed_view["is_routed"]))
	assert_false(bool(routed_view["can_act"]))
	assert_almost_eq(float(routed_view["move_speed_multiplier"]), 0.8)
	assert_almost_eq(float(routed_view["attack_damage_multiplier"]), 0.5)
	assert_almost_eq(float(routed_view["rout_threshold"]), 20.0)
	assert_almost_eq(float(routed_view["recovery_threshold"]), 50.0)
	var hysteresis: Dictionary = MoraleRules.get_unit_modifiers(55.0, &"routed")
	assert_eq(hysteresis["state"], &"steady", "routed flag clears once above recovery threshold")


func test_tick_morale_recovery_rules() -> void:
	var combat: Dictionary = MoraleRules.tick_morale(40.0, &"shaken", 2.0, true)
	assert_almost_eq(float(combat["morale"]), 40.0, 0.0001, "in-combat units do not regenerate")
	assert_almost_eq(float(combat["regen"]), 0.0)
	var calm: Dictionary = MoraleRules.tick_morale(40.0, &"shaken", 2.0, false)
	assert_almost_eq(float(calm["morale"]), 44.0, 0.001, "out-of-combat regen is 2/s")
	assert_almost_eq(float(calm["regen"]), 4.0)
	assert_eq(calm["state"], &"shaken")
	var capped: Dictionary = MoraleRules.tick_morale(69.0, &"steady", 5.0, false)
	assert_almost_eq(float(capped["morale"]), MoraleRules.DEFAULT_MORALE, 0.0001, "regen never overshoots default")
	var routed: Dictionary = MoraleRules.tick_morale(15.0, &"routed", 2.0, false)
	assert_almost_eq(float(routed["morale"]), 21.0, 0.001, "routed units recover faster (3/s)")
	assert_eq(routed["state"], &"routed", "still below recovery threshold")
	var recover: Dictionary = MoraleRules.tick_morale(46.0, &"routed", 2.0, false)
	assert_almost_eq(float(recover["morale"]), 52.0)
	assert_eq(recover["state"], &"steady")
	assert_true(bool(recover["recovered"]))


func test_tactics_register_and_morale_events() -> void:
	var tactics := TacticsService.new()
	assert_true(tactics.register_unit(1, 1, &"line", 30.0))
	assert_false(tactics.register_unit(1, 1), "duplicate unit ids are rejected")
	assert_false(tactics.register_unit(0, 1))
	assert_false(tactics.register_unit(2, 0))
	assert_true(tactics.has_unit(1))
	assert_eq(tactics.get_unit_count(), 1)
	assert_eq(tactics.get_morale_state(1), &"shaken")
	var routed: Dictionary = tactics.apply_morale_delta(1, -12.0, &"flank")
	assert_true(bool(routed["ok"]))
	assert_eq(routed["state"], &"routed")
	assert_true(bool(routed["became_routed"]))
	assert_almost_eq(tactics.get_morale(1), 18.0)
	assert_true(tactics.is_routed(1))
	assert_false(tactics.can_unit_attack(1))
	assert_eq(_events_for(&"morale_changed", 1).size(), 1)
	assert_eq(_events_for(&"unit_routed", 1).size(), 1)
	var routed_payload: Dictionary = _events_for(&"unit_routed", 1)[0]
	assert_eq(int(routed_payload["owner_player_id"]), 1)
	assert_eq(routed_payload["state"], &"routed")
	assert_almost_eq(float(routed_payload["morale"]), 18.0)

	tactics.apply_morale_delta(1, -5.0, &"focus")
	assert_eq(_events_for(&"unit_routed", 1).size(), 1, "staying routed must not re-emit unit_routed")
	tactics.apply_morale_delta(1, 30.0, &"rally")
	assert_almost_eq(tactics.get_morale(1), 43.0)
	assert_true(tactics.is_routed(1), "hysteresis keeps the unit routed below 50")
	tactics.apply_morale_delta(1, 10.0, &"rally")
	assert_almost_eq(tactics.get_morale(1), 53.0)
	assert_false(tactics.is_routed(1))
	assert_eq(tactics.get_morale_state(1), &"steady")
	assert_eq(_events_for(&"unit_routed", 1).size(), 2, "recovery emits unit_routed with recovered=true")
	assert_true(bool(_events_for(&"unit_routed", 1)[1]["recovered"]))

	var invalid: Dictionary = tactics.apply_morale_delta(99, -5.0)
	assert_false(bool(invalid["ok"]))
	assert_eq(invalid["reason"], &"invalid_unit")
	tactics.apply_morale_event(1, &"ally_died")
	assert_almost_eq(tactics.get_morale(1), 43.0)
	var set_low: Dictionary = tactics.set_morale(1, -10.0)
	assert_almost_eq(tactics.get_morale(1), 0.0)
	assert_true(bool(set_low["became_routed"]))
	assert_eq(tactics.get_routed_units(1), [1] as Array[int])
	assert_true(tactics.remove_unit(1))
	assert_false(tactics.has_unit(1))


func test_tactics_formations_and_modifiers() -> void:
	var tactics := TacticsService.new()
	tactics.register_unit(10, 1, &"line", 80.0)
	tactics.register_unit(11, 1, &"line", 80.0)
	tactics.register_unit(12, 2, &"line", 80.0)
	EventBus.clear()
	_events.clear()
	var changed: Array[Dictionary] = []
	EventBus.subscribe(&"formation_changed", func(payload: Dictionary) -> void:
		changed.append(payload.duplicate(true))
	)

	var result: Dictionary = tactics.set_formation(1, &"shield_wall", [10, 11, 12, 999] as Array[int])
	assert_true(bool(result["ok"]))
	assert_eq(result["unit_ids"], [10, 11] as Array)
	assert_eq(tactics.get_formation(10), &"shield_wall")
	assert_eq(tactics.get_formation(12), &"line", "foreign units are ignored")
	assert_eq(changed.size(), 1)
	assert_eq(int(changed[0]["player_id"]), 1)
	assert_eq(changed[0]["formation"], &"shield_wall")
	assert_eq(changed[0]["unit_ids"], [10, 11] as Array)

	var invalid: Dictionary = tactics.set_formation(1, &"tortoise", [10] as Array[int])
	assert_false(bool(invalid["ok"]))
	assert_eq(invalid["reason"], &"invalid_formation")
	assert_eq(changed.size(), 1, "invalid formations publish nothing")
	var foreign: Dictionary = tactics.set_formation(2, &"wedge", [10] as Array[int])
	assert_false(bool(foreign["ok"]))
	assert_eq(foreign["reason"], &"no_owned_units")
	var all_owned: Dictionary = tactics.set_formation(2, &"wedge")
	assert_true(bool(all_owned["ok"]))
	assert_eq(all_owned["unit_ids"], [12] as Array)
	assert_eq(tactics.get_formation(12), &"wedge")

	var mods: Dictionary = tactics.get_attack_modifiers(10)
	assert_almost_eq(float(mods["damage_multiplier"]), 0.9)
	assert_almost_eq(float(mods["move_speed_multiplier"]), 0.7)
	assert_almost_eq(float(mods["armor_multiplier"]), 0.75)
	assert_almost_eq(float(mods["range_multiplier"]), 1.0)
	assert_true(bool(mods["can_attack"]))
	assert_eq(mods["formation"], &"shield_wall")
	assert_eq(mods["state"], &"steady")

	tactics.set_morale(10, 10.0)
	var routed_mods: Dictionary = tactics.get_attack_modifiers(10)
	assert_eq(routed_mods["state"], &"routed")
	assert_almost_eq(float(routed_mods["damage_multiplier"]), 0.45, 0.0001, "0.9 formation × 0.5 routed")
	assert_almost_eq(float(routed_mods["move_speed_multiplier"]), 0.56, 0.0001, "0.7 formation × 0.8 routed")
	assert_false(bool(routed_mods["can_attack"]))
	assert_true(bool(routed_mods["is_routed"]))
	var neutral: Dictionary = tactics.get_attack_modifiers(999)
	assert_almost_eq(float(neutral["damage_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["armor_multiplier"]), 1.0)


func test_tactics_advance_recovery_and_rout_move() -> void:
	var tactics := TacticsService.new()
	tactics.register_unit(20, 1, &"line", 50.0)
	tactics.register_unit(21, 1, &"line", 10.0)
	tactics.set_unit_position(20, Vector3(4.0, 0.0, 2.0))
	tactics.set_unit_position(21, Vector3.ZERO)
	assert_true(tactics.set_retreat_point(1, Vector3(-12.0, 0.0, -8.0)))
	_events.clear()
	tactics.mark_in_combat(20, 3.0)
	assert_true(tactics.is_in_combat(20))
	tactics.advance(2.0)
	assert_almost_eq(tactics.get_morale(21), 16.0, 0.001, "routed unit regenerates 3/s out of combat")
	assert_almost_eq(tactics.get_morale(20), 50.0, 0.001, "in-combat unit does not regenerate")
	assert_eq(_events_for(&"morale_changed", 20).size(), 0)
	tactics.advance(2.0)
	assert_almost_eq(tactics.get_morale(20), 50.0, 0.001, "linger tick still counts as in combat")
	assert_false(tactics.is_in_combat(20))
	tactics.advance(1.0)
	assert_almost_eq(tactics.get_morale(20), 52.0, 0.001, "2/s recovery after combat linger expires")
	assert_eq(_events_for(&"morale_changed", 20).size(), 1)

	var rout_move: Dictionary = tactics.get_rout_move(21)
	assert_true(bool(rout_move["routed"]))
	assert_eq(rout_move["destination"], Vector3(-12.0, 0.0, -8.0))
	assert_almost_eq(float(rout_move["move_speed_multiplier"]), 0.8)
	assert_almost_eq(float(rout_move["damage_multiplier"]), 0.5)
	assert_false(bool(rout_move["can_attack"]))
	var calm_move: Dictionary = tactics.get_rout_move(20)
	assert_false(bool(calm_move["routed"]))
	assert_true(bool(calm_move["can_attack"]))
	assert_almost_eq(float(calm_move["move_speed_multiplier"]), 1.0)

	for _step: int in range(18):
		tactics.advance(1.0)
	assert_false(tactics.is_routed(21), "15+ seconds of recovery lifts the rout")
	assert_true(bool(_events_for(&"unit_routed", 21).back().get("recovered", false)))


func test_tactics_death_shock_radius_and_ownership() -> void:
	var tactics := TacticsService.new()
	tactics.register_unit(30, 1, &"line", 80.0)
	tactics.register_unit(31, 1, &"line", 80.0)
	tactics.register_unit(32, 1, &"line", 80.0)
	tactics.register_unit(33, 2, &"line", 80.0)
	tactics.set_unit_position(30, Vector3.ZERO)
	tactics.set_unit_position(31, Vector3(3.0, 0.0, 0.0))
	tactics.set_unit_position(32, Vector3(30.0, 0.0, 0.0))
	tactics.set_unit_position(33, Vector3(1.0, 0.0, 0.0))
	var died_events: Array[Dictionary] = []
	EventBus.subscribe(&"unit_died", func(payload: Dictionary) -> void:
		died_events.append(payload.duplicate(true))
	)
	var outcome: Dictionary = tactics.notify_unit_died(30, 1, &"unit")
	assert_false(tactics.has_unit(30))
	assert_eq(int(outcome["shocked_unit_ids"].size()), 1)
	assert_eq(tactics.get_morale(31), 70.0, "nearby ally loses 10 morale")
	assert_eq(tactics.get_morale(32), 80.0, "distant ally is unaffected")
	assert_eq(tactics.get_morale(33), 80.0, "enemy is unaffected")
	assert_eq(died_events.size(), 1)
	assert_eq(died_events[0]["entity_id"], 30)
	assert_eq(died_events[0]["owner_player_id"], 1)
	assert_eq(died_events[0]["kind"], &"unit")

	tactics.register_unit(40, 1, &"line", 80.0)
	tactics.register_unit(41, 1, &"line", 80.0)
	tactics.set_unit_position(40, Vector3(0.0, 0.0, 0.0))
	tactics.set_unit_position(41, Vector3(2.0, 0.0, 0.0))
	tactics.notify_unit_died(40, 1, &"hero")
	assert_eq(tactics.get_morale(41), 60.0, "hero loss shakes allies for 20")
	assert_eq(died_events.back()["kind"], &"hero")
	var building_death: Dictionary = tactics.notify_unit_died(50, 1, &"building")
	assert_eq(int((building_death["shocked_unit_ids"] as Array).size()), 0)


func test_tactics_resolve_attack_combines_tactics_matrix_and_siege() -> void:
	var tactics := TacticsService.new()
	tactics.register_unit(60, 1, &"wedge", 80.0)
	tactics.register_unit(61, 2, &"shield_wall", 80.0)
	var attacker_def: Dictionary = {"damage_type": &"slash", "bonus_damage_by_tag": {}}
	var target_def: Dictionary = {"armor_type": &"light", "tags": []}
	var result: Dictionary = tactics.resolve_attack(60, 61, attacker_def, target_def, 20.0)
	assert_almost_eq(float(result["matrix_multiplier"]), 1.0)
	assert_almost_eq(float(result["tag_multiplier"]), 1.0)
	assert_almost_eq(float(result["attacker_morale_multiplier"]), 1.0)
	assert_almost_eq(float(result["attacker_formation_multiplier"]), 1.15)
	assert_almost_eq(float(result["target_formation_armor_multiplier"]), 0.75)
	assert_almost_eq(float(result["bonus_multiplier"]), 0.8625, 0.0001)
	assert_almost_eq(float(result["damage"]), 17.25, 0.001)
	assert_eq(result["attacker_formation"], &"wedge")
	assert_eq(result["target_formation"], &"shield_wall")
	assert_true(bool(result["can_attack"]))

	tactics.set_morale(60, 10.0)
	var routed_result: Dictionary = tactics.resolve_attack(60, 61, attacker_def, target_def, 20.0, {"bonus_multiplier": 2.0})
	assert_false(bool(routed_result["can_attack"]))
	assert_almost_eq(float(routed_result["attacker_morale_multiplier"]), 0.5)
	assert_almost_eq(float(routed_result["damage"]), 20.0 * 0.5 * 1.15 * 0.75 * 2.0, 0.001)

	tactics.register_unit(62, 1, &"line", 80.0)
	var ram_def: Dictionary = {"role": &"siege", "tags": [&"ram"], "damage_type": &"siege", "bonus_damage_by_tag": {}}
	var wall_def: Dictionary = {"armor_type": &"fortified", "blocks_movement": true, "tags": []}
	var siege_result: Dictionary = tactics.resolve_attack(62, 0, ram_def, wall_def, 30.0)
	assert_almost_eq(float(siege_result["matrix_multiplier"]), 1.5)
	assert_almost_eq(float(siege_result["wall_multiplier"]), 2.0)
	assert_eq(siege_result["siege_keyword"], &"ram")
	assert_almost_eq(float(siege_result["damage"]), 90.0, 0.001)

	var hits: Array[Dictionary] = []
	EventBus.subscribe(&"combat_hit", func(payload: Dictionary) -> void:
		hits.append(payload.duplicate(true))
	)
	var emitted: Dictionary = tactics.emit_combat_hit(62, 61, attacker_def, target_def, 20.0)
	assert_eq(int(emitted["listeners"]), 1)
	assert_eq(hits.size(), 1)
	assert_eq(int(hits[0]["attacker_id"]), 62)
	assert_eq(int(hits[0]["target_id"]), 61)
	assert_almost_eq(float(hits[0]["damage"]), float((emitted["resolution"] as Dictionary)["damage"]), 0.0001)

	var slots: Dictionary = tactics.compute_group_slots([62] as Array[int], Vector3(5.0, 0.0, 5.0))
	assert_eq(slots.size(), 1)
	assert_eq(slots[62], Vector3(5.0, 0.0, 5.0))
	tactics.reset()
	assert_eq(tactics.get_unit_count(), 0)

func test_tactics_counter_hint_siege_and_amphibious_helpers() -> void:
	var tactics := TacticsService.new()
	var hints: Array[Dictionary] = []
	EventBus.subscribe(&"counter_hint", func(payload: Dictionary) -> void:
		hints.append(payload.duplicate(true))
	)
	var spearman: Dictionary = {
		"unit_id": &"unit.spearman", "display_name": "Spearman",
		"damage_type": &"pierce", "bonus_damage_by_tag": {"cavalry": 1.5},
	}
	var cavalry: Dictionary = {"unit_id": &"unit.cavalry", "display_name": "Cavalry", "armor_type": &"medium", "tags": [&"cavalry"]}
	var hint: Dictionary = tactics.publish_counter_hint(spearman, cavalry, {"attacker_id": 7, "target_id": 8})
	assert_eq(int(hint["listeners"]), 1)
	assert_eq(hints.size(), 1)
	assert_eq(int(hints[0]["attacker_id"]), 7)
	assert_eq(int(hints[0]["target_id"]), 8)
	assert_almost_eq(float(hints[0]["multiplier"]), 1.35, 0.001)
	assert_true(String(hints[0]["text"]).contains("Spearman"))
	assert_eq(hints[0]["advantage"], &"strong")

	var wall: Dictionary = {"blocks_movement": true, "armor_type": &"fortified"}
	var intact: Dictionary = tactics.get_wall_breach_state(wall, 400.0, 480.0)
	assert_true(bool(intact["blocks_movement"]))
	assert_false(bool(intact["is_breached"]))
	var breached: Dictionary = tactics.get_wall_breach_state(wall, 150.0, 480.0)
	assert_true(bool(breached["is_breached"]))
	assert_false(bool(breached["blocks_movement"]))

	var landing: Dictionary = tactics.validate_landing(Vector3(10.0, -0.3, 0.0), Vector3(11.5, 0.5, 0.0))
	assert_true(bool(landing["ok"]))
	assert_eq(landing["kind"], &"shore")
	var far: Dictionary = tactics.validate_landing(Vector3(10.0, -0.3, 0.0), Vector3(20.0, 0.5, 0.0))
	assert_eq(far["reason"], &"too_far")
	var crossing: Dictionary = tactics.validate_ford_crossing(
		Vector3(-4.0, 0.0, 0.0), Vector3(4.0, 0.0, 0.0), Vector3.ZERO, 1.8
	)
	assert_true(bool(crossing["ok"]))
	assert_almost_eq(float(crossing["speed_multiplier"]), 1.0, 0.001)
	var wading: Dictionary = tactics.validate_ford_crossing(
		Vector3(0.4, 0.0, 0.0), Vector3(4.0, 0.0, 0.0), Vector3.ZERO, 1.8
	)
	assert_almost_eq(float(wading["speed_multiplier"]), 0.65, 0.001)
