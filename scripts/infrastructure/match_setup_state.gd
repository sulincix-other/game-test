class_name MatchSetupState
extends RefCounted
## Static, like [EventBus]: carries the pre-match choices made in the nation
## select and Game Setup screens into the skirmish match scene and resolves
## "Random" picks once.
##
## Flow: nation select / Game Setup / map select -> [method configure] ->
## [method resolve_and_store] at Start -> skirmish scene reads [method consume]
## / [method get_player_nation_id] / [method get_enemy_nation_id] and builds the
## map from the returned "map_size_id", "map_type_id", "seed" and snapshotted
## "options" (see [method resolve_match_plan]). A standalone skirmish (no
## pending setup) deterministically defaults to Aurelith Compact vs Ironvale
## Clans, the duel map size, the default map archetype and the current
## [GameSettings] match rules so existing tests and direct `--skirmish` launches
## stay reproducible.
##
## Nation outcomes and match options are decided here (match setup) only, never
## by gameplay clients during a match; the simulation itself stays
## server-authoritative. The match-rule snapshot is frozen at Start so later
## [GameSettings] edits cannot change a running match. The player's pre-match
## hero choice is stored here too: &"" = follow the player's nation hero,
## otherwise an explicit [NationHeroCatalog]-validated hero id. Remote network
## rooms keep the nation-hero fallback because room options are host-defined
## and do not carry per-seat hero choices yet.

const DEFAULT_MAP_SIZE: StringName = &"duel"
## Map archetype id (MapArchetypeRegistry id; normalized to mainland by default).
const DEFAULT_MAP_TYPE: StringName = &"mainland"
## Validated defaults for the setup-only match rules: the three boolean rules
## plus the starting age id String (see docs/integration/starting_age.md) and
## the optional player hero id ("" = nation's own hero).
const OPTION_DEFAULTS: Dictionary = {
	"auto_attack_enabled": true,
	"fog_of_war_enabled": true,
	"fog_start_explored": false,
	"starting_age_id": "age.outpost",
	"starting_resources_multiplier": 1.0,
	"player_hero_id": "",
}
const OPTION_KEYS: Array[StringName] = [
	&"auto_attack_enabled", &"fog_of_war_enabled", &"fog_start_explored", &"starting_age_id",
	&"starting_resources_multiplier", &"player_hero_id",
]

## Raw choices from the selection screen (&"" or &"random" means random roll).
static var player_choice: StringName = &""
static var enemy_choice: StringName = &""
## Explicit pre-match player hero choice; &"" keeps the chosen nation's hero.
static var player_hero_id: StringName = &""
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
## Selected map archetype / generation type id (MapArchetypeRegistry id;
## normalized to the registry default when unknown). Lives beside map size so
## nation select, Game Setup and map select all mirror the same pending setup.
static var map_type_id: StringName = DEFAULT_MAP_TYPE
## Selected AI personality profile id (data/ai_profiles/*.tres; sanitized to
## the default aggressive rusher when empty/unknown). Snapshotted at configure
## and preserved across consume() so the match's AI slots use the chosen brain.
static var ai_profile_id: StringName = AiProfileCatalog.DEFAULT_PROFILE_ID
## Frozen match-rule snapshot taken at Start ({auto_attack_enabled,
## fog_of_war_enabled, fog_start_explored, starting_age_id}); empty before any
## setup/consume.
static var match_options_snapshot: Dictionary = {}


## Stores raw choices for the next match. Clears previous resolved ids and
## snapshots the match rules ([param p_options], or the current
## [GameSettings] match options when empty) so a running match is immune to
## later settings edits. When [param p_map_size] / [param p_map_type] are empty
## the stored values are kept; [param p_seed] 0 means "roll a fresh seed on
## resolve".
static func configure(
	p_player_choice: StringName,
	p_enemy_choice: StringName,
	p_seed: int = 0,
	p_map_size: StringName = &"",
	p_options: Dictionary = {},
	p_map_type: StringName = &"",
	p_ai_profile: StringName = &""
) -> void:
	player_choice = p_player_choice
	enemy_choice = p_enemy_choice
	random_seed = sanitize_seed(p_seed)
	if not String(p_map_size).is_empty():
		map_size_id = MapSizePreset.normalize(p_map_size)
	if not String(p_map_type).is_empty():
		map_type_id = MapTypeCatalog.normalize(p_map_type)
	if not String(p_ai_profile).is_empty():
		ai_profile_id = sanitize_ai_profile(p_ai_profile)
	else:
		ai_profile_id = sanitize_ai_profile(ai_profile_id)
	var options_source: Dictionary = (
		p_options.duplicate(true) if not p_options.is_empty() else GameSettings.get_match_options()
	)
	if options_source.has("player_hero_id") or options_source.has(&"player_hero_id"):
		var raw_hero: Variant = options_source.get(
			"player_hero_id", options_source.get(&"player_hero_id")
		)
		player_hero_id = sanitize_player_hero_id(raw_hero)
	else:
		player_hero_id = sanitize_player_hero_id(player_hero_id)
	options_source["player_hero_id"] = String(player_hero_id)
	match_options_snapshot = sanitize_options(options_source)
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


## Pure copy of the setup-only match options: the three rule booleans, the
## validated starting age id String and the numeric starting resources
## multiplier float. Missing, wrong-type, non-finite or unknown entries fall
## back to [constant OPTION_DEFAULTS] (starting age -> "age.outpost", starting
## resources -> 1.0). Extra keys are dropped.
static func sanitize_options(p_options: Dictionary) -> Dictionary:
	var clean: Dictionary = {}
	for key: StringName in OPTION_KEYS:
		var text_key: String = String(key)
		var raw: Variant = null
		if p_options.has(text_key):
			raw = p_options[text_key]
		elif p_options.has(key):
			raw = p_options[key]
		if key == GameSettings.STARTING_AGE_KEY:
			if GameSettings.is_valid_starting_age_id(raw):
				clean[text_key] = String(GameSettings.normalize_starting_age_id(raw))
			else:
				clean[text_key] = String(OPTION_DEFAULTS.get(text_key, "age.outpost"))
		elif key == GameSettings.STARTING_RESOURCES_KEY:
			if GameSettings.is_valid_starting_resources_multiplier(raw):
				clean[text_key] = GameSettings.normalize_starting_resources_multiplier(raw)
			else:
				clean[text_key] = float(OPTION_DEFAULTS.get(text_key, 1.0))
		elif key == &"player_hero_id":
			clean[text_key] = String(sanitize_player_hero_id(raw))
		elif typeof(raw) == TYPE_BOOL:
			clean[text_key] = raw
		else:
			clean[text_key] = bool(OPTION_DEFAULTS.get(text_key, false))
	return clean


## Pure planner: turns raw map size, seed, match options and map archetype into
## a concrete match plan without touching [MatchSetupState] or [GameSettings].
## Seed 0 (Random) draws a fresh positive seed. [param p_map_type_id] defaults
## to the registry default archetype so 3-argument callers stay compatible.
## Result keys: size_id (valid MapSizePreset id), seed (int 1..MAX_SEED),
## options (validated setup-only option dict), map_type_id (valid
## MapArchetypeRegistry id).
static func resolve_match_plan(
	p_size_id: StringName = &"",
	p_seed: int = 0,
	p_options: Dictionary = {},
	p_map_type_id: StringName = &""
) -> Dictionary:
	var size_id: StringName = MapSizePreset.normalize(p_size_id)
	var resolved_seed: int = sanitize_seed(p_seed)
	if resolved_seed <= 0:
		resolved_seed = resolve_random_seed()
	return {
		"size_id": size_id,
		"seed": resolved_seed,
		"options": sanitize_options(p_options),
		"map_type_id": sanitize_map_type(p_map_type_id),
	}


## Positive seed in 1..MAX_SEED for menus / "Random" seed starts.
static func resolve_random_seed() -> int:
	var drawn: int = MapGenerator.random_seed() & 0x7fffffff
	if drawn <= 0:
		drawn = 1
	return drawn


## Validated map archetype id for [param p_map_type] (unknown/empty ids fall
## back to the registry default).
static func sanitize_map_type(p_map_type: StringName) -> StringName:
	var normalized: StringName = MapTypeCatalog.normalize(p_map_type)
	if String(normalized).is_empty():
		return MapTypeCatalog.normalize(DEFAULT_MAP_TYPE)
	return normalized


## Stored map size id (always a valid MapSizePreset id; duel by default).
static func get_map_size_id() -> StringName:
	return MapSizePreset.normalize(map_size_id)


## Stored map archetype id (always a valid registry id; mainland by default).
static func get_map_type_id() -> StringName:
	return sanitize_map_type(map_type_id)


## Display label for the stored map archetype (registry label).
static func get_map_type_label() -> String:
	return MapTypeCatalog.get_label(get_map_type_id())


## Stores a valid map archetype id for the next match. Unknown ids return false
## and keep the previous selection.
static func set_map_type(p_map_type: StringName) -> bool:
	if not MapTypeCatalog.get_ids().has(p_map_type):
		return false
	map_type_id = p_map_type
	return true


## Stores a valid map size id for the next match. Unknown ids return false.
static func set_map_size(size_id: StringName) -> bool:
	if not MapSizePreset.is_valid_size_id(size_id):
		return false
	map_size_id = size_id
	return true


## Validated AI profile id for [param p_profile_id] (empty/unknown/non-string
## values fall back to the default aggressive rusher profile).
static func sanitize_ai_profile(p_profile_id: Variant) -> StringName:
	var candidate: StringName = &""
	if p_profile_id is StringName:
		candidate = p_profile_id as StringName
	elif p_profile_id is String:
		candidate = StringName((p_profile_id as String).strip_edges())
	if String(candidate).is_empty():
		return AiProfileCatalog.DEFAULT_PROFILE_ID
	return AiProfileCatalog.normalize(candidate)


## Stored AI profile id (always a valid authored profile id; default aggressive).
static func get_ai_profile_id() -> StringName:
	return sanitize_ai_profile(ai_profile_id)


## Stores a valid AI profile id for the next match. Unknown/empty ids return
## false and keep the previous selection.
static func set_ai_profile_id(p_profile_id: StringName) -> bool:
	if not AiProfileCatalog.is_valid_profile_id(p_profile_id):
		return false
	ai_profile_id = p_profile_id
	return true


## Valid hero id for [param p_hero_id] (String/StringName), or &"" (auto).
static func sanitize_player_hero_id(p_hero_id: Variant) -> StringName:
	return NationHeroCatalog.sanitize_hero_id(p_hero_id)


## True when [param p_hero_id] resolves to a valid authored hero definition.
static func is_valid_player_hero_id(p_hero_id: Variant) -> bool:
	return sanitize_player_hero_id(p_hero_id) != &""


## Stores an explicit player hero choice. &"" clears it back to "follow the
## player's nation hero". Unknown/malformed ids return false and keep the
## previous selection.
static func set_player_hero_id(hero_id: StringName) -> bool:
	if String(hero_id).strip_edges().is_empty():
		player_hero_id = &""
		return true
	var cleaned: StringName = sanitize_player_hero_id(hero_id)
	if cleaned == &"":
		return false
	player_hero_id = cleaned
	return true


## True when the player explicitly picked a hero (instead of nation default).
static func has_explicit_player_hero() -> bool:
	return sanitize_player_hero_id(player_hero_id) != &""


## Validated explicit hero choice, or &"" while following the nation hero.
static func get_explicit_player_hero_id() -> StringName:
	return sanitize_player_hero_id(player_hero_id)


## Effective player hero for [param nation_id]: explicit choice when set and
## valid, otherwise that nation's own hero, otherwise [param fallback].
static func resolve_player_hero_id(
	nation_id: StringName, fallback: StringName = &""
) -> StringName:
	var explicit: StringName = sanitize_player_hero_id(player_hero_id)
	if explicit != &"":
		return explicit
	var nation: NationDefinition = NationRegistry.get_nation_definition(nation_id)
	if nation != null:
		var nation_hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition(nation)
		if nation_hero != null:
			return nation_hero.hero_id
	if String(fallback).is_empty():
		var default_hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition_by_id(
			NationRegistry.get_default_player_nation_id()
		)
		return default_hero.hero_id if default_hero != null else &""
	return fallback


## Resolved player hero id for the current setup (explicit pick, else the
## resolved/fallback player nation's hero).
static func get_player_hero_id(fallback: StringName = &"") -> StringName:
	return resolve_player_hero_id(get_player_nation_id(), fallback)


static func _current_options_for_snapshot() -> Dictionary:
	var options: Dictionary = GameSettings.get_match_options()
	options["player_hero_id"] = String(sanitize_player_hero_id(player_hero_id))
	return options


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
		return sanitize_options(_current_options_for_snapshot())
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
		match_options_snapshot = sanitize_options(_current_options_for_snapshot())
	player_hero_id = sanitize_player_hero_id(player_hero_id)
	map_size_id = MapSizePreset.normalize(map_size_id)
	map_type_id = get_map_type_id()
	ai_profile_id = get_ai_profile_id()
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
		"player_hero_id": resolve_player_hero_id(player_nation_id),
		"player_hero_explicit": has_explicit_player_hero(),
		"seed": effective_seed,
		"map_size_id": map_size_id,
		"map_type_id": map_type_id,
		"ai_profile_id": ai_profile_id,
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
## player_rolled, enemy_rolled, player_hero_id, player_hero_explicit, had_setup,
## seed, map_size_id, map_type_id, ai_profile_id, options.
static func consume() -> Dictionary:
	var had_setup: bool = has_pending or has_resolution()
	if has_pending and not has_resolution():
		resolve_and_store(random_seed)
	if match_options_snapshot.is_empty():
		match_options_snapshot = sanitize_options(_current_options_for_snapshot())
	player_hero_id = sanitize_player_hero_id(player_hero_id)
	map_size_id = MapSizePreset.normalize(map_size_id)
	map_type_id = get_map_type_id()
	ai_profile_id = get_ai_profile_id()
	var result: Dictionary = {
		"player_nation_id": get_player_nation_id(),
		"enemy_nation_id": get_enemy_nation_id(),
		"player_rolled": player_rolled,
		"enemy_rolled": enemy_rolled,
		"player_hero_id": get_player_hero_id(),
		"player_hero_explicit": has_explicit_player_hero(),
		"had_setup": had_setup,
		"seed": random_seed,
		"map_size_id": map_size_id,
		"map_type_id": map_type_id,
		"ai_profile_id": ai_profile_id,
		"options": match_options_snapshot.duplicate(true),
	}
	if has_pending:
		has_pending = false
		player_choice = &""
		enemy_choice = &""
	return result


## Clears choices, resolved ids, rolled flags, seed, map size, map type and the
## match-rule snapshot back to standalone state.
static func reset() -> void:
	player_choice = &""
	enemy_choice = &""
	player_hero_id = &""
	player_nation_id = &""
	enemy_nation_id = &""
	random_seed = 0
	has_pending = false
	player_rolled = false
	enemy_rolled = false
	map_size_id = DEFAULT_MAP_SIZE
	map_type_id = DEFAULT_MAP_TYPE
	ai_profile_id = AiProfileCatalog.DEFAULT_PROFILE_ID
	match_options_snapshot = {}


static func _resolve_choice(choice: StringName, fallback: StringName, rng: RandomNumberGenerator) -> StringName:
	var normalized: StringName = NationRegistry.normalize_choice(choice)
	if normalized == NationRegistry.RANDOM_CHOICE:
		return NationRegistry.get_random_nation_id(rng)
	if String(normalized).is_empty():
		return fallback
	return normalized
