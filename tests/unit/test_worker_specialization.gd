extends "res://tests/framework/test_case.gd"
## Unit tests for WorkerSpecializationDefinition and registry loading.

const SPEC_IDS: Array[StringName] = [
	&"worker.farmer", &"worker.miner", &"worker.builder",
	&"worker.lumberjack", &"worker.fisherman", &"worker.trader", &"worker.scholar",
]


func _valid_spec(id: StringName = &"worker.test") -> WorkerSpecializationDefinition:
	var definition := WorkerSpecializationDefinition.new()
	definition.specialization_id = id
	definition.display_name = "Test"
	definition.description = "Synthetic test specialization."
	var bonus: Array[StringName] = [&"wood"]
	definition.bonus_resources = bonus
	definition.gather_rate_multiplier = 1.5
	definition.build_speed_multiplier = 1.0
	return definition


func test_registry_loads_three_specializations_with_contract_data() -> void:
	var definitions: Dictionary = SkirmishContentRegistry.get_worker_specialization_definitions()
	assert_eq(definitions.size(), 7)
	assert_eq(SkirmishContentRegistry.get_worker_specialization_ids(), SPEC_IDS)
	assert_eq(SkirmishContentRegistry.SPECIALIZATION_FILES.size(), 7)
	for spec_id: StringName in SPEC_IDS:
		assert_true(SkirmishContentRegistry.SPECIALIZATION_FILES.has(spec_id))
		var definition: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(spec_id)
		assert_not_null(definition, "missing %s" % String(spec_id))
		if definition == null:
			continue
		assert_true(definition.is_valid(), "%s invalid: %s" % [String(spec_id), str(definition.validate())])
		assert_eq(definition.specialization_id, spec_id)
		assert_eq(definitions.get(spec_id), definition)
		assert_true(definition.has_cost(), "%s must charge a fee" % String(spec_id))
		assert_true(definition.has_drawback(), "%s must have a drawback" % String(spec_id))
		assert_true(definition.get_off_role_multiplier() < 1.0, "%s off-role penalty < 1.0" % String(spec_id))
		_assert_weighted_fee(definition, spec_id)
	var farmer: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.farmer")
	assert_eq(farmer.display_name, "Farmer")
	assert_eq(farmer.description, "Forages and harvests: tends fields and gathers wood, berries and wild/domestic animals 60% faster, but mines and fishes 20% slower and builds 25% slower.")
	assert_eq(farmer.get_cost(), {"wood": 5, "stone": 5, "gold": 15})
	assert_almost_eq(farmer.get_off_role_multiplier(), 0.8, 0.0001)
	assert_almost_eq(farmer.get_build_multiplier(), 0.75, 0.0001)
	assert_eq(farmer.get_drawback_summary(), "-20% other gathering · -25% build speed")
	assert_eq(
		farmer.bonus_resources,
		[&"wood", &"tree", &"berry", &"sheep", &"deer", &"boar", &"farm"] as Array[StringName]
	)
	assert_true(farmer.applies_to_resource(&"farm"), "farmer tends fields at the 1.6x bonus")
	assert_eq(farmer.get_bonus_summary(), "+60% wood", "compact farmer label unchanged")
	assert_almost_eq(farmer.gather_rate_multiplier, 1.6)
	assert_almost_eq(farmer.build_speed_multiplier, 0.75)
	var miner: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.miner")
	assert_eq(miner.display_name, "Miner")
	assert_eq(miner.description, "Works quarries and mines: gathers stone and gold 60% faster, but gathers wood and food and builds 20% slower.")
	assert_eq(miner.bonus_resources, [&"stone", &"gold"] as Array[StringName])
	assert_almost_eq(miner.gather_rate_multiplier, 1.6)
	assert_almost_eq(miner.build_speed_multiplier, 1.0)
	assert_eq(miner.get_cost(), {"wood": 5, "stone": 15, "gold": 10})
	assert_almost_eq(miner.get_off_role_multiplier(), 0.8, 0.0001)
	assert_almost_eq(miner.get_build_multiplier(), 0.8, 0.0001)
	assert_eq(miner.get_drawback_summary(), "-20% other gathering & build")
	var builder: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.builder")
	assert_eq(builder.display_name, "Builder")
	assert_eq(builder.description, "Leads construction crews: builds 80% faster, but gathers all resources 30% slower.")
	assert_true(builder.bonus_resources.is_empty())
	assert_almost_eq(builder.gather_rate_multiplier, 1.0)
	assert_almost_eq(builder.build_speed_multiplier, 1.8)
	assert_eq(builder.get_cost(), {"wood": 10, "stone": 10, "gold": 10})
	assert_almost_eq(builder.get_off_role_multiplier(), 0.7, 0.0001)
	assert_almost_eq(builder.get_build_multiplier(), 1.8, 0.0001)
	assert_eq(builder.get_drawback_summary(), "-30% gathering")
	var lumberjack: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.lumberjack")
	assert_eq(lumberjack.bonus_resources, [&"wood", &"tree"] as Array[StringName])
	assert_almost_eq(lumberjack.gather_rate_multiplier, 1.8)
	assert_eq(lumberjack.get_cost(), {"wood": 10, "stone": 5, "gold": 20})
	assert_almost_eq(lumberjack.get_off_role_multiplier(), 0.75, 0.0001)
	assert_eq(lumberjack.get_drawback_summary(), "-25% other gathering & build")
	var fisherman: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.fisherman")
	assert_eq(fisherman.bonus_resources, [&"fish"] as Array[StringName])
	assert_almost_eq(fisherman.gather_rate_multiplier, 1.9)
	assert_eq(fisherman.get_cost(), {"wood": 5, "stone": 10, "gold": 20})
	assert_almost_eq(fisherman.get_off_role_multiplier(), 0.75, 0.0001)
	assert_eq(fisherman.get_drawback_summary(), "-25% other gathering & build")
	var trader: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.trader")
	assert_true(trader.bonus_resources.is_empty(), "Trader no longer has a gold-mining bonus")
	assert_almost_eq(trader.gather_rate_multiplier, 1.0)
	assert_almost_eq(trader.get_gather_multiplier_for(&"gold"), 0.8, 0.0001, "Trader mines gold 20% slower, never faster")
	assert_almost_eq(trader.get_gather_multiplier_for(&"wood"), 0.8, 0.0001)
	assert_almost_eq(trader.gold_income_multiplier, 1.1)
	assert_almost_eq(trader.trade_bonus_multiplier, 1.15)
	assert_eq(trader.get_cost(), {"wood": 5, "stone": 0, "gold": 25})
	assert_almost_eq(trader.get_off_role_multiplier(), 0.8, 0.0001)
	assert_eq(trader.get_drawback_summary(), "-20% gathering & build")
	var scholar: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.scholar")
	assert_true(scholar.bonus_resources.is_empty())
	assert_almost_eq(scholar.research_speed_multiplier, 1.25)
	assert_eq(scholar.get_bonus_summary(), "+25% research speed")
	assert_eq(scholar.get_cost(), {"wood": 5, "stone": 15, "gold": 15})
	assert_almost_eq(scholar.get_off_role_multiplier(), 0.8, 0.0001)
	assert_almost_eq(scholar.get_build_multiplier(), 0.8, 0.0001)
	assert_eq(scholar.get_drawback_summary(), "-20% gathering & build")
	assert_eq(trader.get_bonus_summary(), "+10% gold income · +15% trade")
	assert_null(SkirmishContentRegistry.get_worker_specialization_definition(&"worker.unknown"))
	assert_null(SkirmishContentRegistry.get_worker_specialization_definition(&""))
	for unit_id: StringName in [&"unit.worker", &"unit.militia"]:
		assert_false(SkirmishContentRegistry.SPECIALIZATION_FILES.has(unit_id))


func test_bonus_summaries() -> void:
	var farmer: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.farmer")
	var miner: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.miner")
	var builder: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.builder")
	assert_eq(farmer.get_bonus_summary(), "+60% wood")
	assert_eq(miner.get_bonus_summary(), "+60% stone & gold")
	assert_eq(builder.get_bonus_summary(), "+80% build speed")
	var combined: WorkerSpecializationDefinition = _valid_spec()
	combined.build_speed_multiplier = 1.25
	assert_eq(combined.get_bonus_summary(), "+50% wood · +25% build speed")
	var neutral: WorkerSpecializationDefinition = _valid_spec(&"worker.neutral")
	neutral.gather_rate_multiplier = 1.0
	neutral.build_speed_multiplier = 1.0
	assert_eq(neutral.get_bonus_summary(), "No bonus")
	assert_eq(neutral.get_drawback_summary(), "No drawback")
	assert_false(neutral.has_drawback())
	assert_eq(neutral.get_off_role_multiplier(), 1.0, "drawback defaults to neutral 1.0")
	var penalty: WorkerSpecializationDefinition = _valid_spec(&"worker.penalty")
	penalty.gather_rate_multiplier = 0.75
	penalty.build_speed_multiplier = 0.5
	assert_eq(penalty.get_bonus_summary(), "No bonus", "penalties never appear as advantages")
	assert_eq(penalty.get_drawback_summary(), "-25% wood · -50% build speed")
	assert_true(penalty.has_drawback())
	var off_role_only: WorkerSpecializationDefinition = _valid_spec(&"worker.offrole")
	off_role_only.gather_rate_multiplier = 1.0
	off_role_only.off_role_multiplier = 0.75
	assert_eq(off_role_only.get_bonus_summary(), "No bonus")
	assert_eq(off_role_only.get_drawback_summary(), "-25% other gathering & build", "neutral build inherits off-role drawback")
	off_role_only.build_speed_multiplier = 1.2
	assert_eq(off_role_only.get_drawback_summary(), "-25% other gathering", "boosted build is not an off-role penalty")
	var no_resources: WorkerSpecializationDefinition = _valid_spec(&"worker.nogather")
	no_resources.bonus_resources = [] as Array[StringName]
	assert_eq(no_resources.gather_rate_multiplier, 1.5)
	assert_eq(no_resources.get_bonus_summary(), "No bonus")


func test_definition_validation_rejects_invalid_fields() -> void:
	var valid: WorkerSpecializationDefinition = _valid_spec()
	assert_true(valid.validate().is_empty())
	assert_true(valid.is_valid())
	assert_eq(valid.get_cost(), {"wood": 0, "stone": 0, "gold": 0})
	assert_false(valid.has_cost())
	var no_id: WorkerSpecializationDefinition = _valid_spec(&"")
	assert_false(no_id.is_valid(), "empty specialization_id")
	no_id = _valid_spec(&"   ")
	assert_false(no_id.is_valid(), "whitespace specialization_id")
	var no_name: WorkerSpecializationDefinition = _valid_spec()
	no_name.display_name = "  "
	assert_false(no_name.is_valid(), "empty display_name")
	for field: String in ["wood_cost", "stone_cost", "gold_cost"]:
		var negative: WorkerSpecializationDefinition = _valid_spec()
		negative.set(field, -1)
		assert_false(negative.is_valid(), "negative %s" % field)
	var paid: WorkerSpecializationDefinition = _valid_spec()
	paid.wood_cost = 25
	paid.stone_cost = 10
	paid.gold_cost = 5
	assert_true(paid.is_valid(), "non-negative costs are valid")
	assert_true(paid.has_cost())
	assert_eq(paid.get_cost(), {"wood": 25, "stone": 10, "gold": 5})
	# Drawback range: [0.5, 1.0]; defaults 1.0 keep legacy zero-cost data valid.
	assert_almost_eq(valid.off_role_multiplier, 1.0, 0.0001, "off_role_multiplier defaults to 1.0")
	for drawback: float in [0.49, 0.0, -0.5, 1.01, 2.0, NAN, INF, -INF]:
		var bad_drawback: WorkerSpecializationDefinition = _valid_spec()
		bad_drawback.off_role_multiplier = drawback
		assert_false(bad_drawback.is_valid(), "off_role_multiplier %s rejected" % str(drawback))
		assert_eq(bad_drawback.get_off_role_multiplier(), 1.0, "invalid drawback sanitised")
	for drawback_edge: float in [0.5, 0.75, 1.0]:
		var edge_drawback: WorkerSpecializationDefinition = _valid_spec()
		edge_drawback.off_role_multiplier = drawback_edge
		assert_true(edge_drawback.is_valid(), "off_role_multiplier %s accepted" % str(drawback_edge))
	for multiplier: float in [0.49, 5.01, NAN, INF, -1.0]:
		var bad_gather: WorkerSpecializationDefinition = _valid_spec()
		bad_gather.gather_rate_multiplier = multiplier
		assert_false(bad_gather.is_valid(), "gather multiplier %s rejected" % str(multiplier))
		var bad_build: WorkerSpecializationDefinition = _valid_spec()
		bad_build.build_speed_multiplier = multiplier
		assert_false(bad_build.is_valid(), "build multiplier %s rejected" % str(multiplier))
	for boundary: float in [0.5, 5.0]:
		var edge: WorkerSpecializationDefinition = _valid_spec()
		edge.gather_rate_multiplier = boundary
		edge.build_speed_multiplier = boundary
		assert_true(edge.is_valid(), "multiplier boundary %s accepted" % str(boundary))
	for unknown_kind: StringName in [&"food", &"", &"Wood", &"lumber"]:
		var unknown: WorkerSpecializationDefinition = _valid_spec()
		var kinds: Array[StringName] = [&"wood", unknown_kind]
		unknown.bonus_resources = kinds
		assert_false(unknown.is_valid(), "unknown bonus resource '%s' rejected" % String(unknown_kind))
	var duplicate: WorkerSpecializationDefinition = _valid_spec()
	var dup_kinds: Array[StringName] = [&"wood", &"wood"]
	duplicate.bonus_resources = dup_kinds
	assert_false(duplicate.is_valid(), "duplicate bonus resource rejected")
	var error_text: String = " ".join(duplicate.validate())
	assert_true(error_text.contains("duplicate"), "error explains duplicate: %s" % error_text)


func _assert_weighted_fee(definition: WorkerSpecializationDefinition, spec_id: StringName) -> void:
	var weighted: int = definition.wood_cost + definition.stone_cost + definition.gold_cost * 2
	assert_true(weighted >= 40 and weighted <= 60, "%s weighted fee %d within 40..60" % [String(spec_id), weighted])
	for kind: StringName in [&"wood", &"stone", &"gold"]:
		assert_true(int(definition.get_cost()[kind]) >= 0, "%s %s cost non-negative" % [String(spec_id), String(kind)])


func test_drawback_multiplier_helpers() -> void:
	var farmer: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.farmer")
	assert_almost_eq(farmer.get_gather_multiplier_for(&"wood"), 1.6, 0.0001)
	assert_almost_eq(farmer.get_gather_multiplier_for(&"farm"), 1.6, 0.0001)
	assert_almost_eq(farmer.get_gather_multiplier_for(&"stone"), 0.8, 0.0001)
	assert_almost_eq(farmer.get_gather_multiplier_for(&"gold"), 0.8, 0.0001)
	assert_almost_eq(farmer.get_gather_multiplier_for(&"fish"), 0.8, 0.0001)
	var builder: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.builder")
	assert_almost_eq(builder.get_gather_multiplier_for(&"wood"), 0.7, 0.0001)
	assert_almost_eq(builder.get_gather_multiplier_for(&"stone"), 0.7, 0.0001)
	assert_almost_eq(builder.get_build_multiplier(), 1.8, 0.0001, "build bonus wins over off-role")
	var neutral: WorkerSpecializationDefinition = _valid_spec(&"worker.neutral")
	neutral.gather_rate_multiplier = 1.0
	neutral.build_speed_multiplier = 1.0
	assert_almost_eq(neutral.get_gather_multiplier_for(&"wood"), 1.0, 0.0001, "no drawback keeps generic off-role rate")
	assert_almost_eq(neutral.get_gather_multiplier_for(&"stone"), 1.0, 0.0001)
	assert_almost_eq(neutral.get_build_multiplier(), 1.0, 0.0001)
