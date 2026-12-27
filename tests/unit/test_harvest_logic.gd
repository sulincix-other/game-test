extends "res://tests/framework/test_case.gd"
## Unit tests for the pure harvest rule table and ResourceNodeEntity harvest
## stages: alive -> carcass, standing -> felled, berry regrow, take() guards.

func _context() -> Dictionary:
	return {
		"bounds": Rect2(-100.0, -100.0, 200.0, 200.0),
		"is_dry": func(_x: float, _z: float) -> bool: return true,
	}


func _node(entity_id: int, kind: StringName, amount: int, variant: StringName = &"") -> ResourceNodeEntity:
	var node := ResourceNodeEntity.new()
	node.setup_with_home(entity_id, kind, amount, Vector3.ZERO, variant)
	add_root_node(node)
	return node


func _gatherer(gather_rate: float = 0.8) -> SkirmishUnitEntity:
	var definition := UnitDefinition.new()
	definition.unit_id = &"unit.harvest_dummy"
	definition.display_name = "Harvest Dummy"
	definition.role = &"worker"
	definition.model_key = &"unit.worker"
	definition.max_health = 45.0
	definition.gather_rate = gather_rate
	definition.carry_capacity = 10
	definition.build_power = 1.0
	assert_true(definition.validate().is_empty())
	var unit := SkirmishUnitEntity.new()
	unit.setup(9500, definition, 1)
	add_root_node(unit)
	return unit


func test_rule_table_is_valid_and_yields_are_unchanged() -> void:
	assert_eq(HarvestState.validate_rules().size(), 0, "rule table self-check: %s" % str(HarvestState.validate_rules()))
	assert_eq(HarvestState.get_initial_stage(&"sheep"), HarvestState.STAGE_ALIVE)
	assert_eq(HarvestState.get_initial_stage(&"tree"), HarvestState.STAGE_STANDING)
	assert_eq(HarvestState.get_initial_stage(&"berry"), HarvestState.STAGE_INTACT)
	assert_almost_eq(HarvestState.get_animal_kill_time(&"sheep"), 2.4, 0.0001, "sheep slaughter time")
	assert_almost_eq(HarvestState.get_animal_kill_time(&"deer"), 3.0, 0.0001, "deer hunt time")
	assert_almost_eq(HarvestState.get_animal_kill_time(&"boar"), 6.4, 0.0001, "boar hunt time")
	assert_eq(HarvestState.get_tree_chop_hits(&"pine"), 6)
	assert_eq(HarvestState.get_tree_chop_hits(&"oak"), 8)
	assert_eq(HarvestState.get_tree_chop_hits(&"birch"), 5)
	assert_eq(HarvestState.get_tree_chop_hits(&"maple"), 7)
	assert_almost_eq(HarvestState.get_tree_chop_time(&"birch"), 3.75, 0.0001)
	assert_almost_eq(HarvestState.get_regrow_seconds(&"berry"), 45.0, 0.0001)
	assert_almost_eq(HarvestState.get_regrow_seconds(&"sheep"), 0.0, 0.0001)
	for kind: StringName in [&"tree", &"logs", &"wood"]:
		assert_eq(HarvestState.get_gathered_kind(kind), &"wood", "%s gathers wood" % String(kind))
		assert_eq(HarvestState.get_deposit_kind(&"wood"), &"wood")
	for kind: StringName in [&"berry", &"sheep", &"deer", &"boar", &"fish"]:
		assert_eq(HarvestState.get_gathered_kind(kind), kind)
		assert_eq(HarvestState.get_deposit_kind(kind), &"food", "%s banks food" % String(kind))
	for kind: StringName in [&"stone", &"gold", &"iron"]:
		assert_eq(HarvestState.get_gathered_kind(kind), kind)
		assert_eq(HarvestState.get_deposit_kind(kind), kind)
	assert_eq(HarvestState.get_strike_kind(&"tree", HarvestState.STAGE_STANDING), &"chop")
	assert_eq(HarvestState.get_strike_kind(&"sheep", HarvestState.STAGE_ALIVE), &"slaughter")
	assert_eq(HarvestState.get_strike_kind(&"deer", HarvestState.STAGE_ALIVE), &"hunt")
	assert_eq(HarvestState.get_strike_kind(&"boar", HarvestState.STAGE_ALIVE), &"hunt")
	assert_eq(HarvestState.get_strike_kind(&"stone", HarvestState.STAGE_INTACT), &"")
	assert_eq(HarvestState.get_strike_kind(&"sheep", HarvestState.STAGE_CARCASS), &"")
	assert_eq(HarvestState.get_kill_feedback(&"sheep", false), "Sheep slaughtered.")
	assert_eq(HarvestState.get_kill_feedback(&"deer", false), "Deer hunted.")
	assert_eq(HarvestState.get_kill_feedback(&"boar", false), "Wild Boar slain.")
	assert_eq(HarvestState.get_kill_feedback(&"sheep", true), "Sheep slain.")


func test_live_sheep_must_die_before_meat_can_be_taken() -> void:
	var sheep: ResourceNodeEntity = _node(9101, &"sheep", 110)
	assert_eq(sheep.get_display_name(), "Sheep")
	assert_eq(sheep.get_model_key(), &"resource.sheep")
	assert_true(sheep.is_live_animal() and sheep.is_attackable_game())
	assert_true(sheep.requires_harvest_work())
	assert_eq(sheep.get_health(), 30.0, "live sheep health bar shows animal HP")
	assert_eq(sheep.get_max_health(), 30.0)
	assert_eq(sheep.get_remaining(), 110, "potential meat stays intact while alive")
	assert_eq(sheep.take(50), 0, "no meat without death")
	assert_eq(sheep.get_remaining(), 110)
	assert_eq(sheep.apply_harvest_work(0.7) as Dictionary, {"strikes": 0, "killed": false, "felled": false})
	assert_eq(sheep.apply_harvest_work(0.2) as Dictionary, {"strikes": 1, "killed": false, "felled": false})
	assert_almost_eq(sheep.get_health(), 20.0, 0.0001)
	assert_almost_eq(sheep.get_harvest_progress(), 1.0 / 3.0, 0.001)
	assert_eq(sheep.get_stage_hits(), Vector2i(1, 3))
	assert_eq(sheep.take(50), 0, "wounded sheep still yields no meat")
	var final_strike: Dictionary = sheep.apply_harvest_work(1.6)
	assert_eq(final_strike["strikes"], 2)
	assert_true(bool(final_strike["killed"]), "third strike kills the sheep")
	assert_false(bool(final_strike["felled"]))
	assert_eq(sheep.get_stage(), HarvestState.STAGE_CARCASS)
	assert_true(sheep.is_carcass())
	assert_false(sheep.is_live_animal())
	assert_false(sheep.is_attackable_game(), "carcass is not an attack target")
	assert_false(sheep.requires_harvest_work())
	assert_eq(sheep.get_display_name(), "Sheep Carcass")
	assert_eq(sheep.get_model_key(), &"resource.sheep_carcass")
	assert_eq(sheep.get_health(), 110.0, "carcass health bar shows remaining meat")
	assert_eq(sheep.get_max_health(), 110.0)
	assert_true(sheep.is_alive() and sheep.is_selectable())
	assert_true(sheep.consume_kill_event(), "kill event pending once")
	assert_false(sheep.consume_kill_event(), "kill event consumed only once")
	var extra: Dictionary = sheep.apply_harvest_work(5.0)
	assert_eq(int(extra["strikes"]), 0, "carcass ignores harvest work")
	assert_false(bool(extra["killed"]))
	assert_eq(sheep.take(0), 0)
	assert_eq(sheep.take(46), 46, "butchering carcass yields meat")
	assert_eq(sheep.get_remaining(), 64)
	assert_eq(sheep.take(1000), 64, "take clamps to remaining meat")
	assert_eq(sheep.get_remaining(), 0)
	assert_false(sheep.is_alive())
	assert_false(sheep.is_selectable())


func test_parallel_workers_share_hits_and_credit_the_killing_call_once() -> void:
	var deer: ResourceNodeEntity = _node(9201, &"deer", 150)
	var kills: int = 0
	var first: Dictionary = deer.apply_harvest_work(0.4)
	var second: Dictionary = deer.apply_harvest_work(0.35)
	assert_eq(int(first["strikes"]) + int(second["strikes"]), 1, "two workers' partial work adds to one strike")
	assert_false(bool(second["killed"]))
	var third: Dictionary = deer.apply_harvest_work(0.75)
	var fourth: Dictionary = deer.apply_harvest_work(0.75)
	var fifth: Dictionary = deer.apply_harvest_work(0.75)
	assert_false(bool(third["killed"]), "2nd strike leaves 20 HP")
	assert_false(bool(fourth["killed"]), "3rd strike leaves 10 HP")
	assert_true(bool(fifth["killed"]), "4th strike (5th call) kills the 40 HP deer")
	for outcome: Dictionary in [first, second, third, fourth, fifth]:
		if bool(outcome["killed"]):
			kills += 1
	assert_eq(kills, 1, "exactly one call observes the kill")
	assert_eq(deer.get_display_name(), "Deer Carcass")
	assert_eq(deer.get_remaining(), 150, "carcass keeps the full meat yield")
	var late: Dictionary = deer.apply_harvest_work(10.0)
	assert_eq(int(late["strikes"]), 0)
	assert_false(bool(late["killed"]), "dead deer cannot be killed twice")


func test_combat_damage_kills_game_into_carcass_and_carcass_is_inert() -> void:
	var boar: ResourceNodeEntity = _node(9301, &"boar", 200)
	boar.global_position = Vector3(-3.0, 0.0, 5.0)
	boar.set_home_position(boar.global_position)
	var worker: SkirmishUnitEntity = _gatherer()
	worker.global_position = Vector3(-2.0, 0.0, 5.0)
	assert_eq(boar.advance_behavior(1.5, [worker]), 6, "living boar still attacks nearby units")
	assert_false(boar.apply_damage(50.0), "50 dmg does not kill an 80 HP boar")
	assert_eq(boar.get_stage(), HarvestState.STAGE_ALIVE)
	assert_eq(boar.get_health(), 30.0)
	assert_eq(boar.take(20), 0, "wounded boar still yields no meat")
	assert_true(boar.apply_damage(30.0), "remaining 30 dmg kills the boar")
	assert_eq(boar.get_stage(), HarvestState.STAGE_CARCASS)
	assert_eq(boar.get_display_name(), "Boar Carcass")
	assert_eq(boar.get_remaining(), 200, "combat kill keeps the full 200 meat")
	assert_false(boar.apply_damage(10.0), "dead boar ignores further damage")
	assert_eq(boar.advance_behavior(3.0, [worker]), 0, "carcass stops attacking")
	var worker_health: float = worker.get_health()
	assert_almost_eq(worker_health, 45.0 - 6.0, 0.001, "only the pre-death boar hit landed")
	assert_true(boar.consume_kill_event())
	var others: Array[StringName] = [&"tree", &"wood", &"stone", &"berry", &"fish"]
	for index: int in range(others.size()):
		var kind: StringName = others[index]
		var other: ResourceNodeEntity = _node(9310 + index, kind, 100, &"pine" if kind == &"tree" else &"")
		assert_false(other.apply_damage(999.0), "combat damage does not kill %s" % String(kind))
		assert_true(other.is_alive())


func test_struck_sheep_stops_wandering_and_deer_carcass_stays_put() -> void:
	var sheep: ResourceNodeEntity = _node(9401, &"sheep", 110)
	sheep.global_position = Vector3(4.0, 0.0, -2.0)
	sheep.set_home_position(sheep.global_position)
	var struck: Dictionary = sheep.apply_harvest_work(0.8)
	assert_eq(int(struck["strikes"]), 1)
	var context: Dictionary = _context()
	var pos_before: Vector3 = sheep.global_position
	# Alert lasts 0.9 s: the struck sheep holds position in the alert pose.
	for _step: int in range(3):
		sheep.advance_behavior(0.25, [], context)
		assert_eq(sheep.get_behavior_mode(), &"alert")
		assert_false(sheep.was_moving_this_tick(), "alert sheep holds position")
	assert_true(sheep.global_position.distance_to(pos_before) <= 0.001, "struck sheep stays put while alert")
	# Without a known threat it calms back to grazing instead of fleeing.
	sheep.advance_behavior(0.25, [], context)
	assert_eq(sheep.get_behavior_mode(), &"graze", "unthreatened sheep calms to graze")
	assert_true(sheep.global_position.distance_to(pos_before) <= 0.001, "calm sheep rests at first")
	for _step: int in range(8):
		sheep.apply_harvest_work(0.8)
	assert_true(sheep.is_carcass())
	var carcass_pos: Vector3 = sheep.global_position
	for _step: int in range(40):
		sheep.advance_behavior(0.25, [], context)
	assert_true(sheep.global_position.distance_to(carcass_pos) <= 0.001, "sheep carcass never wanders")
	var deer: ResourceNodeEntity = _node(9402, &"deer", 150)
	assert_true(deer.apply_damage(40.0))
	var deer_pos: Vector3 = deer.global_position
	var hunter: SkirmishUnitEntity = _gatherer()
	hunter.global_position = deer_pos + Vector3(1.0, 0.0, 0.0)
	for _step: int in range(20):
		deer.advance_behavior(0.1, [hunter], context)
	assert_true(deer.global_position.distance_to(deer_pos) <= 0.001, "deer carcass does not flee")


func test_tree_take_is_blocked_until_all_chop_hits_fell_it() -> void:
	var oak: ResourceNodeEntity = _node(9501, &"tree", 190, &"oak")
	assert_eq(oak.get_stage(), HarvestState.STAGE_STANDING)
	assert_eq(oak.get_stage_hits(), Vector2i(0, 8))
	assert_eq(oak.get_display_name(), "Oak Tree")
	assert_eq(oak.get_health(), 190.0, "tree health bar keeps legacy wood-yield meaning")
	assert_eq(oak.take(50), 0, "standing tree yields no wood")
	assert_eq(oak.get_remaining(), 190, "wood yield is unchanged while standing")
	var partial: Dictionary = oak.apply_harvest_work(0.75 * 7.0)
	assert_eq(int(partial["strikes"]), 7)
	assert_false(bool(partial["felled"]))
	assert_eq(oak.get_stage(), HarvestState.STAGE_STANDING)
	assert_true(oak.is_alive() and oak.is_selectable())
	assert_almost_eq(oak.get_harvest_progress(), 7.0 / 8.0, 0.001)
	assert_eq(oak.take(50), 0, "almost-felled tree still yields no wood")
	var last_hit: Dictionary = oak.apply_harvest_work(0.75)
	assert_eq(int(last_hit["strikes"]), 1)
	assert_true(bool(last_hit["felled"]), "8th hit fells the oak")
	assert_false(bool(last_hit["killed"]))
	assert_eq(oak.get_stage(), HarvestState.STAGE_FELLED)
	assert_true(oak.awaiting_felling())
	assert_false(oak.is_alive(), "felled tree awaits removal/log pile spawn")
	assert_false(oak.is_selectable())
	assert_eq(oak.get_yield_amount(), 190, "felling preserves the species wood yield for the log pile")
	assert_eq(oak.get_harvest_progress(), 1.0)
	var after_fell: Dictionary = oak.apply_harvest_work(2.0)
	assert_eq(int(after_fell["strikes"]), 0)
	assert_false(bool(after_fell["felled"]), "felled tree can only be felled once")
	var pile: ResourceNodeEntity = _node(9502, &"logs", 190, &"oak")
	assert_eq(pile.get_display_name(), "Log Pile")
	assert_eq(pile.get_resource_kind(), &"logs")
	assert_eq(pile.get_gathered_kind(), &"wood")
	assert_eq(pile.get_model_key(), &"resource.wood", "log pile reuses the wood pile model")
	assert_almost_eq(pile.get_selection_radius(), 1.4, 0.0001)
	assert_eq(pile.get_stage(), HarvestState.STAGE_INTACT)
	assert_false(pile.is_fellable())
	assert_eq(pile.take(500), 190, "log pile carries the full tree yield")


func test_berry_bush_is_picked_and_regrows_after_timer() -> void:
	var bush: ResourceNodeEntity = _node(9601, &"berry", 340)
	var context: Dictionary = _context()
	assert_true(bush.can_regrow())
	assert_eq(bush.take(500), 340, "picking removes the berries")
	assert_eq(bush.get_remaining(), 0)
	assert_false(bush.is_alive())
	assert_true(bush.begin_regrow(), "depleted berry bush starts regrowing instead of vanishing")
	assert_eq(bush.get_stage(), HarvestState.STAGE_REGROWING)
	assert_false(bush.can_regrow(), "a regrowing bush is not ripe")
	assert_false(bush.is_alive())
	assert_false(bush.is_selectable())
	assert_eq(bush.take(10), 0, "regrowing bush yields no berries")
	bush.advance_behavior(20.0, [], context)
	assert_eq(bush.get_stage(), HarvestState.STAGE_REGROWING)
	assert_almost_eq(bush.get_harvest_progress(), 20.0 / 45.0, 0.001)
	assert_false(bush.consume_regrow_event())
	bush.advance_behavior(25.0, [], context)
	assert_eq(bush.get_stage(), HarvestState.STAGE_INTACT, "bush regrows after 45 s")
	assert_eq(bush.get_remaining(), 340, "regrown bush is full again")
	assert_true(bush.is_alive() and bush.is_selectable())
	assert_true(bush.consume_regrow_event(), "regrow event reported once")
	assert_false(bush.consume_regrow_event())
	bush.advance_behavior(5.0, [], context)
	assert_eq(bush.get_remaining(), 340)
	assert_eq(bush.take(40), 40, "regrown bush can be picked again")
	var stack: ResourceNodeEntity = _node(9602, &"wood", 120)
	assert_eq(stack.take(500), 120)
	assert_false(stack.begin_regrow(), "non-berry nodes never regrow")
	assert_eq(stack.get_stage(), HarvestState.STAGE_INTACT)


func test_work_multiplier_retarget_and_fish_ore_rules() -> void:
	var worker: SkirmishUnitEntity = _gatherer(0.8)
	assert_almost_eq(worker.get_harvest_work_multiplier(&"sheep"), 1.0, 0.0001)
	assert_almost_eq(worker.get_harvest_work_multiplier(&"tree"), 1.0, 0.0001)
	var farmer: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.farmer")
	var lumberjack: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.lumberjack")
	assert_not_null(farmer)
	assert_not_null(lumberjack)
	if farmer != null and lumberjack != null:
		var farmer_unit: SkirmishUnitEntity = _gatherer(0.8)
		assert_true(farmer_unit.apply_specialization(farmer))
		assert_almost_eq(farmer_unit.get_harvest_work_multiplier(&"sheep"), 1.6, 0.0001, "farmer slaughters faster")
		assert_almost_eq(farmer_unit.get_harvest_work_multiplier(&"tree"), 1.6, 0.0001, "farmer chops faster")
		assert_almost_eq(farmer_unit.get_harvest_work_multiplier(&"stone"), 0.8, 0.0001, "farmer mines 20% slower (off-role drawback)")
		var lumberjack_unit: SkirmishUnitEntity = _gatherer(0.8)
		assert_true(lumberjack_unit.apply_specialization(lumberjack))
		assert_almost_eq(lumberjack_unit.get_harvest_work_multiplier(&"tree"), 1.8, 0.0001, "lumberjack chops fastest")
		assert_almost_eq(lumberjack_unit.get_harvest_work_multiplier(&"sheep"), 0.75, 0.0001, "lumberjack hunts 25% slower (off-role drawback)")
		var teched_unit: SkirmishUnitEntity = _gatherer(0.8)
		teched_unit.set_economy_multipliers(1.25, 1.0)
		assert_almost_eq(teched_unit.get_harvest_work_multiplier(&"tree"), 1.25, 0.0001, "tech gather bonus speeds chopping")
		teched_unit.set_economy_multipliers(0.0, 1.0)
		assert_almost_eq(teched_unit.get_harvest_work_multiplier(&"sheep"), 0.1, 0.0001, "work multiplier never stalls below 0.1")
	var unit: SkirmishUnitEntity = _gatherer(0.8)
	unit.order_gather(5)
	unit.retarget_gather_node(9)
	assert_eq(unit.get_worker_task(), &"gather")
	assert_eq(unit.get_task_target_id(), 9, "retarget keeps gather loop")
	unit.retarget_gather_node(0)
	assert_eq(unit.get_task_target_id(), 9, "zero id never clears a gather target")
	unit.order_stop()
	unit.retarget_gather_node(11)
	assert_eq(unit.get_task_target_id(), 0, "retarget is a no-op when idle")
	var fish: ResourceNodeEntity = _node(9701, &"fish", 400)
	assert_true(fish.is_naval_kind())
	assert_false(fish.requires_harvest_work(), "fish shoals are netted directly")
	assert_eq(fish.take(100), 100, "fishing depletes the shoal")
	assert_eq(fish.get_display_name(), "Fish Shoal")
	var iron: ResourceNodeEntity = _node(9702, &"iron", 300)
	assert_eq(iron.get_display_name(), "Iron Vein")
	assert_eq(iron.get_gathered_kind(), &"iron")
	assert_false(iron.requires_harvest_work())
	assert_eq(iron.take(300), 300, "mining strikes deplete iron veins")
	var stone: ResourceNodeEntity = _node(9703, &"stone", 500)
	assert_false(stone.requires_harvest_work())
	assert_eq(stone.take(500), 500, "mining depletes stone nodes")
	assert_false(stone.is_alive())
