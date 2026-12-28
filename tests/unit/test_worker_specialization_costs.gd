extends "res://tests/framework/test_case.gd"
## Worker specialization fees + drawbacks: definition validation, authored data
## table (cost / advantage / drawback), entity gather/build math and the
## server-authoritative world cost path (spend, insufficient, refund safety).

const PLAYER: int = 1
const ENEMY: int = 2

const EXPECTED: Dictionary = {
	&"worker.farmer": {
		"cost": {"wood": 5, "stone": 5, "gold": 15},
		"bonus": "+60% wood",
		"drawback": "-20% other gathering · -25% build speed",
		"off_role": 0.8, "build": 0.75,
	},
	&"worker.miner": {
		"cost": {"wood": 5, "stone": 15, "gold": 10},
		"bonus": "+60% stone & gold",
		"drawback": "-20% other gathering & build",
		"off_role": 0.8, "build": 0.8,
	},
	&"worker.builder": {
		"cost": {"wood": 10, "stone": 10, "gold": 10},
		"bonus": "+80% build speed",
		"drawback": "-30% gathering",
		"off_role": 0.7, "build": 1.8,
	},
	&"worker.lumberjack": {
		"cost": {"wood": 10, "stone": 5, "gold": 20},
		"bonus": "+80% wood & tree",
		"drawback": "-25% other gathering & build",
		"off_role": 0.75, "build": 0.75,
	},
	&"worker.fisherman": {
		"cost": {"wood": 5, "stone": 10, "gold": 20},
		"bonus": "+90% fish",
		"drawback": "-25% other gathering & build",
		"off_role": 0.75, "build": 0.75,
	},
	&"worker.trader": {
		"cost": {"wood": 5, "stone": 0, "gold": 25},
		"bonus": "+10% gold income · +15% trade",
		"drawback": "-20% gathering & build",
		"off_role": 0.8, "build": 0.8,
	},
	&"worker.scholar": {
		"cost": {"wood": 5, "stone": 15, "gold": 15},
		"bonus": "+25% research speed",
		"drawback": "-20% gathering & build",
		"off_role": 0.8, "build": 0.8,
	},
}


func _spec(spec_id: StringName) -> WorkerSpecializationDefinition:
	var definition: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(spec_id)
	assert_not_null(definition, "missing specialization %s" % String(spec_id))
	return definition


func _synthetic_worker_definition(unit_id: StringName = &"unit.test_worker") -> UnitDefinition:
	var definition := UnitDefinition.new()
	definition.unit_id = unit_id
	definition.display_name = "Test Worker"
	definition.role = &"worker"
	definition.model_key = &"unit.worker"
	definition.max_health = 50.0
	definition.gather_rate = 0.8
	definition.build_power = 1.0
	definition.carry_capacity = 10
	assert_true(definition.validate().is_empty(), "synthetic worker definition valid: %s" % str(definition.validate()))
	return definition


func _worker_entity(entity_id: int = 9300) -> SkirmishUnitEntity:
	var worker := SkirmishUnitEntity.new()
	worker.setup(entity_id, _synthetic_worker_definition(), PLAYER)
	add_root_node(worker)
	return worker


func _worker_with_spec(spec_id: StringName, entity_id: int = 9300) -> SkirmishUnitEntity:
	var worker: SkirmishUnitEntity = _worker_entity(entity_id)
	assert_true(worker.apply_specialization(_spec(spec_id)), "apply %s" % String(spec_id))
	return worker


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "WorkerSpecCostsTestWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _set_resources(world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int, food: int = 100) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	assert_not_null(inventory)
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		var wanted: int = {&"wood": wood, &"stone": stone, &"gold": gold, &"food": food}[kind] as int
		var delta: int = wanted - inventory.get_amount(kind)
		if delta > 0:
			inventory.add(kind, delta)
		elif delta < 0:
			inventory.spend({String(kind): -delta})


func test_authored_table_has_fees_advantages_and_drawbacks() -> void:
	var ids: Array[StringName] = SkirmishContentRegistry.get_worker_specialization_ids()
	assert_eq(ids.size(), 7, "all seven specializations authored")
	assert_eq(EXPECTED.size(), 7)
	var cost_signatures: Dictionary = {}
	var role_signatures: Dictionary = {}
	for spec_id: StringName in EXPECTED.keys():
		assert_true(ids.has(spec_id), "registry lists %s" % String(spec_id))
		var spec: WorkerSpecializationDefinition = _spec(spec_id)
		var expected: Dictionary = EXPECTED[spec_id] as Dictionary
		assert_eq(spec.validate(), PackedStringArray(), "%s valid" % String(spec_id))
		# Fee: non-zero, non-negative, varied mix. AI-used specs stay at weighted 40
		# so the unmodified AI can still queue 2 Workers + all early specs (see docs).
		assert_true(spec.has_cost(), "%s must cost a fee" % String(spec_id))
		assert_eq(spec.get_cost(), expected["cost"], "%s cost table" % String(spec_id))
		for kind: StringName in [&"wood", &"stone", &"gold"]:
			assert_true(int(spec.get_cost()[kind]) >= 0, "%s %s non-negative" % [String(spec_id), String(kind)])
		var weighted: int = spec.wood_cost + spec.stone_cost + spec.gold_cost * 2
		assert_true(weighted >= 40 and weighted <= 60, "%s weighted fee %d within 40..60" % [String(spec_id), weighted])
		var signature: String = "%d/%d/%d" % [spec.wood_cost, spec.stone_cost, spec.gold_cost]
		assert_false(cost_signatures.has(signature), "%s fee mix is distinct" % String(spec_id))
		cost_signatures[signature] = true
		assert_false(spec.description.strip_edges().is_empty(), "%s has a description" % String(spec_id))
		# Drawback: every spec pays for its edge.
		assert_true(spec.has_drawback(), "%s must have a drawback" % String(spec_id))
		assert_true(spec.get_off_role_multiplier() < 1.0 or spec.get_build_multiplier() < 1.0, "%s penalises off-role work" % String(spec_id))
		assert_almost_eq(spec.get_off_role_multiplier(), float(expected["off_role"]), 0.0001, "%s off-role" % String(spec_id))
		assert_almost_eq(spec.get_build_multiplier(), float(expected["build"]), 0.0001, "%s build multiplier" % String(spec_id))
		assert_eq(spec.get_drawback_summary(), expected["drawback"], "%s drawback summary" % String(spec_id))
		assert_eq(spec.get_bonus_summary(), expected["bonus"], "%s bonus summary" % String(spec_id))
		assert_true(spec.get_drawback_summary() != "No drawback")
		# Distinct roles: no two specs share the same advantage set.
		var role_signature: String = "%s|%.2f|%.2f|%.2f|%.2f|%.2f" % [
			",".join(spec.bonus_resources), spec.gather_rate_multiplier, spec.build_speed_multiplier,
			spec.gold_income_multiplier, spec.research_speed_multiplier, spec.trade_bonus_multiplier,
		]
		assert_false(role_signatures.has(role_signature), "%s role is distinct" % String(spec_id))
		role_signatures[role_signature] = true


func test_definition_validates_drawback_bounds_and_neutral_defaults() -> void:
	var legacy := WorkerSpecializationDefinition.new()
	legacy.specialization_id = &"worker.legacy"
	legacy.display_name = "Legacy"
	legacy.description = "Zero-cost, drawback-free synthetic spec."
	assert_almost_eq(legacy.off_role_multiplier, 1.0, 0.0001, "drawback defaults to neutral 1.0")
	assert_true(legacy.is_valid(), "legacy zero-cost neutral spec stays valid")
	assert_false(legacy.has_cost())
	assert_false(legacy.has_drawback())
	assert_eq(legacy.get_off_role_multiplier(), 1.0)
	assert_eq(legacy.get_gather_multiplier_for(&"wood"), 1.0, "neutral off-role leaves gathering at 1.0")
	assert_eq(legacy.get_build_multiplier(), 1.0, "neutral build multiplier is 1.0")
	assert_eq(legacy.get_bonus_summary(), "No bonus")
	assert_eq(legacy.get_drawback_summary(), "No drawback")

	# Boundary values 0.5 and 1.0 are valid drawbacks (no penalty .. -50%).
	for boundary: float in [0.5, 1.0]:
		var edge: WorkerSpecializationDefinition = legacy.duplicate() as WorkerSpecializationDefinition
		edge.off_role_multiplier = boundary
		assert_true(edge.is_valid(), "off_role_multiplier %s accepted" % str(boundary))
	# Out-of-range, zero, negative and non-finite drawbacks are rejected.
	for bad_value: float in [0.49, 0.0, -0.5, 1.01, 2.0, NAN, INF, -INF]:
		var bad: WorkerSpecializationDefinition = legacy.duplicate() as WorkerSpecializationDefinition
		bad.off_role_multiplier = bad_value
		assert_false(bad.is_valid(), "off_role_multiplier %s rejected" % str(bad_value))
		assert_true(" ".join(bad.validate()).contains("off_role_multiplier"), "error names the field")
		# Invalid values are sanitised so runtime math never stalls or buffs.
		assert_eq(bad.get_off_role_multiplier(), 1.0, "invalid drawback sanitised to 1.0")
		assert_eq(bad.get_gather_multiplier_for(&"stone"), 1.0)
		assert_eq(bad.get_build_multiplier(), 1.0)

	# Build fallback: neutral build uses the off-role drawback; boosted/penalised
	# build multipliers are explicit and never double-applied.
	var neutral_build: WorkerSpecializationDefinition = legacy.duplicate() as WorkerSpecializationDefinition
	neutral_build.off_role_multiplier = 0.8
	assert_almost_eq(neutral_build.get_build_multiplier(), 0.8, 0.0001, "neutral build inherits off-role drawback")
	var boosted_build: WorkerSpecializationDefinition = neutral_build.duplicate() as WorkerSpecializationDefinition
	boosted_build.build_speed_multiplier = 1.8
	assert_almost_eq(boosted_build.get_build_multiplier(), 1.8, 0.0001, "build bonus wins over off-role")
	var explicit_build: WorkerSpecializationDefinition = neutral_build.duplicate() as WorkerSpecializationDefinition
	explicit_build.build_speed_multiplier = 0.75
	assert_almost_eq(explicit_build.get_build_multiplier(), 0.75, 0.0001, "explicit build penalty not stacked with off-role")


func test_summaries_split_advantages_from_drawbacks() -> void:
	var farmer: WorkerSpecializationDefinition = _spec(&"worker.farmer")
	assert_eq(farmer.get_bonus_summary(), "+60% wood", "bonus summary lists advantages only")
	assert_eq(farmer.get_drawback_summary(), "-20% other gathering · -25% build speed")
	assert_true(farmer.has_drawback())
	assert_eq(_spec(&"worker.builder").get_drawback_summary(), "-30% gathering")
	assert_eq(_spec(&"worker.scholar").get_drawback_summary(), "-20% gathering & build")
	assert_eq(_spec(&"worker.miner").get_drawback_summary(), "-20% other gathering & build")
	assert_eq(_spec(&"worker.trader").get_drawback_summary(), "-20% gathering & build")
	var penalty := WorkerSpecializationDefinition.new()
	penalty.specialization_id = &"worker.penalty"
	penalty.display_name = "Penalty"
	var kinds: Array[StringName] = [&"wood"]
	penalty.bonus_resources = kinds
	penalty.gather_rate_multiplier = 0.75
	penalty.build_speed_multiplier = 0.5
	assert_true(penalty.is_valid())
	assert_eq(penalty.get_bonus_summary(), "No bonus", "negative multipliers never show as advantages")
	assert_eq(penalty.get_drawback_summary(), "-25% wood · -50% build speed")
	assert_true(penalty.has_drawback())
	var income_penalty: WorkerSpecializationDefinition = penalty.duplicate() as WorkerSpecializationDefinition
	income_penalty.gather_rate_multiplier = 1.0
	income_penalty.build_speed_multiplier = 1.0
	income_penalty.gold_income_multiplier = 0.9
	income_penalty.research_speed_multiplier = 0.85
	income_penalty.trade_bonus_multiplier = 0.9
	assert_eq(income_penalty.get_drawback_summary(), "-10% gold income · -15% research speed · -10% trade")


func test_generic_worker_is_unaffected_by_specialization_data() -> void:
	var worker: SkirmishUnitEntity = _worker_entity(9310)
	assert_eq(worker.get_specialization(), &"")
	for kind: StringName in [&"wood", &"tree", &"stone", &"gold", &"berry", &"sheep", &"fish", &"farm"]:
		assert_almost_eq(worker.get_effective_gather_rate(kind), 0.8, 0.0001, "generic %s stays 0.8" % String(kind))
	assert_almost_eq(worker.get_effective_build_power(), 1.0, 0.0001, "generic build power stays 1.0")
	assert_almost_eq(worker.get_harvest_work_multiplier(&"tree"), 1.0, 0.0001)
	# A soldier can never receive a specialization.
	var soldier_def: UnitDefinition = _synthetic_worker_definition(&"unit.test_soldier")
	soldier_def.role = &"militia"
	var soldier := SkirmishUnitEntity.new()
	soldier.setup(9311, soldier_def, PLAYER)
	add_root_node(soldier)
	assert_false(soldier.apply_specialization(_spec(&"worker.farmer")), "soldier rejects specialization")
	assert_eq(soldier.get_specialization(), &"")


func test_farmer_bonus_kinds_boosted_other_kinds_and_build_penalised() -> void:
	var farmer: SkirmishUnitEntity = _worker_with_spec(&"worker.farmer", 9320)
	for kind: StringName in [&"wood", &"tree", &"berry", &"sheep", &"deer", &"boar", &"farm"]:
		assert_almost_eq(farmer.get_effective_gather_rate(kind), 1.28, 0.0001, "farmer bonus on %s" % String(kind))
	for kind: StringName in [&"stone", &"gold", &"fish", &"iron", &"mana"]:
		assert_almost_eq(farmer.get_effective_gather_rate(kind), 0.64, 0.0001, "farmer off-role penalty on %s" % String(kind))
	assert_almost_eq(farmer.get_effective_build_power(), 0.75, 0.0001, "farmer builds 25% slower")
	assert_almost_eq(farmer.get_harvest_work_multiplier(&"tree"), 1.6, 0.0001, "farmer chops 1.6x")
	assert_almost_eq(farmer.get_harvest_work_multiplier(&"sheep"), 1.6, 0.0001, "farmer slaughters 1.6x")
	assert_almost_eq(farmer.get_harvest_work_multiplier(&"stone"), 0.8, 0.0001, "farmer mines 0.8x via off-role")


func test_every_specialization_boosts_its_role_and_penalises_the_rest() -> void:
	var miner: SkirmishUnitEntity = _worker_with_spec(&"worker.miner", 9330)
	assert_almost_eq(miner.get_effective_gather_rate(&"stone"), 1.28, 0.0001)
	assert_almost_eq(miner.get_effective_gather_rate(&"gold"), 1.28, 0.0001)
	assert_almost_eq(miner.get_effective_gather_rate(&"wood"), 0.64, 0.0001, "miner wood -20%")
	assert_almost_eq(miner.get_effective_gather_rate(&"berry"), 0.64, 0.0001, "miner food -20%")
	assert_almost_eq(miner.get_effective_build_power(), 0.8, 0.0001, "miner builds 20% slower")
	assert_almost_eq(miner.get_harvest_work_multiplier(&"stone"), 1.6, 0.0001)
	assert_almost_eq(miner.get_harvest_work_multiplier(&"tree"), 0.8, 0.0001)

	var builder: SkirmishUnitEntity = _worker_with_spec(&"worker.builder", 9331)
	for kind: StringName in [&"wood", &"stone", &"gold", &"fish", &"farm"]:
		assert_almost_eq(builder.get_effective_gather_rate(kind), 0.56, 0.0001, "builder gathers %s -30%%" % String(kind))
	assert_almost_eq(builder.get_effective_build_power(), 1.8, 0.0001, "builder builds 80% faster")
	assert_almost_eq(builder.get_harvest_work_multiplier(&"tree"), 0.7, 0.0001, "builder chops 30% slower")

	var lumberjack: SkirmishUnitEntity = _worker_with_spec(&"worker.lumberjack", 9332)
	assert_almost_eq(lumberjack.get_effective_gather_rate(&"wood"), 1.44, 0.0001)
	assert_almost_eq(lumberjack.get_effective_gather_rate(&"tree"), 1.44, 0.0001)
	assert_almost_eq(lumberjack.get_effective_gather_rate(&"stone"), 0.6, 0.0001, "lumberjack stone -25%")
	assert_almost_eq(lumberjack.get_effective_gather_rate(&"gold"), 0.6, 0.0001)
	assert_almost_eq(lumberjack.get_effective_gather_rate(&"berry"), 0.6, 0.0001)
	assert_almost_eq(lumberjack.get_effective_build_power(), 0.75, 0.0001, "lumberjack builds 25% slower")
	assert_almost_eq(lumberjack.get_harvest_work_multiplier(&"tree"), 1.8, 0.0001)
	assert_almost_eq(lumberjack.get_harvest_work_multiplier(&"sheep"), 0.75, 0.0001)

	var fisherman: SkirmishUnitEntity = _worker_with_spec(&"worker.fisherman", 9333)
	assert_almost_eq(fisherman.get_effective_gather_rate(&"fish"), 1.52, 0.0001)
	for kind: StringName in [&"wood", &"stone", &"gold", &"berry"]:
		assert_almost_eq(fisherman.get_effective_gather_rate(kind), 0.6, 0.0001, "fisherman %s -25%%" % String(kind))
	assert_almost_eq(fisherman.get_effective_build_power(), 0.75, 0.0001, "fisherman builds 25% slower")

	var scholar: SkirmishUnitEntity = _worker_with_spec(&"worker.scholar", 9334)
	for kind: StringName in [&"wood", &"stone", &"gold", &"fish", &"farm"]:
		assert_almost_eq(scholar.get_effective_gather_rate(kind), 0.64, 0.0001, "scholar %s -20%%" % String(kind))
	assert_almost_eq(scholar.get_effective_build_power(), 0.8, 0.0001, "scholar builds 20% slower")

	var trader: SkirmishUnitEntity = _worker_with_spec(&"worker.trader", 9335)
	assert_almost_eq(trader.get_effective_gather_rate(&"gold"), 0.64, 0.0001, "trader gold has no mining bonus (-20% off-role)")
	assert_almost_eq(trader.get_effective_gather_rate(&"wood"), 0.64, 0.0001, "trader wood -20%")
	assert_almost_eq(trader.get_effective_gather_rate(&"stone"), 0.64, 0.0001)
	assert_almost_eq(trader.get_effective_gather_rate(&"gold"), trader.get_effective_gather_rate(&"wood"), 0.0001, "gold equals other gathering")
	assert_almost_eq(trader.get_effective_build_power(), 0.8, 0.0001, "trader builds 20% slower")


func test_drawbacks_stack_multiplicatively_with_technology_multipliers() -> void:
	var farmer: SkirmishUnitEntity = _worker_with_spec(&"worker.farmer", 9340)
	farmer.set_economy_multipliers(1.25, 1.5)
	assert_almost_eq(farmer.get_effective_gather_rate(&"wood"), 0.8 * 1.25 * 1.6, 0.0001, "bonus stacks with tech")
	assert_almost_eq(farmer.get_effective_gather_rate(&"stone"), 0.8 * 1.25 * 0.8, 0.0001, "drawback stacks with tech")
	assert_almost_eq(farmer.get_effective_build_power(), 1.5 * 0.75, 0.0001, "build drawback stacks with tech")
	var builder: SkirmishUnitEntity = _worker_with_spec(&"worker.builder", 9341)
	builder.set_economy_multipliers(1.25, 1.5)
	assert_almost_eq(builder.get_effective_build_power(), 1.5 * 1.8, 0.0001, "builder bonus unaffected by off-role")
	assert_almost_eq(builder.get_effective_gather_rate(&"wood"), 0.8 * 1.25 * 0.7, 0.0001, "builder off-role stacks with tech")


func test_world_specialization_spends_fee_once_and_reports_feedback() -> void:
	var world: SkirmishWorld = await _create_world()
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	assert_eq(workers.size(), 2)
	var worker: SkirmishUnitEntity = workers[0]
	var other: SkirmishUnitEntity = workers[1]
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	var events: Array = []
	world.worker_specialized.connect(func(target: SkirmishUnitEntity, spec_id: StringName) -> void:
		events.append([target, spec_id]))
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	# Farmer: 5 wood + 5 stone + 15 gold.
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 195, "stone": 95, "gold": 35, "food": 100}, "Farmer fee deducted exactly once")
	assert_eq(worker.get_specialization(), &"worker.farmer")
	assert_eq(events.size(), 1)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Worker specialized as Farmer.", false])
	# Re-requesting on the specialized Worker rejects before any spend.
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.miner"), {"ok": false, "reason": &"already_specialized"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 195, "stone": 95, "gold": 35, "food": 100}, "rejected specialization never charges")
	assert_eq(events.size(), 1)
	# Miner on the second Worker: 5 wood + 15 stone + 10 gold.
	assert_eq(world.request_specialize_worker(PLAYER, other.entity_id, &"worker.miner"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 190, "stone": 80, "gold": 25, "food": 100}, "Miner fee deducted exactly once")
	assert_eq(other.get_specialization(), &"worker.miner")
	assert_eq(events.size(), 2)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Worker specialized as Miner.", false])
	# Cost is checked before the specification is applied: no free specialization.
	assert_eq(worker.get_display_name(), "Farmer")
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 1.28, 0.0001, "Farmer bonus applied after paying")
	assert_almost_eq(worker.get_effective_gather_rate(&"stone"), 0.64, 0.0001, "Farmer drawback applied after paying")
	assert_almost_eq(worker.get_effective_build_power(), 0.75, 0.0001)
	assert_almost_eq(other.get_effective_gather_rate(&"stone"), 1.28, 0.0001, "Miner bonus applied")
	assert_almost_eq(other.get_effective_gather_rate(&"wood"), 0.64, 0.0001, "Miner drawback applied")
	assert_almost_eq(other.get_effective_build_power(), 0.8, 0.0001)


func test_world_specialization_insufficient_resources_rejects_without_side_effects() -> void:
	var world: SkirmishWorld = await _create_world()
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var events: Array = []
	world.worker_specialized.connect(func(target: SkirmishUnitEntity, spec_id: StringName) -> void:
		events.append([target, spec_id]))
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	# Wood-short for Farmer (needs 5 wood, 5 stone, 15 gold): 4 wood, plenty of the rest.
	_set_resources(world, PLAYER, 4, 100, 40)
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 4, "stone": 100, "gold": 40, "food": 100}, "failed wood check spends nothing")
	assert_eq(worker.get_specialization(), &"")
	assert_eq(worker.get_display_name(), "Worker")
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.8, 0.0001, "rejected specialization leaves generic rates")
	assert_almost_eq(worker.get_effective_build_power(), 1.0, 0.0001)
	assert_true(events.is_empty())
	assert_eq(feedbacks[feedbacks.size() - 1], ["Not enough resources to specialize.", true])
	# Gold-short for Farmer (enough wood/stone, 14 gold).
	_set_resources(world, PLAYER, 200, 100, 14)
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 14, "food": 100}, "failed gold check spends nothing")
	# Stone-short for Miner (needs 5 wood, 15 stone, 10 gold).
	_set_resources(world, PLAYER, 100, 14, 50)
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.miner"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 100, "stone": 14, "gold": 50, "food": 100}, "failed stone check spends nothing")
	# A different, affordable spec still succeeds afterwards (exact resources).
	_set_resources(world, PLAYER, 5, 15, 15)
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.scholar"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 0, "stone": 0, "gold": 0, "food": 100}, "exact fee drains to zero")
	assert_eq(worker.get_specialization(), &"worker.scholar")
	assert_eq(events.size(), 1)
	# Affordability is checked after already_specialized: no confusing spend path.
	_set_resources(world, PLAYER, 500, 500, 500)
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": false, "reason": &"already_specialized"})


func test_world_all_seven_specializations_charge_their_authored_cost() -> void:
	for spec_id: StringName in EXPECTED.keys():
		var world: SkirmishWorld = await _create_world()
		_set_resources(world, PLAYER, 500, 500, 500)
		var worker: SkirmishUnitEntity = _workers(world)[0]
		var expected_cost: Dictionary = (EXPECTED[spec_id] as Dictionary)["cost"] as Dictionary
		assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, spec_id), {"ok": true, "reason": &"ok"}, "%s accepted when affordable" % String(spec_id))
		assert_eq(worker.get_specialization(), spec_id)
		assert_eq(world.get_player_resources(PLAYER), {
			"wood": 500 - int(expected_cost["wood"]),
			"stone": 500 - int(expected_cost["stone"]),
			"gold": 500 - int(expected_cost["gold"]),
			"food": 100,
		}, "%s charged its authored fee" % String(spec_id))
		# Two workers specialized with the same spec both pay (no free repeat).
		var second_worker: SkirmishUnitEntity = _workers(world)[1]
		assert_eq(world.request_specialize_worker(PLAYER, second_worker.entity_id, spec_id), {"ok": true, "reason": &"ok"})
		assert_eq(world.get_player_resources(PLAYER), {
			"wood": 500 - int(expected_cost["wood"]) * 2,
			"stone": 500 - int(expected_cost["stone"]) * 2,
			"gold": 500 - int(expected_cost["gold"]) * 2,
			"food": 100,
		}, "%s second Worker charged too" % String(spec_id))


func test_world_inventory_refund_round_trip_and_enemy_isolation() -> void:
	var world: SkirmishWorld = await _create_world()
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	var farmer: WorkerSpecializationDefinition = _spec(&"worker.farmer")
	# The world refunds the fee if apply_specialization ever fails after spend;
	# the inventory round-trip must restore the exact wallet (defensive path).
	var before: Dictionary = inventory.get_snapshot()
	assert_true(inventory.can_afford_cost(farmer.get_cost()))
	assert_true(inventory.spend_cost(farmer.get_cost()))
	assert_eq(inventory.get_snapshot(), {"wood": 195, "stone": 95, "gold": 35, "food": 100})
	assert_true(inventory.refund_cost(farmer.get_cost()))
	assert_eq(inventory.get_snapshot(), before, "refund_cost restores the spent fee exactly")
	# Shortly-funded inventory cannot afford the cost.
	_set_resources(world, PLAYER, 4, 100, 40)
	assert_false(inventory.can_afford_cost(farmer.get_cost()))
	# Enemy wallet and Workers are never touched by player specialization.
	var enemy_before: Dictionary = world.get_player_resources(ENEMY)
	_set_resources(world, PLAYER, 200, 100, 50)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(ENEMY), enemy_before, "enemy economy untouched")
	for enemy_worker: SkirmishUnitEntity in _workers(world, ENEMY):
		assert_eq(enemy_worker.get_specialization(), &"")
		assert_almost_eq(enemy_worker.get_effective_gather_rate(&"wood"), 0.8, 0.0001, "enemy generic workers unaffected")
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	assert_eq(world.request_specialize_worker(PLAYER, enemy_worker.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_owner"})
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		feedbacks.append([player_id, message]))
	assert_eq(world.request_specialize_worker(ENEMY, enemy_worker.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(ENEMY), {
		"wood": int(enemy_before["wood"]) - 5,
		"stone": int(enemy_before["stone"]) - 5,
		"gold": int(enemy_before["gold"]) - 15,
		"food": int(enemy_before["food"]),
	}, "enemy pays its own fee")
	assert_eq(enemy_worker.get_specialization(), &"worker.farmer")


func test_world_economy_hooks_combine_with_drawbacks() -> void:
	var world: SkirmishWorld = await _create_world()
	_set_resources(world, PLAYER, 500, 500, 500)
	var market: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.market", Vector3(1.0, 0.0, 1.0), true
	) as BuildingEntity
	assert_not_null(market)
	if market == null:
		return
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001, "Market needs a trade network before paying")
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.trader"), {"ok": true, "reason": &"ok"})
	# Trader: no gold-mining bonus, activates trade network, +10% passive gold income, +15% trade, -20% gathering/build.
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.25 * 1.1, 0.0001, "Trader activates network and gold income hook live")
	assert_almost_eq(worker.get_effective_gather_rate(&"gold"), 0.8 * 0.8, 0.0001, "Trader mines gold 20% slower")
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.64, 0.0001, "Trader drawback")
	assert_almost_eq(worker.get_effective_build_power(), 0.8, 0.0001, "Trader build drawback")
	assert_almost_eq(SkirmishContentRegistry.get_worker_trade_bonus_multiplier(&"worker.trader"), 1.15, 0.0001)
	assert_almost_eq(SkirmishTechBonuses.apply_trade_bonus_multiplier(50.0, 1.15), 57.5, 0.0001)
	assert_almost_eq(SkirmishContentRegistry.get_worker_research_speed_multiplier(&"worker.scholar"), 1.25, 0.0001)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(12.0, 1.25), 9.6, 0.0001)
	# Registry/tech-bonus gather helpers surface the drawback too.
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.trader", &"gold"), 0.8, 0.0001)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.trader", &"wood"), 0.8, 0.0001)
	assert_almost_eq(SkirmishTechBonuses.get_worker_gather_multiplier(_spec(&"worker.builder"), &"stone"), 0.7, 0.0001)
	var mods: Dictionary = SkirmishContentRegistry.get_worker_specialization_modifiers(&"worker.farmer")
	assert_almost_eq(float(mods["off_role_multiplier"]), 0.8, 0.0001)
	assert_almost_eq(float(mods["build_multiplier"]), 0.75, 0.0001)
	var neutral_mods: Dictionary = SkirmishTechBonuses.resolve_worker_specialization(null)
	assert_almost_eq(float(neutral_mods["off_role_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(neutral_mods["build_multiplier"]), 1.0, 0.0001)
