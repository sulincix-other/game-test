extends "res://tests/framework/test_case.gd"
## Nation-specific Worker training cost (server-authoritative), wood + food only:
## Aurelith 15 wood + 35 food, Dunescar 50 food, Ironvale 35 wood + 15 food,
## Thornwood 50 wood. Stone and gold are never charged for Workers.
## Legacy/no-nation worlds fall back to the UnitDefinition cost (50 wood).

const PLAYER: int = 1
const ENEMY: int = 2
const NATION_COSTS: Array[Array] = [
	[&"nation.aurelith", {"wood": 15, "food": 35}, "15 wood, 35 food"],
	[&"nation.dunescar", {"food": 50}, "50 food"],
	[&"nation.ironvale", {"wood": 35, "food": 15}, "35 wood, 15 food"],
	[&"nation.thornwood", {"wood": 50}, "50 wood"],
]
const KINDS: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]


func _create_world(nations: Dictionary = {}, ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "WorkerNationCostWorld"
	add_root_node(world)
	world.configure(map, nations)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _town_center(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker() and unit.is_alive():
			result.append(unit)
	return result


func _wallet(world: SkirmishWorld, player_id: int = PLAYER) -> Dictionary:
	return world.get_player_resources(player_id).duplicate()


func _set_wallet(world: SkirmishWorld, amounts: Dictionary, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.spend(inventory.get_snapshot())
	for kind: StringName in KINDS:
		var amount: int = int(amounts.get(kind, 0))
		if amount > 0:
			inventory.add(kind, amount)


func _spawn_completed(world: SkirmishWorld, building_id: StringName, around: Vector3) -> BuildingEntity:
	for distance: float in [5.4, 6.4, 7.4, 8.4]:
		for index: int in range(16):
			var angle: float = TAU * float(index) / 16.0
			var candidate: Vector3 = around + Vector3(cos(angle), 0.0, sin(angle)) * distance
			if world.get_bounds().has_point(Vector2(candidate.x, candidate.z)) and not world.is_position_blocked_for_unit(candidate.x, candidate.z, 2.0, &"land"):
				candidate.y = 0.0
				return world._spawn_building(PLAYER, building_id, candidate, true)
	return null


func _advance_queue_until_empty(world: SkirmishWorld, building_entity_id: int, max_steps: int = 400) -> bool:
	var steps: int = 0
	while not world.get_production_queue_entries(building_entity_id).is_empty() and steps < max_steps:
		world.advance(0.1)
		steps += 1
	return world.get_production_queue_entries(building_entity_id).is_empty()


func _required_kinds(cost: Dictionary) -> Array[StringName]:
	var kinds: Array[StringName] = []
	for kind: StringName in KINDS:
		if int(cost.get(kind, 0)) > 0:
			kinds.append(kind)
	return kinds


func test_all_four_nations_effective_worker_cost_uses_wood_food_mix_only() -> void:
	for entry: Array in NATION_COSTS:
		var nation_id: StringName = entry[0] as StringName
		var expected: Dictionary = entry[1] as Dictionary
		var label: String = entry[2] as String
		var world: SkirmishWorld = await _create_world({PLAYER: nation_id})
		var cost: Dictionary = world.get_unit_cost(PLAYER, &"unit.worker")
		assert_eq(cost, expected, "%s worker cost mix" % String(nation_id))
		for raw_kind: Variant in cost.keys():
			var kind: StringName = StringName(str(raw_kind))
			assert_true(kind == &"wood" or kind == &"food", "%s worker cost never uses %s" % [String(nation_id), String(kind)])
		cost["wood"] = 999
		cost["stone"] = 999
		cost["gold"] = 999
		assert_eq(world.get_unit_cost(PLAYER, &"unit.worker"), expected, "returned cost dictionary is a fresh copy")
		var militia_def: UnitDefinition = world.get_unit_definition(&"unit.militia")
		assert_eq(world.get_unit_cost(PLAYER, &"unit.militia"), militia_def.get_cost(), "non-worker cost unchanged")
		assert_eq(world.get_unit_cost(PLAYER, &"unit.unknown"), {}, "unknown unit cost empty")
		var nation: NationDefinition = NationRegistry.get_nation_definition(nation_id)
		assert_eq(nation.worker_cost_wood, int(expected.get("wood", 0)), "%s worker_cost_wood field" % String(nation_id))
		assert_eq(nation.worker_cost_food, int(expected.get("food", 0)), "%s worker_cost_food field" % String(nation_id))
		assert_eq(nation.get_worker_cost(), expected, "NationDefinition getter")
		assert_eq(nation.get_worker_cost_label(), label, "NationDefinition label")
		assert_eq(nation.validate(), PackedStringArray(), "%s authored definition validates" % String(nation_id))


func test_nation_worker_cost_validation_rejects_negative_overflow_and_zero_total() -> void:
	var base: NationDefinition = NationRegistry.get_nation_definition(&"nation.aurelith")
	assert_eq(base.validate(), PackedStringArray(), "authored mixed nation validates")
	var negative_wood: NationDefinition = base.duplicate(true) as NationDefinition
	negative_wood.worker_cost_wood = -1
	assert_true(_contains_error(negative_wood.validate(), "worker_cost_wood"), "negative wood rejected")
	var negative_food: NationDefinition = base.duplicate(true) as NationDefinition
	negative_food.worker_cost_food = -1
	assert_true(_contains_error(negative_food.validate(), "worker_cost_food"), "negative food rejected")
	var overflow_wood: NationDefinition = base.duplicate(true) as NationDefinition
	overflow_wood.worker_cost_wood = 10001
	assert_true(_contains_error(overflow_wood.validate(), "worker_cost_wood"), "overflow wood rejected")
	var overflow_food: NationDefinition = base.duplicate(true) as NationDefinition
	overflow_food.worker_cost_food = 10001
	assert_true(_contains_error(overflow_food.validate(), "worker_cost_food"), "overflow food rejected")
	var zero_total: NationDefinition = base.duplicate(true) as NationDefinition
	zero_total.worker_cost_wood = 0
	zero_total.worker_cost_food = 0
	assert_true(_contains_error(zero_total.validate(), "greater than 0"), "zero total worker cost rejected")
	assert_eq(zero_total.get_worker_cost(), {}, "zero total getter is defensively empty")
	assert_eq(zero_total.get_worker_cost_label(), "Free")


func _contains_error(errors: PackedStringArray, needle: String) -> bool:
	for error: String in errors:
		if error.contains(needle):
			return true
	return false


func test_nation_worker_training_matrix_atomic_wood_food_deduction() -> void:
	for entry: Array in NATION_COSTS:
		var nation_id: StringName = entry[0] as StringName
		var expected: Dictionary = entry[1] as Dictionary
		var world: SkirmishWorld = await _create_world({PLAYER: nation_id})
		var tc: BuildingEntity = _town_center(world)
		assert_not_null(tc)
		if tc == null:
			continue
		var workers_before: int = _workers(world).size()
		# Each required wood/food pool short by one rejects atomically, even with
		# every other pool full; the insufficient pool is never charged.
		var required: Array[StringName] = _required_kinds(expected)
		for short_kind: StringName in required:
			var short_wallet: Dictionary = {&"wood": 500, &"stone": 500, &"gold": 500, &"food": 500}
			short_wallet[short_kind] = int(expected[short_kind]) - 1
			_set_wallet(world, short_wallet)
			var rejected: Dictionary = world.request_train(PLAYER, tc.entity_id, &"unit.worker")
			assert_eq(StringName(rejected.get("reason", &"")), &"not_enough_resources", "%s rejects without enough %s" % [String(nation_id), String(short_kind)])
			assert_eq(_wallet(world), short_wallet, "rejected %s training leaves every pool untouched" % String(nation_id))
			assert_eq(world.get_production_queue_entries(tc.entity_id).size(), 0, "rejected training queues nothing")
		# Sufficient wood/food deducts exactly the mix; decoy stone/gold and
		# surplus wood/food stay untouched.
		var funded: Dictionary = {
			&"wood": int(expected.get("wood", 0)) + 100,
			&"stone": 70,
			&"gold": 90,
			&"food": int(expected.get("food", 0)) + 100,
		}
		_set_wallet(world, funded)
		var before: Dictionary = _wallet(world)
		var accepted: Dictionary = world.request_train(PLAYER, tc.entity_id, &"unit.worker")
		assert_true(bool(accepted.get("ok", false)), "%s accepts funded worker: %s" % [String(nation_id), str(accepted)])
		var after: Dictionary = _wallet(world)
		for kind: StringName in KINDS:
			var spent: int = int(expected.get(kind, 0))
			assert_eq(int(after[kind]), int(before[kind]) - spent, "%s: %s deduction exactly %d" % [String(nation_id), String(kind), spent])
		assert_eq(int(after[&"stone"]), 70, "%s: stone never charged" % String(nation_id))
		assert_eq(int(after[&"gold"]), 90, "%s: gold never charged" % String(nation_id))
		assert_eq(world.get_production_queue_entries(tc.entity_id).size(), 1, "worker queued")
		assert_true(_advance_queue_until_empty(world, tc.entity_id), "%s worker finished training" % String(nation_id))
		assert_eq(_workers(world).size(), workers_before + 1, "%s spawned a Worker" % String(nation_id))
		# Exact-cost wallet succeeds and bottoms out the required pools.
		var exact_wallet: Dictionary = {
			&"wood": int(expected.get("wood", 0)),
			&"stone": 33,
			&"gold": 44,
			&"food": int(expected.get("food", 0)),
		}
		_set_wallet(world, exact_wallet)
		var exact_result: Dictionary = world.request_train(PLAYER, tc.entity_id, &"unit.worker")
		assert_true(bool(exact_result.get("ok", false)), "%s accepts exact-cost worker: %s" % [String(nation_id), str(exact_result)])
		assert_eq(_wallet(world), {&"wood": 0, &"stone": 33, &"gold": 44, &"food": 0}, "%s exact mix leaves only decoy stone/gold" % String(nation_id))
		assert_true(_advance_queue_until_empty(world, tc.entity_id), "%s exact-cost worker finished" % String(nation_id))
		assert_eq(_workers(world).size(), workers_before + 2, "%s spawned second Worker" % String(nation_id))


func test_food_part_of_mixed_worker_cost_emits_food_changed_once() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith"})
	var tc: BuildingEntity = _town_center(world)
	assert_not_null(tc)
	if tc == null:
		return
	_set_wallet(world, {&"wood": 100, &"stone": 50, &"gold": 60, &"food": 100})
	var food_events: Array[int] = []
	world.food_changed.connect(func(player_id: int, food: int) -> void:
		if player_id == PLAYER:
			food_events.append(food))
	assert_true(bool(world.request_train(PLAYER, tc.entity_id, &"unit.worker").get("ok", false)))
	assert_eq(food_events, [65] as Array[int], "mixed Aurelith worker spends 35 food and emits food_changed once")
	assert_eq(_wallet(world), {&"wood": 85, &"stone": 50, &"gold": 60, &"food": 65}, "wood 15 and food 35 spent together")


func test_legacy_world_falls_back_to_wood_and_nation_change_applies_mix() -> void:
	var legacy: SkirmishWorld = await _create_world()
	var worker_def: UnitDefinition = legacy.get_unit_definition(&"unit.worker")
	assert_eq(legacy.get_unit_cost(PLAYER, &"unit.worker"), worker_def.get_cost(), "legacy world uses definition cost")
	assert_eq(legacy.get_unit_cost(PLAYER, &"unit.worker"), {"wood": 50, "stone": 0, "gold": 0}, "legacy fallback is 50 wood")
	var legacy_tc: BuildingEntity = _town_center(legacy)
	_set_wallet(legacy, {&"wood": 50, &"stone": 30, &"gold": 20})
	assert_true(bool(legacy.request_train(PLAYER, legacy_tc.entity_id, &"unit.worker").get("ok", false)), "legacy trains with wood")
	assert_eq(_wallet(legacy), {&"wood": 0, &"stone": 30, &"gold": 20, &"food": 0}, "legacy spent 50 wood only")
	# Assigning a nation mid-match changes the effective cost immediately.
	var world: SkirmishWorld = await _create_world()
	assert_eq(world.get_unit_cost(PLAYER, &"unit.worker").get("wood", 0), 50, "unassigned fallback starts as wood")
	assert_true(world.set_player_nation(PLAYER, &"nation.aurelith"))
	assert_eq(world.get_unit_cost(PLAYER, &"unit.worker"), {&"wood": 15, &"food": 35}, "nation change applies Aurelith mix")
	var tc: BuildingEntity = _town_center(world)
	_set_wallet(world, {&"wood": 100, &"stone": 50, &"gold": 60, &"food": 34})
	assert_false(bool(world.request_train(PLAYER, tc.entity_id, &"unit.worker").get("ok", true)), "short food rejects mixed worker despite wood")
	assert_eq(_wallet(world), {&"wood": 100, &"stone": 50, &"gold": 60, &"food": 34}, "failed mixed training leaves every pool untouched")
	assert_eq(world.get_production_queue_entries(tc.entity_id).size(), 0, "failed mixed training queues nothing")
	_set_wallet(world, {&"wood": 100, &"stone": 50, &"gold": 60, &"food": 0})
	assert_false(bool(world.request_train(PLAYER, tc.entity_id, &"unit.worker").get("ok", true)), "zero food rejects mixed worker despite wood")
	assert_eq(_wallet(world), {&"wood": 100, &"stone": 50, &"gold": 60, &"food": 0}, "zero-food rejection leaves wood untouched")
	_set_wallet(world, {&"wood": 15, &"stone": 50, &"gold": 60, &"food": 35})
	assert_true(bool(world.request_train(PLAYER, tc.entity_id, &"unit.worker").get("ok", false)), "wood+food funds mixed worker")
	assert_eq(_wallet(world), {&"wood": 0, &"stone": 50, &"gold": 60, &"food": 0}, "mixed cost spends 15 wood + 35 food only")
	for expected_entry: Array in [
		[&"nation.ironvale", {&"wood": 35, &"food": 15}],
		[&"nation.dunescar", {&"food": 50}],
		[&"nation.thornwood", {&"wood": 50}],
	]:
		var next_nation: StringName = expected_entry[0] as StringName
		assert_true(world.set_player_nation(PLAYER, next_nation))
		assert_eq(world.get_unit_cost(PLAYER, &"unit.worker"), expected_entry[1], "%s applies immediately" % String(next_nation))


func test_drill_and_specialization_costs_are_unaffected_by_worker_nation_cost() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith"})
	var tc: BuildingEntity = _town_center(world)
	var barracks: BuildingEntity = _spawn_completed(world, &"building.barracks", tc.global_position)
	assert_not_null(barracks)
	if barracks == null:
		return
	var militia_cost: Dictionary = world.get_drill_cost(&"unit.militia")
	var militia_def: UnitDefinition = world.get_unit_definition(&"unit.militia")
	var expected_drill: Dictionary = {
		"wood": ceili(float(militia_def.wood_cost) * SkirmishWorld.DRILL_COST_MULTIPLIER),
		"stone": ceili(float(militia_def.stone_cost) * SkirmishWorld.DRILL_COST_MULTIPLIER),
		"gold": ceili(float(militia_def.gold_cost) * SkirmishWorld.DRILL_COST_MULTIPLIER),
	}
	if militia_def.food_cost > 0:
		expected_drill["food"] = ceili(float(militia_def.food_cost) * SkirmishWorld.DRILL_COST_MULTIPLIER)
	assert_eq(militia_cost, expected_drill, "drill cost keeps authored discount, unaffected by nation worker wood+food cost")
	_set_wallet(world, militia_cost)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var traniee: SkirmishUnitEntity = workers[0]
	var drill: Dictionary = world.request_drill_worker(PLAYER, traniee.entity_id, barracks.entity_id, &"unit.militia")
	assert_true(bool(drill.get("ok", false)), "drill accepted with exact drill cost: %s" % str(drill))
	assert_eq(_wallet(world), {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}, "drill spends only its drill cost")
	# Specialization fee still uses the specialization table (wood 5 + gold 25).
	var worker: SkirmishUnitEntity = workers[1]
	_set_wallet(world, {&"gold": 25})
	var missing_wood: Dictionary = world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.trader")
	assert_eq(StringName(missing_wood.get("reason", &"")), &"not_enough_resources", "specialization still requires its authored wood fee")
	_set_wallet(world, {&"wood": 5, &"gold": 25})
	var specialized: Dictionary = world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.trader")
	assert_true(bool(specialized.get("ok", false)), "specialization succeeds with authored fee")
	assert_eq(_wallet(world), {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}, "specialization spends authored wood+gold fee")
	assert_eq(worker.get_specialization(), &"worker.trader")


func test_ai_trains_workers_with_its_nation_mix_and_plans_both_gatherers() -> void:
	for entry: Array in NATION_COSTS:
		var nation_id: StringName = entry[0] as StringName
		var expected: Dictionary = entry[1] as Dictionary
		var world: SkirmishWorld = await _create_world({PLAYER: &"nation.thornwood", ENEMY: nation_id}, true)
		assert_eq(world.get_unit_cost(ENEMY, &"unit.worker"), expected, "AI nation effective worker cost")
		var ai: SkirmishAiController = world._ai_controllers[ENEMY] as SkirmishAiController
		assert_not_null(ai)
		if ai == null:
			continue
		var required: Array[StringName] = _required_kinds(expected)
		# Direct gather-plan check: every required pool that is low gets a
		# gatherer, shifting from an overstaffed donor when needed.
		if required.size() == 2:
			_set_wallet(world, {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}, ENEMY)
			var both_low: Dictionary = ai._prioritize_worker_cost_gatherer(
				{&"wood": 2, &"stone": 0, &"gold": 0, &"food": 0}, 2, _wallet(world, ENEMY)
			)
			assert_true(int(both_low.get(&"wood", 0)) >= 1, "%s plan covers wood: %s" % [String(nation_id), str(both_low)])
			assert_true(int(both_low.get(&"food", 0)) >= 1, "%s plan covers food: %s" % [String(nation_id), str(both_low)])
			_set_wallet(world, {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 500}, ENEMY)
			var wood_missing: Dictionary = ai._prioritize_worker_cost_gatherer(
				{&"wood": 0, &"stone": 0, &"gold": 0, &"food": 2}, 2, _wallet(world, ENEMY)
			)
			assert_true(int(wood_missing.get(&"wood", 0)) >= 1, "%s plan covers low wood: %s" % [String(nation_id), str(wood_missing)])
			assert_true(int(wood_missing.get(&"food", 0)) >= 1, "%s keeps a food gatherer: %s" % [String(nation_id), str(wood_missing)])
			_set_wallet(world, {&"wood": 500, &"stone": 0, &"gold": 0, &"food": 0}, ENEMY)
			var food_missing: Dictionary = ai._prioritize_worker_cost_gatherer(
				{&"wood": 2, &"stone": 0, &"gold": 0, &"food": 0}, 2, _wallet(world, ENEMY)
			)
			assert_true(int(food_missing.get(&"food", 0)) >= 1, "%s plan covers low food: %s" % [String(nation_id), str(food_missing)])
			assert_true(int(food_missing.get(&"wood", 0)) >= 1, "%s keeps a wood gatherer: %s" % [String(nation_id), str(food_missing)])
		else:
			var cost_kind: StringName = required[0]
			var other_kind: StringName = &"food" if cost_kind == &"wood" else &"wood"
			var plan_wallet: Dictionary = {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}
			plan_wallet[other_kind] = 500
			_set_wallet(world, plan_wallet, ENEMY)
			var donor_plan: Dictionary = {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}
			donor_plan[other_kind] = 2
			var shifted: Dictionary = ai._prioritize_worker_cost_gatherer(donor_plan, 2, _wallet(world, ENEMY))
			assert_true(int(shifted.get(cost_kind, 0)) >= 1, "%s AI gather plan targets %s when stock is low (plan %s)" % [String(nation_id), String(cost_kind), str(shifted)])
		# Distribution check at worker_count 2 with the cost pools drained.
		_set_wallet(world, {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}, ENEMY)
		var desired: Dictionary = ai._desired_worker_distribution(2)
		for cost_kind_2: StringName in required:
			assert_true(int(desired.get(cost_kind_2, 0)) >= 1, "%s distribution covers %s (plan %s)" % [String(nation_id), String(cost_kind_2), str(desired)])
		# AI training spends exactly the nation wood/food mix and nothing else.
		var training_wallet: Dictionary = {
			&"wood": int(expected.get("wood", 0)) + 10,
			&"stone": 0,
			&"gold": 0,
			&"food": int(expected.get("food", 0)) + 10,
		}
		_set_wallet(world, training_wallet, ENEMY)
		var tc: BuildingEntity = _town_center(world, ENEMY)
		assert_not_null(tc)
		if tc == null:
			continue
		for _step: int in range(25):
			world.advance(0.1)
		var entries: Array[Dictionary] = world.get_production_queue_entries(tc.entity_id)
		var queued_worker: bool = false
		for queue_entry: Dictionary in entries:
			if StringName(queue_entry.get("unit_id", &"")) == &"unit.worker":
				queued_worker = true
		assert_true(queued_worker, "%s AI queued a Worker: %s" % [String(nation_id), str(entries)])
		var wallet: Dictionary = _wallet(world, ENEMY)
		for kind: StringName in KINDS:
			var expected_left: int = 10 if (kind == &"wood" or kind == &"food") else 0
			assert_eq(int(wallet[kind]), expected_left, "%s AI wallet %s after paying mix" % [String(nation_id), String(kind)])
