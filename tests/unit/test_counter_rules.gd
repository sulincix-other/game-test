extends "res://tests/framework/test_case.gd"
## Unit tests for CounterRules dynamic tag bonuses, hints and rankings.


func test_empty_bonus_table_is_neutral() -> void:
	var attacker: Dictionary = {"tags": [&"infantry"]}
	var defender: Dictionary = {"tags": [&"cavalry"]}
	assert_almost_eq(CounterRules.compute_tag_bonus(attacker, defender), 1.0)
	assert_almost_eq(CounterRules.compute_tag_bonus({}, defender), 1.0)
	assert_almost_eq(CounterRules.compute_tag_bonus({"bonus_damage_by_tag": {}}, defender), 1.0)
	assert_almost_eq(CounterRules.compute_tag_bonus(null, defender), 1.0)
	assert_almost_eq(CounterRules.compute_tag_bonus(attacker, null), 1.0)


func test_tag_bonus_multiplies_matching_defender_tags() -> void:
	var attacker: Dictionary = {
		"bonus_damage_by_tag": {"cavalry": 1.5, &"siege": 1.25},
	}
	var defender: Dictionary = {"tags": [&"cavalry", &"mounted"]}
	assert_almost_eq(CounterRules.compute_tag_bonus(attacker, defender), 1.5)
	var both: Dictionary = {"tags": [&"cavalry", &"siege"]}
	assert_almost_eq(CounterRules.compute_tag_bonus(attacker, both), 1.875, 0.0001, "multiple matching tags multiply")
	var none: Dictionary = {"tags": [&"infantry"]}
	assert_almost_eq(CounterRules.compute_tag_bonus(attacker, none), 1.0)


func test_invalid_bonus_values_are_ignored() -> void:
	var attacker: Dictionary = {
		"bonus_damage_by_tag": {"cavalry": -2.0, &"mounted": 0.0, &"siege": "bad", &"heavy": NAN},
	}
	var defender: Dictionary = {"tags": [&"cavalry", &"mounted", &"siege", &"heavy"]}
	assert_almost_eq(CounterRules.compute_tag_bonus(attacker, defender), 1.0)


func test_context_target_tags_extend_defender_tags() -> void:
	var attacker: Dictionary = {"bonus_damage_by_tag": {&"beast": 1.4}}
	var defender: Dictionary = {"tags": [&"wild"]}
	assert_almost_eq(CounterRules.compute_tag_bonus(attacker, defender), 1.0)
	assert_almost_eq(
		CounterRules.compute_tag_bonus(attacker, defender, {"target_tags": [&"beast"]}), 1.4
	)
	assert_eq(CounterRules.get_target_tags(defender, {"target_tags": [&"beast", "wild"]}), [&"wild", &"beast"] as Array[StringName])


func test_counter_hint_strong_weak_and_even() -> void:
	var strong_attacker: Dictionary = {
		"display_name": "Spearman",
		"damage_type": &"pierce",
		"bonus_damage_by_tag": {"cavalry": 1.25},
	}
	var target: Dictionary = {"display_name": "Cavalry", "armor_type": &"medium", "tags": [&"cavalry"]}
	var strong: Dictionary = CounterRules.get_counter_hint(strong_attacker, target, {"attacker_id": 11, "target_id": 22})
	assert_almost_eq(float(strong["matrix_multiplier"]), 0.9)
	assert_almost_eq(float(strong["tag_multiplier"]), 1.25)
	assert_almost_eq(float(strong["multiplier"]), 1.125)
	assert_eq(strong["advantage"], &"even", "1.125 is below the 1.15 strong threshold")
	assert_eq(int(strong["attacker_id"]), 11)
	assert_eq(int(strong["target_id"]), 22)

	(strong_attacker["bonus_damage_by_tag"] as Dictionary)["cavalry"] = 1.5
	var strong2: Dictionary = CounterRules.get_counter_hint(strong_attacker, target)
	assert_eq(strong2["advantage"], &"strong")
	assert_almost_eq(float(strong2["multiplier"]), 1.35)
	assert_true(String(strong2["text"]).contains("Spearman"))
	assert_true(String(strong2["text"]).contains("Cavalry"))
	assert_true(String(strong2["text"]).contains("cavalry"))
	assert_eq(strong2["matched_tags"], [&"cavalry"] as Array[StringName])

	var weak: Dictionary = CounterRules.get_counter_hint(
		{"display_name": "Archer", "damage_type": &"pierce"},
		{"display_name": "Tower", "armor_type": &"fortified"}
	)
	assert_eq(weak["advantage"], &"weak")
	assert_almost_eq(float(weak["multiplier"]), 0.5)
	assert_true(String(weak["text"]).contains("ineffective"))

	var even: Dictionary = CounterRules.get_counter_hint(
		{"display_name": "Militia", "damage_type": &"slash"},
		{"display_name": "Militia", "armor_type": &"light"}
	)
	assert_eq(even["advantage"], &"even")
	assert_almost_eq(float(even["multiplier"]), 1.0)
	assert_true(String(even["text"]).contains("even matchup"))


func test_counter_units_ranks_candidates_deterministically() -> void:
	var target: Dictionary = {"unit_id": &"unit.cavalry", "display_name": "Cavalry", "armor_type": &"medium", "tags": [&"cavalry"]}
	var spearman: Dictionary = {"unit_id": &"unit.spearman", "display_name": "Spearman", "damage_type": &"pierce", "bonus_damage_by_tag": {&"cavalry": 1.5}}
	var archer: Dictionary = {"unit_id": &"unit.archer", "display_name": "Archer", "damage_type": &"pierce", "bonus_damage_by_tag": {}}
	var pikeman: Dictionary = {"unit_id": &"unit.pikeman", "display_name": "Pikeman", "damage_type": &"pierce", "bonus_damage_by_tag": {&"cavalry": 1.5}}
	var ranked: Array[Dictionary] = CounterRules.get_counter_units(target, [archer, spearman, null, pikeman])
	assert_eq(ranked.size(), 3)
	assert_almost_eq(float(ranked[0]["multiplier"]), 1.35)
	assert_almost_eq(float(ranked[2]["multiplier"]), 0.9)
	assert_eq(ranked[0]["id"], &"unit.pikeman", "ties break by ascending id")
	assert_eq(ranked[1]["id"], &"unit.spearman")
	assert_eq(ranked[2]["id"], &"unit.archer")
	assert_eq(ranked[0]["advantage"], &"strong")
	assert_true(ranked[0].has("hint"))


func test_unconfigured_unit_definition_is_neutral_and_spearman_data_counters_cavalry() -> void:
	var unconfigured := UnitDefinition.new()
	var cavalry_like: UnitDefinition = UnitDefinition.new()
	cavalry_like.tags = [&"cavalry"]
	assert_almost_eq(CounterRules.compute_tag_bonus(unconfigured, cavalry_like), 1.0)
	assert_eq(CounterRules.get_counter_hint(unconfigured, cavalry_like)["advantage"], &"even")
	var spearman: UnitDefinition = load("res://data/units/spearman.tres") as UnitDefinition
	assert_not_null(spearman)
	if spearman == null:
		return
	assert_almost_eq(CounterRules.compute_tag_bonus(spearman, cavalry_like), 1.5)
	var hint: Dictionary = CounterRules.get_counter_hint(spearman, cavalry_like)
	assert_eq(hint["advantage"], &"strong", "migrated spearman data counters the cavalry tag")
	assert_eq(hint["matched_tags"], [&"cavalry"] as Array[StringName])
	assert_eq(CounterRules.get_definition_id(spearman), &"unit.spearman")
	assert_almost_eq(CounterRules.get_counter_multiplier(spearman, cavalry_like)["multiplier"], 1.5)
