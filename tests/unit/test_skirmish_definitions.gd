extends "res://tests/framework/test_case.gd"
## Unit tests for skirmish data definitions and authored .tres content.

const UNIT_IDS: Array[StringName] = [
	&"unit.worker", &"unit.militia", &"unit.swordsman", &"unit.spearman",
	&"unit.archer", &"unit.crossbowman", &"unit.cavalry", &"unit.catapult", &"unit.healer",
]
const NEW_UNIT_IDS: Array[StringName] = [
	&"unit.man_at_arms", &"unit.halberdier", &"unit.berserker", &"unit.skirmisher",
	&"unit.longbowman", &"unit.scout", &"unit.lancer", &"unit.war_hound",
	&"unit.ballista", &"unit.banner_bearer",
]
const BUILDING_IDS: Array[StringName] = [
	&"building.town_center", &"building.campfire", &"building.house", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.workshop",
	&"building.watchtower", &"building.blacksmith", &"building.healing_shrine",
]
const NEW_BUILDING_IDS: Array[StringName] = [
	&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall",
	&"building.great_wall", &"building.wooden_gate", &"building.stone_gate",
	&"building.reinforced_gate", &"building.great_gate",
	&"building.guard_tower", &"building.ballista_tower",
]


func test_unit_definition_validation_rejects_bad_values() -> void:
	var definition := UnitDefinition.new()
	assert_false(definition.is_valid(), "empty definition must be invalid")
	assert_greater(float(definition.validate().size()), 0.0)
	definition.unit_id = &"unit.test"
	definition.display_name = "Test"
	definition.role = &"infantry"
	definition.model_key = &"unit.test"
	assert_true(definition.is_valid(), "valid definition errors: %s" % str(definition.validate()))
	definition.role = &"wizard"
	assert_false(definition.is_valid(), "unknown role must be rejected")
	definition.role = &"worker"
	assert_false(definition.is_valid(), "worker without gather stats must be rejected")
	definition.gather_rate = 1.0
	definition.carry_capacity = 5
	definition.build_power = 1.0
	assert_true(definition.is_valid())
	definition.wood_cost = -1
	assert_false(definition.is_valid(), "negative cost must be rejected")
	definition.wood_cost = 10
	definition.attack_interval = 0.0
	assert_false(definition.is_valid(), "zero attack interval must be rejected")
	definition.attack_interval = 1.0
	assert_true(definition.is_worker())
	assert_eq(definition.get_cost(), {"wood": 10, "stone": 0, "gold": 0})


func test_building_definition_validation_and_dropoff() -> void:
	var definition := BuildingDefinition.new()
	assert_false(definition.is_valid(), "empty definition must be invalid")
	definition.building_id = &"building.test"
	definition.display_name = "Test"
	definition.model_key = &"building.test"
	assert_false(definition.is_valid(), "empty role_summary must be rejected")
	definition.role_summary = "Test role."
	assert_true(definition.is_valid(), "valid definition errors: %s" % str(definition.validate()))
	definition.footprint = Vector2(0.0, 2.0)
	assert_false(definition.is_valid(), "zero footprint axis must be rejected")
	definition.footprint = Vector2(2.2, 2.2)
	definition.dropoff_kinds = [&"wood", &"gems"]
	assert_false(definition.is_valid(), "unsupported dropoff kind must be rejected")
	definition.dropoff_kinds = [&"wood", &"stone", &"gold"]
	assert_true(definition.accepts_dropoff(&"wood"))
	assert_false(definition.accepts_dropoff(&"food"))
	assert_almost_eq(definition.get_footprint_radius(), 1.1)
	definition.footprint = Vector2(2.4, 2.4)
	assert_false(definition.is_valid(), "non-tile-multiple footprint must be rejected")
	definition.footprint = Vector2(2.2, 2.2)
	definition.attack_damage = 14.0
	definition.attack_range = 0.0
	assert_false(definition.is_valid(), "attacking building needs range")
	definition.attack_range = 8.0
	assert_true(definition.is_valid())
	assert_eq(definition.get_cost(), {"wood": 0, "stone": 0, "gold": 0})


func test_registry_loads_all_nineteen_units_with_contract_stats() -> void:
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	assert_eq(units.size(), 69)
	for unit_id: StringName in NEW_UNIT_IDS:
		assert_true(units.has(unit_id), "missing new unit %s" % String(unit_id))
		assert_true(SkirmishContentRegistry.UNIT_FILES.has(unit_id), "registry path missing for %s" % String(unit_id))
		var new_def: UnitDefinition = units.get(unit_id) as UnitDefinition
		if new_def == null:
			continue
		assert_true(new_def.is_valid(), "%s invalid: %s" % [String(unit_id), str(new_def.validate())])
		assert_eq(new_def.unit_id, unit_id)
		assert_eq(new_def.model_key, unit_id)
		assert_almost_eq(new_def.gather_rate, 0.0)
		assert_eq(new_def.carry_capacity, 0)
		assert_almost_eq(new_def.build_power, 0.0)
		assert_eq(new_def.stone_cost, 0)
		assert_false(new_def.is_worker())
	for unit_id: StringName in UNIT_IDS:
		var definition: UnitDefinition = units.get(unit_id)
		assert_not_null(definition, "missing unit %s" % String(unit_id))
		if definition == null:
			continue
		assert_true(definition.is_valid(), "%s invalid: %s" % [String(unit_id), str(definition.validate())])
		assert_eq(definition.unit_id, unit_id)
		assert_eq(definition.model_key, unit_id)
		assert_eq(definition.population_cost, 1)
	var worker: UnitDefinition = units[&"unit.worker"]
	assert_true(worker.is_worker())
	assert_eq(worker.role, &"worker")
	assert_almost_eq(worker.gather_rate, 0.8)
	assert_eq(worker.carry_capacity, 10)
	assert_almost_eq(worker.build_power, 1.0)
	assert_eq(worker.wood_cost, 50)
	assert_greater(worker.attack_damage, 0.0)
	var militia: UnitDefinition = units[&"unit.militia"]
	assert_almost_eq(militia.max_health, 60.0)
	assert_almost_eq(militia.attack_damage, 11.0)
	assert_almost_eq(militia.attack_range, 1.6)
	assert_almost_eq(militia.attack_interval, 1.1)
	assert_almost_eq(militia.train_time_seconds, 11.0)
	assert_eq(militia.get_cost(), {"wood": 0, "stone": 0, "gold": 15, "food": 40})
	var archer: UnitDefinition = units[&"unit.archer"]
	assert_almost_eq(archer.attack_range, 7.0)
	assert_almost_eq(archer.attack_interval, 1.4)
	assert_eq(archer.role, &"ranged")
	var cavalry: UnitDefinition = units[&"unit.cavalry"]
	assert_almost_eq(cavalry.move_speed, 6.0)
	assert_eq(cavalry.role, &"cavalry")
	var catapult: UnitDefinition = units[&"unit.catapult"]
	assert_almost_eq(catapult.attack_damage, 45.0)
	assert_almost_eq(catapult.attack_range, 9.0)
	assert_almost_eq(catapult.attack_interval, 3.5)
	assert_almost_eq(catapult.move_speed, 2.6)
	assert_eq(catapult.role, &"siege")
	var healer: UnitDefinition = units[&"unit.healer"]
	assert_eq(healer.role, &"support")
	assert_almost_eq(healer.max_health, 70.0)


func test_registry_loads_all_nine_buildings_with_contract_stats() -> void:
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	assert_eq(buildings.size(), 47)
	for building_id: StringName in BUILDING_IDS:
		var definition: BuildingDefinition = buildings.get(building_id)
		assert_not_null(definition, "missing building %s" % String(building_id))
		if definition == null:
			continue
		assert_true(definition.is_valid(), "%s invalid: %s" % [String(building_id), str(definition.validate())])
		assert_eq(definition.building_id, building_id)
		assert_eq(definition.model_key, building_id)
		if building_id == &"building.town_center":
			assert_true(is_equal_approx(definition.footprint.x, 4.4) and is_equal_approx(definition.footprint.y, 4.4), "town center footprint 4.4 x 4.4")
		elif building_id == &"building.campfire":
			assert_true(is_equal_approx(definition.footprint.x, 2.2) and is_equal_approx(definition.footprint.y, 2.2), "campfire footprint 2.2 x 2.2")
		else:
			assert_true(definition.footprint.x >= 2.2 and definition.footprint.x <= 3.3)
			assert_true(definition.footprint.y >= 2.2 and definition.footprint.y <= 3.3)
	# Settlement heart: Town Center is the root, trains workers, hosts ages and
	# accepts every resource; Campfire is only a cheap forward rest/heal outpost.
	var town_center: BuildingDefinition = buildings[&"building.town_center"]
	assert_almost_eq(town_center.max_health, 1500.0)
	assert_eq(town_center.get_cost(), {"wood": 275, "stone": 0, "gold": 0})
	assert_almost_eq(town_center.build_time_seconds, 60.0)
	assert_eq(town_center.population_bonus, 15)
	assert_almost_eq(town_center.vision_range, 15.0)
	assert_almost_eq(town_center.heal_per_second, 0.0)
	assert_eq(town_center.aura_ability_id, &"")
	assert_true(town_center.accepts_dropoff(&"wood"))
	assert_true(town_center.accepts_dropoff(&"stone"))
	assert_true(town_center.accepts_dropoff(&"gold"))
	assert_true(town_center.accepts_dropoff(&"food"))
	assert_eq(town_center.trains, [&"unit.worker"] as Array[StringName])
	assert_true(town_center.prerequisite_buildings.is_empty(), "Town Center is the settlement root")
	assert_true(town_center.buildable)
	var campfire: BuildingDefinition = buildings[&"building.campfire"]
	assert_almost_eq(campfire.max_health, 200.0)
	assert_eq(campfire.get_cost(), {"wood": 25, "stone": 0, "gold": 0})
	assert_almost_eq(campfire.build_time_seconds, 8.0)
	assert_eq(campfire.population_bonus, 0)
	assert_almost_eq(campfire.vision_range, 14.0)
	assert_almost_eq(campfire.heal_per_second, 3.0)
	assert_eq(campfire.aura_ability_id, &"ability.campfire_warmth")
	assert_eq(campfire.prerequisite_buildings, [&"building.town_center"] as Array[StringName])
	assert_true(campfire.dropoff_kinds.is_empty(), "Campfire has no drop-off")
	assert_true(campfire.trains.is_empty(), "Campfire has no production")
	assert_true(campfire.buildable)
	var barracks: BuildingDefinition = buildings[&"building.barracks"]
	assert_eq(barracks.get_cost(), {"wood": 80, "stone": 0, "gold": 0})
	assert_eq(barracks.trains, [
		&"unit.militia", &"unit.spearman", &"unit.axeman",
	] as Array[StringName], "Tier I barracks trains only its basic melee roster")
	assert_eq(barracks.upgrades_to, &"building.barracks_veteran")
	assert_eq((buildings[&"building.barracks_veteran"] as BuildingDefinition).trains, [
		&"unit.militia", &"unit.spearman", &"unit.axeman",
		&"unit.swordsman", &"unit.pikeman", &"unit.berserker",
	] as Array[StringName])
	assert_eq((buildings[&"building.barracks_elite"] as BuildingDefinition).trains, [
		&"unit.militia", &"unit.spearman", &"unit.axeman",
		&"unit.swordsman", &"unit.pikeman", &"unit.berserker",
		&"unit.man_at_arms", &"unit.halberdier",
	] as Array[StringName])
	var range_def: BuildingDefinition = buildings[&"building.archery_range"]
	assert_eq(range_def.trains, [
		&"unit.archer", &"unit.slinger", &"unit.skirmisher",
	] as Array[StringName], "Tier I archery range trains only its basic ranged roster")
	assert_eq(range_def.upgrades_to, &"building.archery_range_veteran")
	assert_eq((buildings[&"building.archery_range_veteran"] as BuildingDefinition).trains, [
		&"unit.archer", &"unit.slinger", &"unit.skirmisher", &"unit.crossbowman",
	] as Array[StringName])
	assert_eq((buildings[&"building.stable"] as BuildingDefinition).trains, [
		&"unit.scout", &"unit.war_hound", &"unit.cavalry",
	] as Array[StringName], "Tier I stable trains only its basic mounted roster")
	assert_eq((buildings[&"building.stable"] as BuildingDefinition).upgrades_to, &"building.stable_veteran")
	assert_eq((buildings[&"building.workshop"] as BuildingDefinition).trains, [
		&"unit.catapult", &"unit.ballista", &"unit.scorpion",
	] as Array[StringName])
	assert_eq((buildings[&"building.healing_shrine"] as BuildingDefinition).trains, [
		&"unit.healer", &"unit.banner_bearer",
	] as Array[StringName])
	assert_true((buildings[&"building.resource_camp"] as BuildingDefinition).trains.is_empty())
	assert_true((buildings[&"building.watchtower"] as BuildingDefinition).trains.is_empty())
	assert_true((buildings[&"building.blacksmith"] as BuildingDefinition).trains.is_empty())
	for building_id: StringName in BUILDING_IDS:
		var building_def: BuildingDefinition = buildings[building_id] as BuildingDefinition
		for unit_id: StringName in building_def.trains:
			assert_not_null(units.get(unit_id), "%s trains unknown unit %s" % [String(building_id), String(unit_id)])
			assert_false(
				(units.get(unit_id) as UnitDefinition).is_worker()
				and building_id != &"building.town_center" and building_id != &"building.dock",
				"only Town Center and Dock train workers"
			)
	var tower: BuildingDefinition = buildings[&"building.watchtower"]
	assert_almost_eq(tower.attack_damage, 14.0)
	assert_almost_eq(tower.attack_range, 8.0)
	assert_almost_eq(tower.attack_interval, 1.2)
	var shrine: BuildingDefinition = buildings[&"building.healing_shrine"]
	assert_almost_eq(shrine.heal_per_second, 4.0)
	assert_eq(shrine.get_cost(), {"wood": 60, "stone": 0, "gold": 25})
	# Distinctness: Resource Camp drops raw materials only; Monastery has no heal aura.
	var resource_camp: BuildingDefinition = buildings[&"building.resource_camp"]
	assert_eq(resource_camp.dropoff_kinds, [&"wood", &"stone", &"gold"] as Array[StringName])
	assert_false(resource_camp.accepts_dropoff(&"food"))
	assert_true(town_center.accepts_dropoff(&"food"))
	assert_false(campfire.accepts_dropoff(&"food"))
	assert_almost_eq((buildings[&"building.monastery"] as BuildingDefinition).heal_per_second, 0.0)
	var workshop: BuildingDefinition = buildings[&"building.workshop"]
	assert_eq(workshop.get_cost(), {"wood": 90, "stone": 0, "gold": 0})


## Expected new roster rows: id -> [name, role, hp, speed, dmg, range, interval, wood, stone, gold, food, train_s, pop]
const NEW_UNIT_TABLE: Dictionary = {
	&"unit.man_at_arms": ["Man-at-Arms", &"infantry", 150.0, 4.0, 20.0, 1.8, 1.3, 0, 0, 25, 55, 15.0, 2],
	&"unit.halberdier": ["Halberdier", &"infantry", 115.0, 4.5, 20.0, 2.7, 1.35, 30, 0, 0, 45, 16.0, 1],
	&"unit.berserker": ["Berserker", &"infantry", 90.0, 5.5, 22.0, 1.6, 0.8, 0, 0, 35, 45, 14.0, 1],
	&"unit.skirmisher": ["Skirmisher", &"ranged", 60.0, 5.6, 10.0, 5.2, 1.05, 30, 0, 0, 30, 10.0, 1],
	&"unit.longbowman": ["Longbowman", &"ranged", 65.0, 4.1, 17.0, 9.5, 2.0, 25, 0, 30, 0, 15.0, 1],
	&"unit.scout": ["Scout", &"cavalry", 85.0, 7.2, 10.0, 1.8, 0.9, 0, 0, 0, 50, 12.0, 1],
	&"unit.lancer": ["Lancer", &"cavalry", 175.0, 5.7, 24.0, 2.2, 1.4, 0, 0, 35, 50, 20.0, 2],
	&"unit.war_hound": ["War Hound", &"infantry", 45.0, 7.6, 8.0, 1.4, 0.7, 10, 0, 0, 40, 9.0, 1],
	&"unit.ballista": ["Ballista", &"siege", 130.0, 2.4, 55.0, 10.0, 3.2, 70, 0, 45, 0, 24.0, 2],
	&"unit.banner_bearer": ["Banner Bearer", &"support", 75.0, 4.6, 8.0, 1.6, 1.2, 0, 0, 15, 30, 13.0, 1],
}


func test_new_roster_units_match_contract_stats() -> void:
	for unit_id: StringName in NEW_UNIT_IDS:
		var row: Array = NEW_UNIT_TABLE[unit_id]
		var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
		assert_not_null(definition, "missing %s" % String(unit_id))
		if definition == null:
			continue
		assert_eq(definition.display_name, String(row[0]), "%s name" % String(unit_id))
		assert_eq(definition.role, row[1] as StringName, "%s role" % String(unit_id))
		assert_almost_eq(definition.max_health, float(row[2]), 0.001, "%s hp" % String(unit_id))
		assert_almost_eq(definition.move_speed, float(row[3]), 0.001, "%s speed" % String(unit_id))
		assert_almost_eq(definition.attack_damage, float(row[4]), 0.001, "%s dmg" % String(unit_id))
		assert_almost_eq(definition.attack_range, float(row[5]), 0.001, "%s range" % String(unit_id))
		assert_almost_eq(definition.attack_interval, float(row[6]), 0.001, "%s interval" % String(unit_id))
		var expected_cost: Dictionary = {"wood": int(row[7]), "stone": int(row[8]), "gold": int(row[9])}
		if int(row[10]) > 0:
			expected_cost["food"] = int(row[10])
		assert_eq(definition.get_cost(), expected_cost, "%s cost" % String(unit_id))
		assert_almost_eq(definition.train_time_seconds, float(row[11]), 0.001, "%s train time" % String(unit_id))
		assert_eq(definition.population_cost, int(row[12]), "%s pop" % String(unit_id))


func test_fortification_buildings_match_contract_stats() -> void:
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	for building_id: StringName in NEW_BUILDING_IDS:
		var definition: BuildingDefinition = buildings.get(building_id) as BuildingDefinition
		assert_not_null(definition, "missing building %s" % String(building_id))
		if definition == null:
			continue
		assert_true(definition.is_valid(), "%s invalid: %s" % [String(building_id), str(definition.validate())])
		assert_eq(definition.building_id, building_id)
		assert_eq(definition.model_key, building_id)
		assert_true(definition.trains.is_empty())
		assert_true(definition.dropoff_kinds.is_empty())
		assert_almost_eq(definition.heal_per_second, 0.0)
	var wooden: BuildingDefinition = buildings[&"building.wooden_wall"]
	assert_eq(wooden.display_name, "Wooden Wall")
	assert_almost_eq(wooden.max_health, 120.0)
	assert_eq(wooden.footprint, Vector2(1.1, 1.1))
	assert_eq(wooden.get_cost(), {"wood": 2, "stone": 0, "gold": 0})
	assert_almost_eq(wooden.build_time_seconds, 1.5)
	assert_eq(wooden.population_bonus, 0)
	assert_almost_eq(wooden.attack_damage, 0.0)
	assert_true(wooden.buildable)
	assert_true(wooden.blocks_movement)
	assert_eq(wooden.upgrades_to, &"building.wooden_gate")
	assert_eq(wooden.upgrade_options, [] as Array[StringName])
	var stone: BuildingDefinition = buildings[&"building.stone_wall"]
	assert_eq(stone.display_name, "Stone Wall")
	assert_almost_eq(stone.max_health, 260.0)
	assert_eq(stone.footprint, Vector2(1.1, 1.1))
	assert_eq(stone.get_cost(), {"wood": 0, "stone": 3, "gold": 0})
	assert_almost_eq(stone.build_time_seconds, 2.5)
	assert_eq(stone.population_bonus, 0)
	assert_true(stone.buildable)
	assert_true(stone.blocks_movement)
	assert_eq(stone.upgrades_to, &"building.stone_gate")
	assert_eq(stone.upgrade_options, [&"building.watchtower"] as Array[StringName])
	var reinforced: BuildingDefinition = buildings[&"building.reinforced_wall"]
	assert_eq(reinforced.display_name, "Reinforced Wall")
	assert_almost_eq(reinforced.max_health, 420.0)
	assert_eq(reinforced.footprint, Vector2(1.1, 1.1))
	assert_eq(reinforced.get_cost(), {"wood": 0, "stone": 4, "gold": 0})
	assert_almost_eq(reinforced.build_time_seconds, 3.5)
	assert_eq(reinforced.population_bonus, 0)
	assert_true(reinforced.buildable)
	assert_true(reinforced.blocks_movement)
	assert_eq(reinforced.upgrades_to, &"building.reinforced_gate")
	assert_eq(reinforced.upgrade_options, [&"building.guard_tower"] as Array[StringName])
	var great: BuildingDefinition = buildings[&"building.great_wall"]
	assert_eq(great.display_name, "Great Wall")
	assert_almost_eq(great.max_health, 660.0)
	assert_eq(great.footprint, Vector2(1.1, 1.1))
	assert_eq(great.get_cost(), {"wood": 0, "stone": 5, "gold": 3})
	assert_almost_eq(great.build_time_seconds, 4.0)
	assert_eq(great.population_bonus, 0)
	assert_true(great.buildable)
	assert_true(great.blocks_movement)
	assert_eq(great.upgrades_to, &"building.great_gate")
	assert_eq(great.upgrade_options, [&"building.grand_bastion"] as Array[StringName])
	# Each wall converts into its matching gate; gates cannot upgrade further.
	var gate_expectations: Dictionary = {
		&"building.wooden_gate": ["Wooden Gate", 120.0, 5, 0, 0, 2.0],
		&"building.stone_gate": ["Stone Gate", 260.0, 8, 5, 0, 3.0],
		&"building.reinforced_gate": ["Reinforced Gate", 420.0, 9, 9, 3, 4.0],
		&"building.great_gate": ["Great Gate", 660.0, 10, 11, 4, 4.5],
	}
	for gate_id: StringName in gate_expectations.keys():
		var gate: BuildingDefinition = buildings[gate_id] as BuildingDefinition
		var expected: Array = gate_expectations[gate_id]
		assert_eq(gate.display_name, String(expected[0]), "%s name" % String(gate_id))
		assert_almost_eq(gate.max_health, float(expected[1]), 0.001, "%s hp" % String(gate_id))
		assert_eq(gate.footprint, Vector2(1.1, 1.1), "%s footprint" % String(gate_id))
		assert_eq(gate.get_cost(), {
			"wood": int(expected[2]), "stone": int(expected[3]), "gold": int(expected[4]),
		}, "%s cost" % String(gate_id))
		assert_almost_eq(gate.build_time_seconds, float(expected[5]), 0.001, "%s build time" % String(gate_id))
		assert_eq(gate.population_bonus, 0, "%s pop" % String(gate_id))
		assert_false(gate.buildable, "%s upgrade-only" % String(gate_id))
		assert_true(gate.blocks_movement, "%s blocks movement" % String(gate_id))
		assert_true(gate.is_gate, "%s is_gate" % String(gate_id))
		assert_eq(gate.upgrades_to, &"", "%s terminal" % String(gate_id))
		assert_eq(gate.upgrade_options, [] as Array[StringName], "%s no options" % String(gate_id))
	var guard: BuildingDefinition = buildings[&"building.guard_tower"]
	assert_eq(guard.display_name, "Guard Tower")
	assert_almost_eq(guard.max_health, 620.0)
	assert_eq(guard.footprint, Vector2(2.2, 2.2))
	assert_eq(guard.get_cost(), {"wood": 25, "stone": 100, "gold": 0})
	assert_almost_eq(guard.build_time_seconds, 16.0)
	assert_eq(guard.population_bonus, 2)
	assert_almost_eq(guard.attack_damage, 22.0)
	assert_almost_eq(guard.attack_range, 9.0)
	assert_almost_eq(guard.attack_interval, 1.1)
	assert_false(guard.buildable)
	assert_false(guard.blocks_movement)
	assert_eq(guard.upgrades_to, &"building.ballista_tower")
	var ballista: BuildingDefinition = buildings[&"building.ballista_tower"]
	assert_eq(ballista.display_name, "Ballista Tower")
	assert_almost_eq(ballista.max_health, 820.0)
	assert_eq(ballista.footprint, Vector2(2.2, 2.2))
	assert_eq(ballista.get_cost(), {"wood": 35, "stone": 120, "gold": 0})
	assert_almost_eq(ballista.build_time_seconds, 18.0)
	assert_eq(ballista.population_bonus, 2)
	assert_almost_eq(ballista.attack_damage, 36.0)
	assert_almost_eq(ballista.attack_range, 10.5)
	assert_almost_eq(ballista.attack_interval, 0.9)
	assert_false(ballista.buildable)
	assert_false(ballista.blocks_movement)
	assert_eq(ballista.upgrades_to, &"building.grand_bastion")
	# Watchtower is the first tower tier and stays directly buildable.
	var watchtower: BuildingDefinition = buildings[&"building.watchtower"]
	assert_almost_eq(watchtower.max_health, 420.0)
	assert_almost_eq(watchtower.attack_damage, 14.0)
	assert_almost_eq(watchtower.attack_range, 8.0)
	assert_almost_eq(watchtower.attack_interval, 1.2)
	assert_eq(watchtower.get_cost(), {"wood": 25, "stone": 100, "gold": 0})
	assert_almost_eq(watchtower.build_time_seconds, 18.0)
	assert_true(watchtower.buildable)
	assert_false(watchtower.blocks_movement)
	assert_eq(watchtower.upgrades_to, &"building.guard_tower")
	# Tiered production bases upgrade to their Veteran tier; all other original
	# buildings stay plain buildable structures.
	var tiered_targets: Dictionary = {
		&"building.barracks": &"building.barracks_veteran",
		&"building.archery_range": &"building.archery_range_veteran",
		&"building.stable": &"building.stable_veteran",
	}
	for building_id: StringName in BUILDING_IDS:
		if building_id == &"building.watchtower":
			continue
		var definition: BuildingDefinition = buildings[building_id] as BuildingDefinition
		assert_true(definition.buildable, "%s buildable" % String(building_id))
		assert_false(definition.blocks_movement, "%s does not block" % String(building_id))
		if tiered_targets.has(building_id):
			assert_eq(definition.upgrades_to, tiered_targets[building_id] as StringName, "%s tier II target" % String(building_id))
			continue
		assert_eq(definition.upgrades_to, &"", "%s has no upgrade" % String(building_id))


func _synth_building(id: StringName, buildable: bool, upgrades_to: StringName) -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = id
	definition.display_name = "Synth"
	definition.model_key = id
	definition.role_summary = "Synthetic role for %s." % String(id)
	definition.buildable = buildable
	definition.upgrades_to = upgrades_to
	return definition


func test_buildable_ids_and_upgrade_tree_validation() -> void:
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var buildable: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	assert_eq(buildable.size(), 31)
	assert_eq(buildable, [
		&"building.town_center",
		&"building.campfire", &"building.house", &"building.resource_camp", &"building.barracks",
		&"building.archery_range", &"building.stable", &"building.workshop",
		&"building.watchtower", &"building.blacksmith", &"building.healing_shrine",
		&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall",
		&"building.market", &"building.tavern", &"building.siege_foundry",
		&"building.command_post", &"building.university", &"building.dock",
		&"building.wooden_bridge",
		&"building.farm", &"building.field", &"building.hunting_lodge",
		&"building.grand_armory", &"building.monastery", &"building.great_wall",
		&"building.dawnspire_sanctum", &"building.forgehold",
		&"building.wardengrove_lodge", &"building.caravanserai",
	] as Array[StringName])
	for upgrade_only: StringName in [
		&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate",
		&"building.great_gate", &"building.guard_tower", &"building.ballista_tower",
		&"building.grand_bastion", &"building.mill", &"building.bazaar",
		&"building.shipyard",
	]:
		assert_false(buildable.has(upgrade_only), "%s is upgrade-only" % String(upgrade_only))
	var tree_errors: PackedStringArray = SkirmishContentRegistry.validate_building_tree()
	assert_true(tree_errors.is_empty(), "authored upgrade tree must be valid: %s" % str(tree_errors))
	assert_true(SkirmishContentRegistry.get_building_upgrade_errors(buildings).is_empty())
	# Chain shape: walls convert to gates, towers climb to Grand Bastion.
	assert_eq((buildings[&"building.guard_tower"] as BuildingDefinition).upgrades_to, &"building.ballista_tower")
	assert_eq((buildings[&"building.ballista_tower"] as BuildingDefinition).upgrades_to, &"building.grand_bastion")
	assert_eq((buildings[&"building.grand_bastion"] as BuildingDefinition).upgrades_to, &"")
	assert_eq((buildings[&"building.wooden_wall"] as BuildingDefinition).upgrades_to, &"building.wooden_gate")
	assert_eq((buildings[&"building.stone_wall"] as BuildingDefinition).upgrades_to, &"building.stone_gate")
	assert_eq((buildings[&"building.reinforced_wall"] as BuildingDefinition).upgrades_to, &"building.reinforced_gate")
	assert_eq((buildings[&"building.great_wall"] as BuildingDefinition).upgrades_to, &"building.great_gate")
	assert_eq((buildings[&"building.wooden_gate"] as BuildingDefinition).upgrades_to, &"")
	assert_eq((buildings[&"building.stone_gate"] as BuildingDefinition).upgrades_to, &"")
	assert_eq((buildings[&"building.reinforced_gate"] as BuildingDefinition).upgrades_to, &"")
	assert_eq((buildings[&"building.great_gate"] as BuildingDefinition).upgrades_to, &"")
	assert_eq((buildings[&"building.market"] as BuildingDefinition).upgrades_to, &"building.bazaar")
	assert_eq((buildings[&"building.dock"] as BuildingDefinition).upgrades_to, &"building.shipyard")
	assert_eq((buildings[&"building.farm"] as BuildingDefinition).upgrades_to, &"building.mill")
	# Self-upgrade rejected by BuildingDefinition.validate().
	var self_upgrade: BuildingDefinition = _synth_building(&"building.self", true, &"building.self")
	assert_false(self_upgrade.is_valid(), "self-upgrade must be invalid")
	self_upgrade.upgrades_to = &"building.other"
	assert_true(self_upgrade.is_valid(), "unknown target is a registry-level error only")
	# Missing target.
	var missing: Dictionary = {
		&"building.base": _synth_building(&"building.base", true, &"building.ghost"),
	}
	var errors: PackedStringArray = SkirmishContentRegistry.get_building_upgrade_errors(missing)
	assert_false(errors.is_empty())
	assert_true(" ".join(errors).contains("unknown"), "missing target reported: %s" % str(errors))
	# Cycle between upgrade-only entries.
	var cycle: Dictionary = {
		&"building.base": _synth_building(&"building.base", true, &"building.a"),
		&"building.a": _synth_building(&"building.a", false, &"building.b"),
		&"building.b": _synth_building(&"building.b", false, &"building.a"),
	}
	errors = SkirmishContentRegistry.get_building_upgrade_errors(cycle)
	assert_true(" ".join(errors).contains("cycle"), "cycle reported: %s" % str(errors))
	# Upgrade-only building unreachable from any buildable building.
	var unreachable: Dictionary = {
		&"building.base": _synth_building(&"building.base", true, &""),
		&"building.orphan": _synth_building(&"building.orphan", false, &""),
	}
	errors = SkirmishContentRegistry.get_building_upgrade_errors(unreachable)
	assert_true(" ".join(errors).contains("not reachable"), "unreachable reported: %s" % str(errors))
	# Valid synthetic chain passes.
	var valid_chain: Dictionary = {
		&"building.base": _synth_building(&"building.base", true, &"building.tier2"),
		&"building.tier2": _synth_building(&"building.tier2", false, &"building.tier3"),
		&"building.tier3": _synth_building(&"building.tier3", false, &""),
		&"building.plain": _synth_building(&"building.plain", true, &""),
	}
	assert_true(SkirmishContentRegistry.get_building_upgrade_errors(valid_chain).is_empty(), "valid chain accepted")
