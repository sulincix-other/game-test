class_name TerritoryVictoryRules
extends RefCounted
## Pure match clock, score-target and timer-victory rules (P0-04).
##
## Documented rule contract:
## - The match clock advances only while the match is live; elapsed seconds are
##   accumulated from authoritative advance(delta) ticks.
## - a) SCORE TARGET: when a single team reaches score_target with a strict
##   highest score it wins immediately (reason "score_target").
## - b) TIME LIMIT: when elapsed reaches time_limit_seconds, the living team
##   with the strictly highest score wins (reason "time_limit").
## - c) TIE -> SUDDEN DEATH: if the highest score is tied when the score target
##   or time limit triggers, the match enters sudden death (no winner yet, time
##   limit no longer applies, get_match_time_remaining() reports 0).
## - d) SUDDEN DEATH: the first team to (1) complete a site capture, or
##   (2) gain a strict score lead on any later tick wins with reason
##   "sudden_death". Town-center destruction / total elimination still wins
##   with reason "town_center_destroyed" (handled by world elimination first).
## - Only living teams (teams with at least one non-eliminated active player)
##   can win; a finished state is never re-resolved (single end).
## - match_time_warning fires once when the remaining time first drops to
##   TIME_WARNING_SECONDS or below (only while not already in sudden death).

const REASON_TOWN_CENTER_DESTROYED: StringName = &"town_center_destroyed"
const REASON_SCORE_TARGET: StringName = &"score_target"
const REASON_TIME_LIMIT: StringName = &"time_limit"
const REASON_SUDDEN_DEATH: StringName = &"sudden_death"
const REASONS: Array[StringName] = [
	REASON_TOWN_CENTER_DESTROYED, REASON_SCORE_TARGET, REASON_TIME_LIMIT, REASON_SUDDEN_DEATH,
]

const DEFAULT_TIME_LIMIT_SECONDS: float = 900.0
const DEFAULT_SCORE_TARGET: float = 600.0
const TIME_WARNING_SECONDS: float = 60.0
const MIN_TIME_LIMIT_SECONDS: float = 5.0
const MAX_TIME_LIMIT_SECONDS: float = 7200.0
const MIN_SCORE_TARGET: float = 1.0
const MAX_SCORE_TARGET: float = 100000.0
const SCORE_EPSILON: float = 0.000001


## Validated match time limit (>0 finite; invalid values fall back to default).
static func sanitize_time_limit(value: Variant) -> float:
	if value is int or value is float:
		var numeric: float = float(value)
		if is_finite(numeric) and numeric > 0.0:
			return clampf(numeric, MIN_TIME_LIMIT_SECONDS, MAX_TIME_LIMIT_SECONDS)
	return DEFAULT_TIME_LIMIT_SECONDS


## Validated score target (>0 finite; invalid values fall back to default).
static func sanitize_score_target(value: Variant) -> float:
	if value is int or value is float:
		var numeric: float = float(value)
		if is_finite(numeric) and numeric > 0.0:
			return clampf(numeric, MIN_SCORE_TARGET, MAX_SCORE_TARGET)
	return DEFAULT_SCORE_TARGET


## Fresh match-clock state for [method step].
static func make_state(time_limit_seconds: float, score_target: float) -> Dictionary:
	return {
		"elapsed_seconds": 0.0,
		"time_limit_seconds": sanitize_time_limit(time_limit_seconds),
		"score_target": sanitize_score_target(score_target),
		"sudden_death": false,
		"warning_emitted": false,
		"finished": false,
		"winner_team_id": 0,
		"reason": &"",
	}


## Remaining match seconds (never negative; 0 while in sudden death/finished).
static func time_remaining(state: Dictionary) -> float:
	if not state.is_empty() and bool(state.get("sudden_death", false)):
		return 0.0
	var limit: float = float(state.get("time_limit_seconds", DEFAULT_TIME_LIMIT_SECONDS))
	var elapsed: float = float(state.get("elapsed_seconds", 0.0))
	return maxf(limit - elapsed, 0.0)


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


## Advances the match clock and resolves victory for one authoritative tick.
## [param state] is the previous clock state (not mutated); [param team_scores]
## maps team id -> accumulated score; [param alive_teams] lists teams with at
## least one active player; [param captured_teams] lists teams that completed a
## site capture during this tick. Returns a new state Dictionary with
## time_warning / time_warning_seconds extra keys.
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
	var elapsed_before: float = float(next.get("elapsed_seconds", 0.0))
	var elapsed_after: float = elapsed_before + delta
	next["elapsed_seconds"] = elapsed_after
	var limit: float = float(next.get("time_limit_seconds", DEFAULT_TIME_LIMIT_SECONDS))
	var sudden_death: bool = bool(next.get("sudden_death", false))
	if (
		not sudden_death and not bool(next.get("warning_emitted", false))
		and limit - elapsed_after <= TIME_WARNING_SECONDS
	):
		next["warning_emitted"] = true
		next["time_warning"] = true
		next["time_warning_seconds"] = maxf(limit - elapsed_after, 0.0)
	var top: Array[int] = top_teams(team_scores, eligible)
	if top.is_empty():
		return next
	var target: float = float(next.get("score_target", DEFAULT_SCORE_TARGET))
	var top_score: float = _score_of(team_scores, top[0])
	if sudden_death:
		var capturer: int = _first_capturing_team(captured_teams, team_scores, eligible)
		if capturer > 0:
			_finish(next, capturer, REASON_SUDDEN_DEATH)
		elif top.size() == 1 and top_score > 0.0:
			_finish(next, top[0], REASON_SUDDEN_DEATH)
		return next
	if top_score + SCORE_EPSILON >= target:
		if top.size() == 1:
			_finish(next, top[0], REASON_SCORE_TARGET)
		else:
			next["sudden_death"] = true
		return next
	if elapsed_after + SCORE_EPSILON >= limit:
		if top.size() == 1:
			_finish(next, top[0], REASON_TIME_LIMIT)
		else:
			next["sudden_death"] = true
	return next


## Marks [param state] finished with [param winner_team_id] and [param reason].
static func _finish(state: Dictionary, winner_team_id: int, reason: StringName) -> void:
	state["finished"] = true
	state["winner_team_id"] = winner_team_id
	state["reason"] = reason


static func _score_of(team_scores: Dictionary, team_id: int) -> float:
	return float(team_scores.get(team_id, team_scores.get(str(team_id), 0.0)))


## Highest-scoring eligible team among [param captured_teams] (ties: lowest id).
static func _first_capturing_team(
	captured_teams: Array[int], team_scores: Dictionary, eligible: Array[int]
) -> int:
	var best_team: int = 0
	var best_score: float = -1.0
	for team_id: int in captured_teams:
		if team_id <= 0 or not eligible.has(team_id):
			continue
		var score: float = _score_of(team_scores, team_id)
		if best_team == 0 or score > best_score + SCORE_EPSILON:
			best_team = team_id
			best_score = score
	return best_team
