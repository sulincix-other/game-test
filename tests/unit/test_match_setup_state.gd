extends "res://tests/framework/test_case.gd"
## Unit checks for MatchSetupState: configure/resolve/consume/reset flow,
## deterministic seeded random rolls, invalid fallbacks and standalone defaults.

func before_each() -> void:
	MatchSetupState.reset()


func after_each() -> void:
	MatchSetupState.reset()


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
