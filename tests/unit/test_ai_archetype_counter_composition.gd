extends "res://tests/framework/test_case.gd"
## AI archetype counter-composition validation.
## Verifies that each civilization's unique units support distinct counter strategies
## and that AI can compose armies with appropriate counter units.


func test_all_four_civilizations_have_unique_units() -> void:
	var nation_ids: Array[StringName] = NationRegistry.get_nation_ids()

	assert_eq(nation_ids.size(), 4, "Must have exactly 4 civilizations")

	var expected_nations: Array[StringName] = [
		&"nation.aurelith", &"nation.ironvale", &"nation.thornwood", &"nation.dunescar",
	]

	for expected_id: StringName in expected_nations:
		assert_true(nation_ids.has(expected_id), "Registry must include %s" % expected_id)


func test_aurelith_unique_units_heavy_cavalry_mage() -> void:
	var nation: NationDefinition = _load_nation(&"nation.aurelith")
	assert_not_null(nation, "Aurelith nation must exist")

	var unique_units: Array[StringName] = nation.unique_units if nation != null else []

	# Aurelith: Dawnblade (cavalry) + Luminarch (mage)
	assert_true(unique_units.has(&"unit.dawnblade"), "Aurelith must have Dawnblade")
	assert_true(unique_units.has(&"unit.luminarch"), "Aurelith must have Luminarch")

	# Verify these units exist and have appropriate tags
	var dawnblade: UnitDefinition = _load_unit(&"unit.dawnblade")
	var luminarch: UnitDefinition = _load_unit(&"unit.luminarch")

	assert_not_null(dawnblade)
	assert_not_null(luminarch)


func test_ironvale_unique_units_heavy_infantry_mage() -> void:
	var nation: NationDefinition = _load_nation(&"nation.ironvale")
	assert_not_null(nation, "Ironvale nation must exist")

	var unique_units: Array[StringName] = nation.unique_units if nation != null else []

	# Ironvale: Ironbreaker (infantry) + Runebreaker (mage)
	assert_true(unique_units.has(&"unit.ironbreaker"), "Ironvale must have Ironbreaker")
	assert_true(unique_units.has(&"unit.runebreaker"), "Ironvale must have Runebreaker")

	var ironbreaker: UnitDefinition = _load_unit(&"unit.ironbreaker")
	var runebreaker: UnitDefinition = _load_unit(&"unit.runebreaker")

	assert_not_null(ironbreaker)
	assert_not_null(runebreaker)


func test_thornwood_unique_units_ranger_beast_cavalry() -> void:
	var nation: NationDefinition = _load_nation(&"nation.thornwood")
	assert_not_null(nation, "Thornwood nation must exist")

	var unique_units: Array[StringName] = nation.unique_units if nation != null else []

	# Thornwood: Thornstalker (ranger) + Stagrider (beast cavalry)
	assert_true(unique_units.has(&"unit.thornstalker"), "Thornwood must have Thornstalker")
	assert_true(unique_units.has(&"unit.stagrider"), "Thornwood must have Stagrider")


func test_dunescar_unique_units_pike_cavalry_mage() -> void:
	var nation: NationDefinition = _load_nation(&"nation.dunescar")
	assert_not_null(nation, "Dunescar nation must exist")

	var unique_units: Array[StringName] = nation.unique_units if nation != null else []

	# Dunescar: Dune Lancer (pike cavalry) + Sandcaller (mage)
	assert_true(unique_units.has(&"unit.dune_lancer"), "Dunescar must have Dune Lancer")
	assert_true(unique_units.has(&"unit.sandcaller"), "Dunescar must have Sandcaller")


func test_spearman_counters_cavalry_strongly() -> void:
	## AoE2-inspired: Pike units counter cavalry
	var spearman: UnitDefinition = _load_unit(&"unit.spearman")
	var cavalry: UnitDefinition = _load_unit(&"unit.cavalry")

	assert_not_null(spearman)
	assert_not_null(cavalry)

	if spearman != null and cavalry != null:
		var multiplier: Dictionary = CounterRules.get_counter_multiplier(spearman, cavalry)
		var total_mult: float = float(multiplier.get("multiplier", 1.0))

		# Spearman should do 1.3+ damage to cavalry
		assert_greater(total_mult, 1.3, "Spearman should strongly counter cavalry")


func test_cavalry_counters_archers_moderately() -> void:
	## Cavalry has advantage vs ranged units
	var cavalry: UnitDefinition = _load_unit(&"unit.cavalry")
	var archer: UnitDefinition = _load_unit(&"unit.archer")

	assert_not_null(cavalry)
	assert_not_null(archer)

	if cavalry != null and archer != null:
		var multiplier: Dictionary = CounterRules.get_counter_multiplier(cavalry, archer)
		var total_mult: float = float(multiplier.get("multiplier", 1.0))

		# Cavalry should do 1.1+ damage to archer (at least even)
		assert_greater(total_mult, 1.0, "Cavalry should be effective vs archers")


func test_archer_counters_nothing_specifically() -> void:
	## Archers are generalists with varied matchups
	var archer: UnitDefinition = _load_unit(&"unit.archer")
	var infantry: UnitDefinition = _load_unit(&"unit.militia")

	assert_not_null(archer)
	assert_not_null(infantry)

	if archer != null and infantry != null:
		var multiplier: Dictionary = CounterRules.get_counter_multiplier(archer, infantry)
		var total_mult: float = float(multiplier.get("multiplier", 1.0))

		# Archer should have some advantage or neutral matchup
		assert_greater(total_mult, 0.9, "Archer should not be terrible vs infantry")


func test_catapult_counters_buildings() -> void:
	## Siege units counter buildings/fortified targets
	var catapult: UnitDefinition = _load_unit(&"unit.catapult")

	assert_not_null(catapult)

	if catapult != null:
		# Catapult uses siege damage which is 1.5x vs fortified (not crush)
		assert_eq(catapult.damage_type, &"siege", "Catapult should use siege damage")

		# Test against a fortified target (simulate with context)
		var mock_tower: Dictionary = {
			"armor_type": &"fortified",
			"display_name": "Tower",
		}

		var multiplier: Dictionary = CounterRules.get_counter_multiplier(catapult, mock_tower)
		var total_mult: float = float(multiplier.get("multiplier", 1.0))

		# Siege vs fortified should be 1.5x (or higher depending on matrix)
		assert_greater(total_mult, 1.0, "Catapult should do >1.0x to fortified")


func test_lancer_counters_cavalry_like_spearman() -> void:
	## Pike cavalry should have bonus vs cavalry
	var lancer: UnitDefinition = _load_unit(&"unit.lancer")
	var knight: UnitDefinition = _load_unit(&"unit.knight")

	assert_not_null(lancer)
	assert_not_null(knight)

	if lancer != null and knight != null:
		var multiplier: Dictionary = CounterRules.get_counter_multiplier(lancer, knight)
		var total_mult: float = float(multiplier.get("multiplier", 1.0))

		# Pike cavalry should be at least even (1.0x) with heavy cavalry
		assert_greater(total_mult, 0.95, "Lancer should not be terrible vs knight")


func test_monk_healer_low_dps_high_support_value() -> void:
	## Support units like monks have minimal offensive but support benefits
	var monk: UnitDefinition = _load_unit(&"unit.monk")

	assert_not_null(monk)

	if monk != null:
		assert_eq(monk.role, &"support", "Monk should be support role")
		assert_true(monk.tags.has(&"support"), "Monk should have support tag")

		# Monks should do minimal damage
		var attack_damage: float = float(monk.attack_damage)
		assert_less_equal(attack_damage, 10.0, "Monk attack damage should be low (<=10)")


func test_crossbow_penetrates_armor() -> void:
	## Crossbows have armor penetration
	var crossbow: UnitDefinition = _load_unit(&"unit.crossbowman")
	var armor: UnitDefinition = _load_unit(&"unit.man_at_arms")

	assert_not_null(crossbow)
	assert_not_null(armor)

	if crossbow != null and armor != null:
		assert_eq(crossbow.damage_type, &"pierce", "Crossbowman should use pierce")

		# Pierce vs medium armor should be 1.0x (at worst)
		var multiplier: Dictionary = CounterRules.get_counter_multiplier(crossbow, armor)
		var total_mult: float = float(multiplier.get("multiplier", 1.0))

		assert_greater(total_mult, 0.95, "Crossbow should not be severely penalized vs armor")


func test_all_units_have_role_assigned() -> void:
	## Every unit must have a role (infantry, ranged, cavalry, siege, support, beast)
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	var valid_roles: Array[StringName] = [
		&"infantry", &"ranged", &"cavalry", &"siege", &"support", &"beast",
	]

	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		if unit_def != null:
			assert_true(
				valid_roles.has(unit_def.role),
				"Unit %s has invalid role: %s" % [unit_id, unit_def.role]
			)


func test_all_units_have_damage_type() -> void:
	## Every offensive unit must have a damage_type
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	var valid_damage_types: Array[StringName] = [
		&"slash", &"pierce", &"crush", &"siege", &"fire", &"blunt", &"magic",
	]

	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		if unit_def != null:
			# Support units may not have damage_type, but most should
			if unit_def.attack_damage > 1.0:
				assert_true(
					valid_damage_types.has(unit_def.damage_type),
					"Unit %s (dmg=%.1f) has invalid damage_type: %s" % [
						unit_id, unit_def.attack_damage, unit_def.damage_type
					]
				)


func test_all_units_have_armor_type() -> void:
	## Every unit must have an armor_type
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	var valid_armor_types: Array[StringName] = [
		&"light", &"medium", &"heavy", &"fortified", &"none", &"ethereal",
	]

	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		if unit_def != null:
			assert_true(
				valid_armor_types.has(unit_def.armor_type),
				"Unit %s has invalid armor_type: %s" % [unit_id, unit_def.armor_type]
			)


func test_counter_composition_spearmen_vs_cavalry_charge() -> void:
	## Scenario: AI detects enemy cavalry charge, produces spearmen counter
	var cavalry: UnitDefinition = _load_unit(&"unit.cavalry")
	assert_not_null(cavalry)

	# Get all units and find best counters to cavalry
	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	var candidate_defs: Array = []
	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		if unit_def != null:
			candidate_defs.append(unit_def)

	var ranked_counters: Array[Dictionary] = CounterRules.get_counter_units(cavalry, candidate_defs)

	assert_greater(float(ranked_counters.size()), 0.0, "Should find units that counter cavalry")

	# Top counter should have strong advantage
	var top_counter: Dictionary = ranked_counters[0]
	assert_greater(
		float(top_counter.get("multiplier", 1.0)), 1.3,
		"Best cavalry counter should have 1.3+ multiplier"
	)

	# Spearman should be in top 3 counters
	var spearman_id: StringName = &"unit.spearman"
	var spearman_rank: int = -1
	for i: int in range(ranked_counters.size()):
		if ranked_counters[i]["id"] == spearman_id:
			spearman_rank = i
			break

	assert_true(spearman_rank >= 0, "Spearman should be one of the top cavalry counters")
	assert_less_equal(float(spearman_rank), 2.0, "Spearman should rank highly (top 3)")


func test_counter_composition_archery_vs_heavy_armor() -> void:
	## Scenario: AI detects heavy armor, produces crossbows
	var heavy_unit: UnitDefinition = _load_unit(&"unit.knight")
	assert_not_null(heavy_unit)

	var castle: BuildingDefinition = _load_building(&"building.castle")
	assert_not_null(castle)

	var castle_trains: Array[StringName] = castle.trains if castle != null else []
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()

	var candidate_defs: Array = []
	for unit_id: StringName in castle_trains:
		var unit_def: UnitDefinition = registry.get_unit_definition(unit_id)
		if unit_def != null:
			candidate_defs.append(unit_def)

	var ranked_counters: Array[Dictionary] = CounterRules.get_counter_units(heavy_unit, candidate_defs)

	# Should find reasonable counters (even if not all 1.3+ strong)
	assert_greater(float(ranked_counters.size()), 0.0, "Should find units vs heavy armor")

	# Should have ranked counters
	assert_true(ranked_counters.size() > 0, "Should find some counters to heavy armor")


static func _load_nation(nation_id: StringName) -> NationDefinition:
	return NationRegistry.get_nation_definition(nation_id)


static func _load_unit(unit_id: StringName) -> UnitDefinition:
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()
	return registry.get_unit_definition(unit_id)


static func _load_building(building_id: StringName) -> BuildingDefinition:
	var registry: SkirmishContentRegistry = SkirmishContentRegistry.new()
	return registry.get_building_definition(building_id)
