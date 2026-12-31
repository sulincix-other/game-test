class_name WorkerEfficiencyRules
extends RefCounted
## Worker efficiency degradation system with fatigue mechanics.
##
## Tracks per-worker sustained work time and applies a linear efficiency
## multiplier that decreases over time, encouraging task switching and
## worker rotation. Efficiency is recovered when a worker idles or switches
## tasks. This prevents single-worker spam from trivializing resource gathering.

## Minimum efficiency multiplier (at max fatigue); never drops below this.
const MIN_EFFICIENCY: float = 0.65

## Maximum efficiency multiplier; baseline full rate.
const MAX_EFFICIENCY: float = 1.0

## Time (seconds) of continuous same-task work before efficiency starts degrading.
const FATIGUE_ONSET_SECONDS: float = 15.0

## Time (seconds) of continuous work for max fatigue (efficiency = MIN_EFFICIENCY).
const FATIGUE_MAX_SECONDS: float = 60.0

## Idle/task-change recovery per second (recovers to MAX_EFFICIENCY).
const RECOVERY_PER_SECOND: float = 0.05

## Task names that reset fatigue accumulation when switched.
const FATIGUE_TASK_RESET: Array[StringName] = [
	SkirmishUnitEntity.TASK_IDLE,
	SkirmishUnitEntity.TASK_MOVE,
	SkirmishUnitEntity.TASK_ATTACK,
]


## Per-worker state split into flat dictionaries: hot ticks read/write two
## entries without allocating a nested state dictionary per worker per tick.
var _worker_last_task: Dictionary = {}
var _worker_fatigue_time: Dictionary = {}


## Advances fatigue for a worker during a tick, returning the efficiency multiplier.
## Call once per worker per tick during gather/build/repair operations.
func tick_worker_efficiency(worker_id: int, delta: float, current_task: StringName) -> float:
	if worker_id <= 0 or not current_task:
		return MAX_EFFICIENCY

	var last_task: StringName = _worker_last_task.get(worker_id, &"") as StringName
	var fatigue_time: float = float(_worker_fatigue_time.get(worker_id, 0.0))

	# Task changed or idle: reset fatigue clock.
	if last_task != current_task and (
		current_task == SkirmishUnitEntity.TASK_IDLE
		or current_task == SkirmishUnitEntity.TASK_MOVE
		or current_task == SkirmishUnitEntity.TASK_ATTACK
	):
		fatigue_time = 0.0
	# Same task: advance fatigue clock.
	elif last_task == current_task:
		fatigue_time += delta
	# Task changed but not to an idle state: continue/reset based on fatigue stage.
	else:
		# Different work task: treat as a different work type (no reset).
		if fatigue_time <= FATIGUE_ONSET_SECONDS:
			fatigue_time = 0.0  # Early fatigue reset on task switch during onset.
		else:
			fatigue_time = maxf(0.0, fatigue_time - RECOVERY_PER_SECOND * delta)

	_worker_last_task[worker_id] = current_task
	_worker_fatigue_time[worker_id] = fatigue_time

	# Calculate efficiency from fatigue_time.
	return _calculate_efficiency_from_fatigue(fatigue_time)


## Resets fatigue state for a worker (e.g., on death, capture, conversion).
func reset_worker_fatigue(worker_id: int) -> void:
	_worker_last_task.erase(worker_id)
	_worker_fatigue_time.erase(worker_id)


## Returns current fatigue state for a worker (for debug/telemetry).
func get_worker_fatigue_state(worker_id: int) -> Dictionary:
	var fatigue_time: float = float(_worker_fatigue_time.get(worker_id, 0.0))
	return {
		"fatigue_time": fatigue_time,
		"efficiency": _calculate_efficiency_from_fatigue(fatigue_time),
	}


## Pure function: converts fatigue_time (seconds) to efficiency multiplier [MIN_EFFICIENCY, MAX_EFFICIENCY].
static func _calculate_efficiency_from_fatigue(fatigue_time: float) -> float:
	if fatigue_time <= FATIGUE_ONSET_SECONDS:
		return MAX_EFFICIENCY

	# Linear interpolation from onset to max.
	var fatigue_progress: float = (fatigue_time - FATIGUE_ONSET_SECONDS) / (FATIGUE_MAX_SECONDS - FATIGUE_ONSET_SECONDS)
	var clamped: float = clampf(fatigue_progress, 0.0, 1.0)
	return lerpf(MAX_EFFICIENCY, MIN_EFFICIENCY, clamped)


## Clears all cached state (e.g., on match restart).
func reset_all_state() -> void:
	_worker_last_task.clear()
	_worker_fatigue_time.clear()
