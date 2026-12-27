extends "res://tests/framework/test_case.gd"
## Unit tests for food inventory plumbing, resource node kinds and animal behaviors.

const ALL_KINDS: Array[StringName] = [
	&"tree", &"wood", &"stone", &"gold", &"berry", &"sheep", &"deer", &"boar", &"fish",
]
const DRY_BOUNDS: Rect2 = Rect2(-100.0, -100.0, 200.0, 200.0)


func _context() -> Dictionary:
	return {"bounds": DRY_BOUNDS, "is_dry": func(_x: float, _z: float) -> bool: return true}


func _fake_unit(health: float = 100.0) -> SkirmishUnitEntity:
	var definition := UnitDefinition.new()
	definition.unit_id = &"unit.test_dummy"
	definition.display_name = "Dummy"
	definition.role = &"infantry"
	definition.model_key = &"unit.militia"
	definition.max_health = health
	definition.attack_damage = 5.0
	definition.move_speed = 4.0
	assert_true(definition.validate().is_empty())
	var unit := SkirmishUnitEntity.new()
	unit.setup(9001, definition, 1)
	add_root_node(unit)
	return unit


func test_food_inventory_add_spend_afford_and_refund() -> void:
	var inventory := ResourceInventory.new(100, 50, 20, 100)
	assert_eq(inventory.get_snapshot(), {"wood": 100, "stone": 50, "gold": 20, "food": 100})
	assert_eq(inventory.get_amount(&"food"), 100)
	assert_eq(inventory.add(&"food", 25), 125)
	assert_true(inventory.can_afford({"food": 125}))
	assert_true(inventory.can_afford_cost({"wood": 10, "food": 100}))
	assert_false(inventory.can_afford({"food": 126}), "food shortfall is rejected")
	assert_true(inventory.spend({"wood": 20, "food": 50}))
	assert_eq(inventory.get_amount(&"wood"), 80)
	assert_eq(inventory.get_amount(&"food"), 75)
	assert_false(inventory.spend({"food": 999}), "failed spend changes nothing")
	assert_eq(inventory.get_amount(&"food"), 75)
	assert_false(inventory.spend({"gems": 5}), "unknown kind rejected")
	assert_true(inventory.refund({"wood": 20, "food": 50}))
	assert_eq(inventory.get_amount(&"wood"), 100)
	assert_eq(inventory.get_amount(&"food"), 125)
	var events: Array = []
	inventory.changed.connect(func(wood: int, stone: int, gold: int) -> void:
		events.append([wood, stone, gold]))
	inventory.add(&"food", 5)
	assert_eq(events.size(), 1, "food change still notifies legacy changed signal")
	assert_eq(events[0], [100, 50, 20], "legacy changed args stay wood/stone/gold")
	assert_eq(inventory.get_amount(&"food"), 130)


func test_farmer_bonus_applies_to_wood_tree_and_all_food_kinds() -> void:
	var farmer: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(&"worker.farmer")
	assert_not_null(farmer)
	if farmer == null:
		return
	assert_almost_eq(farmer.gather_rate_multiplier, 1.6, 0.0001)
	for kind: StringName in [&"wood", &"tree", &"berry", &"sheep", &"deer", &"boar"]:
		assert_true(farmer.bonus_resources.has(kind), "farmer bonus covers %s" % String(kind))
	assert_eq(farmer.get_bonus_summary(), "+60% wood", "legacy compact summary preserved")
	var definition := UnitDefinition.new()
	definition.unit_id = &"unit.test_gatherer"
	definition.display_name = "Gatherer"
	definition.role = &"worker"
	definition.model_key = &"unit.worker"
	definition.max_health = 50.0
	definition.gather_rate = 10.0
	definition.build_power = 1.0
	definition.carry_capacity = 10
	assert_true(definition.validate().is_empty())
	var worker := SkirmishUnitEntity.new()
	worker.setup(9100, definition, 1)
	add_root_node(worker)
	assert_almost_eq(worker.get_effective_gather_rate(&"berry"), 10.0, 0.001, "generic rate before spec")
	assert_true(worker.apply_specialization(farmer))
	for kind: StringName in [&"wood", &"tree", &"berry", &"sheep", &"deer", &"boar"]:
		assert_almost_eq(worker.get_effective_gather_rate(kind), 16.0, 0.001, "farmer x1.6 on %s" % String(kind))
	# Off-role drawback: Farmer gathers and builds 20%/25% slower outside her trade.
	for kind: StringName in [&"stone", &"gold", &"fish"]:
		assert_almost_eq(worker.get_effective_gather_rate(kind), 8.0, 0.001, "farmer off-role penalty on %s" % String(kind))
	assert_almost_eq(worker.get_effective_build_power(), 0.75, 0.001, "farmer builds 25% slower")


func test_resource_node_kinds_display_model_keys_and_radii() -> void:
	var expected_names: Dictionary = {
		&"wood": "Wood Stack", &"tree": "Tree", &"stone": "Stone", &"gold": "Gold",
		&"berry": "Berry Bush", &"sheep": "Sheep", &"deer": "Deer", &"boar": "Wild Boar",
		&"fish": "Fish Shoal",
	}
	var expected_keys: Dictionary = {
		&"wood": &"resource.wood", &"tree": &"resource.tree_pine", &"stone": &"resource.stone",
		&"gold": &"resource.gold", &"berry": &"resource.berry", &"sheep": &"resource.sheep",
		&"deer": &"resource.deer", &"boar": &"resource.boar", &"fish": &"resource.fish",
	}
	for kind: StringName in ALL_KINDS:
		var node := ResourceNodeEntity.new()
		var variant: StringName = &"pine" if kind == &"tree" else &""
		node.setup(7000 + ALL_KINDS.find(kind), kind, 200, variant)
		add_root_node(node)
		assert_eq(node.get_resource_kind(), kind)
		var expected_name: String = "Pine Tree" if kind == &"tree" else String(expected_names[kind])
		assert_eq(node.get_display_name(), expected_name, "display %s" % String(kind))
		assert_eq(node.get_model_key(), expected_keys[kind], "model key %s" % String(kind))
		assert_eq(node.get_gathered_kind(), &"wood" if kind == &"tree" else kind, "gathered %s" % String(kind))
		assert_eq(node.is_fellable(), kind == &"tree")
		assert_eq(node.is_domestic(), kind == &"sheep")
		assert_eq(node.is_wild(), kind == &"deer" or kind == &"boar")
		assert_eq(node.is_naval_kind(), kind == &"fish")
		assert_true(node.is_alive() and node.is_selectable())
		if kind != &"tree":
			var minimum_radius: float = 0.8 if kind == &"sheep" else 1.0
			assert_greater(node.get_selection_radius(), minimum_radius - 0.001, "radius %s" % String(kind))
	assert_eq(ResourceNodeEntity.SHEEP_WANDER_RADIUS, SheepBehavior.WANDER_RADIUS)
	assert_eq(ResourceNodeEntity.SHEEP_WANDER_SPEED, SheepBehavior.WALK_SPEED)
	assert_true(ResourceNodeEntity.SHEEP_WANDER_RADIUS >= 3.0 and ResourceNodeEntity.SHEEP_WANDER_RADIUS <= 4.5)
	assert_true(ResourceNodeEntity.SHEEP_WANDER_SPEED >= 0.9 and ResourceNodeEntity.SHEEP_WANDER_SPEED <= 1.2)
	assert_eq(ResourceNodeEntity.DEER_FLEE_TRIGGER_RANGE, 3.5)
	assert_eq(ResourceNodeEntity.DEER_FLEE_STOP_RANGE, 5.0)
	assert_eq(ResourceNodeEntity.BOAR_ATTACK_RANGE, 1.8)
	assert_eq(ResourceNodeEntity.BOAR_DAMAGE, 6.0)
	var town_center: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.town_center")
	var campfire: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.campfire")
	var camp_resource: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.resource_camp")
	var market: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.market")
	var dock: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.dock")
	for building: BuildingDefinition in [town_center, market, dock]:
		assert_not_null(building)
		if building != null:
			assert_true(building.accepts_dropoff(&"food"), "%s accepts food" % String(building.building_id))
	assert_not_null(campfire)
	if campfire != null:
		assert_false(campfire.accepts_dropoff(&"food"), "campfire outpost is not a food dropoff")
	# Resource Camp is the raw-material depot only; food goes to Town Center/Dock/Market.
	assert_not_null(camp_resource)
	if camp_resource != null:
		assert_false(camp_resource.accepts_dropoff(&"food"), "resource camp does not accept food")
		assert_true(camp_resource.accepts_dropoff(&"wood") and camp_resource.accepts_dropoff(&"stone") and camp_resource.accepts_dropoff(&"gold"))
	assert_false(SkirmishContentRegistry.get_building_definition(&"building.barracks").accepts_dropoff(&"food"))


func test_sheep_wanders_within_leash_and_stays_on_ground() -> void:
	var sheep := ResourceNodeEntity.new()
	sheep.global_position = Vector3(4.0, 0.0, -2.0)
	sheep.setup_with_home(7101, &"sheep", 110, Vector3(4.0, 0.0, -2.0))
	add_root_node(sheep)
	var context: Dictionary = _context()
	var moved: float = 0.0
	var maximum_from_home: float = 0.0
	var walk_ticks: int = 0
	var graze_ticks: int = 0
	for _step: int in range(200):
		var before: Vector3 = sheep.global_position
		sheep.advance_behavior(0.25, [], context)
		if sheep.get_behavior_mode() == &"walk":
			walk_ticks += 1
		elif sheep.get_behavior_mode() == &"graze":
			graze_ticks += 1
		moved = maxf(moved, Vector2(sheep.global_position.x - before.x, sheep.global_position.z - before.z).length())
		maximum_from_home = maxf(
			maximum_from_home,
			Vector2(sheep.global_position.x - 4.0, sheep.global_position.z + 2.0).length()
		)
	assert_greater(moved, 0.001, "sheep wanders over time")
	assert_greater(float(walk_ticks), 5.0, "sheep has visible walking bouts")
	assert_greater(float(graze_ticks), 20.0, "sheep alternates with grazing rest bouts")
	var leash: float = SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN
	assert_less_equal(maximum_from_home, leash + 0.001, "sheep stays inside its wander leash")
	assert_almost_eq(sheep.global_position.y, 0.0, 0.0001)
	assert_eq(sheep.get_remaining(), 110, "wandering does not consume the node")


func test_deer_flees_from_nearby_unit_and_stops_when_clear() -> void:
	var deer := ResourceNodeEntity.new()
	deer.setup_with_home(7201, &"deer", 150, Vector3(0.0, 0.0, 0.0))
	add_root_node(deer)
	var unit: SkirmishUnitEntity = _fake_unit()
	unit.global_position = Vector3(2.0, 0.0, 0.0)
	var context: Dictionary = _context()
	var start_distance: float = Vector2(2.0, 0.0).length()
	for _step: int in range(20):
		deer.advance_behavior(0.05, [unit], context)
	var after_distance: float = Vector2(
		unit.global_position.x - deer.global_position.x, unit.global_position.z - deer.global_position.z
	).length()
	assert_greater(after_distance, start_distance + 1.0, "deer moves away >= 1 m within 1 s")
	var flee_position: Vector3 = deer.global_position
	unit.global_position = Vector3(40.0, 0.0, 40.0)
	for _step: int in range(40):
		deer.advance_behavior(0.05, [unit], context)
	assert_less_equal(
		Vector2(deer.global_position.x - flee_position.x, deer.global_position.z - flee_position.z).length(),
		0.4, "deer stops fleeing once unit is beyond 5 m"
	)
	unit.global_position = Vector3(deer.global_position.x + 1.0, 0.0, deer.global_position.z)
	for _step: int in range(200):
		deer.advance_behavior(0.05, [unit], context)
	assert_less_equal(
		Vector2(deer.global_position.x, deer.global_position.z).length(),
		ResourceNodeEntity.DEER_LEASH_RADIUS + 0.6, "deer stays near its leash radius"
	)


func test_boar_attacks_units_within_range_only() -> void:
	var boar := ResourceNodeEntity.new()
	boar.setup_with_home(7301, &"boar", 200, Vector3(-3.0, 0.0, 5.0))
	boar.global_position = Vector3(-3.0, 0.0, 5.0)
	add_root_node(boar)
	var worker: SkirmishUnitEntity = _fake_unit(20.0)
	worker.global_position = Vector3(-2.0, 0.0, 5.0)
	var start_health: float = worker.get_health()
	assert_eq(boar.advance_behavior(1.0, [worker]), 0, "no damage before 1.4 s interval")
	assert_eq(worker.get_health(), start_health)
	assert_eq(boar.advance_behavior(0.5, [worker]), 6, "boar hits for 6 within 1.8 m after 1.4 s")
	assert_almost_eq(worker.get_health(), start_health - 6.0, 0.001)
	var far_unit: SkirmishUnitEntity = _fake_unit(100.0)
	far_unit.global_position = boar.global_position + Vector3(5.0, 0.0, 0.0)
	var far_health: float = far_unit.get_health()
	assert_eq(boar.advance_behavior(3.0, [far_unit]), 0, "units 5 m away are not attacked")
	assert_almost_eq(far_unit.get_health(), far_health, 0.001)
	for _attack: int in range(3):
		boar.advance_behavior(1.4, [worker])
	assert_false(worker.is_alive(), "repeated boar hits kill a low-health worker")
	assert_eq(boar.get_remaining(), 200, "combat does not deplete the boar node")
