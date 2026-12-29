class_name NetworkMatchResultRules
extends RefCounted
## Pure presentation helpers for the networked match result overlay.
##
## Keeps snapshot assembly, tracked-stat shaping and end-reason inference in
## one testable place. All world access is duck-typed and read-only; missing
## methods fall back to neutral defaults instead of fabricating outcomes.

const DEFAULT_MAP_NAME: String = "Skirmish Map"
const REASON_DEFAULT: StringName = &"default"
const REASON_ELIMINATION: StringName = &"elimination"
const REASON_RESIGN: StringName = &"resign"
const COUNT_STAT_KEYS: Array[String] = [
	"units_trained", "units_lost", "buildings_built", "buildings_lost",
]


## Builds the rich result snapshot passed to [MatchResultModel] through
## [SkirmishHud.show_match_result]. Tolerates stub/legacy worlds.
static func build_result_snapshot(
	world: Object,
	local_player_id: int,
	raw_stats: Dictionary,
	winner_player_id: int,
	winner_team_id: int,
	reason: StringName,
	elapsed_seconds: float = -1.0
) -> Dictionary:
	var local_slot: int = maxi(local_player_id, 1)
	var local_team: int = _int_call(world, &"get_player_team", [local_slot], local_slot)
	var result_raw: Variant = _call(world, &"get_match_result", [])
	var result: Dictionary = result_raw as Dictionary if result_raw is Dictionary else {}
	var resolved_winner_player: int = maxi(winner_player_id, 0)
	if resolved_winner_player <= 0:
		var raw_winner: Variant = result.get("winner_player_id", null)
		if raw_winner is int or raw_winner is float:
			resolved_winner_player = maxi(int(raw_winner), 0)
	var resolved_winner_team: int = maxi(winner_team_id, 0)
	if resolved_winner_team <= 0:
		var raw_winner_team: Variant = result.get("winner_team_id", null)
		if raw_winner_team is int or raw_winner_team is float:
			resolved_winner_team = maxi(int(raw_winner_team), 0)
	if resolved_winner_team <= 0 and resolved_winner_player > 0:
		resolved_winner_team = _int_call(world, &"get_player_team", [resolved_winner_player], 0)
	var resolved_reason: StringName = reason
	if String(resolved_reason).strip_edges().is_empty():
		var raw_reason: Variant = result.get("reason", &"")
		if raw_reason is StringName or raw_reason is String:
			resolved_reason = StringName(String(raw_reason).strip_edges())
	var active_ids: Array[int] = _active_player_ids(world)
	var territory_enabled: bool = _bool_call(world, &"is_territory_enabled", false)
	var teams: Array[int] = []
	var team_scores: Dictionary = {}
	var result_has_scores: bool = result.has("team_scores") and result.get("team_scores") is Dictionary
	var raw_result_scores: Variant = result.get("team_scores", null)
	if raw_result_scores is Dictionary:
		for key: Variant in (raw_result_scores as Dictionary).keys():
			var score_team: int = int(key)
			var raw_score: Variant = (raw_result_scores as Dictionary)[key]
			if score_team <= 0 or not (raw_score is int or raw_score is float):
				continue
			var score_value: float = float(raw_score)
			if is_finite(score_value):
				team_scores[score_team] = maxf(score_value, 0.0)
	for player_id: int in active_ids:
		var team_id: int = _int_call(world, &"get_player_team", [player_id], 0)
		if team_id <= 0:
			continue
		if not teams.has(team_id):
			teams.append(team_id)
		if territory_enabled and not result_has_scores and _has_method(world, &"get_team_score"):
			team_scores[team_id] = maxf(
				_float_call(world, &"get_team_score", [team_id], 0.0), 0.0
			)
	teams.sort()
	var sites: Array[Dictionary] = []
	var raw_sites: Variant = _call(world, &"get_capture_sites", [])
	if raw_sites is Array:
		for raw_site: Variant in raw_sites as Array:
			if raw_site is Dictionary:
				sites.append(TerritoryHudModel.snapshot_site(raw_site as Dictionary))
	var elapsed: float = -1.0
	if elapsed_seconds >= 0.0 and is_finite(elapsed_seconds):
		elapsed = elapsed_seconds
	else:
		var raw_result_elapsed: Variant = result.get("elapsed_seconds", null)
		if (raw_result_elapsed is int or raw_result_elapsed is float):
			var result_elapsed: float = float(raw_result_elapsed)
			if is_finite(result_elapsed) and result_elapsed > 0.0:
				elapsed = result_elapsed
		if elapsed < 0.0 and _has_method(world, &"get_match_elapsed_seconds"):
			var raw_elapsed: Variant = _call(world, &"get_match_elapsed_seconds", [])
			if raw_elapsed is int or raw_elapsed is float:
				var world_elapsed: float = float(raw_elapsed)
				if is_finite(world_elapsed):
					elapsed = world_elapsed
	elapsed = maxf(elapsed, 0.0)
	var hero_name: String = ""
	var hero_raw: Variant = _call(world, &"get_player_hero_definition", [local_slot])
	if hero_raw != null and hero_raw is Object and is_instance_valid(hero_raw as Object):
		var hero_display: Variant = (hero_raw as Object).get("display_name")
		if hero_display is String or hero_display is StringName:
			hero_name = String(hero_display).strip_edges()
	var winner_name: String = ""
	if resolved_winner_player > 0 and resolved_winner_player != local_slot:
		winner_name = _string_call(world, &"get_live_player_name", [resolved_winner_player], "")
		if winner_name.is_empty():
			winner_name = _string_call(world, &"get_player_display_name", [resolved_winner_player], "")
	var map_name: String = DEFAULT_MAP_NAME
	var seed_value: int = 0
	var map_raw: Variant = _call(world, &"get_map_definition", [])
	if map_raw != null and map_raw is Object and is_instance_valid(map_raw as Object):
		var map_display_raw: Variant = (map_raw as Object).get("display_name")
		if map_display_raw is String or map_display_raw is StringName:
			var map_display: String = String(map_display_raw).strip_edges()
			if not map_display.is_empty():
				map_name = map_display
		var seed_raw: Variant = (map_raw as Object).get("terrain_seed")
		if seed_raw is int or seed_raw is float:
			var seed_value_float: float = float(seed_raw)
			if is_finite(seed_value_float):
				seed_value = int(seed_value_float)
	var nation_id: StringName = &""
	var raw_nation: Variant = _call(world, &"get_player_nation_id", [local_slot])
	if raw_nation is StringName or raw_nation is String:
		nation_id = StringName(String(raw_nation))
	var heroes_enabled: bool = _bool_call(world, &"is_heroes_enabled", false)
	var tracked: Dictionary = build_tracked_stats(raw_stats, heroes_enabled)
	tracked["resources_gathered"] = null
	if _has_method(world, &"get_match_resources_gathered"):
		tracked["resources_gathered"] = _call(world, &"get_match_resources_gathered", [local_slot])
	var sudden_death: bool = false
	if result.has("sudden_death"):
		sudden_death = bool(result.get("sudden_death", false))
	elif _has_method(world, &"is_sudden_death"):
		sudden_death = bool(_call(world, &"is_sudden_death", []))
	return {
		"winner_player_id": resolved_winner_player, "winner_team_id": resolved_winner_team,
		"reason": resolved_reason, "elapsed_seconds": elapsed, "sudden_death": sudden_death,
		"local_player_id": local_slot, "local_team": local_team,
		"teams": teams, "team_scores": team_scores, "sites": sites,
		"winner_name": winner_name, "map_name": map_name, "seed": seed_value,
		"nation": NetworkMatchViewModel.nation_display_name(nation_id),
		"hero": hero_name, "tracked_stats": tracked,
	}


## Canonical tracked stat dictionary matching [MatchStatsTracker.get_stats_for].
## Counts default to 0 (tracked from match start); heroes_recalled is null when
## heroes are disabled; resources_gathered is filled by the snapshot builder.
static func build_tracked_stats(raw_stats: Dictionary, heroes_enabled: bool) -> Dictionary:
	var tracked: Dictionary = {}
	for key: String in COUNT_STAT_KEYS:
		tracked[key] = _nonneg_int(raw_stats.get(key, 0))
	var recalls: Variant = null
	if heroes_enabled:
		recalls = _nonneg_int(raw_stats.get("heroes_recalled", 0))
	tracked["heroes_recalled"] = recalls
	return tracked


## Team scores from the authoritative final snapshot players map, keyed by the
## team ids resolved through the HUD world. Missing/invalid snapshot entries
## keep the supplied fallback score. Returns a fresh dictionary.
static func collect_team_scores_from_snapshot(
	world: Object,
	final_snapshot: Dictionary,
	fallback: Dictionary = {}
) -> Dictionary:
	var scores: Dictionary = {}
	for raw_key: Variant in fallback.keys():
		var fallback_team: int = int(raw_key)
		if fallback_team <= 0:
			continue
		var fallback_raw: Variant = fallback[raw_key]
		if fallback_raw is int or fallback_raw is float:
			scores[fallback_team] = maxf(float(fallback_raw), 0.0)
	var raw_players: Variant = final_snapshot.get("players", null)
	if not (raw_players is Dictionary):
		return scores
	var players: Dictionary = raw_players as Dictionary
	var team_by_player: Dictionary = {}
	for player_id: int in _active_player_ids(world):
		team_by_player[player_id] = _int_call(world, &"get_player_team", [player_id], 0)
	for raw_key: Variant in players.keys():
		var player_id: int = int(raw_key)
		if player_id <= 0:
			continue
		var raw_entry: Variant = players[raw_key]
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var raw_score: Variant = entry.get("score", null)
		if not (raw_score is int or raw_score is float):
			continue
		var score: float = float(raw_score)
		if not is_finite(score):
			continue
		var team_id: int = int(team_by_player.get(player_id, 0))
		if team_id <= 0:
			team_id = _int_call(world, &"get_player_team", [player_id], 0)
		if team_id <= 0:
			continue
		scores[team_id] = maxf(score, 0.0)
	return scores


## Deterministic end-reason inference from available presentation signals.
## Input keys:
##   winner_player_id / winner_team_id: int
##   active_player_ids: Array (player ids)
##   team_by_player: Dictionary (player_id -> team id)
##   eliminated_by_player: Dictionary (player_id -> bool)
##   known_by_player: Dictionary (player ids whose eliminated flag is known;
##       defaults to the keys of eliminated_by_player)
##   authoritative_reason: StringName/String (used verbatim when non-empty)
## Returns elimination when every opposing player is known eliminated,
## resign when the winner is known and at least one opponent survived (surrender
## or leave-forfeit under combat-only rules), otherwise the neutral default.
static func infer_end_reason(input: Dictionary) -> StringName:
	var explicit: StringName = StringName(str(input.get("authoritative_reason", &"")))
	if String(explicit) != "":
		return explicit
	var winner_id: int = int(input.get("winner_player_id", 0))
	var winner_team: int = int(input.get("winner_team_id", 0))
	var raw_teams: Variant = input.get("team_by_player", {})
	var team_by_player: Dictionary = raw_teams as Dictionary if raw_teams is Dictionary else {}
	if winner_team <= 0 and winner_id > 0:
		winner_team = int(team_by_player.get(winner_id, 0))
	var active_ids: Array[int] = _int_array(input.get("active_player_ids", []))
	var raw_eliminated: Variant = input.get("eliminated_by_player", {})
	var eliminated: Dictionary = raw_eliminated as Dictionary if raw_eliminated is Dictionary else {}
	var raw_known: Variant = input.get("known_by_player", eliminated)
	var known: Dictionary = raw_known as Dictionary if raw_known is Dictionary else {}
	if winner_id <= 0 and winner_team <= 0:
		if _has_any_eliminated(active_ids, eliminated, known):
			return REASON_ELIMINATION
		return REASON_DEFAULT
	var opponents: Array[int] = []
	for player_id: int in active_ids:
		if player_id <= 0:
			continue
		var team_id: int = int(team_by_player.get(player_id, 0))
		var same_team: bool = winner_team > 0 and team_id == winner_team
		if player_id == winner_id or same_team:
			continue
		opponents.append(player_id)
	if opponents.is_empty():
		return REASON_DEFAULT
	var known_count: int = 0
	var eliminated_count: int = 0
	for player_id: int in opponents:
		if not known.has(player_id):
			continue
		known_count += 1
		if bool(eliminated.get(player_id, false)):
			eliminated_count += 1
	if known_count < opponents.size():
		return REASON_DEFAULT
	if eliminated_count == opponents.size():
		return REASON_ELIMINATION
	return REASON_RESIGN


## Resolves the match end reason from the network world, optional final
## snapshot and optional explicit winner ids. Duck-types every world method.
static func resolve_end_reason(
	world: Object,
	_local_player_id: int,
	winner_player_id: int = 0,
	winner_team_id: int = 0,
	final_snapshot: Dictionary = {}
) -> StringName:
	var authoritative: StringName = &""
	var result_raw: Variant = _call(world, &"get_match_result", [])
	if result_raw is Dictionary:
		var raw_reason: Variant = (result_raw as Dictionary).get("reason", &"")
		if raw_reason is StringName or raw_reason is String:
			authoritative = StringName(String(raw_reason).strip_edges())
	var resolved_winner: int = winner_player_id
	var resolved_winner_team: int = winner_team_id
	if resolved_winner <= 0 and final_snapshot.has("winner_player_id"):
		resolved_winner = int(final_snapshot.get("winner_player_id", 0))
	if resolved_winner_team <= 0 and final_snapshot.has("winner_team_id"):
		resolved_winner_team = int(final_snapshot.get("winner_team_id", 0))
	if result_raw is Dictionary:
		if resolved_winner <= 0:
			resolved_winner = int((result_raw as Dictionary).get("winner_player_id", 0))
		if resolved_winner_team <= 0:
			resolved_winner_team = int((result_raw as Dictionary).get("winner_team_id", 0))
	var active_ids: Array[int] = _active_player_ids(world)
	var final_players: Dictionary = {}
	var raw_final_players: Variant = final_snapshot.get("players", null)
	if raw_final_players is Dictionary:
		final_players = raw_final_players as Dictionary
	for raw_key: Variant in final_players.keys():
		var final_id: int = int(raw_key)
		if final_id > 0 and not active_ids.has(final_id):
			active_ids.append(final_id)
	if resolved_winner > 0 and not active_ids.has(resolved_winner):
		active_ids.append(resolved_winner)
	active_ids.sort()
	var team_by_player: Dictionary = {}
	for player_id: int in active_ids:
		team_by_player[player_id] = _int_call(world, &"get_player_team", [player_id], 0)
	if resolved_winner_team <= 0 and resolved_winner > 0:
		resolved_winner_team = int(team_by_player.get(resolved_winner, 0))
	var eliminated_by_player: Dictionary = {}
	var known_by_player: Dictionary = {}
	for player_id: int in active_ids:
		var final_entry: Variant = final_players.get(player_id, final_players.get(str(player_id), null))
		if final_entry is Dictionary and (final_entry as Dictionary).has("eliminated"):
			eliminated_by_player[player_id] = bool((final_entry as Dictionary).get("eliminated", false))
			known_by_player[player_id] = true
			continue
		var state_raw: Variant = _call(world, &"get_player_state", [player_id])
		if state_raw is Dictionary and (state_raw as Dictionary).has("eliminated"):
			eliminated_by_player[player_id] = bool((state_raw as Dictionary).get("eliminated", false))
			known_by_player[player_id] = true
		elif _has_method(world, &"is_player_eliminated"):
			eliminated_by_player[player_id] = bool(_call(world, &"is_player_eliminated", [player_id]))
			known_by_player[player_id] = true
	return infer_end_reason({
		"winner_player_id": resolved_winner, "winner_team_id": resolved_winner_team,
		"active_player_ids": active_ids, "team_by_player": team_by_player,
		"eliminated_by_player": eliminated_by_player, "known_by_player": known_by_player,
		"authoritative_reason": authoritative,
	})


static func _has_any_eliminated(
	active_ids: Array[int], eliminated: Dictionary, known: Dictionary
) -> bool:
	var candidates: Array[int] = active_ids
	if candidates.is_empty():
		candidates = _int_array(known.keys())
	for player_id: int in candidates:
		if known.has(player_id) and bool(eliminated.get(player_id, false)):
			return true
	return false


static func _int_array(raw: Variant) -> Array[int]:
	var result: Array[int] = []
	if raw is Array:
		for value: Variant in raw as Array:
			result.append(int(value))
	return result


static func _active_player_ids(world: Object) -> Array[int]:
	var raw: Variant = _call(world, &"get_active_player_ids", [])
	var ids: Array[int] = _int_array(raw)
	ids.sort()
	return ids


static func _call(world: Object, method_name: StringName, args: Array = []) -> Variant:
	if world == null or not is_instance_valid(world) or not world.has_method(method_name):
		return null
	return world.callv(method_name, args)


static func _has_method(world: Object, method_name: StringName) -> bool:
	return world != null and is_instance_valid(world) and world.has_method(method_name)


static func _int_call(world: Object, method_name: StringName, args: Array, fallback: int) -> int:
	var raw: Variant = _call(world, method_name, args)
	if raw is int:
		return raw as int
	if raw is float:
		var numeric: float = raw as float
		if is_finite(numeric):
			return int(numeric)
	return fallback


static func _float_call(
	world: Object, method_name: StringName, args: Array, fallback: float
) -> float:
	var raw: Variant = _call(world, method_name, args)
	if raw is int or raw is float:
		var numeric: float = float(raw)
		if is_finite(numeric):
			return numeric
	return fallback


static func _string_call(
	world: Object, method_name: StringName, args: Array, fallback: String
) -> String:
	var raw: Variant = _call(world, method_name, args)
	if raw is String or raw is StringName:
		return String(raw).strip_edges()
	return fallback


static func _nonneg_int(raw: Variant) -> int:
	if raw is int:
		return maxi(raw as int, 0)
	if raw is float:
		var numeric: float = raw as float
		if is_finite(numeric):
			return maxi(int(numeric), 0)
	return 0


static func _bool_call(world: Object, method_name: StringName, fallback: bool) -> bool:
	var raw: Variant = _call(world, method_name, [])
	if raw is bool:
		return bool(raw)
	return fallback
