extends "res://tests/framework/test_case.gd"
## Integration tests for food economy, varied food resource nodes, tree
## chopping into log piles and animal behaviors in SkirmishWorld.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestResourceVariety"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _force_advance_age(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 4:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		var result: Dictionary = age_service.start_advance(player_id, completed)
		assert_true(bool(result.get("ok", false)), "force age advance: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)


func _deposit(world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int, food: int) -> void:
	world.deposit_resource(player_id, &"wood", wood)
	world.deposit_resource(player_id, &"stone", stone)
	world.deposit_resource(player_id, &"gold", gold)
	world.deposit_resource(player_id, &"food", food)


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _find_open_position(
	world: SkirmishWorld,
	player_id: int,
	building_id: StringName,
	center: Vector3,
	step: float = 2.0
) -> Vector3:
	for ring: int in range(1, 16):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = step * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(player_id, building_id, candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _nearest_node(
	world: SkirmishWorld,
	kind: StringName,
	from: Vector3,
	predicate: Callable = Callable()
) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not node.is_alive() or node.get_resource_kind() != kind:
			continue
		if predicate.is_valid() and not bool(predicate.call(node)):
			continue
		var distance: float = _planar(node.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func test_food_inventory_signals_train_shortfall_and_drill_discount() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	var food_events: Array = []
	var resource_events: Array = []
	world.food_changed.connect(func(player_id: int, food: int) -> void:
		food_events.append([player_id, food]))
	world.resources_changed.connect(func(player_id: int, wood: int, stone: int, gold: int) -> void:
		resource_events.append([player_id, wood, stone, gold]))
	world.deposit_resource(PLAYER, &"food", 25)
	assert_eq(world.get_player_resources(PLAYER)["food"], 125)
	assert_eq(food_events, [[PLAYER, 125]], "deposit_resource emits food_changed")
	assert_eq(resource_events[resource_events.size() - 1], [PLAYER, 200, 100, 50], "resources_changed signature unchanged")
	_force_advance_age(world, PLAYER, 2)
	_deposit(world, PLAYER, 300, 100, 200, 0)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.tavern", camp.global_position)
	var tavern_pos: Vector3 = _find_open_position(world, PLAYER, &"building.tavern", camp.global_position)
	assert_true(is_finite(tavern_pos.x), "tavern position available")
	if not is_finite(tavern_pos.x):
		return
	var tavern: BuildingEntity = world._spawn_building(PLAYER, &"building.tavern", tavern_pos, true) as BuildingEntity
	assert_not_null(tavern, "tavern ready for food-cost training")
	if tavern == null:
		return
	var mercenary_def: UnitDefinition = world.get_unit_definition(&"unit.mercenary")
	assert_not_null(mercenary_def, "mercenary definition exists")
	if mercenary_def == null:
		return
	var mercenary_food: int = mercenary_def.food_cost
	var mercenary_wood: int = mercenary_def.wood_cost
	var mercenary_gold: int = mercenary_def.gold_cost
	assert_greater(float(mercenary_food), 4.0, "mercenary costs food for shortfall coverage")
	assert_eq(
		world.get_drill_cost(&"unit.mercenary"),
		{
			"wood": ceili(float(mercenary_wood) * 0.6),
			"stone": ceili(float(mercenary_def.stone_cost) * 0.6),
			"gold": ceili(float(mercenary_gold) * 0.6),
			"food": ceili(float(mercenary_food) * 0.6),
		},
		"drill cost is ceil(0.6 x authored cost) including food"
	)
	assert_false(world.get_drill_cost(&"unit.archer").has("food"), "zero-food drill cost omits food")
	var inventory: ResourceInventory = world._economies[PLAYER] as ResourceInventory
	assert_true(inventory.spend({"food": inventory.get_amount(&"food") - 3}), "test sets food low")
	assert_eq(world.get_player_resources(PLAYER)["food"], 3)
	var before_short: Dictionary = world.get_player_resources(PLAYER)
	var failed: Dictionary = world.request_train(PLAYER, tavern.entity_id, &"unit.mercenary")
	assert_eq(failed, {"ok": false, "reason": &"not_enough_resources"}, "food shortfall rejects train")
	assert_eq(world.get_player_resources(PLAYER), before_short, "failed train spends nothing")
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	assert_eq(
		world.can_drill_worker(PLAYER, worker.entity_id, tavern.entity_id, &"unit.mercenary"),
		{"ok": false, "reason": &"not_enough_resources"},
		"food shortfall rejects drill validation"
	)
	assert_eq(
		world.request_drill_worker(PLAYER, worker.entity_id, tavern.entity_id, &"unit.mercenary"),
		{"ok": false, "reason": &"not_enough_resources"}
	)
	assert_true(worker.is_alive(), "rejected drill keeps worker")
	world.deposit_resource(PLAYER, &"food", 97)
	var before_train: Dictionary = world.get_player_resources(PLAYER)
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == PLAYER:
			trained.append(unit))
	assert_eq(world.request_train(PLAYER, tavern.entity_id, &"unit.mercenary"), {"ok": true, "reason": &"ok"})
	var after_train: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(int(before_train["food"]) - int(after_train["food"]), mercenary_food, "mercenary deducts authored food")
	assert_eq(int(before_train["wood"]) - int(after_train["wood"]), mercenary_wood)
	assert_eq(int(before_train["gold"]) - int(after_train["gold"]), mercenary_gold)
	_simulate(world, 11.0)
	assert_true(trained.size() >= 1, "food-cost mercenary finishes training")
	# Drill spends the discounted food amount once and returns to queue.
	var before_drill: Dictionary = world.get_player_resources(PLAYER)
	var drill_worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	assert_eq(
		world.request_drill_worker(PLAYER, drill_worker.entity_id, tavern.entity_id, &"unit.mercenary"),
		{"ok": true, "reason": &"ok"}
	)
	var after_drill: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(int(before_drill["food"]) - int(after_drill["food"]), ceili(float(mercenary_food) * 0.6), "drill deducts discounted food once")
	assert_eq(int(before_drill["wood"]) - int(after_drill["wood"]), ceili(float(mercenary_wood) * 0.6))
	assert_eq(int(before_drill["gold"]) - int(after_drill["gold"]), ceili(float(mercenary_gold) * 0.6))
	assert_true(world.get_production_queue_entries(tavern.entity_id)[0]["is_drill"])
	_simulate(world, 8.0)
	assert_true(trained.size() >= 2, "drilled mercenary completes after discount duration")
	assert_eq(trained[trained.size() - 1].definition.unit_id, &"unit.mercenary")


func test_sheep_slaughter_and_berry_gather_deliver_food_to_town_center() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var feedback: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedback.append(message))
	var killed: Array = []
	world.animal_killed.connect(func(node_id: int, kind: StringName, _pos: Vector3, by_combat: bool) -> void:
		killed.append([node_id, kind, by_combat]))
	var sheep: ResourceNodeEntity = _nearest_node(world, &"sheep", camp.global_position)
	assert_not_null(sheep, "sheep node exists")
	if sheep == null:
		return
	assert_eq(sheep.get_display_name(), "Sheep")
	assert_eq(sheep.get_max_amount(), 110)
	assert_eq(sheep.get_stage(), &"alive")
	var food_before: int = int(world.get_player_resources(PLAYER)["food"])
	var sheep_amount: int = sheep.get_remaining()
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), sheep.entity_id), "worker ordered to sheep")
	assert_eq(worker.get_worker_task(), &"gather")
	var saw_food_cargo: bool = false
	var saw_camp_dropoff: bool = false
	var saw_carcass: bool = false
	var food_rose: bool = false
	for _step: int in range(1400):
		world.advance(0.1)
		if worker.get_carried_kind() == &"food" and worker.get_carried_amount() > 0:
			saw_food_cargo = true
		if worker.get_dropoff_id() == camp.entity_id:
			saw_camp_dropoff = true
		if sheep.get_stage() == &"carcass":
			saw_carcass = true
		if int(world.get_player_resources(PLAYER)["food"]) > food_before:
			food_rose = true
			break
	assert_true(saw_carcass, "sheep must be slaughtered into a carcass first")
	assert_true(saw_food_cargo, "worker carries food from the sheep carcass")
	assert_true(saw_camp_dropoff, "worker delivers food to the Town Center")
	assert_true(food_rose, "food total increases after sheep harvest")
	assert_false(killed.is_empty(), "animal_killed emitted once for sheep")
	if not killed.is_empty():
		assert_eq(killed[0][0], sheep.entity_id)
		assert_eq(killed[0][1], &"sheep")
		assert_false(bool(killed[0][2]), "worker slaughter is not combat kill")
		assert_eq(killed.size(), 1, "animal_killed fires once")
	assert_true(feedback.has("Sheep slaughtered."), "slaughter feedback emitted")
	assert_less_equal(worker.get_carried_amount(), 10, "worker carry capacity respected")
	assert_true(sheep.get_remaining() < sheep_amount, "sheep carcass depletes as food is taken")
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	# Berry bush gather loop.
	var berry: ResourceNodeEntity = _nearest_node(world, &"berry", camp.global_position)
	assert_not_null(berry, "berry bush exists")
	if berry == null:
		return
	assert_eq(berry.get_display_name(), "Berry Bush")
	assert_true(berry.get_max_amount() >= 320 and berry.get_max_amount() <= 380, "berry amount in contract range")
	var berry_before: int = berry.get_remaining()
	var food_mid: int = int(world.get_player_resources(PLAYER)["food"])
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), berry.entity_id), "worker ordered to berry bush")
	var saw_berry_food: bool = false
	var berry_food_rose: bool = false
	for _step: int in range(1400):
		world.advance(0.1)
		if worker.get_carried_kind() == &"food" and worker.get_carried_amount() > 0:
			saw_berry_food = true
		if int(world.get_player_resources(PLAYER)["food"]) > food_mid:
			berry_food_rose = true
			break
	assert_true(saw_berry_food, "worker carries food from berry bush")
	assert_true(berry_food_rose, "berry bush delivery increases food")
	assert_true(berry.get_remaining() < berry_before, "berry bush remaining decreases")
	# Depleting a ripe bush starts regrow instead of removing the entity.
	berry.take(berry.get_remaining() - 1)
	assert_eq(berry.get_remaining(), 1)
	var depleted: Array[int] = []
	var regrown: Array[int] = []
	world.berry_bush_depleted.connect(func(node_id: int, _pos: Vector3) -> void:
		depleted.append(node_id))
	world.berry_bush_regrown.connect(func(node_id: int, _pos: Vector3) -> void:
		regrown.append(node_id))
	var food_low: int = int(world.get_player_resources(PLAYER)["food"])
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), berry.entity_id))
	for _step: int in range(600):
		world.advance(0.1)
		if int(world.get_player_resources(PLAYER)["food"]) > food_low:
			break
	assert_true(depleted.has(berry.entity_id), "depleted berry emits berry_bush_depleted")
	assert_true(int(world.get_player_resources(PLAYER)["food"]) > food_low, "last berry portion still delivered")
	assert_true(world.get_resource_node_by_id(berry.entity_id) == berry, "berry bush entity persists while regrowing")
	assert_false(berry.is_alive(), "regrowing bush is not harvestable")
	assert_eq(berry.get_stage(), &"regrowing")
	_simulate(world, 46.0)
	assert_true(regrown.has(berry.entity_id), "berry bush regrows after timer")
	assert_true(berry.is_alive(), "regrown berry bush alive")
	assert_eq(berry.get_remaining(), berry.get_max_amount(), "regrown bush restores full yield")


func test_worker_chops_tree_fells_once_into_log_pile_and_delivers_wood() -> void:
	var world: SkirmishWorld = await _create_world()
	_deposit(world, PLAYER, 100, 0, 100, 0)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var workers: Array[SkirmishUnitEntity] = _workers(world, PLAYER)
	var tree: ResourceNodeEntity = _nearest_node(world, &"tree", camp.global_position)
	assert_not_null(tree, "choppable tree exists")
	if tree == null:
		return
	var species: StringName = tree.get_variant()
	assert_true(ResourceNodeEntity.TREE_SPECIES.has(species), "tree has valid species variant")
	assert_eq(tree.get_gathered_kind(), &"wood")
	assert_eq(tree.get_stage(), &"standing")
	var tree_id: int = tree.entity_id
	var tree_pos: Vector3 = tree.global_position
	var tree_yield: int = tree.get_remaining()
	var felled: Array = []
	var strikes: Array = []
	var removed: Array[int] = []
	world.tree_felled.connect(func(node_id: int, pos: Vector3, variant: StringName) -> void:
		felled.append([node_id, pos, variant]))
	world.harvest_strike.connect(func(node_id: int, kind: StringName, strike_kind: StringName, done: int, total: int, _pos: Vector3) -> void:
		strikes.append([node_id, kind, strike_kind, done, total]))
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed.append(entity_id))
	var wood_before: int = int(world.get_player_resources(PLAYER)["wood"])
	var chopper: SkirmishUnitEntity = workers[0]
	assert_true(world.request_gather(PLAYER, _ids([chopper.entity_id]), tree_id), "worker ordered to tree")
	var saw_wood_cargo: bool = false
	var delivered: bool = false
	for _step: int in range(1500):
		world.advance(0.1)
		if chopper.get_carried_kind() == &"wood" and chopper.get_carried_amount() > 0:
			saw_wood_cargo = true
		if not felled.is_empty() and not removed.has(tree_id):
			# allow entity_removed to fire same tick
			pass
		if int(world.get_player_resources(PLAYER)["wood"]) > wood_before:
			delivered = true
			break
	assert_eq(felled.size(), 1, "tree_felled fires exactly once")
	if not felled.is_empty():
		assert_eq(int(felled[0][0]), tree_id, "tree_felled node id")
		var event_pos: Vector3 = felled[0][1] as Vector3
		assert_less_equal(_planar(event_pos, tree_pos), 0.05, "tree_felled position matches tree xz")
		assert_eq(felled[0][2], species, "tree_felled reports species variant")
	assert_eq(world.get_last_felled_variant(), species, "world exposes last felled variant")
	assert_true(removed.has(tree_id), "felled tree emits entity_removed")
	assert_null(world.get_resource_node_by_id(tree_id), "felled tree removed from registry")
	assert_true(saw_wood_cargo, "worker carries wood after felling")
	assert_true(delivered, "worker delivers wood to Town Center")
	var log_pile: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.get_resource_kind() == &"logs" and _planar(node.global_position, tree_pos) <= 0.05:
			log_pile = node
			break
	assert_not_null(log_pile, "felled tree becomes a Log Pile at the same position")
	if log_pile != null:
		assert_eq(log_pile.get_max_amount(), tree_yield, "log pile carries tree yield")
		assert_true(log_pile.get_remaining() <= tree_yield, "log pile remaining reflects harvested wood")
		assert_eq(log_pile.get_gathered_kind(), &"wood")
	assert_true(strikes.size() >= 1, "chop strikes emitted")
	if not strikes.is_empty():
		assert_eq(strikes[0][0], tree_id)
		assert_eq(strikes[0][2], &"chop", "tree strike kind is chop")
	# Wood stack chop path never emits tree_felled; farmer boosts wood work.
	var second: SkirmishUnitEntity = workers[1]
	assert_eq(world.request_specialize_worker(PLAYER, second.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_almost_eq(second.get_harvest_work_multiplier(&"wood"), 1.6, 0.0001, "farmer chops wood 1.6x")
	var stack: ResourceNodeEntity = _nearest_node(world, &"wood", camp.global_position)
	assert_not_null(stack, "wood stack exists")
	if stack == null:
		return
	var wood_mid: int = int(world.get_player_resources(PLAYER)["wood"])
	assert_true(world.request_gather(PLAYER, _ids([second.entity_id]), stack.entity_id))
	for _step: int in range(1200):
		world.advance(0.1)
		if int(world.get_player_resources(PLAYER)["wood"]) > wood_mid:
			break
	assert_greater(float(int(world.get_player_resources(PLAYER)["wood"]) - wood_mid), 0.0, "wood stack delivery increases wood")
	assert_eq(felled.size(), 1, "wood stacks never emit tree_felled")
	assert_true(stack.get_remaining() < stack.get_max_amount(), "wood stack depletes")


func test_food_resource_spawn_variety_and_animal_world_behaviors() -> void:
	var world: SkirmishWorld = await _create_world()
	var counts: Dictionary = {}
	var nodes_by_kind: Dictionary = {}
	var bounds: Rect2 = world.get_bounds()
	for node: ResourceNodeEntity in world.get_resource_nodes():
		var kind: StringName = node.get_resource_kind()
		counts[kind] = int(counts.get(kind, 0)) + 1
		if not nodes_by_kind.has(kind):
			nodes_by_kind[kind] = []
		(nodes_by_kind[kind] as Array).append(node)
		assert_true(node.is_alive() and node.is_selectable(), "%s node alive/selectable" % String(kind))
		assert_true(bounds.grow(-0.5).has_point(Vector2(node.global_position.x, node.global_position.z)), "%s inside bounds" % String(kind))
		if kind == &"fish":
			assert_true(world.is_water_position(node.global_position.x, node.global_position.z, 0.0))
			assert_almost_eq(node.global_position.y, world.get_water_level(), 0.01)
		else:
			assert_false(world.is_water_position(node.global_position.x, node.global_position.z, 0.05), "%s dry" % String(kind))
	var definition: MapDefinition = world.get_map_definition()
	var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
	assert_eq(world.get_resource_nodes().size(), MapResourceLayout.expected_total(expected), "full biome/resource contract layout spawned")
	for expected_kind: StringName in expected.keys():
		assert_eq(int(counts.get(expected_kind, 0)), int(expected[expected_kind]), "world spawns expected %s count" % String(expected_kind))
	var expected_names: Dictionary = {
		&"berry": "Berry Bush", &"sheep": "Sheep", &"deer": "Deer",
		&"boar": "Wild Boar", &"fish": "Fish Shoal",
	}
	var expected_amounts: Dictionary = {
		&"sheep": 110, &"deer": 150, &"boar": 200, &"fish": 400,
	}
	for kind: StringName in expected_names.keys():
		var sample: ResourceNodeEntity = (nodes_by_kind[kind] as Array)[0] as ResourceNodeEntity
		assert_eq(sample.get_display_name(), String(expected_names[kind]))
		if expected_amounts.has(kind):
			assert_eq(sample.get_max_amount(), int(expected_amounts[kind]))
		else:
			assert_true(sample.get_max_amount() >= 320 and sample.get_max_amount() <= 380)
	# Deer flees when a unit comes within 3.5 m and stays dry/in bounds.
	var deer: ResourceNodeEntity = (nodes_by_kind[&"deer"] as Array)[0] as ResourceNodeEntity
	var workers: Array[SkirmishUnitEntity] = _workers(world, PLAYER)
	var scout: SkirmishUnitEntity = workers[0]
	var lake_center: Vector2 = world.get_map_definition().water_center
	var toward_lake := Vector3(lake_center.x - deer.global_position.x, 0.0, lake_center.y - deer.global_position.z).normalized()
	scout.global_position = deer.global_position + toward_lake * 2.0
	var deer_home: Vector3 = deer.get_home_position()
	var distance_before: float = _planar(scout.global_position, deer.global_position)
	world.advance(1.0)
	var distance_after: float = _planar(scout.global_position, deer.global_position)
	assert_greater(distance_after, distance_before + 0.5, "deer flees away from nearby unit")
	assert_false(
		world.is_water_position(deer.global_position.x, deer.global_position.z, 0.05),
		"fleeing deer stays dry"
	)
	assert_less_equal(_planar(deer.global_position, deer_home), ResourceNodeEntity.DEER_LEASH_RADIUS + 0.6)
	# Boar hits a nearby unit for 6 every 1.4 s, not from 5 m away.
	var boar: ResourceNodeEntity = (nodes_by_kind[&"boar"] as Array)[0] as ResourceNodeEntity
	scout.global_position = boar.global_position + Vector3(1.0, 0.0, 0.0)
	var health_before: float = scout.get_health()
	world.advance(1.5)
	assert_almost_eq(scout.get_health(), health_before - 6.0, 0.01, "boar hits nearby worker for 6")
	var health_after_hit: float = scout.get_health()
	scout.global_position = boar.global_position + Vector3(5.0, 0.0, 0.0)
	world.advance(3.0)
	assert_almost_eq(scout.get_health(), health_after_hit, 0.01, "boar does not hit from 5 m")
	# Hunting the boar with two workers still yields food at the Town Center.
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var hunter: SkirmishUnitEntity = workers[1]
	scout.global_position = boar.global_position + Vector3(1.0, 0.0, 1.0)
	hunter.global_position = boar.global_position + Vector3(-1.0, 0.0, 1.0)
	var food_before: int = int(world.get_player_resources(PLAYER)["food"])
	assert_true(world.request_gather(PLAYER, _ids([scout.entity_id, hunter.entity_id]), boar.entity_id))
	var saw_boar_food: bool = false
	var boar_delivered: bool = false
	for _step: int in range(1000):
		world.advance(0.1)
		for worker: SkirmishUnitEntity in [scout, hunter]:
			if worker.is_alive() and worker.get_carried_kind() == &"food" and worker.get_carried_amount() > 0:
				saw_boar_food = true
		if int(world.get_player_resources(PLAYER)["food"]) > food_before:
			boar_delivered = true
			break
	assert_eq(boar.get_stage(), &"carcass", "boar must be slain before butchering")
	assert_true(saw_boar_food, "workers carry food from boar")
	assert_true(boar_delivered, "boar food delivered to Town Center")
	assert_greater(float(int(world.get_player_resources(PLAYER)["food"]) - food_before), 0.0)
	assert_true(camp.is_alive())
