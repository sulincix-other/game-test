extends RefCounted
## Deterministic minimum-interval cooldown gate for AI scan requests.
##
## Several AI actions rescan the world on every decision (home threat, building
## placement rings/auras, asset maintenance). Each scan key gets a next-allowed
## simulation timestamp; [method try_begin] fails until that time passes so a
## repeated request can never rescan more often than the configured minimum
## duration. Uses only AI simulation time (never wall clock), so decisions stay
## deterministic and safe for headless tests/probes.

const NEVER: float = -1.0e20
## Tolerance so fixed-tick accumulation (e.g. 30 x 1/30 s) still crosses the
## exact cooldown boundary at the intended decision tick.
const TIME_EPSILON: float = 1.0e-6

var _next_allowed: Dictionary = {}
var _last_run: Dictionary = {}
var _run_counts: Dictionary = {}


func reset() -> void:
	_next_allowed.clear()
	_last_run.clear()
	_run_counts.clear()


## True when [param key] may scan again at simulation time [param now].
func is_ready(key: String, now: float) -> bool:
	return now + TIME_EPSILON >= float(_next_allowed.get(key, NEVER))


## Seconds left before [param key] may scan again (0 when ready).
func remaining(key: String, now: float) -> float:
	return maxf(float(_next_allowed.get(key, NEVER)) - now, 0.0)


## Acquires the scan slot when ready, starts the cooldown and returns true.
## Returns false (without modifying state) when the minimum interval has not
## elapsed yet, so the caller must reuse its cached result or skip the scan.
func try_begin(key: String, now: float, min_interval: float) -> bool:
	if not is_ready(key, now):
		return false
	record_run(key, now, min_interval)
	return true


## Unconditionally records a completed/forced scan and starts the cooldown.
func record_run(key: String, now: float, min_interval: float) -> void:
	var interval: float = maxf(min_interval, 0.0) if is_finite(min_interval) else 0.0
	_last_run[key] = now
	_next_allowed[key] = now + interval
	_run_counts[key] = int(_run_counts.get(key, 0)) + 1


## Extends the current cooldown without counting a scan (failed-scan backoff).
func extend(key: String, now: float, cooldown: float) -> void:
	if not is_finite(now) or not is_finite(cooldown) or cooldown <= 0.0:
		return
	var until: float = now + cooldown
	if until > float(_next_allowed.get(key, NEVER)):
		_next_allowed[key] = until


func last_run(key: String) -> float:
	return float(_last_run.get(key, NEVER))


func run_count(key: String) -> int:
	return int(_run_counts.get(key, 0))
