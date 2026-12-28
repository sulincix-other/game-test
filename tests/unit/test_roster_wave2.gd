extends "res://tests/framework/test_case.gd"
## Roster Expansion Wave 2 contract: +15 units, +8 buildings, food income,
## upgrade chains, age gating and deterministic AI usage.

const PLAYER: int = 1
const ENEMY: int = 2
const STARTING_FOOD: int = 100
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")

const W2_UNITS: Array[Dictionary] = [
	{"id": &"unit.hunter", "name": "Hunter", "role": &"ranged", "trainer": &"building.hunting_lodge", "age": &"age.feudal", "hp": 65, "speed": 5.4, "damage": 11, "range": 5.5, "interval": 1.15, "wood": 20, "stone": 0, "gold": 0, "food": 25, "train": 12, "pop": 1, "dt": &"pierce", "at": &"light"},
	{"id": &"unit.axeman", "name": "Axeman", "role": &"infantry", "trainer": &"building.barracks", "age": &"age.feudal", "hp": 95, "speed": 5, "damage": 15, "range": 1.7, "interval": 1.15, "wood": 0, "stone": 0, "gold": 15, "food": 40, "train": 12, "pop": 1, "dt": &"slash", "at": &"medium"},
	{"id": &"unit.outrider", "name": "Outrider", "role": &"cavalry", "trainer": &"building.stable", "age": &"age.feudal", "hp": 105, "speed": 7.4, "damage": 12, "range": 1.8, "interval": 1.1, "wood": 10, "stone": 0, "gold": 0, "food": 55, "train": 13, "pop": 1, "dt": &"slash", "at": &"light"},
	{"id": &"unit.foot_knight", "name": "Foot Knight", "role": &"infantry", "trainer": &"building.grand_armory", "age": &"age.castle", "hp": 190, "speed": 4.6, "damage": 22, "range": 1.8, "interval": 1.3, "wood": 0, "stone": 0, "gold": 35, "food": 60, "train": 19, "pop": 2, "dt": &"slash", "at": &"heavy"},
	{"id": &"unit.templar", "name": "Templar", "role": &"cavalry", "trainer": &"building.command_post", "age": &"age.castle", "hp": 215, "speed": 6.3, "damage": 21, "range": 1.9, "interval": 1.25, "wood": 0, "stone": 0, "gold": 45, "food": 55, "train": 20, "pop": 2, "dt": &"slash", "at": &"heavy"},
	{"id": &"unit.cataphract", "name": "Cataphract", "role": &"cavalry", "trainer": &"building.command_post", "age": &"age.castle", "hp": 265, "speed": 5.7, "damage": 25, "range": 2, "interval": 1.4, "wood": 0, "stone": 0, "gold": 55, "food": 65, "train": 24, "pop": 2, "dt": &"slash", "at": &"heavy"},
	{"id": &"unit.monk", "name": "Monk", "role": &"support", "trainer": &"building.monastery", "age": &"age.castle", "hp": 80, "speed": 4.8, "damage": 10, "range": 1.5, "interval": 1.6, "wood": 0, "stone": 0, "gold": 35, "food": 0, "train": 18, "pop": 1, "dt": &"blunt", "at": &"light"},
	{"id": &"unit.war_priest", "name": "War Priest", "role": &"support", "trainer": &"building.monastery", "age": &"age.castle", "hp": 110, "speed": 4.6, "damage": 12, "range": 1.9, "interval": 1.3, "wood": 0, "stone": 0, "gold": 35, "food": 35, "train": 19, "pop": 1, "dt": &"blunt", "at": &"medium"},
	{"id": &"unit.scorpion", "name": "Scorpion", "role": &"siege", "trainer": &"building.workshop", "age": &"age.castle", "hp": 100, "speed": 3.4, "damage": 19, "range": 7.5, "interval": 0.95, "wood": 60, "stone": 0, "gold": 40, "food": 0, "train": 20, "pop": 2, "dt": &"pierce", "at": &"medium"},
	{"id": &"unit.bombard", "name": "Bombard", "role": &"siege", "trainer": &"building.siege_foundry", "age": &"age.castle", "hp": 165, "speed": 2.7, "damage": 72, "range": 9.5, "interval": 3.4, "wood": 90, "stone": 0, "gold": 65, "food": 0, "train": 32, "pop": 3, "dt": &"siege", "at": &"light"},
	{"id": &"unit.assassin", "name": "Assassin", "role": &"infantry", "trainer": &"building.tavern", "age": &"age.castle", "hp": 70, "speed": 6.6, "damage": 24, "range": 1.6, "interval": 0.85, "wood": 0, "stone": 0, "gold": 45, "food": 40, "train": 16, "pop": 1, "dt": &"slash", "at": &"light"},
	{"id": &"unit.archmage", "name": "Archmage", "role": &"ranged", "trainer": &"building.university", "age": &"age.imperial", "hp": 115, "speed": 4.1, "damage": 34, "range": 7, "interval": 1.6, "wood": 0, "stone": 0, "gold": 70, "food": 50, "train": 30, "pop": 2, "dt": &"magic", "at": &"ethereal"},
	{"id": &"unit.dragoon", "name": "Dragoon", "role": &"cavalry", "trainer": &"building.stable", "age": &"age.imperial", "hp": 235, "speed": 6.2, "damage": 24, "range": 5.5, "interval": 1.3, "wood": 0, "stone": 0, "gold": 45, "food": 55, "train": 25, "pop": 2, "dt": &"pierce", "at": &"medium"},
	{"id": &"unit.legionnaire", "name": "Legionnaire", "role": &"infantry", "trainer": &"building.grand_armory", "age": &"age.imperial", "hp": 230, "speed": 4.5, "damage": 26, "range": 1.8, "interval": 1.25, "wood": 0, "stone": 0, "gold": 45, "food": 70, "train": 24, "pop": 2, "dt": &"slash", "at": &"heavy"},
	{"id": &"unit.warlord", "name": "Warlord", "role": &"cavalry", "trainer": &"building.command_post", "age": &"age.imperial", "hp": 520, "speed": 5.5, "damage": 42, "range": 2.1, "interval": 1.4, "wood": 0, "stone": 0, "gold": 100, "food": 100, "train": 36, "pop": 4, "dt": &"slash", "at": &"heavy"},
]

const W2_BUILDINGS: Array[Dictionary] = [
	{"id": &"building.farm", "name": "Farm", "age": &"age.feudal", "fp": Vector2(2.2, 2.2), "hp": 300, "wood": 60, "stone": 0, "gold": 0, "build": 12, "pop": 2, "iff": 0.35, "ig": 0, "buildable": true, "upgrades": &"building.mill", "dropoff": [], "trains": [], "heal": 0, "blocks": false, "water": false},
	{"id": &"building.mill", "name": "Mill", "age": &"age.castle", "fp": Vector2(2.2, 2.2), "hp": 500, "wood": 80, "stone": 0, "gold": 0, "build": 18, "pop": 4, "iff": 0.6, "ig": 0, "buildable": false, "upgrades": &"", "dropoff": [&"food"], "trains": [], "heal": 0, "blocks": false, "water": false},
	{"id": &"building.hunting_lodge", "name": "Hunting Lodge", "age": &"age.feudal", "fp": Vector2(2.2, 2.2), "hp": 420, "wood": 60, "stone": 0, "gold": 0, "build": 15, "pop": 2, "iff": 0, "ig": 0, "buildable": true, "upgrades": &"", "dropoff": [&"food"], "trains": [&"unit.hunter"], "heal": 0, "blocks": false, "water": false},
	{"id": &"building.grand_armory", "name": "Grand Armory", "age": &"age.castle", "fp": Vector2(3.3, 3.3), "hp": 640, "wood": 110, "stone": 25, "gold": 20, "build": 24, "pop": 4, "iff": 0, "ig": 0, "buildable": true, "upgrades": &"", "dropoff": [], "trains": [&"unit.foot_knight", &"unit.legionnaire"], "heal": 0, "blocks": false, "water": false},
	{"id": &"building.monastery", "name": "Monastery", "age": &"age.castle", "fp": Vector2(3.3, 3.3), "hp": 520, "wood": 110, "stone": 0, "gold": 20, "build": 24, "pop": 3, "iff": 0, "ig": 0, "buildable": true, "upgrades": &"", "dropoff": [], "trains": [&"unit.monk", &"unit.war_priest", &"unit.priest"], "heal": 0, "blocks": false, "water": false},
	{"id": &"building.bazaar", "name": "Bazaar", "age": &"age.imperial", "fp": Vector2(2.2, 2.2), "hp": 600, "wood": 100, "stone": 0, "gold": 40, "build": 20, "pop": 4, "iff": 0, "ig": 0.5, "buildable": false, "upgrades": &"", "dropoff": [&"wood", &"stone", &"gold", &"food"], "trains": [], "heal": 0, "blocks": false, "water": false},
	{"id": &"building.great_wall", "name": "Great Wall", "age": &"age.imperial", "fp": Vector2(1.1, 1.1), "hp": 660, "wood": 0, "stone": 5, "gold": 3, "build": 4, "pop": 0, "iff": 0, "ig": 0, "buildable": true, "upgrades": &"building.great_gate", "dropoff": [], "trains": [], "heal": 0, "blocks": true, "water": false},
	{"id": &"building.shipyard", "name": "Shipyard", "age": &"age.castle", "fp": Vector2(3.3, 2.2), "hp": 620, "wood": 110, "stone": 0, "gold": 20, "build": 24, "pop": 6, "iff": 0.3, "ig": 0, "buildable": false, "upgrades": &"", "dropoff": [&"food"], "trains": [&"unit.fishing_boat", &"unit.war_galley", &"unit.scout_skiff", &"unit.merchant_cog", &"unit.ram_ship", &"unit.fire_ship", &"unit.ballista_galley", &"unit.turtle_ship", &"unit.flagship", &"unit.bombard_galleon"], "heal": 0, "blocks": false, "water": true},
]

const W2_UNIT_IDS: Array[StringName] = [
	&"unit.hunter", &"unit.axeman", &"unit.outrider", &"unit.foot_knight", &"unit.templar",
	&"unit.cataphract", &"unit.monk", &"unit.war_priest", &"unit.scorpion", &"unit.bombard",
	&"unit.assassin", &"unit.archmage", &"unit.dragoon", &"unit.legionnaire", &"unit.warlord",
]
const W2_BUILDING_IDS: Array[StringName] = [
	&"building.farm", &"building.mill", &"building.hunting_lodge", &"building.grand_armory",
	&"building.monastery", &"building.bazaar", &"building.great_wall", &"building.shipyard",
]
const W2_NEW_BUILDABLE_IDS: Array[StringName] = [
	&"building.farm", &"building.hunting_lodge", &"building.grand_armory", &"building.monastery",
	&"building.great_wall",
]

# --- Helpers ----------------------------------------------------------------

func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "Wave2TestWorld"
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


func _first_family_building(world: SkirmishWorld, player_id: int, base_id: StringName) -> BuildingEntity:
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(base_id)
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.is_constructed() and building.definition != null and family.has(building.definition.building_id):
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
	world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3, position: Vector3 = Vector3.INF
) -> BuildingEntity:
	if is_finite(center.x):
		PrerequisiteFixture.ensure_prerequisites(world, player_id, building_id, center)
	var target_pos: Vector3 = position
	if not is_finite(target_pos.x):
		target_pos = _find_open_position(world, player_id, building_id, center)
	assert_true(is_finite(target_pos.x), "no valid position for %s" % String(building_id))
	if not is_finite(target_pos.x):
		return null
	var result: Dictionary = world.request_build(player_id, _worker_ids(world, player_id), building_id, target_pos)
	assert_true(bool(result["ok"]), "request_build %s: %s" % [String(building_id), str(result)])
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1500:
		world.advance(0.1)
		guard += 1
	assert_true(building != null and building.is_constructed(), "%s completes construction" % String(building_id))
	return building


func _ensure_building(world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3 = Vector3.INF) -> BuildingEntity:
	if _has_constructed(world, player_id, building_id):
		return _first_building(world, player_id, building_id)
	_top_up(world, player_id)
	var anchor: Vector3 = center if is_finite(center.x) else _town_center(world, player_id).global_position
	return _complete_building(world, player_id, building_id, anchor)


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


func _segment_dry(world: SkirmishWorld, from: Vector3, to: Vector3) -> bool:
	var delta := Vector2(to.x - from.x, to.z - from.z)
	var distance: float = delta.length()
	var steps: int = maxi(int(ceil(distance / 0.3)), 1)
	for index: int in range(steps + 1):
		var point: Vector2 = Vector2(from.x, from.z) + delta * (float(index) / float(steps))
		if world.is_water_position(point.x, point.y, -0.25):
			return false
	return true


func _find_dock_position(world: SkirmishWorld) -> Vector3:
	var map_definition: MapDefinition = world.get_map_definition()
	if map_definition == null or not map_definition.has_water():
		return Vector3(INF, 0.0, 0.0)
	PrerequisiteFixture.ensure_prerequisites(
		world, PLAYER, &"building.dock", _town_center(world, PLAYER).global_position
	)
	var workers: Array[SkirmishUnitEntity] = _workers(world, PLAYER)
	var origin: Vector3 = workers[0].global_position if not workers.is_empty() else _town_center(world, PLAYER).global_position
	for offset: float in [1.5, 1.9, 2.3, 2.7]:
		for step: int in range(48):
			var angle: float = TAU * float(step) / 48.0
			var radius: float = TerrainShape.water_edge_radius(map_definition, angle) + offset
			var candidate := Vector3(
				map_definition.water_center.x + cos(angle) * radius,
				0.0,
				map_definition.water_center.y + sin(angle) * radius
			)
			if not _segment_dry(world, origin, candidate):
				continue
			if bool(world.can_place_building(PLAYER, &"building.dock", candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _unit_row(unit_id: StringName) -> Dictionary:
	for row: Dictionary in W2_UNITS:
		if (row["id"] as StringName) == unit_id:
			return row
	return {}


func _building_row(building_id: StringName) -> Dictionary:
	for row: Dictionary in W2_BUILDINGS:
		if (row["id"] as StringName) == building_id:
			return row
	return {}


func test_wave2_unit_definitions_match_contract() -> void:
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	# Other roster waves/nations may extend the registry; wave 2 guarantees >= 54.
	assert_true(units.size() >= 54, "roster wave 2 requires at least 54 units, got %d" % units.size())
	for row: Dictionary in W2_UNITS:
		var unit_id: StringName = row["id"] as StringName
		var definition: UnitDefinition = units.get(unit_id) as UnitDefinition
		assert_not_null(definition, "missing unit %s" % String(unit_id))
		if definition == null:
			continue
		assert_eq(definition.validate(), PackedStringArray(), "%s invalid" % String(unit_id))
		assert_eq(definition.unit_id, unit_id)
		assert_eq(definition.display_name, String(row["name"]))
		assert_eq(definition.role, row["role"] as StringName, "%s role" % String(unit_id))
		assert_eq(definition.model_key, unit_id, "%s model key" % String(unit_id))
		assert_eq(definition.movement_domain, &"land")
		assert_eq(definition.damage_type, row["dt"] as StringName, "%s damage_type" % String(unit_id))
		assert_eq(definition.armor_type, row["at"] as StringName, "%s armor_type" % String(unit_id))
		assert_true(UnitDefinition.VALID_DAMAGE_TYPES.has(definition.damage_type))
		assert_true(UnitDefinition.VALID_ARMOR_TYPES.has(definition.armor_type))
		assert_almost_eq(definition.max_health, float(row["hp"]), 0.001, "%s hp" % String(unit_id))
		assert_almost_eq(definition.move_speed, float(row["speed"]), 0.001, "%s speed" % String(unit_id))
		assert_almost_eq(definition.attack_damage, float(row["damage"]), 0.001, "%s dmg" % String(unit_id))
		assert_almost_eq(definition.attack_range, float(row["range"]), 0.001, "%s range" % String(unit_id))
		assert_almost_eq(definition.attack_interval, float(row["interval"]), 0.001, "%s interval" % String(unit_id))
		assert_eq(definition.wood_cost, int(row["wood"]), "%s wood" % String(unit_id))
		assert_eq(definition.stone_cost, int(row["stone"]), "%s stone" % String(unit_id))
		assert_eq(definition.gold_cost, int(row["gold"]), "%s gold" % String(unit_id))
		assert_eq(definition.food_cost, int(row["food"]), "%s food" % String(unit_id))
		var expected_cost: Dictionary = {"wood": int(row["wood"]), "stone": int(row["stone"]), "gold": int(row["gold"])}
		if int(row["food"]) > 0:
			expected_cost["food"] = int(row["food"])
		assert_eq(definition.get_cost(), expected_cost, "%s cost" % String(unit_id))
		assert_almost_eq(definition.train_time_seconds, float(row["train"]), 0.001, "%s train time" % String(unit_id))
		assert_eq(definition.population_cost, int(row["pop"]), "%s pop" % String(unit_id))
		assert_almost_eq(definition.gather_rate, 0.0, 0.001)
		assert_eq(definition.carry_capacity, 0)
		assert_almost_eq(definition.build_power, 0.0, 0.001)
		assert_false(definition.is_worker())
		var trainer_id: StringName = row["trainer"] as StringName
		var trainer: BuildingDefinition = SkirmishContentRegistry.get_building_definition(trainer_id)
		assert_not_null(trainer, "%s trainer exists" % String(unit_id))
		if trainer != null:
			var trained_in_family: bool = false
			for family_id: StringName in SkirmishContentRegistry.get_building_family_ids(trainer_id):
				var family_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(family_id)
				if family_def != null and family_def.trains.has(unit_id):
					trained_in_family = true
					break
			assert_true(trained_in_family, "%s trains %s in its tier family" % [String(trainer.building_id), String(unit_id)])
		var age_def: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(unit_id)
		assert_not_null(age_def, "%s has unlocking age" % String(unit_id))
		if age_def != null:
			assert_eq(age_def.age_id, row["age"] as StringName, "%s age" % String(unit_id))


func test_wave2_building_definitions_match_contract() -> void:
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	assert_true(buildings.size() >= 29, "roster wave 2 requires at least 29 buildings, got %d" % buildings.size())
	for row: Dictionary in W2_BUILDINGS:
		var building_id: StringName = row["id"] as StringName
		var definition: BuildingDefinition = buildings.get(building_id) as BuildingDefinition
		assert_not_null(definition, "missing building %s" % String(building_id))
		if definition == null:
			continue
		assert_eq(definition.validate(), PackedStringArray(), "%s invalid" % String(building_id))
		assert_eq(definition.building_id, building_id)
		assert_eq(definition.display_name, String(row["name"]))
		assert_eq(definition.model_key, building_id)
		assert_eq(definition.footprint, row["fp"] as Vector2, "%s footprint" % String(building_id))
		assert_almost_eq(definition.max_health, float(row["hp"]), 0.001, "%s hp" % String(building_id))
		assert_eq(definition.wood_cost, int(row["wood"]), "%s wood" % String(building_id))
		assert_eq(definition.stone_cost, int(row["stone"]), "%s stone" % String(building_id))
		assert_eq(definition.gold_cost, int(row["gold"]), "%s gold" % String(building_id))
		assert_eq(definition.food_cost, 0, "%s food cost" % String(building_id))
		assert_almost_eq(definition.build_time_seconds, float(row["build"]), 0.001, "%s build time" % String(building_id))
		assert_eq(definition.population_bonus, int(row["pop"]), "%s pop" % String(building_id))
		assert_almost_eq(definition.income_food_per_second, float(row["iff"]), 0.0001, "%s food income" % String(building_id))
		assert_almost_eq(definition.income_gold_per_second, float(row["ig"]), 0.0001, "%s gold income" % String(building_id))
		assert_almost_eq(definition.heal_per_second, float(row["heal"]), 0.0001, "%s heal" % String(building_id))
		assert_eq(definition.buildable, bool(row["buildable"]), "%s buildable" % String(building_id))
		assert_eq(definition.blocks_movement, bool(row["blocks"]), "%s blocks" % String(building_id))
		assert_eq(definition.requires_water, bool(row["water"]), "%s requires_water" % String(building_id))
		assert_eq(definition.upgrades_to, row["upgrades"] as StringName, "%s upgrades_to" % String(building_id))
		assert_almost_eq(definition.attack_damage, 0.0, 0.001)
		assert_almost_eq(definition.attack_range, 0.0, 0.001)
		var expected_dropoff: Array[StringName] = []
		for kind: Variant in row["dropoff"] as Array:
			expected_dropoff.append(kind as StringName)
		assert_eq(definition.dropoff_kinds, expected_dropoff, "%s dropoff" % String(building_id))
		var expected_trains: Array[StringName] = []
		for raw_id: Variant in row["trains"] as Array:
			expected_trains.append(raw_id as StringName)
		# Later content waves may add trainers to the same building; every
		# wave-2 authored entry must be present and trains must be duplicate-free.
		var seen_trains: Dictionary = {}
		for trained_id: StringName in definition.trains:
			assert_false(seen_trains.has(trained_id), "%s trains %s twice" % [String(building_id), String(trained_id)])
			seen_trains[trained_id] = true
		for expected_id: StringName in expected_trains:
			assert_true(seen_trains.has(expected_id), "%s must train %s" % [String(building_id), String(expected_id)])
		var age_def: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(building_id)
		assert_not_null(age_def, "%s has unlocking age" % String(building_id))
		if age_def != null:
			assert_eq(age_def.age_id, row["age"] as StringName, "%s age" % String(building_id))
	# Trainer additions on existing buildings (stronger recruits live on the
	# Veteran/Elite tier definitions of the tiered production buildings).
	var trainer_additions: Dictionary = {
		&"building.barracks": [&"unit.axeman"],
		&"building.stable_veteran": [&"unit.outrider"],
		&"building.stable_elite": [&"unit.dragoon"],
		&"building.workshop": [&"unit.scorpion"],
		&"building.siege_foundry": [&"unit.bombard"],
		&"building.tavern": [&"unit.assassin"],
		&"building.command_post": [&"unit.templar", &"unit.cataphract", &"unit.warlord"],
		&"building.university": [&"unit.archmage"],
	}
	for trainer_id: StringName in trainer_additions.keys():
		var trainer_def: BuildingDefinition = buildings.get(trainer_id) as BuildingDefinition
		assert_not_null(trainer_def)
		if trainer_def == null:
			continue
		for unit_id: StringName in trainer_additions[trainer_id] as Array:
			assert_true(trainer_def.trains.has(unit_id), "%s trains %s" % [String(trainer_id), String(unit_id)])


func test_wave2_registry_counts_age_coverage_and_upgrade_tree() -> void:
	# Shared counts may be extended by later waves/nations; wave 2 floors apply.
	assert_true(SkirmishContentRegistry.UNIT_FILES.size() >= 54)
	assert_true(SkirmishContentRegistry.BUILDING_FILES.size() >= 29)
	assert_true(SkirmishContentRegistry.get_unit_definitions().size() >= 54)
	assert_true(SkirmishContentRegistry.get_building_definitions().size() >= 29)
	# Each wave-2 item is covered by exactly one age unlock list.
	var age_defs: Dictionary = SkirmishContentRegistry.get_age_definitions()
	for unit_id: StringName in W2_UNIT_IDS:
		var unit_age_count: int = 0
		for age_key: StringName in age_defs.keys():
			if (age_defs[age_key] as AgeDefinition).unlocked_units.has(unit_id):
				unit_age_count += 1
		assert_eq(unit_age_count, 1, "%s unlocked by exactly one age" % String(unit_id))
	for building_id: StringName in W2_BUILDING_IDS:
		var building_age_count: int = 0
		for age_key: StringName in age_defs.keys():
			if (age_defs[age_key] as AgeDefinition).unlocked_buildings.has(building_id):
				building_age_count += 1
		assert_eq(building_age_count, 1, "%s unlocked by exactly one age" % String(building_id))
	assert_eq(SkirmishContentRegistry.validate_building_tree(), PackedStringArray(), "upgrade tree errors")
	var buildable: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	assert_true(buildable.size() >= 21, "buildable roster floor 21, got %d" % buildable.size())
	for building_id: StringName in W2_NEW_BUILDABLE_IDS:
		assert_true(buildable.has(building_id), "%s buildable" % String(building_id))
	for building_id: StringName in [&"building.mill", &"building.bazaar", &"building.shipyard"]:
		assert_false(buildable.has(building_id), "%s upgrade-only" % String(building_id))
	assert_true(buildable.has(&"building.great_wall"), "Great Wall is a directly buildable Imperial wall tier and upgrades to Great Gate")
	# Cumulative unlocks at least: Outpost 9/9/5, Feudal 24/17/12,
	# Castle 47/26/17, Imperial 54/29/20 (later waves/nations may add more).
	var expected_sizes: Array = [[9, 9, 5], [24, 17, 12], [47, 26, 17], [54, 29, 20]]
	for index: int in range(4):
		var unlocked: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(index + 1)
		var sizes: Array = expected_sizes[index]
		assert_true((unlocked["units"] as Array).size() >= int(sizes[0]), "age %d units" % (index + 1))
		assert_true((unlocked["buildings"] as Array).size() >= int(sizes[1]), "age %d buildings" % (index + 1))
		assert_true((unlocked["technologies"] as Array).size() >= int(sizes[2]), "age %d techs" % (index + 1))
	var expected_units_by_age: Dictionary = {
		&"age.feudal": [&"unit.hunter", &"unit.axeman", &"unit.outrider"],
		&"age.castle": [
			&"unit.foot_knight", &"unit.templar", &"unit.cataphract", &"unit.monk",
			&"unit.war_priest", &"unit.scorpion", &"unit.bombard", &"unit.assassin",
		],
		&"age.imperial": [&"unit.archmage", &"unit.dragoon", &"unit.legionnaire", &"unit.warlord"],
	}
	var expected_buildings_by_age: Dictionary = {
		&"age.feudal": [&"building.hunting_lodge", &"building.farm"],
		&"age.castle": [&"building.grand_armory", &"building.monastery", &"building.mill", &"building.shipyard"],
		&"age.imperial": [&"building.bazaar", &"building.great_wall"],
	}
	for age_id: StringName in expected_units_by_age.keys():
		var age_def: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		assert_not_null(age_def)
		if age_def == null:
			continue
		for unit_id: StringName in expected_units_by_age[age_id] as Array:
			assert_true(age_def.unlocked_units.has(unit_id), "%s unlocks %s" % [String(age_id), String(unit_id)])
		for building_id: StringName in expected_buildings_by_age[age_id] as Array:
			assert_true(age_def.unlocked_buildings.has(building_id), "%s unlocks %s" % [String(age_id), String(building_id)])
	var outpost: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.outpost")
	assert_not_null(outpost)
	if outpost != null:
		for unit_id: StringName in W2_UNIT_IDS:
			assert_false(outpost.unlocked_units.has(unit_id))
		for building_id: StringName in W2_BUILDING_IDS:
			assert_false(outpost.unlocked_buildings.has(building_id))


func test_farm_mill_upgrade_and_food_income() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_almost_eq(world.get_building_income_food_per_second(&"building.farm"), 0.35, 0.0001)
	assert_almost_eq(world.get_building_income_food_per_second(&"building.mill"), 0.6, 0.0001)
	assert_almost_eq(world.get_building_income_food_per_second(&"building.shipyard"), 0.3, 0.0001)
	assert_almost_eq(world.get_building_income_food_per_second(&"building.hunting_lodge"), 0.0, 0.0001)
	assert_almost_eq(world.get_building_income_food_per_second(&"building.barracks"), 0.0, 0.0001)
	assert_almost_eq(world.get_building_income_food_per_second(&"building.unknown"), 0.0, 0.0001)
	var farm: BuildingEntity = _complete_building(world, PLAYER, &"building.farm", camp.global_position)
	assert_not_null(farm)
	if farm == null:
		return
	assert_eq(world.get_upgrade_target_definition(farm.entity_id).building_id, &"building.mill")
	assert_eq(world.get_upgrade_cost(farm.entity_id), {"wood": 80, "stone": 0, "gold": 0})
	assert_almost_eq(world.get_upgrade_time(farm.entity_id), 18.0, 0.001)
	# Target age (Castle) gate in Feudal: rejected without spending.
	var before_locked: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_upgrade_building(PLAYER, farm.entity_id), {"ok": false, "reason": &"age_locked", "target_id": &"building.mill"})
	assert_eq(world.request_upgrade_building(PLAYER, farm.entity_id), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.get_player_resources(PLAYER), before_locked, "age-locked upgrade spends nothing")
	assert_false(farm.is_upgrading())
	_advance_age_public(world, PLAYER, 3)
	_top_up(world, PLAYER)
	var pop_before: Dictionary = world.get_population(PLAYER)
	var res_before: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, farm.entity_id), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(res_before["wood"]) - 80,
		"stone": int(res_before["stone"]) - 0,
		"gold": int(res_before["gold"]) - 0,
		"food": int(res_before["food"]),
	})
	world.advance(17.9)
	assert_true(farm.is_upgrading(), "Mill upgrade takes 18s")
	world.advance(0.2)
	assert_false(farm.is_upgrading())
	assert_eq(farm.get_definition().building_id, &"building.mill")
	assert_almost_eq(world.get_building_income_food_per_second(farm.get_definition().building_id), 0.6, 0.0001)
	assert_true(farm.get_definition().accepts_dropoff(&"food"))
	assert_eq(int(world.get_population(PLAYER)["cap"]), int(pop_before["cap"]) + 2, "Mill pop +4 vs Farm +2")
	assert_eq(world.get_upgrade_target_definition(farm.entity_id), null, "Mill is the final tier")


func test_market_bazaar_upgrade_effect() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	_top_up(world, PLAYER)
	var market: BuildingEntity = _complete_building(world, PLAYER, &"building.market", _town_center(world, PLAYER).global_position)
	assert_not_null(market)
	if market == null:
		return
	var bazaar_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.bazaar")
	assert_not_null(bazaar_def)
	if bazaar_def == null:
		return
	assert_false(bazaar_def.buildable)
	assert_eq(world.get_upgrade_target_definition(market.entity_id).building_id, &"building.bazaar")
	assert_eq(world.get_upgrade_cost(market.entity_id), {"wood": 100, "stone": 0, "gold": 40})
	assert_almost_eq(world.get_upgrade_time(market.entity_id), 20.0, 0.001)
	assert_eq(world.can_upgrade_building(PLAYER, market.entity_id), {"ok": false, "reason": &"age_locked", "target_id": &"building.bazaar"})
	_advance_age_public(world, PLAYER, 3)
	_top_up(world, PLAYER)
	assert_eq(world.can_upgrade_building(PLAYER, market.entity_id), {"ok": false, "reason": &"age_locked", "target_id": &"building.bazaar"}, "Bazaar needs Imperial")
	_advance_age_public(world, PLAYER, 4)
	_top_up(world, PLAYER)
	var pop_before: Dictionary = world.get_population(PLAYER)
	var res_before: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, market.entity_id), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(res_before["wood"]) - 100,
		"stone": int(res_before["stone"]) - 0,
		"gold": int(res_before["gold"]) - 40,
		"food": int(res_before["food"]),
	})
	world.advance(19.9)
	assert_true(market.is_upgrading(), "Bazaar upgrade takes 20s")
	world.advance(0.2)
	assert_false(market.is_upgrading())
	assert_eq(market.get_definition().building_id, &"building.bazaar")
	assert_almost_eq(world.get_building_income_gold_per_second(&"building.bazaar"), 0.5, 0.0001)
	assert_almost_eq(market.get_definition().income_gold_per_second, 0.5, 0.0001)
	# Trade network condition: Bazaar pays 0 until a living Trader or Merchant Cog exists.
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001, "Bazaar inactive without trade network")
	var water: Vector2 = world.get_map_definition().water_center
	var cog: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.merchant_cog", Vector3(water.x, 0.0, water.y)) as SkirmishUnitEntity
	assert_not_null(cog)
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.5, 0.0001, "Bazaar active with living Merchant Cog")
	assert_eq(int(world.get_population(PLAYER)["cap"]), int(pop_before["cap"]) - 1, "Bazaar pop +4 vs Market +5")
	assert_eq(world.get_upgrade_target_definition(market.entity_id), null)


func test_reinforced_wall_great_wall_upgrade_effect() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 3)
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var wall: BuildingEntity = _complete_building(world, PLAYER, &"building.reinforced_wall", camp.global_position)
	assert_not_null(wall)
	if wall == null:
		return
	assert_eq(wall.get_definition().building_id, &"building.reinforced_wall")
	assert_almost_eq(wall.get_max_health(), 420.0 * 1.10, 0.01, "Reinforced Wall 420 x Castle 1.10")
	assert_true(wall.get_definition().blocks_movement)
	var great_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.great_wall")
	assert_not_null(great_def)
	if great_def == null:
		return
	assert_true(great_def.buildable, "Great Wall is a directly buildable Imperial tier")
	assert_almost_eq(great_def.max_health, 660.0, 0.01)
	assert_true(great_def.blocks_movement)
	assert_eq(great_def.get_cost(), {"wood": 0, "stone": 5, "gold": 3})
	assert_almost_eq(great_def.build_time_seconds, 4.0, 0.001)
	# Walls convert to gates (with a tower alternative); Great Wall -> Great Gate.
	assert_eq(world.get_upgrade_target_definition(wall.entity_id).building_id, &"building.reinforced_gate")
	assert_eq(world.get_upgrade_cost(wall.entity_id), {"wood": 9, "stone": 9, "gold": 3})
	assert_almost_eq(world.get_upgrade_time(wall.entity_id), 4.0, 0.001)
	assert_eq(
		world.can_upgrade_building(PLAYER, wall.entity_id),
		{"ok": true, "reason": &"ok", "target_id": &"building.reinforced_gate"},
		"Reinforced Gate is a Castle-age upgrade"
	)
	assert_false(world.is_building_unlocked(PLAYER, &"building.great_wall"), "Great Wall is Imperial-locked in Castle")
	assert_eq(world.can_build_building(PLAYER, &"building.great_wall", false).get("reason", &""), &"age_locked", "Castle cannot directly build Great Wall")
	# A second Reinforced Wall upgrades to Reinforced Gate in Castle.
	var wall2: BuildingEntity = _complete_building(world, PLAYER, &"building.reinforced_wall", camp.global_position)
	assert_not_null(wall2)
	if wall2 == null:
		return
	var castle_pop: Dictionary = world.get_population(PLAYER)
	_top_up(world, PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, wall2.entity_id), {"ok": true, "reason": &"ok"})
	world.advance(3.9)
	assert_true(wall2.is_upgrading(), "Reinforced Gate upgrade takes 4s")
	world.advance(0.2)
	assert_false(wall2.is_upgrading())
	assert_eq(wall2.get_definition().building_id, &"building.reinforced_gate")
	assert_true(wall2.get_definition().is_gate)
	assert_true(wall2.get_definition().blocks_movement)
	assert_eq(world.get_population(PLAYER), castle_pop, "Reinforced Wall and Gate keep pop +0")
	assert_eq(world.get_upgrade_target_definition(wall2.entity_id), null)
	_advance_age_public(world, PLAYER, 4)
	_top_up(world, PLAYER)
	var pop_before: Dictionary = world.get_population(PLAYER)
	assert_almost_eq(wall.get_max_health(), 420.0 * 1.15, 0.01, "Reinforced Wall rescales with Imperial 1.15")
	assert_true(world.is_building_unlocked(PLAYER, &"building.great_wall"), "Great Wall unlocks in Imperial")
	var great_wall: BuildingEntity = _complete_building(world, PLAYER, &"building.great_wall", camp.global_position)
	assert_not_null(great_wall)
	if great_wall == null:
		return
	assert_eq(great_wall.get_definition().building_id, &"building.great_wall")
	assert_almost_eq(great_wall.get_max_health(), 660.0 * 1.15, 0.01, "Great Wall 660 x Imperial 1.15")
	assert_almost_eq(great_wall.get_health(), great_wall.get_max_health(), 0.01, "completed Great Wall starts full")
	assert_true(great_wall.get_definition().blocks_movement)
	assert_eq(world.get_upgrade_target_definition(great_wall.entity_id).building_id, &"building.great_gate")
	assert_eq(world.get_upgrade_cost(great_wall.entity_id), {"wood": 10, "stone": 11, "gold": 4})
	assert_almost_eq(world.get_upgrade_time(great_wall.entity_id), 4.5, 0.001)
	_top_up(world, PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, great_wall.entity_id), {"ok": true, "reason": &"ok"})
	world.advance(4.4)
	assert_true(great_wall.is_upgrading(), "Great Gate upgrade takes 4.5s")
	world.advance(0.2)
	assert_false(great_wall.is_upgrading())
	assert_eq(great_wall.get_definition().building_id, &"building.great_gate")
	assert_true(great_wall.get_definition().is_gate)
	assert_true(great_wall.get_definition().blocks_movement)
	assert_eq(world.get_population(PLAYER), pop_before, "Great Wall and Great Gate keep pop +0")
	assert_eq(world.get_upgrade_target_definition(great_wall.entity_id), null)


func test_dock_shipyard_upgrade_preserves_water_and_income() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	_top_up(world, PLAYER)
	var dock_position: Vector3 = _find_dock_position(world)
	assert_true(is_finite(dock_position.x), "valid shoreline dock position")
	if not is_finite(dock_position.x):
		return
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var dock: BuildingEntity = _complete_building(world, PLAYER, &"building.dock", camp.global_position, dock_position)
	assert_not_null(dock)
	if dock == null:
		return
	var shipyard_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.shipyard")
	assert_not_null(shipyard_def)
	if shipyard_def == null:
		return
	assert_false(shipyard_def.buildable)
	assert_true(shipyard_def.requires_water)
	assert_eq(world.get_upgrade_target_definition(dock.entity_id).building_id, &"building.shipyard")
	assert_eq(world.get_upgrade_cost(dock.entity_id), {"wood": 110, "stone": 0, "gold": 20})
	assert_almost_eq(world.get_upgrade_time(dock.entity_id), 24.0, 0.001)
	var locked_res: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_upgrade_building(PLAYER, dock.entity_id), {"ok": false, "reason": &"age_locked", "target_id": &"building.shipyard"}, "Shipyard needs Castle")
	assert_eq(world.request_upgrade_building(PLAYER, dock.entity_id), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.get_player_resources(PLAYER), locked_res)
	_advance_age_public(world, PLAYER, 3)
	_top_up(world, PLAYER)
	var pop_before: Dictionary = world.get_population(PLAYER)
	var res_before: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, dock.entity_id), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(res_before["wood"]) - 110,
		"stone": int(res_before["stone"]) - 0,
		"gold": int(res_before["gold"]) - 20,
		"food": int(res_before["food"]),
	})
	world.advance(23.9)
	assert_true(dock.is_upgrading(), "Shipyard upgrade takes 24s")
	world.advance(0.2)
	assert_false(dock.is_upgrading())
	assert_eq(dock.get_definition().building_id, &"building.shipyard")
	assert_true(dock.get_definition().requires_water, "requires_water preserved on upgraded entity")
	assert_true(dock.get_definition().accepts_dropoff(&"food"))
	assert_almost_eq(dock.get_definition().income_food_per_second, 0.3, 0.0001)
	for ship_id: StringName in [
		&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship", &"unit.fire_ship", &"unit.flagship",
	]:
		assert_true(dock.get_definition().trains.has(ship_id), "Shipyard trains %s" % String(ship_id))
	assert_eq(int(world.get_population(PLAYER)["cap"]), int(pop_before["cap"]) + 2, "Shipyard pop +6 vs Dock +4")
	assert_eq(world.get_upgrade_target_definition(dock.entity_id), null)
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, dock.entity_id, &"unit.fishing_boat"), {"ok": true, "reason": &"ok"}, "Shipyard launches ships")
	assert_true(world.get_production_queue(dock.entity_id).has(&"unit.fishing_boat"))


func test_food_income_accumulates_stacks_and_stops() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var food_events: Array[int] = []
	var resource_events: Array = []
	world.food_changed.connect(func(player_id: int, food: int) -> void:
		if player_id == PLAYER:
			food_events.append(food))
	world.resources_changed.connect(func(player_id: int, wood: int, stone: int, gold: int) -> void:
		if player_id == PLAYER:
			resource_events.append([wood, stone, gold]))
	var food_base: int = int(world.get_player_resources(PLAYER)["food"])
	# _top_up adds 5000 food, then Feudal Age spends its 250 food cost once.
	assert_eq(food_base, STARTING_FOOD + 5000 - 250)
	# Unconstructed Farm site pays nothing.
	var site: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.farm", camp.global_position + Vector3(12.0, 0.0, 0.0), false
	) as BuildingEntity
	assert_not_null(site)
	if site == null:
		return
	assert_false(site.is_constructed())
	_simulate(world, 50.0, 5.0)
	assert_eq(int(world.get_player_resources(PLAYER)["food"]), food_base, "unconstructed farm pays nothing")
	# One constructed Farm with an own completed Field in its 8 m aura: 0.35/s -> +7 food over 20s.
	var farm1: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.farm", camp.global_position + Vector3(16.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(farm1)
	if farm1 == null:
		return
	# Field at (16, 3) is 3 m from Farm 1 and also inside Farm 2's eventual aura (5 m at x=20).
	var field_a: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.field", camp.global_position + Vector3(16.0, 0.0, 3.0), true
	) as BuildingEntity
	assert_not_null(field_a)
	food_events.clear()
	resource_events.clear()
	assert_almost_eq(float(world.get_economy_layers(PLAYER)["income"]["food_per_second"]), 0.35, 0.0001, "one Farm layer rate 0.35/s with own Field in aura")
	_simulate(world, 20.0, 5.0)
	var food_after_one: int = int(world.get_player_resources(PLAYER)["food"])
	assert_eq(food_after_one - food_base, 7, "Farm 0.35/s yields +7 food in 20s")
	assert_true(food_events.has(food_after_one), "food_changed emitted for food income")
	assert_false(resource_events.is_empty(), "resources_changed emitted for food income (inventory change)")
	# Second Farm stacks: 0.7/s -> +14 food over 20s.
	var farm2: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.farm", camp.global_position + Vector3(20.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(farm2)
	if farm2 == null:
		return
	var food_before_stack: int = int(world.get_player_resources(PLAYER)["food"])
	assert_almost_eq(float(world.get_economy_layers(PLAYER)["income"]["food_per_second"]), 0.7, 0.0001, "two Farms stack to 0.7/s")
	_simulate(world, 20.0, 5.0)
	var food_after_stack: int = int(world.get_player_resources(PLAYER)["food"])
	assert_eq(food_after_stack - food_before_stack, 14, "two Farms stack to +14 food in 20s")
	# Destroying one Farm leaves the other paying; destroying both stops income.
	var farm1_id: int = farm1.entity_id
	farm1.get_state().apply_damage(farm1.get_health() + 1000.0)
	assert_null(world.get_building_by_id(farm1_id), "destroyed farm removed")
	var food_before_partial: int = int(world.get_player_resources(PLAYER)["food"])
	assert_almost_eq(float(world.get_economy_layers(PLAYER)["income"]["food_per_second"]), 0.35, 0.0001, "destroyed Farm stops its share")
	_simulate(world, 20.0, 5.0)
	var food_after_partial: int = int(world.get_player_resources(PLAYER)["food"])
	assert_eq(food_after_partial - food_before_partial, 7, "one destroyed farm stops its share")
	farm2.get_state().apply_damage(farm2.get_health() + 1000.0)
	var food_before_stopped: int = int(world.get_player_resources(PLAYER)["food"])
	assert_almost_eq(float(world.get_economy_layers(PLAYER)["income"]["food_per_second"]), 0.0, 0.0001, "no food income without farms")
	_simulate(world, 20.0, 5.0)
	assert_eq(int(world.get_player_resources(PLAYER)["food"]), food_before_stopped, "both destroyed farms stop paying")
	# Mill 0.6/s (needs own Field in aura) and Shipyard 0.3/s (needs living Fishing Boat).
	var mill: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.mill", camp.global_position + Vector3(24.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(mill)
	if mill != null:
		assert_almost_eq(float(world.get_economy_layers(PLAYER)["income"]["food_per_second"]), 0.0, 0.0001, "Mill inactive without own Field in aura")
		var mill_field: BuildingEntity = world.call(
			"_spawn_building", PLAYER, &"building.field", camp.global_position + Vector3(24.0, 0.0, 3.0), true
		) as BuildingEntity
		assert_not_null(mill_field)
		var before_mill: int = int(world.get_player_resources(PLAYER)["food"])
		assert_almost_eq(float(world.get_economy_layers(PLAYER)["income"]["food_per_second"]), 0.6, 0.0001, "Mill layer rate 0.6/s")
		world.advance(10.0)
		assert_eq(int(world.get_player_resources(PLAYER)["food"]) - before_mill, 6, "Mill 0.6/s yields +6 food in 10s")
		mill.get_state().apply_damage(mill.get_health() + 1000.0)
	var shipyard: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.shipyard", camp.global_position + Vector3(28.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(shipyard)
	if shipyard != null:
		assert_almost_eq(float(world.get_economy_layers(PLAYER)["income"]["food_per_second"]), 0.0, 0.0001, "Shipyard inactive without living Fishing Boat")
		var water: Vector2 = world.get_map_definition().water_center
		var boat: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.fishing_boat", Vector3(water.x, 0.0, water.y)) as SkirmishUnitEntity
		assert_not_null(boat)
		var before_shipyard: int = int(world.get_player_resources(PLAYER)["food"])
		assert_almost_eq(float(world.get_economy_layers(PLAYER)["income"]["food_per_second"]), 0.3, 0.0001, "Shipyard layer rate 0.3/s")
		world.advance(10.0)
		assert_eq(int(world.get_player_resources(PLAYER)["food"]) - before_shipyard, 3, "Shipyard 0.3/s yields +3 food in 10s")
		shipyard.get_state().apply_damage(shipyard.get_health() + 1000.0)
	# Fractional accumulator: 0.35/s banks the first whole food on the third 1s tick.
	var farm3: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.farm", camp.global_position + Vector3(32.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(farm3)
	if farm3 != null:
		assert_not_null(world.call(
			"_spawn_building", PLAYER, &"building.field", camp.global_position + Vector3(32.0, 0.0, 3.0), true
		))
		var before_frac: int = int(world.get_player_resources(PLAYER)["food"])
		world.advance(1.0)
		assert_eq(int(world.get_player_resources(PLAYER)["food"]) - before_frac, 0, "0.35 food stays fractional")
		world.advance(1.0)
		assert_eq(int(world.get_player_resources(PLAYER)["food"]) - before_frac, 0, "0.70 food stays fractional")
		world.advance(1.0)
		assert_eq(int(world.get_player_resources(PLAYER)["food"]) - before_frac, 1, "1.05 food banks one whole food")
		farm3.get_state().apply_damage(farm3.get_health() + 1000.0)


func test_food_cost_training_reject_and_succeed_atomically() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 3)
	var foundry: BuildingEntity = _ensure_building(world, PLAYER, &"building.siege_foundry")
	assert_not_null(foundry)
	if foundry == null:
		return
	# Bombard is wood+gold now (90 wood, 65 gold, no food): short wood rejects atomically.
	_set_resources(world, PLAYER, 89, 500, 500, 0)
	var short_before: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_train(PLAYER, foundry.entity_id, &"unit.bombard"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), short_before, "wood-short Bombard spends nothing")
	assert_true(world.get_production_queue(foundry.entity_id).is_empty(), "wood-short Bombard queues nothing")
	_set_resources(world, PLAYER, 90, 500, 500, 0)
	assert_eq(world.request_train(PLAYER, foundry.entity_id, &"unit.bombard"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 0, "stone": 500, "gold": 435, "food": 0}, "Bombard deducts wood+gold")
	assert_eq(world.get_production_queue(foundry.entity_id), [&"unit.bombard"] as Array[StringName])
	_advance_age_public(world, PLAYER, 4)
	var command_post: BuildingEntity = _ensure_building(world, PLAYER, &"building.command_post")
	assert_not_null(command_post)
	if command_post == null:
		return
	# Warlord costs 100 gold + 100 food: 99 food rejects without spending.
	_set_resources(world, PLAYER, 500, 500, 500, 99)
	var food_events: Array[int] = []
	world.food_changed.connect(func(player_id: int, food: int) -> void:
		if player_id == PLAYER:
			food_events.append(food))
	var short_warlord: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_train(PLAYER, command_post.entity_id, &"unit.warlord"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), short_warlord, "food-short Warlord spends nothing")
	assert_true(world.get_production_queue(command_post.entity_id).is_empty())
	food_events.clear()
	_set_resources(world, PLAYER, 500, 500, 500, 100)
	assert_eq(world.request_train(PLAYER, command_post.entity_id, &"unit.warlord"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 400, "food": 0}, "Warlord deducts gold+food")
	assert_true(food_events.has(0), "food_changed emitted when Warlord training spends food")
	assert_eq(world.get_production_queue(command_post.entity_id), [&"unit.warlord"] as Array[StringName])


func test_wave2_age_gating_matrix() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var locked_spot: Vector3 = camp.global_position + Vector3(7.0, 0.0, 0.0)
	# Outpost: every wave-2 unit is locked; buildable wave-2 buildings reject as
	# age_locked and upgrade-only targets reject as not_buildable.
	for unit_id: StringName in W2_UNIT_IDS:
		assert_false(world.is_unit_unlocked(PLAYER, unit_id), "%s locked in Outpost" % String(unit_id))
	for row: Dictionary in W2_BUILDINGS:
		var building_id: StringName = row["id"] as StringName
		if not bool(row["buildable"]):
			assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, building_id, locked_spot, false), false, &"not_buildable"))
			continue
		assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, building_id, locked_spot, false), false, &"age_locked"), "%s locked in Outpost" % String(building_id))
		var before_locked: Dictionary = world.get_player_resources(PLAYER)
		var build_count: int = world.get_buildings(PLAYER).size()
		assert_eq(world.request_build(PLAYER, _worker_ids(world, PLAYER), building_id, locked_spot), {"ok": false, "reason": &"age_locked", "building": null})
		assert_eq(world.get_player_resources(PLAYER), before_locked)
		assert_eq(world.get_buildings(PLAYER).size(), build_count)
	# Feudal: unlock Feudal units/buildings and train the three Feudal units.
	_advance_age_public(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	# Outrider is a Veteran Stable (Tier II) unit; upgrade the Feudal stable first.
	var feudal_stable: BuildingEntity = _ensure_building(world, PLAYER, &"building.stable")
	assert_not_null(feudal_stable, "Feudal stable exists")
	if feudal_stable != null:
		_upgrade_in_place(world, PLAYER, feudal_stable, &"building.stable_veteran")
	for unit_id: StringName in [&"unit.hunter", &"unit.axeman", &"unit.outrider"]:
		assert_true(world.is_unit_unlocked(PLAYER, unit_id), "%s unlocked in Feudal" % String(unit_id))
		var row: Dictionary = _unit_row(unit_id)
		var trainer_base: StringName = row["trainer"] as StringName
		var trainer: BuildingEntity = _trainer_for_unit(world, PLAYER, trainer_base, unit_id)
		if trainer == null:
			_ensure_building(world, PLAYER, trainer_base)
			trainer = _trainer_for_unit(world, PLAYER, trainer_base, unit_id)
		assert_not_null(trainer, "trainer for %s" % String(unit_id))
		if trainer == null:
			continue
		assert_true(world.get_units_for_building(trainer.entity_id).has(unit_id), "get_units_for_building includes %s" % String(unit_id))
		_top_up(world, PLAYER)
		assert_eq(world.request_train(PLAYER, trainer.entity_id, unit_id), {"ok": true, "reason": &"ok"}, "train %s in Feudal" % String(unit_id))
		assert_true(world.get_production_queue(trainer.entity_id).has(unit_id))
	for building_id: StringName in [&"building.farm", &"building.hunting_lodge"]:
		assert_true(world.is_building_unlocked(PLAYER, building_id), "%s unlocked in Feudal" % String(building_id))
		var open_pos: Vector3 = _find_open_position(world, PLAYER, building_id, camp.global_position)
		assert_true(is_finite(open_pos.x), "open position for %s" % String(building_id))
	assert_false(world.is_building_unlocked(PLAYER, &"building.grand_armory"))
	assert_false(world.is_building_unlocked(PLAYER, &"building.monastery"))
	for row: Dictionary in W2_UNITS:
		var unit_id: StringName = row["id"] as StringName
		if row["age"] as StringName != &"age.feudal":
			assert_false(world.is_unit_unlocked(PLAYER, unit_id), "%s still locked in Feudal" % String(unit_id))
	# Feudal trainers reject Castle-locked recruits without spending. Lancer is
	# on the Veteran Stable roster (Castle-locked); Dragoon is Elite-only, so the
	# tier gate rejects it first with cannot_train.
	var feudal_lock_checks: Array = [
		[&"building.barracks", &"unit.axeman", true, &"age_locked"],
		[&"building.stable", &"unit.lancer", false, &"age_locked"],
		[&"building.workshop", &"unit.scorpion", false, &"age_locked"],
		[&"building.tavern", &"unit.assassin", false, &"age_locked"],
	]
	for entry: Array in feudal_lock_checks:
		var trainer_base: StringName = entry[0] as StringName
		var unit_id: StringName = entry[1] as StringName
		var producer: BuildingEntity = _trainer_for_unit(world, PLAYER, trainer_base, unit_id)
		if producer == null:
			_ensure_building(world, PLAYER, trainer_base)
			producer = _trainer_for_unit(world, PLAYER, trainer_base, unit_id)
		assert_not_null(producer)
		if producer == null:
			continue
		if bool(entry[2]):
			continue
		_top_up(world, PLAYER)
		var before_reject: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_train(PLAYER, producer.entity_id, unit_id), {"ok": false, "reason": entry[3] as StringName}, "%s locked in Feudal" % String(unit_id))
		assert_eq(world.get_player_resources(PLAYER), before_reject, "locked train spends nothing")
		assert_false(world.get_production_queue(producer.entity_id).has(unit_id))
	var veteran_stable: BuildingEntity = _first_family_building(world, PLAYER, &"building.stable")
	assert_not_null(veteran_stable)
	if veteran_stable != null:
		_top_up(world, PLAYER)
		var before_dragoon: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_train(PLAYER, veteran_stable.entity_id, &"unit.dragoon"), {"ok": false, "reason": &"cannot_train"}, "dragoon is Elite Stable only")
		assert_eq(world.get_player_resources(PLAYER), before_dragoon)
	# Castle: unlock Castle units/buildings; train all eight Castle units.
	_advance_age_public(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	# Dragoon is Elite Stable (Tier III, Castle-unlocked): upgrade the Veteran
	# Stable so the Castle age-lock check below tests the age gate, not the tier gate.
	var castle_stable: BuildingEntity = _first_family_building(world, PLAYER, &"building.stable")
	assert_not_null(castle_stable)
	if castle_stable != null:
		_upgrade_in_place(world, PLAYER, castle_stable, &"building.stable_elite")
	var castle_units: Array[StringName] = [
		&"unit.foot_knight", &"unit.templar", &"unit.cataphract", &"unit.monk",
		&"unit.war_priest", &"unit.scorpion", &"unit.bombard", &"unit.assassin",
	]
	for unit_id: StringName in castle_units:
		assert_true(world.is_unit_unlocked(PLAYER, unit_id), "%s unlocked in Castle" % String(unit_id))
		var row: Dictionary = _unit_row(unit_id)
		var trainer: BuildingEntity = _ensure_building(world, PLAYER, row["trainer"] as StringName)
		assert_not_null(trainer, "trainer for %s" % String(unit_id))
		if trainer == null:
			continue
		_top_up(world, PLAYER)
		assert_eq(world.request_train(PLAYER, trainer.entity_id, unit_id), {"ok": true, "reason": &"ok"}, "train %s in Castle" % String(unit_id))
		assert_true(world.get_production_queue(trainer.entity_id).has(unit_id))
	for building_id: StringName in [&"building.grand_armory", &"building.monastery"]:
		assert_true(world.is_building_unlocked(PLAYER, building_id), "%s unlocked in Castle" % String(building_id))
	for unit_id: StringName in [&"unit.archmage", &"unit.dragoon", &"unit.legionnaire", &"unit.warlord"]:
		assert_false(world.is_unit_unlocked(PLAYER, unit_id), "%s still locked in Castle" % String(unit_id))
		var trainer_id: StringName = _unit_row(unit_id)["trainer"] as StringName
		var trainer: BuildingEntity = _trainer_for_unit(world, PLAYER, trainer_id, unit_id)
		if trainer == null:
			_ensure_building(world, PLAYER, trainer_id)
			trainer = _trainer_for_unit(world, PLAYER, trainer_id, unit_id)
		assert_not_null(trainer)
		if trainer == null:
			continue
		_top_up(world, PLAYER)
		var before_imperial: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_train(PLAYER, trainer.entity_id, unit_id), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before_imperial)
		assert_false(world.get_production_queue(trainer.entity_id).has(unit_id))
	# Imperial: unlock remaining units/buildings and train the four Imperial units.
	_advance_age_public(world, PLAYER, 4)
	assert_eq(world.get_current_age(PLAYER), &"age.imperial")
	assert_true(world.is_building_unlocked(PLAYER, &"building.bazaar"))
	assert_true(world.is_building_unlocked(PLAYER, &"building.great_wall"))
	for unit_id: StringName in [&"unit.archmage", &"unit.dragoon", &"unit.legionnaire", &"unit.warlord"]:
		assert_true(world.is_unit_unlocked(PLAYER, unit_id), "%s unlocked in Imperial" % String(unit_id))
		var row: Dictionary = _unit_row(unit_id)
		var trainer_base: StringName = row["trainer"] as StringName
		var trainer: BuildingEntity = _trainer_for_unit(world, PLAYER, trainer_base, unit_id)
		if trainer == null:
			_ensure_building(world, PLAYER, trainer_base)
			trainer = _trainer_for_unit(world, PLAYER, trainer_base, unit_id)
		assert_not_null(trainer)
		if trainer == null:
			continue
		_top_up(world, PLAYER)
		var food_before: int = int(world.get_player_resources(PLAYER)["food"])
		assert_eq(world.request_train(PLAYER, trainer.entity_id, unit_id), {"ok": true, "reason": &"ok"}, "train %s in Imperial" % String(unit_id))
		var food_after: int = int(world.get_player_resources(PLAYER)["food"])
		assert_eq(food_before - food_after, int(row["food"]), "food spent on %s" % String(unit_id))
	assert_true(world.get_unlocked_unit_ids(PLAYER).size() >= 54, "Imperial unlocks full shared roster")
	assert_true(world.get_unlocked_building_ids(PLAYER).size() >= 29, "Imperial unlocks full shared buildings")


func test_wave2_ai_deterministic_run() -> void:
	var max_ticks: int = 12000
	var world: SkirmishWorld = await _create_world(true)
	_town_center(world, PLAYER).get_state().upgrade_max_health(10000000.0)
	var inventory: ResourceInventory = world.get_economy()[ENEMY] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 50000)
	var wave2_buildings_built: Array[StringName] = []
	var wave2_units_trained: Array[StringName] = []
	var feudal_tick: int = -1
	world.building_completed.connect(func(building: BuildingEntity) -> void:
		if building.owner_player_id == ENEMY and building.definition != null:
			var building_id: StringName = building.definition.building_id
			if (building_id == &"building.farm" or building_id == &"building.hunting_lodge") and not wave2_buildings_built.has(building_id):
				wave2_buildings_built.append(building_id))
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == ENEMY and unit.definition != null:
			var unit_id: StringName = unit.definition.unit_id
			if W2_UNIT_IDS.has(unit_id) and not wave2_units_trained.has(unit_id):
				wave2_units_trained.append(unit_id))
	var ticks: int = 0
	while ticks < max_ticks and not world.is_match_over():
		world.advance(0.1)
		ticks += 1
		if feudal_tick < 0 and world.get_current_age(ENEMY) == &"age.feudal":
			feudal_tick = ticks
		if feudal_tick > 0 and not wave2_buildings_built.is_empty() and not wave2_units_trained.is_empty():
			break
	assert_greater(float(feudal_tick), 0.0, "AI reached Feudal in bounded run")
	assert_less_equal(float(feudal_tick) * 0.1, 120.0, "AI reached Feudal within 120s")
	assert_true(not wave2_buildings_built.is_empty(), "AI built farm or hunting_lodge in bounded run, got %s" % str(wave2_buildings_built))
	assert_true(not wave2_units_trained.is_empty(), "AI trained a wave-2 unit in bounded run, got %s" % str(wave2_units_trained))
	assert_true(ticks < max_ticks, "wave-2 AI milestones reached within %ds" % (max_ticks / 10))
	assert_false(world.is_match_over(), "bounded deterministic run stays live")
	var first_summary: Dictionary = _ai_summary(world)
	var world2: SkirmishWorld = await _create_world(true)
	_town_center(world2, PLAYER).get_state().upgrade_max_health(10000000.0)
	var inventory2: ResourceInventory = world2.get_economy()[ENEMY] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory2.add(kind, 50000)
	for _tick: int in range(ticks):
		world2.advance(0.1)
	assert_eq(_ai_summary(world2), first_summary, "wave-2 AI progression is deterministic")


func _ai_summary(world: SkirmishWorld) -> Dictionary:
	var building_ids: Array[StringName] = []
	for building: BuildingEntity in world.get_buildings(ENEMY):
		if building.definition != null:
			building_ids.append(building.definition.building_id)
	building_ids.sort()
	var unit_ids: Array[StringName] = []
	for unit: SkirmishUnitEntity in world.get_units(ENEMY):
		if unit.definition != null:
			unit_ids.append(unit.definition.unit_id)
	unit_ids.sort()
	return {
		"age": world.get_current_age(ENEMY),
		"researched": world.get_researched_technologies(ENEMY),
		"units": unit_ids,
		"buildings": building_ids,
		"resources": world.get_player_resources(ENEMY),
	}
