extends "res://tests/framework/test_case.gd"
## Unit tests for pure skirmish domain helpers: ResourceInventory and UnitState.


func test_resource_inventory_add_and_snapshot() -> void:
	var inventory := ResourceInventory.new(120, 40, 15)
	assert_eq(inventory.get_amount(&"wood"), 120)
	assert_eq(inventory.get_amount(&"stone"), 40)
	assert_eq(inventory.get_amount(&"gold"), 15)
	assert_eq(inventory.get_amount(&"food"), 0)
	assert_eq(inventory.get_snapshot(), {"wood": 120, "stone": 40, "gold": 15, "food": 0})
	var events: Array = []
	inventory.changed.connect(func(wood: int, stone: int, gold: int) -> void:
		events.append([wood, stone, gold]))
	assert_eq(inventory.add(&"wood", 30), 150)
	assert_eq(inventory.add(&"stone", 0), 40, "zero add leaves total unchanged")
	assert_eq(inventory.add(&"stone", -25), 40, "negative add is rejected")
	assert_eq(inventory.add(&"food", 10), 10, "food is a supported kind")
	assert_eq(inventory.get_amount(&"food"), 10)
	assert_eq(inventory.add(&"gems", 5), 0, "unknown kind is rejected")
	assert_eq(events.size(), 2)
	assert_eq(events[0], [150, 40, 15])
	assert_eq(events[1], [150, 40, 15], "food add keeps legacy changed(wood,stone,gold) signature")
	assert_eq(inventory.add(&"gold", 5), 20)


func test_resource_inventory_spend_is_atomic_and_validated() -> void:
	var inventory := ResourceInventory.new(100, 20, 10)
	assert_true(inventory.can_afford({"wood": 60, "stone": 20, "gold": 10}))
	assert_false(inventory.can_afford({"wood": 60, "stone": 21, "gold": 0}))
	assert_false(inventory.can_afford({"wood": -5}), "negative cost is malformed")
	assert_false(inventory.can_afford({"gems": 1}), "unknown kind is malformed")
	assert_false(inventory.can_afford({"food": 1}), "food is a valid kind but unaffordable here")
	assert_false(inventory.can_afford({"wood": 1.5}), "fractional cost is malformed")
	assert_false(inventory.spend({"wood": 101}), "overspend rejected")
	assert_false(inventory.spend({"wood": 50, "stone": 21}))
	assert_eq(inventory.get_snapshot(), {"wood": 100, "stone": 20, "gold": 10, "food": 0}, "failed spend mutates nothing")
	assert_false(inventory.spend({"wood": -10, "gold": 1}))
	assert_eq(inventory.get_amount(&"gold"), 10, "malformed spend mutates nothing")
	assert_true(inventory.spend({"wood": 60, "stone": 20, "gold": 10}))
	assert_eq(inventory.get_snapshot(), {"wood": 40, "stone": 0, "gold": 0, "food": 0})
	assert_true(inventory.spend({}), "empty cost is free and valid")


func test_resource_inventory_refund_guards() -> void:
	var inventory := ResourceInventory.new(50, 10, 0)
	assert_true(inventory.refund({"wood": 25, "gold": 15}))
	assert_eq(inventory.get_snapshot(), {"wood": 75, "stone": 10, "gold": 15, "food": 0})
	assert_false(inventory.refund({"wood": -10}), "negative refund rejected")
	assert_false(inventory.refund({"stone": 5, "gems": 1}), "unknown refund kind rejected atomically")
	assert_false(inventory.refund({"gold": 1.5}), "fractional refund rejected")
	assert_eq(inventory.get_snapshot(), {"wood": 75, "stone": 10, "gold": 15, "food": 0}, "failed refunds mutate nothing")
	var change_count: Array[int] = []
	inventory.changed.connect(func(_w: int, _s: int, _g: int) -> void:
		change_count.append(1))
	assert_true(inventory.refund({"wood": 5}))
	assert_eq(inventory.get_amount(&"wood"), 80)
	assert_eq(change_count.size(), 1, "refund emits one change")
	assert_true(inventory.refund({"wood": 0}))
	assert_eq(change_count.size(), 1, "zero refund emits nothing")


func test_resource_inventory_food_and_generic_costs() -> void:
	var inventory := ResourceInventory.new(200, 100, 50, 100)
	assert_eq(inventory.get_snapshot(), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	assert_eq(inventory.food, 100)
	inventory.food = 120
	assert_eq(inventory.get_amount(&"food"), 120)
	inventory.food = -5
	assert_eq(inventory.get_amount(&"food"), 0, "food property clamps negatives to zero")
	inventory.add(&"food", 100)
	assert_true(inventory.can_afford_cost({"wood": 50, "stone": 20, "gold": 10, "food": 30}))
	assert_true(inventory.can_afford_cost({"food": 100}), "missing kinds count as zero")
	assert_true(inventory.can_afford_cost({"wood": -5, "food": -3}), "negative entries sanitized to zero")
	assert_false(inventory.can_afford_cost({"gems": 1}), "unknown kind rejected")
	assert_false(inventory.can_afford_cost({"food": 101}))
	assert_true(inventory.spend_cost({"wood": 50, "stone": 20, "gold": 10, "food": 30}))
	assert_eq(inventory.get_snapshot(), {"wood": 150, "stone": 80, "gold": 40, "food": 70})
	assert_false(inventory.spend_cost({"food": 71}), "overspend rejected atomically")
	assert_eq(inventory.get_snapshot(), {"wood": 150, "stone": 80, "gold": 40, "food": 70})
	assert_true(inventory.spend_cost({"wood": -10, "food": 5}), "negative entries sanitized to zero")
	assert_eq(inventory.get_snapshot(), {"wood": 150, "stone": 80, "gold": 40, "food": 65})
	assert_true(inventory.refund_cost({"wood": 25, "food": 5}))
	assert_eq(inventory.get_snapshot(), {"wood": 175, "stone": 80, "gold": 40, "food": 70})
	assert_true(inventory.refund_cost({"food": -5}), "negative refund sanitized")
	assert_eq(inventory.get_amount(&"food"), 70)
	assert_false(inventory.refund_cost({"gems": 1}), "unknown refund kind rejected")
	var change_count: Array[int] = []
	inventory.changed.connect(func(_w: int, _s: int, _g: int) -> void:
		change_count.append(1))
	assert_true(inventory.spend_cost({"food": 10}))
	assert_eq(change_count.size(), 1, "food-only spend emits legacy changed once")
	assert_true(inventory.refund_cost({"food": 0}))
	assert_eq(change_count.size(), 1, "zero refund emits nothing")


func test_unit_state_damage_heal_and_signals() -> void:
	var state := UnitState.new(2, 100.0)
	assert_eq(state.owner_player_id, 2)
	assert_almost_eq(state.get_current_health(), 100.0)
	assert_almost_eq(state.get_max_health(), 100.0)
	assert_true(state.is_alive())
	var health_events: Array = []
	var deaths: Array = []
	state.health_changed.connect(func(current: float, maximum: float) -> void:
		health_events.append([current, maximum]))
	state.died.connect(func() -> void: deaths.append(true))
	state.apply_damage(0.0)
	state.apply_damage(-5.0)
	state.apply_damage(NAN)
	assert_eq(health_events.size(), 0, "invalid damage ignored")
	state.apply_damage(30.0)
	assert_almost_eq(state.get_current_health(), 70.0)
	assert_eq(health_events.size(), 1)
	assert_eq(health_events[0], [70.0, 100.0])
	state.heal(50.0)
	assert_almost_eq(state.get_current_health(), 100.0, 0.001, "heal clamps to max")
	assert_eq(health_events.size(), 2)
	state.heal(10.0)
	assert_eq(health_events.size(), 2, "heal at full health emits nothing")
	state.apply_damage(500.0)
	assert_false(state.is_alive())
	assert_almost_eq(state.get_current_health(), 0.0)
	assert_eq(deaths.size(), 1)
	state.apply_damage(10.0)
	state.heal(25.0)
	assert_almost_eq(state.get_current_health(), 0.0, 0.001, "dead state cannot be healed")
	assert_eq(deaths.size(), 1, "death emits once")
	assert_eq(health_events.size(), 3)
