class_name SkirmishMatchResultAdapter
extends RefCounted
## Builds the rich match result snapshot for [SkirmishMatch] from authoritative
## world result state plus tracked presentation stats. Duck-typed world getters
## tolerate legacy/stub worlds missing any method; no scene-tree access.

const DEFAULT_MAP_NAME: String = "Test Valley"


## Builds the result snapshot dictionary. [param map_definition] may be null.
## [param nation_name] is the resolved display name for the local nation.
## [param fallback_winner_player_id] supplies the winner when the world result
## omits winner_player_id.
static func build_snapshot(
	world: Object,
	stats_tracker: MatchStatsTracker,
	map_definition: MapDefinition,
	nation_name: String,
	fallback_winner_player_id: int,
	local_player_id: int
) -> Dictionary:
	var raw_result: Variant = _world_call(world, &"get_match_result", [])
	var result: Dictionary = raw_result as Dictionary if raw_result is Dictionary else {}
	var winner_id: int = int(result.get("winner_player_id", fallback_winner_player_id))
	var local_team: int = local_team_id(world, local_player_id)
	var winner_team: int = int(result.get("winner_team_id", 0))
	if winner_team <= 0 and winner_id > 0:
		winner_team = player_team_id(world, winner_id)
	var territory: Dictionary = TerritoryHudModel.collect_snapshot(world, local_player_id)
	var teams: Array[int] = []
	var raw_teams: Variant = territory.get("teams", [])
	if raw_teams is Array:
		for value: Variant in raw_teams as Array:
			teams.append(int(value))
	var team_scores: Dictionary = {}
	var raw_scores: Variant = result.get("team_scores", territory.get("team_scores", {}))
	if raw_scores is Dictionary:
		for key: Variant in (raw_scores as Dictionary).keys():
			team_scores[int(key)] = float((raw_scores as Dictionary)[key])
	var sites: Array[Dictionary] = []
	var raw_sites: Variant = _world_call(world, &"get_capture_sites", [])
	if raw_sites is Array:
		for raw_site: Variant in raw_sites as Array:
			if raw_site is Dictionary:
				sites.append(TerritoryHudModel.snapshot_site(raw_site as Dictionary))
	var elapsed: float = maxf(float(result.get("elapsed_seconds", 0.0)), 0.0)
	if elapsed <= 0.0:
		var raw_elapsed: Variant = _world_call(world, &"get_match_elapsed_seconds", [])
		if raw_elapsed is int or raw_elapsed is float:
			elapsed = maxf(float(raw_elapsed), 0.0)
	var hero_name: String = ""
	var raw_hero_def: Variant = _world_call(world, &"get_player_hero_definition", [local_player_id])
	if raw_hero_def != null and raw_hero_def is Object and is_instance_valid(raw_hero_def as Object):
		hero_name = str((raw_hero_def as Object).get("display_name")).strip_edges()
	var winner_name: String = ""
	if winner_id > 0 and winner_id != local_player_id and world != null and is_instance_valid(world):
		if world.has_method("get_player_display_name"):
			winner_name = str(
				_world_call(world, &"get_player_display_name", [winner_id])
			).strip_edges()
	var heroes_enabled: bool = false
	if world != null and is_instance_valid(world) and world.has_method("is_heroes_enabled"):
		heroes_enabled = bool(_world_call(world, &"is_heroes_enabled", []))
	var tracked: Dictionary = (
		stats_tracker.get_stats_for(local_player_id, heroes_enabled)
		if stats_tracker != null else {}
	)
	tracked["resources_gathered"] = null
	if world != null and is_instance_valid(world) and world.has_method("get_match_resources_gathered"):
		tracked["resources_gathered"] = _world_call(
			world, &"get_match_resources_gathered", [local_player_id]
		)
	var seed_value: int = 0
	if map_definition != null:
		seed_value = int(map_definition.terrain_seed)
	return {
		"winner_player_id": winner_id,
		"winner_team_id": winner_team,
		"reason": result.get("reason", &""),
		"elapsed_seconds": elapsed,
		"sudden_death": bool(result.get("sudden_death", false)),
		"local_player_id": local_player_id,
		"local_team": local_team,
		"teams": teams,
		"team_scores": team_scores,
		"sites": sites,
		"winner_name": winner_name,
		"map_name": map_name(map_definition),
		"seed": seed_value,
		"nation": nation_name,
		"hero": hero_name,
		"tracked_stats": tracked,
	}


## Display name for [param map_definition], falling back to the authored valley.
static func map_name(map_definition: MapDefinition) -> String:
	if map_definition != null:
		var display_name: String = map_definition.display_name.strip_edges()
		if not display_name.is_empty():
			return display_name
	return DEFAULT_MAP_NAME


## Local player's team id from the world, falling back to the player id.
static func local_team_id(world: Object, local_player_id: int) -> int:
	var raw: Variant = _world_call(world, &"get_player_team", [local_player_id])
	if raw is int or raw is float:
		return int(raw)
	return local_player_id


## Team id for [param player_id] from the world, or 0 when unavailable.
static func player_team_id(world: Object, player_id: int) -> int:
	var raw: Variant = _world_call(world, &"get_player_team", [player_id])
	if raw is int or raw is float:
		return int(raw)
	return 0


static func _world_call(world: Object, method_name: StringName, args: Array = []) -> Variant:
	if world == null or not is_instance_valid(world) or not world.has_method(method_name):
		return null
	return world.callv(method_name, args)
