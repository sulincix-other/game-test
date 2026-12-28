extends "res://tests/framework/test_case.gd"
## Domain and application tests for ages: AgeDefinition, authored data/ages/*.tres,
## registry age graph/unlock coverage, AgeService progression and age perk effects.

const AGE_DIR: String = "res://data/ages"
const NEUTRAL_ORDER_BUILDINGS: Array[StringName] = [
	&"building.town_center", &"building.campfire", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.blacksmith",
	&"building.workshop",
]

## Authored age roster per docs/AGES_CONTRACT.md (cost = get_advance_cost() dict).
const EXPECTED_AGES: Dictionary = {
	&"age.outpost": {
		"name": "Outpost Age", "order": 1, "cost": {"wood": 0, "stone": 0, "gold": 0}, "time": 5.0,
		"required": [], "pop": 0,
		"units": ["unit.worker", "unit.militia", "unit.swordsman", "unit.spearman", "unit.archer",
			"unit.crossbowman", "unit.cavalry", "unit.catapult", "unit.healer"],
		"buildings": ["building.town_center", "building.campfire", "building.house", "building.resource_camp", "building.barracks",
			"building.archery_range", "building.stable", "building.workshop",
			"building.watchtower", "building.blacksmith", "building.healing_shrine",
			"building.field"],
		"techs": ["tech.agriculture", "tech.bronze_weapons", "tech.fletching", "tech.husbandry", "tech.masonry"],
		"perks": {},
	},
	&"age.feudal": {
		"name": "Feudal Age", "order": 2,
		"cost": {"wood": 0, "stone": 0, "gold": 0, "food": 250}, "time": 45.0,
		"required": [], "pop": 5,
		"units": ["unit.skirmisher", "unit.longbowman", "unit.scout", "unit.war_hound", "unit.banner_bearer",
			"unit.rogue", "unit.mercenary", "unit.slinger", "unit.horse_archer", "unit.pikeman",
			"unit.fishing_boat", "unit.war_galley", "unit.hunter", "unit.axeman", "unit.outrider",
			"unit.scout_skiff", "unit.merchant_cog", "unit.transport_ship"],
		"buildings": ["building.wooden_wall", "building.stone_wall", "building.guard_tower",
			"building.market", "building.tavern", "building.dock",
			"building.hunting_lodge", "building.farm",
			"building.wooden_gate", "building.stone_gate",
			"building.barracks_veteran", "building.archery_range_veteran", "building.stable_veteran"],
		"techs": ["tech.toolmaking", "tech.iron_weapons", "tech.bodkin_arrow", "tech.scale_armor", "tech.conscription", "tech.chain_mail", "tech.hunting_tactics", "tech.reinforced_transports"],
		"perks": {"gather_rate_multiplier": 1.05},
	},
	&"age.castle": {
		"name": "Castle Age", "order": 3,
		"cost": {"wood": 0, "stone": 0, "gold": 70, "food": 180}, "time": 48.0,
		"required": ["building.barracks", "building.blacksmith"], "pop": 10,
		"units": ["unit.man_at_arms", "unit.halberdier", "unit.berserker", "unit.lancer", "unit.ballista",
			"unit.marksman", "unit.knight", "unit.royal_guard", "unit.battle_mage", "unit.alchemist",
			"unit.trebuchet", "unit.battering_ram", "unit.fire_thrower", "unit.ram_ship", "unit.fire_ship",
			"unit.foot_knight", "unit.templar", "unit.cataphract", "unit.monk", "unit.war_priest",
			"unit.priest", "unit.scorpion", "unit.bombard", "unit.assassin",
			"unit.ballista_galley", "unit.turtle_ship"],
		"buildings": ["building.reinforced_wall", "building.ballista_tower",
			"building.siege_foundry", "building.command_post", "building.university",
			"building.grand_armory", "building.monastery", "building.mill", "building.shipyard",
			"building.reinforced_gate",
			"building.barracks_elite", "building.archery_range_elite", "building.stable_elite"],
		"techs": ["tech.castle_engineering", "tech.veteran_arms", "tech.volley_tactics", "tech.arms_mastery", "tech.engineering_corps", "tech.armored_transports"],
		"perks": {"gather_rate_multiplier": 1.05, "unit_health_multiplier": 1.10, "building_health_multiplier": 1.10},
	},
	&"age.imperial": {
		"name": "Imperial Age", "order": 4,
		"cost": {"wood": 0, "stone": 0, "gold": 180, "food": 240}, "time": 65.0,
		"required": ["building.barracks", "building.blacksmith", "building.workshop"], "pop": 20,
		"units": ["unit.paladin", "unit.champion", "unit.flagship", "unit.archmage", "unit.dragoon", "unit.legionnaire", "unit.warlord", "unit.bombard_galleon"],
		"buildings": ["building.grand_bastion", "building.bazaar", "building.great_wall", "building.great_gate"],
		"techs": ["tech.imperial_guard", "tech.imperial_logistics", "tech.imperial_administration"],
		"perks": {
			"gather_rate_multiplier": 1.10, "melee_damage_multiplier": 1.10, "ranged_damage_multiplier": 1.10,
			"unit_health_multiplier": 1.20, "building_health_multiplier": 1.15,
			"tower_damage_multiplier": 1.10, "train_time_multiplier": 0.85,
		},
	},
}


var _age_started: Array[Dictionary] = []
var _age_completed: Array[Dictionary] = []


func before_each() -> void:
	_age_started.clear()
	_age_completed.clear()


func _track_age_service(service: AgeService) -> void:
	_age_started.clear()
	_age_completed.clear()
	service.age_advance_started.connect(func(player_id: int, target_age_id: StringName) -> void:
		_age_started.append({"player_id": player_id, "target": target_age_id})
	)
	service.age_advanced.connect(func(player_id: int, previous_age_id: StringName, new_age_id: StringName) -> void:
		_age_completed.append({"player_id": player_id, "previous": previous_age_id, "new": new_age_id})
	)


func _make_age_service(definitions: Variant) -> AgeService:
	var service: AgeService = AgeService.new()
	service.configure(definitions)
	add_root_node(service)
	_track_age_service(service)
	return service


func _age_started_log() -> Array[String]:
	var log: Array[String] = []
	for entry: Dictionary in _age_started:
		log.append("%d:%s" % [int(entry["player_id"]), String(entry["target"])])
	return log


func _age_completed_log() -> Array[String]:
	var log: Array[String] = []
	for entry: Dictionary in _age_completed:
		log.append("%d:%s>%s" % [int(entry["player_id"]), String(entry["previous"]), String(entry["new"])])
	return log


func _ids(names: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for name: Variant in names:
		result.append(StringName(String(name)))
	return result


func _to_strings(ids: Array[StringName]) -> Array[String]:
	var result: Array[String] = []
	for id: StringName in ids:
		result.append(String(id))
	return result


func _load_authored_ages() -> Array[AgeDefinition]:
	var ages: Array[AgeDefinition] = []
	var directory: DirAccess = DirAccess.open(AGE_DIR)
	if directory == null:
		fail("could not open %s" % AGE_DIR)
		return ages
	var file_names: Array[String] = []
	for file_name: String in directory.get_files():
		if file_name.ends_with(".tres"):
			file_names.append(file_name)
	file_names.sort()
	for file_name: String in file_names:
		var path: String = AGE_DIR.path_join(file_name)
		var definition: AgeDefinition = load(path) as AgeDefinition
		if definition == null:
			fail("failed to load AgeDefinition at %s" % path)
			continue
		assert_eq(String(definition.age_id), "age." + file_name.get_basename(), "age_id must match filename %s" % file_name)
		ages.append(definition)
	return ages


func _make_age(age_id: StringName, age_order: int) -> AgeDefinition:
	var definition: AgeDefinition = AgeDefinition.new()
	definition.age_id = age_id
	definition.display_name = "Test %s" % String(age_id)
	definition.description = "Test age."
	definition.order = age_order
	definition.advance_wood_cost = 10
	definition.advance_stone_cost = 5
	definition.advance_gold_cost = 2
	definition.advance_time_seconds = 4.0
	definition.required_buildings = []
	definition.unlocked_units = []
	definition.unlocked_buildings = []
	definition.unlocked_technologies = []
	definition.population_bonus = 0
	return definition


func _neutral_perks() -> Dictionary:
	return {
		"gather_rate_multiplier": 1.0, "build_speed_multiplier": 1.0, "melee_damage_multiplier": 1.0,
		"ranged_damage_multiplier": 1.0, "unit_health_multiplier": 1.0, "move_speed_multiplier": 1.0,
		"building_health_multiplier": 1.0, "tower_damage_multiplier": 1.0, "train_time_multiplier": 1.0,
		"ranged_range_bonus": 0.0,
	}


func _has_error_containing(errors: PackedStringArray, fragment: String) -> bool:
	for message: String in errors:
		if message.to_lower().contains(fragment.to_lower()):
			return true
	return false


func test_authored_age_definitions_load_and_validate() -> void:
	var ages: Array[AgeDefinition] = _load_authored_ages()
	assert_eq(ages.size(), 4, "exactly 4 authored ages expected")
	assert_eq(EXPECTED_AGES.size(), 4)
	for definition: AgeDefinition in ages:
		var id: StringName = definition.age_id
		assert_true(EXPECTED_AGES.has(id), "unexpected age id %s" % String(id))
		assert_eq(definition.validate(), PackedStringArray(), "validation errors for %s" % String(id))
		assert_true(definition.is_valid(), "%s must be valid" % String(id))
		if not EXPECTED_AGES.has(id):
			continue
		var expected: Dictionary = EXPECTED_AGES[id]
		assert_eq(definition.display_name, String(expected["name"]))
		assert_false(definition.description.strip_edges().is_empty())
		assert_eq(definition.order, int(expected["order"]))
		assert_eq(definition.get_advance_cost(), expected["cost"] as Dictionary)
		assert_almost_eq(definition.advance_time_seconds, float(expected["time"]), 0.00001)
		assert_eq(_to_strings(definition.required_buildings), expected["required"], "required_buildings of %s" % String(id))
		assert_eq(_to_strings(definition.unlocked_units), expected["units"], "unlocked_units of %s" % String(id))
		assert_eq(_to_strings(definition.unlocked_buildings), expected["buildings"], "unlocked_buildings of %s" % String(id))
		assert_eq(_to_strings(definition.unlocked_technologies), expected["techs"], "unlocked_technologies of %s" % String(id))
		assert_eq(definition.population_bonus, int(expected["pop"]), "population_bonus of %s" % String(id))
		# Perks: canonical 10 keys, listed overrides applied, everything else neutral.
		var perks: Dictionary = definition.get_perk_effects()
		var expected_perks: Dictionary = _neutral_perks()
		for key: String in (expected["perks"] as Dictionary).keys():
			expected_perks[key] = float((expected["perks"] as Dictionary)[key])
		assert_eq(perks.size(), 10, "perk key count of %s" % String(id))
		assert_eq(perks, expected_perks, "perk effects of %s" % String(id))
		assert_eq(definition.is_first_age(), id == &"age.outpost")
		assert_eq(definition.host_building_id, &"building.town_center", "host_building_id of %s" % String(id))
	# Registry files match the authored directory one-to-one.
	assert_eq(SkirmishContentRegistry.AGE_FILES.keys(), _ids(["age.outpost", "age.feudal", "age.castle", "age.imperial"]))


func test_registry_age_order_coverage_and_helpers() -> void:
	assert_eq(SkirmishContentRegistry.get_age_ids(), _ids(["age.outpost", "age.feudal", "age.castle", "age.imperial"]))
	assert_eq(SkirmishContentRegistry.get_age_definitions().size(), 4)
	assert_eq(SkirmishContentRegistry.get_technology_ids().size(), 22)
	assert_eq(SkirmishContentRegistry.get_technology_definitions().size(), 22)
	assert_eq(SkirmishContentRegistry.get_technology_definition(&"tech.imperial_guard").tier, 4)
	assert_null(SkirmishContentRegistry.get_technology_definition(&"tech.missing"))
	assert_eq(SkirmishContentRegistry.get_age_definition(&"age.castle").order, 3)
	assert_null(SkirmishContentRegistry.get_age_definition(&"age.missing"))
	assert_eq(SkirmishContentRegistry.validate_ages(), PackedStringArray(), "authored age graph must validate cleanly")

	# 61 shared units, 42 shared buildings and 22 technologies are each unlocked
	# exactly once through age lists; 8 units and 4 buildings are nation-unique.
	var unit_defs: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	var building_defs: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var tech_defs: Dictionary = SkirmishContentRegistry.get_technology_definitions()
	var unlock_counts: Dictionary = {}
	for age_id: StringName in SkirmishContentRegistry.get_age_ids():
		var age: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		for item_id: StringName in age.unlocked_units + age.unlocked_buildings + age.unlocked_technologies:
			unlock_counts[item_id] = int(unlock_counts.get(item_id, 0)) + 1
	assert_eq(unit_defs.size(), 69)
	assert_eq(building_defs.size(), 46)
	assert_eq(tech_defs.size(), 22)
	for unit_id: StringName in unit_defs.keys():
		if NationRegistry.is_nation_unique_item(unit_id):
			assert_eq(int(unlock_counts.get(unit_id, 0)), 0, "unique unit %s not in age lists" % String(unit_id))
			continue
		assert_eq(int(unlock_counts.get(unit_id, 0)), 1, "unit %s unlocked exactly once" % String(unit_id))
	for building_id: StringName in building_defs.keys():
		if NationRegistry.is_nation_unique_item(building_id):
			assert_eq(int(unlock_counts.get(building_id, 0)), 0, "unique building %s not in age lists" % String(building_id))
			continue
		assert_eq(int(unlock_counts.get(building_id, 0)), 1, "building %s unlocked exactly once" % String(building_id))
	for tech_id: StringName in tech_defs.keys():
		assert_eq(int(unlock_counts.get(tech_id, 0)), 1, "tech %s unlocked exactly once" % String(tech_id))
	assert_eq(unlock_counts.size(), 61 + 42 + 22)

	# Cumulative unlocked sets grow with age and reach the full roster at Castle.
	var outpost: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(1)
	assert_eq(outpost["units"].size(), 9)
	assert_eq(outpost["buildings"].size(), 12)
	assert_eq(outpost["technologies"].size(), 5)
	var feudal: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(2)
	assert_eq(feudal["units"].size(), 27)
	assert_eq(feudal["buildings"].size(), 25)
	assert_eq(feudal["technologies"].size(), 13)
	var castle: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(3)
	assert_eq(castle["units"].size(), 53)
	assert_eq(castle["buildings"].size(), 38)
	assert_eq(castle["technologies"].size(), 19)
	var imperial: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(4)
	assert_eq(imperial["units"].size(), 61)
	assert_eq(imperial["buildings"].size(), 42)
	assert_eq(imperial["technologies"].size(), 22)
	assert_true((SkirmishContentRegistry.get_unlocked_ids_up_to(0)["units"] as Array[StringName]).is_empty())
	assert_true((outpost["buildings"] as Array[StringName]).has(&"building.town_center"))
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"building.town_center").age_id, &"age.outpost")
	# Upgrade-only targets are unlocked in the same age as their upgrade source chain.
	assert_true((feudal["buildings"] as Array[StringName]).has(&"building.guard_tower"))
	assert_false((feudal["buildings"] as Array[StringName]).has(&"building.ballista_tower"))
	assert_true((castle["buildings"] as Array[StringName]).has(&"building.ballista_tower"))
	assert_true((castle["buildings"] as Array[StringName]).has(&"building.reinforced_wall"))
	assert_true((feudal["buildings"] as Array[StringName]).has(&"building.market"))
	assert_true((feudal["buildings"] as Array[StringName]).has(&"building.tavern"))
	assert_false((castle["buildings"] as Array[StringName]).has(&"building.grand_bastion"))
	assert_true((castle["buildings"] as Array[StringName]).has(&"building.command_post"))
	assert_true((castle["buildings"] as Array[StringName]).has(&"building.siege_foundry"))
	assert_true((castle["buildings"] as Array[StringName]).has(&"building.university"))
	assert_true((imperial["buildings"] as Array[StringName]).has(&"building.grand_bastion"))
	assert_true((feudal["units"] as Array[StringName]).has(&"unit.rogue"))
	assert_true((castle["units"] as Array[StringName]).has(&"unit.trebuchet"))
	assert_true((imperial["units"] as Array[StringName]).has(&"unit.paladin"))

	# Unlocking-age lookup for units, buildings and technologies.
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"unit.worker").age_id, &"age.outpost")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"unit.skirmisher").age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"unit.man_at_arms").age_id, &"age.castle")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"building.guard_tower").age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"building.reinforced_wall").age_id, &"age.castle")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.agriculture").age_id, &"age.outpost")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.toolmaking").age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.veteran_arms").age_id, &"age.castle")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.imperial_guard").age_id, &"age.imperial")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.chain_mail").age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.hunting_tactics").age_id, &"age.feudal")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.arms_mastery").age_id, &"age.castle")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.engineering_corps").age_id, &"age.castle")
	assert_eq(SkirmishContentRegistry.get_unlocking_age_definition(&"tech.imperial_administration").age_id, &"age.imperial")
	assert_null(SkirmishContentRegistry.get_unlocking_age_definition(&"unit.missing"))
	assert_null(SkirmishContentRegistry.get_unlocking_age_definition(&""))


func test_age_definition_validation_rejects_invalid_fields() -> void:
	var baseline: AgeDefinition = _make_age(&"age.test", 2)
	assert_eq(baseline.validate(), PackedStringArray())
	assert_true(baseline.is_valid())
	assert_false(baseline.is_first_age())
	assert_eq(baseline.get_advance_cost(), {"wood": 10, "stone": 5, "gold": 2})

	var bad: AgeDefinition = _make_age(&"age.test", 2)
	bad.age_id = &"  "
	assert_true(_has_error_containing(bad.validate(), "age_id"))
	bad = _make_age(&"age.test", 2)
	bad.display_name = ""
	assert_true(_has_error_containing(bad.validate(), "display_name"))
	for bad_order: int in [0, -1, 5, 99]:
		bad = _make_age(&"age.test", bad_order)
		assert_true(_has_error_containing(bad.validate(), "order"), "order %d must be rejected" % bad_order)
	for order_value: int in [1, 2, 3, 4]:
		assert_true(_make_age(&"age.test", order_value).is_valid(), "order %d must be accepted" % order_value)
	for field: String in ["advance_wood_cost", "advance_stone_cost", "advance_gold_cost"]:
		bad = _make_age(&"age.test", 2)
		bad.set(field, -1)
		assert_true(_has_error_containing(bad.validate(), "negative"), "%s must not be negative" % field)
	for bad_time: float in [0.0, -1.0, NAN, INF, -INF]:
		bad = _make_age(&"age.test", 2)
		bad.advance_time_seconds = bad_time
		assert_true(_has_error_containing(bad.validate(), "advance_time_seconds"), "time %s must be rejected" % str(bad_time))
	bad = _make_age(&"age.test", 2)
	bad.population_bonus = -1
	assert_true(_has_error_containing(bad.validate(), "population_bonus"))
	bad = _make_age(&"age.test", 2)
	bad.population_bonus = 0
	assert_true(bad.is_valid(), "zero population bonus is allowed")
	# Id lists: empty and duplicate entries rejected.
	for list_field: String in ["required_buildings", "unlocked_units", "unlocked_buildings", "unlocked_technologies"]:
		bad = _make_age(&"age.test", 2)
		bad.set(list_field, _ids([""]))
		assert_true(_has_error_containing(bad.validate(), "empty"), "%s must reject empty ids" % list_field)
		bad = _make_age(&"age.test", 2)
		bad.set(list_field, _ids(["item.dup", "item.dup"]))
		assert_true(_has_error_containing(bad.validate(), "duplicate"), "%s must reject duplicate ids" % list_field)

	# Perk bounds: multipliers [0.1, 5.0], ranged_range_bonus [0, 20], finite only.
	for field: String in [
		"gather_rate_multiplier", "build_speed_multiplier", "melee_damage_multiplier",
		"ranged_damage_multiplier", "unit_health_multiplier", "building_health_multiplier",
		"tower_damage_multiplier", "train_time_multiplier",
	]:
		for bad_multiplier: float in [0.0, -1.0, 0.05, 5.5, NAN, INF]:
			bad = _make_age(&"age.test", 2)
			bad.set(field, bad_multiplier)
			assert_false(bad.is_valid(), "%s=%s must be rejected" % [field, str(bad_multiplier)])
		for good_multiplier: float in [0.1, 1.0, 5.0]:
			bad = _make_age(&"age.test", 2)
			bad.set(field, good_multiplier)
			assert_true(bad.is_valid(), "%s=%s must be accepted" % [field, str(good_multiplier)])
	for bad_bonus: float in [-0.01, -2.0, 20.01, NAN, INF]:
		bad = _make_age(&"age.test", 2)
		bad.ranged_range_bonus = bad_bonus
		assert_false(bad.is_valid(), "ranged_range_bonus=%s must be rejected" % str(bad_bonus))
	for good_bonus: float in [0.0, 2.0, 20.0]:
		bad = _make_age(&"age.test", 2)
		bad.ranged_range_bonus = good_bonus
		assert_true(bad.is_valid(), "ranged_range_bonus=%s must be accepted" % str(good_bonus))

	# Perk dictionary contract: canonical 10 keys, fresh copy every call.
	var perks: Dictionary = _make_age(&"age.test", 2).get_perk_effects()
	assert_eq(perks, _neutral_perks())
	assert_eq(perks.size(), 10)
	var custom: AgeDefinition = _make_age(&"age.test", 2)
	custom.gather_rate_multiplier = 1.2
	custom.train_time_multiplier = 0.8
	custom.ranged_range_bonus = 1.5
	var custom_perks: Dictionary = custom.get_perk_effects()
	assert_almost_eq(float(custom_perks["gather_rate_multiplier"]), 1.2, 0.00001)
	assert_almost_eq(float(custom_perks["train_time_multiplier"]), 0.8, 0.00001)
	assert_almost_eq(float(custom_perks["ranged_range_bonus"]), 1.5, 0.00001)
	assert_almost_eq(float(custom_perks["move_speed_multiplier"]), 1.0, 0.00001, "ages never modify move speed")
	custom_perks["gather_rate_multiplier"] = 99.0
	assert_almost_eq(float(custom.get_perk_effects()["gather_rate_multiplier"]), 1.2, 0.00001, "perk dict must be fresh")


func _synthetic_age_world() -> Dictionary:
	var first: AgeDefinition = _make_age(&"age.first", 1)
	first.advance_wood_cost = 0
	first.advance_stone_cost = 0
	first.advance_gold_cost = 0
	first.unlocked_units = _ids(["unit.a"])
	first.unlocked_buildings = _ids(["building.a"])
	first.unlocked_technologies = _ids(["tech.a"])
	var second: AgeDefinition = _make_age(&"age.second", 2)
	second.required_buildings = _ids(["building.a"])
	second.unlocked_units = _ids(["unit.b"])
	second.unlocked_buildings = _ids(["building.b"])
	second.unlocked_technologies = _ids(["tech.b"])
	var unit_a: UnitDefinition = UnitDefinition.new()
	unit_a.unit_id = &"unit.a"
	var unit_b: UnitDefinition = UnitDefinition.new()
	unit_b.unit_id = &"unit.b"
	var building_a: BuildingDefinition = BuildingDefinition.new()
	building_a.building_id = &"building.a"
	building_a.buildable = true
	var building_b: BuildingDefinition = BuildingDefinition.new()
	building_b.building_id = &"building.b"
	building_b.buildable = true
	var tech_a: TechnologyDefinition = TechnologyDefinition.new()
	tech_a.tech_id = &"tech.a"
	var tech_b: TechnologyDefinition = TechnologyDefinition.new()
	tech_b.tech_id = &"tech.b"
	return {
		"ages": {&"age.first": first, &"age.second": second},
		"units": {&"unit.a": unit_a, &"unit.b": unit_b},
		"buildings": {&"building.a": building_a, &"building.b": building_b},
		"techs": {&"tech.a": tech_a, &"tech.b": tech_b},
	}


func _validate_world(world: Dictionary) -> PackedStringArray:
	return SkirmishContentRegistry.get_age_validation_errors(
		world["ages"] as Dictionary, world["units"] as Dictionary,
		world["buildings"] as Dictionary, world["techs"] as Dictionary
	)


func test_registry_age_validation_catches_broken_graphs() -> void:
	var world: Dictionary = _synthetic_age_world()
	assert_eq(_validate_world(world), PackedStringArray(), "synthetic baseline world must validate")

	# Contiguous orders 1..N with unique orders.
	world = _synthetic_age_world()
	(world["ages"][&"age.second"] as AgeDefinition).order = 3
	assert_true(_has_error_containing(_validate_world(world), "contiguous"))
	world = _synthetic_age_world()
	(world["ages"][&"age.second"] as AgeDefinition).order = 1
	assert_true(_has_error_containing(_validate_world(world), "shares order"))

	# First age: zero cost and no required buildings.
	world = _synthetic_age_world()
	(world["ages"][&"age.first"] as AgeDefinition).advance_gold_cost = 5
	assert_true(_has_error_containing(_validate_world(world), "zero advance cost"))
	world = _synthetic_age_world()
	(world["ages"][&"age.first"] as AgeDefinition).required_buildings = _ids(["building.a"])
	assert_true(_has_error_containing(_validate_world(world), "must not require"))

	# Required buildings must exist and be buildable (not upgrade-only).
	world = _synthetic_age_world()
	(world["ages"][&"age.second"] as AgeDefinition).required_buildings = _ids(["building.ghost"])
	assert_true(_has_error_containing(_validate_world(world), "unknown building"))
	world = _synthetic_age_world()
	(world["buildings"][&"building.b"] as BuildingDefinition).buildable = false
	(world["ages"][&"age.second"] as AgeDefinition).required_buildings = _ids(["building.b"])
	assert_true(_has_error_containing(_validate_world(world), "upgrade-only"))

	# Unlock references must exist and no item may be unlocked twice.
	world = _synthetic_age_world()
	(world["ages"][&"age.second"] as AgeDefinition).unlocked_units.append(&"unit.ghost")
	assert_true(_has_error_containing(_validate_world(world), "unknown unit"))
	world = _synthetic_age_world()
	(world["ages"][&"age.second"] as AgeDefinition).unlocked_buildings.append(&"building.ghost")
	assert_true(_has_error_containing(_validate_world(world), "unknown building"))
	world = _synthetic_age_world()
	(world["ages"][&"age.second"] as AgeDefinition).unlocked_technologies.append(&"tech.ghost")
	assert_true(_has_error_containing(_validate_world(world), "unknown technology"))
	world = _synthetic_age_world()
	(world["ages"][&"age.second"] as AgeDefinition).unlocked_units.append(&"unit.a")
	assert_true(_has_error_containing(_validate_world(world), "unlocked by both"))

	# Cumulative coverage: every unit, building and technology needs an age.
	world = _synthetic_age_world()
	var orphan_unit: UnitDefinition = UnitDefinition.new()
	orphan_unit.unit_id = &"unit.orphan"
	(world["units"] as Dictionary)[&"unit.orphan"] = orphan_unit
	assert_true(_has_error_containing(_validate_world(world), "unit 'unit.orphan' is not unlocked"))
	world = _synthetic_age_world()
	var orphan_building: BuildingDefinition = BuildingDefinition.new()
	orphan_building.building_id = &"building.orphan"
	orphan_building.buildable = true
	(world["buildings"] as Dictionary)[&"building.orphan"] = orphan_building
	assert_true(_has_error_containing(_validate_world(world), "building 'building.orphan' is not unlocked"))
	world = _synthetic_age_world()
	var orphan_tech: TechnologyDefinition = TechnologyDefinition.new()
	orphan_tech.tech_id = &"tech.orphan"
	(world["techs"] as Dictionary)[&"tech.orphan"] = orphan_tech
	assert_true(_has_error_containing(_validate_world(world), "technology 'tech.orphan' is not unlocked"))

	# Key/id agreement, duplicate ids, non-definition entries, invalid definitions.
	world = _synthetic_age_world()
	var first_definition: AgeDefinition = world["ages"][&"age.first"] as AgeDefinition
	world["ages"] = {&"age.other": first_definition, &"age.second": world["ages"][&"age.second"]}
	assert_true(_has_error_containing(_validate_world(world), "does not match"))
	world = _synthetic_age_world()
	world["ages"] = {&"age.first": world["ages"][&"age.first"], &"age.copy": (world["ages"][&"age.first"] as AgeDefinition).duplicate()}
	assert_true(_has_error_containing(_validate_world(world), "duplicate age id"))
	world = _synthetic_age_world()
	world["ages"][&"age.bad"] = "not an age"
	assert_true(_has_error_containing(_validate_world(world), "not an AgeDefinition"))
	world = _synthetic_age_world()
	(world["ages"][&"age.second"] as AgeDefinition).display_name = ""
	assert_true(_has_error_containing(_validate_world(world), "display_name"))
	# Only invalid ages configured -> contiguity/coverage errors instead of crashes.
	world = _synthetic_age_world()
	world["ages"] = {&"age.first": world["ages"][&"age.second"]}
	assert_true(_has_error_containing(_validate_world(world), "contiguous"))


func test_age_service_configures_and_reports_first_age() -> void:
	var empty_service: AgeService = _make_age_service([])
	assert_eq(empty_service.get_current_age(1), &"")
	assert_eq(empty_service.get_current_age_order(1), 0)
	assert_null(empty_service.get_current_age_definition(1))
	assert_null(empty_service.get_next_age_definition(1))
	assert_false(empty_service.is_advancing(1))
	assert_eq(empty_service.get_advancing_to(1), &"")
	assert_almost_eq(empty_service.get_advance_progress(1), 0.0, 0.00001)
	assert_almost_eq(empty_service.get_advance_remaining(1), 0.0, 0.00001)
	assert_eq(empty_service.get_population_bonus(1), 0)
	assert_eq(empty_service.get_perk_effects(1), _neutral_perks())
	assert_eq(empty_service.can_start_advance(1, []), {"ok": false, "reason": &"max_age"})
	assert_eq(empty_service.start_advance(1, []), {"ok": false, "reason": &"max_age"})
	assert_eq(_age_started_log(), [])

	# Dictionary input: ages are sorted by order regardless of input order.
	var service: AgeService = _make_age_service(SkirmishContentRegistry.get_age_definitions())
	assert_false(service.is_auto_process(), "auto-processing must default to off")
	assert_eq(service.get_current_age(1), &"age.outpost", "unconfigured player starts in the lowest-order age")
	assert_eq(service.get_current_age_order(1), 1)
	assert_eq(service.get_current_age_definition(1).age_id, &"age.outpost")
	assert_eq(service.get_next_age_definition(1).age_id, &"age.feudal")
	assert_eq(service.get_advancing_to(1), &"")
	assert_false(service.is_advancing(1))
	assert_eq(service.get_population_bonus(1), 0)
	assert_eq(service.get_perk_effects(1), _neutral_perks())
	assert_almost_eq(service.get_advance_progress(1), 0.0, 0.00001)
	assert_almost_eq(service.get_advance_remaining(1), 0.0, 0.00001)
	# Feudal has no building requirements.
	assert_eq(service.can_start_advance(1, []), {"ok": true, "reason": &"ok"})

	# Array input given out of order must sort by order.
	var shuffled: Array[AgeDefinition] = []
	for age_id: StringName in _ids(["age.imperial", "age.feudal", "age.outpost", "age.castle"]):
		shuffled.append(SkirmishContentRegistry.get_age_definition(age_id))
	var sorted_service: AgeService = _make_age_service(shuffled)
	assert_eq(sorted_service.get_current_age(1), &"age.outpost")
	assert_eq(sorted_service.get_next_age_definition(1).age_id, &"age.feudal")
	assert_eq(sorted_service.get_current_age_definition(1).order, 1)
	var feudal_time: float = (SkirmishContentRegistry.get_age_definition(&"age.feudal") as AgeDefinition).research_time
	# configure_player is idempotent and initializes new players at the first age.
	sorted_service.configure_player(7)
	assert_eq(sorted_service.get_current_age(7), &"age.outpost")
	sorted_service.start_advance(7, [])
	sorted_service.advance(feudal_time)
	assert_eq(sorted_service.get_current_age(7), &"age.feudal")
	sorted_service.configure_player(7)
	assert_eq(sorted_service.get_current_age(7), &"age.feudal", "configure_player must preserve existing progress")
	# Garbage input clears to an unconfigured state.
	sorted_service.configure(null)
	assert_eq(sorted_service.get_current_age(7), &"")


func test_age_service_advance_gating_requirements_and_perks() -> void:
	var service: AgeService = _make_age_service(SkirmishContentRegistry.get_age_definitions())
	service.configure_player(1)
	var feudal_time: float = (SkirmishContentRegistry.get_age_definition(&"age.feudal") as AgeDefinition).research_time
	var castle_time: float = (SkirmishContentRegistry.get_age_definition(&"age.castle") as AgeDefinition).research_time
	var imperial_time: float = (SkirmishContentRegistry.get_age_definition(&"age.imperial") as AgeDefinition).research_time

	# Outpost -> Feudal: no requirements.
	var started: Dictionary = service.start_advance(1, [])
	assert_eq(started, {"ok": true, "reason": &"ok"})
	assert_eq(_age_started_log(), ["1:age.feudal"])
	assert_true(service.is_advancing(1))
	assert_eq(service.get_advancing_to(1), &"age.feudal")
	assert_eq(service.can_start_advance(1, []), {"ok": false, "reason": &"advancing"})
	assert_eq(service.start_advance(1, []), {"ok": false, "reason": &"advancing"})
	assert_eq(_age_started_log().size(), 1, "rejected start must not emit again")
	assert_almost_eq(service.get_advance_progress(1), 0.0, 0.00001)
	assert_almost_eq(service.get_advance_remaining(1), feudal_time, 0.00001)
	service.advance(feudal_time * 0.5)
	assert_almost_eq(service.get_advance_progress(1), 0.5, 0.00001)
	assert_almost_eq(service.get_advance_remaining(1), feudal_time * 0.5, 0.00001)
	assert_eq(service.get_current_age(1), &"age.outpost", "current age must not change before completion")
	assert_eq(_age_completed_log(), [])
	service.advance(feudal_time * 0.5)
	assert_eq(service.get_current_age(1), &"age.feudal")
	assert_eq(service.get_current_age_order(1), 2)
	assert_false(service.is_advancing(1))
	assert_eq(service.get_advancing_to(1), &"")
	assert_almost_eq(service.get_advance_progress(1), 0.0, 0.00001)
	assert_almost_eq(service.get_advance_remaining(1), 0.0, 0.00001)
	assert_eq(_age_completed_log(), ["1:age.outpost>age.feudal"])
	assert_eq(service.get_population_bonus(1), 5)
	var feudal_perks: Dictionary = service.get_perk_effects(1)
	assert_eq(feudal_perks.size(), 10)
	assert_almost_eq(float(feudal_perks["gather_rate_multiplier"]), 1.05, 0.00001)
	assert_almost_eq(float(feudal_perks["unit_health_multiplier"]), 1.0, 0.00001)
	assert_eq(service.get_next_age_definition(1).age_id, &"age.castle")

	# Feudal -> Castle requires completed barracks AND blacksmith.
	assert_eq(service.can_start_advance(1, _ids(["building.barracks"])), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.can_start_advance(1, _ids(["building.blacksmith"])), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.can_start_advance(1, []), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.start_advance(1, _ids(["building.barracks"])), {"ok": false, "reason": &"missing_building"})
	assert_false(service.is_advancing(1))
	assert_eq(service.get_current_age(1), &"age.feudal")
	assert_eq(_age_started_log().size(), 1, "missing_building must not emit started")
	var castle_requirements: Array[StringName] = _ids(["building.barracks", "building.blacksmith"])
	assert_eq(service.can_start_advance(1, castle_requirements), {"ok": true, "reason": &"ok"})
	assert_true(bool(service.start_advance(1, castle_requirements)["ok"]))
	service.advance(castle_time - 1.0)
	assert_eq(service.get_current_age(1), &"age.feudal")
	service.advance(1.0)
	assert_eq(service.get_current_age(1), &"age.castle")
	assert_eq(service.get_population_bonus(1), 10)
	var castle_perks: Dictionary = service.get_perk_effects(1)
	assert_almost_eq(float(castle_perks["unit_health_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(castle_perks["building_health_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(castle_perks["gather_rate_multiplier"]), 1.05, 0.00001)

	# Castle -> Imperial requires workshop as well.
	assert_eq(service.can_start_advance(1, castle_requirements), {"ok": false, "reason": &"missing_building"})
	var imperial_requirements: Array[StringName] = _ids(["building.barracks", "building.blacksmith", "building.workshop"])
	assert_true(bool(service.can_start_advance(1, imperial_requirements)["ok"]))
	assert_true(bool(service.start_advance(1, imperial_requirements)["ok"]))
	assert_eq(service.get_advancing_to(1), &"age.imperial")
	service.advance(imperial_time)
	assert_eq(service.get_current_age(1), &"age.imperial")
	assert_eq(service.get_current_age_order(1), 4)
	assert_eq(service.get_population_bonus(1), 20)
	assert_null(service.get_next_age_definition(1))
	var imperial_perks: Dictionary = service.get_perk_effects(1)
	assert_almost_eq(float(imperial_perks["gather_rate_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(imperial_perks["melee_damage_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(imperial_perks["ranged_damage_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(imperial_perks["unit_health_multiplier"]), 1.20, 0.00001)
	assert_almost_eq(float(imperial_perks["building_health_multiplier"]), 1.15, 0.00001)
	assert_almost_eq(float(imperial_perks["tower_damage_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(imperial_perks["train_time_multiplier"]), 0.85, 0.00001)
	assert_almost_eq(float(imperial_perks["ranged_range_bonus"]), 0.0, 0.00001)

	# Max age blocks further advances.
	assert_eq(service.can_start_advance(1, imperial_requirements), {"ok": false, "reason": &"max_age"})
	assert_eq(service.start_advance(1, imperial_requirements), {"ok": false, "reason": &"max_age"})
	assert_eq(_age_completed_log(), [
		"1:age.outpost>age.feudal", "1:age.feudal>age.castle", "1:age.castle>age.imperial",
	])


func test_age_service_advance_timing_signals_and_reset() -> void:
	var service: AgeService = _make_age_service(SkirmishContentRegistry.get_age_definitions())
	service.configure_player(1)
	service.start_advance(1, [])
	# Non-positive or non-finite deltas are ignored.
	for bad_delta: float in [0.0, -0.0, -1.0, -14.0, NAN, INF, -INF]:
		service.advance(bad_delta)
		assert_almost_eq(service.get_advance_progress(1), 0.0, 0.000001, "delta %s must be ignored" % str(bad_delta))
		assert_true(service.is_advancing(1))
	# Excess time is discarded: one advance completes per completion, no chaining.
	service.advance(100.0)
	assert_eq(service.get_current_age(1), &"age.feudal")
	assert_false(service.is_advancing(1))
	assert_eq(_age_completed_log(), ["1:age.outpost>age.feudal"])
	service.advance(100.0)
	assert_eq(service.get_current_age(1), &"age.feudal")
	assert_eq(_age_completed_log().size(), 1, "completed advance must not emit again")

	# Floating point residue: elapsed 0.9999999s of a 1.0s synthetic advance completes.
	var first: AgeDefinition = _make_age(&"age.first", 1)
	first.advance_wood_cost = 0
	first.advance_stone_cost = 0
	first.advance_gold_cost = 0
	var second: AgeDefinition = _make_age(&"age.second", 2)
	second.advance_time_seconds = 1.0
	var third: AgeDefinition = _make_age(&"age.third", 3)
	third.advance_time_seconds = 0.3
	var synthetic: AgeService = _make_age_service([third, first, second])
	synthetic.configure_player(1)
	synthetic.start_advance(1, [])
	synthetic.advance(0.9999999)
	assert_eq(synthetic.get_current_age(1), &"age.second", "epsilon residue must complete the advance")
	assert_eq(synthetic.get_advancing_to(1), &"")
	assert_almost_eq(synthetic.get_advance_remaining(1), 0.0, 0.000001)
	# 0.1 + 0.1 + 0.1 reaches a 0.3s advance.
	synthetic.start_advance(1, [])
	synthetic.advance(0.1)
	synthetic.advance(0.1)
	assert_true(synthetic.is_advancing(1))
	assert_almost_eq(synthetic.get_advance_progress(1), 0.2 / 0.3, 0.00001)
	synthetic.advance(0.1)
	assert_eq(synthetic.get_current_age(1), &"age.third")
	assert_almost_eq(synthetic.get_advance_progress(1), 0.0, 0.00001)

	# reset_player discards an active advance and returns to the first age.
	service.start_advance(1, _ids(["building.barracks", "building.blacksmith"]))
	assert_true(service.is_advancing(1))
	assert_eq(service.get_advancing_to(1), &"age.castle")
	var castle_time: float = (SkirmishContentRegistry.get_age_definition(&"age.castle") as AgeDefinition).research_time
	service.advance(castle_time * 0.5)
	assert_almost_eq(service.get_advance_progress(1), 0.5, 0.00001)
	var started_before: int = _age_started_log().size()
	var completed_before: int = _age_completed_log().size()
	service.reset_player(1)
	assert_eq(service.get_current_age(1), &"age.outpost")
	assert_false(service.is_advancing(1))
	assert_eq(service.get_advancing_to(1), &"")
	assert_almost_eq(service.get_advance_progress(1), 0.0, 0.00001)
	assert_almost_eq(service.get_advance_remaining(1), 0.0, 0.00001)
	service.advance(40.0)
	assert_eq(service.get_current_age(1), &"age.outpost")
	assert_eq(_age_started_log().size(), started_before, "reset must not emit signals")
	assert_eq(_age_completed_log().size(), completed_before, "reset must not emit signals")
	# reset_player works for unknown players and leaves them at the first age.
	service.reset_player(99)
	assert_eq(service.get_current_age(99), &"age.outpost")


func test_age_service_multi_player_and_two_phase_completion() -> void:
	var service: AgeService = _make_age_service(SkirmishContentRegistry.get_age_definitions())
	service.configure_player(1)
	service.configure_player(2)
	var feudal_time: float = (SkirmishContentRegistry.get_age_definition(&"age.feudal") as AgeDefinition).research_time
	var castle_time: float = (SkirmishContentRegistry.get_age_definition(&"age.castle") as AgeDefinition).research_time
	var imperial_time: float = (SkirmishContentRegistry.get_age_definition(&"age.imperial") as AgeDefinition).research_time
	var castle_requirements: Array[StringName] = _ids(["building.barracks", "building.blacksmith"])
	assert_true(bool(service.start_advance(1, [])["ok"]))
	assert_eq(service.get_advancing_to(1), &"age.feudal")
	assert_false(service.is_advancing(2), "players advance independently")
	assert_eq(service.get_advancing_to(2), &"")
	assert_eq(service.get_current_age(2), &"age.outpost")
	service.advance(feudal_time)
	assert_eq(service.get_current_age(1), &"age.feudal")
	assert_eq(service.get_current_age(2), &"age.outpost")
	assert_eq(service.get_population_bonus(1), 5)
	assert_eq(service.get_population_bonus(2), 0)
	assert_almost_eq(float(service.get_perk_effects(1)["gather_rate_multiplier"]), 1.05, 0.00001)
	assert_eq(service.get_perk_effects(2), _neutral_perks())

	# Both players complete in the same tick; a listener starts player 1's next
	# advance (needs barracks + blacksmith + workshop) from inside age_advanced.
	# Two-phase emission means both completions fire and the new advance sticks.
	service.start_advance(1, castle_requirements)
	service.start_advance(2, [])
	assert_eq(_age_started_log().size(), 3)
	var imperial_requirements: Array[StringName] = _ids(["building.barracks", "building.blacksmith", "building.workshop"])
	var chained: Array[bool] = [false]
	service.age_advanced.connect(func(player_id: int, _previous_id: StringName, _new_id: StringName) -> void:
		if player_id == 1 and not chained[0]:
			chained[0] = true
			service.start_advance(1, imperial_requirements)
	)
	service.advance(maxf(castle_time, feudal_time))
	assert_eq(_age_completed_log().slice(1), ["1:age.feudal>age.castle", "2:age.outpost>age.feudal"])
	assert_eq(_age_completed_log().size(), 3, "each player completes once in the tick")
	assert_true(chained[0])
	assert_true(service.is_advancing(1), "advance started from the completion handler must stick")
	assert_eq(service.get_advancing_to(1), &"age.imperial")
	assert_almost_eq(service.get_advance_progress(1), 0.0, 0.00001, "new advance starts from zero")
	assert_eq(service.get_current_age(2), &"age.feudal")
	assert_false(service.is_advancing(2))
	service.advance(imperial_time)
	assert_eq(service.get_current_age(1), &"age.imperial")
	assert_eq(service.get_population_bonus(1), 20)
	assert_eq(service.get_population_bonus(2), 5)
	assert_eq(_age_completed_log().size(), 4)
	assert_eq(_age_started_log(), ["1:age.feudal", "1:age.castle", "2:age.feudal", "1:age.imperial"])

	# configure() clears all player progress.
	service.configure(SkirmishContentRegistry.get_age_definitions())
	assert_eq(service.get_current_age(1), &"age.outpost")
	assert_eq(service.get_current_age(2), &"age.outpost")
	assert_false(service.is_advancing(1))


func test_age_service_auto_process_ticks_only_when_enabled() -> void:
	var first: AgeDefinition = _make_age(&"age.first", 1)
	first.advance_wood_cost = 0
	first.advance_stone_cost = 0
	first.advance_gold_cost = 0
	var second: AgeDefinition = _make_age(&"age.second", 2)
	second.advance_time_seconds = 0.01
	var service: AgeService = _make_age_service([first, second])
	assert_false(service.is_auto_process())
	service.configure_player(1)
	service.start_advance(1, [])
	# Default off: physics frames do not progress the advance.
	await wait_physics_frames(3)
	assert_eq(service.get_current_age(1), &"age.first", "auto-process must be off by default")
	assert_almost_eq(service.get_advance_progress(1), 0.0, 0.00001)
	# Enabled: physics ticks call advance(delta) and complete the advance.
	service.set_auto_process(true)
	assert_true(service.is_auto_process())
	await wait_physics_frames(3)
	assert_eq(service.get_current_age(1), &"age.second")
	assert_eq(_age_completed_log(), ["1:age.first>age.second"])
	# Disabled again: ticks no longer run.
	service.set_auto_process(false)
	assert_false(service.is_auto_process())
	assert_true(bool(service.start_advance(2, [])["ok"]))
	await wait_physics_frames(3)
	assert_true(service.is_advancing(2), "disabled auto-process must not tick")
	assert_eq(service.get_current_age(2), &"age.first")
	service.set_auto_process(true)
	await wait_physics_frames(3)
	assert_eq(service.get_current_age(2), &"age.second")




func test_age_service_starting_age_selection_defaults_and_reset() -> void:
	var empty_service: AgeService = _make_age_service([])
	assert_eq(empty_service.get_starting_age(), &"", "no ages -> empty starting age")
	assert_eq(empty_service.get_starting_age_order(), 0)
	assert_false(empty_service.set_starting_age(&"age.feudal"), "cannot select a starting age without ages")
	assert_eq(empty_service.get_starting_age(), &"")

	var service: AgeService = _make_age_service(SkirmishContentRegistry.get_age_definitions())
	assert_eq(service.get_starting_age(), &"age.outpost", "default starting age stays the first age")
	assert_eq(service.get_starting_age_order(), 1)
	assert_eq(service.get_current_age(9), &"age.outpost", "unconfigured player reports the default starting age")
	assert_false(service.set_starting_age(&""), "empty starting age rejected")
	assert_false(service.set_starting_age(&"age.bronze"), "unknown starting age rejected")
	assert_eq(service.get_starting_age(), &"age.outpost", "rejected ids leave the starting age unchanged")
	assert_true(service.set_starting_age(&"age.feudal"), "valid starting age accepted")
	assert_eq(service.get_starting_age(), &"age.feudal")
	assert_eq(service.get_starting_age_order(), 2)

	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.feudal", "configure_player starts at the selected age")
	assert_eq(service.get_current_age_order(1), 2)
	assert_eq(service.get_next_age_definition(1).age_id, &"age.castle", "next age after Feudal is Castle")
	assert_false(service.is_advancing(1), "no advance is in progress at match start")
	assert_eq(service.get_advancing_to(1), &"")
	assert_eq(service.get_population_bonus(1), 5, "Feudal population bonus applies from the start")
	assert_almost_eq(
		float(service.get_perk_effects(1)["gather_rate_multiplier"]), 1.05, 0.00001,
		"Feudal perks apply from the start"
	)
	# Selecting a new starting age does not touch players already configured.
	assert_true(service.set_starting_age(&"age.castle"))
	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.feudal", "configure_player keeps existing progress")
	service.configure_player(2)
	assert_eq(service.get_current_age(2), &"age.castle", "new players start at the new starting age")
	assert_eq(service.get_population_bonus(2), 10)
	var castle_perks: Dictionary = service.get_perk_effects(2)
	assert_almost_eq(float(castle_perks["unit_health_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(castle_perks["building_health_multiplier"]), 1.10, 0.00001)
	# reset_player returns to the configured starting age, not index 0.
	service.reset_player(1)
	assert_eq(service.get_current_age(1), &"age.castle", "reset_player resets to the starting age")
	service.reset_player(42)
	assert_eq(service.get_current_age(42), &"age.castle", "reset_player works for unknown ids at the starting age")
	# Default (Outpost) behavior is unchanged when no starting age is selected.
	var defaults: AgeService = _make_age_service(SkirmishContentRegistry.get_age_definitions())
	defaults.configure_player(5)
	assert_eq(defaults.get_current_age(5), &"age.outpost")
	assert_eq(defaults.get_starting_age(), &"age.outpost")
	defaults.reset_player(5)
	assert_eq(defaults.get_current_age(5), &"age.outpost")


func test_age_service_advance_from_starting_age_gates_next_age_and_max() -> void:
	var ages: Dictionary = SkirmishContentRegistry.get_age_definitions()
	var castle_time: float = (ages[&"age.castle"] as AgeDefinition).advance_time_seconds
	var imperial_time: float = (ages[&"age.imperial"] as AgeDefinition).advance_time_seconds
	var service: AgeService = _make_age_service(ages)
	assert_true(service.set_starting_age(&"age.feudal"))
	service.configure_player(1)
	var castle_requirements: Array[StringName] = _ids(["building.barracks", "building.blacksmith"])
	# Feudal start gates the next advance against Castle requirements.
	assert_eq(service.can_start_advance(1, []), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.can_start_advance(1, _ids(["building.barracks"])), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.start_advance(1, []), {"ok": false, "reason": &"missing_building"})
	assert_false(service.is_advancing(1))
	assert_eq(service.get_current_age(1), &"age.feudal")
	assert_eq(service.can_start_advance(1, castle_requirements), {"ok": true, "reason": &"ok"})
	assert_eq(service.start_advance(1, castle_requirements), {"ok": true, "reason": &"ok"})
	assert_eq(_age_started_log(), ["1:age.castle"], "advance starts toward Castle, not Feudal")
	assert_eq(service.get_advancing_to(1), &"age.castle")
	assert_almost_eq(service.get_advance_remaining(1), castle_time, 0.00001)
	service.advance(castle_time)
	assert_eq(service.get_current_age(1), &"age.castle")
	assert_eq(_age_completed_log(), ["1:age.feudal>age.castle"], "completion reports Feudal -> Castle")
	assert_eq(service.get_population_bonus(1), 10)

	# Castle -> Imperial requires the workshop as well.
	var imperial_requirements: Array[StringName] = _ids(
		["building.barracks", "building.blacksmith", "building.workshop"]
	)
	assert_eq(service.can_start_advance(1, castle_requirements), {"ok": false, "reason": &"missing_building"})
	assert_eq(service.start_advance(1, castle_requirements), {"ok": false, "reason": &"missing_building"})
	assert_true(bool(service.start_advance(1, imperial_requirements)["ok"]))
	service.advance(imperial_time)
	assert_eq(service.get_current_age(1), &"age.imperial")
	assert_eq(service.get_population_bonus(1), 20)
	assert_eq(service.get_next_age_definition(1), null)
	assert_eq(service.can_start_advance(1, imperial_requirements), {"ok": false, "reason": &"max_age"})

	# Starting at the final age: max age immediately, no advance possible.
	var imperial_service: AgeService = _make_age_service(ages)
	assert_true(imperial_service.set_starting_age(&"age.imperial"))
	imperial_service.configure_player(1)
	assert_eq(imperial_service.get_current_age(1), &"age.imperial")
	assert_eq(imperial_service.get_current_age_order(1), 4)
	assert_eq(imperial_service.get_population_bonus(1), 20)
	assert_eq(imperial_service.get_next_age_definition(1), null)
	assert_eq(imperial_service.can_start_advance(1, imperial_requirements), {"ok": false, "reason": &"max_age"})
	assert_eq(imperial_service.start_advance(1, imperial_requirements), {"ok": false, "reason": &"max_age"})
	assert_eq(_age_started_log(), [], "imperial start never emits an advance start")


func test_age_service_configure_starting_age_param_and_revalidation() -> void:
	var ages: Dictionary = SkirmishContentRegistry.get_age_definitions()
	var service := AgeService.new()
	add_root_node(service)
	service.configure(ages, &"age.castle")
	assert_eq(service.get_starting_age(), &"age.castle", "configure(ages, id) selects the starting age")
	assert_eq(service.get_starting_age_order(), 3)
	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.castle", "players start at configure() starting age")

	# Unknown configure id falls back to the first age.
	service.configure(ages, &"age.bogus")
	assert_eq(service.get_starting_age(), &"age.outpost", "unknown configure id falls back to Outpost")
	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.outpost")

	# Re-configuring without an id keeps a valid previous starting age...
	service.configure(ages, &"age.feudal")
	service.configure(ages)
	assert_eq(service.get_starting_age(), &"age.feudal", "configure(ages) keeps a valid previous starting age")
	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.feudal")
	# ...and re-validates it against the new definitions (missing -> first age).
	var reduced: Array[AgeDefinition] = [ages[&"age.outpost"] as AgeDefinition]
	service.configure(reduced)
	assert_eq(service.get_starting_age(), &"age.outpost", "starting age re-validated when definitions change")
	service.configure_player(1)
	assert_eq(service.get_current_age(1), &"age.outpost")

	# set_starting_age after configure works through the same validation.
	service.configure(ages)
	assert_false(service.set_starting_age(&"age.unknown"))
	assert_true(service.set_starting_age(&"age.imperial"))
	assert_eq(service.get_starting_age(), &"age.imperial")
	assert_eq(service.get_starting_age_order(), 4)

	# configure(null) clears to the unconfigured state.
	service.configure(null)
	assert_eq(service.get_starting_age(), &"")
	assert_eq(service.get_starting_age_order(), 0)
	assert_eq(service.get_current_age(1), &"")
	assert_false(service.set_starting_age(&"age.feudal"), "set_starting_age fails after configure(null)")
