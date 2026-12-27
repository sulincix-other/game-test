extends "res://tests/framework/test_case.gd"
## StrategicPlanner tests: profiles, resource priorities, worker allocation,
## age pacing, building/counter rankings, attack/retreat/siege trees and
## deterministic seeded plan_tick packets.

func _planner(profile_id: StringName, seed_value: int = 42) -> StrategicPlanner:
	var planner := StrategicPlanner.new()
	var profile: AiProfileDefinition = AiProfileDefinition.load_profile(profile_id)
	assert_not_null(profile, "profile %s must load" % String(profile_id))
	planner.configure(profile, seed_value)
	return planner


func _ids(ranked: Array[Dictionary]) -> Array[StringName]:
	var result: Array[StringName] = []
	for entry: Dictionary in ranked:
		result.append(entry["unit_id"] as StringName)
	return result


func _rich_resources() -> Dictionary:
	return {"wood": 500, "food": 500, "gold": 500, "stone": 500, "iron": 500, "mana": 500}


func test_configure_reset_and_profile_accessors() -> void:
	var planner: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher", 7)
	assert_eq(planner.get_profile_id(), &"ai_profile.aggressive_rusher")
	assert_eq(planner.get_seed(), 7)
	assert_not_null(planner.get_profile())
	assert_eq(planner.get_tick_count(), 0)
	assert_eq(planner.get_last_decision(), {})
	var fallback := StrategicPlanner.new()
	fallback.configure(null, 5)
	assert_not_null(fallback.get_profile(), "null profile falls back to default")
	assert_eq(fallback.get_seed(), 5)
	fallback.reset(11)
	assert_eq(fallback.get_seed(), 11)
	planner.set_profile(AiProfileDefinition.load_profile(&"ai_profile.turtle_defender"))
	assert_eq(planner.get_profile_id(), &"ai_profile.turtle_defender")


func test_resource_priorities_per_profile_and_normalized() -> void:
	var rich: Dictionary = {"resources": _rich_resources()}
	for profile_id: StringName in [
		&"ai_profile.aggressive_rusher", &"ai_profile.turtle_defender", &"ai_profile.economic_boomer",
		&"ai_profile.naval_dominator", &"ai_profile.magic_arcane",
	]:
		var planner: StrategicPlanner = _planner(profile_id)
		var weights: Dictionary = planner.get_resource_priorities(rich)
		assert_eq(weights.size(), 6, "%s exposes six resource weights" % String(profile_id))
		var total: float = 0.0
		for kind: StringName in AiProfileDefinition.RESOURCE_KINDS:
			assert_true(weights.has(kind), "%s missing %s" % [String(profile_id), String(kind)])
			assert_greater(float(weights[kind]), 0.0)
			total += float(weights[kind])
		assert_almost_eq(total, 1.0, 0.002, "%s weights sum to 1" % String(profile_id))
		assert_almost_eq(planner.get_resource_priority(&"wood", rich), float(weights[&"wood"]), 0.0001)
	var rusher: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher")
	var turtle: StrategicPlanner = _planner(&"ai_profile.turtle_defender")
	var boomer: StrategicPlanner = _planner(&"ai_profile.economic_boomer")
	var naval: StrategicPlanner = _planner(&"ai_profile.naval_dominator")
	var arcane: StrategicPlanner = _planner(&"ai_profile.magic_arcane")
	# Damage-type-independent profile signatures on rich (no low-stock noise) state.
	assert_greater(rusher.get_resource_priority(&"food", rich), rusher.get_resource_priority(&"stone", rich), "rusher favours food over stone")
	assert_greater(turtle.get_resource_priority(&"stone", rich), rusher.get_resource_priority(&"stone", rich), "turtle values stone more")
	assert_greater(boomer.get_resource_priority(&"gold", rich), boomer.get_resource_priority(&"stone", rich), "boomer favours gold")
	assert_greater(naval.get_resource_priority(&"wood", rich), boomer.get_resource_priority(&"wood", rich), "naval favours wood")
	assert_greater(arcane.get_resource_priority(&"mana", rich), 0.3, "arcane weights mana heavily")


func test_resource_priorities_react_to_state() -> void:
	var rusher: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher")
	var turtle: StrategicPlanner = _planner(&"ai_profile.turtle_defender")
	var rich: Dictionary = {"resources": _rich_resources()}
	var low_wood: Dictionary = {"resources": {"wood": 0, "food": 500, "gold": 500, "stone": 500, "iron": 500, "mana": 500}}
	assert_greater(rusher.get_resource_priority(&"wood", low_wood), rusher.get_resource_priority(&"wood", rich), "low stock boosts that resource weight")
	var threatened: Dictionary = {"resources": _rich_resources(), "threat_level": 0.8}
	assert_greater(turtle.get_resource_priority(&"stone", threatened), turtle.get_resource_priority(&"stone", rich), "home threat boosts stone for defense")
	var age_ready: Dictionary = {"resources": _rich_resources(), "can_advance_age": true}
	assert_greater(turtle.get_resource_priority(&"gold", age_ready), turtle.get_resource_priority(&"gold", rich), "age advance boosts gold")
	var early: Dictionary = {"resources": _rich_resources(), "time": 10.0}
	var late: Dictionary = {"resources": _rich_resources(), "time": 400.0}
	assert_greater(rusher.get_resource_priority(&"gold", early), rusher.get_resource_priority(&"gold", late), "rush window boosts army gold early")


func test_worker_allocation_sums_and_profile_flavors() -> void:
	var empty_state: Dictionary = {"resources": _rich_resources()}
	for profile_id: StringName in [
		&"ai_profile.aggressive_rusher", &"ai_profile.turtle_defender", &"ai_profile.economic_boomer",
		&"ai_profile.naval_dominator", &"ai_profile.magic_arcane",
	]:
		var planner: StrategicPlanner = _planner(profile_id)
		for count: int in [0, 1, 3, 6, 9]:
			var allocation: Dictionary = planner.get_worker_allocation(count, empty_state)
			var total: int = 0
			for kind: StringName in AiProfileDefinition.RESOURCE_KINDS:
				assert_true(int(allocation[kind]) >= 0, "non-negative allocation")
				total += int(allocation[kind])
			assert_eq(total, count, "%s allocation sums to %d" % [String(profile_id), count])
		assert_eq(int((planner.get_worker_allocation(0, {}) as Dictionary)[&"wood"]), 0)
	var boomer_alloc: Dictionary = _planner(&"ai_profile.economic_boomer").get_worker_allocation(6, empty_state)
	assert_greater(float(boomer_alloc[&"gold"]), 0.0)
	assert_eq(int(boomer_alloc[&"iron"]), 0, "boomer does not assign landed workers to iron")
	assert_eq(int(boomer_alloc[&"mana"]), 0, "boomer does not assign landed workers to mana")
	var arcane_alloc: Dictionary = _planner(&"ai_profile.magic_arcane").get_worker_allocation(6, empty_state)
	assert_greater(float(arcane_alloc[&"mana"]), 0.0, "arcane assigns workers to mana")
	var naval_alloc: Dictionary = _planner(&"ai_profile.naval_dominator").get_worker_allocation(6, empty_state)
	assert_greater(float(naval_alloc[&"wood"]), float(naval_alloc[&"stone"]), "naval prioritises wood workers")
	var again: Dictionary = _planner(&"ai_profile.economic_boomer").get_worker_allocation(6, empty_state)
	assert_eq(again, boomer_alloc, "allocation is deterministic")
	var all_zero: Dictionary = _planner(&"ai_profile.turtle_defender").get_worker_allocation(-3, empty_state)
	for kind: StringName in AiProfileDefinition.RESOURCE_KINDS:
		assert_eq(int(all_zero[kind]), 0)


func test_age_pacing_boom_vs_rush() -> void:
	var boomer: StrategicPlanner = _planner(&"ai_profile.economic_boomer")
	var rusher: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher")
	var naval: StrategicPlanner = _planner(&"ai_profile.naval_dominator")
	var state: Dictionary = {"can_advance_age": true, "own_army": [{"value": 30.0}], "time": 100.0}
	assert_true(boomer.should_advance_age(state), "boomer advances as soon as affordable")
	assert_false(rusher.should_advance_age(state), "rusher holds age with a small early army")
	assert_false(rusher.should_advance_age({"can_advance_age": false, "own_army": [], "time": 900.0}))
	assert_true(rusher.should_advance_age({"can_advance_age": true, "must_advance_age": true}))
	var ready_army: Array = [{"value": 30.0}, {"value": 30.0}, {"value": 30.0}, {"value": 30.0}]
	assert_false(rusher.should_advance_age({"can_advance_age": true, "own_army": ready_army, "time": 20.0}), "before half of first timing")
	assert_true(rusher.should_advance_age({"can_advance_age": true, "own_army": ready_army, "time": 40.0}), "after half of first timing with 4+ units")
	assert_false(naval.should_advance_age({"can_advance_age": true, "own_army": [{"value": 30.0}], "time": 200.0}))
	assert_true(naval.should_advance_age({"can_advance_age": true, "own_army": ready_army, "time": 200.0}))


func test_building_rankings_follow_profile_and_state() -> void:
	var rich: Dictionary = {"resources": _rich_resources(), "has_water": true}
	var boomer: StrategicPlanner = _planner(&"ai_profile.economic_boomer")
	var boomer_order: Array[StringName] = boomer.rank_buildings(rich)
	assert_eq(boomer_order[0], &"building.resource_camp", "boomer opens with economy building")
	var filtered: Array[StringName] = boomer.rank_buildings({
		"resources": _rich_resources(),
		"available_buildings": [&"building.barracks", &"building.market"],
	})
	assert_eq(filtered, [&"building.market", &"building.barracks"] as Array[StringName], "available_buildings filter keeps profile order")
	var naval: StrategicPlanner = _planner(&"ai_profile.naval_dominator")
	assert_eq(naval.rank_buildings(rich)[0], &"building.dock", "naval opens dock on water maps")
	var turtle: StrategicPlanner = _planner(&"ai_profile.turtle_defender")
	var calm: Array[StringName] = turtle.rank_buildings(rich)
	var under_attack: Array[StringName] = turtle.rank_buildings({"resources": _rich_resources(), "threat_level": 0.9})
	assert_true(calm.find(&"building.resource_camp") < calm.find(&"building.watchtower"), "calm turtle builds economy before tower")
	assert_true(under_attack.find(&"building.watchtower") < under_attack.find(&"building.resource_camp"), "threat moves watchtower forward")
	var arcane: StrategicPlanner = _planner(&"ai_profile.magic_arcane")
	var plain: Array[StringName] = arcane.rank_buildings(rich)
	var required: Array[StringName] = arcane.rank_buildings({
		"resources": _rich_resources(), "age_required_buildings": [&"building.university"],
	})
	assert_true(plain.find(&"building.university") > plain.find(&"building.archery_range"), "baseline keeps authored order")
	assert_true(required.find(&"building.university") < required.find(&"building.archery_range"), "age-required building jumps ahead")
	assert_eq(StrategicPlanner.new().rank_buildings(rich), [] as Array[StringName], "unconfigured planner returns empty")


func test_production_rankings_delegate_to_counter_production() -> void:
	var rusher: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher")
	var state: Dictionary = {
		"enemy_units": [&"unit.cavalry", &"unit.cavalry", &"unit.archer"],
		"available_units": [&"unit.militia", &"unit.spearman", &"unit.archer", &"unit.catapult"],
	}
	var ranked: Array[Dictionary] = rusher.rank_production(state)
	assert_eq(ranked[0]["unit_id"], &"unit.spearman", "rusher counters cavalry with spearmen")
	assert_eq(ranked.size(), 4)
	for entry: Dictionary in ranked:
		assert_true(entry.has("score") and entry.has("rank") and entry.has("reasons"))
	var poor: Dictionary = {
		"enemy_units": [&"unit.cavalry", &"unit.cavalry"],
		"available_units": [&"unit.spearman", &"unit.archer"],
		"resources": {"wood": 40, "gold": 30},
		"affordable_only": true,
	}
	var affordable: Array[Dictionary] = rusher.rank_production(poor)
	assert_eq(_ids(affordable), [&"unit.archer"] as Array[StringName], "unaffordable spearman filtered")
	assert_eq(rusher.rank_production({"available_units": []}).size(), 0)


func test_retreat_tree_losses_health_morale_and_overwhelm() -> void:
	var rusher: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher")
	var turtle: StrategicPlanner = _planner(&"ai_profile.turtle_defender")
	var calm_enemy: Array = [{"value": 10.0}]
	var no_army: Dictionary = rusher.evaluate_retreat({"own_army": [], "enemy_army": calm_enemy})
	assert_false(bool(no_army["retreat"]))
	assert_eq(no_army["reason"], &"no_army")
	var half_lost: Dictionary = {
		"own_army": [{"value": 100.0, "health_ratio": 1.0, "morale": 100.0}],
		"army_start_value": 200.0, "enemy_army": calm_enemy,
	}
	assert_almost_eq(float(rusher.evaluate_retreat(half_lost)["loss_ratio"]), 0.5, 0.0001)
	assert_false(bool(rusher.evaluate_retreat(half_lost)["retreat"]), "rusher tolerates 50% losses (threshold 0.6)")
	var turtle_retreat: Dictionary = turtle.evaluate_retreat(half_lost)
	assert_true(bool(turtle_retreat["retreat"]), "turtle retreats at 50% losses (threshold 0.3)")
	assert_eq(turtle_retreat["reason"], &"losses")
	var low_health: Dictionary = {
		"own_army": [{"value": 100.0, "health_ratio": 0.2, "morale": 100.0}],
		"army_start_value": 100.0, "enemy_army": calm_enemy,
	}
	var health_decision: Dictionary = turtle.evaluate_retreat(low_health)
	assert_true(bool(health_decision["retreat"]))
	assert_eq(health_decision["reason"], &"health")
	var low_morale: Dictionary = {
		"own_army": [{"value": 100.0, "health_ratio": 1.0, "morale": 10.0}],
		"army_start_value": 100.0, "enemy_army": calm_enemy,
	}
	var morale_decision: Dictionary = turtle.evaluate_retreat(low_morale)
	assert_true(bool(morale_decision["retreat"]))
	assert_eq(morale_decision["reason"], &"morale")
	var rusher_morale: Dictionary = rusher.evaluate_retreat(low_morale)
	assert_true(bool(rusher_morale["retreat"]), "rusher morale floor 18 also triggers at morale 10")
	assert_eq(rusher_morale["reason"], &"morale")
	var steady_morale: Dictionary = {
		"own_army": [{"value": 100.0, "health_ratio": 1.0, "morale": 25.0}],
		"army_start_value": 100.0, "enemy_army": calm_enemy,
	}
	assert_false(bool(rusher.evaluate_retreat(steady_morale)["retreat"]), "rusher morale floor 18 holds at morale 25")
	var overwhelmed: Dictionary = {
		"own_army": [{"value": 40.0, "health_ratio": 1.0, "morale": 100.0}],
		"army_start_value": 40.0, "enemy_army": [{"value": 300.0}], "threat_level": 0.9,
	}
	var overwhelmed_decision: Dictionary = turtle.evaluate_retreat(overwhelmed)
	assert_true(bool(overwhelmed_decision["retreat"]))
	assert_eq(overwhelmed_decision["reason"], &"overwhelmed")


func test_attack_tree_timing_advantage_and_opportunism() -> void:
	var rusher: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher")
	var turtle: StrategicPlanner = _planner(&"ai_profile.turtle_defender")
	var magic: StrategicPlanner = _planner(&"ai_profile.magic_arcane")
	var base: Dictionary = {
		"time": 500.0,
		"own_army": [{"unit_id": &"unit.spearman", "value": 100.0}],
		"enemy_army": [{"unit_id": &"unit.archer", "value": 80.0}],
	}
	var rusher_decision: Dictionary = rusher.evaluate_attack(base)
	assert_true(bool(rusher_decision["attack"]), "rusher attacks at 1.25 advantage after timing")
	assert_eq(rusher_decision["reason"], &"advantage")
	assert_true(bool(rusher_decision["timing_reached"]))
	assert_almost_eq(float(rusher_decision["advantage"]), 1.25, 0.0001)
	assert_less_equal(float(rusher_decision["threshold"]), 0.8, "rusher aggression lowers its threshold")
	var turtle_decision: Dictionary = turtle.evaluate_attack(base)
	assert_false(bool(turtle_decision["attack"]), "turtle wants a much larger advantage")
	assert_eq(turtle_decision["reason"], &"need_advantage")
	assert_greater(float(turtle_decision["threshold"]), 1.5)
	assert_eq(turtle_decision["target_kind"], &"")
	var early: Dictionary = base.duplicate(true)
	early["time"] = 30.0
	var early_decision: Dictionary = rusher.evaluate_attack(early)
	assert_false(bool(early_decision["attack"]))
	assert_eq(early_decision["reason"], &"waiting_timing")
	assert_false(bool(early_decision["timing_reached"]))
	var crush: Dictionary = {
		"time": 30.0,
		"own_army": [{"value": 100.0}, {"value": 100.0}],
		"enemy_army": [{"value": 40.0}],
	}
	var opportunity: Dictionary = rusher.evaluate_attack(crush)
	assert_true(bool(opportunity["attack"]), "aggressive rusher seizes an opportunistic early window")
	assert_eq(opportunity["reason"], &"opportunistic")
	assert_false(bool(turtle.evaluate_attack(crush)["attack"]), "turtle never takes opportunistic fights")
	var held: Dictionary = base.duplicate(true)
	held["threat_level"] = 0.8
	var held_decision: Dictionary = turtle.evaluate_attack(held)
	assert_false(bool(held_decision["attack"]))
	assert_eq(held_decision["reason"], &"home_threat")
	var magic_held: Dictionary = base.duplicate(true)
	magic_held["threat_level"] = 0.8
	assert_eq(magic.evaluate_attack(magic_held)["reason"], &"home_threat")
	var target_decision: Dictionary = rusher.evaluate_attack({
		"time": 500.0,
		"own_army": [{"value": 200.0}],
		"enemy_army": [{"value": 50.0, "position": Vector3(4.0, 0.0, 4.0)}, {"value": 50.0, "position": Vector3(8.0, 0.0, 4.0)}],
	})
	assert_true(bool(target_decision["attack"]))
	assert_eq(target_decision["target_kind"], &"army")
	assert_true((target_decision["target_position"] as Vector3).is_equal_approx(Vector3(6.0, 0.0, 4.0)))
	var base_only: Dictionary = rusher.evaluate_attack({
		"time": 500.0, "own_army": [{"value": 200.0}], "enemy_army": [],
		"enemy_buildings": [{"building_id": &"building.campfire", "position": Vector3(12.0, 0.0, 0.0)}],
	})
	assert_eq(base_only["target_kind"], &"base")
	assert_true((base_only["target_position"] as Vector3).is_equal_approx(Vector3(12.0, 0.0, 0.0)))


func test_siege_tree_fortifications_advantage_and_siege_units() -> void:
	var rusher: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher")
	var turtle: StrategicPlanner = _planner(&"ai_profile.turtle_defender")
	var fort_state: Dictionary = {
		"time": 500.0,
		"own_army": [{"value": 150.0}, {"unit_id": &"unit.catapult", "role": &"siege", "value": 100.0}],
		"enemy_army": [{"value": 80.0}],
		"own_base_position": Vector3.ZERO,
		"enemy_buildings": [
			{"building_id": &"building.wooden_wall", "position": Vector3(6.0, 0.0, 0.0)},
			{"building_id": &"building.watchtower", "position": Vector3(10.0, 0.0, 5.0)},
			{"building_id": &"building.market", "position": Vector3(1.0, 0.0, 0.0)},
		],
	}
	var siege: Dictionary = rusher.evaluate_siege(fort_state)
	assert_true(bool(siege["siege"]))
	assert_eq(siege["reason"], &"siege_ready")
	assert_eq(int(siege["fortification_count"]), 2, "market is not a fortification")
	assert_eq(int(siege["own_siege_units"]), 1)
	assert_eq(siege["target_building_id"], &"building.wooden_wall", "nearest fortification to base is targeted")
	assert_true((siege["target_position"] as Vector3).is_equal_approx(Vector3(6.0, 0.0, 0.0)))
	var attack_with_siege: Dictionary = rusher.evaluate_attack(fort_state)
	assert_true(bool(attack_with_siege["attack"]))
	assert_eq(attack_with_siege["target_kind"], &"fortification")
	var no_forts: Dictionary = fort_state.duplicate(true)
	no_forts["enemy_buildings"] = [{"building_id": &"building.market", "position": Vector3(1.0, 0.0, 0.0)}]
	var none: Dictionary = rusher.evaluate_siege(no_forts)
	assert_false(bool(none["siege"]))
	assert_eq(none["reason"], &"no_fortifications")
	var turtle_no_siege: Dictionary = {
		"own_army": [{"value": 400.0}], "enemy_army": [{"value": 80.0}],
		"enemy_buildings": [{"building_id": &"building.guard_tower", "position": Vector3(5.0, 0.0, 0.0)}],
	}
	var turtle_decision: Dictionary = turtle.evaluate_siege(turtle_no_siege)
	assert_false(bool(turtle_decision["siege"]), "turtle without siege units declines to siege")
	assert_eq(turtle_decision["reason"], &"no_siege_units")
	var rusher_rush: Dictionary = rusher.evaluate_siege(turtle_no_siege)
	assert_true(bool(rusher_rush["siege"]), "aggressive rusher can rush siege with a huge lead")
	assert_eq(rusher_rush["target_building_id"], &"building.guard_tower")
	var weak: Dictionary = {
		"own_army": [{"value": 60.0}, {"role": &"siege", "value": 20.0}], "enemy_army": [{"value": 200.0}],
		"enemy_buildings": [{"building_id": &"building.watchtower", "position": Vector3(5.0, 0.0, 0.0)}],
	}
	assert_eq(rusher.evaluate_siege(weak)["reason"], &"need_advantage")


func test_plan_tick_stances_and_packet_shape() -> void:
	var rusher: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher", 5)
	var turtle: StrategicPlanner = _planner(&"ai_profile.turtle_defender", 5)
	var attack_state: Dictionary = {
		"time": 200.0,
		"own_army": [{"unit_id": &"unit.spearman", "value": 120.0, "health_ratio": 1.0, "morale": 90.0}],
		"enemy_army": [{"unit_id": &"unit.cavalry", "value": 60.0}],
		"enemy_units": [&"unit.cavalry", &"unit.cavalry"],
		"available_units": [&"unit.spearman", &"unit.archer"],
		"available_buildings": [&"building.barracks", &"building.resource_camp"],
		"resources": _rich_resources(),
		"own_base_position": Vector3.ZERO,
		"worker_count": 4,
		"threat": {"threat_level": 0.0, "threats": []},
	}
	var attack_packet: Dictionary = rusher.plan_tick(attack_state)
	assert_eq(attack_packet["profile_id"], &"ai_profile.aggressive_rusher")
	assert_eq(int(attack_packet["tick"]), 1)
	assert_eq(attack_packet["stance"], &"attack")
	assert_true(bool(attack_packet["attack"]))
	assert_false(bool(attack_packet["defend"]) or bool(attack_packet["retreat"]))
	assert_eq(attack_packet["train_next"], &"unit.spearman")
	assert_eq(attack_packet["build_next"], &"building.barracks")
	assert_eq((attack_packet["build_rankings"] as Array).size(), 2)
	for key: String in [
		"threat_level", "attack_advantage", "attack_threshold", "attack_target_kind",
		"attack_target_position", "defend_position", "retreat_position", "siege_target_position",
		"siege_target_building_id", "train_rankings", "worker_allocation", "resource_priorities",
		"advance_age", "reasons",
	]:
		assert_true(attack_packet.has(key), "packet missing key %s" % key)
	assert_true((attack_packet["reasons"] as Array).has(&"attack_window"))
	var allocated_workers: int = 0
	for kind: StringName in AiProfileDefinition.RESOURCE_KINDS:
		allocated_workers += int((attack_packet["worker_allocation"] as Dictionary).get(kind, 0))
	assert_eq(allocated_workers, 4)
	assert_eq(rusher.get_tick_count(), 1)
	assert_false(rusher.get_last_decision().is_empty())
	# Defend stance: turtle with home threat hotspot and no attack advantage.
	var defend_state: Dictionary = {
		"time": 200.0,
		"own_army": [{"unit_id": &"unit.archer", "value": 40.0, "health_ratio": 1.0, "morale": 90.0}],
		"enemy_army": [{"unit_id": &"unit.cavalry", "value": 120.0}],
		"own_base_position": Vector3.ZERO,
		"threat": {"threat_level": 0.6, "threats": [{"position": Vector3(5.0, 0.0, 2.0), "threat": 0.6}]},
	}
	var defend_packet: Dictionary = turtle.plan_tick(defend_state)
	assert_eq(defend_packet["stance"], &"defend")
	assert_true(bool(defend_packet["defend"]))
	assert_true((defend_packet["defend_position"] as Vector3).is_equal_approx(Vector3(5.0, 0.0, 2.0)))
	# Retreat stance: turtle has lost half its army and retreats away from hotspot.
	var retreat_state: Dictionary = {
		"time": 200.0, "own_army": [{"unit_id": &"unit.archer", "value": 100.0, "health_ratio": 1.0, "morale": 100.0}],
		"army_start_value": 200.0, "enemy_army": [{"value": 20.0}],
		"own_base_position": Vector3.ZERO,
		"threat": {"threat_level": 0.2, "threats": [{"position": Vector3(5.0, 0.0, 0.0), "threat": 0.2}]},
	}
	var retreat_packet: Dictionary = turtle.plan_tick(retreat_state)
	assert_eq(retreat_packet["stance"], &"retreat")
	assert_true(bool(retreat_packet["retreat"]))
	assert_eq(retreat_packet["retreat_reason"], &"losses")
	assert_true((retreat_packet["retreat_position"] as Vector3).is_equal_approx(Vector3(-6.0, 0.0, 0.0)))
	assert_true((retreat_packet["reasons"] as Array).has(&"retreat"))
	# Build-up stance: no enemies, before first attack timing.
	var build_state: Dictionary = {
		"time": 10.0, "own_army": [{"unit_id": &"unit.militia", "value": 30.0}], "enemy_army": [],
		"threat": {"threat_level": 0.0, "threats": []}, "can_advance_age": false,
	}
	var build_packet: Dictionary = rusher.plan_tick(build_state)
	assert_eq(build_packet["stance"], &"build_up")
	assert_false(bool(build_packet["attack"]))
	assert_true((build_packet["reasons"] as Array).has(&"build_up"))
	# Attack + siege stance includes committed siege target.
	var siege_state: Dictionary = attack_state.duplicate(true)
	siege_state["own_army"] = [{"value": 200.0}, {"unit_id": &"unit.catapult", "role": &"siege", "value": 80.0}]
	siege_state["enemy_buildings"] = [{"building_id": &"building.watchtower", "position": Vector3(9.0, 0.0, 0.0)}]
	var siege_packet: Dictionary = rusher.plan_tick(siege_state)
	assert_eq(siege_packet["stance"], &"attack")
	assert_true(bool(siege_packet["siege"]))
	assert_eq(siege_packet["attack_target_kind"], &"fortification")
	assert_eq(siege_packet["siege_target_building_id"], &"building.watchtower")
	assert_true((siege_packet["reasons"] as Array).has(&"commit_siege"))


func test_plan_tick_is_deterministic_for_seed_and_profile() -> void:
	var profile: AiProfileDefinition = AiProfileDefinition.load_profile(&"ai_profile.turtle_defender")
	var first := StrategicPlanner.new()
	var second := StrategicPlanner.new()
	first.configure(profile, 1337)
	second.configure(profile, 1337)
	var states: Array[Dictionary] = [
		{"time": 20.0, "own_army": [{"value": 30.0}], "enemy_army": [], "worker_count": 3, "resources": {"wood": 200, "food": 150, "gold": 120, "stone": 60}},
		{"time": 60.0, "own_army": [{"value": 60.0}], "enemy_army": [{"value": 40.0}], "threat_level": 0.2, "worker_count": 4},
		{"time": 120.0, "own_army": [{"value": 90.0}], "enemy_army": [{"value": 40.0}], "threat_level": 0.5, "hotspots": [{"position": Vector3(4.0, 0.0, 0.0)}]},
		{"time": 300.0, "own_army": [{"value": 200.0}], "enemy_army": [{"value": 60.0}], "threat_level": 0.1},
	]
	for tick_index: int in range(states.size()):
		var a: Dictionary = first.plan_tick(states[tick_index])
		var b: Dictionary = second.plan_tick(states[tick_index])
		assert_eq(a, b, "tick %d packets identical for same seed" % tick_index)
	first.reset(1337)
	assert_eq(first.get_tick_count(), 0)
	assert_eq(first.get_last_decision(), {})
	var replay_a: Dictionary = first.plan_tick(states[0])
	first.reset(1337)
	var replay_b: Dictionary = first.plan_tick(states[0])
	assert_eq(replay_a, replay_b, "reset(seed) reproduces tick 1")


func test_seeded_tiebreak_and_choose_weighted() -> void:
	var tie_profile := AiProfileDefinition.new()
	tie_profile.profile_id = &"ai_profile.tie_probe"
	tie_profile.display_name = "Tie Probe"
	tie_profile.build_priorities = [] as Array[StringName]
	tie_profile.train_priorities = [] as Array[StringName]
	tie_profile.preferred_units = [] as Array[StringName]
	tie_profile.preferred_buildings = [] as Array[StringName]
	tie_profile.counter_weights = {}
	var tie_state: Dictionary = {
		"time": 10.0, "own_army": [], "enemy_army": [], "available_units": [&"unit.archer", &"unit.catapult"],
	}
	var sequence_a: Array[StringName] = []
	var sequence_b: Array[StringName] = []
	var planner_a := StrategicPlanner.new()
	var planner_b := StrategicPlanner.new()
	planner_a.configure(tie_profile, 7)
	planner_b.configure(tie_profile, 99)
	for _index: int in range(16):
		sequence_a.append(planner_a.plan_tick(tie_state)["train_next"] as StringName)
		sequence_b.append(planner_b.plan_tick(tie_state)["train_next"] as StringName)
	planner_a.reset(7)
	var replay: Array[StringName] = []
	for _index: int in range(16):
		replay.append(planner_a.plan_tick(tie_state)["train_next"] as StringName)
	assert_eq(replay, sequence_a, "same seed replays identical tie-break picks")
	assert_true(sequence_a != sequence_b, "different seeds produce different tie-break sequences")
	for pick: StringName in sequence_a:
		assert_true(pick == &"unit.archer" or pick == &"unit.catapult")
	# choose_weighted determinism and edge cases.
	var weighted: StrategicPlanner = _planner(&"ai_profile.aggressive_rusher", 2024)
	var rolls: Array[int] = []
	for _index: int in range(12):
		var pick: int = weighted.choose_weighted([1.0, 2.0, 3.0])
		assert_true(pick >= 0 and pick <= 2)
		rolls.append(pick)
	weighted.reset(2024)
	var replay_rolls: Array[int] = []
	for _index: int in range(12):
		replay_rolls.append(weighted.choose_weighted([1.0, 2.0, 3.0]))
	assert_eq(replay_rolls, rolls, "choose_weighted replays after reset(seed)")
	assert_eq(weighted.choose_weighted([]), -1)
	assert_eq(weighted.choose_weighted([0.0, 0.0]), -1)
	assert_eq(weighted.choose_weighted([0.0, 5.0, 0.0]), 1)
