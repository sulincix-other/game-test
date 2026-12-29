extends "res://tests/framework/test_case.gd"
## Pure-logic tests for RepairRules (server-authoritative building repair).


func test_repair_damage_detection_and_missing_health() -> void:
	assert_true(RepairRules.is_damaged(50.0, 100.0), "half health is damaged")
	assert_false(RepairRules.is_damaged(100.0, 100.0), "full health is not damaged")
	assert_false(RepairRules.is_damaged(99.9995, 100.0), "damage under epsilon is ignored")
	assert_false(RepairRules.is_damaged(-10.0, 0.0), "invalid max health is not damaged")

	assert_eq(RepairRules.missing_health(50.0, 100.0), 50.0, "missing health = max - current")
	assert_eq(RepairRules.missing_health(0.0, 100.0), 100.0, "zero health fully missing")
	assert_eq(RepairRules.missing_health(-50.0, 100.0), 100.0, "negative health clamped to max missing")
	assert_eq(RepairRules.missing_health(150.0, 100.0), 0.0, "overheal clamps to zero")
	assert_eq(RepairRules.missing_health(10.0, 0.0), 0.0, "invalid max health yields zero")


func test_repair_cost_is_proportional_and_half_rebuild() -> void:
	var base_cost: Dictionary = {"wood": 100, "stone": 50, "gold": 20}
	var full_cost: Dictionary = RepairRules.repair_cost(base_cost, 0.0, 100.0)
	assert_eq(full_cost["wood"], 50, "full repair costs 50% wood")
	assert_eq(full_cost["stone"], 25, "full repair costs 50% stone")
	assert_eq(full_cost["gold"], 10, "full repair costs 50% gold")

	var half_cost: Dictionary = RepairRules.repair_cost(base_cost, 50.0, 100.0)
	assert_eq(half_cost["wood"], 25, "half repair costs 25% wood")
	assert_eq(half_cost["stone"], 13, "ceil rounding for stone")
	assert_eq(half_cost["gold"], 5, "half repair costs 25% gold")

	var minimal_cost: Dictionary = RepairRules.repair_cost(base_cost, 99.5, 100.0)
	assert_eq(minimal_cost["wood"], 1, "positive damage on priced resource costs at least 1")
	assert_eq(minimal_cost["stone"], 1, "positive damage on stone costs at least 1")
	assert_eq(minimal_cost["gold"], 1, "positive damage on gold costs at least 1")

	assert_true(RepairRules.repair_cost(base_cost, 100.0, 100.0).is_empty(), "no cost at full health")
	assert_true(RepairRules.repair_cost({}, 0.0, 100.0).is_empty(), "no cost without rebuild cost")
	assert_true(RepairRules.repair_cost({"wood": -5}, 0.0, 100.0).is_empty(), "invalid negatives ignored")


func test_repair_rate_scales_with_crew_and_delta() -> void:
	assert_almost_eq(RepairRules.base_rate_per_second(100.0, 10.0), 5.0, 0.0001, "base = hp/time*0.5")
	assert_almost_eq(RepairRules.rate_per_second(100.0, 10.0, 2.0), 10.0, 0.0001, "crew scales linearly")
	assert_almost_eq(RepairRules.heal_for_delta(100.0, 10.0, 2.0, 1.5), 15.0, 0.0001, "heal over delta")
	assert_almost_eq(RepairRules.estimate_seconds(100.0, 10.0, 50.0, 1.0), 10.0, 0.0001, "ETA")
	assert_eq(RepairRules.rate_per_second(100.0, 10.0, 0.0), 0.0, "zero crew heals nothing")
	assert_eq(RepairRules.base_rate_per_second(0.0, 10.0), 0.0, "invalid health yields zero rate")
	assert_eq(RepairRules.heal_for_delta(100.0, 10.0, 1.0, 0.0), 0.0, "zero delta heals nothing")
	assert_eq(RepairRules.estimate_seconds(100.0, 10.0, 0.0, 1.0), 0.0, "no missing hp needs no time")


func test_repair_cost_preserves_key_style_and_skips_zero_kinds() -> void:
	var name_cost: Dictionary = {&"wood": 40, "stone": 0, "gold": 10}
	var cost: Dictionary = RepairRules.repair_cost(name_cost, 50.0, 100.0)
	assert_true(cost.has(&"wood"), "StringName key style preserved")
	assert_false(cost.has("stone"), "zero-cost kinds omitted")
	assert_eq(int(cost[&"wood"]), 10, "wood cost rounded up")
	assert_eq(int(cost["gold"]), 3, "gold cost rounded up")
