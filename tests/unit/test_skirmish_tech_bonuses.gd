extends "res://tests/framework/test_case.gd"
## Unit tests for SkirmishTechBonuses: the pure resolver that maps aggregated
## technology effects onto skirmish unit and building stats.

const TECH_DIR: String = "res://data/technologies"
const ALL_BUILDINGS: Array[StringName] = [
	&"building.campfire", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.blacksmith",
	&"building.workshop",
]
const TECH_ORDER: Array[StringName] = [
	&"tech.agriculture", &"tech.toolmaking", &"tech.bronze_weapons", &"tech.iron_weapons",
	&"tech.fletching", &"tech.bodkin_arrow", &"tech.scale_armor", &"tech.husbandry",
	&"tech.masonry", &"tech.conscription",
	&"tech.castle_engineering", &"tech.veteran_arms", &"tech.volley_tactics",
	&"tech.imperial_guard", &"tech.imperial_logistics",
]


func _ids(names: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for name: Variant in names:
		result.append(StringName(String(name)))
	return result


func _unit(unit_id: StringName) -> UnitDefinition:
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
	assert_not_null(definition, "missing unit definition %s" % String(unit_id))
	return definition


func _building(building_id: StringName) -> BuildingDefinition:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
	assert_not_null(definition, "missing building definition %s" % String(building_id))
	return definition


func _load_authored_tree() -> TechnologyTree:
	var definitions: Array[TechnologyDefinition] = []
	var directory: DirAccess = DirAccess.open(TECH_DIR)
	if directory == null:
		fail("could not open %s" % TECH_DIR)
		return TechnologyTree.new()
	var file_names: Array[String] = []
	for file_name: String in directory.get_files():
		if file_name.ends_with(".tres"):
			file_names.append(file_name)
	file_names.sort()
	for file_name: String in file_names:
		var definition: TechnologyDefinition = load(TECH_DIR.path_join(file_name)) as TechnologyDefinition
		if definition == null:
			fail("failed to load technology %s" % file_name)
			continue
		definitions.append(definition)
	return TechnologyTree.new(definitions)


func _neutral_effects() -> Dictionary:
	var effects: Dictionary = {}
	for key: String in SkirmishTechBonuses.get_all_effect_keys_used():
		effects[key] = TechnologyDefinition.get_default_effect_value(key)
	return effects


func _sample_effects() -> Dictionary:
	return {
		"gather_rate_multiplier": 1.15,
		"build_speed_multiplier": 1.20,
		"melee_damage_multiplier": 1.50,
		"ranged_damage_multiplier": 1.20,
		"ranged_range_bonus": 2.0,
		"unit_health_multiplier": 1.20,
		"move_speed_multiplier": 1.10,
		"building_health_multiplier": 1.25,
		"tower_damage_multiplier": 1.15,
		"train_time_multiplier": 0.80,
	}


func _assert_stats(stats: Dictionary, expected: Dictionary, label: String) -> void:
	assert_eq(stats.size(), expected.size(), "stat count mismatch: %s" % label)
	for key: String in expected.keys():
		assert_true(stats.has(key), "%s: missing stat %s" % [label, key])
		assert_almost_eq(float(stats.get(key, -999.0)), float(expected[key]), 0.00001, "%s: %s" % [label, key])


func _base_unit_stats(definition: UnitDefinition) -> Dictionary:
	return {
		"max_health": definition.max_health,
		"attack_damage": definition.attack_damage,
		"attack_range": definition.attack_range,
		"move_speed": definition.move_speed,
		"gather_rate": definition.gather_rate,
		"build_power": definition.build_power,
		"train_time_seconds": definition.train_time_seconds,
	}


func _base_building_stats(definition: BuildingDefinition) -> Dictionary:
	return {"max_health": definition.max_health, "attack_damage": definition.attack_damage}


func _make_unit(role: StringName, health: float, damage: float, attack_range: float, move_speed: float, train_time: float) -> UnitDefinition:
	var definition: UnitDefinition = UnitDefinition.new()
	definition.unit_id = &"unit.synthetic_%s" % String(role)
	definition.display_name = "Synthetic %s" % String(role)
	definition.role = role
	definition.model_key = &"unit.synthetic"
	definition.max_health = health
	definition.attack_damage = damage
	definition.attack_range = attack_range
	definition.move_speed = move_speed
	definition.gather_rate = 0.0
	definition.build_power = 0.0
	definition.train_time_seconds = train_time
	return definition


func test_default_and_neutral_effects_return_base_stats() -> void:
	var tree: TechnologyTree = _load_authored_tree()
	var no_effects: Dictionary = {}
	var tree_neutral: Dictionary = tree.aggregate_effects([])
	var literal_neutral: Dictionary = _neutral_effects()

	var swordsman: UnitDefinition = _unit(&"unit.swordsman")
	var archer: UnitDefinition = _unit(&"unit.archer")
	var worker: UnitDefinition = _unit(&"unit.worker")
	var catapult: UnitDefinition = _unit(&"unit.catapult")
	for definition: UnitDefinition in [swordsman, archer, worker, catapult]:
		var base_stats: Dictionary = _base_unit_stats(definition)
		for label: String in ["empty", "tree_neutral", "literal_neutral"]:
			var effects: Dictionary = no_effects
			if label == "tree_neutral":
				effects = tree_neutral
			elif label == "literal_neutral":
				effects = literal_neutral
			var stats: Dictionary = SkirmishTechBonuses.resolve_unit_stats(definition, effects)
			assert_eq(stats.size(), 7, "unit stat schema for %s (%s)" % [String(definition.unit_id), label])
			for key: String in SkirmishTechBonuses.UNIT_STAT_KEYS:
				assert_true(stats.has(key), "missing stat %s" % key)
			_assert_stats(stats, base_stats, "%s/%s" % [String(definition.unit_id), label])

	# Explicit base values for stable authored units.
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(swordsman, no_effects), {
		"max_health": 110.0, "attack_damage": 16.0, "attack_range": 1.7, "move_speed": 4.4,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 16.0,
	}, "swordsman base")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(archer, no_effects), {
		"max_health": 55.0, "attack_damage": 10.0, "attack_range": 7.0, "move_speed": 4.6,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 14.0,
	}, "archer base")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(worker, no_effects), {
		"max_health": 45.0, "attack_damage": 4.0, "attack_range": 1.4, "move_speed": 4.6,
		"gather_rate": 0.8, "build_power": 1.0, "train_time_seconds": 8.0,
	}, "worker base")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(catapult, no_effects), {
		"max_health": 160.0, "attack_damage": 45.0, "attack_range": 9.0, "move_speed": 2.6,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 28.0,
	}, "catapult base")

	# Buildings.
	var watchtower: BuildingDefinition = _building(&"building.watchtower")
	var campfire: BuildingDefinition = _building(&"building.campfire")
	var barracks: BuildingDefinition = _building(&"building.barracks")
	for definition: BuildingDefinition in [watchtower, campfire, barracks]:
		var stats: Dictionary = SkirmishTechBonuses.resolve_building_stats(definition, no_effects)
		assert_eq(stats.size(), 2, "building stat schema")
		_assert_stats(stats, _base_building_stats(definition), "%s base" % String(definition.building_id))
		_assert_stats(SkirmishTechBonuses.resolve_building_stats(definition, tree_neutral), _base_building_stats(definition), "%s neutral" % String(definition.building_id))

	# Key roster helper covers every TechnologyDefinition effect key.
	var used_keys: Array[String] = SkirmishTechBonuses.get_all_effect_keys_used()
	assert_eq(used_keys.size(), 10)
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		assert_true(used_keys.has(key), "missing multiplier key %s" % key)
	for key: String in TechnologyDefinition.ADDITIVE_EFFECT_KEYS:
		assert_true(used_keys.has(key), "missing additive key %s" % key)
	used_keys.clear()
	assert_eq(SkirmishTechBonuses.get_all_effect_keys_used().size(), 10, "helper must return a fresh copy")


func test_role_gating_for_attack_effects() -> void:
	var effects: Dictionary = _sample_effects()
	var swordsman: UnitDefinition = _unit(&"unit.swordsman")
	var archer: UnitDefinition = _unit(&"unit.archer")
	var worker: UnitDefinition = _unit(&"unit.worker")
	var catapult: UnitDefinition = _unit(&"unit.catapult")

	# Infantry: melee multiplier only, no ranged bonus on range.
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(swordsman, effects), {
		"max_health": 132.0, "attack_damage": 24.0, "attack_range": 1.7, "move_speed": 4.84,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 12.8,
	}, "swordsman sample")
	# Ranged: ranged damage + range bonus, never melee multiplier.
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(archer, effects), {
		"max_health": 66.0, "attack_damage": 12.0, "attack_range": 9.0, "move_speed": 5.06,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 11.2,
	}, "archer sample")
	# Siege: attack and range unchanged.
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(catapult, effects), {
		"max_health": 192.0, "attack_damage": 45.0, "attack_range": 9.0, "move_speed": 2.86,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 22.4,
	}, "catapult sample")
	# Worker: attack/range unchanged; gather and build scaled.
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(worker, effects), {
		"max_health": 54.0, "attack_damage": 4.0, "attack_range": 1.4, "move_speed": 5.06,
		"gather_rate": 0.92, "build_power": 1.2, "train_time_seconds": 6.4,
	}, "worker sample")

	# Cavalry counts as melee; support counts as neither melee nor ranged.
	var cavalry: UnitDefinition = _make_unit(&"cavalry", 100.0, 20.0, 1.8, 6.0, 18.0)
	var support: UnitDefinition = _make_unit(&"support", 70.0, 8.0, 6.0, 4.2, 15.0)
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(cavalry, effects), {
		"max_health": 120.0, "attack_damage": 30.0, "attack_range": 1.8, "move_speed": 6.6,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 14.4,
	}, "cavalry sample")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(support, effects), {
		"max_health": 84.0, "attack_damage": 8.0, "attack_range": 6.0, "move_speed": 4.62,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 12.0,
	}, "support sample")

	# Isolated attack effects confirm gating in both directions.
	var melee_only: Dictionary = {"melee_damage_multiplier": 1.25}
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, melee_only)["attack_damage"]), 20.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(cavalry, melee_only)["attack_damage"]), 25.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(archer, melee_only)["attack_damage"]), 10.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(catapult, melee_only)["attack_damage"]), 45.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(worker, melee_only)["attack_damage"]), 4.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(support, melee_only)["attack_damage"]), 8.0, 0.00001)
	var ranged_only: Dictionary = {"ranged_damage_multiplier": 1.15, "ranged_range_bonus": 1.5}
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(archer, ranged_only)["attack_damage"]), 11.5, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(archer, ranged_only)["attack_range"]), 8.5, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, ranged_only)["attack_damage"]), 16.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, ranged_only)["attack_range"]), 1.7, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(support, ranged_only)["attack_range"]), 6.0, 0.00001)

	# Buildings: building health and tower damage multipliers.
	_assert_stats(SkirmishTechBonuses.resolve_building_stats(_building(&"building.watchtower"), effects), {
		"max_health": 500.0, "attack_damage": 16.1,
	}, "watchtower sample")
	_assert_stats(SkirmishTechBonuses.resolve_building_stats(_building(&"building.town_center"), effects), {
		"max_health": 2000.0, "attack_damage": 0.0,
	}, "town center sample")
	_assert_stats(SkirmishTechBonuses.resolve_building_stats(_building(&"building.barracks"), effects), {
		"max_health": 625.0, "attack_damage": 0.0,
	}, "barracks sample")
	# Unit-only multipliers never leak into buildings and vice versa.
	var tower_only: Dictionary = {"tower_damage_multiplier": 2.0}
	assert_almost_eq(float(SkirmishTechBonuses.resolve_building_stats(_building(&"building.watchtower"), tower_only)["attack_damage"]), 28.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_building_stats(_building(&"building.watchtower"), tower_only)["max_health"]), 400.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, tower_only)["attack_damage"]), 16.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, effects)["max_health"]), 132.0, 0.00001)


func test_invalid_and_out_of_range_effects_are_ignored() -> void:
	var swordsman: UnitDefinition = _unit(&"unit.swordsman")
	var archer: UnitDefinition = _unit(&"unit.archer")
	var worker: UnitDefinition = _unit(&"unit.worker")
	var watchtower: BuildingDefinition = _building(&"building.watchtower")
	var invalid_effects: Array[Dictionary] = [
		{"gather_rate_multiplier": NAN, "move_speed_multiplier": INF, "melee_damage_multiplier": -INF},
		{"ranged_damage_multiplier": NAN, "ranged_range_bonus": NAN, "unit_health_multiplier": INF},
		{"melee_damage_multiplier": 0.05, "ranged_damage_multiplier": 5.01, "unit_health_multiplier": 0.0},
		{"move_speed_multiplier": 0.099, "gather_rate_multiplier": -1.0, "build_speed_multiplier": 0.09},
		{"train_time_multiplier": 0.05, "building_health_multiplier": 10.0, "tower_damage_multiplier": 0.0},
		{"ranged_range_bonus": -0.5, "unit_health_multiplier": 100.0, "train_time_multiplier": 5.5},
		{"ranged_range_bonus": 20.5, "melee_damage_multiplier": "1.5", "ranged_damage_multiplier": true},
		{"unit_health_multiplier": null, "move_speed_multiplier": [1.5], "gather_rate_multiplier": {}},
		{"unknown_key": 9.0, "melee_damage": 1.5, "": 1.2},
	]
	for effects: Dictionary in invalid_effects:
		_assert_stats(SkirmishTechBonuses.resolve_unit_stats(swordsman, effects), _base_unit_stats(swordsman), "invalid swordsman %s" % str(effects))
		_assert_stats(SkirmishTechBonuses.resolve_unit_stats(archer, effects), _base_unit_stats(archer), "invalid archer %s" % str(effects))
		_assert_stats(SkirmishTechBonuses.resolve_unit_stats(worker, effects), _base_unit_stats(worker), "invalid worker %s" % str(effects))
		_assert_stats(SkirmishTechBonuses.resolve_building_stats(watchtower, effects), _base_building_stats(watchtower), "invalid watchtower %s" % str(effects))

	# Invalid keys do not poison valid keys in the same dictionary.
	var mixed: Dictionary = {"melee_damage_multiplier": 1.25, "ranged_damage_multiplier": NAN, "unit_health_multiplier": 99.0}
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, mixed)["attack_damage"]), 20.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, mixed)["max_health"]), 110.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(archer, mixed)["attack_damage"]), 10.0, 0.00001)

	# Inclusive boundary values are accepted.
	var lower: Dictionary = {
		"unit_health_multiplier": 0.1, "train_time_multiplier": 0.1, "ranged_damage_multiplier": 0.1,
		"ranged_range_bonus": 0.0, "move_speed_multiplier": 0.1,
	}
	var lower_swordsman: Dictionary = SkirmishTechBonuses.resolve_unit_stats(swordsman, lower)
	assert_almost_eq(float(lower_swordsman["max_health"]), 11.0, 0.00001)
	assert_almost_eq(float(lower_swordsman["train_time_seconds"]), 1.6, 0.00001)
	var lower_archer: Dictionary = SkirmishTechBonuses.resolve_unit_stats(archer, lower)
	assert_almost_eq(float(lower_archer["attack_damage"]), 1.0, 0.00001)
	assert_almost_eq(float(lower_archer["attack_range"]), 7.0, 0.00001)
	var upper: Dictionary = {
		"unit_health_multiplier": 5.0, "train_time_multiplier": 5.0, "ranged_damage_multiplier": 5.0,
		"ranged_range_bonus": 20.0, "move_speed_multiplier": 5.0, "melee_damage_multiplier": 5.0,
		"building_health_multiplier": 5.0, "tower_damage_multiplier": 5.0, "gather_rate_multiplier": 5.0,
		"build_speed_multiplier": 5.0,
	}
	var upper_archer: Dictionary = SkirmishTechBonuses.resolve_unit_stats(archer, upper)
	assert_almost_eq(float(upper_archer["attack_damage"]), 50.0, 0.00001)
	assert_almost_eq(float(upper_archer["attack_range"]), 27.0, 0.00001)
	assert_almost_eq(float(upper_archer["max_health"]), 275.0, 0.00001)
	assert_almost_eq(float(upper_archer["train_time_seconds"]), 70.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, upper)["attack_damage"]), 80.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(worker, upper)["gather_rate"]), 4.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(worker, upper)["build_power"]), 5.0, 0.00001)
	var upper_tower: Dictionary = SkirmishTechBonuses.resolve_building_stats(watchtower, upper)
	assert_almost_eq(float(upper_tower["max_health"]), 2000.0, 0.00001)
	assert_almost_eq(float(upper_tower["attack_damage"]), 70.0, 0.00001)

	# StringName effect keys are tolerated as well as String keys.
	var name_keys: Dictionary = {&"melee_damage_multiplier": 1.2, &"ranged_range_bonus": 1.5}
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, name_keys)["attack_damage"]), 19.2, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(archer, name_keys)["attack_range"]), 8.5, 0.00001)

	# Direct helper accessors follow the same sanitisation rules.
	assert_eq(SkirmishTechBonuses.get_multiplier({"gather_rate_multiplier": 1.15}, "gather_rate_multiplier"), 1.15)
	assert_eq(SkirmishTechBonuses.get_multiplier({}, "gather_rate_multiplier"), 1.0)
	assert_eq(SkirmishTechBonuses.get_multiplier({"gather_rate_multiplier": NAN}, "gather_rate_multiplier"), 1.0)
	assert_eq(SkirmishTechBonuses.get_multiplier({"gather_rate_multiplier": 1.15}, "not_a_key"), 1.0)
	assert_eq(SkirmishTechBonuses.get_multiplier({"ranged_range_bonus": 2.0}, "ranged_range_bonus"), 1.0)
	assert_eq(SkirmishTechBonuses.get_bonus({"ranged_range_bonus": 2.0}, "ranged_range_bonus"), 2.0)
	assert_eq(SkirmishTechBonuses.get_bonus({}, "ranged_range_bonus"), 0.0)
	assert_eq(SkirmishTechBonuses.get_bonus({"ranged_range_bonus": INF}, "ranged_range_bonus"), 0.0)
	assert_eq(SkirmishTechBonuses.get_bonus({"gather_rate_multiplier": 1.15}, "gather_rate_multiplier"), 0.0)


func test_null_definition_and_train_time_helper() -> void:
	var effects: Dictionary = _sample_effects()
	var null_unit: Dictionary = SkirmishTechBonuses.resolve_unit_stats(null, effects)
	assert_eq(null_unit.size(), 7)
	for key: String in SkirmishTechBonuses.UNIT_STAT_KEYS:
		assert_eq(null_unit.get(key), 0.0, "null unit stat %s" % key)
	var null_building: Dictionary = SkirmishTechBonuses.resolve_building_stats(null, effects)
	assert_eq(null_building, {"max_health": 0.0, "attack_damage": 0.0})

	# Train-time helper: scaling, clamping and invalid inputs.
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {}), 16.0, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {"train_time_multiplier": 0.8}), 12.8, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {"train_time_multiplier": 0.1}), 1.6, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {"train_time_multiplier": 5.0}), 80.0, 0.00001)
	# Clamped to the 0.1s floor.
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(0.5, {"train_time_multiplier": 0.1}), 0.1, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(0.0, {}), 0.1, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(-4.0, {"train_time_multiplier": 1.2}), 0.1, 0.00001)
	# Non-finite bases and invalid multipliers fall back safely.
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(NAN, {}), 0.1, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(INF, {"train_time_multiplier": 0.8}), 0.1, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(-INF, {}), 0.1, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {"train_time_multiplier": NAN}), 16.0, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {"train_time_multiplier": INF}), 16.0, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {"train_time_multiplier": 0.01}), 16.0, 0.00001, "out-of-range low multiplier ignored")
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {"train_time_multiplier": 6.0}), 16.0, 0.00001, "out-of-range high multiplier ignored")
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(16.0, {"train_time_multiplier": "0.5"}), 16.0, 0.00001, "non-numeric multiplier ignored")
	# Drill use case: caller computes base drill time, helper applies the multiplier.
	var worker: UnitDefinition = _unit(&"unit.worker")
	var drill_base: float = worker.train_time_seconds * 1.5
	var drill_effects: Dictionary = {"train_time_multiplier": 0.8}
	assert_almost_eq(drill_base, 12.0, 0.00001)
	assert_almost_eq(SkirmishTechBonuses.apply_train_time_multiplier(drill_base, drill_effects), 9.6, 0.00001)
	assert_almost_eq(
		SkirmishTechBonuses.apply_train_time_multiplier(worker.train_time_seconds, drill_effects),
		float(SkirmishTechBonuses.resolve_unit_stats(worker, drill_effects)["train_time_seconds"]),
		0.00001
	)


func test_stacked_effects_from_technology_service() -> void:
	var tree: TechnologyTree = _load_authored_tree()
	assert_eq(tree.validate_tree(), PackedStringArray(), "authored tech tree must be valid")
	var service: TechnologyService = TechnologyService.new()
	service.set_auto_process(false)
	service.configure(tree)
	add_root_node(service)
	service.configure_player(1)
	assert_eq(service.get_effects(1), tree.aggregate_effects([]), "unresearched effects must equal the neutral aggregate")

	# Partial research: only agriculture (gather 1.15) applies.
	assert_true(bool(service.start_research(1, &"tech.agriculture", ALL_BUILDINGS)["ok"]))
	service.advance(12.0)
	assert_true(service.is_researched(1, &"tech.agriculture"))
	var worker: UnitDefinition = _unit(&"unit.worker")
	var swordsman: UnitDefinition = _unit(&"unit.swordsman")
	var archer: UnitDefinition = _unit(&"unit.archer")
	var partial: Dictionary = service.get_effects(1)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(worker, partial)["gather_rate"]), 0.8 * 1.15, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, partial)["attack_damage"]), 16.0, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(archer, partial)["attack_range"]), 7.0, 0.00001)

	# Complete the remaining fourteen technologies one at a time through the service.
	for tech_id: StringName in TECH_ORDER:
		if tech_id == &"tech.agriculture":
			continue
		var start: Dictionary = service.start_research(1, tech_id, ALL_BUILDINGS)
		assert_true(bool(start["ok"]), "start %s failed: %s" % [String(tech_id), str(start)])
		var definition: TechnologyDefinition = tree.get_definition(tech_id)
		service.advance(definition.research_time_seconds)
		assert_true(service.is_researched(1, tech_id), "%s must complete after its research time" % String(tech_id))
	assert_eq(service.get_active_research(1), &"")
	assert_eq(service.get_researched(1).size(), 15)

	var effects: Dictionary = service.get_effects(1)
	# All 15 techs: gather 1.15*1.10*1.10, melee 1.20*1.25*1.10*1.15,
	# ranged 1.20*1.15*1.20, bonus 1.5+1.5, unit health 1.20*1.15*1.20,
	# building health 1.25*1.15, tower 1.15*1.25, train time 0.80*0.80.
	assert_almost_eq(float(effects["gather_rate_multiplier"]), 1.3915, 0.00001)
	assert_almost_eq(float(effects["build_speed_multiplier"]), 1.2, 0.00001)
	assert_almost_eq(float(effects["melee_damage_multiplier"]), 1.8975, 0.00001)
	assert_almost_eq(float(effects["ranged_damage_multiplier"]), 1.656, 0.00001)
	assert_almost_eq(float(effects["ranged_range_bonus"]), 3.0, 0.00001)
	assert_almost_eq(float(effects["unit_health_multiplier"]), 1.656, 0.00001)
	assert_almost_eq(float(effects["move_speed_multiplier"]), 1.1, 0.00001)
	assert_almost_eq(float(effects["building_health_multiplier"]), 1.4375, 0.00001)
	assert_almost_eq(float(effects["tower_damage_multiplier"]), 1.4375, 0.00001)
	assert_almost_eq(float(effects["train_time_multiplier"]), 0.64, 0.00001)

	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(swordsman, effects), {
		"max_health": 182.16, "attack_damage": 30.36, "attack_range": 1.7, "move_speed": 4.84,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 10.24,
	}, "all techs swordsman")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(archer, effects), {
		"max_health": 91.08, "attack_damage": 16.56, "attack_range": 10.0, "move_speed": 5.06,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 8.96,
	}, "all techs archer")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(_unit(&"unit.catapult"), effects), {
		"max_health": 264.96, "attack_damage": 45.0, "attack_range": 9.0, "move_speed": 2.86,
		"gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 17.92,
	}, "all techs catapult")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(worker, effects), {
		"max_health": 74.52, "attack_damage": 4.0, "attack_range": 1.4, "move_speed": 5.06,
		"gather_rate": 1.1132, "build_power": 1.2, "train_time_seconds": 5.12,
	}, "all techs worker")
	_assert_stats(SkirmishTechBonuses.resolve_building_stats(_building(&"building.watchtower"), effects), {
		"max_health": 575.0, "attack_damage": 20.125,
	}, "all techs watchtower")
	_assert_stats(SkirmishTechBonuses.resolve_building_stats(_building(&"building.town_center"), effects), {
		"max_health": 2300.0, "attack_damage": 0.0,
	}, "all techs town center")
	_assert_stats(SkirmishTechBonuses.resolve_building_stats(_building(&"building.barracks"), effects), {
		"max_health": 718.75, "attack_damage": 0.0,
	}, "all techs barracks")
	# Player 2 (untouched) resolves to base stats.
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(swordsman, service.get_effects(2)), _base_unit_stats(swordsman), "player 2 neutral")


func test_combine_effects_multiplies_and_adds_with_sanitisation() -> void:
	var neutral: Dictionary = _neutral_effects()
	assert_eq(SkirmishTechBonuses.combine_effects({}, {}), neutral, "combining empty effects yields canonical neutral keys")
	assert_eq(SkirmishTechBonuses.combine_effects({}, {}).size(), 10)
	var a: Dictionary = {
		"gather_rate_multiplier": 1.2, "melee_damage_multiplier": 1.25,
		"unit_health_multiplier": 1.2, "ranged_range_bonus": 1.5, "train_time_multiplier": 0.8,
	}
	var b: Dictionary = {
		"gather_rate_multiplier": 1.1, "melee_damage_multiplier": 1.1,
		"unit_health_multiplier": 1.1, "ranged_range_bonus": 2.0, "train_time_multiplier": 0.9,
		"move_speed_multiplier": 1.1,
	}
	var combined: Dictionary = SkirmishTechBonuses.combine_effects(a, b)
	assert_eq(combined.size(), 10)
	for key: String in SkirmishTechBonuses.get_all_effect_keys_used():
		assert_true(combined.has(key), "combined missing %s" % key)
	assert_almost_eq(float(combined["gather_rate_multiplier"]), 1.2 * 1.1, 0.00001)
	assert_almost_eq(float(combined["melee_damage_multiplier"]), 1.25 * 1.1, 0.00001)
	assert_almost_eq(float(combined["unit_health_multiplier"]), 1.2 * 1.1, 0.00001)
	assert_almost_eq(float(combined["ranged_range_bonus"]), 3.5, 0.00001, "additive bonus sums")
	assert_almost_eq(float(combined["train_time_multiplier"]), 0.8 * 0.9, 0.00001)
	assert_almost_eq(float(combined["move_speed_multiplier"]), 1.1, 0.00001)
	assert_almost_eq(float(combined["build_speed_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(combined["ranged_damage_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(combined["building_health_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(combined["tower_damage_multiplier"]), 1.0, 0.00001)
	# Commutative and identity-like.
	assert_eq(SkirmishTechBonuses.combine_effects(b, a), combined, "combine_effects must be commutative")
	assert_eq(SkirmishTechBonuses.combine_effects(a, {}), SkirmishTechBonuses.combine_effects({}, a))
	assert_almost_eq(float(SkirmishTechBonuses.combine_effects(a, {})["gather_rate_multiplier"]), 1.2, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.combine_effects(a, {})["ranged_range_bonus"]), 1.5, 0.00001)

	# Invalid, non-finite, out-of-range and unknown entries are ignored on either side.
	var dirty_a: Dictionary = {
		"gather_rate_multiplier": NAN, "melee_damage_multiplier": 99.0, "ranged_range_bonus": -1.0,
		"unit_health_multiplier": "1.2", "bogus": 5.0,
	}
	var dirty_b: Dictionary = {
		"gather_rate_multiplier": 1.1, "train_time_multiplier": INF, "ranged_range_bonus": 25.0,
		"move_speed_multiplier": true, "tower_damage_multiplier": 0.05,
	}
	var sanitized: Dictionary = SkirmishTechBonuses.combine_effects(dirty_a, dirty_b)
	assert_eq(sanitized.size(), 10)
	assert_almost_eq(float(sanitized["gather_rate_multiplier"]), 1.1, 0.00001, "invalid side falls back to neutral")
	assert_almost_eq(float(sanitized["melee_damage_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(sanitized["unit_health_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(sanitized["ranged_range_bonus"]), 0.0, 0.00001)
	assert_almost_eq(float(sanitized["train_time_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(sanitized["move_speed_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(sanitized["tower_damage_multiplier"]), 1.0, 0.00001)
	assert_false(sanitized.has("bogus"))

	# StringName keys are tolerated and the result is a fresh dictionary.
	var name_keys: Dictionary = {&"gather_rate_multiplier": 1.05, &"ranged_range_bonus": 1.5}
	var mixed_keys: Dictionary = SkirmishTechBonuses.combine_effects(name_keys, {"gather_rate_multiplier": 1.15})
	assert_almost_eq(float(mixed_keys["gather_rate_multiplier"]), 1.2075, 0.00001)
	assert_almost_eq(float(mixed_keys["ranged_range_bonus"]), 1.5, 0.00001)
	mixed_keys["gather_rate_multiplier"] = 99.0
	assert_almost_eq(float(SkirmishTechBonuses.combine_effects(name_keys, {"gather_rate_multiplier": 1.15})["gather_rate_multiplier"]), 1.2075, 0.00001)
	# Combined effects feed the resolvers unchanged.
	var swordsman: UnitDefinition = _unit(&"unit.swordsman")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(swordsman, combined), {
		"max_health": 110.0 * 1.2 * 1.1, "attack_damage": 16.0 * 1.25 * 1.1, "attack_range": 1.7,
		"move_speed": 4.4 * 1.1, "gather_rate": 0.0, "build_power": 0.0,
		"train_time_seconds": 16.0 * 0.8 * 0.9,
	}, "combined resolved swordsman")


func test_combine_effects_with_age_perks_and_tech_service() -> void:
	var tree: TechnologyTree = _load_authored_tree()
	var tech_service: TechnologyService = TechnologyService.new()
	tech_service.set_auto_process(false)
	tech_service.configure(tree)
	add_root_node(tech_service)
	tech_service.configure_player(1)

	var age_service: AgeService = AgeService.new()
	age_service.configure(SkirmishContentRegistry.get_age_definitions())
	add_root_node(age_service)
	age_service.configure_player(1)

	var worker: UnitDefinition = _unit(&"unit.worker")
	var swordsman: UnitDefinition = _unit(&"unit.swordsman")
	var archer: UnitDefinition = _unit(&"unit.archer")
	var combined: Dictionary = SkirmishTechBonuses.combine_effects(tech_service.get_effects(1), age_service.get_perk_effects(1))
	assert_eq(combined.size(), 10)
	assert_almost_eq(float(combined["gather_rate_multiplier"]), 1.0, 0.00001, "Outpost Age has neutral perks")
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(worker, combined)["gather_rate"]), 0.8, 0.00001)

	# Feudal Age: gather x1.05 and population +5; stacks with agriculture x1.15.
	assert_true(bool(age_service.start_advance(1, [])["ok"]))
	age_service.advance(42.0)
	assert_eq(age_service.get_current_age(1), &"age.feudal")
	assert_eq(age_service.get_population_bonus(1), 5)
	var campfire: Array[StringName] = _ids(["building.campfire"])
	var resource_camp: Array[StringName] = _ids(["building.resource_camp"])
	assert_true(bool(tech_service.start_research(1, &"tech.agriculture", resource_camp)["ok"]))
	tech_service.advance(12.0)
	combined = SkirmishTechBonuses.combine_effects(tech_service.get_effects(1), age_service.get_perk_effects(1))
	assert_almost_eq(float(combined["gather_rate_multiplier"]), 1.05 * 1.15, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(worker, combined)["gather_rate"]), 0.8 * 1.2075, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(worker, combined)["gather_rate"]) * 1.6, 1.5456, 0.00001, "Farmer specialization example")
	assert_almost_eq(float(combined["build_speed_multiplier"]), 1.0, 0.00001)
	assert_almost_eq(float(combined["unit_health_multiplier"]), 1.0, 0.00001)

	# Castle Age: requires barracks + blacksmith; unit/building health x1.10.
	assert_eq(age_service.can_start_advance(1, campfire), {"ok": false, "reason": &"missing_building"})
	var castle_buildings: Array[StringName] = _ids([
		"building.campfire", "building.resource_camp", "building.barracks",
		"building.blacksmith", "building.archery_range", "building.stable", "building.workshop",
	])
	assert_true(bool(age_service.start_advance(1, castle_buildings)["ok"]))
	age_service.advance(38.0)
	assert_eq(age_service.get_current_age(1), &"age.castle")
	assert_eq(age_service.get_population_bonus(1), 10)
	# Research bronze_weapons (15s) then scale_armor (20s) for unit health x1.20.
	assert_true(bool(tech_service.start_research(1, &"tech.bronze_weapons", castle_buildings)["ok"]))
	tech_service.advance(15.0)
	assert_true(bool(tech_service.start_research(1, &"tech.scale_armor", castle_buildings)["ok"]))
	tech_service.advance(20.0)
	combined = SkirmishTechBonuses.combine_effects(tech_service.get_effects(1), age_service.get_perk_effects(1))
	assert_almost_eq(float(combined["unit_health_multiplier"]), 1.10 * 1.20, 0.00001)
	assert_almost_eq(float(combined["gather_rate_multiplier"]), 1.05 * 1.15, 0.00001, "Castle perk replaces the Feudal total, it does not compound")
	assert_almost_eq(float(combined["building_health_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, combined)["max_health"]), 110.0 * 1.32, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(swordsman, combined)["attack_damage"]), 16.0 * 1.20, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_unit_stats(archer, combined)["max_health"]), 55.0 * 1.32, 0.00001)
	assert_almost_eq(float(SkirmishTechBonuses.resolve_building_stats(_building(&"building.watchtower"), combined)["max_health"]), 400.0 * 1.10, 0.00001)

	# Imperial Age: requires workshop too; full cumulative perk set.
	var no_workshop: Array[StringName] = _ids(["building.barracks", "building.blacksmith"])
	assert_eq(age_service.can_start_advance(1, no_workshop), {"ok": false, "reason": &"missing_building"})
	assert_true(bool(age_service.start_advance(1, castle_buildings)["ok"]))
	age_service.advance(50.0)
	assert_eq(age_service.get_current_age(1), &"age.imperial")
	assert_eq(age_service.get_population_bonus(1), 20)
	combined = SkirmishTechBonuses.combine_effects(tech_service.get_effects(1), age_service.get_perk_effects(1))
	assert_almost_eq(float(combined["gather_rate_multiplier"]), 1.10 * 1.15, 0.00001)
	assert_almost_eq(float(combined["unit_health_multiplier"]), 1.20 * 1.20, 0.00001)
	assert_almost_eq(float(combined["melee_damage_multiplier"]), 1.10 * 1.20, 0.00001)
	assert_almost_eq(float(combined["ranged_damage_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(combined["building_health_multiplier"]), 1.15, 0.00001)
	assert_almost_eq(float(combined["tower_damage_multiplier"]), 1.10, 0.00001)
	assert_almost_eq(float(combined["train_time_multiplier"]), 0.85, 0.00001)
	assert_almost_eq(float(combined["ranged_range_bonus"]), 0.0, 0.00001)
	assert_almost_eq(float(combined["build_speed_multiplier"]), 1.0, 0.00001)
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(swordsman, combined), {
		"max_health": 110.0 * 1.44, "attack_damage": 16.0 * 1.20 * 1.10, "attack_range": 1.7,
		"move_speed": 4.4, "gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 16.0 * 0.85,
	}, "imperial combined swordsman")
	_assert_stats(SkirmishTechBonuses.resolve_unit_stats(archer, combined), {
		"max_health": 55.0 * 1.44, "attack_damage": 10.0 * 1.10, "attack_range": 7.0,
		"move_speed": 4.6, "gather_rate": 0.0, "build_power": 0.0, "train_time_seconds": 14.0 * 0.85,
	}, "imperial combined archer")
	var imperial_tower: Dictionary = SkirmishTechBonuses.resolve_building_stats(_building(&"building.watchtower"), combined)
	assert_almost_eq(float(imperial_tower["max_health"]), 400.0 * 1.15, 0.00001)
	assert_almost_eq(float(imperial_tower["attack_damage"]), 14.0 * 1.10, 0.00001)
	# Player 2 (untouched) stays in the Outpost Age with neutral perks.
	var player_two: Dictionary = SkirmishTechBonuses.combine_effects(tech_service.get_effects(2), age_service.get_perk_effects(2))
	assert_eq(age_service.get_current_age(2), &"age.outpost")
	assert_almost_eq(float(player_two["gather_rate_multiplier"]), 1.0, 0.00001)
	assert_eq(player_two, _neutral_effects())

