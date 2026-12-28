extends "res://tests/framework/test_case.gd"
## Tests for the extended six-kind ResourceInventory and the additive six-layer
## economy hooks on SkirmishWorld (extended resources, signals, layers).

const PLAYER: int = 1
const ENEMY: int = 2


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "EconomyLayersTestWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _first_worker(world: SkirmishWorld, player_id: int) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			return unit
	return null


func test_inventory_supports_six_resource_kinds_with_legacy_shapes() -> void:
	assert_eq(ResourceInventory.WOOD, &"wood")
	assert_eq(ResourceInventory.STONE, &"stone")
	assert_eq(ResourceInventory.GOLD, &"gold")
	assert_eq(ResourceInventory.FOOD, &"food")
	assert_eq(ResourceInventory.IRON, &"iron")
	assert_eq(ResourceInventory.MANA, &"mana")
	assert_eq(ResourceInventory.KINDS, [&"wood", &"stone", &"gold", &"food", &"iron", &"mana"] as Array[StringName])

	var inventory := ResourceInventory.new(200, 100, 50, 100, 25, 10)
	assert_eq(inventory.get_amount(&"iron"), 25)
	assert_eq(inventory.get_amount(&"mana"), 10)
	assert_eq(inventory.iron, 25)
	assert_eq(inventory.mana, 10)
	assert_eq(inventory.get_snapshot(), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	assert_eq(inventory.get_extended_snapshot(), {
		"wood": 200, "stone": 100, "gold": 50, "food": 100, "iron": 25, "mana": 10,
	})

	# Legacy constructor arity still works; iron/mana default to zero.
	var legacy := ResourceInventory.new(120, 40, 15, 5)
	assert_eq(legacy.get_snapshot(), {"wood": 120, "stone": 40, "gold": 15, "food": 5})
	assert_eq(legacy.iron, 0)
	assert_eq(legacy.mana, 0)
	var clamped := ResourceInventory.new(-5, -1, -2, -3, -4, -5)
	assert_eq(clamped.get_extended_snapshot(), {
		"wood": 0, "stone": 0, "gold": 0, "food": 0, "iron": 0, "mana": 0,
	})

	# Legacy 3-argument changed signal still fires for extended kinds.
	var events: Array = []
	inventory.changed.connect(func(wood: int, stone: int, gold: int) -> void:
		events.append([wood, stone, gold]))
	assert_eq(inventory.add(&"iron", 30), 55)
	assert_eq(events.size(), 1)
	assert_eq(events[0], [200, 100, 50])
	assert_eq(inventory.add(&"mana", 5), 15)
	assert_eq(events.size(), 2)
	inventory.iron = -10
	assert_eq(inventory.iron, 0, "negative setter clamps to zero")
	inventory.mana = 7
	assert_eq(inventory.mana, 7)
	assert_eq(inventory.add(&"gems", 5), 0, "unknown kind rejected")
	assert_eq(inventory.get_amount(&"food"), 100)

	var strict := ResourceInventory.new(50, 40, 30, 20, 10, 5)
	assert_true(strict.can_afford({"wood": 50, "iron": 10, "mana": 5}))
	assert_false(strict.can_afford({"iron": 11}))
	assert_false(strict.can_afford({"gems": 1}))
	assert_false(strict.can_afford({"iron": -1}))
	assert_false(strict.can_afford({"iron": 1.5}))
	assert_true(strict.spend({"wood": 10, "iron": 4, "mana": 5}))
	assert_eq(strict.get_extended_snapshot(), {
		"wood": 40, "stone": 40, "gold": 30, "food": 20, "iron": 6, "mana": 0,
	})
	assert_false(strict.spend({"iron": 7}), "failed spend mutates nothing")
	assert_eq(strict.get_amount(&"iron"), 6)
	assert_true(strict.refund({"iron": 2, "mana": 1}))
	assert_eq(strict.get_amount(&"iron"), 8)
	assert_eq(strict.get_amount(&"mana"), 1)

	# Generic sanitized cost helpers cover iron/mana and clamp negatives.
	assert_true(strict.can_afford_cost({"iron": 8, "mana": 1, "gems": 0}) == false)
	assert_true(strict.can_afford_cost({"iron": 8, "mana": 1}))
	assert_true(strict.spend_cost({"iron": 2, "mana": -4}))
	assert_eq(strict.get_amount(&"iron"), 6)
	assert_eq(strict.get_amount(&"mana"), 1)
	assert_true(strict.refund_cost({"iron": 2}))
	assert_eq(strict.get_amount(&"iron"), 8)


func test_world_extended_resources_signals_and_layers() -> void:
	var world: SkirmishWorld = await _create_world()
	var iron_events: Array = []
	var mana_events: Array = []
	world.iron_changed.connect(func(player_id: int, iron: int) -> void:
		iron_events.append([player_id, iron]))
	world.mana_changed.connect(func(player_id: int, mana: int) -> void:
		mana_events.append([player_id, mana]))

	# Legacy 4-key wallet contract stays byte-for-byte intact.
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	assert_eq(world.get_player_resources(ENEMY), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	assert_eq(world.get_player_extended_resources(PLAYER), {
		"wood": 200, "stone": 100, "gold": 50, "food": 100, "iron": 0, "mana": 0,
	})
	assert_eq(world.get_player_iron(PLAYER), 0)
	assert_eq(world.get_player_mana(PLAYER), 0)
	assert_eq(world.get_player_resources(999), {"wood": 0, "stone": 0, "gold": 0, "food": 0})
	assert_eq(world.get_player_extended_resources(999).size(), 6)
	assert_eq(world.get_player_iron(999), 0)

	# Deposits emit extended signals and leave the legacy 4-key dict shape.
	world.deposit_resource(PLAYER, &"iron", 30)
	assert_eq(world.get_player_iron(PLAYER), 30)
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	world.deposit_resource(PLAYER, &"iron", 5)
	world.deposit_resource(PLAYER, &"mana", 12)
	assert_eq(world.get_player_mana(PLAYER), 12)
	assert_eq(world.get_player_iron(PLAYER), 35)
	assert_eq(iron_events, [[PLAYER, 30], [PLAYER, 35]])
	assert_eq(mana_events, [[PLAYER, 12]])
	assert_eq(world.get_player_extended_resources(PLAYER), {
		"wood": 200, "stone": 100, "gold": 50, "food": 100, "iron": 35, "mana": 12,
	})
	# Enemy wallet is independent.
	assert_eq(world.get_player_iron(ENEMY), 0)
	assert_eq(iron_events.size(), 2)

	var layers: Dictionary = world.get_economy_layers(PLAYER)
	assert_eq(layers.keys().size(), 3)
	assert_true(layers.has("resources"))
	assert_true(layers.has("population"))
	assert_true(layers.has("income"))
	assert_eq(layers["resources"], world.get_player_extended_resources(PLAYER))
	var population: Dictionary = world.get_population(PLAYER)
	assert_eq(layers["population"], {"used": int(population["used"]), "cap": int(population["cap"])})
	assert_greater(float(int(population["used"])), 0.0)
	var income: Dictionary = layers["income"] as Dictionary
	assert_eq(income.keys().size(), 3)
	assert_almost_eq(float(income["gold_per_second"]), 0.0)
	assert_almost_eq(float(income["food_per_second"]), 0.0)
	assert_almost_eq(float(income["trade_gold_per_second"]), 0.0, 0.0001, "no trade ships, no trade income")
	# Unknown player still returns a safe default layer snapshot.
	var unknown_layers: Dictionary = world.get_economy_layers(999)
	assert_eq((unknown_layers["resources"] as Dictionary).size(), 6)
	assert_eq(unknown_layers["population"], {"used": 0, "cap": 0})
	assert_almost_eq(float((unknown_layers["income"] as Dictionary)["gold_per_second"]), 0.0)


func test_world_income_layer_applies_trader_specialization_hook() -> void:
	var world: SkirmishWorld = await _create_world()
	# Spawn a completed Market (0.25 authored passive gold/s) through the world's
	# own building factory. Without a living Trader or Merchant Cog the trade
	# network condition is false, so the Market pays 0 gold/s.
	var market: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.market", Vector3(1.0, 0.0, 1.0), true
	) as BuildingEntity
	assert_not_null(market)
	if market == null:
		return
	assert_true(market.is_constructed())
	assert_almost_eq(world.get_building_income_gold_per_second(&"building.market"), 0.25)
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001, "Market inactive without trade network")
	var market_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		world.get_passive_income_breakdown(PLAYER).get("rows", []) as Array,
		PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.market", PassiveIncomeRules.RESOURCE_GOLD
	)
	assert_eq(market_row.get("reason"), PassiveIncomeRules.REASON_NO_TRADE_NETWORK)
	var layers: Dictionary = world.get_economy_layers(PLAYER)
	assert_almost_eq(float((layers["income"] as Dictionary)["gold_per_second"]), 0.0, 0.0001)

	# Specialize an owned Worker as a Trader: activates the trade network and
	# applies the +10% passive gold income hook (0.25 * 1.1 = 0.275).
	var worker: SkirmishUnitEntity = _first_worker(world, PLAYER)
	assert_not_null(worker)
	if worker == null:
		return
	var result: Dictionary = world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.trader")
	assert_eq(result, {"ok": true, "reason": &"ok"})
	assert_eq(worker.get_specialization(), &"worker.trader")
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.25 * 1.1, 0.0001)
	var upgraded_layers: Dictionary = world.get_economy_layers(PLAYER)
	assert_almost_eq(float((upgraded_layers["income"] as Dictionary)["gold_per_second"]), 0.275, 0.0001)
	# The enemy has no market and keeps zero income.
	assert_almost_eq(world.get_player_gold_income_per_second(ENEMY), 0.0)

	# Tick income banks whole gold through the inventory and emits resources_changed.
	var gold_before: int = int(world.get_player_resources(PLAYER)["gold"])
	world.advance(10.0)
	var gold_after: int = int(world.get_player_resources(PLAYER)["gold"])
	assert_greater(float(gold_after - gold_before), 0.0)


func test_tech_bonus_income_hooks_are_sanitized() -> void:
	assert_almost_eq(SkirmishTechBonuses.apply_gold_income_multiplier(2.0, 1.1), 2.2)
	assert_almost_eq(SkirmishTechBonuses.apply_gold_income_multiplier(2.0, 0.0), 2.0)
	assert_almost_eq(SkirmishTechBonuses.apply_gold_income_multiplier(-1.0, 1.1), 0.0)
	assert_almost_eq(SkirmishTechBonuses.apply_trade_bonus_multiplier(100.0, 1.15), 115.0)
	assert_almost_eq(SkirmishTechBonuses.apply_trade_bonus_multiplier(100.0, NAN), 100.0)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(20.0, 1.25), 16.0)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(20.0, 0.0), 20.0)
	assert_almost_eq(SkirmishTechBonuses.apply_research_speed_multiplier(0.0, 1.25), 0.0)
