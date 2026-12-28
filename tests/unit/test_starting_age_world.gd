extends "res://tests/framework/test_case.gd"
## World integration tests for the "Starting Age" match option: players (AI
## included) begin at the configured age with its perks/population/unlocks, and
## invalid/legacy input falls back to the first (Outpost) age.

const PLAYER: int = 1
const ENEMY: int = 2


func _create_world(
	options: Dictionary = {}, roster: MatchRoster = null, start: bool = true
) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "StartingAgeWorld"
	add_root_node(world)
	world.configure(map, {}, options, roster)
	world.set_ai_enabled(false)
	if start:
		world.start_match()
	world.set_physics_process(false)
	return world


func test_default_world_starts_at_outpost_with_option_recorded() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_eq(world.get_current_age(PLAYER), &"age.outpost", "default starting age is Outpost")
	assert_eq(world.get_current_age(ENEMY), &"age.outpost")
	assert_eq(world.get_age_service().get_starting_age(), &"age.outpost")
	assert_eq(String(world.get_match_options().get("starting_age_id", "")), "age.outpost")
	assert_eq(world.get_next_age_definition(PLAYER).age_id, &"age.feudal")
	assert_eq(world.get_age_population_bonus(PLAYER), 0, "Outpost grants no population bonus")


func test_feudal_castle_and_imperial_starting_ages_apply_state_perks_and_caps() -> void:
	var baseline: SkirmishWorld = await _create_world()
	var baseline_cap: int = int(baseline.get_population(PLAYER)["cap"])
	var expected: Dictionary = {
		"age.feudal": &"age.castle",
		"age.castle": &"age.imperial",
		"age.imperial": &"",
	}
	for raw_age: String in expected.keys():
		var age_id: StringName = StringName(raw_age)
		var definition: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		assert_not_null(definition, "%s definition exists" % raw_age)
		if definition == null:
			continue
		var world: SkirmishWorld = await _create_world({"starting_age_id": raw_age})
		assert_eq(world.get_current_age(PLAYER), age_id, "player starts at %s" % raw_age)
		assert_eq(world.get_current_age(ENEMY), age_id, "enemy starts at %s too" % raw_age)
		assert_eq(String(world.get_match_options().get("starting_age_id", "")), raw_age)
		var current_definition: AgeDefinition = world.get_current_age_definition(PLAYER)
		assert_not_null(current_definition)
		if current_definition != null:
			assert_eq(current_definition.order, definition.order)
		var next_definition: AgeDefinition = world.get_next_age_definition(PLAYER)
		if expected[raw_age] == &"":
			assert_null(next_definition, "Imperial has no next age")
		else:
			assert_not_null(next_definition)
			if next_definition != null:
				assert_eq(next_definition.age_id, expected[raw_age] as StringName, "next age from %s" % raw_age)
		assert_eq(world.get_age_population_bonus(PLAYER), definition.population_bonus,
			"population bonus of %s applies" % raw_age)
		assert_eq(int(world.get_population(PLAYER)["cap"]), baseline_cap + definition.population_bonus,
			"%s raises the population cap by its bonus" % raw_age)
		assert_eq(world.get_age_perk_effects(PLAYER), definition.get_perk_effects(),
			"%s perk effects apply" % raw_age)
		assert_eq(world.get_effects(PLAYER), definition.get_perk_effects(),
			"combined effects include the starting age perks")


func test_starting_age_gates_content_matrix_and_advance_prerequisites() -> void:
	var outpost: SkirmishWorld = await _create_world()
	var feudal: SkirmishWorld = await _create_world({"starting_age_id": "age.feudal"})
	var castle: SkirmishWorld = await _create_world({"starting_age_id": "age.castle"})
	var imperial: SkirmishWorld = await _create_world({"starting_age_id": "age.imperial"})
	assert_false(outpost.is_unit_unlocked(PLAYER, &"unit.skirmisher"), "Feudal unit locked at Outpost")
	assert_true(feudal.is_unit_unlocked(PLAYER, &"unit.skirmisher"), "Feudal unit unlocked at Feudal start")
	assert_true(feudal.is_building_unlocked(PLAYER, &"building.farm"), "Feudal building unlocked at Feudal start")
	assert_false(feudal.is_building_unlocked(PLAYER, &"building.reinforced_wall"), "Castle building locked at Feudal start")
	assert_true(castle.is_building_unlocked(PLAYER, &"building.reinforced_wall"),
		"Castle building unlocked at Castle start")
	assert_true(castle.is_unit_unlocked(PLAYER, &"unit.knight"), "Castle unit unlocked at Castle start")
	assert_false(castle.is_unit_unlocked(PLAYER, &"unit.paladin"), "Imperial unit locked at Castle start")
	assert_true(imperial.is_unit_unlocked(PLAYER, &"unit.paladin"), "Imperial unit unlocked at Imperial start")
	assert_false(imperial.is_unit_unlocked(PLAYER, &"unit.not_a_unit"), "unknown ids stay locked")
	# Advancing from a selected starting age requires the next age's prerequisites.
	var check: Dictionary = castle.can_advance_age(PLAYER)
	assert_false(bool(check.get("ok", true)), "Castle -> Imperial needs prerequisites")
	assert_eq(check.get("reason"), &"missing_building")
	# Feudal -> Castle likewise requires Barracks + Blacksmith.
	var feudal_check: Dictionary = feudal.can_advance_age(PLAYER)
	assert_false(bool(feudal_check.get("ok", true)))
	assert_eq(feudal_check.get("reason"), &"missing_building")


func test_invalid_or_non_string_starting_age_falls_back_to_outpost() -> void:
	for raw: Variant in ["age.bogus", "", 42, null, &"age.unknown"]:
		var world: SkirmishWorld = await _create_world({"starting_age_id": raw})
		assert_eq(world.get_current_age(PLAYER), &"age.outpost", "invalid value %s falls back to Outpost" % var_to_str(raw))
		assert_eq(String(world.get_match_options().get("starting_age_id", "")), "age.outpost")
		assert_eq(world.get_age_service().get_starting_age(), &"age.outpost")


func test_stringname_input_and_set_match_options_after_configure() -> void:
	var world: SkirmishWorld = await _create_world({"starting_age_id": &"age.castle"})
	assert_eq(world.get_current_age(PLAYER), &"age.castle", "StringName starting age accepted")
	var world2: SkirmishWorld = await _create_world({}, null, false)
	assert_eq(world2.get_current_age(PLAYER), &"age.outpost", "not started yet")
	world2.set_match_options({"starting_age_id": "age.feudal"})
	assert_eq(String(world2.get_match_options().get("starting_age_id", "")), "age.feudal")
	world2.start_match()
	assert_eq(world2.get_current_age(PLAYER), &"age.feudal", "options set after configure apply at start")
	world2.set_match_options({"starting_age_id": &"age.imperial"})
	assert_eq(String(world2.get_match_options().get("starting_age_id", "")), "age.imperial")
	assert_eq(world2.get_age_service().get_starting_age(), &"age.imperial")


func test_roster_rebuild_reapplies_starting_age_to_all_players_including_ai() -> void:
	var roster: MatchRoster = MatchRoster.create_default(2, &"duel", 101, &"ffa")
	var world: SkirmishWorld = await _create_world({"starting_age_id": "age.castle"}, roster, false)
	assert_true(world.is_ai_player(ENEMY), "slot 2 is AI-controlled")
	world.set_roster(MatchRoster.create_default(2, &"duel", 202, &"ffa"))
	world.set_ai_enabled(false)
	world.start_match()
	for player_id: int in [PLAYER, ENEMY]:
		assert_eq(world.get_current_age(player_id), &"age.castle",
			"player %d (AI included) starts at the configured age after roster rebuild" % player_id)
	assert_eq(String(world.get_match_options().get("starting_age_id", "")), "age.castle")
