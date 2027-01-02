class_name AiSiteCrisisRules
extends RefCounted
## Pure AI capture-site crisis rules: when any hostile team reaches 350 score
## or holds 2+ capture sites, the AI freezes optional economy/wall construction
## and sends 60% of its active fighters to the nearest non-owned site.

const ENEMY_SCORE_TRIGGER: float = 350.0
const ENEMY_SITE_COUNT_TRIGGER: int = 2
const FORCE_RATIO: float = 0.60
## Crisis pushes are temporary: 45 s active response then 45 s cooldown so the
## AI can resume economy/attacks and matches never freeze permanently.
const CRISIS_PUSH_SECONDS: float = 45.0
const CRISIS_COOLDOWN_SECONDS: float = 45.0


## True when any hostile team triggers site crisis mode.
static func is_crisis(sites: Array, hostile_teams: Array[int], team_scores: Dictionary) -> bool:
	if sites.is_empty() or hostile_teams.is_empty():
		return false
	for hostile_team: int in hostile_teams:
		if hostile_team <= 0:
			continue
		var score: float = float(
			team_scores.get(hostile_team, team_scores.get(str(hostile_team), 0.0))
		)
		if score >= ENEMY_SCORE_TRIGGER:
			return true
		var owned: int = 0
		for raw_site: Variant in sites:
			if not (raw_site is Dictionary):
				continue
			if int((raw_site as Dictionary).get("owner_team", 0)) == hostile_team:
				owned += 1
		if owned >= ENEMY_SITE_COUNT_TRIGGER:
			return true
	return false


## Nearest site not owned by [param own_team] to [param origin]; hostile-owned
## sites are preferred over neutral ones. Returns {} when no target exists.
static func select_crisis_site(
	sites: Array, own_team: int, hostile_teams: Array[int], origin: Vector3
) -> Dictionary:
	if sites.is_empty() or not origin.is_finite():
		return {}
	var best: Dictionary = {}
	var best_enemy: bool = false
	var best_distance: float = INF
	for raw_site: Variant in sites:
		if not (raw_site is Dictionary):
			continue
		var site: Dictionary = raw_site as Dictionary
		var raw_position: Variant = site.get("position", null)
		if not (raw_position is Vector3) or not (raw_position as Vector3).is_finite():
			continue
		var position: Vector3 = raw_position as Vector3
		var owner_team: int = int(site.get("owner_team", 0))
		if own_team > 0 and owner_team == own_team:
			continue
		var is_enemy: bool = owner_team > 0 and hostile_teams.has(owner_team)
		var distance: float = Vector2(origin.x - position.x, origin.z - position.z).length()
		var site_id: StringName = StringName(String(site.get("site_id", &"")))
		var better: bool = false
		if best.is_empty():
			better = true
		elif is_enemy != best_enemy:
			better = is_enemy
		elif absf(distance - best_distance) > 0.0001:
			better = distance < best_distance
		elif owner_team != int(best.get("owner_team", 0)):
			better = owner_team < int(best.get("owner_team", 0))
		else:
			better = String(site_id) < String(best.get("site_id", &""))
		if better:
			best = site
			best_enemy = is_enemy
			best_distance = distance
	return best


## Number of fighters (60% of active fighters, rounded up, at least 1 when any
## fighter exists, capped at the active count).
static func crisis_squad_size(fighter_count: int, ratio: float = FORCE_RATIO) -> int:
	if fighter_count <= 0:
		return 0
	var clamped: float = clampf(ratio if is_finite(ratio) else FORCE_RATIO, 0.0, 1.0)
	return clampi(ceili(float(fighter_count) * clamped), 1, fighter_count)


## Advances the temporary crisis window: returns true while a push is active.
## [param state] holds `active_until` and `cooldown_until` (mutated).
static func advance_crisis_window(
	condition: bool, elapsed: float, state: Dictionary
) -> bool:
	if not condition:
		return false
	var active_until: float = float(state.get("active_until", -1.0))
	if elapsed < active_until:
		return true
	var cooldown_until: float = float(state.get("cooldown_until", -1.0))
	if elapsed < cooldown_until:
		return false
	state["active_until"] = elapsed + CRISIS_PUSH_SECONDS
	state["cooldown_until"] = elapsed + CRISIS_PUSH_SECONDS + CRISIS_COOLDOWN_SECONDS
	return true


## Evaluates crisis state from a live world and returns
## `{crisis, site_id, position, enemy_score, enemy_sites}`. Duck-typed over
## public world queries; safe when territory is disabled (returns no crisis).
static func evaluate_world(
	world: Object, player_id: int, origin: Vector3
) -> Dictionary:
	var result: Dictionary = {
		"crisis": false, "site_id": &"", "position": Vector3.INF,
		"enemy_score": 0.0, "enemy_sites": 0,
	}
	if world == null or not is_instance_valid(world):
		return result
	if not world.has_method("get_capture_sites"):
		return result
	var raw_sites: Variant = world.call("get_capture_sites")
	if not (raw_sites is Array) or (raw_sites as Array).is_empty():
		return result
	var sites: Array = raw_sites as Array
	var own_team: int = 0
	if world.has_method("get_player_team"):
		own_team = int(world.call("get_player_team", player_id))
	var hostile_teams: Array[int] = []
	if world.has_method("get_hostile_player_ids"):
		var raw_hostiles: Variant = world.call("get_hostile_player_ids", player_id)
		if raw_hostiles is Array:
			for raw_id: Variant in raw_hostiles as Array:
				var hostile_id: int = int(raw_id)
				if world.has_method("is_player_eliminated") and bool(world.call("is_player_eliminated", hostile_id)):
					continue
				var team_id: int = int(world.call("get_player_team", hostile_id))
				if team_id > 0 and team_id != own_team and not hostile_teams.has(team_id):
					hostile_teams.append(team_id)
	var scores: Dictionary = {}
	for team_id2: int in hostile_teams:
		if world.has_method("get_team_score"):
			scores[team_id2] = float(world.call("get_team_score", team_id2))
	if not is_crisis(sites, hostile_teams, scores):
		return result
	var enemy_score: float = 0.0
	var enemy_sites: int = 0
	for hostile_team2: int in hostile_teams:
		enemy_score = maxf(enemy_score, float(scores.get(hostile_team2, 0.0)))
		var count: int = 0
		for raw_site2: Variant in sites:
			if raw_site2 is Dictionary and int((raw_site2 as Dictionary).get("owner_team", 0)) == hostile_team2:
				count += 1
		enemy_sites = maxi(enemy_sites, count)
	var selected: Dictionary = select_crisis_site(sites, own_team, hostile_teams, origin)
	if selected.is_empty():
		return result
	result["crisis"] = true
	result["site_id"] = StringName(String(selected.get("site_id", &"")))
	result["position"] = selected.get("position", Vector3.INF) as Vector3
	result["enemy_score"] = enemy_score
	result["enemy_sites"] = enemy_sites
	return result
