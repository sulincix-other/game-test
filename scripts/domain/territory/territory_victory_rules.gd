class_name TerritoryVictoryRules
extends RefCounted
## Pure match elapsed-clock rules (P0-04; combat-only victory).
##
## Documented rule contract (unlimited matches, combat-only victory):
## - Matches have NO time limit. The elapsed clock advances only while the
##   match is live (authoritative advance(delta) ticks) and is kept for match
##   duration/statistics only; elapsed time never ends a match.
## - Territory score and captured sites grant income/score statistics and
##   bonuses only: reaching a score target, holding a lead or completing a
##   capture NEVER ends the match and there is no sudden death.
## - Matches are won and lost only by combat: eliminating the enemy (last team
##   standing / Town Center destroyed) is resolved by [SkirmishWorld].
## - Legacy compatibility: score_target is still sanitized and stored for
##   protocol/result compatibility but has no victory effect; sudden_death is
##   always false. time_limit_seconds is always sanitized to
##   UNLIMITED_TIME_LIMIT (0.0), time_remaining() reports 0.0 (unlimited
##   sentinel), and step() keeps time_warning=false / time_warning_seconds=0.0
##   keys even though no timer warning ever fires. REASON_SCORE_TARGET,
##   REASON_TIME_LIMIT and REASON_SUDDEN_DEATH stay in REASONS only so legacy
##   match results can still be parsed.

const REASON_TOWN_CENTER_DESTROYED: StringName = &"town_center_destroyed"
const REASON_SCORE_TARGET: StringName = &"score_target"
const REASON_TIME_LIMIT: StringName = &"time_limit"
const REASON_SUDDEN_DEATH: StringName = &"sudden_death"
const REASONS: Array[StringName] = [
	REASON_TOWN_CENTER_DESTROYED, REASON_SCORE_TARGET, REASON_TIME_LIMIT, REASON_SUDDEN_DEATH,
]

const UNLIMITED_TIME_LIMIT: float = 0.0
const DEFAULT_TIME_LIMIT_SECONDS: float = 0.0
const DEFAULT_SCORE_TARGET: float = 600.0
const MIN_SCORE_TARGET: float = 1.0
const MAX_SCORE_TARGET: float = 100000.0
const SCORE_EPSILON: float = 0.000001


## Matches are unlimited: any legacy/positive time limit is coerced to 0.0.
static func sanitize_time_limit(_value: Variant) -> float:
	return UNLIMITED_TIME_LIMIT


## Validated score target (>0 finite; invalid values fall back to default).
static func sanitize_score_target(value: Variant) -> float:
	if value is int or value is float:
		var numeric: float = float(value)
		if is_finite(numeric) and numeric > 0.0:
			return clampf(numeric, MIN_SCORE_TARGET, MAX_SCORE_TARGET)
	return DEFAULT_SCORE_TARGET


## Fresh match-clock state for [method step] (time limit is always unlimited).
static func make_state(time_limit_seconds: float, score_target: float) -> Dictionary:
	return {
		"elapsed_seconds": 0.0,
		"time_limit_seconds": sanitize_time_limit(time_limit_seconds),
		"score_target": sanitize_score_target(score_target),
		"sudden_death": false,
		"finished": false,
		"winner_team_id": 0,
		"reason": &"",
	}


## Remaining match seconds. Always 0.0: unlimited matches have no countdown
## (callers must treat 0.0 as "no time limit", never as "time is up").
static func time_remaining(_state: Dictionary) -> float:
	return UNLIMITED_TIME_LIMIT


## Teams sharing the highest score among [param eligible_teams], ascending ids.
## Returns [] when there are no eligible teams. Ties use SCORE_EPSILON.
static func top_teams(team_scores: Dictionary, eligible_teams: Array[int]) -> Array[int]:
	var best: float = -1.0
	var top: Array[int] = []
	for team_id: int in eligible_teams:
		if team_id <= 0:
			continue
		var score: float = float(team_scores.get(team_id, team_scores.get(str(team_id), 0.0)))
		if top.is_empty() or score > best + SCORE_EPSILON:
			best = score
			top = [team_id] as Array[int]
		elif absf(score - best) <= SCORE_EPSILON:
			top.append(team_id)
	top.sort()
	return top


## Advances the elapsed clock and resolves victory for one authoritative tick.
## [param state] is the previous clock state (not mutated); [param team_scores]
## maps team id -> accumulated score; [param alive_teams] lists teams with at
## least one active player; [param captured_teams] lists teams that completed a
## site capture during this tick. Returns a new state Dictionary with
## time_warning / time_warning_seconds compatibility keys (always false / 0.0).
static func step(
	state: Dictionary,
	team_scores: Dictionary,
	alive_teams: Array[int],
	captured_teams: Array[int],
	delta: float
) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	next["time_warning"] = false
	next["time_warning_seconds"] = 0.0
	if state.is_empty():
		next = make_state(DEFAULT_TIME_LIMIT_SECONDS, DEFAULT_SCORE_TARGET)
		next["time_warning"] = false
		next["time_warning_seconds"] = 0.0
	if bool(next.get("finished", false)):
		return next
	if not is_finite(delta) or delta <= 0.0:
		return next
	var eligible: Array[int] = []
	for team_id: int in alive_teams:
		if team_id > 0 and not eligible.has(team_id):
			eligible.append(team_id)
	eligible.sort()
	if eligible.is_empty():
		return next
	next["elapsed_seconds"] = float(next.get("elapsed_seconds", 0.0)) + delta
	next["time_limit_seconds"] = UNLIMITED_TIME_LIMIT
	next["sudden_death"] = false
	# Territory score/captures never decide victory: combat elimination only.
	return next


## Marks [param state] finished with [param winner_team_id] and [param reason].
static func _finish(state: Dictionary, winner_team_id: int, reason: StringName) -> void:
	state["finished"] = true
	state["winner_team_id"] = winner_team_id
	state["reason"] = reason


static func _score_of(team_scores: Dictionary, team_id: int) -> float:
	return float(team_scores.get(team_id, team_scores.get(str(team_id), 0.0)))
