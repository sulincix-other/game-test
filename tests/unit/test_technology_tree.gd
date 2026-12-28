extends "res://tests/framework/test_case.gd"
## Domain tests for TechnologyDefinition, authored data/technologies/*.tres and
## TechnologyTree (validation, gating, availability, effect aggregation).

const TECH_DIR: String = "res://data/technologies"

## Authored technology roster: id -> expected data (cost = [wood, stone, gold]).
const EXPECTED_TECHS: Dictionary = {
	&"tech.agriculture": {
		"name": "Agriculture", "tier": 1, "prereqs": [], "building": &"building.resource_camp",
		"cost": [50, 0, 20], "time": 12.0, "effects": {"gather_rate_multiplier": 1.15},
	},
	&"tech.toolmaking": {
		"name": "Toolmaking", "tier": 2, "prereqs": ["tech.agriculture"],
		"building": &"building.resource_camp", "cost": [70, 0, 30], "time": 16.0,
		"effects": {"gather_rate_multiplier": 1.10, "build_speed_multiplier": 1.20},
	},
	&"tech.bronze_weapons": {
		"name": "Bronze Weapons", "tier": 1, "prereqs": [], "building": &"building.blacksmith",
		"cost": [60, 0, 30], "time": 15.0, "effects": {"melee_damage_multiplier": 1.20},
	},
	&"tech.iron_weapons": {
		"name": "Iron Weapons", "tier": 2, "prereqs": ["tech.bronze_weapons"],
		"building": &"building.blacksmith", "cost": [100, 0, 60], "time": 22.0,
		"effects": {"melee_damage_multiplier": 1.25},
	},
	&"tech.fletching": {
		"name": "Fletching", "tier": 1, "prereqs": [], "building": &"building.archery_range",
		"cost": [50, 0, 25], "time": 14.0, "effects": {"ranged_damage_multiplier": 1.20},
	},
	&"tech.bodkin_arrow": {
		"name": "Bodkin Arrow", "tier": 2, "prereqs": ["tech.fletching"],
		"building": &"building.archery_range", "cost": [80, 0, 45], "time": 20.0,
		"effects": {"ranged_damage_multiplier": 1.15, "ranged_range_bonus": 1.5},
	},
	&"tech.scale_armor": {
		"name": "Scale Armor", "tier": 2, "prereqs": ["tech.bronze_weapons"],
		"building": &"building.blacksmith", "cost": [80, 40, 30], "time": 20.0,
		"effects": {"unit_health_multiplier": 1.20},
	},
	&"tech.husbandry": {
		"name": "Husbandry", "tier": 1, "prereqs": [], "building": &"building.stable",
		"cost": [60, 0, 30], "time": 16.0, "effects": {"move_speed_multiplier": 1.10},
	},
	&"tech.masonry": {
		"name": "Masonry", "tier": 1, "prereqs": [], "building": &"building.workshop",
		"cost": [80, 50, 0], "time": 18.0,
		"effects": {"building_health_multiplier": 1.25, "tower_damage_multiplier": 1.15},
	},
	&"tech.conscription": {
		"name": "Conscription", "tier": 2, "prereqs": ["tech.bronze_weapons"],
		"building": &"building.barracks", "cost": [70, 0, 40], "time": 18.0,
		"effects": {"train_time_multiplier": 0.80},
	},
	# Castle Age technologies (tier 3).
	&"tech.castle_engineering": {
		"name": "Castle Engineering", "tier": 3, "prereqs": ["tech.masonry"],
		"building": &"building.workshop", "cost": [100, 60, 40], "time": 24.0,
		"effects": {"tower_damage_multiplier": 1.25, "building_health_multiplier": 1.15},
	},
	&"tech.veteran_arms": {
		"name": "Veteran Arms", "tier": 3, "prereqs": ["tech.iron_weapons"],
		"building": &"building.barracks", "cost": [100, 0, 50], "time": 26.0,
		"effects": {"unit_health_multiplier": 1.15, "melee_damage_multiplier": 1.10},
	},
	&"tech.volley_tactics": {
		"name": "Volley Tactics", "tier": 3, "prereqs": ["tech.bodkin_arrow"],
		"building": &"building.archery_range", "cost": [90, 0, 60], "time": 24.0,
		"effects": {"ranged_damage_multiplier": 1.20, "ranged_range_bonus": 1.5},
	},
	# Imperial Age technologies (tier 4).
	&"tech.imperial_guard": {
		"name": "Imperial Guard", "tier": 4, "prereqs": ["tech.veteran_arms"],
		"building": &"building.barracks", "cost": [140, 0, 80], "time": 32.0,
		"effects": {"unit_health_multiplier": 1.20, "melee_damage_multiplier": 1.15},
	},
	&"tech.imperial_logistics": {
		"name": "Imperial Logistics", "tier": 4, "prereqs": ["tech.conscription"],
		"building": &"building.resource_camp", "cost": [120, 0, 60], "time": 30.0,
		"effects": {"train_time_multiplier": 0.80, "gather_rate_multiplier": 1.10},
	},
}


## Expansion technologies added by Agent 1 (data_progression).
const EXPANSION_TECHS: Dictionary = {
	&"tech.chain_mail": {
		"name": "Chain Mail", "tier": 2, "prereqs": ["tech.bronze_weapons"], "required_techs": [],
		"building": &"building.blacksmith", "cost": [80, 50, 30], "time": 20.0,
		"units": [], "buildings": [], "effects": {"unit_health_multiplier": 1.12},
	},
	&"tech.hunting_tactics": {
		"name": "Hunting Tactics", "tier": 2, "prereqs": ["tech.husbandry"], "required_techs": [],
		"building": &"building.hunting_lodge", "cost": [60, 0, 25], "time": 16.0,
		"units": ["unit.scout"], "buildings": [],
		"effects": {"move_speed_multiplier": 1.05, "gather_rate_multiplier": 1.05},
	},
	&"tech.arms_mastery": {
		"name": "Arms Mastery", "tier": 3, "prereqs": ["tech.chain_mail"], "required_techs": ["tech.toolmaking"],
		"building": &"building.barracks", "cost": [100, 40, 50], "time": 24.0,
		"units": ["unit.man_at_arms", "unit.halberdier"], "buildings": [],
		"effects": {"melee_damage_multiplier": 1.08},
	},
	&"tech.engineering_corps": {
		"name": "Engineering Corps", "tier": 3, "prereqs": ["tech.conscription"], "required_techs": ["tech.masonry"],
		"building": &"building.workshop", "cost": [100, 80, 40], "time": 24.0,
		"units": [], "buildings": ["building.ballista_tower", "building.command_post"],
		"effects": {"building_health_multiplier": 1.08, "tower_damage_multiplier": 1.05},
	},
	&"tech.imperial_administration": {
		"name": "Imperial Administration", "tier": 4, "prereqs": ["tech.conscription"],
		"required_techs": ["tech.arms_mastery", "tech.engineering_corps"],
		"building": &"building.resource_camp", "cost": [140, 80, 80], "time": 30.0,
		"units": ["unit.champion"], "buildings": ["building.grand_bastion"],
		"effects": {"gather_rate_multiplier": 1.08, "train_time_multiplier": 0.92},
	},
}

## Transport capacity technologies added by the troop transport feature.
const TRANSPORT_TECHS: Dictionary = {
	&"tech.reinforced_transports": {
		"name": "Reinforced Transports", "tier": 2, "prereqs": [], "required_techs": [],
		"building": &"building.dock", "cost": [60, 0, 30], "time": 22.0,
		"units": [], "buildings": [], "transport_bonus": 3,
	},
	&"tech.armored_transports": {
		"name": "Armored Transports", "tier": 3, "prereqs": ["tech.reinforced_transports"],
		"required_techs": [], "building": &"building.dock", "cost": [90, 25, 60], "time": 30.0,
		"units": [], "buildings": [], "transport_bonus": 4,
	},
}


func _load_authored_definitions() -> Array[TechnologyDefinition]:
	var definitions: Array[TechnologyDefinition] = []
	var directory: DirAccess = DirAccess.open(TECH_DIR)
	if directory == null:
		fail("could not open %s" % TECH_DIR)
		return definitions
	var file_names: Array[String] = []
	for file_name: String in directory.get_files():
		if file_name.ends_with(".tres"):
			file_names.append(file_name)
	file_names.sort()
	for file_name: String in file_names:
		var path: String = TECH_DIR.path_join(file_name)
		var definition: TechnologyDefinition = load(path) as TechnologyDefinition
		if definition == null:
			fail("failed to load TechnologyDefinition at %s" % path)
			continue
		assert_eq(String(definition.tech_id), "tech." + file_name.get_basename(), "tech_id must match filename %s" % file_name)
		definitions.append(definition)
	return definitions


func _authored_tree() -> TechnologyTree:
	return TechnologyTree.new(_load_authored_definitions())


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


func _make_def(tech_id: StringName = &"tech.test", tier: int = 1) -> TechnologyDefinition:
	var definition: TechnologyDefinition = TechnologyDefinition.new()
	definition.tech_id = tech_id
	definition.display_name = "Test Tech"
	definition.description = "Test description."
	definition.tier = tier
	definition.prerequisites = []
	definition.required_building = &""
	definition.wood_cost = 10
	definition.stone_cost = 0
	definition.gold_cost = 0
	definition.research_time_seconds = 5.0
	definition.effects = {"gather_rate_multiplier": 1.1}
	return definition


func _has_error_containing(errors: PackedStringArray, fragment: String) -> bool:
	for message: String in errors:
		if message.to_lower().contains(fragment.to_lower()):
			return true
	return false


func test_authored_definitions_load_and_validate() -> void:
	var definitions: Array[TechnologyDefinition] = _load_authored_definitions()
	assert_eq(definitions.size(), 22, "exactly 22 authored technologies expected")
	assert_eq(EXPECTED_TECHS.size(), 15)
	assert_eq(EXPANSION_TECHS.size(), 5)
	assert_eq(TRANSPORT_TECHS.size(), 2)
	for definition: TechnologyDefinition in definitions:
		var id: StringName = definition.tech_id
		assert_true(EXPECTED_TECHS.has(id) or EXPANSION_TECHS.has(id) or TRANSPORT_TECHS.has(id), "unexpected technology id %s" % String(id))
		assert_eq(definition.validate(), PackedStringArray(), "validation errors for %s" % String(id))
		assert_true(definition.is_valid(), "%s must be valid" % String(id))
		if EXPANSION_TECHS.has(id):
			var expansion: Dictionary = EXPANSION_TECHS[id]
			assert_eq(definition.display_name, String(expansion["name"]), "display_name of %s" % String(id))
			assert_eq(definition.tier, int(expansion["tier"]), "tier of %s" % String(id))
			assert_eq(_to_strings(definition.prerequisites), expansion["prereqs"], "prerequisites of %s" % String(id))
			assert_eq(_to_strings(definition.required_techs), expansion["required_techs"], "required_techs of %s" % String(id))
			assert_eq(definition.required_building, expansion["building"] as StringName, "required_building of %s" % String(id))
			var expansion_cost: Array = expansion["cost"]
			assert_eq(definition.get_cost(), {"wood": expansion_cost[0], "stone": expansion_cost[1], "gold": expansion_cost[2]}, "cost of %s" % String(id))
			assert_almost_eq(definition.research_time_seconds, float(expansion["time"]), 0.000001)
			assert_eq(_to_strings(definition.unlocked_units), expansion["units"], "unlocked_units of %s" % String(id))
			assert_eq(_to_strings(definition.unlocked_buildings), expansion["buildings"], "unlocked_buildings of %s" % String(id))
			var expansion_effects: Dictionary = expansion["effects"]
			assert_eq(definition.stat_modifiers.size(), expansion_effects.size(), "stat_modifiers of %s" % String(id))
			for effect_key: String in expansion_effects.keys():
				assert_almost_eq(definition.get_effect_value(effect_key), float(expansion_effects[effect_key]), 0.000001)
			continue
		if TRANSPORT_TECHS.has(id):
			var transport_tech: Dictionary = TRANSPORT_TECHS[id]
			assert_eq(definition.display_name, String(transport_tech["name"]), "display_name of %s" % String(id))
			assert_eq(definition.tier, int(transport_tech["tier"]), "tier of %s" % String(id))
			assert_eq(_to_strings(definition.prerequisites), transport_tech["prereqs"], "prerequisites of %s" % String(id))
			assert_eq(_to_strings(definition.required_techs), transport_tech["required_techs"], "required_techs of %s" % String(id))
			assert_eq(definition.required_building, transport_tech["building"] as StringName, "required_building of %s" % String(id))
			var transport_cost: Array = transport_tech["cost"]
			assert_eq(definition.get_cost().get("wood", 0), int(transport_cost[0]), "wood cost of %s" % String(id))
			assert_eq(definition.get_cost().get("stone", 0), int(transport_cost[1]), "stone cost of %s" % String(id))
			assert_eq(definition.get_cost().get("gold", 0), int(transport_cost[2]), "gold cost of %s" % String(id))
			assert_almost_eq(definition.research_time_seconds, float(transport_tech["time"]), 0.000001, "research time of %s" % String(id))
			assert_eq(_to_strings(definition.unlocked_units), transport_tech["units"], "unlocked_units of %s" % String(id))
			assert_eq(_to_strings(definition.unlocked_buildings), transport_tech["buildings"], "unlocked_buildings of %s" % String(id))
			assert_eq(definition.transport_capacity_bonus, int(transport_tech["transport_bonus"]), "transport bonus of %s" % String(id))
			assert_true(definition.stat_modifiers.is_empty(), "transport tech %s has no stat_modifiers" % String(id))
			continue
		if not EXPECTED_TECHS.has(id):
			continue
		var expected: Dictionary = EXPECTED_TECHS[id]
		assert_eq(definition.display_name, String(expected["name"]), "display_name of %s" % String(id))
		assert_false(definition.description.strip_edges().is_empty(), "description of %s" % String(id))
		assert_eq(definition.tier, int(expected["tier"]), "tier of %s" % String(id))
		assert_eq(_to_strings(definition.prerequisites), expected["prereqs"], "prerequisites of %s" % String(id))
		assert_eq(definition.required_building, expected["building"] as StringName, "required_building of %s" % String(id))
		var cost: Array = expected["cost"]
		assert_eq(definition.get_cost(), {"wood": cost[0], "stone": cost[1], "gold": cost[2]}, "cost of %s" % String(id))
		assert_almost_eq(definition.research_time_seconds, float(expected["time"]), 0.000001, "research time of %s" % String(id))
		var expected_effects: Dictionary = expected["effects"]
		assert_eq(definition.effects.size(), expected_effects.size(), "effect count of %s" % String(id))
		assert_eq(definition.get_effect_keys().size(), expected_effects.size(), "get_effect_keys of %s" % String(id))
		for effect_key: String in expected_effects.keys():
			assert_true(definition.effects.has(effect_key), "%s must define %s" % [String(id), effect_key])
			assert_almost_eq(definition.get_effect_value(effect_key), float(expected_effects[effect_key]), 0.000001, "effect %s of %s" % [effect_key, String(id)])
	var loaded_ids: Array[StringName] = []
	for definition: TechnologyDefinition in definitions:
		loaded_ids.append(definition.tech_id)
	loaded_ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for expected_id: StringName in EXPECTED_TECHS.keys():
		assert_true(loaded_ids.has(expected_id), "missing authored technology %s" % String(expected_id))
	for expansion_id: StringName in EXPANSION_TECHS.keys():
		assert_true(loaded_ids.has(expansion_id), "missing expansion technology %s" % String(expansion_id))
	for transport_id: StringName in TRANSPORT_TECHS.keys():
		assert_true(loaded_ids.has(transport_id), "missing transport technology %s" % String(transport_id))


func test_authored_tree_validates_and_queries() -> void:
	var definitions: Array[TechnologyDefinition] = _load_authored_definitions()
	var tree: TechnologyTree = TechnologyTree.new(definitions)
	assert_eq(tree.validate_tree(), PackedStringArray(), "authored tree must be valid")
	assert_true(tree.is_valid())
	var ids: Array[StringName] = tree.get_all_ids()
	assert_eq(ids.size(), 22)
	for legacy_id: StringName in EXPECTED_TECHS.keys():
		assert_true(ids.has(legacy_id), "legacy tech %s must remain in the authored tree" % String(legacy_id))
	var sorted_ids: Array[StringName] = ids.duplicate()
	sorted_ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_eq(ids, sorted_ids, "get_all_ids must be deterministic and sorted")
	assert_eq(tree.get_definition(&"tech.agriculture").display_name, "Agriculture")
	assert_null(tree.get_definition(&"tech.missing"))
	assert_false(tree.has_definition(&"tech.missing"))
	assert_false(tree.has_definition(&""))
	assert_eq(_to_strings(tree.get_prerequisites(&"tech.iron_weapons")), ["tech.bronze_weapons"] as Array[String])
	var prereqs: Array[StringName] = tree.get_prerequisites(&"tech.bronze_weapons")
	assert_true(prereqs.is_empty())
	assert_true(tree.get_prerequisites(&"tech.missing").is_empty())

	# Mutating returned prerequisite arrays must not corrupt the tree.
	var scale_prereqs: Array[StringName] = tree.get_prerequisites(&"tech.scale_armor")
	scale_prereqs.append(&"tech.hacked")
	assert_eq(_to_strings(tree.get_prerequisites(&"tech.scale_armor")), ["tech.bronze_weapons"] as Array[String])

	# Dictionary id -> definition construction behaves identically.
	var by_id: Dictionary = {}
	for definition: TechnologyDefinition in definitions:
		by_id[definition.tech_id] = definition
	var dict_tree: TechnologyTree = TechnologyTree.new(by_id)
	assert_eq(dict_tree.validate_tree(), PackedStringArray())
	assert_eq(dict_tree.get_all_ids(), ids)
	assert_eq(dict_tree.get_definition(&"tech.conscription").tier, 2)
	var configured: TechnologyTree = TechnologyTree.new()
	configured.configure(by_id)
	assert_eq(configured.get_all_ids(), ids)


func test_definition_validation_rejects_invalid_fields() -> void:
	var baseline: TechnologyDefinition = _make_def()
	assert_eq(baseline.validate(), PackedStringArray(), "baseline definition must be valid")
	assert_true(baseline.is_valid())

	# Identity fields.
	var bad: TechnologyDefinition = _make_def(&"")
	assert_true(_has_error_containing(bad.validate(), "tech_id"))
	assert_false(_make_def(&"   ").is_valid())
	bad = _make_def()
	bad.display_name = "  "
	assert_true(_has_error_containing(bad.validate(), "display_name"))
	bad = _make_def()
	bad.display_name = ""
	assert_false(bad.is_valid())

	# Tier bounds (1..4; tier 4 is allowed for Imperial Age technologies).
	assert_eq(TechnologyDefinition.MAX_TIER, 4)
	for tier_value: int in [0, -1, 5, 99]:
		bad = _make_def(&"tech.test", tier_value)
		assert_true(_has_error_containing(bad.validate(), "tier"), "tier %d must be rejected" % tier_value)
	for tier_value: int in [1, 2, 3, 4]:
		assert_true(_make_def(&"tech.test", tier_value).is_valid(), "tier %d must be accepted" % tier_value)

	# Costs: no negatives, total must be positive, individual zeros allowed.
	for field: String in ["wood_cost", "stone_cost", "gold_cost"]:
		bad = _make_def()
		bad.set(field, -1)
		assert_true(_has_error_containing(bad.validate(), "negative"), "%s must not be negative" % field)
	bad = _make_def()
	bad.wood_cost = 0
	bad.stone_cost = 0
	bad.gold_cost = 0
	assert_false(bad.is_valid(), "all-zero cost must be rejected")
	bad = _make_def()
	bad.wood_cost = 0
	bad.gold_cost = 10
	assert_true(bad.is_valid(), "a single positive cost is enough")
	bad = _make_def()
	bad.wood_cost = 0
	bad.stone_cost = 50
	bad.gold_cost = 25
	assert_true(bad.is_valid())

	# Research time must be finite and positive.
	for bad_time: float in [0.0, -1.0, NAN, INF, -INF]:
		bad = _make_def()
		bad.research_time_seconds = bad_time
		assert_true(_has_error_containing(bad.validate(), "research_time_seconds"), "time %s must be rejected" % str(bad_time))

	# Effects: unknown keys, wrong types, non-finite and out-of-range values.
	bad = _make_def()
	bad.effects = {"unknown_multiplier": 1.2}
	assert_true(_has_error_containing(bad.validate(), "unsupported"))
	for bad_value: Variant in ["fast", true, null, [1.0]]:
		bad = _make_def()
		bad.effects = {"gather_rate_multiplier": bad_value}
		assert_false(bad.is_valid(), "non-numeric value %s must be rejected" % str(bad_value))
	for bad_number: float in [NAN, INF, -INF]:
		bad = _make_def()
		bad.effects = {"gather_rate_multiplier": bad_number}
		assert_false(bad.is_valid(), "non-finite value %s must be rejected" % str(bad_number))
	for bad_multiplier: float in [0.0, -1.0, 0.05, 0.099, 5.01, 20.0]:
		bad = _make_def()
		bad.effects = {"gather_rate_multiplier": bad_multiplier}
		assert_false(bad.is_valid(), "multiplier %s must be rejected" % str(bad_multiplier))
	for good_multiplier: float in [0.1, 0.5, 1.0, 2.5, 5.0]:
		bad = _make_def()
		bad.effects = {"train_time_multiplier": good_multiplier}
		assert_true(bad.is_valid(), "multiplier %s must be accepted" % str(good_multiplier))
	for bad_bonus: float in [-0.01, -2.0, 20.01, NAN, INF]:
		bad = _make_def()
		bad.effects = {"ranged_range_bonus": bad_bonus}
		assert_false(bad.is_valid(), "range bonus %s must be rejected" % str(bad_bonus))
	for good_bonus: float in [0.0, 1.5, 20.0]:
		bad = _make_def()
		bad.effects = {"ranged_range_bonus": good_bonus}
		assert_true(bad.is_valid(), "range bonus %s must be accepted" % str(good_bonus))
	bad = _make_def()
	bad.prerequisites = _ids([""])
	assert_false(bad.is_valid(), "empty prerequisite id must be rejected")

	# Key constants and helpers.
	assert_eq(TechnologyDefinition.MULTIPLIER_EFFECT_KEYS.size(), 9)
	assert_eq(TechnologyDefinition.ADDITIVE_EFFECT_KEYS.size(), 1)
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		assert_true(TechnologyDefinition.is_multiplier_key(key))
		assert_true(TechnologyDefinition.is_allowed_effect_key(key))
		assert_eq(TechnologyDefinition.get_default_effect_value(key), 1.0)
		assert_eq(TechnologyDefinition.get_effect_range(key), Vector2(0.1, 5.0))
	assert_true(TechnologyDefinition.is_additive_key("ranged_range_bonus"))
	assert_eq(TechnologyDefinition.get_default_effect_value("ranged_range_bonus"), 0.0)
	assert_eq(TechnologyDefinition.get_effect_range("ranged_range_bonus"), Vector2(0.0, 20.0))
	assert_false(TechnologyDefinition.is_allowed_effect_key("nope"))
	assert_eq(baseline.get_effect_keys(), ["gather_rate_multiplier"] as Array[String])
	assert_eq(baseline.get_effect_value("build_speed_multiplier"), 1.0, "absent multiplier defaults to 1.0")
	assert_eq(baseline.get_effect_value("ranged_range_bonus"), 0.0, "absent bonus defaults to 0.0")


func test_tree_validation_catches_structure_errors() -> void:
	# Baseline: two-tier valid chain.
	var base: TechnologyDefinition = _make_def(&"tech.base", 1)
	var next: TechnologyDefinition = _make_def(&"tech.next", 2)
	next.prerequisites = _ids(["tech.base"])
	var tree: TechnologyTree = TechnologyTree.new([base, next])
	assert_eq(tree.validate_tree(), PackedStringArray(), "valid chain must pass")

	# Unknown prerequisite.
	var orphan: TechnologyDefinition = _make_def(&"tech.orphan", 2)
	orphan.prerequisites = _ids(["tech.missing"])
	var errors: PackedStringArray = TechnologyTree.new([orphan]).validate_tree()
	assert_true(_has_error_containing(errors, "unknown prerequisite"), "unknown prerequisite must be reported: %s" % str(errors))

	# Self-dependency.
	var selfish: TechnologyDefinition = _make_def(&"tech.selfish", 1)
	selfish.prerequisites = _ids(["tech.selfish"])
	errors = TechnologyTree.new([selfish]).validate_tree()
	assert_true(_has_error_containing(errors, "itself"), "self-dependency must be reported: %s" % str(errors))

	# Multi-node cycle: cycle error must be reported even when tiers also clash.
	var a: TechnologyDefinition = _make_def(&"tech.a", 2)
	var b: TechnologyDefinition = _make_def(&"tech.b", 2)
	var c: TechnologyDefinition = _make_def(&"tech.c", 2)
	a.prerequisites = _ids(["tech.c"])
	b.prerequisites = _ids(["tech.a"])
	c.prerequisites = _ids(["tech.b"])
	errors = TechnologyTree.new([a, b, c]).validate_tree()
	assert_true(_has_error_containing(errors, "cycle"), "cycle must be reported: %s" % str(errors))
	assert_false(TechnologyTree.new([a, b]).is_valid(), "tier 2 depending on tier 2 must be invalid")

	# Tier must be strictly greater than every prerequisite tier.
	var tier2: TechnologyDefinition = _make_def(&"tech.high", 2)
	var same_tier: TechnologyDefinition = _make_def(&"tech.same", 2)
	same_tier.prerequisites = _ids(["tech.high"])
	errors = TechnologyTree.new([tier2, same_tier]).validate_tree()
	assert_true(_has_error_containing(errors, "tier"), "equal tier must be rejected")
	var lower: TechnologyDefinition = _make_def(&"tech.lower", 1)
	lower.prerequisites = _ids(["tech.high"])
	errors = TechnologyTree.new([tier2, lower]).validate_tree()
	assert_true(_has_error_containing(errors, "tier"), "lower tier must be rejected")
	var higher: TechnologyDefinition = _make_def(&"tech.higher", 3)
	higher.prerequisites = _ids(["tech.high"])
	assert_true(TechnologyTree.new([tier2, higher]).is_valid())

	# Duplicate ids; first definition wins for lookups.
	var first: TechnologyDefinition = _make_def(&"tech.dup", 1)
	first.display_name = "First"
	var second: TechnologyDefinition = _make_def(&"tech.dup", 1)
	second.display_name = "Second"
	var dup_tree: TechnologyTree = TechnologyTree.new([first, second])
	errors = dup_tree.validate_tree()
	assert_true(_has_error_containing(errors, "duplicate"), "duplicate id must be reported: %s" % str(errors))
	assert_eq(dup_tree.get_definition(&"tech.dup").display_name, "First", "first definition wins")

	# Empty id.
	var empty: TechnologyDefinition = _make_def(&"", 1)
	var empty_tree: TechnologyTree = TechnologyTree.new([empty])
	assert_true(_has_error_containing(empty_tree.validate_tree(), "tech_id"))
	assert_true(empty_tree.get_all_ids().is_empty())

	# Invalid definition contents propagate into tree errors.
	var invalid: TechnologyDefinition = _make_def(&"tech.invalid", 1)
	invalid.display_name = ""
	invalid.effects = {"bogus": 1.0}
	errors = TechnologyTree.new([invalid]).validate_tree()
	assert_true(_has_error_containing(errors, "display_name"))
	assert_true(_has_error_containing(errors, "unsupported"))

	# Dictionary key mismatch, non-definition entries and bad input types.
	var mismatched: Dictionary = {&"tech.other": _make_def(&"tech.real", 1)}
	assert_true(_has_error_containing(TechnologyTree.new(mismatched).validate_tree(), "does not match"))
	var untyped: Array = [_make_def(&"tech.ok", 1), "not a definition", 42]
	assert_true(_has_error_containing(TechnologyTree.new(untyped).validate_tree(), "TechnologyDefinition"))
	assert_true(_has_error_containing(TechnologyTree.new("bad").validate_tree(), "Array or Dictionary"))


func test_gating_reasons_and_available_ids() -> void:
	var tree: TechnologyTree = _authored_tree()
	var none: Array[StringName] = []
	var campfire: Array[StringName] = _ids(["building.campfire"])
	var core_buildings: Array[StringName] = _ids([
		"building.campfire", "building.resource_camp", "building.barracks",
		"building.archery_range", "building.stable",
	])

	# Unknown tech.
	assert_eq(tree.can_research(&"tech.missing", none, none), {"ok": false, "reason": &"unknown_tech"})
	assert_eq(tree.can_research(&"", none, none), {"ok": false, "reason": &"unknown_tech"})
	assert_eq(tree.can_research(&"tech.unknown_tech", none, none)["reason"], &"unknown_tech")

	# Building requirement: Agriculture is hosted by the Resource Camp, not Campfire.
	assert_eq(tree.can_research(&"tech.agriculture", none, none), {"ok": false, "reason": &"missing_building"})
	assert_eq(tree.can_research(&"tech.agriculture", none, campfire), {"ok": false, "reason": &"missing_building"})
	assert_eq(tree.can_research(&"tech.agriculture", none, _ids(["building.resource_camp"])), {"ok": true, "reason": &"ok"})
	assert_eq(tree.can_research(&"tech.masonry", none, _ids(["building.resource_camp"])), {"ok": false, "reason": &"missing_building"})
	assert_eq(tree.can_research(&"tech.masonry", none, _ids(["building.workshop"])), {"ok": true, "reason": &"ok"})

	# Prerequisite takes priority over building; both must pass.
	assert_eq(tree.can_research(&"tech.toolmaking", none, core_buildings), {"ok": false, "reason": &"missing_prerequisite"})
	var researched_agri: Array[StringName] = _ids(["tech.agriculture"])
	assert_eq(tree.can_research(&"tech.toolmaking", researched_agri, none), {"ok": false, "reason": &"missing_building"})
	assert_eq(tree.can_research(&"tech.toolmaking", researched_agri, core_buildings), {"ok": true, "reason": &"ok"})

	# Already researched wins even when buildings are absent.
	assert_eq(tree.can_research(&"tech.agriculture", researched_agri, none), {"ok": false, "reason": &"already_researched"})

	# Multi-prerequisite gating via a custom tech; empty required_building is always met.
	var custom_a: TechnologyDefinition = _make_def(&"tech.custom_a", 1)
	var custom_b: TechnologyDefinition = _make_def(&"tech.custom_b", 1)
	var capstone: TechnologyDefinition = _make_def(&"tech.capstone", 2)
	capstone.required_building = &""
	capstone.prerequisites = _ids(["tech.custom_a", "tech.custom_b"])
	var custom_tree: TechnologyTree = TechnologyTree.new([custom_a, custom_b, capstone])
	assert_eq(custom_tree.can_research(&"tech.custom_a", none, none), {"ok": true, "reason": &"ok"})
	assert_eq(custom_tree.get_missing_prerequisites(&"tech.capstone", none), _ids(["tech.custom_a", "tech.custom_b"]))
	assert_eq(custom_tree.can_research(&"tech.capstone", _ids(["tech.custom_a"]), none)["reason"], &"missing_prerequisite")
	assert_eq(custom_tree.can_research(&"tech.capstone", _ids(["tech.custom_a", "tech.custom_b"]), none), {"ok": true, "reason": &"ok"})
	assert_eq(custom_tree.get_missing_prerequisites(&"tech.capstone", _ids(["tech.custom_a", "tech.custom_b"])), none)
	assert_eq(custom_tree.get_missing_prerequisites(&"tech.unknown", none), none)

	# Missing prerequisite helpers on the authored tree.
	assert_eq(tree.get_missing_prerequisites(&"tech.toolmaking", none), _ids(["tech.agriculture"]))
	assert_eq(tree.get_missing_prerequisites(&"tech.iron_weapons", researched_agri), _ids(["tech.bronze_weapons"]))

	# Available lists.
	assert_eq(tree.get_available_ids(none, none), none)
	assert_eq(tree.get_available_ids(none, core_buildings), _ids([
		"tech.agriculture", "tech.fletching", "tech.husbandry",
	]))
	var bronze_done: Array[StringName] = _ids(["tech.bronze_weapons"])
	assert_eq(tree.get_available_ids(bronze_done, core_buildings), _ids([
		"tech.agriculture", "tech.conscription", "tech.fletching", "tech.husbandry",
	]))
	var with_smith: Array[StringName] = _ids([
		"building.campfire", "building.resource_camp", "building.barracks",
		"building.archery_range", "building.stable", "building.blacksmith",
	])
	assert_eq(tree.get_available_ids(_ids(["tech.bronze_weapons", "tech.fletching"]), with_smith), _ids([
		"tech.agriculture", "tech.bodkin_arrow", "tech.chain_mail", "tech.conscription",
		"tech.husbandry", "tech.iron_weapons", "tech.scale_armor",
	]))
	var everything: Array[StringName] = tree.get_all_ids()
	assert_eq(tree.get_available_ids(everything, with_smith), none, "nothing available once all techs are researched")


func test_aggregate_effects_multiplicative_and_additive() -> void:
	var tree: TechnologyTree = _authored_tree()
	var none: Array[StringName] = []
	var neutral: Dictionary = tree.aggregate_effects(none)
	assert_eq(neutral.size(), TechnologyDefinition.MULTIPLIER_EFFECT_KEYS.size() + TechnologyDefinition.ADDITIVE_EFFECT_KEYS.size())
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		assert_true(neutral.has(key), "neutral effects must include %s" % key)
		assert_eq(neutral[key], 1.0, "neutral multiplier %s" % key)
	assert_eq(neutral.get("ranged_range_bonus"), 0.0, "neutral bonus")
	assert_eq(neutral.get("gather_rate_multiplier"), 1.0)
	assert_eq(neutral.get("melee_damage_multiplier"), 1.0)
	assert_eq(neutral.get("train_time_multiplier"), 1.0)

	# Single tech.
	var agri: Dictionary = tree.aggregate_effects(_ids(["tech.agriculture"]))
	assert_almost_eq(float(agri["gather_rate_multiplier"]), 1.15)
	assert_almost_eq(float(agri["build_speed_multiplier"]), 1.0)
	assert_eq(agri.size(), 10)

	# Multipliers stack multiplicatively, not additively.
	var agri_tools: Dictionary = tree.aggregate_effects(_ids(["tech.agriculture", "tech.toolmaking"]))
	assert_almost_eq(float(agri_tools["gather_rate_multiplier"]), 1.15 * 1.10, 0.00001)
	assert_almost_eq(float(agri_tools["build_speed_multiplier"]), 1.20, 0.00001)
	assert_almost_eq(float(agri_tools["melee_damage_multiplier"]), 1.0, 0.00001)

	# Aggregation applies exactly the listed ids (prerequisites are gated elsewhere).
	var tools_only: Dictionary = tree.aggregate_effects(_ids(["tech.toolmaking"]))
	assert_almost_eq(float(tools_only["gather_rate_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(tools_only["build_speed_multiplier"]), 1.20, 0.00001)

	# Melee and ranged chains.
	var melee: Dictionary = tree.aggregate_effects(_ids(["tech.bronze_weapons", "tech.iron_weapons"]))
	assert_almost_eq(float(melee["melee_damage_multiplier"]), 1.20 * 1.25, 0.00001)
	var ranged: Dictionary = tree.aggregate_effects(_ids(["tech.fletching", "tech.bodkin_arrow"]))
	assert_almost_eq(float(ranged["ranged_damage_multiplier"]), 1.20 * 1.15, 0.00001)
	assert_almost_eq(float(ranged["ranged_range_bonus"]), 1.5, 0.00001)
	assert_almost_eq(float(ranged["melee_damage_multiplier"]), 1.0, 0.00001)

	# Original ten-tech roster.
	var original_ten: Array[StringName] = _ids([
		"tech.agriculture", "tech.toolmaking", "tech.bronze_weapons", "tech.iron_weapons",
		"tech.fletching", "tech.bodkin_arrow", "tech.scale_armor", "tech.husbandry",
		"tech.masonry", "tech.conscription",
	])
	var full: Dictionary = tree.aggregate_effects(original_ten)
	assert_almost_eq(float(full["gather_rate_multiplier"]), 1.15 * 1.10, 0.00001)
	assert_almost_eq(float(full["build_speed_multiplier"]), 1.20, 0.00001)
	assert_almost_eq(float(full["melee_damage_multiplier"]), 1.20 * 1.25, 0.00001)
	assert_almost_eq(float(full["ranged_damage_multiplier"]), 1.20 * 1.15, 0.00001)
	assert_almost_eq(float(full["unit_health_multiplier"]), 1.20, 0.00001)
	assert_almost_eq(float(full["move_speed_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(full["building_health_multiplier"]), 1.25, 0.00001)
	assert_almost_eq(float(full["tower_damage_multiplier"]), 1.15, 0.00001)
	assert_almost_eq(float(full["train_time_multiplier"]), 0.80, 0.00001)
	assert_almost_eq(float(full["ranged_range_bonus"]), 1.5, 0.00001)
	assert_eq(full.size(), 10)

	# All fifteen legacy authored technologies (10 originals + 3 Castle + 2 Imperial).
	var legacy_fifteen: Array[StringName] = _ids([
		"tech.agriculture", "tech.toolmaking", "tech.bronze_weapons", "tech.iron_weapons",
		"tech.fletching", "tech.bodkin_arrow", "tech.scale_armor", "tech.husbandry",
		"tech.masonry", "tech.conscription", "tech.castle_engineering", "tech.veteran_arms",
		"tech.volley_tactics", "tech.imperial_guard", "tech.imperial_logistics",
	])
	var all_fifteen: Dictionary = tree.aggregate_effects(legacy_fifteen)
	assert_almost_eq(float(all_fifteen["gather_rate_multiplier"]), 1.15 * 1.10 * 1.10, 0.00001)
	assert_almost_eq(float(all_fifteen["build_speed_multiplier"]), 1.20, 0.00001)
	assert_almost_eq(float(all_fifteen["melee_damage_multiplier"]), 1.20 * 1.25 * 1.10 * 1.15, 0.00001)
	assert_almost_eq(float(all_fifteen["ranged_damage_multiplier"]), 1.20 * 1.15 * 1.20, 0.00001)
	assert_almost_eq(float(all_fifteen["unit_health_multiplier"]), 1.20 * 1.15 * 1.20, 0.00001)
	assert_almost_eq(float(all_fifteen["move_speed_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(all_fifteen["building_health_multiplier"]), 1.25 * 1.15, 0.00001)
	assert_almost_eq(float(all_fifteen["tower_damage_multiplier"]), 1.15 * 1.25, 0.00001)
	assert_almost_eq(float(all_fifteen["train_time_multiplier"]), 0.80 * 0.80, 0.00001)
	assert_almost_eq(float(all_fifteen["ranged_range_bonus"]), 3.0, 0.00001)
	assert_eq(all_fifteen.size(), 10)
	# The five new technologies equal the product of original ten and new five.
	var five_new: Array[StringName] = _ids([
		"tech.castle_engineering", "tech.veteran_arms", "tech.volley_tactics",
		"tech.imperial_guard", "tech.imperial_logistics",
	])
	var new_only: Dictionary = tree.aggregate_effects(five_new)
	assert_almost_eq(float(new_only["building_health_multiplier"]), 1.15, 0.00001)
	assert_almost_eq(float(new_only["tower_damage_multiplier"]), 1.25, 0.00001)
	assert_almost_eq(float(new_only["unit_health_multiplier"]), 1.15 * 1.20, 0.00001)
	assert_almost_eq(float(new_only["melee_damage_multiplier"]), 1.10 * 1.15, 0.00001)
	assert_almost_eq(float(new_only["ranged_damage_multiplier"]), 1.20, 0.00001)
	assert_almost_eq(float(new_only["ranged_range_bonus"]), 1.5, 0.00001)
	assert_almost_eq(float(new_only["train_time_multiplier"]), 0.80, 0.00001)
	assert_almost_eq(float(new_only["gather_rate_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(new_only["build_speed_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(new_only["move_speed_multiplier"]), 1.0, 0.00001)

	# Unknown ids and duplicate entries are ignored; result mutation does not persist.
	var mixed: Dictionary = tree.aggregate_effects(_ids(["tech.missing", "tech.agriculture", "tech.agriculture", ""]))
	assert_almost_eq(float(mixed["gather_rate_multiplier"]), 1.15, 0.00001)
	assert_eq(mixed.size(), 10)
	mixed["gather_rate_multiplier"] = 99.0
	assert_almost_eq(float(tree.aggregate_effects(_ids(["tech.agriculture"]))["gather_rate_multiplier"]), 1.15, 0.00001)

	# Additive keys sum across technologies; multipliers combine across technologies.
	var add_a: TechnologyDefinition = _make_def(&"tech.add_a", 1)
	add_a.effects = {"ranged_range_bonus": 1.5, "move_speed_multiplier": 1.2}
	var add_b: TechnologyDefinition = _make_def(&"tech.add_b", 1)
	add_b.effects = {"ranged_range_bonus": 2.25, "move_speed_multiplier": 1.1}
	var broken: TechnologyDefinition = _make_def(&"tech.broken", 1)
	broken.effects = {"gather_rate_multiplier": 99.0, "ranged_range_bonus": 1.5, "bogus_key": 3.0}
	var custom_tree: TechnologyTree = TechnologyTree.new([add_a, add_b, broken])
	var custom: Dictionary = custom_tree.aggregate_effects(_ids(["tech.add_a", "tech.add_b", "tech.unknown"]))
	assert_almost_eq(float(custom["ranged_range_bonus"]), 3.75, 0.00001)
	assert_almost_eq(float(custom["move_speed_multiplier"]), 1.32, 0.00001)
	assert_eq(custom.size(), 10)
	# Out-of-range and unknown-key values from invalid definitions are ignored at runtime.
	var sanitized: Dictionary = custom_tree.aggregate_effects(_ids(["tech.broken"]))
	assert_almost_eq(float(sanitized["gather_rate_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(sanitized["ranged_range_bonus"]), 1.5, 0.00001)
	assert_eq(sanitized.size(), 10)
	# Empty tree still returns every known key with neutral defaults.
	assert_eq(TechnologyTree.new().aggregate_effects(none), neutral)

