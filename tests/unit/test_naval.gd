extends "res://tests/framework/test_case.gd"
## Unit tests for naval definitions, data-driven ship stats and water math.

const SHIP_IDS: Array[StringName] = [
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship",
	&"unit.fire_ship", &"unit.flagship",
	&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley",
	&"unit.turtle_ship", &"unit.bombard_galleon",
]


func test_ship_definitions_load_validate_and_match_contract_table() -> void:
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	assert_true(units.size() >= 39, "registry includes the core 39-unit roster plus ships")
	assert_true(UnitDefinition.VALID_ROLES.has(&"naval"), "VALID_ROLES includes naval")
	assert_eq(UnitDefinition.VALID_MOVEMENT_DOMAINS, [&"land", &"naval"] as Array[StringName])
	var expected: Dictionary = {
		&"unit.fishing_boat": [&"unit.fishing_boat", "Fishing Boat", &"worker", 110.0, 4.2, 0.0, 1.5, 1.5, 50, 0, 20, 0, 12.0, 1],
		&"unit.war_galley": [&"unit.war_galley", "War Galley", &"naval", 260.0, 5.0, 20.0, 7.0, 1.15, 90, 0, 40, 20, 22.0, 2],
		&"unit.ram_ship": [&"unit.ram_ship", "Ram Ship", &"naval", 340.0, 5.6, 32.0, 1.6, 1.5, 150, 0, 55, 25, 20.0, 2],
		&"unit.fire_ship": [&"unit.fire_ship", "Fire Ship", &"naval", 190.0, 5.8, 14.0, 4.2, 0.8, 95, 0, 50, 30, 24.0, 2],
		&"unit.flagship": [&"unit.flagship", "Flagship", &"naval", 480.0, 4.6, 36.0, 8.0, 1.3, 140, 0, 80, 40, 32.0, 3],
		&"unit.scout_skiff": [&"unit.scout_skiff", "Scout Skiff", &"naval", 130.0, 7.4, 9.0, 5.5, 1.0, 60, 0, 20, 10, 12.0, 1],
		&"unit.merchant_cog": [&"unit.merchant_cog", "Merchant Cog", &"naval", 180.0, 4.8, 6.0, 4.5, 1.4, 70, 0, 35, 15, 18.0, 2],
		&"unit.ballista_galley": [&"unit.ballista_galley", "Ballista Galley", &"naval", 230.0, 4.5, 30.0, 10.5, 2.0, 110, 30, 60, 25, 28.0, 3],
		&"unit.turtle_ship": [&"unit.turtle_ship", "Turtle Ship", &"naval", 460.0, 4.2, 24.0, 2.2, 1.4, 120, 50, 55, 25, 30.0, 3],
		&"unit.bombard_galleon": [&"unit.bombard_galleon", "Bombard Galleon", &"naval", 420.0, 4.3, 44.0, 9.5, 2.4, 150, 60, 90, 40, 36.0, 4],
	}
	for ship_id: StringName in SHIP_IDS:
		var definition: UnitDefinition = units.get(ship_id) as UnitDefinition
		assert_not_null(definition, "ship %s registered" % String(ship_id))
		if definition == null:
			continue
		var row: Array = expected[ship_id]
		assert_eq(definition.validate(), PackedStringArray(), "validation of %s" % String(ship_id))
		assert_eq(definition.unit_id, row[0])
		assert_eq(definition.display_name, row[1])
		assert_eq(definition.role, row[2])
		assert_true(definition.is_naval(), "%s is naval" % String(ship_id))
		assert_eq(definition.movement_domain, &"naval")
		assert_eq(definition.model_key, ship_id)
		assert_almost_eq(definition.max_health, float(row[3]))
		assert_almost_eq(definition.move_speed, float(row[4]))
		assert_almost_eq(definition.attack_damage, float(row[5]))
		assert_almost_eq(definition.attack_range, float(row[6]))
		assert_almost_eq(definition.attack_interval, float(row[7]))
		assert_eq(definition.wood_cost, int(row[8]))
		assert_eq(definition.stone_cost, int(row[9]))
		assert_eq(definition.gold_cost, int(row[10]))
		assert_eq(definition.food_cost, int(row[11]))
		assert_almost_eq(definition.train_time_seconds, float(row[12]))
		assert_eq(definition.population_cost, int(row[13]))
		assert_eq(definition.get_cost().get("food", 0), int(row[11]), "get_cost carries food")
	var boat: UnitDefinition = units[&"unit.fishing_boat"] as UnitDefinition
	assert_true(boat.is_worker(), "fishing boat counts as a worker")
	assert_almost_eq(boat.gather_rate, 0.8)
	assert_eq(boat.attack_damage, 0.0, "fishing boat does not auto-attack")
	assert_false((units[&"unit.war_galley"] as UnitDefinition).is_worker())
	var ram: UnitDefinition = units[&"unit.ram_ship"] as UnitDefinition
	assert_almost_eq(ram.damage_multiplier_vs_naval, 1.5, 0.0001, "ram bonus vs naval is 1.5")
	assert_almost_eq((units[&"unit.war_galley"] as UnitDefinition).damage_multiplier_vs_naval, 1.0)


func test_movement_domain_validation_and_legacy_defaults() -> void:
	var land := UnitDefinition.new()
	land.unit_id = &"unit.test_land"
	land.display_name = "Test Land"
	land.role = &"infantry"
	land.model_key = &"unit.test_land"
	land.max_health = 100.0
	land.attack_damage = 10.0
	land.move_speed = 4.0
	assert_eq(land.movement_domain, &"land", "default movement domain is land")
	assert_true(land.validate().is_empty())
	assert_false(land.is_naval())
	land.movement_domain = &"air"
	assert_false(land.validate().is_empty(), "unknown movement domain rejected")
	land.movement_domain = &"naval"
	assert_true(land.validate().is_empty(), "naval land-attacker definition is structurally valid")
	assert_true(land.is_naval())
	land.damage_multiplier_vs_naval = 0.5
	assert_false(land.validate().is_empty(), "naval damage multiplier below 1 rejected")


func test_dock_definition_requires_water_trains_ships_and_drops_food() -> void:
	var dock: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.dock")
	assert_not_null(dock)
	if dock == null:
		return
	assert_eq(dock.validate(), PackedStringArray())
	assert_eq(dock.building_id, &"building.dock")
	assert_eq(dock.display_name, "Dock")
	assert_eq(dock.model_key, &"building.dock")
	assert_almost_eq(dock.max_health, 520.0)
	assert_eq(dock.footprint, Vector2(2.8, 2.0))
	assert_eq(dock.get_cost(), {"wood": 120, "stone": 30, "gold": 0})
	assert_eq(dock.get_cost().get("food", 0), 0)
	assert_almost_eq(dock.build_time_seconds, 20.0)
	assert_eq(dock.population_bonus, 4)
	assert_true(dock.requires_water, "dock requires shoreline")
	assert_true(dock.buildable)
	assert_eq(dock.trains, [&"unit.fishing_boat", &"unit.transport_ship", &"unit.war_galley", &"unit.scout_skiff", &"unit.merchant_cog", &"unit.ram_ship", &"unit.fire_ship", &"unit.ballista_galley", &"unit.turtle_ship", &"unit.flagship"] as Array[StringName])
	assert_eq(dock.dropoff_kinds, [&"food"] as Array[StringName])
	assert_true(dock.accepts_dropoff(&"food"))
	var town_center: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.town_center")
	assert_false(town_center.requires_water, "legacy buildings default to not requiring water")
	assert_true(town_center.accepts_dropoff(&"food"), "Town Center accepts food")


func test_age_unlocks_include_dock_and_ships_per_contract() -> void:
	var feudal: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.feudal")
	var castle: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.castle")
	var imperial: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.imperial")
	var outpost: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.outpost")
	assert_not_null(feudal)
	assert_not_null(castle)
	assert_not_null(imperial)
	assert_not_null(outpost)
	if feudal == null or castle == null or imperial == null or outpost == null:
		return
	assert_true(feudal.unlocked_buildings.has(&"building.dock"))
	assert_true(feudal.unlocked_units.has(&"unit.fishing_boat"))
	assert_true(feudal.unlocked_units.has(&"unit.war_galley"))
	assert_true(castle.unlocked_units.has(&"unit.ram_ship"))
	assert_true(castle.unlocked_units.has(&"unit.fire_ship"))
	assert_true(imperial.unlocked_units.has(&"unit.flagship"))
	assert_true(feudal.unlocked_units.has(&"unit.scout_skiff"))
	assert_true(feudal.unlocked_units.has(&"unit.merchant_cog"))
	assert_true(castle.unlocked_units.has(&"unit.ballista_galley"))
	assert_true(castle.unlocked_units.has(&"unit.turtle_ship"))
	assert_true(imperial.unlocked_units.has(&"unit.bombard_galleon"))
	for ship_id: StringName in SHIP_IDS:
		assert_false(outpost.unlocked_units.has(ship_id), "%s not in Outpost" % String(ship_id))
	assert_false(outpost.unlocked_buildings.has(&"building.dock"))
	for ship_id: StringName in SHIP_IDS:
		var unlock_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(ship_id)
		assert_not_null(unlock_age, "%s has unlocking age" % String(ship_id))
		if unlock_age != null:
			assert_true(unlock_age.age_id != &"age.outpost")
	assert_eq((SkirmishContentRegistry.get_unlocking_age_definition(&"building.dock") as AgeDefinition).age_id, &"age.feudal")


func test_water_queries_and_lake_basin_height() -> void:
	var definition: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_not_null(definition)
	if definition == null:
		return
	assert_true(definition.has_water())
	assert_true(definition.has_river())
	assert_true(definition.validate().is_empty(), "authored map validates")
	var center: Vector2 = definition.water_center
	assert_less_equal(TerrainShape.water_distance(definition, center.x, center.y), -definition.water_radius * 0.5)
	assert_greater(TerrainShape.water_distance(definition, 30.0, 30.0), 10.0)
	assert_true(TerrainShape.is_lake(definition, center.x, center.y), "lake center is lake water")
	assert_true(TerrainShape.is_water(definition, center.x, center.y), "lake center is gameplay water")
	assert_true(TerrainShape.is_naval_water(definition, center.x, center.y, 0.85), "lake center is ship-navigable")
	assert_false(TerrainShape.is_water(definition, 30.0, 30.0), "far corner is dry")
	assert_less_equal(
		TerrainShape.height_at(definition, center.x, center.y),
		definition.water_level - definition.water_depth + 0.05,
		"lake bed near center dips to basin depth"
	)
	assert_true(TerrainShape.is_ford(definition, definition.ford_points[0].x, definition.ford_points[0].y), "ford point inside ford")
	assert_false(
		TerrainShape.is_water(definition, definition.ford_points[0].x, definition.ford_points[0].y),
		"ford core stays walkable land"
	)
	assert_true(
		definition.opposing_spawn != Vector3.ZERO
		and definition.playable_bounds.has_point(Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)),
		"authored opposing spawn set"
	)
	var spawn_xz := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	assert_false(TerrainShape.is_water(definition, spawn_xz.x, spawn_xz.y), "spawn is dry")
	# River midpoint away from fords is water but never naval water.
	var river_mid: Vector2 = (definition.river_points[0] + definition.river_points[1]) * 0.5
	var river_dry_ford: bool = false
	for ford: Vector2 in definition.ford_points:
		if river_mid.distance_to(ford) < definition.ford_radius + 1.0:
			river_dry_ford = true
	if not river_dry_ford:
		assert_true(TerrainShape.is_water(definition, river_mid.x, river_mid.y), "river channel is water")
		assert_false(TerrainShape.is_naval_water(definition, river_mid.x, river_mid.y), "river is not naval water")
