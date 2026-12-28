extends "res://tests/framework/test_case.gd"
## Roster expansion (+15 units, +6 buildings) and basic food resource plumbing.

const PLAYER: int = 1
const ENEMY: int = 2
const STARTING_FOOD: int = 100
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")

const NEW_UNITS: Array[Dictionary] = [
	{"id": &"unit.rogue", "name": "Rogue", "role": &"infantry", "trainer": &"building.tavern", "age": &"age.feudal", "hp": 75.0, "speed": 6.0, "damage": 15.0, "range": 1.5, "interval": 0.85, "wood": 0, "stone": 0, "gold": 20, "food": 30, "train": 11.0, "pop": 1},
	{"id": &"unit.mercenary", "name": "Mercenary", "role": &"infantry", "trainer": &"building.tavern", "age": &"age.feudal", "hp": 85.0, "speed": 4.9, "damage": 14.0, "range": 1.7, "interval": 1.05, "wood": 0, "stone": 0, "gold": 20, "food": 30, "train": 10.0, "pop": 1},
	{"id": &"unit.slinger", "name": "Slinger", "role": &"ranged", "trainer": &"building.archery_range", "age": &"age.feudal", "hp": 45.0, "speed": 5.0, "damage": 8.0, "range": 5.8, "interval": 1.2, "wood": 15, "stone": 0, "gold": 0, "food": 25, "train": 9.0, "pop": 1},
	{"id": &"unit.horse_archer", "name": "Horse Archer", "role": &"cavalry", "trainer": &"building.stable", "age": &"age.feudal", "hp": 75.0, "speed": 6.8, "damage": 11.0, "range": 5.5, "interval": 1.3, "wood": 30, "stone": 0, "gold": 35, "food": 0, "train": 15.0, "pop": 1},
	{"id": &"unit.pikeman", "name": "Pikeman", "role": &"infantry", "trainer": &"building.barracks", "age": &"age.feudal", "hp": 100.0, "speed": 4.3, "damage": 15.0, "range": 3.0, "interval": 1.45, "wood": 25, "stone": 0, "gold": 0, "food": 40, "train": 14.0, "pop": 1},
	{"id": &"unit.marksman", "name": "Marksman", "role": &"ranged", "trainer": &"building.archery_range", "age": &"age.castle", "hp": 80.0, "speed": 4.4, "damage": 28.0, "range": 10.0, "interval": 2.1, "wood": 35, "stone": 0, "gold": 40, "food": 0, "train": 19.0, "pop": 2},
	{"id": &"unit.knight", "name": "Knight", "role": &"cavalry", "trainer": &"building.command_post", "age": &"age.castle", "hp": 260.0, "speed": 5.8, "damage": 26.0, "range": 1.9, "interval": 1.25, "wood": 0, "stone": 0, "gold": 50, "food": 60, "train": 22.0, "pop": 2},
	{"id": &"unit.royal_guard", "name": "Royal Guard", "role": &"infantry", "trainer": &"building.command_post", "age": &"age.castle", "hp": 250.0, "speed": 4.2, "damage": 24.0, "range": 1.9, "interval": 1.4, "wood": 0, "stone": 0, "gold": 35, "food": 50, "train": 20.0, "pop": 2},
	{"id": &"unit.battle_mage", "name": "Battle Mage", "role": &"ranged", "trainer": &"building.university", "age": &"age.castle", "hp": 90.0, "speed": 4.0, "damage": 28.0, "range": 8.2, "interval": 2.3, "wood": 0, "stone": 0, "gold": 45, "food": 35, "train": 22.0, "pop": 2},
	{"id": &"unit.alchemist", "name": "Alchemist", "role": &"ranged", "trainer": &"building.university", "age": &"age.castle", "hp": 75.0, "speed": 4.6, "damage": 16.0, "range": 6.8, "interval": 1.9, "wood": 30, "stone": 0, "gold": 35, "food": 0, "train": 18.0, "pop": 1},
	{"id": &"unit.trebuchet", "name": "Trebuchet", "role": &"siege", "trainer": &"building.siege_foundry", "age": &"age.castle", "hp": 200.0, "speed": 2.2, "damage": 85.0, "range": 12.5, "interval": 4.8, "wood": 100, "stone": 0, "gold": 60, "food": 0, "train": 32.0, "pop": 2},
	{"id": &"unit.battering_ram", "name": "Battering Ram", "role": &"siege", "trainer": &"building.siege_foundry", "age": &"age.castle", "hp": 300.0, "speed": 2.8, "damage": 34.0, "range": 1.9, "interval": 1.8, "wood": 80, "stone": 0, "gold": 40, "food": 0, "train": 24.0, "pop": 2},
	{"id": &"unit.fire_thrower", "name": "Fire Thrower", "role": &"siege", "trainer": &"building.siege_foundry", "age": &"age.castle", "hp": 140.0, "speed": 3.4, "damage": 22.0, "range": 5.0, "interval": 1.5, "wood": 60, "stone": 0, "gold": 40, "food": 0, "train": 22.0, "pop": 2},
	{"id": &"unit.paladin", "name": "Paladin", "role": &"cavalry", "trainer": &"building.command_post", "age": &"age.imperial", "hp": 340.0, "speed": 5.9, "damage": 34.0, "range": 2.0, "interval": 1.2, "wood": 0, "stone": 0, "gold": 60, "food": 70, "train": 28.0, "pop": 3},
	{"id": &"unit.champion", "name": "Champion", "role": &"infantry", "trainer": &"building.command_post", "age": &"age.imperial", "hp": 300.0, "speed": 5.0, "damage": 36.0, "range": 1.9, "interval": 1.15, "wood": 0, "stone": 0, "gold": 50, "food": 80, "train": 28.0, "pop": 3},
]

const NEW_BUILDINGS: Array[Dictionary] = [
	{"id": &"building.market", "name": "Market", "age": &"age.feudal", "fp": 2.2, "hp": 420.0, "wood": 100, "stone": 0, "gold": 0, "build": 22.0, "pop": 5, "income": 0.25, "buildable": true, "dmg": 0.0, "range": 0.0, "interval": 1.0, "trains": [], "dropoff": [&"wood", &"stone", &"gold", &"food"]},
	{"id": &"building.tavern", "name": "Tavern", "age": &"age.feudal", "fp": 3.3, "hp": 400.0, "wood": 80, "stone": 0, "gold": 20, "build": 18.0, "pop": 8, "income": 0.0, "buildable": true, "dmg": 0.0, "range": 0.0, "interval": 1.0, "trains": [&"unit.rogue", &"unit.mercenary", &"unit.assassin"], "dropoff": []},
	{"id": &"building.siege_foundry", "name": "Siege Foundry", "age": &"age.castle", "fp": 3.3, "hp": 520.0, "wood": 110, "stone": 25, "gold": 25, "build": 24.0, "pop": 5, "income": 0.0, "buildable": true, "dmg": 0.0, "range": 0.0, "interval": 1.0, "trains": [&"unit.trebuchet", &"unit.battering_ram", &"unit.fire_thrower", &"unit.bombard"], "dropoff": []},
	{"id": &"building.command_post", "name": "Command Post", "age": &"age.castle", "fp": 3.3, "hp": 500.0, "wood": 100, "stone": 25, "gold": 25, "build": 22.0, "pop": 5, "income": 0.0, "buildable": true, "dmg": 0.0, "range": 0.0, "interval": 1.0, "trains": [&"unit.knight", &"unit.royal_guard", &"unit.paladin", &"unit.champion", &"unit.templar", &"unit.cataphract", &"unit.warlord"], "dropoff": []},
	{"id": &"building.university", "name": "University", "age": &"age.castle", "fp": 3.3, "hp": 480.0, "wood": 130, "stone": 0, "gold": 0, "build": 26.0, "pop": 2, "income": 0.0, "buildable": true, "dmg": 0.0, "range": 0.0, "interval": 1.0, "trains": [&"unit.battle_mage", &"unit.alchemist", &"unit.archmage"], "dropoff": []},
	{"id": &"building.grand_bastion", "name": "Grand Bastion", "age": &"age.imperial", "fp": 2.2, "hp": 1050.0, "wood": 50, "stone": 150, "gold": 20, "build": 20.0, "pop": 3, "income": 0.0, "buildable": false, "dmg": 46.0, "range": 11.5, "interval": 0.85, "trains": [], "dropoff": []},
]

const NEW_UNIT_IDS: Array[StringName] = [
	&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer", &"unit.pikeman",
	&"unit.marksman", &"unit.knight", &"unit.royal_guard", &"unit.battle_mage", &"unit.alchemist",
	&"unit.trebuchet", &"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin", &"unit.champion",
]


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "RosterTestWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _worker_ids(world: SkirmishWorld, player_id: int = PLAYER) -> Array[int]:
	var result: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		result.append(worker.entity_id)
	return result


func _town_center(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _first_building(world: SkirmishWorld, player_id: int, building_id: StringName) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == building_id:
			return building
	return null


func _trainer_for_unit(
	world: SkirmishWorld, player_id: int, trainer_base_id: StringName, unit_id: StringName
) -> BuildingEntity:
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(trainer_base_id)
	for building: BuildingEntity in world.get_buildings(player_id):
		if not building.is_constructed() or building.definition == null:
			continue
		if family.has(building.definition.building_id) and building.definition.trains.has(unit_id):
			return building
	return null


func _upgrade_in_place(world: SkirmishWorld, player_id: int, building: BuildingEntity, target_id: StringName) -> void:
	_top_up(world, player_id)
	assert_eq(
		world.request_upgrade_building(player_id, building.entity_id, target_id),
		{"ok": true, "reason": &"ok"},
		"%s upgrade to %s starts" % [building.get_display_name(), String(target_id)]
	)
	var guard: int = 0
	while building.is_upgrading() and guard < 600:
		world.advance(0.1)
		guard += 1
	assert_false(building.is_upgrading(), "%s upgrade completes" % String(target_id))


func _has_constructed(world: SkirmishWorld, player_id: int, building_id: StringName) -> bool:
	var building: BuildingEntity = _first_building(world, player_id, building_id)
	return building != null and building.is_constructed()


func _set_resources(
	world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int, food: int = 0
) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.spend(inventory.get_snapshot())
	if wood > 0:
		inventory.add(&"wood", wood)
	if stone > 0:
		inventory.add(&"stone", stone)
	if gold > 0:
		inventory.add(&"gold", gold)
	if food > 0:
		inventory.add(&"food", food)


func _top_up(world: SkirmishWorld, player_id: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.add(&"wood", 5000)
	inventory.add(&"stone", 5000)
	inventory.add(&"gold", 5000)
	inventory.add(&"food", 5000)


func _find_open_position(
	world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3
) -> Vector3:
	for ring: int in range(1, 16):
		for slot: int in range(16):
			var angle: float = TAU * float(slot) / 16.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(player_id, building_id, candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _complete_building(
	world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3
) -> BuildingEntity:
	PrerequisiteFixture.ensure_prerequisites(world, player_id, building_id, center)
	var position: Vector3 = _find_open_position(world, player_id, building_id, center)
	assert_true(is_finite(position.x), "no open position for %s" % String(building_id))
	if not is_finite(position.x):
		return null
	var worker_ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		worker_ids.append(worker.entity_id)
	var result: Dictionary = world.request_build(player_id, worker_ids, building_id, position)
	assert_true(bool(result["ok"]), "request_build %s: %s" % [String(building_id), str(result)])
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1500:
		world.advance(0.1)
		guard += 1
	return building


func _ensure_building(world: SkirmishWorld, player_id: int, building_id: StringName) -> BuildingEntity:
	if _has_constructed(world, player_id, building_id):
		return _first_building(world, player_id, building_id)
	_top_up(world, player_id)
	return _complete_building(world, player_id, building_id, _town_center(world, player_id).global_position)


func _advance_age_public(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var guard: int = 0
	while world.get_age_service().get_current_age_order(player_id) < target_order and guard < 4:
		guard += 1
		var next_def: AgeDefinition = world.get_next_age_definition(player_id)
		if next_def == null:
			return
		_top_up(world, player_id)
		for required_id: StringName in next_def.required_buildings:
			_ensure_building(world, player_id, required_id)
		var result: Dictionary = world.request_advance_age(player_id)
		assert_true(bool(result.get("ok", false)), "request_advance_age failed: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_def.advance_time_seconds + 0.2)
		assert_eq(world.get_current_age(player_id), next_def.age_id)


func _ai_summary(world: SkirmishWorld) -> Dictionary:
	var building_ids: Array[StringName] = []
	for building: BuildingEntity in world.get_buildings(ENEMY):
		if building.definition != null:
			building_ids.append(building.definition.building_id)
	building_ids.sort()
	# Read the raw inventory snapshot instead of get_player_resources() so
	# taking a checkpoint cannot flush passive income early and perturb AI
	# decisions during the deterministic run.
	var inventory: ResourceInventory = world.get_economy()[ENEMY] as ResourceInventory
	return {
		"age": world.get_current_age(ENEMY),
		"researched": world.get_researched_technologies(ENEMY),
		"units": world.get_units(ENEMY).size(),
		"buildings": building_ids,
		"resources": inventory.get_snapshot(),
	}
func test_new_unit_definitions_match_roster_contract() -> void:
	for row: Dictionary in NEW_UNITS:
		var unit_id: StringName = row["id"] as StringName
		var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
		assert_not_null(definition, "missing unit %s" % String(unit_id))
		if definition == null:
			continue
		assert_true(definition.validate().is_empty(), "%s invalid: %s" % [String(unit_id), str(definition.validate())])
		assert_eq(definition.unit_id, unit_id)
		assert_eq(definition.display_name, row["name"])
		assert_eq(definition.role, row["role"])
		assert_eq(definition.model_key, unit_id)
		assert_almost_eq(definition.max_health, row["hp"])
		assert_almost_eq(definition.move_speed, row["speed"])
		assert_almost_eq(definition.attack_damage, row["damage"])
		assert_almost_eq(definition.attack_range, row["range"])
		assert_almost_eq(definition.attack_interval, row["interval"])
		assert_eq(definition.wood_cost, row["wood"])
		assert_eq(definition.stone_cost, row["stone"])
		assert_eq(definition.gold_cost, row["gold"])
		assert_eq(definition.food_cost, row["food"])
		assert_almost_eq(definition.train_time_seconds, row["train"])
		assert_eq(definition.population_cost, row["pop"])
		assert_almost_eq(definition.gather_rate, 0.0)
		assert_eq(definition.carry_capacity, 0)
		assert_almost_eq(definition.build_power, 0.0)
		var expected_cost: Dictionary = {
			"wood": int(row["wood"]), "stone": int(row["stone"]), "gold": int(row["gold"]),
		}
		if int(row["food"]) > 0:
			expected_cost["food"] = int(row["food"])
		assert_eq(definition.get_cost(), expected_cost, "%s cost" % String(unit_id))
		var trainer_id: StringName = row["trainer"] as StringName
		var trainer: BuildingDefinition = SkirmishContentRegistry.get_building_definition(trainer_id)
		assert_not_null(trainer, "missing trainer %s" % String(trainer_id))
		if trainer != null:
			var trained_in_family: bool = false
			for family_id: StringName in SkirmishContentRegistry.get_building_family_ids(trainer_id):
				var family_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(family_id)
				if family_def != null and family_def.trains.has(unit_id):
					trained_in_family = true
					break
			assert_true(trained_in_family, "%s not trained in %s tier family" % [String(unit_id), String(trainer_id)])
		var age_def: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(unit_id)
		assert_not_null(age_def, "%s has no unlocking age" % String(unit_id))
		if age_def != null:
			assert_eq(age_def.age_id, row["age"], "%s unlocking age" % String(unit_id))


func test_new_building_definitions_match_roster_contract() -> void:
	for row: Dictionary in NEW_BUILDINGS:
		var building_id: StringName = row["id"] as StringName
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_not_null(definition, "missing building %s" % String(building_id))
		if definition == null:
			continue
		assert_true(definition.validate().is_empty(), "%s invalid: %s" % [String(building_id), str(definition.validate())])
		assert_eq(definition.building_id, building_id)
		assert_eq(definition.display_name, row["name"])
		assert_eq(definition.model_key, building_id)
		assert_eq(definition.footprint, Vector2(float(row["fp"]), float(row["fp"])))
		assert_almost_eq(definition.max_health, row["hp"])
		assert_eq(definition.get_cost(), {
			"wood": int(row["wood"]), "stone": int(row["stone"]), "gold": int(row["gold"]),
		}, "%s cost" % String(building_id))
		assert_eq(definition.food_cost, 0)
		assert_almost_eq(definition.build_time_seconds, row["build"])
		assert_eq(definition.population_bonus, row["pop"])
		assert_almost_eq(definition.income_gold_per_second, row["income"])
		assert_eq(definition.buildable, row["buildable"], "%s buildable (expected %s, got %s)" % [String(building_id), str(row["buildable"]), str(definition.buildable)])
		assert_almost_eq(definition.attack_damage, row["dmg"])
		assert_almost_eq(definition.attack_range, row["range"])
		assert_almost_eq(definition.attack_interval, row["interval"])
		assert_false(definition.blocks_movement)
		assert_eq(definition.trains, row["trains"] as Array[StringName], "%s trains" % String(building_id))
		var expected_dropoff: Array[StringName] = []
		for kind: Variant in row["dropoff"] as Array:
			expected_dropoff.append(kind as StringName)
		assert_eq(definition.dropoff_kinds, expected_dropoff, "%s dropoff kinds" % String(building_id))
		var expected_upgrade: StringName = &"building.grand_bastion" if building_id == &"building.ballista_tower" else (&"building.bazaar" if building_id == &"building.market" else &"")
		assert_eq(definition.upgrades_to, expected_upgrade)
		var age_def: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(building_id)
		assert_not_null(age_def, "%s has no unlocking age" % String(building_id))
		if age_def != null:
			assert_eq(age_def.age_id, row["age"], "%s unlocking age" % String(building_id))
	var ballista: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.ballista_tower")
	assert_not_null(ballista)
	if ballista != null:
		assert_eq(ballista.upgrades_to, &"building.grand_bastion")
		assert_false(ballista.buildable, "Ballista Tower stays upgrade-only")
	var grand: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.grand_bastion")
	assert_not_null(grand)
	if grand != null:
		assert_false(grand.buildable)
		assert_eq(grand.upgrades_to, &"")
		assert_almost_eq(grand.income_gold_per_second, 0.0)


func test_registry_counts_age_coverage_and_unlocks() -> void:
	assert_eq(SkirmishContentRegistry.UNIT_FILES.size(), 69)
	assert_eq(SkirmishContentRegistry.BUILDING_FILES.size(), 46)
	assert_eq(SkirmishContentRegistry.get_unit_definitions().size(), 69)
	assert_eq(SkirmishContentRegistry.get_building_definitions().size(), 46)
	assert_eq(SkirmishContentRegistry.get_age_definitions().size(), 4)
	assert_true(SkirmishContentRegistry.validate_building_tree().is_empty(), "upgrade tree validation: %s" % str(SkirmishContentRegistry.validate_building_tree()))
	assert_true(SkirmishContentRegistry.validate_ages().is_empty(), "age coverage validation: %s" % str(SkirmishContentRegistry.validate_ages()))
	var buildable: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	assert_eq(buildable.size(), 30)
	for row: Dictionary in NEW_BUILDINGS:
		var building_id: StringName = row["id"] as StringName
		if bool(row["buildable"]):
			assert_true(buildable.has(building_id), "%s should be buildable" % String(building_id))
		else:
			assert_false(buildable.has(building_id), "%s must stay upgrade-only" % String(building_id))
	# Cumulative unlocks: Outpost 9/12/5, Feudal 27/25/13, Castle 53/38/19, Imperial 61/42/22.
	# Barracks/Archery Range/Stable add Veteran tiers in Feudal (+3) and Elite tiers in Castle (+3).
	var expected_sizes: Array = [[9, 12, 5], [27, 25, 13], [53, 38, 19], [61, 42, 22]]
	for index: int in range(4):
		var unlocked: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(index + 1)
		var sizes: Array = expected_sizes[index]
		assert_eq((unlocked["units"] as Array).size(), sizes[0], "age %d units" % (index + 1))
		assert_eq((unlocked["buildings"] as Array).size(), sizes[1], "age %d buildings" % (index + 1))
		assert_eq((unlocked["technologies"] as Array).size(), sizes[2], "age %d techs" % (index + 1))
	for row: Dictionary in NEW_UNITS:
		var unit_id: StringName = row["id"] as StringName
		var age_def: AgeDefinition = SkirmishContentRegistry.get_age_definition(row["age"] as StringName)
		assert_not_null(age_def)
		if age_def != null:
			assert_true(age_def.unlocked_units.has(unit_id), "%s in %s unlocks" % [String(unit_id), String(row["age"])])
	for row: Dictionary in NEW_BUILDINGS:
		var building_id: StringName = row["id"] as StringName
		var age_def: AgeDefinition = SkirmishContentRegistry.get_age_definition(row["age"] as StringName)
		assert_not_null(age_def)
		if age_def != null:
			assert_true(age_def.unlocked_buildings.has(building_id), "%s in %s unlocks" % [String(building_id), String(row["age"])])
func _unit_row(unit_id: StringName) -> Dictionary:
	for row: Dictionary in NEW_UNITS:
		if (row["id"] as StringName) == unit_id:
			return row
	return {}


func test_age_gating_matrix_for_new_roster() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(camp)
	var worker_ids: Array[int] = _worker_ids(world, PLAYER)
	var locked_spot: Vector3 = camp.global_position + Vector3(7.0, 0.0, 0.0)
	# Outpost: every new unit is locked and new buildings reject as locked/upgrade-only.
	for unit_id: StringName in NEW_UNIT_IDS:
		assert_false(world.is_unit_unlocked(PLAYER, unit_id), "%s locked in Outpost" % String(unit_id))
	for row: Dictionary in NEW_BUILDINGS:
		var building_id: StringName = row["id"] as StringName
		if not bool(row["buildable"]):
			assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, building_id, locked_spot, false), false, &"not_buildable"))
			continue
		assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, building_id, locked_spot, false), false, &"age_locked"), "%s locked in Outpost" % String(building_id))
		var before_locked: Dictionary = world.get_player_resources(PLAYER)
		var build_count: int = world.get_buildings(PLAYER).size()
		assert_eq(world.request_build(PLAYER, worker_ids, building_id, locked_spot), {"ok": false, "reason": &"age_locked", "building": null})
		assert_eq(world.get_player_resources(PLAYER), before_locked)
		assert_eq(world.get_buildings(PLAYER).size(), build_count)
	# Outpost-buildable trainers reject their locked new recruits without spending.
	_ensure_building(world, PLAYER, &"building.barracks")
	_ensure_building(world, PLAYER, &"building.archery_range")
	_ensure_building(world, PLAYER, &"building.stable")
	var outpost_locked: Array = [
		[&"building.barracks", &"unit.pikeman", &"cannot_train"],
		[&"building.archery_range", &"unit.slinger", &"age_locked"],
		[&"building.archery_range", &"unit.marksman", &"cannot_train"],
		[&"building.stable", &"unit.horse_archer", &"cannot_train"],
	]
	for entry: Array in outpost_locked:
		var trainer: BuildingEntity = _first_building(world, PLAYER, entry[0] as StringName)
		assert_not_null(trainer)
		_top_up(world, PLAYER)
		var before_train: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_train(PLAYER, trainer.entity_id, entry[1] as StringName), {"ok": false, "reason": entry[2] as StringName})
		assert_eq(world.get_player_resources(PLAYER), before_train, "locked train spends nothing")
		assert_true(world.get_production_queue(trainer.entity_id).is_empty())
	# Advance to Feudal via request_advance_age + advance.
	_advance_age_public(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	_top_up(world, PLAYER)
	# Feudal unlocks Veteran tiers; upgrade a second Barracks and the existing
	# Stable so Pikeman and Horse Archer have a high-enough tier trainer while
	# the original Barracks keeps satisfying the Castle Age building requirement.
	var veteran_barracks: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", camp.global_position)
	assert_not_null(veteran_barracks, "second barracks built for Veteran tier")
	if veteran_barracks != null:
		_upgrade_in_place(world, PLAYER, veteran_barracks, &"building.barracks_veteran")
	var stable_entity: BuildingEntity = _first_building(world, PLAYER, &"building.stable")
	assert_not_null(stable_entity, "stable exists")
	if stable_entity != null:
		_upgrade_in_place(world, PLAYER, stable_entity, &"building.stable_veteran")
	var market: BuildingEntity = _complete_building(world, PLAYER, &"building.market", camp.global_position)
	var tavern: BuildingEntity = _complete_building(world, PLAYER, &"building.tavern", camp.global_position)
	assert_not_null(market)
	assert_not_null(tavern)
	if market != null:
		assert_true(market.is_constructed())
	if tavern != null:
		assert_true(tavern.is_constructed())
	for unit_id: StringName in [&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer", &"unit.pikeman"]:
		assert_true(world.is_unit_unlocked(PLAYER, unit_id), "%s unlocked in Feudal" % String(unit_id))
		var trainer: BuildingEntity = _trainer_for_unit(world, PLAYER, _unit_row(unit_id)["trainer"] as StringName, unit_id)
		assert_not_null(trainer, "tier trainer for %s" % String(unit_id))
		if trainer == null:
			continue
		_top_up(world, PLAYER)
		assert_eq(world.request_train(PLAYER, trainer.entity_id, unit_id), {"ok": true, "reason": &"ok"}, "train %s in Feudal" % String(unit_id))
		assert_true(world.get_production_queue(trainer.entity_id).has(unit_id))
	# Castle content stays locked in Feudal. Marksman is Tier III only, so the
	# tier gate rejects it before any age check (reason cannot_train).
	var archery: BuildingEntity = _first_building(world, PLAYER, &"building.archery_range")
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, archery.entity_id, &"unit.marksman"), {"ok": false, "reason": &"cannot_train"})
	for building_id: StringName in [&"building.siege_foundry", &"building.command_post", &"building.university"]:
		assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, building_id, locked_spot, false), false, &"age_locked"))
		assert_eq(world.request_build(PLAYER, worker_ids, building_id, locked_spot)["reason"], &"age_locked")
	assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, &"building.grand_bastion", locked_spot, false), false, &"not_buildable"))
	# Advance to Castle via request_advance_age + advance; new trainers become buildable.
	_advance_age_public(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	_top_up(world, PLAYER)
	# Castle unlocks Elite tiers: upgrade the Archery Range so Marksman is trainable.
	if archery != null:
		_upgrade_in_place(world, PLAYER, archery, &"building.archery_range_veteran")
		_upgrade_in_place(world, PLAYER, archery, &"building.archery_range_elite")
	for building_id: StringName in [&"building.siege_foundry", &"building.command_post", &"building.university"]:
		var built: BuildingEntity = _complete_building(world, PLAYER, building_id, camp.global_position)
		assert_not_null(built)
		if built != null:
			assert_true(built.is_constructed())
	var castle_units: Array[StringName] = [
		&"unit.marksman", &"unit.knight", &"unit.royal_guard", &"unit.battle_mage",
		&"unit.alchemist", &"unit.trebuchet", &"unit.battering_ram", &"unit.fire_thrower",
	]
	for unit_id: StringName in castle_units:
		assert_true(world.is_unit_unlocked(PLAYER, unit_id), "%s unlocked in Castle" % String(unit_id))
		var trainer: BuildingEntity = _trainer_for_unit(world, PLAYER, _unit_row(unit_id)["trainer"] as StringName, unit_id)
		assert_not_null(trainer, "tier trainer for %s" % String(unit_id))
		if trainer == null:
			continue
		_top_up(world, PLAYER)
		assert_eq(world.request_train(PLAYER, trainer.entity_id, unit_id), {"ok": true, "reason": &"ok"}, "train %s in Castle" % String(unit_id))
	var command_post: BuildingEntity = _first_building(world, PLAYER, &"building.command_post")
	_top_up(world, PLAYER)
	for unit_id: StringName in [&"unit.paladin", &"unit.champion"]:
		assert_false(world.is_unit_unlocked(PLAYER, unit_id), "%s locked in Castle" % String(unit_id))
		assert_eq(world.request_train(PLAYER, command_post.entity_id, unit_id), {"ok": false, "reason": &"age_locked"})
	assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, &"building.grand_bastion", locked_spot, false), false, &"not_buildable"))
	# Advance to Imperial via request_advance_age + advance; train the last two units.
	_advance_age_public(world, PLAYER, 4)
	assert_eq(world.get_current_age(PLAYER), &"age.imperial")
	for unit_id: StringName in [&"unit.paladin", &"unit.champion"]:
		assert_true(world.is_unit_unlocked(PLAYER, unit_id), "%s unlocked in Imperial" % String(unit_id))
		_top_up(world, PLAYER)
		var food_before: int = int(world.get_player_resources(PLAYER)["food"])
		assert_eq(world.request_train(PLAYER, command_post.entity_id, unit_id), {"ok": true, "reason": &"ok"}, "train %s in Imperial" % String(unit_id))
		var food_after: int = int(world.get_player_resources(PLAYER)["food"])
		assert_eq(food_before - food_after, int(_unit_row(unit_id)["food"]), "food spent on %s" % String(unit_id))
	assert_true(world.is_building_unlocked(PLAYER, &"building.grand_bastion"))
	var expected_shared_units: int = SkirmishContentRegistry.get_unit_definitions().size() - NationRegistry.get_all_unique_unit_ids().size()
	var expected_shared_buildings: int = SkirmishContentRegistry.get_building_definitions().size() - NationRegistry.get_all_unique_building_ids().size()
	assert_eq(world.get_unlocked_unit_ids(PLAYER).size(), expected_shared_units)
	assert_eq(world.get_unlocked_building_ids(PLAYER).size(), expected_shared_buildings)
func test_grand_bastion_upgrade_chain_stats_and_gating() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var tower: BuildingEntity = _complete_building(world, PLAYER, &"building.watchtower", camp.global_position)
	assert_not_null(tower)
	if tower == null:
		return
	# Watchtower -> Guard Tower (16s), Guard Tower -> Ballista Tower (18s).
	assert_eq(world.get_upgrade_cost(tower.entity_id), {"wood": 25, "stone": 100, "gold": 0})
	assert_almost_eq(world.get_upgrade_time(tower.entity_id), 16.0, 0.001)
	_top_up(world, PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": true, "reason": &"ok"})
	world.advance(15.9)
	assert_true(tower.is_upgrading(), "Guard Tower upgrade takes 16s")
	world.advance(0.2)
	assert_eq(tower.get_definition().building_id, &"building.guard_tower")
	assert_eq(world.get_upgrade_cost(tower.entity_id), {"wood": 35, "stone": 120, "gold": 0})
	assert_almost_eq(world.get_upgrade_time(tower.entity_id), 18.0, 0.001)
	_top_up(world, PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": true, "reason": &"ok"})
	world.advance(17.9)
	assert_true(tower.is_upgrading(), "Ballista Tower upgrade takes 18s")
	world.advance(0.2)
	assert_eq(tower.get_definition().building_id, &"building.ballista_tower")
	# Fourth tier: Grand Bastion costs 50/150/20, takes 20s, needs Imperial.
	var grand_def: BuildingDefinition = world.get_building_definition(&"building.grand_bastion")
	assert_not_null(grand_def)
	if grand_def == null:
		return
	assert_eq(world.get_upgrade_target_definition(tower.entity_id).building_id, &"building.grand_bastion")
	assert_eq(world.get_upgrade_cost(tower.entity_id), {"wood": 50, "stone": 150, "gold": 20})
	assert_almost_eq(world.get_upgrade_time(tower.entity_id), 20.0, 0.001)
	assert_eq(grand_def.get_cost(), {"wood": 50, "stone": 150, "gold": 20})
	var before_locked: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(
		world.can_upgrade_building(PLAYER, tower.entity_id),
		{"ok": false, "reason": &"age_locked", "target_id": &"building.grand_bastion"}
	)
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.get_player_resources(PLAYER), before_locked, "age-locked upgrade spends nothing")
	assert_false(tower.is_upgrading())
	_advance_age_public(world, PLAYER, 4)
	assert_eq(world.get_current_age(PLAYER), &"age.imperial")
	assert_eq(
		world.can_upgrade_building(PLAYER, tower.entity_id),
		{"ok": true, "reason": &"ok", "target_id": &"building.grand_bastion"}
	)
	_top_up(world, PLAYER)
	var upgrades: Array = []
	world.building_upgraded.connect(func(building: BuildingEntity, prev: StringName, new_id: StringName) -> void:
		if building == tower:
			upgrades.append([prev, new_id]))
	var enemy_militia: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(ENEMY):
		if not unit.is_worker():
			enemy_militia = unit
			break
	assert_not_null(enemy_militia)
	if enemy_militia == null:
		return
	# Place the target outward from the camp along the camp->tower axis so it is
	# not also inside the Town Center's defensive range.
	var outward: Vector3 = tower.global_position - camp.global_position
	outward.y = 0.0
	if outward.length_squared() < 0.01:
		outward = Vector3.RIGHT
	outward = outward.normalized()
	var bastion_range: float = float(grand_def.attack_range)
	var out_of_range_pos: Vector3 = tower.global_position + outward * (bastion_range + 0.5)
	var in_range_pos: Vector3 = tower.global_position + outward * (bastion_range - 0.5)
	enemy_militia.global_position = Vector3(out_of_range_pos.x, enemy_militia.global_position.y, out_of_range_pos.z)
	assert_almost_eq(enemy_militia.get_health(), enemy_militia.get_max_health(), 0.01, "target starts at full health")
	var pop_before: Dictionary = world.get_population(PLAYER)
	var start_res: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(start_res["wood"]) - 50,
		"stone": int(start_res["stone"]) - 150,
		"gold": int(start_res["gold"]) - 20,
		"food": int(start_res["food"]),
	})
	world.advance(19.9)
	assert_true(tower.is_upgrading(), "Grand Bastion takes 20s")
	world.advance(0.2)
	assert_false(tower.is_upgrading())
	assert_eq(upgrades.size(), 1)
	assert_eq(upgrades[0], [&"building.ballista_tower", &"building.grand_bastion"] as Array)
	assert_eq(tower.get_definition().building_id, &"building.grand_bastion")
	assert_eq(tower.get_display_name(), "Grand Bastion")
	var expected_stats: Dictionary = SkirmishTechBonuses.resolve_building_stats(grand_def, world.get_effects(PLAYER))
	assert_almost_eq(tower.get_max_health(), float(expected_stats["max_health"]), 0.01, "Grand Bastion 1050 HP scaled by Imperial age")
	assert_greater(tower.get_max_health(), 1050.0)
	assert_almost_eq(tower.get_health(), tower.get_max_health(), 0.01, "upgrade heals to full")
	var pop_after: Dictionary = world.get_population(PLAYER)
	assert_eq(int(pop_after["used"]), int(pop_before["used"]))
	assert_eq(int(pop_after["cap"]), int(pop_before["cap"]) + 1, "Grand Bastion pop bonus +3 vs Ballista Tower +2")
	world.advance(1.0)
	var target_max_health: float = enemy_militia.get_max_health()
	assert_almost_eq(enemy_militia.get_health(), target_max_health, 0.01, "Grand Bastion range %.1f does not reach %.1f" % [bastion_range, bastion_range + 0.5])
	enemy_militia.global_position = Vector3(in_range_pos.x, enemy_militia.global_position.y, in_range_pos.z)
	world.advance(0.1)
	var expected_damage: float = float(expected_stats["attack_damage"])
	assert_almost_eq(expected_damage, 50.6, 0.01, "46 base x1.1 Imperial tower damage")
	assert_almost_eq(enemy_militia.get_health(), target_max_health - expected_damage, 0.01, "Grand Bastion fires 46 damage")
	world.advance(0.5)
	assert_almost_eq(enemy_militia.get_health(), target_max_health - expected_damage, 0.01, "0.85s attack interval respected")
	world.advance(0.4)
	assert_false(enemy_militia.is_alive(), "second shot kills the militia")


func test_market_passive_income_stops_and_stacks() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	assert_almost_eq(world.get_building_income_gold_per_second(&"building.market"), 0.25)
	assert_almost_eq(world.get_building_income_gold_per_second(&"building.barracks"), 0.0)
	assert_almost_eq(world.get_building_income_gold_per_second(&"building.bazaar"), 0.5)
	assert_almost_eq(world.get_building_income_gold_per_second(&"building.unknown"), 0.0)
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var worker_ids: Array[int] = _worker_ids(world, PLAYER)
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.market", camp.global_position)
	var pos1: Vector3 = _find_open_position(world, PLAYER, &"building.market", camp.global_position)
	assert_true(is_finite(pos1.x), "open spot for first market")
	var placed1: Dictionary = world.request_build(PLAYER, worker_ids, &"building.market", pos1)
	assert_true(bool(placed1["ok"]), "market build request accepted")
	if not bool(placed1["ok"]):
		return
	var market1: BuildingEntity = placed1["building"] as BuildingEntity
	assert_false(market1.is_constructed(), "market site starts unconstructed")
	var gold_before: int = int(world.get_player_resources(PLAYER)["gold"])
	world.advance(0.2)
	assert_false(market1.is_constructed())
	assert_eq(int(world.get_player_resources(PLAYER)["gold"]), gold_before, "unconstructed market pays no income")
	var guard: int = 0
	while not market1.is_constructed() and guard < 1000:
		world.advance(0.1)
		guard += 1
	assert_true(market1.is_constructed(), "first market completes")
	# Inactive Market: no living Trader or Merchant Cog -> trade network condition false.
	var inactive_base: int = int(world.get_player_resources(PLAYER)["gold"])
	_simulate(world, 10.0)
	assert_eq(int(world.get_player_resources(PLAYER)["gold"]), inactive_base, "Market without trade network pays 0")
	# Activate the trade network with one living Trader worker (+10% gold hook).
	var trader: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.worker", camp.global_position + Vector3(2.0, 0.0, 2.0)
	) as SkirmishUnitEntity
	assert_not_null(trader)
	if trader != null:
		assert_true(trader.apply_specialization(world.get_worker_specialization_definition(&"worker.trader")))
	var base1: int = int(world.get_player_resources(PLAYER)["gold"])
	_simulate(world, 10.0)
	var gained1: int = int(world.get_player_resources(PLAYER)["gold"]) - base1
	assert_true(gained1 >= 2 and gained1 <= 3, "one active Market yields ~2.5-3.2 gold over 10s, got %d" % gained1)
	_top_up(world, PLAYER)
	var pos2: Vector3 = _find_open_position(world, PLAYER, &"building.market", camp.global_position)
	assert_true(is_finite(pos2.x), "open spot for second market")
	var placed2: Dictionary = world.request_build(PLAYER, worker_ids, &"building.market", pos2)
	assert_true(bool(placed2["ok"]), "second market build request accepted")
	if not bool(placed2["ok"]):
		return
	var market2: BuildingEntity = placed2["building"] as BuildingEntity
	guard = 0
	while not market2.is_constructed() and guard < 1000:
		world.advance(0.1)
		guard += 1
	assert_true(market2.is_constructed(), "second market completes")
	var base2: int = int(world.get_player_resources(PLAYER)["gold"])
	_simulate(world, 10.0)
	var gained2: int = int(world.get_player_resources(PLAYER)["gold"]) - base2
	assert_true(gained2 >= 5 and gained2 <= 7, "two active Markets stack over 10s, got %d" % gained2)
	# Destroying one Market stops its share; single-Market rate resumes.
	market1.get_state().apply_damage(market1.get_health() + 1000.0)
	assert_null(world.get_building_by_id(market1.entity_id), "destroyed market removed")
	var base3: int = int(world.get_player_resources(PLAYER)["gold"])
	_simulate(world, 10.0)
	var gained3: int = int(world.get_player_resources(PLAYER)["gold"]) - base3
	assert_true(gained3 >= 2 and gained3 <= 3, "destroyed Market leaves one paying ~2.5 gold over 10s, got %d" % gained3)


func test_food_costs_deposit_signals_and_affordability() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 50, "food": STARTING_FOOD})
	var food_events: Array[int] = []
	var resource_events: Array = []
	world.food_changed.connect(func(player_id: int, food: int) -> void:
		if player_id == PLAYER:
			food_events.append(food))
	world.resources_changed.connect(func(player_id: int, wood: int, stone: int, gold: int) -> void:
		if player_id == PLAYER:
			resource_events.append([wood, stone, gold]))
	world.deposit_resource(PLAYER, &"food", 25)
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 50, "food": 125})
	assert_true(food_events.has(125), "food_changed emitted on food deposit")
	assert_false(resource_events.is_empty())
	assert_eq(resource_events[resource_events.size() - 1], [200, 100, 50], "legacy resources_changed signature and values")
	# Cost helpers include food only for food-cost units.
	assert_eq(world.get_unit_definition(&"unit.mercenary").get_cost(), {"wood": 0, "stone": 0, "gold": 20, "food": 30})
	assert_eq(world.get_unit_definition(&"unit.knight").get_cost(), {"wood": 0, "stone": 0, "gold": 50, "food": 60})
	assert_eq(world.get_unit_definition(&"unit.royal_guard").get_cost(), {"wood": 0, "stone": 0, "gold": 35, "food": 50})
	assert_eq(world.get_unit_definition(&"unit.paladin").get_cost(), {"wood": 0, "stone": 0, "gold": 60, "food": 70})
	assert_eq(world.get_unit_definition(&"unit.champion").get_cost(), {"wood": 0, "stone": 0, "gold": 50, "food": 80})
	assert_true(world.get_unit_definition(&"unit.rogue").get_cost().has("food"))
	assert_false(world.get_unit_definition(&"unit.horse_archer").get_cost().has("food"))
	assert_eq(world.get_drill_cost(&"unit.mercenary"), {"wood": 0, "stone": 0, "gold": 12, "food": 18})
	assert_eq(world.get_drill_cost(&"unit.knight"), {"wood": 0, "stone": 0, "gold": 30, "food": 36})
	assert_eq(world.get_drill_cost(&"unit.royal_guard"), {"wood": 0, "stone": 0, "gold": 21, "food": 30})
	assert_eq(world.get_drill_cost(&"unit.paladin"), {"wood": 0, "stone": 0, "gold": 36, "food": 42})
	assert_eq(world.get_drill_cost(&"unit.champion"), {"wood": 0, "stone": 0, "gold": 30, "food": 48})
	assert_false(world.get_drill_cost(&"unit.horse_archer").has("food"))
	# War Academy: Tavern trains Mercenary (30 food, 20 gold); reject atomically when short.
	_advance_age_public(world, PLAYER, 2)
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var tavern: BuildingEntity = _complete_building(world, PLAYER, &"building.tavern", camp.global_position)
	assert_not_null(tavern)
	if tavern == null:
		return
	var workers: Array[SkirmishUnitEntity] = _workers(world, PLAYER)
	_set_resources(world, PLAYER, 200, 100, 100, 29)
	var short_res: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_train(PLAYER, tavern.entity_id, &"unit.mercenary"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), short_res, "food-short train spends nothing")
	assert_true(world.get_production_queue(tavern.entity_id).is_empty(), "food-short train queues nothing")
	(world.get_economy()[PLAYER] as ResourceInventory).add(&"food", 1)
	food_events.clear()
	assert_eq(world.request_train(PLAYER, tavern.entity_id, &"unit.mercenary"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 80, "food": 0})
	assert_true(food_events.has(0), "food_changed emitted when training spends food")
	assert_eq(world.get_production_queue(tavern.entity_id), [&"unit.mercenary"] as Array[StringName])
	# Drill applies 0.6x to food too (ceil): 30 -> 18 food and 20 -> 12 gold; rejects when short, consumes worker on success.
	_set_resources(world, PLAYER, 200, 100, 100, 17)
	var drill_worker: SkirmishUnitEntity = workers[0]
	var before_drill: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_drill_worker(PLAYER, drill_worker.entity_id, tavern.entity_id, &"unit.mercenary"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.request_drill_worker(PLAYER, drill_worker.entity_id, tavern.entity_id, &"unit.mercenary"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), before_drill, "food-short drill spends nothing")
	assert_not_null(world.get_unit_by_id(drill_worker.entity_id), "food-short drill keeps the worker")
	assert_eq(world.get_production_queue(tavern.entity_id), [&"unit.mercenary"] as Array[StringName])
	(world.get_economy()[PLAYER] as ResourceInventory).add(&"food", 1)
	food_events.clear()
	assert_eq(world.request_drill_worker(PLAYER, drill_worker.entity_id, tavern.entity_id, &"unit.mercenary"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 88, "food": 0})
	assert_null(world.get_unit_by_id(drill_worker.entity_id), "drilled worker consumed")
	var entries: Array[Dictionary] = world.get_production_queue_entries(tavern.entity_id)
	assert_eq(entries.size(), 2)
	if entries.size() > 1:
		assert_eq(entries[1], {"unit_id": &"unit.mercenary", "is_drill": true})
	assert_true(food_events.has(0), "food_changed emitted when drilling spends food")
	# Definitions reject negative food_cost.
	var bad_unit := UnitDefinition.new()
	bad_unit.unit_id = &"unit.bad"
	bad_unit.display_name = "Bad"
	bad_unit.role = &"infantry"
	bad_unit.model_key = &"unit.bad"
	bad_unit.food_cost = -1
	assert_false(bad_unit.is_valid(), "negative unit food_cost rejected")
	var bad_building := BuildingDefinition.new()
	bad_building.building_id = &"building.bad"
	bad_building.display_name = "Bad"
	bad_building.model_key = &"building.bad"
	bad_building.food_cost = -1
	assert_false(bad_building.is_valid(), "negative building food_cost rejected")
	bad_building.food_cost = 0
	bad_building.income_gold_per_second = -0.1
	assert_false(bad_building.is_valid(), "negative income_gold_per_second rejected")


func test_ai_deterministically_reaches_feudal_and_uses_new_roster() -> void:
	var world: SkirmishWorld = await _create_world(true)
	_town_center(world, PLAYER).get_state().upgrade_max_health(10000000.0)
	var inventory: ResourceInventory = world.get_economy()[ENEMY] as ResourceInventory
	inventory.add(&"wood", 50000)
	inventory.add(&"stone", 50000)
	inventory.add(&"gold", 50000)
	inventory.add(&"food", 50000)
	var core_buildings: Array[StringName] = [
		&"building.market", &"building.tavern", &"building.siege_foundry",
		&"building.command_post", &"building.university",
	]
	var built_new: Array[StringName] = []
	var trained_new: Array[StringName] = []
	var grand_bastion_upgraded: Array[bool] = [false]
	var feudal_tick: int = -1
	var feudal_summary: Dictionary = {}
	world.building_completed.connect(func(building: BuildingEntity) -> void:
		if building.owner_player_id == ENEMY and building.definition != null:
			var id: StringName = building.definition.building_id
			if core_buildings.has(id) and not built_new.has(id):
				built_new.append(id))
	world.building_upgraded.connect(func(building: BuildingEntity, _prev: StringName, new_id: StringName) -> void:
		if building.owner_player_id == ENEMY and new_id == &"building.grand_bastion":
			grand_bastion_upgraded[0] = true)
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == ENEMY and unit.definition != null:
			var id: StringName = unit.definition.unit_id
			if NEW_UNIT_IDS.has(id) and not trained_new.has(id):
				trained_new.append(id))
	var ticks: int = 0
	while ticks < 4200 and not world.is_match_over():
		world.advance(0.1)
		ticks += 1
		if feudal_tick < 0 and world.get_current_age(ENEMY) == &"age.feudal":
			feudal_tick = ticks
			feudal_summary = _ai_summary(world)
		if feudal_tick > 0 and built_new.size() >= 5 and grand_bastion_upgraded[0] and trained_new.size() >= 1:
			break
	assert_greater(float(feudal_tick), 0.0, "AI reached Feudal in bounded run")
	assert_less_equal(float(feudal_tick) * 0.1, 120.0, "AI reaches Feudal within 120s")
	assert_true(trained_new.size() >= 1, "AI trained a new roster unit, got %s" % str(trained_new))
	assert_eq(built_new.size(), 5, "AI built Market/Tavern/Siege Foundry/Command Post/University, got %s" % str(built_new))
	assert_true(grand_bastion_upgraded[0], "AI upgraded a Ballista Tower to Grand Bastion in Imperial")
	assert_false(world.is_match_over(), "bounded deterministic run stays live")
	assert_eq(world.get_current_age(ENEMY), &"age.imperial")
	# Replaying the full 380+ second roster run in a second world doubles the
	# wall-clock cost, so determinism is checked at the Feudal milestone
	# (opening build order, research and age timing) with the same setup.
	var world2: SkirmishWorld = await _create_world(true)
	_town_center(world2, PLAYER).get_state().upgrade_max_health(10000000.0)
	var inventory2: ResourceInventory = world2.get_economy()[ENEMY] as ResourceInventory
	inventory2.add(&"wood", 50000)
	inventory2.add(&"stone", 50000)
	inventory2.add(&"gold", 50000)
	inventory2.add(&"food", 50000)
	for _tick: int in range(feudal_tick):
		world2.advance(0.1)
	assert_eq(_ai_summary(world2), feudal_summary, "AI opening progression is deterministic through Feudal")
