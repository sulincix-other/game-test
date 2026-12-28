extends "res://tests/framework/test_case.gd"
## Unit checks for nation heroes: heroes declared by every nation, catalog
## resolution and the pure Skirmish hero rules (unit adaptation + third-person
## input/targeting helpers).

const EXPECTED_NATION_HEROES: Dictionary = {
	&"nation.aurelith": &"hero.aurelith_dawnmarshal",
	&"nation.ironvale": &"hero.ironvale_warden",
	&"nation.thornwood": &"hero.thornwood_huntmaster",
	&"nation.dunescar": &"hero.dunescar_sandblade",
}


func test_every_nation_declares_a_valid_nation_hero() -> void:
	var seen_heroes: Dictionary = {}
	for nation_id: StringName in NationRegistry.get_nation_ids():
		var nation: NationDefinition = NationRegistry.get_nation_definition(nation_id)
		assert_not_null(nation, "missing nation %s" % String(nation_id))
		if nation == null:
			continue
		assert_eq(nation.hero_id, EXPECTED_NATION_HEROES.get(nation_id, &""), "%s hero id" % String(nation_id))
		assert_eq(nation.get_hero_id(), nation.hero_id)
		var hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition(nation)
		assert_not_null(hero, "%s must resolve its hero" % String(nation_id))
		if hero == null:
			continue
		assert_eq(hero.hero_id, nation.hero_id)
		assert_true(hero.validate().is_empty(), "%s hero must validate: %s" % [String(nation_id), str(hero.validate())])
		assert_false(seen_heroes.has(hero.hero_id), "nation heroes must be distinct")
		seen_heroes[hero.hero_id] = true
		assert_true(PlaceholderModelFactory.is_known_key(SkirmishHeroRules.get_model_key(hero)), "known hero model")
	assert_eq(seen_heroes.size(), 4, "four distinct nation heroes")


func test_nation_hero_catalog_lists_legacy_and_nation_heroes() -> void:
	NationHeroCatalog.clear_cache()
	var ids: Array[StringName] = NationHeroCatalog.get_hero_ids()
	assert_eq(ids.size(), NationHeroCatalog.HERO_FILES.size(), "every registered hero file loads")
	assert_true(ids.has(&"hero.knight"), "alternate hero definition stays available")
	for nation_id: StringName in EXPECTED_NATION_HEROES.keys():
		assert_true(ids.has(EXPECTED_NATION_HEROES[nation_id] as StringName))
	assert_null(NationHeroCatalog.get_hero_definition(&"hero.unknown"))
	assert_null(NationHeroCatalog.get_nation_hero_definition_by_id(&"nation.unknown"))
	for nation_id: StringName in EXPECTED_NATION_HEROES.keys():
		var hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition_by_id(nation_id)
		assert_not_null(hero)
		if hero != null:
			assert_eq(hero.hero_id, EXPECTED_NATION_HEROES[nation_id] as StringName)


func test_nation_and_hero_definition_validate_new_fields() -> void:
	var nation: NationDefinition = NationRegistry.get_nation_definition(&"nation.aurelith")
	assert_not_null(nation)
	if nation != null:
		var broken: NationDefinition = nation.duplicate() as NationDefinition
		broken.hero_id = &"unit.oops"
		assert_true(_errors_contain(broken.validate(), "hero_id"), "bad hero_id prefix is rejected")
		broken.hero_id = &""
		assert_true(broken.validate().is_empty(), "empty hero_id stays valid for hero-less nations")

	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(&"hero.ironvale_warden")
	assert_not_null(hero)
	if hero != null:
		var bad_vision: HeroDefinition = hero.duplicate() as HeroDefinition
		bad_vision.vision_range = 0.0
		assert_true(_errors_contain(bad_vision.validate(), "vision_range"), "zero vision is rejected")
		var bad_model: HeroDefinition = hero.duplicate() as HeroDefinition
		bad_model.model_key = &"unit.militia"
		assert_true(_errors_contain(bad_model.validate(), "model_key"), "non-hero model keys are rejected")
		assert_eq(hero.get_recall_cost(), {"gold": 150, "food": 100},
			"data-driven Town Center recall cost")
		var bad_recall_gold: HeroDefinition = hero.duplicate() as HeroDefinition
		bad_recall_gold.recall_cost_gold = -1
		assert_true(_errors_contain(bad_recall_gold.validate(), "recall_cost_gold"),
			"negative recall gold is rejected")
		var bad_recall_food: HeroDefinition = hero.duplicate() as HeroDefinition
		bad_recall_food.recall_cost_food = -1
		assert_true(_errors_contain(bad_recall_food.validate(), "recall_cost_food"),
			"negative recall food is rejected")
		var free_recall := HeroDefinition.new()
		free_recall.recall_cost_gold = 0
		free_recall.recall_cost_food = 0
		assert_eq(free_recall.get_recall_cost(), {}, "zero recall costs return an empty dict")


func test_build_unit_definition_adapts_hero_as_free_champion() -> void:
	var warden: HeroDefinition = NationHeroCatalog.get_hero_definition(&"hero.ironvale_warden")
	assert_not_null(warden)
	if warden == null:
		return
	var definition: UnitDefinition = SkirmishHeroRules.build_unit_definition(warden)
	assert_not_null(definition)
	assert_eq(definition.unit_id, &"hero.ironvale_warden")
	assert_eq(definition.display_name, "Ironvale Warden")
	assert_eq(definition.role, &"infantry")
	assert_eq(definition.model_key, &"hero.knight")
	assert_eq(definition.population_cost, 0, "heroes cost no population")
	assert_eq(definition.wood_cost + definition.stone_cost + definition.gold_cost + definition.food_cost, 0)
	assert_almost_eq(definition.max_health, warden.max_health, 0.001)
	assert_almost_eq(definition.move_speed, warden.move_speed, 0.001)
	assert_almost_eq(definition.attack_damage, warden.attack_damage, 0.001)
	assert_almost_eq(definition.attack_range, warden.attack_range, 0.001)
	assert_almost_eq(definition.attack_interval, warden.attack_interval, 0.001)
	assert_almost_eq(definition.vision_range, 12.0, 0.001)
	assert_eq(definition.damage_type, &"blunt")
	assert_eq(definition.armor_type, &"heavy")
	assert_true(definition.validate().is_empty(), "adapted hero definition must validate: %s" % str(definition.validate()))
	var huntmaster: HeroDefinition = NationHeroCatalog.get_hero_definition(&"hero.thornwood_huntmaster")
	assert_not_null(huntmaster)
	if huntmaster != null:
		var ranged: UnitDefinition = SkirmishHeroRules.build_unit_definition(huntmaster)
		assert_eq(ranged.role, &"ranged", "long-reach hero adapts to the ranged role")
		assert_eq(ranged.model_key, &"hero.ranger")
		assert_almost_eq(ranged.vision_range, 15.0, 0.001)


func test_model_key_falls_back_to_hero_class() -> void:
	var hero := HeroDefinition.new()
	hero.hero_id = &"hero.test"
	hero.display_name = "Test"
	hero.hero_class = &"ranger"
	hero.model_key = &""
	assert_eq(SkirmishHeroRules.get_model_key(hero), &"hero.ranger")
	hero.hero_class = &"rogue"
	assert_eq(SkirmishHeroRules.get_model_key(hero), &"hero.rogue")
	hero.hero_class = &"commander"
	assert_eq(SkirmishHeroRules.get_model_key(hero), &"hero.commander")
	hero.hero_class = &"knight"
	assert_eq(SkirmishHeroRules.get_model_key(hero), &"hero.knight")
	hero.model_key = &"hero.commander"
	assert_eq(SkirmishHeroRules.get_model_key(hero), &"hero.commander", "explicit model key wins")
	assert_eq(SkirmishHeroRules.get_model_key(null), &"")
	assert_null(SkirmishHeroRules.build_unit_definition(null))


func test_hero_input_direction_and_facing_helpers() -> void:
	assert_almost_eq(SkirmishHeroRules.get_sprint_multiplier(true), 1.35, 0.001)
	assert_almost_eq(SkirmishHeroRules.get_sprint_multiplier(false), 1.0, 0.001)
	assert_almost_eq(SkirmishHeroRules.sanitize_input_delta(0.016), 0.016, 0.0001)
	assert_almost_eq(SkirmishHeroRules.sanitize_input_delta(5.0), 0.1, 0.0001, "input delta is clamped")
	assert_almost_eq(SkirmishHeroRules.sanitize_input_delta(-1.0), 0.0, 0.0001)
	assert_almost_eq(SkirmishHeroRules.sanitize_input_delta(NAN), 0.0, 0.0001)

	assert_true(SkirmishHeroRules.sanitize_move_direction(Vector3(0.0, 3.0, 0.0)) == Vector3.ZERO, "vertical input ignored")
	assert_true(SkirmishHeroRules.sanitize_move_direction(Vector3(3.0, 0.0, 4.0)).is_equal_approx(Vector3(0.6, 0.0, 0.8)), "clamped to unit length")
	assert_true(SkirmishHeroRules.sanitize_look_direction(Vector3.ZERO) == Vector3.ZERO)
	assert_almost_eq(SkirmishHeroRules.get_facing_yaw(Vector3(0.0, 0.0, -1.0)), PI, 0.0001)
	assert_almost_eq(SkirmishHeroRules.get_facing_yaw(Vector3(1.0, 0.0, 0.0)), PI * 0.5, 0.0001)

	# Camera yaw 0 looks along -Z: W moves forward, D strafes right.
	var forward_move: Vector3 = SkirmishHeroRules.move_direction_from_input(Vector2(0.0, -1.0), 0.0)
	assert_true(forward_move.is_equal_approx(Vector3(0.0, 0.0, -1.0)), "W maps to camera forward")
	var right_move: Vector3 = SkirmishHeroRules.move_direction_from_input(Vector2(1.0, 0.0), 0.0)
	assert_true(right_move.is_equal_approx(Vector3(1.0, 0.0, 0.0)), "D maps to camera right")
	var diagonal: Vector3 = SkirmishHeroRules.move_direction_from_input(Vector2(1.0, -1.0), 0.0)
	assert_almost_eq(diagonal.length(), 1.0, 0.0001, "diagonal input stays unit length")
	# Quarter-turn camera: forward is -X.
	var turned: Vector3 = SkirmishHeroRules.move_direction_from_input(Vector2(0.0, -1.0), PI * 0.5)
	assert_true(turned.is_equal_approx(Vector3(-1.0, 0.0, 0.0)), "movement is relative to camera yaw")
	assert_true(SkirmishHeroRules.move_direction_from_input(Vector2(NAN, 0.0), 0.0) == Vector3.ZERO)


func test_attack_target_selection_prefers_aim_cone_then_close_fallback() -> void:
	var origin := Vector3(0.0, 0.0, 0.0)
	var candidates: Array[Dictionary] = [
		{"entity_id": 10, "position": Vector3(0.0, 0.0, -2.5), "radius": 0.35},
		{"entity_id": 11, "position": Vector3(2.2, 0.0, 0.2), "radius": 0.35},
	]
	assert_eq(
		SkirmishHeroRules.select_attack_target(candidates, origin, Vector3(0.0, 0.0, -1.0), 3.4),
		10, "target in the aim cone wins"
	)
	assert_eq(
		SkirmishHeroRules.select_attack_target(candidates, origin, Vector3(1.0, 0.0, 0.0), 3.4),
		11, "turning toward the side target selects it"
	)
	# Side target outside fallback reach with a far aim cone target is not hit.
	var far_candidates: Array[Dictionary] = [
		{"entity_id": 20, "position": Vector3(0.0, 0.0, -3.0), "radius": 0.35},
		{"entity_id": 21, "position": Vector3(3.0, 0.0, 0.0), "radius": 0.35},
	]
	assert_eq(SkirmishHeroRules.select_attack_target(far_candidates, origin, Vector3(0.0, 0.0, -1.0), 3.4), 20)
	assert_eq(SkirmishHeroRules.select_attack_target(far_candidates, origin, Vector3(0.0, 0.0, 1.0), 3.4), 0, "nothing behind or outside fallback")
	# Building-sized radius extends reach (campfire ~2.2 radius at 5.0 m).
	var building_candidates: Array[Dictionary] = [
		{"entity_id": 30, "position": Vector3(0.0, 0.0, -5.0), "radius": 2.2},
	]
	assert_eq(SkirmishHeroRules.select_attack_target(building_candidates, origin, Vector3(0.0, 0.0, -1.0), 3.4), 30, "large target radius counts")
	# Zero aim direction considers every candidate in reach by distance.
	var nearest: Array[Dictionary] = [
		{"entity_id": 40, "position": Vector3(0.0, 0.0, 2.2), "radius": 0.35},
		{"entity_id": 41, "position": Vector3(0.0, 0.0, 1.0), "radius": 0.35},
	]
	assert_eq(SkirmishHeroRules.select_attack_target(nearest, origin, Vector3.ZERO, 3.4), 41)
	var empty: Array[Dictionary] = []
	assert_eq(SkirmishHeroRules.select_attack_target(empty, origin, Vector3(0.0, 0.0, -1.0), 3.4), 0)


func _errors_contain(errors: PackedStringArray, needle: String) -> bool:
	for line: String in errors:
		if line.contains(needle):
			return true
	return false
