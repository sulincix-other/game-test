class_name MatchCountdownState
extends RefCounted
## Pure countdown logic for pre-match readiness phase (server authoritative).
##
## Tracks the state between all players being ready and the match starting:
## - countdown_seconds: duration of the countdown
## - elapsed_seconds: how much time has passed
## - phase: "waiting" (ready), "counting_down", "finished"
## - finished flag for single-fire events

const DEFAULT_COUNTDOWN_SECONDS: float = 3.0
const MIN_COUNTDOWN_SECONDS: float = 1.0
const MAX_COUNTDOWN_SECONDS: float = 10.0


## Fresh countdown state (all players ready, countdown not yet started).
static func make_state(countdown_seconds: float = DEFAULT_COUNTDOWN_SECONDS) -> Dictionary:
	return {
		"countdown_seconds": sanitize_duration(countdown_seconds),
		"elapsed_seconds": 0.0,
		"phase": &"waiting",
		"finished": false,
	}


## Validates countdown duration in seconds (finite, >= MIN, <= MAX).
static func sanitize_duration(value: Variant) -> float:
	if value is int or value is float:
		var numeric: float = float(value)
		if is_finite(numeric):
			return clampf(numeric, MIN_COUNTDOWN_SECONDS, MAX_COUNTDOWN_SECONDS)
	return DEFAULT_COUNTDOWN_SECONDS


## Remaining seconds until match starts (0.0 when finished or not counting down).
static func remaining_seconds(state: Dictionary) -> float:
	var phase: StringName = StringName(state.get("phase", &"waiting"))
	if phase != &"counting_down":
		return 0.0
	var elapsed: float = float(state.get("elapsed_seconds", 0.0))
	var total: float = float(state.get("countdown_seconds", DEFAULT_COUNTDOWN_SECONDS))
	var remaining: float = maxf(total - elapsed, 0.0)
	return remaining


## True when countdown is active (phase is "counting_down").
static func is_counting_down(state: Dictionary) -> bool:
	var phase: StringName = StringName(state.get("phase", &"waiting"))
	return phase == &"counting_down"


## True when countdown has completed (phase is "finished" or finished flag set).
static func is_finished(state: Dictionary) -> bool:
	return bool(state.get("finished", false))


## Advances countdown by delta seconds. Returns new state; original state is not mutated.
## When all players are ready, begins countdown. When countdown elapses, marks finished.
static func step(state: Dictionary, delta: float, all_players_ready: bool = false) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	
	if bool(next.get("finished", false)):
		return next
	
	if not is_finite(delta) or delta <= 0.0:
		return next
	
	var phase: StringName = StringName(next.get("phase", &"waiting"))
	
	# Transition: when all players ready and not yet counting, start countdown
	if phase == &"waiting" and all_players_ready:
		next["phase"] = &"counting_down"
		phase = &"counting_down"
	
	# If counting down, advance elapsed time
	if phase == &"counting_down":
		var elapsed: float = float(next.get("elapsed_seconds", 0.0)) + delta
		var total: float = float(next.get("countdown_seconds", DEFAULT_COUNTDOWN_SECONDS))
		
		if elapsed >= total:
			next["elapsed_seconds"] = total
			next["phase"] = &"finished"
			next["finished"] = true
		else:
			next["elapsed_seconds"] = elapsed
	
	return next


## Called when any player is no longer ready. Resets countdown back to waiting.
static func reset_on_player_unready(state: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	if bool(next.get("finished", false)):
		return next
	
	next["phase"] = &"waiting"
	next["elapsed_seconds"] = 0.0
	return next
