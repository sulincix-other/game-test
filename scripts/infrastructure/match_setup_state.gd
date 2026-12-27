class_name MatchSetupState
extends RefCounted
## Static, like [EventBus]: carries the nation choices made in the nation select
## screen into the skirmish match scene and resolves "Random" picks once.
##
## Flow: nation select -> [method configure] -> [method resolve_and_store] at
## Start -> skirmish scene reads [method consume] / [method get_player_nation_id]
## and [method get_enemy_nation_id]. A standalone skirmish (no pending setup)
## deterministically defaults to Aurelith Compact vs Ironvale Clans so existing
## tests and direct `--skirmish` launches stay reproducible.
##
## Nation outcomes are decided here (match setup) only, never by gameplay
## clients during a match; the simulation itself stays server-authoritative.

## Raw choices from the selection screen (&"" or &"random" means random roll).
static var player_choice: StringName = &""
static var enemy_choice: StringName = &""
## Resolved nation ids (valid NationRegistry ids or &"" before resolution).
static var player_nation_id: StringName = &""
static var enemy_nation_id: StringName = &""
## Seed used for the pending roll (0 = draw a fresh random seed on resolve).
static var random_seed: int = 0
## True while choices are configured and not yet consumed by a match scene.
static var has_pending: bool = false
## True when the last resolution rolled the corresponding random choice.
static var player_rolled: bool = false
static var enemy_rolled: bool = false


## Stores raw choices for the next match. Clears previous resolved ids.
static func configure(p_player_choice: StringName, p_enemy_choice: StringName, p_seed: int = 0) -> void:
	player_choice = p_player_choice
	enemy_choice = p_enemy_choice
	random_seed = p_seed
	player_nation_id = &""
	enemy_nation_id = &""
	player_rolled = false
	enemy_rolled = false
	has_pending = true


## Resolves both choices and stores the ids. Random choices are rolled with a
## deterministic RNG when [param rng_seed] > 0 (else [member random_seed] when
## > 0, else a fresh random seed). Returns
## {player_nation_id, enemy_nation_id, player_rolled, enemy_rolled, seed}.
static func resolve_and_store(rng_seed: int = 0) -> Dictionary:
	var effective_seed: int = rng_seed if rng_seed > 0 else random_seed
	if effective_seed <= 0:
		var seeder := RandomNumberGenerator.new()
		seeder.randomize()
		effective_seed = int(seeder.seed) & 0x7fffffff
		if effective_seed <= 0:
			effective_seed = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = effective_seed
	player_rolled = NationRegistry.is_random_choice(player_choice)
	enemy_rolled = NationRegistry.is_random_choice(enemy_choice)
	player_nation_id = _resolve_choice(player_choice, NationRegistry.get_default_player_nation_id(), rng)
	enemy_nation_id = _resolve_choice(enemy_choice, NationRegistry.get_default_enemy_nation_id(), rng)
	random_seed = effective_seed
	has_pending = true
	return {
		"player_nation_id": player_nation_id,
		"enemy_nation_id": enemy_nation_id,
		"player_rolled": player_rolled,
		"enemy_rolled": enemy_rolled,
		"seed": effective_seed,
	}


## Resolved player nation, or [param fallback] when nothing valid is stored.
static func get_player_nation_id(fallback: StringName = &"nation.aurelith") -> StringName:
	if NationRegistry.get_nation_definition(player_nation_id) != null:
		return player_nation_id
	return fallback


## Resolved enemy nation, or [param fallback] when nothing valid is stored.
static func get_enemy_nation_id(fallback: StringName = &"nation.ironvale") -> StringName:
	if NationRegistry.get_nation_definition(enemy_nation_id) != null:
		return enemy_nation_id
	return fallback


## True when both resolved ids point at valid nation definitions.
static func has_resolution() -> bool:
	return (
		NationRegistry.get_nation_definition(player_nation_id) != null
		and NationRegistry.get_nation_definition(enemy_nation_id) != null
	)


## Reads the setup for a match scene. Pending choices are resolved when needed
## (using member random_seed, else a fresh seed) and the pending flag/choices are
## cleared afterwards; resolved ids stay readable through the getters so a
## restart keeps the same nations. Without any setup, standalone defaults are
## returned and nothing is rolled. Result keys: player_nation_id,
## enemy_nation_id, player_rolled, enemy_rolled, had_setup, seed.
static func consume() -> Dictionary:
	var had_setup: bool = has_pending or has_resolution()
	if has_pending and not has_resolution():
		resolve_and_store(random_seed)
	var result: Dictionary = {
		"player_nation_id": get_player_nation_id(),
		"enemy_nation_id": get_enemy_nation_id(),
		"player_rolled": player_rolled,
		"enemy_rolled": enemy_rolled,
		"had_setup": had_setup,
		"seed": random_seed,
	}
	if has_pending:
		has_pending = false
		player_choice = &""
		enemy_choice = &""
	return result


## Clears choices, resolved ids, rolled flags and seed back to standalone state.
static func reset() -> void:
	player_choice = &""
	enemy_choice = &""
	player_nation_id = &""
	enemy_nation_id = &""
	random_seed = 0
	has_pending = false
	player_rolled = false
	enemy_rolled = false


static func _resolve_choice(choice: StringName, fallback: StringName, rng: RandomNumberGenerator) -> StringName:
	var normalized: StringName = NationRegistry.normalize_choice(choice)
	if normalized == NationRegistry.RANDOM_CHOICE:
		return NationRegistry.get_random_nation_id(rng)
	if String(normalized).is_empty():
		return fallback
	return normalized
