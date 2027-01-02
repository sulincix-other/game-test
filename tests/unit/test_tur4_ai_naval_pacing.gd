extends "res://tests/framework/test_case.gd"
## Tur 4 pure rules: naval priority/task force, Castle Age reserve lock and
## combat-only late-game siege escalation.

func test_hero_recall_formula_and_level_clamp() -> void:
	assert_eq(HeroRecallRules.recall_gold(1), 95, "level 1: 60 + 1*35")
	assert_eq(HeroRecallRules.recall_gold(3), 165, "level 3: 60 + 3*35")
	assert_eq(HeroRecallRules.recall_gold(10), 410, "level 10: 60 + 10*35")
	assert_almost_eq(HeroRecallRules.recall_seconds(1), 14.0, 0.0001, "level 1: 12 + 2")
	assert_almost_eq(HeroRecallRules.recall_seconds(5), 22.0, 0.0001, "level 5: 12 + 10")
	assert_almost_eq(HeroRecallRules.recall_seconds(10), 32.0, 0.0001, "level 10: 32s")
	assert_eq(HeroRecallRules.recall_gold(0), 95, "low levels clamp to 1")
	assert_eq(HeroRecallRules.recall_gold(99), 410, "high levels clamp to 10")
	assert_eq(HeroRecallRules.recall_cost(3), {"gold": 165}, "gold-only level-scaled cost")
	assert_almost_eq(HeroRecallRules.recall_progress(18.0, 9.0), 0.5, 0.0001)
	assert_eq(HeroRecallRules.format_seconds(17.2), "18s", "ceil seconds")
	assert_eq(HeroRecallRules.format_seconds(0.0), "0s")


func test_naval_priority_dock_radius_and_task_force_contract() -> void:
	assert_true(AiNavalPriorityRules.is_naval_priority(&"island", true, 4, 1.0))
	assert_true(AiNavalPriorityRules.is_naval_priority(&"sea", true, 8, 1.0))
	assert_true(AiNavalPriorityRules.is_naval_priority(&"archipelago", false, 1, 1.0))
	assert_true(AiNavalPriorityRules.is_naval_priority(&"mainland", false, 1, 0.49), "scarce home share <50%")
	assert_false(AiNavalPriorityRules.is_naval_priority(&"mainland", false, 1, 0.5), "50% no boost")
	assert_almost_eq(
		AiNavalPriorityRules.priority_multiplier(&"island", true, 4, 1.0), 2.0, 0.0001,
		"naval priority 2.0x"
	)
	assert_almost_eq(
		AiNavalPriorityRules.priority_multiplier(&"mainland", false, 1, 1.0), 1.0, 0.0001
	)
	assert_almost_eq(
		AiNavalPriorityRules.dock_scan_radius(12.0), 48.0, 0.0001,
		"dock coast scan radius at least 48 m"
	)
	assert_true(AiNavalPriorityRules.requires_task_force(2, true, false, true), "Feudal naval pending")
	assert_false(AiNavalPriorityRules.requires_task_force(1, true, false, true), "Outpost no task force")
	assert_false(AiNavalPriorityRules.requires_task_force(2, true, true, true), "launched clears")
	assert_false(AiNavalPriorityRules.requires_task_force(2, false, false, true), "land map no task force")
	assert_true(
		AiNavalPriorityRules.blocks_land_building(&"building.barracks", 1),
		"second Barracks blocked"
	)
	assert_false(
		AiNavalPriorityRules.blocks_land_building(&"building.barracks", 0),
		"first Barracks allowed to train 4 soldiers"
	)
	assert_true(AiNavalPriorityRules.blocks_land_building(&"building.wooden_wall", 0))
	assert_true(AiNavalPriorityRules.blocks_land_building(&"building.guard_tower", 1))
	assert_false(AiNavalPriorityRules.blocks_land_building(&"building.farm", 1), "economy allowed")
	var manifest: Dictionary = AiNavalPriorityRules.task_force_manifest()
	assert_eq(int(manifest.get("fighters", 0)), 4, "4 soldiers")
	assert_eq(int(manifest.get("workers", 0)), 1, "1 worker/colonist")
	assert_eq(int(manifest.get("total", 0)), 5, "fits one transport (5 slots)")
	assert_true(AiNavalPriorityRules.has_complete_task_force(4, 1))
	assert_false(AiNavalPriorityRules.has_complete_task_force(3, 1))
	assert_false(AiNavalPriorityRules.has_complete_task_force(4, 0))


func test_castle_age_reserve_lock_rules() -> void:
	var castle_cost: Dictionary = {"gold": 70, "food": 150}
	var enough: Dictionary = {"gold": 60, "food": 128}  # >= 85% of 70/150
	assert_true(
		AiProgressionRules.should_lock_age_reserve(2, 330.0, enough, castle_cost, false),
		"5:30 Feudal at 85% locks"
	)
	assert_false(
		AiProgressionRules.should_lock_age_reserve(2, 329.9, enough, castle_cost, false),
		"before 5:30 no lock"
	)
	assert_false(
		AiProgressionRules.should_lock_age_reserve(2, 400.0, enough, castle_cost, true),
		"base under heavy attack does not freeze army"
	)
	assert_false(
		AiProgressionRules.should_lock_age_reserve(1, 400.0, enough, castle_cost, false),
		"only Feudal age"
	)
	assert_false(
		AiProgressionRules.should_lock_age_reserve(3, 400.0, enough, castle_cost, false),
		"Castle+ no lock"
	)
	assert_false(
		AiProgressionRules.should_lock_age_reserve(
			2, 400.0, {"gold": 59, "food": 150}, castle_cost, false
		),
		"below 85% gold"
	)
	assert_false(
		AiProgressionRules.should_lock_age_reserve(
			2, 400.0, {"gold": 70, "food": 127}, castle_cost, false
		),
		"below 85% food"
	)


func test_late_siege_escalation_weights() -> void:
	assert_almost_eq(
		AiProgressionRules.siege_weight_multiplier(599.9, true), 1.0, 0.0001
	)
	assert_almost_eq(
		AiProgressionRules.siege_weight_multiplier(600.0, true), 1.8, 0.0001,
		"10:00 combat-only siege weight 1.8x"
	)
	assert_almost_eq(
		AiProgressionRules.siege_weight_multiplier(900.0, false), 1.0, 0.0001,
		"score mode not escalated"
	)
	var candidates: Array[StringName] = [&"unit.militia", &"unit.archer", &"unit.catapult"]
	var weights: Dictionary = {
		&"unit.militia": 1.0, &"unit.archer": 1.0, &"unit.catapult": 1.8,
	}
	var cycle: Array[StringName] = AiProgressionRules.weighted_production_cycle(candidates, weights)
	assert_eq(cycle.size(), 38, "weight scale 10: 10+10+18 slots")
	var catapults: int = 0
	var militia: int = 0
	for unit_id: StringName in cycle:
		if unit_id == &"unit.catapult":
			catapults += 1
		elif unit_id == &"unit.militia":
			militia += 1
	assert_eq(catapults, 18, "siege gets 18 slots")
	assert_eq(militia, 10, "non-siege gets 10 slots")
	assert_almost_eq(float(catapults) / float(maxi(militia, 1)), 1.8, 0.0001, "1.8x ratio")
	assert_eq(cycle.slice(0, 2), [&"unit.catapult", &"unit.militia"] as Array[StringName], "deterministic smooth start")


func test_castle_sprint_and_natural_collapse_rules() -> void:
	assert_almost_eq(
		AiProgressionRules.CASTLE_BANK_SPRINT_SECONDS, 300.0, 0.0001,
		"Castle bank sprint starts at 5:00"
	)
	assert_eq(AiProgressionRules.CASTLE_BANK_GUARD_FLOOR, 2, "2-soldier guard floor")
	assert_almost_eq(
		AiProgressionRules.LATE_SIEGE_ESCALATION_SECONDS, 600.0, 0.0001,
		"Tur 5 late push starts at 10:00"
	)
	assert_almost_eq(
		CollapseRules.building_damage_multiplier(false), 1.0, 0.0001, "intact building"
	)
	assert_almost_eq(
		CollapseRules.building_damage_multiplier(true), 1.5, 0.0001,
		"exposed building +50% damage (50% armor loss)"
	)
	assert_almost_eq(CollapseRules.apply_building_damage(100.0, true), 150.0, 0.0001)
	assert_eq(CollapseRules.apply_building_damage(0.0, true), 0.0)
	assert_almost_eq(
		SiegeRules.SIEGE_ROLE_VS_BUILDING_MULTIPLIER, 1.25, 0.0001,
		"siege role +25% vs ordinary building"
	)
