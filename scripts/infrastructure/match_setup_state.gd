class_name MatchSetupState
extends RefCounted
## Static, like [EventBus]: carries the pre-match choices made in the nation
## select and Game Setup screens into the skirmish match scene and resolves
## "Random" picks once.
##
## Flow: nation select / Game Setup -> [method configure] ->
## [method resolve_and_store] at Start -> skirmish scene reads [method consume]
## / [method get_player_nation_id] / [method get_enemy_nation_id] and builds the
## map from the returned "map_size_id", "seed" and snapshotted "options"
## (see [method resolve_match_plan]). A standalone skirmish (no pending setup)
## deterministically defaults to Aurelith Compact vs Ironvale Clans, the duel
## map size and the current [GameSettings] match rules so existing tests and
## direct `--skirmish` launches stay reproducible.
##
## Nation outcomes and match options are decided here (match setup) only, never
## by gameplay clients during a match; the simulation itself stays
## server-authoritative. The match-rule snapshot is frozen at Start so later
## [GameSettings] edits cannot change a running match.

const DEFAULT_MAP_SIZE: StringName = &"duel"
## Validated defaults for the three setup-only match rules.
const OPTION_DEFAULTS: Dictionary = {
	"auto_attack_enabled": true,
	"fog_of_war_enabled": true,
	"fog_start_explored": false,
}
const OPTION_KEYS: Array[StringName] = [
	&"auto_attack_enabled", &"fog_of_war_enabled", &"fog_start_explored",
]

## Raw choices from the selection screen (&"" or &"random" means random roll).
static var player_choice: StringName = &""
static var enemy_choice: StringName = &""
## Resolved nation ids (valid NationRegistry ids or &"" before resolution).
static var player_nation_id: StringName = &""
static var enemy_nation_id: StringName = &""
## Match seed (0 = draw a fresh random seed on resolve; also the map seed).
static var random_seed: int = 0
## True while choices are configured and not yet consumed by a match scene.
static var has_pending: bool = false
## True when the last resolution rolled the corresponding random choice.
static var player_rolled: bool = false
static var enemy_rolled: bool = false
## Selected map size id (MapSizePreset id; normalized to duel when unknown).
static var map_size_id: StringName = DEFAULT_MAP_SIZE
## Frozen match-rule snapshot taken at Start ({auto_attack_enabled,
## fog_of_war_enabled, fog_start_explored}); empty before any setup/consume.
static var match_options_snapshot: Dictionary = {}


## Stores raw choices for the next match. Clears previous resolved ids and
## snapshots the match rules ([param p_options], or the current
## [GameSettings.get_match_options] when empty) so a running match is immune to
## later settings edits. When [param p_map_size] is empty the stored map size
## is kept; [param p_seed] 0 means "roll a fresh seed on resolve".
static func configure(
	p_player_choice: StringName,
	p_enemy_choice: StringName,
	p_seed: int = 0,
	p_map_size: StringName = &"",
	p_options: Dictionary = {}
) -> void:
	player_choice = p_player_choice
	enemy_choice = p_enemy_choice
	random_seed = sanitize_seed(p_seed)
	if not String(p_map_size).is_empty():
		map_size_id = MapSizePreset.normalize(p_map_size)
	match_options_snapshot = sanitize_options(
		p_options if not p_options.is_empty() else GameSettings.get_match_options()
	)
	player_nation_id = &""
	enemy_nation_id = &""
	player_rolled = false
	enemy_rolled = false
	has_pending = true


## Returns 0 for "Random" (<= 0) or [param p_seed] clamped to 1..MAX_SEED.
static func sanitize_seed(p_seed: int) -> int:
	if p_seed <= 0:
		return 0
	return mini(p_seed, MatchRoster.MAX_SEED)


## Pure copy of the three match-rule booleans; missing or non-bool entries fall
## back to [constant OPTION_DEFAULTS]. Extra keys are dropped.
static func sanitize_options(p_options: Dictionary) -> Dictionary:
	var clean: Dictionary = {}
	for key: StringName in OPTION_KEYS:
		var text_key: String = String(key)
		var raw: Variant = null
		if p_options.has(text_key):
			raw = p_options[text_key]
		elif p_options.has(key):
			raw = p_options[key]
		if typeof(raw) == TYPE_BOOL:
			clean[text_key] = raw
		else:
			clean[text_key] = bool(OPTION_DEFAULTS.get(text_key, false))
	return clean


## Pure planner: turns raw map size, seed and match options into a concrete
## match plan without touching [MatchSetupState] or [GameSettings].
## Seed 0 (Random) draws a fresh positive seed. Result keys: size_id (valid
## MapSizePreset id), seed (int 1..MAX_SEED), options (validated bool dict).
static func resolve_match_plan(
	p_size_id: StringName = &"", p_seed: int = 0, p_options: Dictionary = {}
) -> Dictionary:
	var size_id: StringName = MapSizePreset.normalize(p_size_id)
	var resolved_seed: int = sanitize_seed(p_seed)
	if resolved_seed <= 0:
		resolved_seed = resolve_random_seed()
	return {
		"size_id": size_id,
		"seed": resolved_seed,
		"options": sanitize_options(p_options),
	}


## Positive seed in 1..MAX_SEED for menus / "Random" seed starts.
static func resolve_random_seed() -> int:
	var drawn: int = MapGenerator.random_seed() & 0x7fffffff
	if drawn <= 0:
		drawn = 1
	return drawn


## Stored map size id (always a valid MapSizePreset id; duel by default).
static func get_map_size_id() -> StringName:
	return MapSizePreset.normalize(map_size_id)


## Stores a valid map size id for the next match. Unknown ids return false.
static func set_map_size(size_id: StringName) -> bool:
	if not MapSizePreset.is_valid_size_id(size_id):
		return false
	map_size_id = size_id
	return true


## Stored match seed (0 = Random / rolled at Start).
static func get_map_seed() -> int:
	return sanitize_seed(random_seed)


## Stores the match seed: 0 = Random, 1..MAX_SEED = fixed. Out-of-range fails.
static func set_map_seed(p_seed: int) -> bool:
	if p_seed < 0 or p_seed > MatchRoster.MAX_SEED:
		return false
	random_seed = p_seed
	return true


## Defensive copy of the frozen match-rule snapshot (falls back to the current
## [GameSettings] match options without freezing them when no snapshot exists).
static func get_match_options_snapshot() -> Dictionary:
	if match_options_snapshot.is_empty():
		return sanitize_options(GameSettings.get_match_options())
	return sanitize_options(match_options_snapshot)


## Resolves both choices and stores the ids. Random choices are rolled with a
## deterministic RNG when [param rng_seed] > 0 (else [member random_seed] when
## > 0, else a fresh random seed). Returns
## {player_nation_id, enemy_nation_id, player_rolled, enemy_rolled, seed}.
static func resolve_and_store(rng_seed: int = 0) -> Dictionary:
	var effective_seed: int = sanitize_seed(rng_seed)
	if effective_seed <= 0:
		effective_seed = sanitize_seed(random_seed)
	if effective_seed <= 0:
		effective_seed = resolve_random_seed()
	if match_options_snapshot.is_empty():
		match_options_snapshot = sanitize_options(GameSettings.get_match_options())
	map_size_id = MapSizePreset.normalize(map_size_id)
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
		"map_size_id": map_size_id,
		"options": match_options_snapshot.duplicate(true),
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
## returned and nothing is rolled. The match-rule snapshot is frozen on first
## use (standalone runs) and stays readable on restart even if GameSettings
## changes mid-match. Result keys: player_nation_id, enemy_nation_id,
## player_rolled, enemy_rolled, had_setup, seed, map_size_id, options.
static func consume() -> Dictionary:
	var had_setup: bool = has_pending or has_resolution()
	if has_pending and not has_resolution():
		resolve_and_store(random_seed)
	if match_options_snapshot.is_empty():
		match_options_snapshot = sanitize_options(GameSettings.get_match_options())
	map_size_id = MapSizePreset.normalize(map_size_id)
	var result: Dictionary = {
		"player_nation_id": get_player_nation_id(),
		"enemy_nation_id": get_enemy_nation_id(),
		"player_rolled": player_rolled,
		"enemy_rolled": enemy_rolled,
		"had_setup": had_setup,
		"seed": random_seed,
		"map_size_id": map_size_id,
		"options": match_options_snapshot.duplicate(true),
	}
	if has_pending:
		has_pending = false
		player_choice = &""
		enemy_choice = &""
	return result


## Clears choices, resolved ids, rolled flags, seed, map size and the match-rule
## snapshot back to standalone state.
static func reset() -> void:
	player_choice = &""
	enemy_choice = &""
	player_nation_id = &""
	enemy_nation_id = &""
	random_seed = 0
	has_pending = false
	player_rolled = false
	enemy_rolled = false
	map_size_id = DEFAULT_MAP_SIZE
	match_options_snapshot = {}


static func _resolve_choice(choice: StringName, fallback: StringName, rng: RandomNumberGenerator) -> StringName:
	var normalized: StringName = NationRegistry.normalize_choice(choice)
	if normalized == NationRegistry.RANDOM_CHOICE:
		return NationRegistry.get_random_nation_id(rng)
	if String(normalized).is_empty():
		return fallback
	return normalized
