class_name AiActionMemory
extends RefCounted
## Deterministic anti-repetition/backoff memory for AI intent requests.
## Tracks failure streaks and no-progress attempts per action key; failures
## block the same key for a growing deterministic cooldown while success clears
## it. Also stores rejected building placements and attack-target cooldowns.
## No randomness, no engine nodes, safe to unit test in isolation.

const BASE_BACKOFF_SECONDS: float = 3.0
const MAX_BACKOFF_SECONDS: float = 60.0
const FAILURE_BACKOFF_FACTOR: float = 1.8
const PLACEMENT_REJECT_SECONDS: float = 45.0
const TARGET_NO_PROGRESS_SECONDS: float = 45.0
const TARGET_COOLDOWN_SECONDS: float = 90.0

var _fail_streak: Dictionary = {}
var _blocked_until: Dictionary = {}
var _last_fail_reason: Dictionary = {}
var _total_attempts: Dictionary = {}
var _total_failures: Dictionary = {}
var _placement_rejected: Dictionary = {}
var _target_cooldown: Dictionary = {}
var _target_progress: Dictionary = {}


func reset() -> void:
	_fail_streak.clear()
	_blocked_until.clear()
	_last_fail_reason.clear()
	_total_attempts.clear()
	_total_failures.clear()
	_placement_rejected.clear()
	_target_cooldown.clear()
	_target_progress.clear()


func is_blocked(key: String, now: float) -> bool:
	return now < float(_blocked_until.get(key, -1.0))


func record_attempt(key: String) -> void:
	_total_attempts[key] = int(_total_attempts.get(key, 0)) + 1


func record_success(key: String) -> void:
	_total_attempts[key] = int(_total_attempts.get(key, 0)) + 1
	_fail_streak.erase(key)
	_blocked_until.erase(key)
	_last_fail_reason.erase(key)


func record_failure(key: String, now: float, reason: String = &"") -> float:
	_total_attempts[key] = int(_total_attempts.get(key, 0)) + 1
	_total_failures[key] = int(_total_failures.get(key, 0)) + 1
	var streak: int = int(_fail_streak.get(key, 0)) + 1
	_fail_streak[key] = streak
	var cooldown: float = minf(
		BASE_BACKOFF_SECONDS * pow(FAILURE_BACKOFF_FACTOR, float(streak - 1)),
		MAX_BACKOFF_SECONDS
	)
	_blocked_until[key] = now + cooldown
	_last_fail_reason[key] = reason
	return cooldown


func fail_streak(key: String) -> int:
	return int(_fail_streak.get(key, 0))


func last_fail_reason(key: String) -> String:
	return String(_last_fail_reason.get(key, ""))


func total_attempts(key: String) -> int:
	return int(_total_attempts.get(key, 0))


func total_failures(key: String) -> int:
	return int(_total_failures.get(key, 0))


## Records a rejected building placement so the planner skips that cell first.
func record_placement_rejected(building_id: StringName, snapped_position: Vector3, now: float) -> void:
	var id: String = String(building_id)
	if not _placement_rejected.has(id):
		_placement_rejected[id] = {}
	(_placement_rejected[id] as Dictionary)[_cell_key(snapped_position)] = now + PLACEMENT_REJECT_SECONDS


func is_placement_rejected(building_id: StringName, snapped_position: Vector3, now: float) -> bool:
	var id: String = String(building_id)
	var bucket: Variant = _placement_rejected.get(id)
	if not (bucket is Dictionary):
		return false
	var expires: float = float((bucket as Dictionary).get(_cell_key(snapped_position), -1.0))
	return now < expires


func clear_rejected_placements(building_id: StringName) -> void:
	_placement_rejected.erase(String(building_id))


func rejected_count(building_id: StringName) -> int:
	var bucket: Variant = _placement_rejected.get(String(building_id))
	return (bucket as Dictionary).size() if bucket is Dictionary else 0


func _cell_key(position: Vector3) -> String:
	return "%.1f,%.1f" % [snappedf(position.x, 0.5), snappedf(position.z, 0.5)]


## Tracks damage progress against an attack target. If the target's health has
## not dropped meaningfully within [param no_progress_seconds], returns true
## and starts a target cooldown so the AI picks another target instead of
## feeding squads into the same too-tough structure forever.
func update_target_progress(
	target_id: int, health_ratio: float, now: float, no_progress_seconds: float = TARGET_NO_PROGRESS_SECONDS
) -> bool:
	if target_id <= 0:
		return false
	var key: String = str(target_id)
	var entry: Variant = _target_progress.get(key)
	if not (entry is Dictionary):
		_target_progress[key] = {"first_time": now, "best_ratio": health_ratio}
		return false
	var data: Dictionary = entry as Dictionary
	var best: float = float(data.get("best_ratio", health_ratio))
	if health_ratio < best - 0.02 or health_ratio <= 0.0:
		data["best_ratio"] = minf(best, health_ratio)
		data["first_time"] = now
		return false
	if now - float(data.get("first_time", now)) >= no_progress_seconds:
		cooldown_target(target_id, now, TARGET_COOLDOWN_SECONDS)
		_target_progress.erase(key)
		return true
	return false


func cooldown_target(target_id: int, now: float, seconds: float = TARGET_COOLDOWN_SECONDS) -> void:
	if target_id <= 0:
		return
	_target_cooldown[str(target_id)] = now + maxf(seconds, 0.0)


func is_target_cooled_down(target_id: int, now: float) -> bool:
	return now < float(_target_cooldown.get(str(target_id), -1.0))


func clear_target(target_id: int) -> void:
	_target_progress.erase(str(target_id))


func target_cooldown_remaining(target_id: int, now: float) -> float:
	return maxf(float(_target_cooldown.get(str(target_id), 0.0)) - now, 0.0)


func blocked_key_count(now: float) -> int:
	var count: int = 0
	for key: Variant in _blocked_until.keys():
		if now < float(_blocked_until[key]):
			count += 1
	return count


func failure_summary() -> Dictionary:
	var summary: Dictionary = {}
	for key: Variant in _total_attempts.keys():
		var attempts: int = int(_total_attempts[key])
		var failures: int = int(_total_failures.get(key, 0))
		if failures > 0:
			summary[str(key)] = {"attempts": attempts, "failures": failures, "streak": fail_streak(str(key))}
	return summary
