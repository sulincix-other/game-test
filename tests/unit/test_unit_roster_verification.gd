extends "res://tests/framework/test_case.gd"
## Unit roster verification: Castle/Grand Castle train all 57 land military units.
## Validates that the shared core roster (49 units) + nation-unique roster (8 units)
## are trainable by both Castle and Grand Castle, excluding worker + naval units.


func test_castle_grand_castle_train_all_57_land_units() -> void:
	var castle: BuildingDefinition = _load_building(&"building.castle")
	var grand_castle: BuildingDefinition = _load_building(&"building.grand_castle")

	assert_not_null(castle, "Castle definition must exist")
	assert_not_null(grand_castle, "Grand Castle definition must exist")

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var grand_trains: Array[StringName] = grand_castle.trains if grand_castle != null else []

	assert_eq(castle_trains.size(), 57, "Castle should train exactly 57 land military units")
	assert_eq(grand_trains.size(), 57, "Grand Castle should train exactly 57 land military units")
	assert_eq(castle_trains, grand_trains, "Castle and Grand Castle must train the same units")


func test_shared_core_roster_49_units() -> void:
	## 49 units trainable by all 4 civilizations
	var shared_expected: Array[StringName] = [
		&"unit.militia", &"unit.swordsman", &"unit.spearman", &"unit.archer",
		&"unit.crossbowman", &"unit.cavalry", &"unit.catapult", &"unit.healer",
		&"unit.man_at_arms", &"unit.halberdier", &"unit.berserker", &"unit.skirmisher",
		&"unit.longbowman", &"unit.scout", &"unit.lancer", &"unit.war_hound",
		&"unit.ballista", &"unit.banner_bearer", &"unit.rogue", &"unit.mercenary",
		&"unit.slinger", &"unit.horse_archer", &"unit.pikeman", &"unit.marksman",
		&"unit.knight", &"unit.royal_guard", &"unit.battle_mage", &"unit.alchemist",
		&"unit.trebuchet", &"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin",
		&"unit.champion", &"unit.hunter", &"unit.axeman", &"unit.outrider",
		&"unit.foot_knight", &"unit.templar", &"unit.cataphract", &"unit.monk",
		&"unit.war_priest", &"unit.priest", &"unit.scorpion", &"unit.bombard",
		&"unit.assassin", &"unit.archmage", &"unit.dragoon", &"unit.legionnaire",
		&"unit.warlord",
	]

	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []

	# Check that all shared expected units are in castle roster
	for unit_id: StringName in shared_expected:
		assert_true(castle_trains.has(unit_id), "Castle must train %s" % unit_id)

	assert_eq(shared_expected.size(), 49, "Shared core roster must have exactly 49 units")


func test_nation_unique_8_units_per_civ() -> void:
	## 8 nation-unique units (2 per civilization)
	var unique_by_nation: Dictionary = {
		&"nation.aurelith": [&"unit.dawnblade", &"unit.luminarch"],
		&"nation.ironvale": [&"unit.ironbreaker", &"unit.runebreaker"],
		&"nation.thornwood": [&"unit.thornstalker", &"unit.stagrider"],
		&"nation.dunescar": [&"unit.dune_lancer", &"unit.sandcaller"],
	}

	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var total_unique: int = 0

	for nation_id: StringName in unique_by_nation.keys():
		var unique_units: Array = unique_by_nation[nation_id]
		for unit_id: Variant in unique_units:
			var unit_id_str: StringName = unit_id as StringName
			assert_true(
				castle_trains.has(unit_id_str),
				"Castle must train unique unit %s for %s" % [unit_id_str, nation_id]
			)
			total_unique += 1

	assert_eq(total_unique, 8, "Total unique units across all 4 civs must be 8")


func test_no_worker_in_castle_trains() -> void:
	## Castle must NOT train worker (workers are trained by Town Center only)
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	assert_false(castle_trains.has(&"unit.worker"), "Castle must not train worker")


func test_no_naval_units_in_castle_trains() -> void:
	## Castle must NOT train naval units (trained by Dock only)
	var naval_units: Array[StringName] = [
		&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship",
		&"unit.fire_ship", &"unit.flagship", &"unit.scout_skiff",
		&"unit.merchant_cog", &"unit.ballista_galley", &"unit.turtle_ship",
		&"unit.bombard_galleon", &"unit.transport_ship",
	]

	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []

	for unit_id: StringName in naval_units:
		assert_false(
			castle_trains.has(unit_id),
			"Castle must not train naval unit %s" % unit_id
		)


func test_castle_upgrade_path_grand_castle() -> void:
	## Castle upgrades to Grand Castle (Age 3 → Age 4)
	var castle: BuildingDefinition = _load_building(&"building.castle")
	var grand_castle: BuildingDefinition = _load_building(&"building.grand_castle")

	assert_not_null(castle)
	assert_not_null(grand_castle)

	assert_eq(castle.upgrades_to, &"building.grand_castle", "Castle upgrades_to must be Grand Castle")
	# Note: Both share tier_level=1 and model_key (design constraint)
	assert_eq(castle.tier_level, 1, "Castle tier is 1")
	assert_eq(grand_castle.tier_level, 1, "Grand Castle tier is also 1 (shared model_key)")


func test_all_57_units_exist_in_registry() -> void:
	## Verify all 57 units are loadable from registry
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		assert_not_null(unit_def, "Unit %s must be loadable from registry" % unit_id)
		assert_eq(unit_def.unit_id, unit_id, "Unit definition id must match requested id")


func test_unit_roster_has_all_archetypes() -> void:
	## 57-unit roster covers all combat archetypes
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	# Track which roles appear
	var roles_found: Dictionary = {}
	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		if unit_def != null:
			var role: StringName = unit_def.role
			if not roles_found.has(role):
				roles_found[role] = []
			(roles_found[role] as Array).append(unit_id)

	# Expect at least 5 roles: Infantry, Ranged, Cavalry, Siege, Support
	var expected_roles: Array[StringName] = [
		&"infantry", &"ranged", &"cavalry", &"siege", &"support",
	]

	for expected_role: StringName in expected_roles:
		assert_true(
			roles_found.has(expected_role),
			"Roster must include %s archetype" % expected_role
		)
		var units_in_role: Array = roles_found[expected_role] as Array
		assert_greater(float(units_in_role.size()), 0.0, "Role %s must have at least 1 unit" % expected_role)


func test_unit_cost_distribution() -> void:
	## 57-unit roster has balanced cost distribution
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	var costs: Array[float] = []
	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		if unit_def != null:
			var total_cost: float = float(unit_def.food_cost + unit_def.gold_cost)
			costs.append(total_cost)

	# Check cost distribution (should not all be the same)
	var min_cost: float = costs.min() if not costs.is_empty() else 0.0
	var max_cost: float = costs.max() if not costs.is_empty() else 0.0
	var cost_range: float = max_cost - min_cost

	assert_greater(cost_range, 50.0, "Unit cost range must be significant (>50 resources difference)")

	# Check median cost
	costs.sort()
	var median_cost: float = costs[costs.size() / 2] if not costs.is_empty() else 0.0
	assert_greater(median_cost, 30.0, "Median unit cost should be reasonable (>30)")
	assert_less_equal(median_cost, 150.0, "Median unit cost should not be excessive (<=150)")


func test_counter_tags_population() -> void:
	## Verify that units have tags populated and many have counter bonuses
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	var units_with_counters: int = 0
	var units_with_tags: int = 0

	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		if unit_def != null:
			# Check if unit has tags
			if unit_def.tags.size() > 0:
				units_with_tags += 1

			# Check if unit has bonus_damage_by_tag (direct property access)
			var bonus_table: Variant = unit_def.bonus_damage_by_tag
			if bonus_table is Dictionary and not (bonus_table as Dictionary).is_empty():
				units_with_counters += 1

	# Most units should have tags
	assert_greater(float(units_with_tags), 40.0, "At least 40 units should have tags defined")

	# Many units should have counter bonuses (not all, but enough for strategy)
	assert_greater(float(units_with_counters), 10.0, "At least 10 units should have counter bonus tags")


func test_no_duplicate_trainable_units_in_castle() -> void:
	## Castle trains list must not have duplicate unit IDs
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var seen: Dictionary = {}

	for unit_id: StringName in castle_trains:
		assert_false(
			seen.has(unit_id),
			"Castle trains list contains duplicate: %s" % unit_id
		)
		seen[unit_id] = true


func test_castle_prerequisites() -> void:
	## Castle requires Town Center + Blacksmith (must be built first)
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var prereqs: Array[StringName] = castle.prerequisite_buildings if castle != null else []

	assert_true(prereqs.has(&"building.town_center"), "Castle requires Town Center")
	assert_true(prereqs.has(&"building.blacksmith"), "Castle requires Blacksmith")


static func _load_building(building_id: StringName) -> BuildingDefinition:
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()
	return registry.get_building_definition(building_id)
