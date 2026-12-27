extends "res://tests/framework/test_case.gd"
## Unit checks for the four fictional nations: authored definitions, trait
## texts, exact modifiers, unique roster data, registry cross-validation,
## ownership lookup and deterministic random resolution.

const EXPECTED_NATIONS: Array[Dictionary] = [
	{
		"id": &"nation.aurelith", "name": "Aurelith Compact", "motto": "Gold, lore and the long dawn.",
		"primary": Color(0.92, 0.74, 0.26, 1.0), "accent": Color(0.96, 0.93, 0.84, 1.0),
		"strengths": ["+15% gold income", "+15% research speed", "Starts with +50 gold"],
		"weaknesses": ["−10% wood gathering", "−10% building health"],
		"units": [&"unit.dawnblade", &"unit.luminarch"], "buildings": [&"building.dawnspire_sanctum"],
		"starting": {&"gold": 50},
		"mods": {"gold_income_multiplier": 1.15, "research_speed_multiplier": 1.15, "wood_gather_multiplier": 0.90, "building_hp_multiplier": 0.90},
	},
	{
		"id": &"nation.ironvale", "name": "Ironvale Clans", "motto": "Stone remembers every oath.",
		"primary": Color(0.45, 0.52, 0.60, 1.0), "accent": Color(0.90, 0.42, 0.18, 1.0),
		"strengths": ["+20% building health", "+10% melee damage", "+15% stone gathering", "Starts with +50 stone"],
		"weaknesses": ["−10% gold income", "−5% unit speed"],
		"units": [&"unit.ironbreaker", &"unit.runebreaker"], "buildings": [&"building.forgehold"],
		"starting": {&"stone": 50},
		"mods": {"building_hp_multiplier": 1.20, "melee_damage_multiplier": 1.10, "stone_gather_multiplier": 1.15, "gold_income_multiplier": 0.90, "unit_speed_multiplier": 0.95},
	},
	{
		"id": &"nation.thornwood", "name": "Thornwood Wardens", "motto": "The forest looses, the arrow answers.",
		"primary": Color(0.30, 0.50, 0.26, 1.0), "accent": Color(0.93, 0.66, 0.20, 1.0),
		"strengths": ["+20% wood gathering", "+12% ranged damage", "Starts with +60 wood"],
		"weaknesses": ["−10% building health", "−10% gold income"],
		"units": [&"unit.thornstalker", &"unit.stagrider"], "buildings": [&"building.wardengrove_lodge"],
		"starting": {&"wood": 60},
		"mods": {"wood_gather_multiplier": 1.20, "ranged_damage_multiplier": 1.12, "building_hp_multiplier": 0.90, "gold_income_multiplier": 0.90},
	},
	{
		"id": &"nation.dunescar", "name": "Dunescar Nomads", "motto": "Where the sand moves, we ride.",
		"primary": Color(0.80, 0.66, 0.44, 1.0), "accent": Color(0.13, 0.62, 0.62, 1.0),
		"strengths": ["+15% cavalry speed", "+15% food income", "Starts with +50 food"],
		"weaknesses": ["−15% building health", "−10% research speed"],
		"units": [&"unit.dune_lancer", &"unit.sandcaller"], "buildings": [&"building.caravanserai"],
		"starting": {&"food": 50},
		"mods": {"cavalry_speed_multiplier": 1.15, "food_income_multiplier": 1.15, "building_hp_multiplier": 0.85, "research_speed_multiplier": 0.90},
	},
]

## costs = [wood, stone, gold, food]; path = [admin, gold, pop].
const EXPECTED_UNITS: Dictionary = {
	&"unit.dawnblade": {"name": "Dawnblade", "role": &"infantry", "costs": [80, 0, 35, 0], "hp": 140.0, "speed": 5.0, "damage": 19.0, "range": 1.8, "interval": 1.15, "train": 16.0, "pop": 2, "dtype": &"slash", "atype": &"medium", "form": &"shield_wall", "age": &"age.feudal"},
	&"unit.luminarch": {"name": "Luminarch", "role": &"ranged", "costs": [75, 0, 70, 0], "hp": 85.0, "speed": 4.8, "damage": 24.0, "range": 6.5, "interval": 1.5, "train": 24.0, "pop": 2, "dtype": &"magic", "atype": &"light", "form": &"loose", "age": &"age.castle"},
	&"unit.ironbreaker": {"name": "Ironbreaker", "role": &"infantry", "costs": [85, 20, 20, 0], "hp": 175.0, "speed": 4.4, "damage": 18.0, "range": 1.8, "interval": 1.3, "train": 18.0, "pop": 2, "dtype": &"blunt", "atype": &"heavy", "form": &"shield_wall", "age": &"age.feudal"},
	&"unit.runebreaker": {"name": "Runebreaker", "role": &"infantry", "costs": [105, 0, 45, 0], "hp": 215.0, "speed": 4.1, "damage": 29.0, "range": 1.9, "interval": 1.5, "train": 25.0, "pop": 3, "dtype": &"blunt", "atype": &"heavy", "form": &"wedge", "age": &"age.castle"},
	&"unit.thornstalker": {"name": "Thornstalker", "role": &"ranged", "costs": [70, 0, 25, 0], "hp": 80.0, "speed": 5.6, "damage": 16.0, "range": 6.6, "interval": 1.15, "train": 15.0, "pop": 1, "dtype": &"pierce", "atype": &"light", "form": &"loose", "age": &"age.feudal"},
	&"unit.stagrider": {"name": "Stagrider", "role": &"cavalry", "costs": [95, 0, 50, 5], "hp": 155.0, "speed": 7.0, "damage": 21.0, "range": 1.9, "interval": 1.25, "train": 24.0, "pop": 2, "dtype": &"pierce", "atype": &"medium", "form": &"wedge", "age": &"age.castle"},
	&"unit.dune_lancer": {"name": "Dune Lancer", "role": &"cavalry", "costs": [80, 0, 30, 5], "hp": 125.0, "speed": 7.2, "damage": 18.0, "range": 1.8, "interval": 1.15, "train": 18.0, "pop": 2, "dtype": &"pierce", "atype": &"light", "form": &"wedge", "age": &"age.feudal"},
	&"unit.sandcaller": {"name": "Sandcaller", "role": &"ranged", "costs": [75, 0, 65, 0], "hp": 85.0, "speed": 4.7, "damage": 21.0, "range": 6.0, "interval": 1.45, "train": 22.0, "pop": 2, "dtype": &"fire", "atype": &"light", "form": &"loose", "age": &"age.castle"},
}

const EXPECTED_BUILDINGS: Dictionary = {
	&"building.dawnspire_sanctum": {"name": "Dawnspire Sanctum", "footprint": Vector2(2.8, 2.8), "hp": 540.0, "costs": [100, 60, 60, 0], "build": 24.0, "pop": 3, "trains": [&"unit.dawnblade", &"unit.luminarch"], "heal": 2.0, "income": 0.0, "age": &"age.feudal"},
	&"building.forgehold": {"name": "Forgehold", "footprint": Vector2(3.0, 3.0), "hp": 760.0, "costs": [120, 80, 40, 0], "build": 26.0, "pop": 4, "trains": [&"unit.ironbreaker", &"unit.runebreaker"], "heal": 0.0, "income": 0.0, "age": &"age.feudal"},
	&"building.wardengrove_lodge": {"name": "Wardengrove Lodge", "footprint": Vector2(2.6, 2.6), "hp": 430.0, "costs": [80, 20, 0, 0], "build": 16.0, "pop": 2, "trains": [&"unit.thornstalker", &"unit.stagrider"], "heal": 0.0, "income": 0.0, "age": &"age.feudal"},
	&"building.caravanserai": {"name": "Caravanserai", "footprint": Vector2(2.8, 2.8), "hp": 440.0, "costs": [90, 30, 40, 0], "build": 20.0, "pop": 3, "trains": [&"unit.dune_lancer", &"unit.sandcaller"], "heal": 0.0, "income": 0.4, "age": &"age.feudal"},
}


func _expected_nation(nation_id: StringName) -> Dictionary:
	for entry: Dictionary in EXPECTED_NATIONS:
		if entry["id"] == nation_id:
			return entry
	return {}


func test_four_nations_load_and_validate() -> void:
	var expected_order: Array[StringName] = [&"nation.aurelith", &"nation.ironvale", &"nation.thornwood", &"nation.dunescar"]
	assert_eq(NationRegistry.NATION_FILES.keys(), expected_order, "NATION_FILES must stay in authored order")
	assert_eq(NationRegistry.get_nation_ids(), expected_order)
	var definitions: Dictionary = NationRegistry.get_nation_definitions()
	assert_eq(definitions.size(), 4)
	for nation_id: StringName in expected_order:
		var definition: NationDefinition = NationRegistry.get_nation_definition(nation_id)
		assert_not_null(definition, "missing nation %s" % String(nation_id))
		if definition == null:
			continue
		assert_eq(definition.get_resource_id(), nation_id)
		assert_eq(definition.get_content_kind(), &"nation")
		assert_eq(definition.validate(), PackedStringArray(), "definition %s must validate" % String(nation_id))
		assert_false(definition.description.strip_edges().is_empty(), "description required")
		assert_eq(definition.get_all_unique_ids().size(), 3)
	assert_eq(NationRegistry.get_default_player_nation_id(), &"nation.aurelith")
	assert_eq(NationRegistry.get_default_enemy_nation_id(), &"nation.ironvale")
	assert_null(NationRegistry.get_nation_definition(&"nation.unknown"))


func test_identity_traits_and_colors() -> void:
	for entry: Dictionary in EXPECTED_NATIONS:
		var definition: NationDefinition = NationRegistry.get_nation_definition(entry["id"] as StringName)
		assert_not_null(definition)
		if definition == null:
			continue
		assert_eq(definition.display_name, String(entry["name"]))
		assert_eq(definition.motto, String(entry["motto"]))
		assert_eq(definition.strengths, entry["strengths"] as Array, "strengths text must match contract")
		assert_eq(definition.weaknesses, entry["weaknesses"] as Array, "weaknesses text must match contract")
		assert_eq(definition.unique_units, entry["units"] as Array[StringName])
		assert_eq(definition.unique_buildings, entry["buildings"] as Array[StringName])
		assert_true(NationDefinition.is_color_valid(definition.primary_color), "primary colour valid")
		assert_true(NationDefinition.is_color_valid(definition.accent_color), "accent colour valid")
		assert_false(definition.primary_color.is_equal_approx(definition.accent_color), "palette colours differ")
		assert_true(definition.primary_color.is_equal_approx(entry["primary"] as Color), "primary palette")
		assert_true(definition.accent_color.is_equal_approx(entry["accent"] as Color), "accent palette")
		assert_false(definition.primary_color.is_equal_approx(definition.accent_color))
	# Every weakness uses the typographic minus sign from the contract table.
	for entry: Dictionary in EXPECTED_NATIONS:
		for line: String in entry["weaknesses"] as Array:
			assert_true(line.begins_with("−"), "weakness '%s' uses unicode minus" % line)
		for line: String in entry["strengths"] as Array:
			assert_true(line.begins_with("+") or line.begins_with("Starts with"), "strength '%s' readable" % line)


func test_exact_modifiers_and_starting_resources() -> void:
	for entry: Dictionary in EXPECTED_NATIONS:
		var definition: NationDefinition = NationRegistry.get_nation_definition(entry["id"] as StringName)
		if definition == null:
			fail("missing definition")
			continue
		var modifiers: Dictionary = definition.get_modifiers()
		assert_eq(modifiers.size(), NationDefinition.MULTIPLIER_KEYS.size() + 1, "all multipliers + starting copy")
		var expected_mods: Dictionary = entry["mods"] as Dictionary
		for key: String in NationDefinition.MULTIPLIER_KEYS:
			var expected_value: float = float(expected_mods.get(key, 1.0))
			assert_almost_eq(float(modifiers[key]), expected_value, 0.0001, "%s %s" % [String(entry["id"]), key])
			assert_almost_eq(float(definition.get(key)), expected_value, 0.0001, "%s property %s" % [String(entry["id"]), key])
		var expected_starting: Dictionary = entry["starting"] as Dictionary
		assert_eq(definition.starting_resources.size(), expected_starting.size())
		for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
			assert_eq(definition.get_starting_resource_bonus(kind), int(expected_starting.get(kind, 0)), "%s bonus %s" % [String(entry["id"]), String(kind)])
		# get_modifiers returns a copy of starting_resources, not the live dictionary.
		var copied: Dictionary = modifiers["starting_resources"] as Dictionary
		copied["wood"] = 9999
		assert_true(definition.get_starting_resource_bonus(&"wood") != 9999, "starting_resources must be copied")
		assert_eq(definition.get_gather_multiplier(&"fish"), float(definition.food_gather_multiplier), "fish maps to food gathering")
		assert_eq(definition.get_gather_multiplier(&"meat"), float(definition.food_gather_multiplier), "meat maps to food gathering")
		assert_eq(definition.get_gather_multiplier(&"unknown"), 1.0)


func test_unique_units_match_contract() -> void:
	assert_eq(EXPECTED_UNITS.size(), 8)
	for entry: Dictionary in EXPECTED_NATIONS:
		var definition: NationDefinition = NationRegistry.get_nation_definition(entry["id"] as StringName)
		for unit_id: StringName in entry["units"] as Array:
			var expected: Dictionary = EXPECTED_UNITS[unit_id] as Dictionary
			var unit: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
			assert_not_null(unit, "missing unit %s" % String(unit_id))
			if unit == null or definition == null:
				continue
			var trainer_ids: Array[StringName] = []
			for building_id: StringName in definition.unique_buildings:
				var building: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
				if building != null and building.trains.has(unit_id):
					trainer_ids.append(building_id)
			assert_eq(trainer_ids.size(), 1, "%s trained by exactly one unique building" % String(unit_id))
			assert_eq(definition.get_unlock_age_id(unit_id), expected["age"] as StringName)
			assert_eq(unit.display_name, String(expected["name"]))
			assert_eq(unit.role, expected["role"] as StringName)
			assert_eq(unit.model_key, unit_id)
			assert_eq(unit.movement_domain, &"land")
			assert_almost_eq(unit.max_health, float(expected["hp"]), 0.001)
			assert_almost_eq(unit.move_speed, float(expected["speed"]), 0.001)
			assert_almost_eq(unit.attack_damage, float(expected["damage"]), 0.001)
			assert_almost_eq(unit.attack_range, float(expected["range"]), 0.001)
			assert_almost_eq(unit.attack_interval, float(expected["interval"]), 0.001)
			assert_almost_eq(unit.train_time_seconds, float(expected["train"]), 0.001)
			assert_eq(unit.population_cost, int(expected["pop"]))
			assert_eq([unit.wood_cost, unit.stone_cost, unit.gold_cost, unit.food_cost], expected["costs"] as Array)
			assert_eq(unit.iron_cost, 0)
			assert_eq(unit.mana_cost, 0)
			assert_almost_eq(unit.gather_rate, 0.0, 0.0001)
			assert_eq(unit.carry_capacity, 0)
			assert_almost_eq(unit.build_power, 0.0, 0.0001)
			assert_eq(unit.damage_type, expected["dtype"] as StringName)
			assert_eq(unit.armor_type, expected["atype"] as StringName)
			assert_eq(unit.preferred_formation, expected["form"] as StringName)
			assert_eq(unit.validate(), PackedStringArray(), "%s must validate" % String(unit_id))


func test_unique_buildings_match_contract() -> void:
	assert_eq(EXPECTED_BUILDINGS.size(), 4)
	for entry: Dictionary in EXPECTED_NATIONS:
		var definition: NationDefinition = NationRegistry.get_nation_definition(entry["id"] as StringName)
		for building_id: StringName in entry["buildings"] as Array:
			var expected: Dictionary = EXPECTED_BUILDINGS[building_id] as Dictionary
			var building: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
			assert_not_null(building, "missing building %s" % String(building_id))
			if building == null or definition == null:
				continue
			assert_eq(definition.get_unlock_age_id(building_id), expected["age"] as StringName)
			assert_eq(building.display_name, String(expected["name"]))
			assert_eq(building.model_key, building_id)
			assert_true(building.buildable)
			assert_eq(building.armor_type, &"fortified")
			assert_eq(building.upgrades_to, &"")
			assert_true(building.footprint.is_equal_approx(expected["footprint"] as Vector2))
			assert_almost_eq(building.max_health, float(expected["hp"]), 0.001)
			assert_eq([building.wood_cost, building.stone_cost, building.gold_cost, building.food_cost], expected["costs"] as Array)
			assert_almost_eq(building.build_time_seconds, float(expected["build"]), 0.001)
			assert_eq(building.population_bonus, int(expected["pop"]))
			assert_eq(building.trains, expected["trains"] as Array[StringName], "unique building trains exactly its two units")
			assert_almost_eq(building.heal_per_second, float(expected["heal"]), 0.001)
			assert_almost_eq(building.income_gold_per_second, float(expected["income"]), 0.001)
			assert_eq(building.validate(), PackedStringArray(), "%s must validate" % String(building_id))
			assert_eq(definition.unique_unlock_ages.size(), 3)
	# Wardengrove Lodge is the only unique food drop-off.
	var lodge: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.wardengrove_lodge")
	assert_not_null(lodge)
	if lodge != null:
		assert_eq(lodge.dropoff_kinds, [&"food"] as Array[StringName])


func test_registry_validation_and_membership() -> void:
	assert_eq(NationRegistry.validate_registry(), PackedStringArray(), "real nation data must cross-validate cleanly")
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var ages: Dictionary = SkirmishContentRegistry.get_age_definitions()
	var unique_units: Array[StringName] = NationRegistry.get_all_unique_unit_ids()
	var unique_buildings: Array[StringName] = NationRegistry.get_all_unique_building_ids()
	assert_eq(unique_units.size(), 8)
	assert_eq(unique_buildings.size(), 4)
	# Registry membership: every authored item is either shared or nation-unique.
	var shared_units: int = 0
	for unit_id: StringName in units.keys():
		if NationRegistry.get_item_owner_nation(unit_id) == null:
			shared_units += 1
	var shared_buildings: int = 0
	for building_id: StringName in buildings.keys():
		if NationRegistry.get_item_owner_nation(building_id) == null:
			shared_buildings += 1
	assert_eq(shared_units + unique_units.size(), units.size(), "units = shared + nation-unique")
	assert_eq(shared_buildings + unique_buildings.size(), buildings.size(), "buildings = shared + nation-unique")
	assert_true(shared_units >= 54, "shared unit roster kept (>= 54), got %d" % shared_units)
	assert_true(shared_buildings >= 29, "shared building roster kept (>= 29), got %d" % shared_buildings)
	var buildable_ids: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	var shared_buildable: int = 0
	for building_id: StringName in buildable_ids:
		if NationRegistry.get_item_owner_nation(building_id) == null:
			shared_buildable += 1
	assert_true(shared_buildable >= 21, "shared buildable roster kept (>= 21), got %d" % shared_buildable)
	assert_eq(buildable_ids.size(), shared_buildable + 4, "buildable ids add exactly the 4 nation buildings")
	var age_unlocked: Dictionary = {}
	for raw_age: Variant in ages.values():
		var age: AgeDefinition = raw_age as AgeDefinition
		if age == null:
			continue
		for unit_id: StringName in age.unlocked_units:
			age_unlocked[unit_id] = age.age_id
		for building_id: StringName in age.unlocked_buildings:
			age_unlocked[building_id] = age.age_id
	var seen: Dictionary = {}
	for unit_id: StringName in unique_units:
		assert_true(units.has(unit_id), "unique unit %s exists" % String(unit_id))
		assert_false(seen.has(unit_id), "unique ids disjoint (unit %s)" % String(unit_id))
		assert_false(age_unlocked.has(unit_id), "unique unit %s never in age unlock lists" % String(unit_id))
		seen[unit_id] = true
	for building_id: StringName in unique_buildings:
		assert_true(buildings.has(building_id), "unique building %s exists" % String(building_id))
		assert_false(seen.has(building_id), "unique ids disjoint (building %s)" % String(building_id))
		assert_false(age_unlocked.has(building_id), "unique building %s never in age unlock lists" % String(building_id))
		seen[building_id] = true
	# Ownership lookups.
	for entry: Dictionary in EXPECTED_NATIONS:
		var definition: NationDefinition = NationRegistry.get_nation_definition(entry["id"] as StringName)
		for unit_id: StringName in entry["units"] as Array:
			assert_eq(NationRegistry.get_item_owner_nation(unit_id), definition)
			assert_true(NationRegistry.is_nation_unique_item(unit_id))
		for building_id: StringName in entry["buildings"] as Array:
			assert_eq(NationRegistry.get_item_owner_nation(building_id), definition)
			assert_true(NationRegistry.is_nation_unique_item(building_id))
	for shared_id: StringName in [&"unit.worker", &"unit.swordsman", &"unit.skirmisher", &"building.barracks", &"building.farm", &"building.monastery"]:
		assert_null(NationRegistry.get_item_owner_nation(shared_id), "%s is shared content" % String(shared_id))
		assert_false(NationRegistry.is_nation_unique_item(shared_id))
		assert_true(age_unlocked.has(shared_id), "%s stays unlocked through its age" % String(shared_id))
	# get_unlocking_age_definition resolves nation-unique items through the nation.
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"building.forgehold").age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"unit.dawnblade").age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"unit.luminarch").age_id, &"age.castle")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"unit.sandcaller").age_id, &"age.castle")
	assert_null(SkirmishContentRegistry.get_unlocking_age_definition(&"unit.does_not_exist"))
	# Shared age coverage: unique items add exactly 12 on top of age content.
	assert_eq(SkirmishContentRegistry.get_buildable_building_ids().size(), shared_buildable + unique_buildings.size())


func test_registry_validation_catches_broken_fixtures() -> void:
	var definitions: Dictionary = NationRegistry.get_nation_definitions().duplicate()
	var broken_dup: NationDefinition = (definitions[&"nation.ironvale"] as NationDefinition).duplicate(true) as NationDefinition
	broken_dup.nation_id = &"nation.ironvale"
	var dup_units: Array[StringName] = broken_dup.unique_units.duplicate()
	dup_units[0] = &"unit.dawnblade"
	broken_dup.unique_units = dup_units
	broken_dup.unique_unlock_ages = {
		&"unit.dawnblade": &"age.feudal", &"unit.runebreaker": &"age.castle", &"building.forgehold": &"age.feudal",
	}
	var dup_defs: Dictionary = NationRegistry.get_nation_definitions().duplicate()
	dup_defs[&"nation.ironvale"] = broken_dup
	var dup_errors: PackedStringArray = NationRegistry.validate_registry(dup_defs, SkirmishContentRegistry.get_unit_definitions(), SkirmishContentRegistry.get_building_definitions(), SkirmishContentRegistry.get_age_definitions())
	assert_true(_errors_contain(dup_errors, "claimed by both"), "double-claiming a unique unit must fail")
	# Missing unlock age entry.
	var no_age: NationDefinition = (NationRegistry.get_nation_definition(&"nation.thornwood") as NationDefinition).duplicate(true) as NationDefinition
	no_age.unique_unlock_ages = {&"unit.thornstalker": &"age.feudal", &"building.wardengrove_lodge": &"age.feudal"}
	var no_age_defs: Dictionary = NationRegistry.get_nation_definitions().duplicate()
	no_age_defs[&"nation.thornwood"] = no_age
	var no_age_errors: PackedStringArray = NationRegistry.validate_registry(no_age_defs, SkirmishContentRegistry.get_unit_definitions(), SkirmishContentRegistry.get_building_definitions(), SkirmishContentRegistry.get_age_definitions())
	assert_true(_errors_contain(no_age_errors, "no unique_unlock_ages entry"), "missing unlock-age entry must fail")
	# Nation-unique item wrongly listed in an age unlock list.
	var ages: Dictionary = SkirmishContentRegistry.get_age_definitions().duplicate()
	var feudal: AgeDefinition = (ages[&"age.feudal"] as AgeDefinition).duplicate(true) as AgeDefinition
	var polluted: Array[StringName] = feudal.unlocked_units.duplicate()
	polluted.append(&"unit.dawnblade")
	feudal.unlocked_units = polluted
	ages[&"age.feudal"] = feudal
	var age_errors: PackedStringArray = NationRegistry.validate_registry({}, SkirmishContentRegistry.get_unit_definitions(), SkirmishContentRegistry.get_building_definitions(), ages)
	assert_true(_errors_contain(age_errors, "must not be listed in age"), "unique item in age unlock list must fail")
	# Unknown unique item reference.
	var unknown: NationDefinition = (NationRegistry.get_nation_definition(&"nation.dunescar") as NationDefinition).duplicate(true) as NationDefinition
	var ghost_units: Array[StringName] = unknown.unique_units.duplicate()
	ghost_units[0] = &"unit.ghost_rider"
	unknown.unique_units = ghost_units
	unknown.unique_unlock_ages = {&"unit.ghost_rider": &"age.feudal", &"unit.sandcaller": &"age.castle", &"building.caravanserai": &"age.feudal"}
	var unknown_defs: Dictionary = NationRegistry.get_nation_definitions().duplicate()
	unknown_defs[&"nation.dunescar"] = unknown
	var unknown_errors: PackedStringArray = NationRegistry.validate_registry(unknown_defs, SkirmishContentRegistry.get_unit_definitions(), SkirmishContentRegistry.get_building_definitions(), SkirmishContentRegistry.get_age_definitions())
	assert_true(_errors_contain(unknown_errors, "declares unknown unit"), "unknown unique unit must fail")
	assert_eq(NationRegistry.validate_registry(), PackedStringArray(), "validation must be non-mutating")


func _errors_contain(errors: PackedStringArray, needle: String) -> bool:
	for error: String in errors:
		if error.contains(needle):
			return true
	return false


func test_random_nation_id_deterministic_and_hits_all() -> void:
	var sequence_a: Array[StringName] = []
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 20261227
	for _i: int in range(40):
		sequence_a.append(NationRegistry.get_random_nation_id(rng_a))
	var sequence_b: Array[StringName] = []
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 20261227
	for _i: int in range(40):
		sequence_b.append(NationRegistry.get_random_nation_id(rng_b))
	assert_eq(sequence_a, sequence_b, "same seed must produce the same roll sequence")
	var valid_ids: Array[StringName] = NationRegistry.get_nation_ids()
	var hits: Dictionary = {}
	for seed_value: int in range(1, 401):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var picked: StringName = NationRegistry.get_random_nation_id(rng)
		assert_true(valid_ids.has(picked), "random pick must be a valid nation id")
		hits[picked] = int(hits.get(picked, 0)) + 1
	assert_eq(hits.size(), 4, "random rolls must cover all four nations")
	for nation_id: StringName in valid_ids:
		assert_greater(float(hits.get(nation_id, 0)), 40.0, "%s should appear across 400 seeds" % String(nation_id))
	# Unseeded rolls stay valid.
	for _i: int in range(12):
		assert_true(valid_ids.has(NationRegistry.get_random_nation_id()), "unseeded random pick must be valid")


func test_resolve_nation_id_and_normalize_choices() -> void:
	assert_eq(NationRegistry.normalize_choice(&"random"), &"random")
	assert_eq(NationRegistry.normalize_choice(&""), &"random")
	assert_eq(NationRegistry.normalize_choice(&"nation.random"), &"random")
	assert_eq(NationRegistry.normalize_choice(&"aurelith"), &"nation.aurelith")
	assert_eq(NationRegistry.normalize_choice(&"nation.ironvale"), &"nation.ironvale")
	assert_eq(NationRegistry.normalize_choice("thornwood"), &"nation.thornwood")
	assert_eq(NationRegistry.normalize_choice(&"nation.atlantis"), &"")
	assert_eq(NationRegistry.normalize_choice(&"not a nation"), &"")
	assert_eq(NationRegistry.normalize_choice(42), &"")
	assert_true(NationRegistry.is_random_choice(&"random"))
	assert_true(NationRegistry.is_random_choice(&"nation.random"))
	assert_false(NationRegistry.is_random_choice(&"nation.aurelith"))
	assert_eq(NationRegistry.resolve_nation_id(&"nation.thornwood"), &"nation.thornwood")
	assert_eq(NationRegistry.resolve_nation_id(&"dunescar"), &"nation.dunescar")
	assert_eq(NationRegistry.resolve_nation_id(&"nation.atlantis"), &"nation.aurelith", "invalid explicit choice falls back to default")
	assert_eq(NationRegistry.resolve_nation_id(&"totally bogus"), &"nation.aurelith")
	# Random resolution through resolve_nation_id uses the supplied RNG deterministically.
	var rng_expected := RandomNumberGenerator.new()
	rng_expected.seed = 777
	var expected_pick: StringName = NationRegistry.get_random_nation_id(rng_expected)
	var rng_actual := RandomNumberGenerator.new()
	rng_actual.seed = 777
	assert_eq(NationRegistry.resolve_nation_id(&"random", rng_actual), expected_pick)
	var rng_empty := RandomNumberGenerator.new()
	rng_empty.seed = 777
	assert_eq(NationRegistry.resolve_nation_id(&"", rng_empty), expected_pick)
	var rng_auto := RandomNumberGenerator.new()
	rng_auto.seed = 777
	assert_eq(NationRegistry.resolve_nation_id(&"nation.random", rng_auto), expected_pick)
	assert_eq(NationRegistry.resolve_nation_id(&"unknown_choice"), &"nation.aurelith", "invalid choice falls back to the default player nation")


func test_nation_definition_validate_rejects_bad_data() -> void:
	var base: NationDefinition = NationRegistry.get_nation_definition(&"nation.aurelith")
	assert_not_null(base)
	if base == null:
		return
	var cases: Array[Dictionary] = [
		{"label": "empty name", "mutate": func(d: NationDefinition) -> void: d.display_name = "  ", "expect": "display_name"},
		{"label": "empty motto", "mutate": func(d: NationDefinition) -> void: d.motto = "", "expect": "motto"},
		{"label": "identical colours", "mutate": func(d: NationDefinition) -> void: d.accent_color = d.primary_color, "expect": "distinct"},
		{"label": "out of range colour", "mutate": func(d: NationDefinition) -> void: d.primary_color = Color(1.4, 0.5, 0.5, 1.0), "expect": "primary_color"},
		{"label": "transparent accent", "mutate": func(d: NationDefinition) -> void: d.accent_color = Color(0.5, 0.5, 0.5, 0.0), "expect": "accent_color"},
		{"label": "multiplier too high", "mutate": func(d: NationDefinition) -> void: d.gold_income_multiplier = 1.9, "expect": "gold_income_multiplier"},
		{"label": "multiplier too low", "mutate": func(d: NationDefinition) -> void: d.research_speed_multiplier = 0.2, "expect": "research_speed_multiplier"},
		{"label": "empty strengths", "mutate": func(d: NationDefinition) -> void: d.strengths = [], "expect": "strengths"},
		{"label": "duplicate weakness", "mutate": func(d: NationDefinition) -> void: d.weaknesses = ["−10% wood gathering", "−10% wood gathering"], "expect": "duplicate"},
		{"label": "duplicate unique", "mutate": func(d: NationDefinition) -> void: d.unique_buildings = [&"unit.dawnblade"], "expect": "building."},
		{"label": "overlapping unique", "mutate": func(d: NationDefinition) -> void: d.unique_units = [&"unit.dawnblade", &"unit.dawnblade"], "expect": "duplicate or overlapping"},
		{"label": "self reference", "mutate": func(d: NationDefinition) -> void: d.unique_units.append(&"nation.aurelith"), "expect": "nation itself"},
		{"label": "stray unlock key", "mutate": func(d: NationDefinition) -> void: d.unique_unlock_ages[&"unit.ghost"] = &"age.feudal", "expect": "not listed"},
		{"label": "invalid unlock age", "mutate": func(d: NationDefinition) -> void: d.unique_unlock_ages[&"unit.dawnblade"] = &"age.space", "expect": "invalid age"},
		{"label": "negative starting", "mutate": func(d: NationDefinition) -> void: d.starting_resources[&"gold"] = -5, "expect": "positive int"},
		{"label": "fractional starting", "mutate": func(d: NationDefinition) -> void: d.starting_resources[&"gold"] = 2.5, "expect": "positive int"},
		{"label": "unknown resource kind", "mutate": func(d: NationDefinition) -> void: d.starting_resources[&"mana"] = 5, "expect": "unsupported resource kind"},
	]
	for test_case: Dictionary in cases:
		var candidate: NationDefinition = base.duplicate(true) as NationDefinition
		var mutate: Callable = test_case["mutate"] as Callable
		mutate.call(candidate)
		var errors: PackedStringArray = candidate.validate()
		assert_true(_errors_contain(errors, String(test_case["expect"])), "%s must be rejected (got %s)" % [String(test_case["label"]), str(errors)])
	# A pristine deep copy still validates.
	var clean: NationDefinition = base.duplicate(true) as NationDefinition
	assert_eq(clean.validate(), PackedStringArray(), "deep copy of authored nation stays valid")
