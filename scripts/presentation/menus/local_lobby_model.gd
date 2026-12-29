class_name LocalLobbyModel
extends RefCounted
## Pure state + validation model for the single-player local skirmish lobby.
##
## Owns a [MatchRoster] (2..map capacity active seats: seat 1 local human or
## every seat AI for Watch AI vs AI), team mode/assignments, per-slot nations,
## map size/type/seed, starting age/resources, rule toggles and the global AI
## profile. Produces presentation-ready views and the immutable match plan
## handed to [LocalSkirmishState] / [SkirmishMatch]. No scene-tree access.

const MIN_PLAYERS: int = MatchRoster.MIN_PLAYERS
const DEFAULT_MAP_SIZE: StringName = MapSizePreset.ID_DUEL
const DEFAULT_MAP_TYPE: StringName = MapArchetypeRegistry.DEFAULT_ID
const DEFAULT_TEAM_MODE: StringName = MatchRoster.TEAM_MODE_FFA
const TEAM_MODE_ORDER: Array[StringName] = MatchRoster.SELECTABLE_TEAM_MODES
const RULE_KEYS: Array[String] = LobbyRosterModel.RULE_TOGGLE_KEYS
const FOG_RULE_KEYS: Array[String] = ["fog_of_war_enabled", "fog_start_explored"]

var roster: MatchRoster = null
var player_count: int = MIN_PLAYERS
var map_size_id: StringName = DEFAULT_MAP_SIZE
var map_type_id: StringName = DEFAULT_MAP_TYPE
var seed: int = 0
var team_mode: StringName = DEFAULT_TEAM_MODE
var all_ai_mode: bool = false
var ai_profile_id: StringName = AiProfileCatalog.DEFAULT_PROFILE_ID
var options: Dictionary = {}

var _human_fog_enabled: bool = true
var _human_fog_start_explored: bool = false


func _init() -> void:
	roster = MatchRoster.create_default(MIN_PLAYERS, DEFAULT_MAP_SIZE, 0, DEFAULT_TEAM_MODE)
	options = _default_options()
	_human_fog_enabled = bool(options.get("fog_of_war_enabled", true))
	_human_fog_start_explored = bool(options.get("fog_start_explored", false))
	player_count = MIN_PLAYERS
	map_size_id = roster.size_id
	map_type_id = DEFAULT_MAP_TYPE
	seed = 0
	team_mode = roster.team_mode
	all_ai_mode = false
	ai_profile_id = AiProfileCatalog.DEFAULT_PROFILE_ID


static func _default_options() -> Dictionary:
	var base: Dictionary = MatchSetupState.sanitize_options(GameSettings.get_match_options())
	var territory: Dictionary = GameSettings.get_territory_match_options()
	base["territory_enabled"] = bool(territory.get("territory_enabled", true))
	base["score_target"] = int(territory.get("score_target", LobbyRosterModel.DEFAULT_SCORE_TARGET))
	base["match_time_limit_seconds"] = 0
	base["player_hero_id"] = ""
	return base


func get_capacity() -> int:
	return roster.get_capacity()


func is_spectator() -> bool:
	return all_ai_mode


func get_player_count() -> int:
	return player_count


func get_team_count() -> int:
	match team_mode:
		MatchRoster.TEAM_MODE_TWO:
			return 2
		MatchRoster.TEAM_MODE_THREE:
			return 3
		MatchRoster.TEAM_MODE_FOUR:
			return 4
	return maxi(player_count, 1)


func _snapshot_teams() -> Dictionary:
	var saved: Dictionary = {}
	for player_id: int in roster.get_active_player_ids():
		saved[player_id] = roster.get_team_id(player_id)
	return saved


func _normalize_teams(saved: Dictionary = {}) -> void:
	var active: Array[int] = roster.get_active_player_ids()
	if team_mode == MatchRoster.TEAM_MODE_FFA:
		for player_id: int in active:
			roster.set_slot_team(player_id, player_id)
		return
	var team_count: int = get_team_count()
	var counts: Dictionary = {}
	var assignments: Dictionary = {}
	for player_id: int in active:
		var wanted: int = int(saved.get(player_id, 0))
		if saved.has(player_id) and wanted >= 1 and wanted <= team_count:
			assignments[player_id] = wanted
			counts[wanted] = int(counts.get(wanted, 0)) + 1
	for player_id: int in active:
		if assignments.has(player_id):
			continue
		var best_team: int = 1
		var best_count: int = 2147483647
		for team_id: int in range(1, team_count + 1):
			var used: int = int(counts.get(team_id, 0))
			if used < best_count:
				best_count = used
				best_team = team_id
		assignments[player_id] = best_team
		counts[best_team] = best_count + 1
	for player_id: int in active:
		roster.set_slot_team(player_id, int(assignments[player_id]))


func _downgrade_team_mode_if_needed() -> void:
	var mode: StringName = team_mode
	while mode != MatchRoster.TEAM_MODE_FFA and not MatchRoster.is_team_mode_valid_for_count(mode, player_count):
		match mode:
			MatchRoster.TEAM_MODE_FOUR:
				mode = MatchRoster.TEAM_MODE_THREE if player_count >= 3 else MatchRoster.TEAM_MODE_TWO
			MatchRoster.TEAM_MODE_THREE:
				mode = MatchRoster.TEAM_MODE_TWO
			_:
				mode = MatchRoster.TEAM_MODE_FFA
	team_mode = mode


func _ensure_layout(preserve_teams: bool = true) -> void:
	var capacity: int = roster.get_capacity()
	player_count = clampi(player_count, MIN_PLAYERS, capacity)
	roster.all_ai_mode = all_ai_mode
	var saved: Dictionary = _snapshot_teams() if preserve_teams else {}
	for player_id: int in range(1, player_count + 1):
		var want_human: bool = player_id == 1 and not all_ai_mode
		var kind: StringName = roster.get_slot_kind(player_id)
		if want_human:
			if kind != MatchRoster.KIND_HUMAN:
				roster.set_player_kind(player_id, MatchRoster.KIND_HUMAN, 1, "")
		elif kind != MatchRoster.KIND_AI:
			roster.set_player_kind(player_id, MatchRoster.KIND_AI)
	for player_id: int in range(player_count + 1, capacity + 1):
		var kind: StringName = roster.get_slot_kind(player_id)
		if kind == MatchRoster.KIND_HUMAN or kind == MatchRoster.KIND_AI:
			roster.set_player_kind(player_id, MatchRoster.KIND_CLOSED)
	if roster.team_mode != team_mode:
		roster.apply_team_mode(team_mode)
	_normalize_teams(saved)


# --- Settings mutations --------------------------------------------------------

func set_map_size(size_id: StringName) -> bool:
	if not MapSizePreset.is_valid_size_id(size_id):
		return false
	if roster.size_id != size_id:
		roster.set_map_size(size_id)
	map_size_id = roster.size_id
	player_count = mini(player_count, get_capacity())
	_downgrade_team_mode_if_needed()
	_ensure_layout(true)
	return true


func set_player_count(count: int) -> bool:
	if count < MIN_PLAYERS or count > get_capacity():
		return false
	if count == player_count:
		return true
	player_count = count
	_downgrade_team_mode_if_needed()
	_ensure_layout(true)
	return true


func set_map_type(type_id: StringName) -> bool:
	if not MapTypeCatalog.get_ids().has(type_id):
		return false
	map_type_id = type_id
	return true


func set_seed(value: int) -> bool:
	if value < 0 or value > MatchRoster.MAX_SEED:
		return false
	seed = value
	return true


func set_team_mode(mode: StringName) -> bool:
	if not MatchRoster.SELECTABLE_TEAM_MODES.has(mode):
		return false
	if not MatchRoster.is_team_mode_valid_for_count(mode, player_count):
		return false
	team_mode = mode
	roster.apply_team_mode(mode)
	return true


func set_slot_team(slot: int, team_id: int) -> bool:
	if slot < 1 or slot > player_count or not roster.is_active(slot):
		return false
	if team_mode == MatchRoster.TEAM_MODE_FFA:
		return team_id == slot and roster.set_slot_team(slot, slot)
	if team_id < 1 or team_id > get_team_count():
		return false
	return roster.set_slot_team(slot, team_id)


func cycle_slot_team(slot: int) -> int:
	if slot < 1 or slot > player_count or not roster.is_active(slot):
		return 0
	if team_mode == MatchRoster.TEAM_MODE_FFA:
		return slot
	var max_team: int = get_team_count()
	var next_team: int = roster.get_team_id(slot) + 1
	if next_team > max_team:
		next_team = 1
	roster.set_slot_team(slot, next_team)
	return next_team


func set_slot_nation(slot: int, nation_id: StringName) -> bool:
	if slot < 1 or slot > player_count or not roster.is_active(slot):
		return false
	var choice: StringName = NationRegistry.normalize_choice(nation_id)
	if choice == &"":
		return false
	return roster.set_slot_nation(slot, choice)


func set_slot_kind(slot: int, kind: StringName) -> bool:
	if slot != 1:
		return false
	if kind == MatchRoster.KIND_HUMAN:
		return set_all_ai_mode(false)
	if kind == MatchRoster.KIND_AI:
		return set_all_ai_mode(true)
	return false


func set_all_ai_mode(enabled: bool) -> bool:
	if all_ai_mode == enabled:
		return true
	var saved: Dictionary = _snapshot_teams()
	if enabled:
		_human_fog_enabled = bool(options.get("fog_of_war_enabled", true))
		_human_fog_start_explored = bool(options.get("fog_start_explored", false))
	all_ai_mode = enabled
	if not roster.set_all_ai_mode(enabled):
		all_ai_mode = not enabled
		roster.all_ai_mode = all_ai_mode
		return false
	if enabled:
		options["fog_of_war_enabled"] = false
		options["fog_start_explored"] = false
	else:
		options["fog_of_war_enabled"] = _human_fog_enabled
		options["fog_start_explored"] = _human_fog_start_explored
	_normalize_teams(saved)
	return true


func set_starting_age(age_id: StringName) -> bool:
	if not GameSettings.is_valid_starting_age_id(age_id):
		return false
	options["starting_age_id"] = String(GameSettings.normalize_starting_age_id(age_id))
	return true


func set_starting_resources(multiplier: float) -> bool:
	if not GameSettings.is_valid_starting_resources_multiplier(multiplier):
		return false
	options["starting_resources_multiplier"] = GameSettings.normalize_starting_resources_multiplier(multiplier)
	return true


func set_rule(key: String, value: bool) -> bool:
	if not RULE_KEYS.has(key):
		return false
	if all_ai_mode and FOG_RULE_KEYS.has(key):
		return false
	options[key] = value
	return true


func toggle_rule(key: String) -> bool:
	if not RULE_KEYS.has(key):
		return false
	return set_rule(key, not bool(options.get(key, LobbyRosterModel.RULE_TOGGLE_DEFAULTS.get(key, false))))


func set_ai_profile(profile_id: StringName) -> bool:
	if not AiProfileCatalog.is_valid_profile_id(profile_id):
		return false
	ai_profile_id = AiProfileCatalog.normalize(profile_id)
	return true


## Hook for the pending per-player hero picker; empty keeps the nation hero.
func set_player_hero_id(hero_id: StringName) -> bool:
	if String(hero_id).strip_edges().is_empty():
		options["player_hero_id"] = ""
		return true
	var cleaned: StringName = MatchSetupState.sanitize_player_hero_id(hero_id)
	if cleaned == &"":
		return false
	options["player_hero_id"] = String(cleaned)
	return true


func get_option(key: String) -> Variant:
	return options.get(key, null)


# --- Validation + match plan ---------------------------------------------------

func validate_start() -> Dictionary:
	if player_count < MIN_PLAYERS or player_count > get_capacity():
		return {"ok": false, "reason": "Player count must be between %d and %d." % [MIN_PLAYERS, get_capacity()]}
	if not MatchRoster.is_team_mode_valid_for_count(team_mode, player_count):
		return {"ok": false, "reason": "%s needs more active players." % LobbyRosterModel.team_mode_label(String(team_mode))}
	roster.all_ai_mode = all_ai_mode
	for issue: String in roster.validate():
		return {"ok": false, "reason": issue}
	return {"ok": true, "reason": ""}


func can_start() -> bool:
	return bool(validate_start().get("ok", false))


## Deterministic Random-nation roll for every active slot (distinct when the
## nation pool allows it), using the resolved plan seed.
static func _resolve_plan_nations(plan_roster: MatchRoster, resolved_seed: int) -> void:
	var active: Array[int] = plan_roster.get_active_player_ids()
	var used: Dictionary = {}
	var all_nations: Array[StringName] = NationRegistry.get_nation_ids()
	for player_id: int in active:
		var nation: StringName = plan_roster.get_slot_nation(player_id)
		if nation != &"":
			used[nation] = true
	for player_id: int in active:
		if plan_roster.get_slot_nation(player_id) != &"":
			continue
		var pool: Array[StringName] = []
		for nation_id: StringName in all_nations:
			if not used.has(nation_id):
				pool.append(nation_id)
		if pool.is_empty():
			pool = all_nations.duplicate()
		if pool.is_empty():
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = ((resolved_seed + player_id * 7919) & 0x7fffffff) + 1
		var picked: StringName = pool[rng.randi_range(0, pool.size() - 1)]
		plan_roster.set_slot_nation(player_id, picked)
		used[picked] = true


## Builds the immutable plan consumed by [SkirmishMatch]: resolved seed, map
## plan, validated options (territory + hero hook), resolved roster/nations,
## AI profile and the all-AI spectator flag.
func build_match_plan() -> Dictionary:
	var resolved: Dictionary = MatchSetupState.resolve_match_plan(roster.size_id, seed, options, map_type_id)
	var resolved_seed: int = int(resolved["seed"])
	var resolved_options: Dictionary = (resolved["options"] as Dictionary).duplicate(true)
	var territory_defaults: Dictionary = GameSettings.get_territory_match_options()
	resolved_options["territory_enabled"] = bool(options.get("territory_enabled", territory_defaults.get("territory_enabled", true)))
	resolved_options["score_target"] = int(options.get("score_target", territory_defaults.get("score_target", LobbyRosterModel.DEFAULT_SCORE_TARGET)))
	resolved_options["match_time_limit_seconds"] = 0
	if all_ai_mode:
		resolved_options["fog_of_war_enabled"] = false
		resolved_options["fog_start_explored"] = false
	var plan_roster: MatchRoster = roster.duplicate_roster()
	plan_roster.set_seed(resolved_seed)
	plan_roster.all_ai_mode = all_ai_mode
	_resolve_plan_nations(plan_roster, resolved_seed)
	var nations: Dictionary = {}
	for player_id: int in plan_roster.get_active_player_ids():
		var nation_id: StringName = plan_roster.get_slot_nation(player_id)
		if nation_id != &"":
			nations[player_id] = String(nation_id)
	return {
		"source": "local_lobby",
		"size_id": String(plan_roster.size_id),
		"seed": resolved_seed,
		"map_type_id": String(resolved["map_type_id"]),
		"options": resolved_options,
		"ai_profile_id": String(ai_profile_id),
		"roster": plan_roster.to_dict(),
		"nations": nations,
		"spectator": all_ai_mode,
		"player_count": plan_roster.get_player_count(),
	}


# --- Presentation view ---------------------------------------------------------

func _slot_name(player_id: int, kind: StringName) -> String:
	if kind == MatchRoster.KIND_HUMAN:
		return "Player %d" % player_id
	if kind == MatchRoster.KIND_AI:
		return "AI %d" % player_id
	return ""


func _hint_text() -> String:
	if all_ai_mode:
		return "Spectating AI vs AI · camera + pause only."
	var mode_label: String = LobbyRosterModel.effective_team_mode_label(String(team_mode), player_count)
	if player_count <= 2:
		return "You vs AI 2 · %s" % mode_label
	return "You + %d AI · %s" % [player_count - 1, mode_label]


func build_view() -> Dictionary:
	var capacity: int = get_capacity()
	var display_mode: String = "ffa" if team_mode == MatchRoster.TEAM_MODE_FFA else "teams"
	var validation: Dictionary = validate_start()
	var can_start_now: bool = bool(validation.get("ok", false))
	var slots: Array[Dictionary] = []
	for index: int in range(MatchRoster.MAX_SLOTS):
		var player_id: int = index + 1
		var within: bool = player_id <= capacity
		var active: bool = within and player_id <= player_count
		var kind: StringName = roster.get_slot_kind(player_id) if active else MatchRoster.KIND_CLOSED
		var nation_choice: String = "random"
		if active and roster.get_slot_nation(player_id) != &"":
			nation_choice = String(roster.get_slot_nation(player_id))
		var nation: Dictionary = LobbyRosterModel.nation_display(nation_choice)
		var team_id: int = roster.get_team_id(player_id) if active else 0
		var is_human: bool = active and kind == MatchRoster.KIND_HUMAN
		var badge_text: String = ""
		if is_human:
			badge_text = "YOU"
		elif active:
			badge_text = "AI"
		slots.append({
			"slot": player_id,
			"within_capacity": within,
			"active": active,
			"kind": String(kind),
			"is_local": is_human,
			"is_ai": active and kind == MatchRoster.KIND_AI,
			"name": _slot_name(player_id, kind) if active else ("Closed seat" if within else "Locked"),
			"badge_text": badge_text,
			"nation_id": nation_choice,
			"nation_name": String(nation["name"]),
			"nation_glyph": String(nation["glyph"]),
			"nation_primary": nation["primary"],
			"nation_accent": nation["accent"],
			"nation_is_random": bool(nation["is_random"]),
			"team_id": team_id,
			"team_label": LobbyRosterModel.team_label(team_id, display_mode) if active else "",
			"team_short": LobbyRosterModel.team_short(team_id, display_mode) if active else "",
			"team_color": LobbyRosterModel.team_color(team_id) if active else LobbyRosterModel.team_color(1),
			"can_toggle_kind": active and player_id == 1,
			"can_pick_nation": active,
			"can_cycle_team": active and team_mode != MatchRoster.TEAM_MODE_FFA,
			"kind_button_text": ("Make AI" if is_human else "Make Human") if active and player_id == 1 else "",
		})
	var seed_text: String = str(seed)
	var map_type_label: String = MapTypeCatalog.get_label(map_type_id)
	var map_type_description: String = MapTypeCatalog.get_description(map_type_id)
	var rule_values: Dictionary = {}
	for key: String in RULE_KEYS:
		rule_values[key] = bool(options.get(key, LobbyRosterModel.RULE_TOGGLE_DEFAULTS.get(key, false)))
	return {
		"player_count": player_count,
		"capacity": capacity,
		"size_id": String(map_size_id),
		"size_label": MapSizePreset.get_label(map_size_id),
		"team_mode": String(team_mode),
		"team_mode_label": LobbyRosterModel.team_mode_label(String(team_mode)),
		"effective_team_mode_label": LobbyRosterModel.effective_team_mode_label(String(team_mode), player_count),
		"team_count": get_team_count(),
		"all_ai_mode": all_ai_mode,
		"spectator": all_ai_mode,
		"mode_badge": "AI vs AI · SPECTATOR" if all_ai_mode else "LOCAL SKIRMISH",
		"state_text": "Spectating AI vs AI" if all_ai_mode else "Local match setup",
		"header_kicker": "SINGLE-PLAYER  ·  LOCAL SKIRMISH LOBBY",
		"start_button_text": "Watch AI vs AI" if all_ai_mode else "Start Match",
		"local_summary": "Spectator · no human seat" if all_ai_mode else "Player 1 · You",
		"local_emblem_nation": LobbyRosterModel.nation_display("random" if all_ai_mode else String(roster.get_slot_nation(1))),
		"roster_hint": _hint_text() if can_start_now else String(validation.get("reason", "")),
		"roster_hint_tone": ("ai" if all_ai_mode else "ok") if can_start_now else "error",
		"can_start": can_start_now,
		"start_disabled_reason": String(validation.get("reason", "")),
		"slots": slots,
		"map_type_id": String(map_type_id),
		"map_type_label": map_type_label,
		"map_type_description": map_type_description,
		"seed": seed,
		"seed_text": seed_text,
		"rules": rule_values,
		"fog_locked": all_ai_mode,
		"starting_age_id": String(options.get("starting_age_id", GameSettings.STARTING_AGE_DEFAULT_ID)),
		"starting_resources_multiplier": float(options.get("starting_resources_multiplier", 1.0)),
		"territory_enabled": bool(options.get("territory_enabled", true)),
		"ai_profile_id": String(ai_profile_id),
		"ai_profile_description": GameSetupAiProfiles.format_description(ai_profile_id),
		"player_hero_id": String(options.get("player_hero_id", "")),
	}
