class_name World3DemolitionService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (worker demolition lifecycle).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


# --- Worker demolition of neutral natural bridges/ditches ---------------------

const DEMOLISH_WORK_MULTIPLIER: float = 1.0
const DEMOLISH_MIN_WORK_SECONDS: float = 0.5


func _is_demolishable_building(building: BuildingEntity) -> bool:
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return false
	if not building.is_constructed() or building.owner_player_id != 0:
		return false
	if not building.is_natural_feature() or building.definition == null:
		return false
	return building.definition.is_bridge or building.definition.is_ditch


func _demolish_work_required(building: BuildingEntity) -> float:
	if building == null or building.definition == null:
		return DEMOLISH_MIN_WORK_SECONDS
	return maxf(
		building.definition.build_time_seconds * DEMOLISH_WORK_MULTIPLIER,
		DEMOLISH_MIN_WORK_SECONDS
	)


func _is_worker_demolish_reachable(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	if unit == null or not is_instance_valid(unit) or building == null or not is_instance_valid(building):
		return false
	var obb: Dictionary = _world.get_building_obb(building)
	var point := Vector2(unit.global_position.x, unit.global_position.z)
	# Workers hammer from outside the footprint edge (never on the deck/fill).
	if FootprintCollision.point_in_obb(obb, point, 0.02):
		return false
	return FootprintCollision.distance_to_point(obb, point) <= SkirmishWorld.DEMOLISH_REACH_MARGIN


func _validate_demolish_workers(player_id: int, worker_ids: Array[int]) -> Dictionary:
	if worker_ids.is_empty():
		return {"ok": false, "reason": &"no_worker"}
	var workers: Array[SkirmishUnitEntity] = []
	for raw_id: int in worker_ids:
		var unit: SkirmishUnitEntity = _world.get_unit_by_id(raw_id)
		if (
			unit == null or not is_instance_valid(unit) or not unit.is_alive()
			or unit.owner_player_id != player_id or not unit.is_worker()
		):
			return {"ok": false, "reason": &"invalid_worker"}
		if unit.is_naval() or (unit.definition != null and unit.definition.is_naval()):
			return {"ok": false, "reason": &"no_land_worker"}
		if not workers.has(unit):
			workers.append(unit)
	workers.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	return {"ok": true, "reason": &"ok", "workers": workers}


func _demolish_feedback_message(reason: StringName, building_name: String = "") -> String:
	var label: String = building_name if not building_name.is_empty() else "target"
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Unknown player."
		&"target_lost", &"not_found":
			return "That bridge or ditch is no longer there."
		&"not_constructed":
			return "That bridge or ditch is still under construction."
		&"not_demolishable":
			return "Only completed neutral wooden bridges and ditches can be dismantled."
		&"no_worker":
			return "Select at least one land Worker to dismantle."
		&"no_land_worker":
			return "Ships cannot dismantle bridges or ditches."
		&"invalid_worker":
			return "Only your own living land Workers can dismantle."
		&"demolish_in_progress":
			return "%s is already being dismantled." % label
	return "Cannot dismantle %s." % label


func can_demolish_building(player_id: int, building_entity_id: int) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return {"ok": false, "reason": &"target_lost"}
	if building.definition == null or not (building.definition.is_bridge or building.definition.is_ditch):
		return {"ok": false, "reason": &"not_demolishable"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if building.owner_player_id != 0 or not building.is_natural_feature():
		return {"ok": false, "reason": &"not_demolishable"}
	return {"ok": true, "reason": &"ok"}


func get_demolish_info(building_entity_id: int, player_id: int = 0) -> Dictionary:
	var validation: Dictionary = can_demolish_building(player_id, building_entity_id)
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_alive() or building.definition == null:
		return {
			"ok": false, "reason": validation.get("reason", &"target_lost") as StringName,
			"building_entity_id": building_entity_id, "building_id": &"", "name": "",
			"is_bridge": false, "is_ditch": false, "duration_seconds": 0.0,
			"progress": 0.0, "remaining_seconds": 0.0, "demolishing": false, "worker_count": 0,
		}
	var state: Dictionary = _prune_demolish_state(building_entity_id)
	var required: float = float(state.get("required", _demolish_work_required(building)))
	var progress_work: float = clampf(float(state.get("progress", 0.0)), 0.0, maxf(required, 0.001))
	var workers_raw: Variant = state.get("workers", [])
	var worker_count: int = (workers_raw as Array).size() if workers_raw is Array else 0
	return {
		"ok": bool(validation.get("ok", false)),
		"reason": validation.get("reason", &"not_demolishable") as StringName,
		"building_entity_id": building_entity_id,
		"building_id": building.definition.building_id,
		"name": building.get_display_name(),
		"is_bridge": building.definition.is_bridge,
		"is_ditch": building.definition.is_ditch,
		"duration_seconds": required,
		"progress": clampf(progress_work / maxf(required, 0.001), 0.0, 1.0),
		"remaining_seconds": maxf(required - progress_work, 0.0),
		"demolishing": worker_count > 0 and not state.is_empty(),
		"worker_count": worker_count,
	}


func request_demolish(
	player_id: int, worker_ids: Array[int], building_entity_id: int
) -> Dictionary:
	var validation: Dictionary = can_demolish_building(player_id, building_entity_id)
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var building_name: String = building.get_display_name() if building != null and is_instance_valid(building) else ""
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation.get("reason", &"not_demolishable") as StringName
		_world._emit_feedback(player_id, _demolish_feedback_message(reason, building_name), true)
		return {"ok": false, "reason": reason}
	if building == null or building.definition == null:
		_world._emit_feedback(player_id, _demolish_feedback_message(&"target_lost"), true)
		return {"ok": false, "reason": &"target_lost"}
	var worker_check: Dictionary = _validate_demolish_workers(player_id, worker_ids)
	if not bool(worker_check.get("ok", false)):
		var worker_reason: StringName = worker_check.get("reason", &"no_worker") as StringName
		_world._emit_feedback(player_id, _demolish_feedback_message(worker_reason), true)
		return {"ok": false, "reason": worker_reason}
	var workers: Array = worker_check.get("workers", []) as Array
	var existing: Dictionary = _prune_demolish_state(building_entity_id)
	var newly_started: bool = existing.is_empty()
	var state: Dictionary = existing if not newly_started else {
		"workers": [] as Array[int], "progress": 0.0,
		"required": _demolish_work_required(building), "last_player_id": player_id,
	}
	state["last_player_id"] = player_id
	var active_workers: Array = state.get("workers", []) as Array
	var assigned_ids: Array[int] = []
	var added_count: int = 0
	for raw_worker: Variant in workers:
		var worker: SkirmishUnitEntity = raw_worker as SkirmishUnitEntity
		if worker == null or not is_instance_valid(worker) or not worker.is_alive():
			continue
		var worker_id: int = worker.entity_id
		assigned_ids.append(worker_id)
		if active_workers.has(worker_id):
			continue
		_detach_worker_from_demolitions(worker_id, &"reassigned", building_entity_id)
		_world._cancel_conversion_for_order(worker)
		_world._clear_auto_attack(worker_id)
		_world._clear_command_layer(worker_id)
		_world._drop_carried_sheep(worker)
		_world._worker_service.assign_demolish(worker, building)
		active_workers.append(worker_id)
		added_count += 1
	if active_workers.is_empty():
		_world._emit_feedback(player_id, _demolish_feedback_message(&"no_worker"), true)
		return {"ok": false, "reason": &"no_worker"}
	active_workers.sort()
	state["workers"] = active_workers
	_world._demolish_states[building_entity_id] = state
	if newly_started or added_count > 0:
		_world.building_demolish_started.emit(building_entity_id, assigned_ids.duplicate())
		var started_message: String = (
			"Dismantling %s." % building_name if newly_started
			else "Workers joining dismantle of %s." % building_name
		)
		_world._emit_feedback(player_id, started_message, false)
	var required_work: float = float(state.get("required", _demolish_work_required(building)))
	return {
		"ok": true, "reason": &"ok", "building_entity_id": building_entity_id,
		"building_id": building.definition.building_id, "name": building_name,
		"assigned_workers": assigned_ids, "added_workers": added_count,
		"progress": clampf(float(state.get("progress", 0.0)) / maxf(required_work, 0.001), 0.0, 1.0),
		"required": required_work,
	}


func _prune_demolish_state(building_entity_id: int) -> Dictionary:
	var raw: Variant = _world._demolish_states.get(building_entity_id)
	if not (raw is Dictionary):
		return {}
	var state: Dictionary = raw as Dictionary
	var active: Array[int] = []
	var raw_workers: Variant = state.get("workers", [])
	if raw_workers is Array:
		for raw_id: Variant in raw_workers as Array:
			var worker_id: int = int(raw_id)
			var unit: SkirmishUnitEntity = _world.get_unit_by_id(worker_id)
			if (
				unit != null and is_instance_valid(unit) and unit.is_alive()
				and unit.get_worker_task() == SkirmishUnitEntity.TASK_DEMOLISH
				and unit.get_task_target_id() == building_entity_id
				and not active.has(worker_id)
			):
				active.append(worker_id)
	if active.is_empty():
		_world._demolish_states.erase(building_entity_id)
		return {}
	active.sort()
	state["workers"] = active
	return state


func prune_demolition_states() -> void:
	if _world._demolish_states.is_empty():
		return
	for raw_id: Variant in _world._demolish_states.keys():
		var building_entity_id: int = int(raw_id)
		var raw: Variant = _world._demolish_states.get(building_entity_id)
		var before_workers: Array = (
			(raw as Dictionary).get("workers", []) as Array if raw is Dictionary else []
		)
		var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
		if building == null or not _is_demolishable_building(building):
			_stop_demolish_crew_of(building_entity_id, true, &"target_lost")
			continue
		var state: Dictionary = _prune_demolish_state(building_entity_id)
		if not state.is_empty():
			continue
		if not before_workers.is_empty():
			_world.building_demolish_stopped.emit(building_entity_id, &"interrupted")
		var last_player_id: int = int((raw as Dictionary).get("last_player_id", 0)) if raw is Dictionary else 0
		if last_player_id > 0:
			_world._emit_feedback(last_player_id, "Dismantling stopped: no Workers remain.", true)


func _stop_demolish_crew_of(
	building_entity_id: int, emit_stop: bool, reason: StringName = &"building_removed"
) -> void:
	var raw: Variant = _world._demolish_states.get(building_entity_id)
	if not (raw is Dictionary):
		return
	var state: Dictionary = raw as Dictionary
	_world._demolish_states.erase(building_entity_id)
	var raw_workers: Variant = state.get("workers", [])
	if raw_workers is Array:
		for raw_id: Variant in raw_workers as Array:
			var unit: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_id))
			if (
				unit != null and is_instance_valid(unit) and unit.is_alive()
				and unit.get_worker_task() == SkirmishUnitEntity.TASK_DEMOLISH
				and unit.get_task_target_id() == building_entity_id
			):
				unit.order_stop()
	if emit_stop:
		_world.building_demolish_stopped.emit(building_entity_id, reason)
	var last_player_id: int = int(state.get("last_player_id", 0))
	if reason != &"completed" and last_player_id > 0:
		_world._emit_feedback(last_player_id, "Dismantling stopped: target lost.", true)


func _detach_worker_from_demolitions(
	worker_id: int, reason: StringName, except_building_entity_id: int = 0
) -> void:
	if _world._demolish_states.is_empty():
		return
	for raw_building_id: Variant in _world._demolish_states.keys():
		var building_entity_id: int = int(raw_building_id)
		if building_entity_id == except_building_entity_id:
			continue
		var state: Dictionary = _world._demolish_states[building_entity_id] as Dictionary
		var raw_workers: Variant = state.get("workers", [])
		if not (raw_workers is Array):
			_world._demolish_states.erase(building_entity_id)
			continue
		var workers: Array = raw_workers as Array
		if not workers.has(worker_id):
			continue
		while workers.has(worker_id):
			workers.erase(worker_id)
		if workers.is_empty():
			_world._demolish_states.erase(building_entity_id)
			_world.building_demolish_stopped.emit(building_entity_id, reason)
			var last_player_id: int = int(state.get("last_player_id", 0))
			if last_player_id > 0:
				_world._emit_feedback(
					last_player_id, "Dismantling stopped: no Workers remain.", true
				)


func can_continue_demolish(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return false
	if not unit.is_worker() or unit.is_naval():
		return false
	if not _is_demolishable_building(building):
		return false
	if unit.get_worker_task() != SkirmishUnitEntity.TASK_DEMOLISH:
		return false
	if unit.get_task_target_id() != building.entity_id:
		return false
	var state: Dictionary = _prune_demolish_state(building.entity_id)
	if state.is_empty():
		return false
	var workers: Variant = state.get("workers", [])
	return workers is Array and (workers as Array).has(unit.entity_id)


func apply_demolish_work(unit: SkirmishUnitEntity, building: BuildingEntity, delta: float) -> void:
	if not can_continue_demolish(unit, building):
		return
	if not _is_worker_demolish_reachable(unit, building):
		return
	if delta <= 0.0 or not is_finite(delta):
		return
	var raw_state: Variant = _world._demolish_states.get(building.entity_id)
	if not (raw_state is Dictionary):
		return
	var state: Dictionary = raw_state as Dictionary
	var required: float = maxf(float(state.get("required", _demolish_work_required(building))), 0.001)
	var progress: float = maxf(float(state.get("progress", 0.0)), 0.0)
	if progress >= required - 0.0001:
		_finish_demolish(building)
		return
	var work: float = maxf(unit.get_effective_build_power(), 0.0) * delta
	if work <= 0.0:
		return
	var next_progress: float = minf(progress + work, required)
	state["progress"] = next_progress
	_world.building_demolish_progress.emit(
		building.entity_id, clampf(next_progress / required, 0.0, 1.0)
	)
	if next_progress >= required - 0.0001:
		_finish_demolish(building)


func _finish_demolish(building: BuildingEntity) -> void:
	if building == null or not is_instance_valid(building):
		return
	var building_entity_id: int = building.entity_id
	var raw_state: Variant = _world._demolish_states.get(building_entity_id)
	_world._demolish_states.erase(building_entity_id)
	var notify_players: Array[int] = []
	var worker_snapshot: Array = []
	if raw_state is Dictionary:
		var state: Dictionary = raw_state as Dictionary
		worker_snapshot = state.get("workers", []) as Array
		for raw_id: Variant in worker_snapshot:
			var unit: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_id))
			if unit != null and is_instance_valid(unit) and unit.is_alive():
				if not notify_players.has(unit.owner_player_id):
					notify_players.append(unit.owner_player_id)
	for raw_id: Variant in worker_snapshot:
		var worker: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_id))
		if (
			worker != null and is_instance_valid(worker) and worker.is_alive()
			and worker.get_worker_task() == SkirmishUnitEntity.TASK_DEMOLISH
			and worker.get_task_target_id() == building_entity_id
		):
			worker.order_stop()
	var building_name: String = building.get_display_name()
	for player_id: int in notify_players:
		_world._emit_feedback(player_id, "%s dismantled." % building_name, false)
	_world.building_demolish_completed.emit(building_entity_id)
	# Reuse the existing authoritative death/cleanup path (routes, collision
	# blockers, ditch water fill, bridge relocation, selection, entity_removed).
	var state: UnitState = building.get_state()
	if state != null and state.is_alive():
		_world._invalidate_routes()
		state.apply_damage(building.get_health() + 1.0)


func is_building_being_demolished(building_entity_id: int) -> bool:
	return not _prune_demolish_state(building_entity_id).is_empty()


func get_demolish_progress(building_entity_id: int) -> float:
	var state: Dictionary = _prune_demolish_state(building_entity_id)
	if state.is_empty():
		return 0.0
	var required: float = maxf(float(state.get("required", 0.001)), 0.001)
	return clampf(float(state.get("progress", 0.0)) / required, 0.0, 1.0)


func get_demolish_workers(building_entity_id: int) -> Array[int]:
	var state: Dictionary = _prune_demolish_state(building_entity_id)
	var result: Array[int] = []
	var raw_workers: Variant = state.get("workers", [])
	if raw_workers is Array:
		for raw_id: Variant in raw_workers as Array:
			result.append(int(raw_id))
	result.sort()
	return result


func get_demolish_summary(player_id: int) -> Dictionary:
	if _world._demolish_states.is_empty():
		return {"active": false}
	var ids: Array = _world._demolish_states.keys()
	ids.sort()
	for raw_id: Variant in ids:
		var building_entity_id: int = int(raw_id)
		var state: Dictionary = _prune_demolish_state(building_entity_id)
		if state.is_empty():
			continue
		var involves_player: bool = false
		var workers_raw: Variant = state.get("workers", [])
		if workers_raw is Array:
			for raw_worker: Variant in workers_raw as Array:
				var unit: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_worker))
				if unit != null and is_instance_valid(unit) and unit.owner_player_id == player_id:
					involves_player = true
					break
		if not involves_player:
			continue
		var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
		if building == null or not _is_demolishable_building(building):
			continue
		var info: Dictionary = get_demolish_info(building_entity_id, player_id)
		return {
			"active": true,
			"building_entity_id": building_entity_id,
			"building_id": info.get("building_id", &""),
			"name": info.get("name", "Bridge or ditch"),
			"is_bridge": bool(info.get("is_bridge", false)),
			"is_ditch": bool(info.get("is_ditch", false)),
			"progress": float(info.get("progress", 0.0)),
			"remaining_seconds": float(info.get("remaining_seconds", 0.0)),
			"worker_count": int(info.get("worker_count", 0)),
		}
	return {"active": false}


func get_demolishable_building_ids() -> Array[int]:
	var ids: Array[int] = []
	for building: BuildingEntity in _world._building_entities:
		if _is_demolishable_building(building):
			ids.append(building.entity_id)
	ids.sort()
	return ids


func has_demolishable_buildings() -> bool:
	for building: BuildingEntity in _world._building_entities:
		if _is_demolishable_building(building):
			return true
	return false


func get_demolish_targets() -> Array[BuildingEntity]:
	var result: Array[BuildingEntity] = []
	for building: BuildingEntity in _world._building_entities:
		if _is_demolishable_building(building):
			result.append(building)
	result.sort_custom(func(a: BuildingEntity, b: BuildingEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	return result
