class_name AiAntiStallRules
extends RefCounted
## Pure deterministic anti-stall policy helpers for late FFA matches.
## No scene tree, world mutation or randomness: identical inputs return the
## same thresholds/scores, keeping live AI decisions replay-deterministic.

const IDLE_ARMY_MIN_ELAPSED: float = 540.0
const IDLE_ARMY_TIMEOUT_SECONDS: float = 15.0
const FFA_TARGET_SCORING_MIN_ELAPSED: float = 540.0
const FFA_TARGET_RESERVATION_SECONDS: float = 30.0
const LATE_FORCE_STEP_1_SECONDS: float = 720.0
const LATE_FORCE_STEP_2_SECONDS: float = 780.0
const MUSTER_COMMIT_TIMEOUT_SECONDS: float = 20.0
const SITE_CRISIS_SUPPRESS_SECONDS: float = 600.0
const LARGE_MATCH_LATE_PUSH_SECONDS: float = 510.0
const DEFAULT_LATE_PUSH_SECONDS: float = 600.0


## True when an idle combat unit has waited long enough after the 9:00 mark
## and is not exempt because home is being defended or the army is retreating.
static func should_force_idle_army(
	elapsed: float,
	idle_since: float,
	home_defending: bool = false,
	retreating: bool = false
) -> bool:
	if home_defending or retreating:
		return false
	if not is_finite(elapsed) or not is_finite(idle_since):
		return false
	if elapsed < IDLE_ARMY_MIN_ELAPSED:
		return false
	return elapsed - idle_since >= IDLE_ARMY_TIMEOUT_SECONDS


## Late-push minimum force steps down after 12:00 and 13:00 so small surviving
## FFA squads still commit instead of idling below a static threshold.
static func late_attack_min_force(base_force: int, elapsed: float) -> int:
	var force: int = maxi(base_force, 1)
	if not is_finite(elapsed):
		return force
	if elapsed >= LATE_FORCE_STEP_2_SECONDS:
		return 1
	if elapsed >= LATE_FORCE_STEP_1_SECONDS:
		return maxi(force - 1, 1)
	return force


## Deterministic FFA target score (higher is better): 45% closeness,
## 35% enemy weakness vs own army size, 20% Town Center priority plus a small
## focus bonus when multiple attackers already pressure the same target.
static func ffa_target_score(
	distance: float,
	own_army_count: int,
	enemy_army_count: int,
	has_town_center: bool,
	attackers: int = 0
) -> float:
	var safe_distance: float = maxf(distance, 0.0) if is_finite(distance) else 10000.0
	var distance_score: float = 1.0 / (1.0 + safe_distance / 60.0)
	var own_count: float = float(maxi(own_army_count, 0))
	var enemy_count: float = float(maxi(enemy_army_count, 0))
	var weakness_score: float = clampf(
		1.0 - enemy_count / maxf(own_count, 1.0), 0.0, 1.0
	)
	var tc_score: float = 1.0 if has_town_center else 0.0
	var focus_score: float = clampf(float(attackers) * 0.5, 0.0, 1.0)
	return 0.45 * distance_score + 0.35 * weakness_score + 0.20 * tc_score + 0.05 * focus_score


## True while a previously selected FFA Town Center reservation is still
## active (prevents target thrash between equally scored bases).
static func should_keep_reserved_target(
	elapsed: float, reserved_id: int, reserved_until: float
) -> bool:
	if reserved_id <= 0 or not is_finite(elapsed) or not is_finite(reserved_until):
		return false
	return elapsed >= FFA_TARGET_SCORING_MIN_ELAPSED and elapsed <= reserved_until


## 5+ player matches start the resolution push at 9:00 instead of 10:00 so
## eight-way FFA matches finish inside the 9-13 minute target band.
static func late_push_seconds(active_players: int) -> float:
	if active_players >= 5:
		return LARGE_MATCH_LATE_PUSH_SECONDS
	return DEFAULT_LATE_PUSH_SECONDS


## During the 10:00+ late push (or pure-combat reveal) site-crisis detours are
## suppressed so armies keep marching on enemy Town Centers instead of being
## pulled away from the closing attack.
static func should_suppress_site_crisis(
	elapsed: float, pure_reveal: bool, late_push: bool = false
) -> bool:
	if pure_reveal or late_push:
		return true
	return is_finite(elapsed) and elapsed >= SITE_CRISIS_SUPPRESS_SECONDS
