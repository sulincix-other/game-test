class_name TerritoryRules
extends RefCounted
## Pure capture-site rules (P0-04): presence counting, capture progress,
## contest handling, decay/reset and score accrual. No scene-tree or network
## dependencies so every rule is unit-testable headless.
##
## Documented rule contract:
## - Eligible capturers are living land units (naval vessels excluded) owned by
##   an active player; workers and heroes count like any other land unit.
## - Units are grouped by TEAM (allies share progress and contest together).
## - A team's effective presence is min(unit_count, max_capturers); a single
##   unit captures a neutral site in capture_seconds and each extra counted
##   unit adds the same rate (linear up to the cap).
## - Two or more hostile teams inside the radius CONTEST the site: no team
##   gains progress. Policy &"hold" freezes progress; policy &"decay" loses
##   contested_decay_per_second until progress reaches 0 (capturing team clears).
## - One team alone inside:
##   * the current owner: clears any unfinished hostile progress (decays at
##     progress_decay_per_second, capturing team clears at 0) and keeps ownership;
##   * a non-owner: claims the progress bar for itself (rival progress resets),
##     advances progress, and takes ownership when progress reaches 1.0.
## - Nobody inside: unfinished progress decays at progress_decay_per_second.
## - Ownership only ever changes through a completed capture.

## Anti-snowball comeback constants (Tur 3): once a team reaches the leader
## threshold, its owned sites pay 25% less score while trailing teams capture
## those sites 25% faster.
const LEADER_SCORE_THRESHOLD: float = 450.0
const LEADER_SITE_SCORE_MULTIPLIER: float = 0.75
const TRAILING_CAPTURE_SPEED_MULTIPLIER: float = 1.25
const SCORE_EPSILON: float = 0.000001

const STATE_OWNER: String = "owner_team"
const STATE_CAPTURING: String = "capturing_team"
const STATE_PROGRESS: String = "progress"
const STATE_CONTESTED: String = "contested"


## Empty runtime state for one site.
static func make_state(position: Vector3, owner_team: int = 0) -> Dictionary:
	return {
		"position": position,
		STATE_OWNER: owner_team,
		STATE_CAPTURING: 0,
		"progress": 0.0,
		STATE_CONTESTED: false,
		"contested_team_count": 0,
	}


## Effective capturer count after applying the per-team presence cap.
static func effective_capturer_count(unit_count: int, max_capturers: int) -> int:
	if unit_count <= 0:
		return 0
	return mini(unit_count, maxi(max_capturers, 1))


## Capture speed multiplier for [param unit_count] units (1.0 = single unit).
static func capture_speed_multiplier(unit_count: int, max_capturers: int) -> float:
	return float(effective_capturer_count(unit_count, max_capturers))


## True when planar distance from [param unit_position] to [param site_position]
## is within [param radius] (Y ignored; sites are vertical cylinders).
static func is_inside_radius(unit_position: Vector3, site_position: Vector3, radius: float) -> bool:
	if radius <= 0.0 or not is_finite(radius):
		return false
	var dx: float = unit_position.x - site_position.x
	var dz: float = unit_position.z - site_position.z
	return dx * dx + dz * dz <= radius * radius


## Number of hostile (different team) teams in [param team_counts].
static func hostile_team_count(team_counts: Dictionary) -> int:
	var count: int = 0
	for raw_team: Variant in team_counts.keys():
		if int(raw_team) > 0 and int(team_counts[raw_team]) > 0:
			count += 1
	return count


## Advances one site by [param delta] seconds. [param team_counts] maps team id
## -> raw living unit count inside the radius (0/negative entries ignored).
## Returns a fresh Dictionary:
## {owner_team, capturing_team, progress, contested, owner_changed,
##  previous_owner_team, contested_changed, contested_team_count}.
static func step_site(
	state: Dictionary,
	definition: CaptureSiteDefinition,
	team_counts: Dictionary,
	delta: float,
	capture_bonus_by_team: Dictionary = {}
) -> Dictionary:
	var owner_team: int = int(state.get(STATE_OWNER, 0))
	var capturing_team: int = int(state.get(STATE_CAPTURING, 0))
	var progress: float = clampf(float(state.get(STATE_PROGRESS, 0.0)), 0.0, 1.0)
	var was_contested: bool = bool(state.get(STATE_CONTESTED, false))
	var previous_owner: int = owner_team
	if definition == null or not is_finite(delta) or delta <= 0.0:
		return {
			STATE_OWNER: owner_team,
			STATE_CAPTURING: capturing_team,
			"progress": progress,
			STATE_CONTESTED: was_contested,
			"owner_changed": false,
			"previous_owner_team": previous_owner,
			"contested_changed": false,
			"contested_team_count": hostile_team_count(team_counts),
		}
	var present: Array[int] = []
	for raw_team: Variant in team_counts.keys():
		var team_id: int = int(raw_team)
		if team_id > 0 and int(team_counts[raw_team]) > 0:
			present.append(team_id)
	present.sort()
	var contested: bool = present.size() >= 2
	if contested:
		if definition.get_policy() == CaptureSiteDefinition.POLICY_DECAY:
			progress = maxf(progress - definition.contested_decay_per_second * delta, 0.0)
			if progress <= 0.0:
				capturing_team = 0
	elif present.size() == 1:
		var team_id: int = present[0]
		var count: int = effective_capturer_count(int(team_counts[team_id]), definition.max_capturers)
		if team_id == owner_team:
			if capturing_team != 0 or progress > 0.0:
				progress = maxf(progress - definition.progress_decay_per_second * delta, 0.0)
				if progress <= 0.0:
					capturing_team = 0
		else:
			if capturing_team != team_id:
				capturing_team = team_id
				progress = 0.0
			var seconds: float = maxf(definition.capture_seconds, 0.001)
			var capture_bonus: float = maxf(
				float(capture_bonus_by_team.get(team_id, 1.0)), 0.0
			)
			progress += delta * float(count) * capture_bonus / seconds
			if progress >= 1.0:
				owner_team = team_id
				progress = 0.0
				capturing_team = 0
	else:
		if capturing_team != 0 or progress > 0.0:
			progress = maxf(progress - definition.progress_decay_per_second * delta, 0.0)
			if progress <= 0.0:
				capturing_team = 0
	owner_team = owner_team if owner_team > 0 else 0
	var owner_changed: bool = owner_team != previous_owner
	return {
		STATE_OWNER: owner_team,
		STATE_CAPTURING: capturing_team,
		"progress": clampf(progress, 0.0, 1.0),
		STATE_CONTESTED: contested,
		"owner_changed": owner_changed,
		"previous_owner_team": previous_owner,
		"contested_changed": contested != was_contested,
		"contested_team_count": present.size(),
	}


## Adds owned-site score for one tick. [param owned_rate] is the summed
## score_per_second of every scoring site owned by the team.
static func accrue_team_score(current_score: float, owned_rate: float, delta: float) -> float:
	if not is_finite(current_score) or current_score < 0.0:
		current_score = 0.0
	if not is_finite(owned_rate) or owned_rate <= 0.0:
		return current_score
	if not is_finite(delta) or delta <= 0.0:
		return current_score
	return current_score + owned_rate * delta


## True when [param player_team] is the owning team and non-zero.
static func team_owns_site(owner_team: int, player_team: int) -> bool:
	return owner_team > 0 and owner_team == player_team

## Team id holding the strict highest score at/above
## [constant LEADER_SCORE_THRESHOLD]; 0 when nobody qualifies or top is tied.
static func leading_team(team_scores: Dictionary, alive_teams: Array[int]) -> int:
	var best: float = -1.0
	var best_team: int = 0
	var tied: bool = false
	for team_id: int in alive_teams:
		if team_id <= 0:
			continue
		var score: float = float(team_scores.get(team_id, team_scores.get(str(team_id), 0.0)))
		if score > best + SCORE_EPSILON:
			best = score
			best_team = team_id
			tied = false
		elif absf(score - best) <= SCORE_EPSILON and team_id != best_team:
			tied = true
	if tied or best_team <= 0 or best < LEADER_SCORE_THRESHOLD:
		return 0
	return best_team


## Score per second for one owned site after the anti-snowball leader penalty.
static func site_score_rate_for(
	base_rate: float,
	owner_team: int,
	team_scores: Dictionary,
	alive_teams: Array[int]
) -> float:
	if not is_finite(base_rate) or base_rate <= 0.0 or owner_team <= 0:
		return 0.0
	var leader: int = leading_team(team_scores, alive_teams)
	if leader > 0 and leader == owner_team:
		return base_rate * LEADER_SITE_SCORE_MULTIPLIER
	return base_rate


## Capture speed multiplier for [param capturing_team] on a site owned by
## [param site_owner_team]: trailing teams capture the leader's sites 25% faster.
static func site_capture_bonus_for(
	capturing_team: int,
	site_owner_team: int,
	team_scores: Dictionary,
	alive_teams: Array[int]
) -> float:
	if capturing_team <= 0 or site_owner_team <= 0 or capturing_team == site_owner_team:
		return 1.0
	var leader: int = leading_team(team_scores, alive_teams)
	if leader > 0 and site_owner_team == leader:
		return TRAILING_CAPTURE_SPEED_MULTIPLIER
	return 1.0
