extends "res://tests/framework/test_case.gd"
## CounterProduction tests: enemy composition analysis, ranked counter picks,
## tag heuristics, duck-typed CounterRules, profile weights and affordability.

class FakeUnitDef:
	var unit_id: StringName = &""
	var role: StringName = &"infantry"
	var tags: Array[StringName] = []
	var damage_type: StringName = &"slash"
	var armor_type: StringName = &"light"
	var movement_domain: StringName = &"land"
	var bonus_damage_by_tag: Dictionary = {}
	var cost: Dictionary = {"wood": 40, "gold": 10}

	func get_cost() -> Dictionary:
		return cost


func _definitions() -> Dictionary:
	var defs: Dictionary = {}
	for short_name: String in [
		"militia", "spearman", "archer", "cavalry", "catapult", "battle_mage",
		"war_galley", "ram_ship", "swordsman", "crossbowman", "knight", "worker",
		"fishing_boat", "pikeman", "healer",
	]:
		var definition: Resource = load("res://data/units/%s.tres" % short_name) as Resource
		if definition != null:
			defs[StringName("unit.%s" % short_name)] = definition
	return defs


func _ids(ranked: Array[Dictionary]) -> Array[StringName]:
	var result: Array[StringName] = []
	for entry: Dictionary in ranked:
		result.append(entry["unit_id"] as StringName)
	return result


func test_analyze_composition_from_unit_ids() -> void:
	var composition: Dictionary = CounterProduction.analyze_enemy_composition([
		&"unit.cavalry", &"unit.cavalry", &"unit.archer",
	])
	assert_almost_eq(float(composition["total"]), 3.0, 0.0001)
	assert_eq(composition["unit_counts"], {&"unit.cavalry": 2.0, &"unit.archer": 1.0})
	assert_almost_eq(float((composition["roles"] as Dictionary)[&"cavalry"]), 2.0 / 3.0, 0.0001)
	assert_almost_eq(float((composition["roles"] as Dictionary)[&"ranged"]), 1.0 / 3.0, 0.0001)
	assert_eq(composition["dominant_unit_id"], &"unit.cavalry")
	assert_true((composition["tags"] as Dictionary).has(&"fast"))
	assert_true((composition["representatives"] as Dictionary).has(&"unit.cavalry"))


func test_analyze_composition_from_entries_with_counts_and_types() -> void:
	var composition: Dictionary = CounterProduction.analyze_enemy_composition([
		{"unit_id": &"unit.royal_guard", "count": 2, "role": &"infantry", "tags": [&"shielded"], "armor_type": &"heavy", "damage_type": &"slash"},
		{"unit_id": &"unit.alchemist", "count": 1, "role": &"ranged", "tags": [&"fire"], "armor_type": &"light", "damage_type": &"fire"},
		{"unit_id": &"unit.worker", "count": 0},
	])
	assert_almost_eq(float(composition["total"]), 3.0, 0.0001)
	assert_almost_eq(float((composition["armor_types"] as Dictionary)[&"heavy"]), 2.0 / 3.0, 0.0001)
	assert_almost_eq(float((composition["damage_types"] as Dictionary)[&"fire"]), 1.0 / 3.0, 0.0001)
	assert_almost_eq(float((composition["tags"] as Dictionary)[&"shielded"]), 2.0 / 3.0, 0.0001)
	assert_almost_eq(float((composition["tags"] as Dictionary)[&"heavy"]), 2.0 / 3.0, 0.0001)
	assert_eq(composition["dominant_unit_id"], &"unit.royal_guard")


func test_analyze_composition_uses_definitions_and_handles_empty() -> void:
	var defs: Dictionary = _definitions()
	var composition: Dictionary = CounterProduction.analyze_enemy_composition([&"unit.spearman", &"unit.battle_mage"], defs)
	assert_true((composition["roles"] as Dictionary).has(&"infantry"))
	assert_true((composition["roles"] as Dictionary).has(&"ranged"))
	assert_true((composition["tags"] as Dictionary).has(&"anti_cavalry"))
	var empty: Dictionary = CounterProduction.analyze_enemy_composition([])
	assert_eq(float(empty["total"]), 0.0)
	assert_eq(empty["dominant_unit_id"], &"")
	assert_eq(CounterProduction.rank_counters(empty, [&"unit.spearman"], null, {}).size(), 1)


func test_rank_vs_cavalry_prefers_anti_cavalry_infantry() -> void:
	var defs: Dictionary = _definitions()
	var enemy: Dictionary = CounterProduction.analyze_enemy_composition(
		[&"unit.cavalry", &"unit.cavalry", &"unit.knight"], defs
	)
	var ranked: Array[Dictionary] = CounterProduction.rank_counters(
		enemy, [&"unit.militia", &"unit.spearman", &"unit.archer", &"unit.catapult", &"unit.cavalry"], null,
		{"definitions": defs}
	)
	assert_eq(ranked[0]["unit_id"], &"unit.spearman", "spearman is the top anti-cavalry answer")
	assert_greater(float(ranked[0]["score"]), float(ranked[1]["score"]))
	assert_greater(float(ranked[1]["score"]), float(ranked[ranked.size() - 1]["score"]))
	assert_eq(CounterProduction.choose_counter(enemy, [&"unit.archer", &"unit.spearman"], null, {"definitions": defs}), &"unit.spearman")
	assert_greater(float(ranked[0]["score"]), 2.5, "anti-cavalry bonus is substantial")
	var archer_entry: Dictionary = {}
	var catapult_entry: Dictionary = {}
	for entry: Dictionary in ranked:
		if entry["unit_id"] == &"unit.archer":
			archer_entry = entry
		elif entry["unit_id"] == &"unit.catapult":
			catapult_entry = entry
	assert_greater(float(catapult_entry["score"]), 1.2, "siege gains vs the heavy knight in the enemy mix")
	assert_almost_eq(float(archer_entry["score"]), 1.0, 0.0001, "plain archers are neutral vs cavalry without anti-cavalry tags")


func test_rank_vs_ranged_siege_and_infantry() -> void:
	var defs: Dictionary = _definitions()
	var available: Array = [&"unit.militia", &"unit.spearman", &"unit.archer", &"unit.cavalry", &"unit.catapult", &"unit.battle_mage"]
	var vs_ranged: Array[Dictionary] = CounterProduction.rank_counters(
		[&"unit.archer", &"unit.archer", &"unit.crossbowman"], available, null, {"definitions": defs}
	)
	assert_eq(vs_ranged[0]["unit_id"], &"unit.cavalry", "cavalry hunts ranged units")
	var vs_siege: Array[Dictionary] = CounterProduction.rank_counters(
		[&"unit.catapult", &"unit.catapult"], available, null, {"definitions": defs}
	)
	assert_eq(vs_siege[0]["unit_id"], &"unit.cavalry", "cavalry hunts siege")
	var vs_infantry: Array[Dictionary] = CounterProduction.rank_counters(
		[&"unit.swordsman", &"unit.militia", &"unit.swordsman"], available, null, {"definitions": defs}
	)
	var top_id: StringName = vs_infantry[0]["unit_id"] as StringName
	assert_true(top_id == &"unit.archer" or top_id == &"unit.battle_mage" or top_id == &"unit.catapult", "ranged/area answers infantry, got %s" % String(top_id))
	var scores: Dictionary = {}
	for entry: Dictionary in vs_infantry:
		scores[entry["unit_id"]] = float(entry["score"])
	assert_greater(float(scores[&"unit.archer"]), float(scores[&"unit.cavalry"]), "ranged beats infantry better than cavalry")


func test_rank_vs_naval_prefers_warships_and_respects_water() -> void:
	var defs: Dictionary = _definitions()
	var enemy: Dictionary = CounterProduction.analyze_enemy_composition([&"unit.war_galley", &"unit.ram_ship"], defs)
	var available: Array = [&"unit.spearman", &"unit.archer", &"unit.war_galley", &"unit.ram_ship", &"unit.fishing_boat"]
	var with_water: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {"definitions": defs, "has_water": true})
	assert_eq(with_water[0]["unit_id"], &"unit.ram_ship", "ram ship is the anti-naval pick")
	var ids_with_water: Array[StringName] = _ids(with_water)
	assert_true(ids_with_water.has(&"unit.war_galley"))
	assert_false(ids_with_water.has(&"unit.fishing_boat"), "worker ships are excluded from combat picks")
	var without_water: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {"definitions": defs, "has_water": false})
	for entry: Dictionary in without_water:
		assert_false(bool(entry["is_naval"]), "naval candidates filtered when no water")


func test_rank_vs_heavy_armor_uses_counter_rules_matrix_and_tags() -> void:
	var defs: Dictionary = _definitions()
	var enemy: Dictionary = CounterProduction.analyze_enemy_composition([
		{"unit_id": &"unit.knight", "count": 3, "role": &"infantry", "armor_type": &"heavy"},
	], defs)
	var ranked: Array[Dictionary] = CounterProduction.rank_counters(
		enemy, [&"unit.militia", &"unit.battle_mage", &"unit.crossbowman", &"unit.archer", &"unit.cavalry"], null,
		{"definitions": defs}
	)
	var scores: Dictionary = {}
	for entry: Dictionary in ranked:
		scores[entry["unit_id"]] = float(entry["score"])
	assert_greater(float(scores[&"unit.battle_mage"]), float(scores[&"unit.archer"]), "magic beats heavy armor better than plain bow")
	assert_greater(float(scores[&"unit.crossbowman"]), float(scores[&"unit.archer"]), "crossbow pierces heavy armor")
	assert_greater(float(scores[&"unit.battle_mage"]), float(scores[&"unit.cavalry"]), "heavy infantry is not countered by cavalry")
	# Duck-typed CounterRules multiplier path (blunt 1.25x vs heavy, slash 0.8x).
	var heavy_enemy: Dictionary = CounterProduction.analyze_enemy_composition([
		{"unit_id": &"unit.knight", "armor_type": &"heavy", "role": &"cavalry"},
	])
	var pair: Array[Dictionary] = CounterProduction.rank_counters(heavy_enemy, [
		{"unit_id": &"unit.b_slash", "role": &"infantry", "damage_type": &"slash"},
		{"unit_id": &"unit.a_blunt", "role": &"infantry", "damage_type": &"blunt"},
	], null, {})
	assert_eq(pair[0]["unit_id"], &"unit.a_blunt")
	if CounterProduction.has_counter_rules():
		assert_greater(float(pair[0]["score"]), float(pair[1]["score"]) + 0.5, "CounterRules matrix differentiates blunt from slash")


func test_explicit_bonus_damage_by_tag_boosts_candidate() -> void:
	var enemy: Dictionary = CounterProduction.analyze_enemy_composition([&"unit.cavalry", &"unit.cavalry"])
	var plain: float = CounterProduction.score_candidate(
		{"unit_id": &"unit.plain", "role": &"infantry", "damage_type": &"slash"}, enemy
	)
	var bonused: float = CounterProduction.score_candidate(
		{"unit_id": &"unit.bonused", "role": &"infantry", "damage_type": &"slash", "bonus_damage_by_tag": {"cavalry": 2.0}}, enemy
	)
	assert_greater(bonused, plain + 1.0, "explicit tag bonus adds to score")
	var fake_def := FakeUnitDef.new()
	fake_def.unit_id = &"unit.mystery"
	fake_def.role = &"cavalry"
	var ranged_enemy: Dictionary = CounterProduction.analyze_enemy_composition([&"unit.archer", &"unit.archer"])
	var resolved: float = CounterProduction.score_candidate(
		&"unit.mystery", ranged_enemy, {}, {"definitions": {&"unit.mystery": fake_def}}
	)
	var unresolved: float = CounterProduction.score_candidate(&"unit.mystery", ranged_enemy, {}, {})
	assert_greater(resolved, unresolved, "definitions resolve roles for tokenless candidates")
	assert_almost_eq(unresolved, 1.0, 0.0001)
	assert_greater(resolved, 2.0)


func test_counter_weights_and_profile_preferences() -> void:
	var defs: Dictionary = _definitions()
	var enemy: Dictionary = CounterProduction.analyze_enemy_composition([&"unit.swordsman", &"unit.swordsman"], defs)
	var available: Array = [&"unit.archer", &"unit.cavalry", &"unit.spearman"]
	var baseline: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {"definitions": defs})
	assert_eq(baseline[0]["unit_id"], &"unit.archer")
	var zeroed: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {
		"definitions": defs, "counter_weights": {&"unit.archer": 0.0},
	})
	for entry: Dictionary in zeroed:
		assert_true(entry["unit_id"] != &"unit.archer" or float(entry["score"]) == 0.0)
	assert_true(zeroed[zeroed.size() - 1]["unit_id"] == &"unit.archer" or float(zeroed[zeroed.size() - 1]["score"]) == 0.0)
	var profile: AiProfileDefinition = AiProfileDefinition.load_profile(&"ai_profile.naval_dominator")
	assert_not_null(profile)
	if profile != null:
		var naval_enemy: Dictionary = CounterProduction.analyze_enemy_composition([&"unit.war_galley"], defs)
		var naval_ranked: Array[Dictionary] = CounterProduction.rank_counters(
			naval_enemy, [&"unit.archer", &"unit.war_galley", &"unit.ram_ship"], profile, {"definitions": defs}
		)
		assert_eq(naval_ranked[0]["unit_id"], &"unit.ram_ship")
		assert_true((naval_ranked[0]["reasons"] as Array).has(&"counter_rules_pick") or float(naval_ranked[0]["score"]) > 2.0)
		var preferred_enemy: Dictionary = CounterProduction.analyze_enemy_composition([], defs)
		var neutral: Array[Dictionary] = CounterProduction.rank_counters(
			preferred_enemy, [&"unit.archer", &"unit.ram_ship"], profile, {"definitions": defs}
		)
		assert_eq(neutral[0]["unit_id"], &"unit.ram_ship", "profile counter weights and preferences boost its pick")


func test_affordability_filters_candidates() -> void:
	var defs: Dictionary = _definitions()
	var enemy: Array = [&"unit.cavalry", &"unit.cavalry"]
	var available: Array = [&"unit.spearman", &"unit.archer"]
	var rich: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {
		"definitions": defs, "resources": {"wood": 500, "gold": 500},
	})
	assert_eq(rich.size(), 2)
	var poor: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {
		"definitions": defs, "resources": {"wood": 40, "gold": 30},
	})
	assert_eq(poor.size(), 1, "spearman costs 50 wood + 25 gold, archer 35 + 25")
	assert_eq(poor[0]["unit_id"], &"unit.archer")
	var lenient: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {
		"definitions": defs, "resources": {"wood": 0, "gold": 0}, "affordable_only": false,
	})
	assert_eq(lenient.size(), 2, "affordable_only=false keeps unaffordable picks")


func test_workers_excluded_unless_requested_and_swarm_bonus() -> void:
	var defs: Dictionary = _definitions()
	var enemy: Array = [&"unit.swordsman"]
	var available: Array = [&"unit.worker", &"unit.archer"]
	var default_ranked: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {"definitions": defs})
	assert_eq(default_ranked.size(), 1)
	assert_eq(default_ranked[0]["unit_id"], &"unit.archer")
	var with_workers: Array[Dictionary] = CounterProduction.rank_counters(enemy, available, null, {
		"definitions": defs, "include_workers": true,
	})
	assert_eq(with_workers.size(), 2)
	var small_swarm: float = CounterProduction.score_candidate(&"unit.catapult", CounterProduction.analyze_enemy_composition(
		[&"unit.militia", &"unit.militia", &"unit.militia", &"unit.militia"], defs
	), {}, {"definitions": defs})
	var big_swarm: float = CounterProduction.score_candidate(&"unit.catapult", CounterProduction.analyze_enemy_composition(
		[&"unit.militia", &"unit.militia", &"unit.militia", &"unit.militia", &"unit.militia", &"unit.militia", &"unit.militia", &"unit.militia"], defs
	), {}, {"definitions": defs})
	assert_greater(big_swarm, small_swarm, "area damage gets a swarm bonus at 8+ enemies")


func test_fortification_context_boosts_siege_weapons() -> void:
	var defs: Dictionary = _definitions()
	var enemy: Array = [&"unit.archer", &"unit.archer"]
	var without: Array[Dictionary] = CounterProduction.rank_counters(enemy, [&"unit.catapult", &"unit.cavalry"], null, {"definitions": defs})
	var with_forts: Array[Dictionary] = CounterProduction.rank_counters(enemy, [&"unit.catapult", &"unit.cavalry"], null, {
		"definitions": defs, "enemy_fortifications": 2,
	})
	var before: Dictionary = {}
	var after: Dictionary = {}
	for entry: Dictionary in without:
		before[entry["unit_id"]] = float(entry["score"])
	for entry: Dictionary in with_forts:
		after[entry["unit_id"]] = float(entry["score"])
	assert_greater(float(after[&"unit.catapult"]), float(before[&"unit.catapult"]), "siege gains vs fortifications")
	assert_almost_eq(float(after[&"unit.cavalry"]), float(before[&"unit.cavalry"]), 0.0001)


func test_deterministic_ranking_ties_and_empty_choice() -> void:
	var defs: Dictionary = _definitions()
	var enemy: Array = [&"unit.spearman", &"unit.archer"]
	var first: Array[Dictionary] = CounterProduction.rank_counters(enemy, [&"unit.archer", &"unit.cavalry", &"unit.spearman"], null, {"definitions": defs})
	var second: Array[Dictionary] = CounterProduction.rank_counters(enemy, [&"unit.archer", &"unit.cavalry", &"unit.spearman"], null, {"definitions": defs})
	assert_eq(_ids(first), _ids(second), "same input produces identical order")
	for index: int in range(first.size()):
		assert_almost_eq(float(first[index]["score"]), float(second[index]["score"]), 0.00001)
		assert_eq(int(first[index]["rank"]), index + 1)
	var tied: Array[Dictionary] = CounterProduction.rank_counters([], [
		{"unit_id": &"unit.zeta", "role": &"infantry"}, {"unit_id": &"unit.alpha", "role": &"infantry"},
	], null, {})
	assert_eq(_ids(tied), [&"unit.alpha", &"unit.zeta"], "ties broken by unit id ascending")
	assert_eq(CounterProduction.choose_counter([], [], null, {}), &"")
	assert_eq(CounterProduction.rank_counters(enemy, [], null, {"definitions": defs}).size(), 0)


func test_counter_rules_probe_is_stable_and_resettable() -> void:
	var path_exists: bool = ResourceLoader.exists(CounterProduction.COUNTER_RULES_PATH)
	assert_true(path_exists, "CounterRules script exists in this codebase")
	assert_eq(CounterProduction.has_counter_rules(), path_exists)
	CounterProduction.reset_counter_rules_cache()
	assert_eq(CounterProduction.has_counter_rules(), path_exists, "cache reset keeps the same probe result")
