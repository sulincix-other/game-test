extends "res://tests/framework/test_case.gd"
## Unit checks for MatchSetupState: configure/resolve/consume/reset flow,
## deterministic seeded random rolls, invalid fallbacks and standalone defaults,
## plus map size / seed / match-rule snapshot and the pure resolve_match_plan.

const MISSING_SETTINGS_PATH: String = "user://__missing_match_setup_state.cfg"


func before_each() -> void:
	MatchSetupState.reset()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func after_each() -> void:
	MatchSetupState.reset()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func test_standalone_defaults_without_setup() -> void:
	assert_false(MatchSetupState.has_pending)
	assert_false(MatchSetupState.has_resolution())
	assert_eq(MatchSetupState.player_nation_id, &"")
	assert_eq(MatchSetupState.enemy_nation_id, &"")
	assert_eq(MatchSetupState.get_player_nation_id(), &"nation.aurelith", "standalone defaults to Aurelith")
	assert_eq(MatchSetupState.get_enemy_nation_id(), &"nation.ironvale", "standalone defaults to Ironvale")
	assert_eq(MatchSetupState.get_player_nation_id(&"nation.thornwood"), &"nation.thornwood", "custom fallback respected")
	assert_eq(MatchSetupState.get_enemy_nation_id(&"nation.dunescar"), &"nation.dunescar", "custom fallback respected")
	var consumed: Dictionary = MatchSetupState.consume()
	assert_false(bool(consumed["had_setup"]), "no pending setup was consumed")
	assert_eq(consumed["player_nation_id"], &"nation.aurelith")
	assert_eq(consumed["enemy_nation_id"], &"nation.ironvale")
	assert_false(bool(consumed["player_rolled"]))
	assert_false(bool(consumed["enemy_rolled"]))
	assert_eq(int(consumed["seed"]), 0)
	assert_false(MatchSetupState.has_pending)


func test_configure_preserves_choices_and_clears_resolution() -> void:
	MatchSetupState.configure(&"nation.thornwood", &"nation.dunescar", 123)
	assert_eq(MatchSetupState.player_choice, &"nation.thornwood")
	assert_eq(MatchSetupState.enemy_choice, &"nation.dunescar")
	assert_eq(MatchSetupState.random_seed, 123)
	assert_true(MatchSetupState.has_pending)
	assert_false(MatchSetupState.has_resolution())
	assert_eq(MatchSetupState.player_nation_id, &"")
	assert_eq(MatchSetupState.enemy_nation_id, &"")
	assert_eq(MatchSetupState.get_player_nation_id(), &"nation.aurelith", "unresolved getter falls back")
	var result: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(result["player_nation_id"], &"nation.thornwood")
	assert_eq(result["enemy_nation_id"], &"nation.dunescar")
	assert_false(bool(result["player_rolled"]), "explicit picks are never marked rolled")
	assert_false(bool(result["enemy_rolled"]))
	assert_eq(MatchSetupState.player_nation_id, &"nation.thornwood", "resolved ids are stored")
	assert_eq(MatchSetupState.enemy_nation_id, &"nation.dunescar")
	assert_eq(MatchSetupState.player_choice, &"nation.thornwood", "raw choices are preserved across resolve")
	assert_eq(MatchSetupState.enemy_choice, &"nation.dunescar")
	assert_true(MatchSetupState.has_resolution())
	assert_true(MatchSetupState.has_pending)
	assert_eq(MatchSetupState.get_player_nation_id(), &"nation.thornwood")
	assert_eq(MatchSetupState.get_enemy_nation_id(), &"nation.dunescar")
	# Re-configuring clears the previous resolved ids.
	MatchSetupState.configure(&"nation.ironvale", &"random", 9)
	assert_eq(MatchSetupState.player_nation_id, &"")
	assert_eq(MatchSetupState.enemy_nation_id, &"")
	assert_false(MatchSetupState.player_rolled)
	assert_false(MatchSetupState.enemy_rolled)
	assert_true(MatchSetupState.has_pending)


func test_random_resolution_deterministic_with_seed() -> void:
	MatchSetupState.configure(&"random", &"random", 4242)
	var first: Dictionary = MatchSetupState.resolve_and_store()
	assert_true(bool(first["player_rolled"]), "random player choice is rolled")
	assert_true(bool(first["enemy_rolled"]), "random enemy choice is rolled")
	assert_true(NationRegistry.get_nation_ids().has(first["player_nation_id"] as StringName))
	assert_true(NationRegistry.get_nation_ids().has(first["enemy_nation_id"] as StringName))
	assert_eq(int(first["seed"]), 4242, "configured seed is used")
	MatchSetupState.configure(&"random", &"random", 4242)
	var second: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(second["player_nation_id"], first["player_nation_id"], "same seed resolves the same player nation")
	assert_eq(second["enemy_nation_id"], first["enemy_nation_id"], "same seed resolves the same enemy nation")
	# Explicit rng_seed argument overrides the configured seed.
	MatchSetupState.configure(&"random", &"random")
	var seeded_a: Dictionary = MatchSetupState.resolve_and_store(99)
	var seeded_b: Dictionary = MatchSetupState.resolve_and_store(99)
	assert_eq(seeded_a["player_nation_id"], seeded_b["player_nation_id"])
	assert_eq(seeded_a["enemy_nation_id"], seeded_b["enemy_nation_id"])
	assert_eq(int(seeded_a["seed"]), 99)
	assert_eq(MatchSetupState.random_seed, 99, "resolved seed is stored")
	# One explicit + one random pick: only the random slot is rolled.
	MatchSetupState.configure(&"nation.aurelith", &"random", 77)
	var mixed: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(mixed["player_nation_id"], &"nation.aurelith")
	assert_false(bool(mixed["player_rolled"]), "explicit pick is not rolled")
	assert_true(bool(mixed["enemy_rolled"]), "random slot is rolled")
	assert_true(NationRegistry.get_nation_ids().has(mixed["enemy_nation_id"] as StringName))
	# Distribution sanity: many seeds hit every nation at least once.
	var hits: Dictionary = {}
	for seed_value: int in range(1, 81):
		MatchSetupState.configure(&"random", &"random", seed_value)
		var result: Dictionary = MatchSetupState.resolve_and_store()
		hits[result["player_nation_id"]] = true
	assert_eq(hits.size(), 4, "seeded random resolution covers all four nations")


func test_fresh_seed_when_configured_seed_is_zero() -> void:
	MatchSetupState.configure(&"random", &"random")
	var result: Dictionary = MatchSetupState.resolve_and_store()
	var used_seed: int = int(result["seed"])
	assert_greater(float(used_seed), 0.0, "fresh random seed is drawn when none configured")
	assert_true(NationRegistry.get_nation_ids().has(result["player_nation_id"] as StringName))
	assert_true(NationRegistry.get_nation_ids().has(result["enemy_nation_id"] as StringName))
	assert_eq(MatchSetupState.random_seed, used_seed)
	assert_true(bool(result["player_rolled"]))
	assert_true(bool(result["enemy_rolled"]))
	# The same stored seed reproduces the same roll.
	MatchSetupState.configure(&"random", &"random", used_seed)
	var replay: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(replay["player_nation_id"], result["player_nation_id"])
	assert_eq(replay["enemy_nation_id"], result["enemy_nation_id"])


func test_invalid_choices_fall_back_to_defaults() -> void:
	MatchSetupState.configure(&"nation.atlantis", &"not_a_nation", 55)
	var result: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(result["player_nation_id"], &"nation.aurelith", "invalid player choice falls back to Aurelith")
	assert_eq(result["enemy_nation_id"], &"nation.ironvale", "invalid enemy choice falls back to Ironvale")
	assert_false(bool(result["player_rolled"]), "invalid choices are not random rolls")
	assert_false(bool(result["enemy_rolled"]))
	# Empty choices behave like Random.
	MatchSetupState.configure(&"", &"", 33)
	var empty_result: Dictionary = MatchSetupState.resolve_and_store()
	assert_true(bool(empty_result["player_rolled"]), "empty choice means random")
	assert_true(bool(empty_result["enemy_rolled"]))
	assert_true(NationRegistry.get_nation_ids().has(empty_result["player_nation_id"] as StringName))
	assert_true(NationRegistry.get_nation_ids().has(empty_result["enemy_nation_id"] as StringName))


func test_consume_clears_pending_but_keeps_resolved() -> void:
	MatchSetupState.configure(&"nation.dunescar", &"nation.ironvale", 11)
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["player_nation_id"], &"nation.dunescar", "consume resolves a pending explicit setup")
	assert_eq(consumed["enemy_nation_id"], &"nation.ironvale")
	assert_false(bool(consumed["player_rolled"]))
	assert_true(bool(consumed["had_setup"]))
	assert_false(MatchSetupState.has_pending, "pending flag cleared by consume")
	assert_eq(MatchSetupState.player_choice, &"", "raw choices cleared by consume")
	assert_eq(MatchSetupState.enemy_choice, &"")
	assert_eq(MatchSetupState.player_nation_id, &"nation.dunescar", "resolved ids survive consume")
	assert_eq(MatchSetupState.enemy_nation_id, &"nation.ironvale")
	var again: Dictionary = MatchSetupState.consume()
	assert_eq(again["player_nation_id"], &"nation.dunescar")
	assert_eq(again["enemy_nation_id"], &"nation.ironvale")
	assert_true(bool(again["had_setup"]), "resolved ids remain readable on later reads")
	# Pending random choices are resolved exactly once and never rerolled.
	MatchSetupState.configure(&"random", &"nation.aurelith", 2024)
	var first: Dictionary = MatchSetupState.consume()
	var second: Dictionary = MatchSetupState.consume()
	assert_true(bool(first["player_rolled"]), "pending random roll resolved by consume")
	assert_false(bool(first["enemy_rolled"]))
	assert_true(bool(second["player_rolled"]), "rolled flag persists for the match scene")
	assert_eq(second["player_nation_id"], first["player_nation_id"], "consume never rerolls")
	assert_eq(second["enemy_nation_id"], first["enemy_nation_id"])
	assert_eq(second["enemy_nation_id"], &"nation.aurelith")
	assert_eq(int(first["seed"]), 2024)
	assert_eq(int(second["seed"]), 2024)
	# consume directly after resolve_and_store keeps those resolved ids.
	MatchSetupState.configure(&"nation.thornwood", &"random", 808)
	var resolved: Dictionary = MatchSetupState.resolve_and_store()
	var consumed_resolved: Dictionary = MatchSetupState.consume()
	assert_eq(consumed_resolved["player_nation_id"], resolved["player_nation_id"])
	assert_eq(consumed_resolved["enemy_nation_id"], resolved["enemy_nation_id"])
	assert_true(bool(consumed_resolved["had_setup"]))


func test_reset_restores_standalone_state() -> void:
	MatchSetupState.configure(&"random", &"random", 777)
	MatchSetupState.resolve_and_store()
	MatchSetupState.consume()
	MatchSetupState.reset()
	assert_eq(MatchSetupState.player_choice, &"")
	assert_eq(MatchSetupState.enemy_choice, &"")
	assert_eq(MatchSetupState.player_nation_id, &"")
	assert_eq(MatchSetupState.enemy_nation_id, &"")
	assert_eq(MatchSetupState.random_seed, 0)
	assert_false(MatchSetupState.has_pending)
	assert_false(MatchSetupState.has_resolution())
	assert_false(MatchSetupState.player_rolled)
	assert_false(MatchSetupState.enemy_rolled)
	assert_eq(MatchSetupState.get_player_nation_id(), &"nation.aurelith")
	assert_eq(MatchSetupState.get_enemy_nation_id(), &"nation.ironvale")
	var consumed: Dictionary = MatchSetupState.consume()
	assert_false(bool(consumed["had_setup"]), "reset clears pending setup and resolution")
	assert_false(bool(consumed["player_rolled"]))
	assert_false(bool(consumed["enemy_rolled"]))


func test_map_size_seed_and_rule_snapshot_flow_through_configure_and_consume() -> void:
	assert_eq(MatchSetupState.get_map_size_id(), &"duel", "default map size is duel")
	assert_eq(MatchSetupState.get_map_seed(), 0, "default seed is Random (0)")
	assert_eq(MatchSetupState.get_match_options_snapshot(), {
		"auto_attack_enabled": true, "fog_of_war_enabled": true, "fog_start_explored": false,
		"starting_age_id": "age.outpost",
	} as Dictionary, "no snapshot falls back to current GameSettings match options")
	MatchSetupState.configure(
		&"nation.aurelith", &"random", 4242, &"eight",
		{"fog_of_war_enabled": false, "fog_start_explored": true, "auto_attack_enabled": false}
	)
	assert_eq(MatchSetupState.get_map_size_id(), &"eight")
	assert_eq(MatchSetupState.get_map_seed(), 4242)
	var resolved: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(int(resolved["seed"]), 4242)
	assert_eq(resolved["map_size_id"], &"eight")
	assert_eq(resolved["options"], {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
		"starting_age_id": "age.outpost",
	} as Dictionary)
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["map_size_id"], &"eight", "consume carries map size")
	assert_eq(int(consumed["seed"]), 4242, "consume carries the concrete seed")
	assert_eq(consumed["options"], {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
		"starting_age_id": "age.outpost",
	} as Dictionary)
	# Returned options are a defensive copy; mutating them cannot alter state.
	(consumed["options"] as Dictionary)["fog_of_war_enabled"] = true
	assert_eq(bool(MatchSetupState.consume()["options"]["fog_of_war_enabled"]), false, "snapshot is isolated")
	# Random seed (0) is rolled once at resolve and stays stable for restart.
	MatchSetupState.configure(&"nation.thornwood", &"nation.dunescar", 0, &"four")
	var rolled: Dictionary = MatchSetupState.resolve_and_store()
	assert_greater(float(int(rolled["seed"])), 0.0, "random seed resolves to a positive seed")
	assert_less_equal(float(int(rolled["seed"])), float(MatchRoster.MAX_SEED), "seed within MAX_SEED")
	assert_eq(rolled["map_size_id"], &"four")
	assert_eq(int(MatchSetupState.consume()["seed"]), int(rolled["seed"]), "restart keeps resolved seed")


func test_rule_snapshot_freezes_at_start_against_later_settings_edits() -> void:
	GameSettings.set_value(&"fog_of_war_enabled", true)
	GameSettings.set_value(&"fog_start_explored", false)
	GameSettings.set_value(&"auto_attack_enabled", true)
	# Empty options argument snapshots the current GameSettings match rules.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	GameSettings.set_value(&"fog_of_war_enabled", false)
	GameSettings.set_value(&"fog_start_explored", true)
	GameSettings.set_value(&"auto_attack_enabled", false)
	var first: Dictionary = MatchSetupState.consume()
	assert_eq(first["options"], {
		"auto_attack_enabled": true, "fog_of_war_enabled": true, "fog_start_explored": false,
		"starting_age_id": "age.outpost",
	} as Dictionary, "running match keeps the snapshot taken at Start")
	var second: Dictionary = MatchSetupState.consume()
	assert_eq(second["options"], first["options"], "restart reuses the frozen snapshot")
	assert_eq(MatchSetupState.get_match_options_snapshot(), first["options"], "getter exposes frozen snapshot")
	# A new configure (next match start) snapshots the new GameSettings values.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	var next: Dictionary = MatchSetupState.consume()
	assert_eq(next["options"], {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
		"starting_age_id": "age.outpost",
	} as Dictionary, "next match snapshots the edited rules")
	# Standalone consume (no setup) freezes the rules on first read too.
	MatchSetupState.reset()
	GameSettings.set_value(&"fog_of_war_enabled", true)
	var standalone: Dictionary = MatchSetupState.consume()
	assert_eq(bool(standalone["options"]["fog_of_war_enabled"]), true)
	assert_eq(standalone["map_size_id"], &"duel", "standalone defaults to duel map size")
	GameSettings.set_value(&"fog_of_war_enabled", false)
	assert_eq(bool(MatchSetupState.consume()["options"]["fog_of_war_enabled"]), true, "standalone snapshot is frozen")


func test_map_size_and_seed_setters_validate_and_configure_sanitizes() -> void:
	assert_eq(MatchSetupState.get_map_size_id(), &"duel")
	assert_false(MatchSetupState.set_map_size(&"gigantic"), "unknown map size rejected")
	assert_eq(MatchSetupState.get_map_size_id(), &"duel", "rejected map size keeps previous")
	assert_true(MatchSetupState.set_map_size(&"huge"))
	assert_eq(MatchSetupState.get_map_size_id(), &"huge")
	assert_false(MatchSetupState.set_map_seed(-1), "negative seed rejected")
	assert_false(MatchSetupState.set_map_seed(MatchRoster.MAX_SEED + 1), "oversized seed rejected")
	assert_eq(MatchSetupState.get_map_seed(), 0, "rejected seeds keep previous value")
	assert_true(MatchSetupState.set_map_seed(777))
	assert_eq(MatchSetupState.get_map_seed(), 777)
	assert_true(MatchSetupState.set_map_seed(0), "0 selects Random")
	assert_eq(MatchSetupState.get_map_seed(), 0)
	# configure with empty map size keeps the stored size; invalid normalizes to duel.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", -9, &"")
	assert_eq(MatchSetupState.get_map_size_id(), &"huge", "empty map size keeps stored size")
	assert_eq(MatchSetupState.random_seed, 0, "negative seed sanitizes to Random")
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", MatchRoster.MAX_SEED + 500, &"bogus")
	assert_eq(MatchSetupState.get_map_size_id(), &"duel", "invalid map size normalizes to duel")
	assert_eq(MatchSetupState.random_seed, MatchRoster.MAX_SEED, "oversized seed clamps to MAX_SEED")
	assert_eq(MatchSetupState.sanitize_options({"fog_of_war_enabled": "yes", "auto_attack_enabled": 0}), {
		"auto_attack_enabled": true, "fog_of_war_enabled": true, "fog_start_explored": false,
		"starting_age_id": "age.outpost",
	} as Dictionary, "non-bool options fall back to defaults")


func test_resolve_match_plan_is_pure_valid_and_feeds_map_generator() -> void:
	MatchSetupState.set_map_size(&"six")
	MatchSetupState.set_map_seed(55)
	var plan: Dictionary = MatchSetupState.resolve_match_plan(
		&"four", 9876, {"fog_of_war_enabled": false, "auto_attack_enabled": "yes", "fog_start_explored": true, "extra": 1}
	)
	assert_eq(plan.size(), 4, "plan exposes exactly size_id, seed, options, map_type_id")
	assert_eq(plan["size_id"], &"four")
	assert_eq(int(plan["seed"]), 9876)
	assert_eq(plan["options"], {
		"auto_attack_enabled": true, "fog_of_war_enabled": false, "fog_start_explored": true,
		"starting_age_id": "age.outpost",
	} as Dictionary, "plan sanitizes options and drops extras")
	assert_eq(MatchSetupState.get_map_size_id(), &"six", "planner does not mutate stored map size")
	assert_eq(MatchSetupState.get_map_seed(), 55, "planner does not mutate stored seed")
	var invalid: Dictionary = MatchSetupState.resolve_match_plan(&"gigantic", -4, {})
	assert_eq(invalid["size_id"], &"duel", "invalid size normalizes to duel")
	assert_greater(float(int(invalid["seed"])), 0.0, "zero/negative seed draws a positive seed")
	assert_less_equal(float(int(invalid["seed"])), float(MatchRoster.MAX_SEED), "random seed within MAX_SEED")
	assert_eq(invalid["options"], {
		"auto_attack_enabled": true, "fog_of_war_enabled": true, "fog_start_explored": false,
		"starting_age_id": "age.outpost",
	} as Dictionary, "empty options use defaults")
	var clamped: Dictionary = MatchSetupState.resolve_match_plan(&"duel", MatchRoster.MAX_SEED + 10, {})
	assert_eq(int(clamped["seed"]), MatchRoster.MAX_SEED, "oversized seed clamps")
	# The resolved plan feeds MapGenerator.generate_for_match deterministically.
	var first_def: MapDefinition = MapGenerator.generate_for_match(int(plan["seed"]), plan["size_id"] as StringName, 2)
	var second_def: MapDefinition = MapGenerator.generate_for_match(int(plan["seed"]), plan["size_id"] as StringName, 2)
	assert_eq(first_def.terrain_seed, 9876, "terrain_seed carries the plan seed")
	assert_eq(first_def.map_size_id, &"four", "definition carries the plan size")
	assert_eq(first_def.spawn_points, second_def.spawn_points, "same plan seed yields the same spawns")
	assert_eq(first_def.ground_size, second_def.ground_size, "same plan seed yields the same bounds")


func test_map_type_defaults_validate_and_survive_configure_consume_restart() -> void:
	MatchSetupState.reset()
	var default_id: StringName = MapTypeCatalog.normalize(&"")
	assert_eq(MatchSetupState.get_map_type_id(), default_id, "default map type is registry default")
	assert_eq(MatchSetupState.get_map_type_label(), MapTypeCatalog.get_label(default_id), "label comes from registry")
	assert_true(not MatchSetupState.get_map_type_label().is_empty(), "default map type has a label")
	assert_false(MatchSetupState.set_map_type(&"no_such_map_type"), "unknown map type rejected")
	assert_eq(MatchSetupState.get_map_type_id(), default_id, "rejected map type keeps previous")
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	# Pick the last registry id so the test exercises a non-default type once
	# more archetypes land; with only the fallback id the default round-trips.
	var target_id: StringName = ids[ids.size() - 1]
	assert_true(MatchSetupState.set_map_type(target_id), "registry map type accepted")
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "setter stores valid map type")
	# configure(six args): seed + map size + map type all land on state.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 777, &"four", {}, default_id)
	assert_eq(MatchSetupState.get_map_type_id(), default_id, "configure stores sanitized map type")
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 0, &"", {}, &"")
	assert_eq(MatchSetupState.get_map_type_id(), default_id, "empty configure map type keeps stored")
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 0, &"", {}, &"bogus_type")
	assert_eq(MatchSetupState.get_map_type_id(), default_id, "unknown configure map type normalizes to default")
	assert_true(MatchSetupState.set_map_type(target_id))
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 31337, &"eight")
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "4-arg configure keeps stored map type")
	var stored: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(stored["map_type_id"], target_id, "resolve_and_store carries map type")
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["map_type_id"], target_id, "consume carries map type")
	assert_eq(MatchSetupState.consume()["map_type_id"], target_id, "restart keeps resolved map type")
	MatchSetupState.reset()
	assert_eq(MatchSetupState.get_map_type_id(), default_id, "reset restores default map type")


func test_resolve_match_plan_includes_map_type_backward_compatibly() -> void:
	MatchSetupState.reset()
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	var target_id: StringName = ids[ids.size() - 1]
	var default_id: StringName = MapTypeCatalog.normalize(&"")
	var legacy: Dictionary = MatchSetupState.resolve_match_plan(&"four", 4242, {})
	assert_eq(legacy["map_type_id"], default_id, "3-arg planner defaults to registry default type")
	assert_eq(legacy["size_id"], &"four", "legacy keys unchanged")
	assert_eq(int(legacy["seed"]), 4242, "legacy seed unchanged")
	var planned: Dictionary = MatchSetupState.resolve_match_plan(&"six", 55, {}, target_id)
	assert_eq(planned["map_type_id"], target_id, "4-arg planner carries normalized map type")
	var unknown: Dictionary = MatchSetupState.resolve_match_plan(&"duel", 1, {}, &"bogus_type")
	assert_eq(unknown["map_type_id"], default_id, "unknown map type normalizes to default")
	assert_eq(MatchSetupState.get_map_type_id(), default_id, "planner does not mutate stored map type")


func test_plan_map_type_feeds_map_generator_deterministically() -> void:
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	var target_id: StringName = ids[ids.size() - 1]
	var plan: Dictionary = MatchSetupState.resolve_match_plan(&"four", 9876, {}, target_id)
	assert_eq(plan["map_type_id"], target_id, "plan carries the chosen archetype")
	var first_def: MapDefinition = MapGenerator.generate_for_match(
		int(plan["seed"]), plan["size_id"] as StringName, 2, null, plan["map_type_id"] as StringName
	)
	var second_def: MapDefinition = MapGenerator.generate_for_match(
		int(plan["seed"]), plan["size_id"] as StringName, 2, null, plan["map_type_id"] as StringName
	)
	assert_not_null(first_def, "generator returns a definition for the planned archetype")
	if first_def != null:
		assert_eq(first_def.map_type_id, target_id, "definition carries the planned map type")
		assert_eq(first_def.terrain_seed, 9876, "definition carries the planned seed")
		assert_eq(first_def.spawn_points, second_def.spawn_points, "same archetype+seed yields the same spawns")
		assert_eq(first_def.ground_size, second_def.ground_size, "same archetype+seed yields the same bounds")
	for entry_id: StringName in ids:
		var def: MapDefinition = MapGenerator.generate_for_match(2468, &"six", 2, null, entry_id)
		assert_not_null(def, "generator handles archetype %s" % String(entry_id))
		if def != null:
			assert_eq(def.map_type_id, entry_id, "definition reports archetype %s" % String(entry_id))


func test_starting_age_option_is_sanitized_snapshotted_and_carried() -> void:
	assert_eq(MatchSetupState.OPTION_KEYS.size(), 4, "three bool rules plus starting_age_id")
	assert_true(MatchSetupState.OPTION_KEYS.has(&"starting_age_id"))
	assert_eq(MatchSetupState.OPTION_DEFAULTS.get("starting_age_id"), "age.outpost")
	# sanitize_options: valid String/StringName normalized to a String id.
	assert_eq(MatchSetupState.sanitize_options({"starting_age_id": "age.castle"}).get("starting_age_id"), "age.castle")
	var from_name: Dictionary = MatchSetupState.sanitize_options({"starting_age_id": &"age.imperial"})
	assert_eq(from_name.get("starting_age_id"), "age.imperial", "StringName age accepted")
	assert_eq(typeof(from_name.get("starting_age_id")), TYPE_STRING)
	assert_eq(from_name.size(), 4, "clean option dict still has exactly four keys")
	# Invalid, unknown, wrong-type and missing values fall back to Outpost.
	for bad: Variant in ["age.bronze", "", &"", 3, null, true, ["age.feudal"]]:
		assert_eq(
			MatchSetupState.sanitize_options({"starting_age_id": bad}).get("starting_age_id"),
			"age.outpost", "invalid starting age %s falls back" % str(bad)
		)
	assert_eq(MatchSetupState.sanitize_options({}).get("starting_age_id"), "age.outpost")
	assert_eq(
		MatchSetupState.sanitize_options({"starting_age_id": "age.feudal", "extra_key": 1}).size(), 4,
		"extra keys are still dropped"
	)
	# configure() with explicit options carries the starting age through resolve/consume.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 4242, &"duel", {
		"fog_of_war_enabled": true, "starting_age_id": &"age.castle",
	})
	var resolved: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(resolved["options"].get("starting_age_id"), "age.castle", "resolve_and_store carries starting age")
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["options"].get("starting_age_id"), "age.castle", "consume carries starting age")
	assert_eq(MatchSetupState.consume()["options"].get("starting_age_id"), "age.castle", "restart keeps snapshot")
	# Empty options snapshot the current GameSettings starting age and freeze it.
	GameSettings.set_value(&"starting_age_id", &"age.feudal")
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 77)
	GameSettings.set_value(&"starting_age_id", &"age.imperial")
	assert_eq(MatchSetupState.consume()["options"].get("starting_age_id"), "age.feudal",
		"starting age is frozen at Start against later GameSettings edits")
	assert_eq(MatchSetupState.get_match_options_snapshot().get("starting_age_id"), "age.feudal")
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 78)
	assert_eq(MatchSetupState.consume()["options"].get("starting_age_id"), "age.imperial",
		"next match snapshots the edited starting age")
	# Standalone consume freezes the current GameSettings starting age too.
	MatchSetupState.reset()
	GameSettings.set_value(&"starting_age_id", &"age.castle")
	assert_eq(MatchSetupState.consume()["options"].get("starting_age_id"), "age.castle")
	GameSettings.set_value(&"starting_age_id", &"age.outpost")
	assert_eq(MatchSetupState.consume()["options"].get("starting_age_id"), "age.castle", "standalone snapshot frozen")
	# resolve_match_plan is pure and validates the starting age.
	var plan: Dictionary = MatchSetupState.resolve_match_plan(
		&"four", 55, {"starting_age_id": &"age.feudal", "extra": 1}
	)
	assert_eq(plan.size(), 4, "plan still exposes exactly four keys")
	assert_eq(plan["options"].get("starting_age_id"), "age.feudal", "planner carries valid starting age")
	assert_eq(plan["options"].size(), 4, "planner drops extras")
	var invalid_plan: Dictionary = MatchSetupState.resolve_match_plan(&"duel", 55, {"starting_age_id": "age.bronze"})
	assert_eq(invalid_plan["options"].get("starting_age_id"), "age.outpost", "planner normalizes unknown age")
	var default_plan: Dictionary = MatchSetupState.resolve_match_plan(&"duel", 55, {})
	assert_eq(default_plan["options"].get("starting_age_id"), "age.outpost", "planner defaults to Outpost")


func test_ai_profile_default_sanitize_configure_consume_and_reset() -> void:
	# Standalone default is the aggressive rusher profile.
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.aggressive_rusher")
	assert_eq(MatchSetupState.ai_profile_id, &"ai_profile.aggressive_rusher")
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["ai_profile_id"], &"ai_profile.aggressive_rusher", "standalone consume exposes default profile")
	# set_ai_profile_id validates ids and keeps the previous selection on reject.
	assert_true(MatchSetupState.set_ai_profile_id(&"ai_profile.turtle_defender"))
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.turtle_defender")
	assert_false(MatchSetupState.set_ai_profile_id(&"ai_profile.unknown"))
	assert_false(MatchSetupState.set_ai_profile_id(&""))
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.turtle_defender", "rejected ids keep selection")
	# configure() without an explicit profile preserves the stored selection.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 42)
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.turtle_defender")
	var resolved: Dictionary = MatchSetupState.resolve_and_store()
	assert_eq(resolved["ai_profile_id"], &"ai_profile.turtle_defender", "resolve_and_store carries profile")
	var after: Dictionary = MatchSetupState.consume()
	assert_eq(after["ai_profile_id"], &"ai_profile.turtle_defender", "consume carries frozen profile")
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.turtle_defender", "restart keeps profile")
	# Explicit profile argument sanitizes invalid/empty input.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 43, &"duel", {}, &"mainland", &"ai_profile.magic_arcane")
	assert_eq(MatchSetupState.consume()["ai_profile_id"], &"ai_profile.magic_arcane")
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 44, &"duel", {}, &"mainland", &"not.a.profile")
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.aggressive_rusher", "invalid explicit profile normalizes to default")
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 45, &"duel", {}, &"mainland", &"ai_profile.naval_dominator")
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 46, &"duel", {}, &"mainland", &"")
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.naval_dominator", "empty explicit profile keeps selection")
	assert_eq(MatchSetupState.sanitize_ai_profile(&""), &"ai_profile.aggressive_rusher")
	assert_eq(MatchSetupState.sanitize_ai_profile(null), &"ai_profile.aggressive_rusher")
	assert_eq(MatchSetupState.sanitize_ai_profile("  ai_profile.economic_boomer  "), &"ai_profile.economic_boomer")
	assert_eq(MatchSetupState.sanitize_ai_profile(123), &"ai_profile.aggressive_rusher")
	MatchSetupState.reset()
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.aggressive_rusher", "reset restores default profile")
