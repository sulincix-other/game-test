extends "res://tests/framework/test_case.gd"
## Tests for the four expansion worker specializations (lumberjack, fisherman,
## trader, scholar) and their registry / economy effect hooks.

const NEW_SPEC_IDS: Array[StringName] = [
	&"worker.lumberjack", &"worker.fisherman", &"worker.trader", &"worker.scholar",
]


func _spec(spec_id: StringName) -> WorkerSpecializationDefinition:
	var definition: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(spec_id)
	assert_not_null(definition, "missing specialization %s" % String(spec_id))
	return definition


func test_new_specializations_load_with_contract_data() -> void:
	var definitions: Dictionary = SkirmishContentRegistry.get_worker_specialization_definitions()
	assert_eq(definitions.size(), 7)
	for spec_id: StringName in NEW_SPEC_IDS:
		assert_true(SkirmishContentRegistry.SPECIALIZATION_FILES.has(spec_id))
		assert_true(SkirmishContentRegistry.get_worker_specialization_ids().has(spec_id))
		var definition: WorkerSpecializationDefinition = definitions.get(spec_id) as WorkerSpecializationDefinition
		assert_not_null(definition, "missing %s" % String(spec_id))
		if definition == null:
			continue
		assert_eq(definition.validate(), PackedStringArray(), "validation %s" % String(spec_id))
		assert_eq(definition.specialization_id, spec_id)
		assert_false(definition.display_name.strip_edges().is_empty())
		assert_false(definition.description.strip_edges().is_empty())
		assert_true(definition.has_cost(), "%s must not be free" % String(spec_id))
		assert_true(definition.has_drawback(), "%s must carry a drawback" % String(spec_id))
		assert_true(definition.get_off_role_multiplier() < 1.0, "%s off-role drawback < 1.0" % String(spec_id))

	var lumberjack: WorkerSpecializationDefinition = _spec(&"worker.lumberjack")
	assert_eq(lumberjack.display_name, "Lumberjack")
	assert_eq(lumberjack.bonus_resources, [&"wood", &"tree"] as Array[StringName])
	assert_eq(lumberjack.get_cost(), {"wood": 10, "stone": 5, "gold": 20})
	assert_almost_eq(lumberjack.gather_rate_multiplier, 1.8)
	assert_almost_eq(lumberjack.build_speed_multiplier, 1.0)
	assert_almost_eq(lumberjack.off_role_multiplier, 0.75)
	assert_almost_eq(lumberjack.get_build_multiplier(), 0.75, 0.0001, "neutral build inherits off-role drawback")
	assert_almost_eq(lumberjack.gold_income_multiplier, 1.0)
	assert_almost_eq(lumberjack.research_speed_multiplier, 1.0)
	assert_almost_eq(lumberjack.trade_bonus_multiplier, 1.0)
	assert_true(lumberjack.applies_to_resource(&"wood"))
	assert_true(lumberjack.applies_to_resource(&"tree"))
	assert_false(lumberjack.applies_to_resource(&"stone"))

	var fisherman: WorkerSpecializationDefinition = _spec(&"worker.fisherman")
	assert_eq(fisherman.display_name, "Fisherman")
	assert_eq(fisherman.bonus_resources, [&"fish"] as Array[StringName])
	assert_eq(fisherman.get_cost(), {"wood": 5, "stone": 10, "gold": 20})
	assert_almost_eq(fisherman.gather_rate_multiplier, 1.9)
	assert_almost_eq(fisherman.build_speed_multiplier, 1.0)
	assert_almost_eq(fisherman.off_role_multiplier, 0.75)
	assert_almost_eq(fisherman.gold_income_multiplier, 1.0)
	assert_almost_eq(fisherman.research_speed_multiplier, 1.0)
	assert_almost_eq(fisherman.trade_bonus_multiplier, 1.0)

	var trader: WorkerSpecializationDefinition = _spec(&"worker.trader")
	assert_eq(trader.display_name, "Trader")
	assert_eq(trader.bonus_resources, [&"gold"] as Array[StringName])
	assert_eq(trader.get_cost(), {"wood": 5, "stone": 0, "gold": 25})
	assert_almost_eq(trader.gather_rate_multiplier, 1.3)
	assert_almost_eq(trader.build_speed_multiplier, 1.0)
	assert_almost_eq(trader.off_role_multiplier, 0.8)
	assert_almost_eq(trader.gold_income_multiplier, 1.1)
	assert_almost_eq(trader.research_speed_multiplier, 1.0)
	assert_almost_eq(trader.trade_bonus_multiplier, 1.15)

	var scholar: WorkerSpecializationDefinition = _spec(&"worker.scholar")
	assert_eq(scholar.display_name, "Scholar")
	assert_true(scholar.bonus_resources.is_empty())
	assert_eq(scholar.get_cost(), {"wood": 5, "stone": 15, "gold": 15})
	assert_almost_eq(scholar.gather_rate_multiplier, 1.0)
	assert_almost_eq(scholar.build_speed_multiplier, 1.0)
	assert_almost_eq(scholar.off_role_multiplier, 0.8)
	assert_almost_eq(scholar.gold_income_multiplier, 1.0)
	assert_almost_eq(scholar.research_speed_multiplier, 1.25)
	assert_almost_eq(scholar.trade_bonus_multiplier, 1.0)
	assert_almost_eq(scholar.get_gather_multiplier_for(&"wood"), 0.8, 0.0001, "scholar gathers 20% slower")
	assert_almost_eq(scholar.get_gather_multiplier_for(&"mana"), 0.8, 0.0001)
	assert_almost_eq(scholar.get_build_multiplier(), 0.8, 0.0001, "scholar builds 20% slower")

	# Legacy specializations keep neutral new multipliers.
	for legacy_id: StringName in [&"worker.farmer", &"worker.miner", &"worker.builder"]:
		var legacy: WorkerSpecializationDefinition = _spec(legacy_id)
		assert_almost_eq(legacy.gold_income_multiplier, 1.0)
		assert_almost_eq(legacy.research_speed_multiplier, 1.0)
		assert_almost_eq(legacy.trade_bonus_multiplier, 1.0)
		assert_eq(SkirmishContentRegistry.get_worker_research_speed_multiplier(legacy_id), 1.0)
		assert_eq(SkirmishContentRegistry.get_worker_gold_income_multiplier(legacy_id), 1.0)
		assert_eq(SkirmishContentRegistry.get_worker_trade_bonus_multiplier(legacy_id), 1.0)


func test_bonus_summaries_for_new_specializations() -> void:
	assert_eq(_spec(&"worker.lumberjack").get_bonus_summary(), "+80% wood & tree")
	assert_eq(_spec(&"worker.fisherman").get_bonus_summary(), "+90% fish")
	assert_eq(_spec(&"worker.trader").get_bonus_summary(), "+30% gold · +10% gold income · +15% trade")
	assert_eq(_spec(&"worker.scholar").get_bonus_summary(), "+25% research speed")
	# Legacy summaries stay unchanged; drawbacks are reported separately.
	assert_eq(_spec(&"worker.farmer").get_bonus_summary(), "+60% wood")
	assert_eq(_spec(&"worker.miner").get_bonus_summary(), "+60% stone & gold")
	assert_eq(_spec(&"worker.builder").get_bonus_summary(), "+80% build speed")
	assert_eq(_spec(&"worker.farmer").get_drawback_summary(), "-20% other gathering · -25% build speed")
	assert_eq(_spec(&"worker.miner").get_drawback_summary(), "-20% other gathering & build")
	assert_eq(_spec(&"worker.builder").get_drawback_summary(), "-30% gathering")
	assert_eq(_spec(&"worker.lumberjack").get_drawback_summary(), "-25% other gathering & build")
	assert_eq(_spec(&"worker.fisherman").get_drawback_summary(), "-25% other gathering & build")
	assert_eq(_spec(&"worker.trader").get_drawback_summary(), "-20% other gathering & build")
	assert_eq(_spec(&"worker.scholar").get_drawback_summary(), "-20% gathering & build")


func test_registry_worker_effect_hooks() -> void:
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.lumberjack", &"wood"), 1.8)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.lumberjack", &"tree"), 1.8)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.lumberjack", &"gold"), 0.75, 0.0001, "off-role drawback surfaces")
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.fisherman", &"fish"), 1.9)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.fisherman", &"wood"), 0.75, 0.0001, "off-role drawback surfaces")
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.trader", &"gold"), 1.3)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.scholar", &"wood"), 0.8, 0.0001, "off-role drawback surfaces")
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.unknown", &"wood"), 1.0)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"", &"wood"), 1.0)

	assert_almost_eq(SkirmishContentRegistry.get_worker_research_speed_multiplier(&"worker.scholar"), 1.25)
	assert_almost_eq(SkirmishContentRegistry.get_worker_research_speed_multiplier(&"worker.trader"), 1.0)
	assert_almost_eq(SkirmishContentRegistry.get_worker_research_speed_multiplier(&"worker.unknown"), 1.0)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gold_income_multiplier(&"worker.trader"), 1.1)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gold_income_multiplier(&"worker.scholar"), 1.0)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gold_income_multiplier(&"worker.unknown"), 1.0)
	assert_almost_eq(SkirmishContentRegistry.get_worker_trade_bonus_multiplier(&"worker.trader"), 1.15)
	assert_almost_eq(SkirmishContentRegistry.get_worker_trade_bonus_multiplier(&"worker.fisherman"), 1.0)
	assert_almost_eq(SkirmishContentRegistry.get_worker_trade_bonus_multiplier(&"worker.unknown"), 1.0)

	var trader_mods: Dictionary = SkirmishContentRegistry.get_worker_specialization_modifiers(&"worker.trader")
	assert_almost_eq(float(trader_mods["gather_rate_multiplier"]), 1.3)
	assert_almost_eq(float(trader_mods["gold_income_multiplier"]), 1.1)
	assert_almost_eq(float(trader_mods["trade_bonus_multiplier"]), 1.15)
	assert_almost_eq(float(trader_mods["research_speed_multiplier"]), 1.0)
	assert_almost_eq(float(trader_mods["build_speed_multiplier"]), 1.0)
	assert_almost_eq(float(trader_mods["build_multiplier"]), 0.8, 0.0001, "neutral build uses off-role drawback")
	assert_almost_eq(float(trader_mods["off_role_multiplier"]), 0.8, 0.0001)
	assert_eq(trader_mods["bonus_resources"], [&"gold"] as Array[StringName])
	var scholar_mods: Dictionary = SkirmishContentRegistry.get_worker_specialization_modifiers(&"worker.scholar")
	assert_almost_eq(float(scholar_mods["research_speed_multiplier"]), 1.25)
	assert_true((scholar_mods["bonus_resources"] as Array).is_empty())
	assert_true(SkirmishContentRegistry.get_worker_specialization_modifiers(&"worker.unknown").is_empty())

	# SkirmishTechBonuses wrappers mirror the registry and sanitize nulls.
	assert_almost_eq(
		SkirmishTechBonuses.get_worker_gather_multiplier(_spec(&"worker.fisherman"), &"fish"),
		1.9
	)
	assert_almost_eq(
		SkirmishTechBonuses.get_worker_gather_multiplier(_spec(&"worker.fisherman"), &"stone"),
		0.75,
		0.0001
	)
	assert_almost_eq(SkirmishTechBonuses.get_worker_gather_multiplier(null, &"fish"), 1.0)
	assert_almost_eq(SkirmishTechBonuses.get_research_speed_multiplier(_spec(&"worker.scholar")), 1.25)
	assert_almost_eq(SkirmishTechBonuses.get_research_speed_multiplier(null), 1.0)
	assert_almost_eq(SkirmishTechBonuses.get_gold_income_multiplier(_spec(&"worker.trader")), 1.1)
	assert_almost_eq(SkirmishTechBonuses.get_gold_income_multiplier(null), 1.0)
	assert_almost_eq(SkirmishTechBonuses.get_trade_bonus_multiplier(_spec(&"worker.trader")), 1.15)
	assert_almost_eq(SkirmishTechBonuses.get_trade_bonus_multiplier(null), 1.0)
	var neutral: Dictionary = SkirmishTechBonuses.resolve_worker_specialization(null)
	assert_almost_eq(float(neutral["gather_rate_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["gold_income_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["research_speed_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["trade_bonus_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["off_role_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["build_multiplier"]), 1.0)
	assert_true((neutral["bonus_resources"] as Array).is_empty())


func test_expansion_hook_math_and_validation() -> void:
	# Scholar: 25% faster research means duration / 1.25.
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(12.0, 1.25), 9.6, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(12.0, 1.0), 12.0, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(-5.0, 1.25), 0.0)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(NAN, 1.25), 0.0)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(20.0, NAN), 20.0)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(20.0, 99.0), 20.0)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(0.01, 1.25), 0.1, 0.00001)

	# Trader: gold gather x1.3, income x1.1, trade x1.15.
	assert_almost_eq(SkirmishTechBonuses.apply_gold_income_multiplier(0.35, 1.1), 0.385, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_gold_income_multiplier(0.35, 0.1), 0.35, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_trade_bonus_multiplier(50.0, 1.15), 57.5, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_trade_bonus_multiplier(-50.0, 1.15), 0.0)

	# Definition validation for the new multiplier fields and expanded kinds.
	var definition := WorkerSpecializationDefinition.new()
	definition.specialization_id = &"worker.custom"
	definition.display_name = "Custom"
	definition.description = "Synthetic."
	var kinds: Array[StringName] = [&"fish", &"iron", &"mana"]
	definition.bonus_resources = kinds
	definition.gather_rate_multiplier = 1.25
	definition.gold_income_multiplier = 1.1
	definition.research_speed_multiplier = 1.25
	definition.trade_bonus_multiplier = 1.15
	assert_eq(definition.validate(), PackedStringArray())
	assert_eq(definition.get_bonus_summary(), "+25% fish & iron & mana · +10% gold income · +25% research speed · +15% trade")
	var bad_gather: WorkerSpecializationDefinition = definition.duplicate() as WorkerSpecializationDefinition
	bad_gather.gather_rate_multiplier = 0.49
	assert_false(bad_gather.is_valid())
	var bad_food: WorkerSpecializationDefinition = definition.duplicate() as WorkerSpecializationDefinition
	var food_kinds: Array[StringName] = [&"food"]
	bad_food.bonus_resources = food_kinds
	assert_false(bad_food.is_valid(), "food stays an unsupported bonus kind")
