class_name SkirmishAiManager
extends RefCounted
## Central deterministic time-slicing scheduler for all AI nations in a match.
##
## Owned by [SkirmishWorld]; replaces the old "loop every AI controller and let
## each run a heavy stage on the same tick" pattern. Every live simulation tick
## all AI timers still advance by [param delta], but only a bounded number of
## decision stages (and route plans) may execute across the whole match. The
## controller order rotates deterministically each tick so every nation gets
## fair turns while an 8-player match stays inside the frame budget.
##
## Coarse steps (delta >= pipeline threshold, used by tests and fast-forward)
## remain synchronous and equivalent to legacy behavior.

const DecisionSchedulerScript = preload("res://scripts/ai/ai2_decision_scheduler.gd")

var _world: SkirmishWorld = null
var _controllers: Dictionary = {}
## Sorted controller ids cached at configure (controller set only changes there).
var _sorted_ids: Array[int] = []
var _runtime_config: AiRuntimeConfig = null
## Deterministic round-robin cursor over sorted AI controller ids.
var _rotation: int = 0
## Ticks processed since the last configure/reset (diagnostics/tests).
var _tick_index: int = 0


func configure(
	world: SkirmishWorld,
	controllers: Dictionary,
	config: AiRuntimeConfig
) -> void:
	_world = world
	_controllers = controllers
	_refresh_sorted_ids()
	set_runtime_config(config)
	reset()


func set_runtime_config(config: AiRuntimeConfig) -> void:
	_runtime_config = config if config != null else AiRuntimeConfig.new()
	_runtime_config = _runtime_config.sanitized_copy() if _runtime_config != null else AiRuntimeConfig.new()


func get_runtime_config() -> AiRuntimeConfig:
	if _runtime_config == null:
		_runtime_config = AiRuntimeConfig.new()
	return _runtime_config


func reset() -> void:
	_rotation = 0
	_tick_index = 0


func get_tick_index() -> int:
	return _tick_index


## Advances every AI nation by [param delta]. Called once per installed world tick.
func advance(delta: float) -> void:
	if _world == null or _controllers.is_empty() or delta <= 0.0 or not is_finite(delta):
		return
	if not _world.is_match_started() or _world.is_match_over():
		return
	if _sorted_ids.size() != _controllers.size():
		_refresh_sorted_ids()
	var ids: Array[int] = _sorted_ids
	if ids.is_empty():
		return
	var config: AiRuntimeConfig = get_runtime_config()
	# Coarse steps keep the legacy synchronous whole-decision behavior (tests,
	# fast-forward, loading). Only live fixed ticks are time-sliced.
	if delta >= DecisionSchedulerScript.PIPELINE_MAX_DELTA:
		for ai_id: int in ids:
			if _world.is_match_over():
				break
			var controller: SkirmishAiController = _controllers.get(ai_id) as SkirmishAiController
			if controller != null:
				controller.advance(delta)
		_tick_index += 1
		return
	var count: int = ids.size()
	var start: int = posmod(_rotation, count)
	_rotation = (start + 1) % count
	_tick_index += 1
	var remaining_stages: int = maxi(config.max_ai_stages_per_tick, 1)
	for offset: int in range(count):
		if _world.is_match_over() or not _world._is_match_live():
			break
		var ai_id: int = ids[(start + offset) % count]
		var controller: SkirmishAiController = _controllers.get(ai_id) as SkirmishAiController
		if controller == null:
			continue
		# Every controller still receives delta so its timers/debris decay stay
		# accurate; only `remaining_stages` controllers may execute a stage.
		var used: int = controller.advance_budgeted(delta, remaining_stages)
		remaining_stages = maxi(remaining_stages - used, 0)


func _refresh_sorted_ids() -> void:
	_sorted_ids.clear()
	for raw_id: Variant in _controllers.keys():
		_sorted_ids.append(int(raw_id))
	_sorted_ids.sort()
