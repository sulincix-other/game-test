extends "res://tests/framework/test_case.gd"
## Ship expansion contract tests: 5 new shared ships, naval trade income,
## trainer/age gating, AI merchant cogs, models/gallery and validation.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const EXPANSION_IDS: Array[StringName] = [
	&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley",
	&"unit.turtle_ship", &"unit.bombard_galleon",
]
## [unit_id, name, hp, speed, dmg, range, interval, wood, stone, gold, food, train, pop, dmg_type, armor, vs_naval, trade]
const TABLE: Array = [
	[&"unit.scout_skiff", "Scout Skiff", 130.0, 7.4, 9.0, 5.5, 1.0, 40, 0, 15, 0, 11.0, 1, &"pierce", &"light", 1.0, 0.0],
	[&"unit.merchant_cog", "Merchant Cog", 180.0, 4.8, 6.0, 4.5, 1.4, 50, 0, 20, 0, 16.0, 2, &"blunt", &"light", 1.0, 0.35],
	[&"unit.ballista_galley", "Ballista Galley", 230.0, 4.5, 30.0, 10.5, 2.0, 85, 0, 45, 0, 26.0, 3, &"pierce", &"medium", 1.0, 0.0],
	[&"unit.turtle_ship", "Turtle Ship", 460.0, 4.2, 24.0, 2.2, 1.4, 100, 0, 60, 0, 28.0, 3, &"blunt", &"heavy", 1.35, 0.0],
	[&"unit.bombard_galleon", "Bombard Galleon", 420.0, 4.3, 44.0, 9.5, 2.4, 120, 0, 80, 0, 32.0, 4, &"siege", &"heavy", 1.0, 0.0],
]
const DOCK_TRAINS: Array[StringName] = [
	&"unit.fishing_boat", &"unit.transport_ship", &"unit.war_galley", &"unit.scout_skiff", &"unit.merchant_cog",
	&"unit.ram_ship", &"unit.fire_ship", &"unit.ballista_galley", &"unit.turtle_ship",
	&"unit.flagship",
]
const SHIPYARD_TRAINS: Array[StringName] = [
	&"unit.fishing_boat", &"unit.transport_ship", &"unit.war_galley", &"unit.scout_skiff", &"unit.merchant_cog",
	&"unit.ram_ship", &"unit.fire_ship", &"unit.ballista_galley", &"unit.turtle_ship",
	&"unit.flagship", &"unit.bombard_galleon",
]


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "ShipExpansionTestWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _water_point(world: SkirmishWorld) -> Vector3:
	var center: Vector2 = world.get_map_definition().water_center
	return Vector3(center.x, 0.0, center.y)


func _spawn_ship(world: SkirmishWorld, player_id: int, unit_id: StringName) -> SkirmishUnitEntity:
	var ship: SkirmishUnitEntity = world._spawn_unit(player_id, unit_id, _water_point(world)) as SkirmishUnitEntity
	assert_not_null(ship, "%s spawned" % String(unit_id))
	return ship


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
		assert_true(bool(result.get("ok", false)), "age advance: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		var remaining: float = next_age.advance_time_seconds + 0.2
		while remaining > 0.0 and not world.is_match_over():
			var slice: float = minf(0.1, remaining)
			world.advance(slice)
			remaining -= slice


func _count_of(world: SkirmishWorld, player_id: int, unit_id: StringName) -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.definition != null and unit.definition.unit_id == unit_id:
			count += 1
	return count


func test_new_ship_definitions_match_contract_table() -> void:
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	for row: Array in TABLE:
		var unit_id: StringName = row[0] as StringName
		var definition: UnitDefinition = units.get(unit_id) as UnitDefinition
		assert_not_null(definition, "%s registered" % String(unit_id))
		if definition == null:
			continue
		assert_eq(definition.validate(), PackedStringArray(), "%s validates: %s" % [String(unit_id), str(definition.validate())])
		assert_eq(definition.unit_id, unit_id)
		assert_eq(definition.display_name, String(row[1]))
		assert_eq(definition.role, &"naval")
		assert_eq(definition.model_key, unit_id)
		assert_true(definition.is_naval(), "%s is naval" % String(unit_id))
		assert_eq(definition.movement_domain, &"naval")
		assert_almost_eq(definition.max_health, float(row[2]))
		assert_almost_eq(definition.move_speed, float(row[3]))
		assert_almost_eq(definition.attack_damage, float(row[4]))
		assert_almost_eq(definition.attack_range, float(row[5]))
		assert_almost_eq(definition.attack_interval, float(row[6]))
		assert_eq(definition.wood_cost, int(row[7]))
		assert_eq(definition.stone_cost, int(row[8]))
		assert_eq(definition.gold_cost, int(row[9]))
		assert_eq(definition.food_cost, int(row[10]))
		assert_almost_eq(definition.train_time_seconds, float(row[11]))
		assert_eq(definition.population_cost, int(row[12]))
		assert_eq(definition.damage_type, row[13] as StringName)
		assert_eq(definition.armor_type, row[14] as StringName)
		assert_almost_eq(definition.damage_multiplier_vs_naval, float(row[15]), 0.0001)
		assert_almost_eq(definition.trade_gold_per_second, float(row[16]), 0.0001)
		assert_almost_eq(definition.gather_rate, 0.0)
		assert_eq(definition.carry_capacity, 0)
		assert_almost_eq(definition.build_power, 0.0)
		assert_eq(definition.iron_cost, 0)
		assert_eq(definition.mana_cost, 0)
		assert_eq(definition.preferred_formation, &"loose")
		assert_true(definition.bonus_damage_by_tag.is_empty(), "%s has no tag bonuses" % String(unit_id))
		assert_true(definition.ability_ids.is_empty(), "%s has no abilities" % String(unit_id))
		assert_false(definition.is_worker(), "%s is not a worker" % String(unit_id))
		assert_false(definition.can_convert, "%s cannot convert" % String(unit_id))


func test_registry_counts_trainers_and_age_matrix() -> void:
	assert_eq(SkirmishContentRegistry.UNIT_FILES.size(), 69, "69 units = 61 shared + 8 nation-unique")
	assert_eq(SkirmishContentRegistry.get_unit_definitions().size(), 69)
	assert_true(SkirmishContentRegistry.BUILDING_FILES.size() >= 33, "buildings unchanged or extended by other content")
	var unique_ids: Array[StringName] = NationRegistry.get_all_unique_unit_ids()
	assert_eq(unique_ids.size(), 8, "8 nation-unique units")
	assert_eq(SkirmishContentRegistry.UNIT_FILES.size() - unique_ids.size(), 61, "61 shared units")
	for unit_id: StringName in EXPANSION_IDS:
		assert_true(SkirmishContentRegistry.UNIT_FILES.has(unit_id), "%s in UNIT_FILES" % String(unit_id))
		assert_false(unique_ids.has(unit_id), "%s is shared, not nation-unique" % String(unit_id))

	var dock: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.dock")
	var shipyard: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.shipyard")
	assert_not_null(dock)
	assert_not_null(shipyard)
	if dock == null or shipyard == null:
		return
	assert_eq(dock.trains, DOCK_TRAINS as Array[StringName], "dock trains exact 10-ship list")
	assert_eq(shipyard.trains, SHIPYARD_TRAINS as Array[StringName], "shipyard trains exact 11-ship list")
	assert_eq(dock.trains.size(), 10)
	assert_eq(shipyard.trains.size(), 11)
	assert_false(dock.trains.has(&"unit.bombard_galleon"), "dock never trains the Bombard Galleon")
	assert_true(shipyard.trains.has(&"unit.bombard_galleon"), "shipyard trains the Bombard Galleon")
	for unit_id: StringName in DOCK_TRAINS:
		assert_true(shipyard.trains.has(unit_id), "shipyard trains every dock hull: %s" % String(unit_id))

	var expected_ages: Dictionary = {
		&"unit.scout_skiff": &"age.feudal",
		&"unit.merchant_cog": &"age.feudal",
		&"unit.ballista_galley": &"age.castle",
		&"unit.turtle_ship": &"age.castle",
		&"unit.bombard_galleon": &"age.imperial",
	}
	var age_defs: Dictionary = SkirmishContentRegistry.get_age_definitions()
	for unit_id: StringName in EXPANSION_IDS:
		var age_id: StringName = expected_ages[unit_id] as StringName
		var unlocking: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(unit_id)
		assert_not_null(unlocking, "%s has an unlocking age" % String(unit_id))
		if unlocking != null:
			assert_eq(unlocking.age_id, age_id, "%s unlocks in %s" % [String(unit_id), String(age_id)])
		for other_id: StringName in age_defs.keys():
			var other: AgeDefinition = age_defs[other_id] as AgeDefinition
			if other == null:
				continue
			assert_eq(other.unlocked_units.has(unit_id), other_id == age_id, "%s in %s" % [String(unit_id), String(other_id)])
	var outpost: AgeDefinition = age_defs.get(&"age.outpost") as AgeDefinition
	if outpost != null:
		for unit_id: StringName in EXPANSION_IDS:
			assert_false(outpost.unlocked_units.has(unit_id), "outpost unlocks no expansion ships")


func test_dock_cannot_train_bombard_galleon_but_shipyard_accepts_it() -> void:
	var world: SkirmishWorld = await _create_world(false)
	_force_advance_age(world, PLAYER, 4)
	world.deposit_resource(PLAYER, &"wood", 900)
	world.deposit_resource(PLAYER, &"stone", 400)
	world.deposit_resource(PLAYER, &"gold", 600)
	world.deposit_resource(PLAYER, &"food", 400)
	var dock: BuildingEntity = world.call("_spawn_building", PLAYER, &"building.dock", Vector3(1.0, 0.0, 1.0), true) as BuildingEntity
	var shipyard: BuildingEntity = world.call("_spawn_building", PLAYER, &"building.shipyard", Vector3(4.0, 0.0, 1.0), true) as BuildingEntity
	assert_not_null(dock)
	assert_not_null(shipyard)
	if dock == null or shipyard == null:
		return
	assert_true(world.is_unit_unlocked(PLAYER, &"unit.bombard_galleon"), "imperial unlocks Bombard Galleon")
	# Dock/shipyard were spawned on dry fixed coordinates before map expansion;
	# move them to valid shoreline sites so ship spawn checks can find water.
	var dock_shore: Vector3 = _find_shore_dock_site(world, PLAYER)
	var shipyard_shore: Vector3 = _find_shore_dock_site(world, PLAYER, [dock_shore])
	assert_true(is_finite(dock_shore.x) and is_finite(shipyard_shore.x), "valid shoreline sites for dock and shipyard")
	if not is_finite(dock_shore.x) or not is_finite(shipyard_shore.x):
		return
	dock.global_position = Vector3(dock_shore.x, dock.global_position.y, dock_shore.z)
	shipyard.global_position = Vector3(shipyard_shore.x, shipyard.global_position.y, shipyard_shore.z)
	var dock_result: Dictionary = world.request_train(PLAYER, dock.entity_id, &"unit.bombard_galleon")
	assert_false(bool(dock_result.get("ok", false)), "dock rejects Bombard Galleon")
	assert_eq(dock_result.get("reason"), &"cannot_train")
	var docked_result: Dictionary = world.request_train(PLAYER, dock.entity_id, &"unit.turtle_ship")
	assert_true(bool(docked_result.get("ok", false)), "dock trains Turtle Ship: %s" % str(docked_result))
	var shipyard_result: Dictionary = world.request_train(PLAYER, shipyard.entity_id, &"unit.bombard_galleon")
	assert_true(bool(shipyard_result.get("ok", false)), "shipyard trains Bombard Galleon: %s" % str(shipyard_result))


func test_trade_gold_per_second_validation_and_defaults() -> void:
	var definition := UnitDefinition.new()
	assert_almost_eq(definition.trade_gold_per_second, 0.0, 0.0001, "default trade income is zero")
	definition.unit_id = &"unit.trade_test"
	definition.display_name = "Trade Test"
	definition.role = &"naval"
	definition.model_key = &"unit.trade_test"
	definition.movement_domain = &"naval"
	assert_eq(definition.trade_income_condition, &"none", "default trade condition is none")
	definition.trade_gold_per_second = 0.5
	assert_false(definition.validate().is_empty(), "positive trade gold without a condition is rejected")
	assert_true(str(definition.validate()).contains("trade_income_condition"), "error mentions trade_income_condition")
	definition.trade_income_condition = &"trade_hub"
	assert_eq(definition.validate(), PackedStringArray(), "trade 0.5 with trade_hub valid")
	for bad_value: float in [-0.05, -10.0, 100.05, 250.0, NAN, INF]:
		definition.trade_gold_per_second = bad_value
		var errors: PackedStringArray = definition.validate()
		assert_false(errors.is_empty(), "trade %s rejected" % str(bad_value))
		assert_true(str(errors).contains("trade_gold_per_second"), "error mentions trade_gold_per_second for %s: %s" % [str(bad_value), str(errors)])
	definition.trade_gold_per_second = 100.0
	assert_eq(definition.validate(), PackedStringArray(), "trade 100 boundary valid")
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	for raw: Variant in units.values():
		var unit_def: UnitDefinition = raw as UnitDefinition
		if unit_def == null:
			continue
		if unit_def.unit_id == &"unit.merchant_cog":
			assert_almost_eq(unit_def.trade_gold_per_second, 0.35, 0.0001)
			assert_eq(unit_def.trade_income_condition, &"trade_hub")
		else:
			assert_almost_eq(unit_def.trade_gold_per_second, 0.0, 0.0001, "%s has no trade income" % String(unit_def.unit_id))


func test_world_trade_income_ticks_stacks_and_stops_on_death() -> void:
	var world: SkirmishWorld = await _create_world(false)
	assert_almost_eq(world.get_player_trade_gold_per_second(PLAYER), 0.0, 0.0001)
	var cog: SkirmishUnitEntity = _spawn_ship(world, PLAYER, &"unit.merchant_cog")
	if cog == null:
		return
	# Trade hub condition: a Merchant Cog pays 0 without an own completed Market/Bazaar/Caravanserai.
	assert_almost_eq(world.get_player_trade_gold_per_second(PLAYER), 0.0, 0.0001, "cog needs own completed trade hub")
	var no_hub_before: int = int(world.get_player_resources(PLAYER)["gold"])
	world.advance(2.0)
	assert_eq(int(world.get_player_resources(PLAYER)["gold"]), no_hub_before, "cog without hub banks no gold")
	var hub: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.market", Vector3(1.0, 0.0, 1.0), true
	) as BuildingEntity
	assert_not_null(hub)
	var gold_mult: float = world._get_player_gold_income_multiplier(PLAYER)
	var expected_one: float = 0.35 * gold_mult
	assert_almost_eq(world.get_player_trade_gold_per_second(PLAYER), expected_one, 0.0001, "one cog with hub pays 0.35 x multiplier")
	assert_almost_eq(world.get_player_trade_gold_per_second(ENEMY), 0.0, 0.0001, "enemy earns nothing")
	assert_almost_eq(float((world.get_economy_layers(PLAYER)["income"] as Dictionary)["trade_gold_per_second"]), expected_one, 0.0001)
	var gold_events: Array = []
	var resource_events: Array = []
	world.gold_changed.connect(func(player_id: int, gold: int) -> void:
		gold_events.append([player_id, gold]))
	world.resources_changed.connect(func(player_id: int, wood: int, stone: int, gold: int) -> void:
		resource_events.append([player_id, gold]))
	var gold_before: int = int(world.get_player_resources(PLAYER)["gold"])
	world.advance(0.5)
	assert_eq(int(world.get_player_resources(PLAYER)["gold"]), gold_before, "fractional trade gold stays pending")
	assert_true(gold_events.is_empty(), "no gold_changed before a whole coin is banked")
	var elapsed: float = 0.5
	while elapsed < 8.0 and int(world.get_player_resources(PLAYER)["gold"]) == gold_before:
		world.advance(0.5)
		elapsed += 0.5
	assert_true(int(world.get_player_resources(PLAYER)["gold"]) > gold_before, "cog with hub banks a whole coin")
	assert_true(gold_events.size() >= 1, "gold_changed emitted when trade coin banks")
	assert_true(resource_events.size() >= 1, "resources_changed also emitted")

	# Two cogs stack and the enemy ticks independently (with its own hub).
	var enemy_hub: BuildingEntity = world.call(
		"_spawn_building", ENEMY, &"building.market", Vector3(-1.0, 0.0, -1.0), true
	) as BuildingEntity
	assert_not_null(enemy_hub)
	var enemy_cog: SkirmishUnitEntity = _spawn_ship(world, ENEMY, &"unit.merchant_cog")
	_spawn_ship(world, PLAYER, &"unit.merchant_cog")
	assert_almost_eq(world.get_player_trade_gold_per_second(PLAYER), 0.35 * 2.0 * gold_mult, 0.0001, "two cogs stack")
	var enemy_expected: float = 0.35 * world._get_player_gold_income_multiplier(ENEMY)
	assert_almost_eq(world.get_player_trade_gold_per_second(ENEMY), enemy_expected, 0.0001)
	var enemy_gold_before: int = int(world.get_player_resources(ENEMY)["gold"])
	var stacked_before: int = int(world.get_player_resources(PLAYER)["gold"])
	world.advance(10.0)
	var stacked_gained: int = int(world.get_player_resources(PLAYER)["gold"]) - stacked_before
	# Trade accumulator banks ~7 gold (0.7/s x 10 s); the now-active Market building
	# accumulator also adds its 0.25/s share (separate accumulator, at most ~3 with carry).
	var expected_trade_gain: int = int(floor(0.35 * 2.0 * gold_mult * 10.0))
	var expected_market_gain: int = int(floor(0.25 * gold_mult * 10.0))
	assert_true(
		stacked_gained >= expected_trade_gain and stacked_gained <= expected_trade_gain + expected_market_gain + 1,
		"two cogs bank stacked trade gold plus active hub gold, got %d" % stacked_gained
	)
	# Enemy trade income arrives through its own accumulator (building gold and trade gold use separate accumulators).
	world.advance(10.0)
	assert_true(int(world.get_player_resources(ENEMY)["gold"]) > enemy_gold_before, "enemy earns its own trade gold with its own hub")

	# Death stops income immediately and loses no already-banked gold.
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.definition != null and unit.definition.unit_id == &"unit.merchant_cog":
			unit.get_state().apply_damage(9999.0)
	assert_almost_eq(world.get_player_trade_gold_per_second(PLAYER), 0.0, 0.0001, "dead cogs stop trading")
	assert_not_null(enemy_cog)
	var stopped_before: int = int(world.get_player_resources(PLAYER)["gold"])
	world.advance(2.0)
	assert_eq(int(world.get_player_resources(PLAYER)["gold"]), stopped_before, "no trade gold after all cogs die")


func test_trade_income_accumulator_cleared_on_start_match() -> void:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "ShipExpansionStartMatchWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.set_physics_process(false)
	world._unit_gold_income_accumulators[PLAYER] = 0.75
	world.start_match()
	assert_true(world._unit_gold_income_accumulators.is_empty(), "start_match clears trade accumulators")
	var hub: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.market", Vector3(1.0, 0.0, 1.0), true
	) as BuildingEntity
	assert_not_null(hub)
	var cog: SkirmishUnitEntity = _spawn_ship(world, PLAYER, &"unit.merchant_cog")
	if cog == null:
		return
	var gold_before: int = int(world.get_player_resources(PLAYER)["gold"])
	world.advance(0.5)
	assert_eq(int(world.get_player_resources(PLAYER)["gold"]), gold_before, "stale accumulator does not leak into the new match")
	var elapsed: float = 0.5
	while elapsed < 8.0 and int(world.get_player_resources(PLAYER)["gold"]) == gold_before:
		world.advance(0.5)
		elapsed += 0.5
	assert_true(int(world.get_player_resources(PLAYER)["gold"]) > gold_before, "fresh accumulator banks the first trade coin")


func test_models_and_gallery_include_five_new_ships() -> void:
	var expected_names: Dictionary = {
		&"unit.scout_skiff": "Scout Skiff",
		&"unit.merchant_cog": "Merchant Cog",
		&"unit.ballista_galley": "Ballista Galley",
		&"unit.turtle_ship": "Turtle Ship",
		&"unit.bombard_galleon": "Bombard Galleon",
	}
	var signatures: Array[String] = []
	for unit_id: StringName in EXPANSION_IDS:
		assert_true(PlaceholderModelFactory.CHARACTER_KEYS.has(unit_id), "%s in CHARACTER_KEYS" % String(unit_id))
		assert_true(PlaceholderModelFactory.is_known_key(unit_id), "%s known" % String(unit_id))
		assert_eq(PlaceholderModelFactory.get_display_name(unit_id), String(expected_names[unit_id]))
		assert_true(ContentGallery.SHIP_ORDER.has(unit_id), "%s in SHIP_ORDER" % String(unit_id))
		var model: Node3D = PlaceholderModelFactory.build_model(unit_id)
		assert_not_null(model, "%s builds" % String(unit_id))
		if model == null:
			continue
		var mesh_count: int = PlaceholderModelFactory.count_meshes(model)
		assert_true(mesh_count >= 30 and mesh_count < 145, "%s mesh count %d in range" % [String(unit_id), mesh_count])
		assert_true(model is Node3D and model.get_script() == null, "%s is a plain Node3D model" % String(unit_id))
		var mats: Array[String] = []
		for child: Node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance: MeshInstance3D = child as MeshInstance3D
			if mesh_instance.material_override != null:
				var mat_name: String = String(mesh_instance.material_override.resource_name)
				if not mats.has(mat_name):
					mats.append(mat_name)
		mats.sort()
		var signature: String = "%d|%s" % [mesh_count, ",".join(mats)]
		assert_false(signatures.has(signature), "%s has a distinct model signature" % String(unit_id))
		signatures.append(signature)
		model.free()
	assert_eq(ContentGallery.SHIP_ORDER.size(), 11, "gallery lists 11 ships")
	assert_true(PlaceholderModelFactory.get_all_keys().size() >= 118, "at least the contract 118 gallery keys")


func _find_shore_dock_site(world: SkirmishWorld, player_id: int = ENEMY, avoid: Array[Vector3] = []) -> Vector3:
	var definition: MapDefinition = world.get_map_definition()
	if definition == null:
		return Vector3(INF, 0.0, 0.0)
	var anchor: Vector3 = Vector3.ZERO
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id in [&"building.campfire", &"building.town_center"]:
			anchor = building.global_position
			if building.definition.building_id == &"building.town_center":
				break
	PrerequisiteFixture.ensure_prerequisites(world, player_id, &"building.dock", anchor)
	for offset: float in [1.5, 1.9, 2.3, 2.7]:
		for step: int in range(48):
			var angle: float = TAU * float(step) / 48.0
			var radius: float = TerrainShape.water_edge_radius(definition, angle) + offset
			var candidate := Vector3(
				definition.water_center.x + cos(angle) * radius, 0.0,
				definition.water_center.y + sin(angle) * radius
			)
			var check: Dictionary = world.can_place_building(player_id, &"building.dock", candidate, false)
			if not bool(check.get("ok", false)):
				continue
			var too_close: bool = false
			for other: Vector3 in avoid:
				if is_finite(other.x) and Vector2(candidate.x - other.x, candidate.z - other.z).length() < 5.0:
					too_close = true
					break
			if not too_close:
				return candidate
	return Vector3(INF, 0.0, 0.0)


func test_ai_trains_merchant_cog_after_fishing_boat() -> void:
	var world: SkirmishWorld = await _create_world(false)
	# Imperial has no next age, so the AI never pauses in age-saving mode; the
	# dock, fishing boat and treasury are seeded to isolate the naval decision.
	_force_advance_age(world, ENEMY, 4)
	var shore: Vector3 = _find_shore_dock_site(world)
	assert_true(is_finite(shore.x), "shoreline Dock site found")
	if not is_finite(shore.x):
		return
	var dock: BuildingEntity = world.call("_spawn_building", ENEMY, &"building.dock", shore, true) as BuildingEntity
	assert_not_null(dock)
	var boat: SkirmishUnitEntity = _spawn_ship(world, ENEMY, &"unit.fishing_boat")
	assert_not_null(boat)
	if dock == null or boat == null:
		return
	# Own completed trade hub so the Merchant Cog's trade-hub condition can be active.
	var hub: BuildingEntity = world.call(
		"_spawn_building", ENEMY, &"building.market", Vector3(1.0, 0.0, 1.0), true
	) as BuildingEntity
	assert_not_null(hub)
	world.deposit_resource(ENEMY, &"wood", 600)
	world.deposit_resource(ENEMY, &"gold", 400)
	world.deposit_resource(ENEMY, &"food", 400)
	world.set_ai_enabled(true)
	var cog: SkirmishUnitEntity = null
	for _step: int in range(400):
		world.advance(0.1)
		for unit: SkirmishUnitEntity in world.get_units(ENEMY):
			if unit.definition != null and unit.definition.unit_id == &"unit.merchant_cog":
				cog = unit
				break
		if cog != null:
			break
	assert_not_null(cog, "AI trains a Merchant Cog once a fishing boat is afloat")
	if cog != null:
		assert_true(cog.is_alive() and cog.is_naval())
		var cog_count: int = _count_of(world, ENEMY, &"unit.merchant_cog")
		var gold_mult: float = world._get_player_gold_income_multiplier(ENEMY)
		assert_almost_eq(
			world.get_player_trade_gold_per_second(ENEMY), 0.35 * float(cog_count) * gold_mult, 0.0001,
			"AI cogs pay with own trade hub"
		)
		assert_true(cog_count <= 2, "AI caps living merchant cogs at two")
		assert_true(_count_of(world, ENEMY, &"unit.fishing_boat") >= 1, "AI keeps its fishing boat")
