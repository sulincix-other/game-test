class_name AiConcessionRules
extends RefCounted
## Pure hopeless-state concession gate for AI seats.
##
## AI may only resign once its position has been unrecoverable for a sustained
## window: no Town Center, no Workers/Colonists, at most one fighter, active
## army power below 15% of the strongest opponent, total banked resources below
## 150, an opponent in the Imperial Age, and the match already past 8:00. The
## caller tracks the 45 s sustain window against authoritative simulation time.

const MIN_MATCH_SECONDS: float = 480.0
const SUSTAIN_SECONDS: float = 45.0
const ARMY_POWER_RATIO: float = 0.15
const MAX_WORKERS: int = 0
const MAX_FIGHTERS: int = 1
const MAX_RESOURCES: int = 149
const MIN_ENEMY_AGE_ORDER: int = 4


## Sum of every banked resource kind in [param resources].
static func resources_total(resources: Dictionary) -> int:
	var total: int = 0
	for raw_key: Variant in resources.keys():
		var value: Variant = resources[raw_key]
		if value is float or value is int:
			total += maxi(int(value), 0)
	return total


## True when [param snapshot] satisfies every sustained hopeless condition.
## Missing keys default to non-hopeless values so partial fixtures never
## trigger an accidental AI resignation.
static func should_begin_hopeless(snapshot: Dictionary) -> bool:
	if float(snapshot.get("match_elapsed", 0.0)) < MIN_MATCH_SECONDS:
		return false
	if bool(snapshot.get("has_town_center", true)):
		return false
	if int(snapshot.get("worker_count", MAX_WORKERS + 1)) > MAX_WORKERS:
		return false
	if int(snapshot.get("fighter_count", MAX_FIGHTERS + 1)) > MAX_FIGHTERS:
		return false
	if int(snapshot.get("enemy_max_age_order", 0)) < MIN_ENEMY_AGE_ORDER:
		return false
	if int(snapshot.get("resources_total", MAX_RESOURCES + 1)) > MAX_RESOURCES:
		return false
	var own_power: float = maxf(float(snapshot.get("own_army_power", 0.0)), 0.0)
	var enemy_power: float = maxf(float(snapshot.get("enemy_army_power", 0.0)), 0.0)
	if enemy_power <= 0.0:
		return own_power <= 0.0
	return own_power < enemy_power * ARMY_POWER_RATIO


## True when [param hopeless_since] (simulation seconds, < 0 = not started)
## has been hopeless for at least [constant SUSTAIN_SECONDS].
static func has_sustained(hopeless_since: float, now_seconds: float) -> bool:
	if hopeless_since < 0.0 or not is_finite(now_seconds):
		return false
	return now_seconds - hopeless_since >= SUSTAIN_SECONDS - 0.0001
