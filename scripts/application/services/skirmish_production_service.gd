class_name SkirmishProductionService
extends RefCounted
## Per-building production queues and progress for one SkirmishWorld.
##
## Pure bookkeeping: cost/population validation and unit spawning stay in the
## world so every rule goes through the same authoritative facade. Queue entries
## carry a drill flag and a per-entry duration so Battle Realms-style worker
## drills share the same queue as direct training.

const MAX_QUEUE_LENGTH: int = 5

var _unit_definitions: Dictionary = {}
var _queues: Dictionary = {}


func configure(unit_definitions: Dictionary) -> void:
	_unit_definitions = unit_definitions
	_queues.clear()


func get_queue(building_entity_id: int) -> Array[StringName]:
	var result: Array[StringName] = []
	for entry: Dictionary in get_entries(building_entity_id):
		result.append(entry["unit_id"] as StringName)
	return result


## Copies of queued entries: `{"unit_id": StringName, "is_drill": bool}`.
func get_entries(building_entity_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var state: Dictionary = _queues.get(building_entity_id, {})
	if state.is_empty():
		return result
	var entries: Array = state.get("entries", [])
	for entry: Dictionary in entries:
		result.append({
			"unit_id": entry.get("unit_id", &"") as StringName,
			"is_drill": bool(entry.get("is_drill", false)),
		})
	return result


func get_queue_length(building_entity_id: int) -> int:
	var state: Dictionary = _queues.get(building_entity_id, {})
	if state.is_empty():
		return 0
	var entries: Array = state.get("entries", [])
	return entries.size()


func get_progress(building_entity_id: int) -> float:
	var state: Dictionary = _queues.get(building_entity_id, {})
	if state.is_empty():
		return 0.0
	var entries: Array = state.get("entries", [])
	if entries.is_empty():
		return 0.0
	var duration: float = float((entries[0] as Dictionary).get("duration", 0.0))
	if duration <= 0.0:
		return 0.0
	return clampf(float(state.get("progress", 0.0)) / duration, 0.0, 1.0)


func is_front_drill(building_entity_id: int) -> bool:
	var state: Dictionary = _queues.get(building_entity_id, {})
	if state.is_empty():
		return false
	var entries: Array = state.get("entries", [])
	if entries.is_empty():
		return false
	return bool((entries[0] as Dictionary).get("is_drill", false))


## Appends an entry. [param duration_override] > 0 replaces the unit's normal
## train time (used by discounted drill entries); [param is_drill] marks the
## entry as a worker conversion for HUD/feedback purposes.
func enqueue(
	building_entity_id: int,
	unit_id: StringName,
	duration_override: float = -1.0,
	is_drill: bool = false
) -> void:
	if not _queues.has(building_entity_id):
		var new_entries: Array[Dictionary] = []
		_queues[building_entity_id] = {"entries": new_entries, "progress": 0.0}
	var state: Dictionary = _queues[building_entity_id]
	var entries: Array = state["entries"]
	entries.append({
		"unit_id": unit_id,
		"is_drill": is_drill,
		"duration": _resolve_duration(unit_id, duration_override),
	})


## Advances the front entry by [param delta] seconds. Returns the finished unit
## id when it completes, or &"" otherwise. Excess time is discarded.
func advance(building_entity_id: int, delta: float) -> StringName:
	if delta <= 0.0 or not is_finite(delta) or not _queues.has(building_entity_id):
		return &""
	var state: Dictionary = _queues[building_entity_id]
	var entries: Array = state["entries"]
	if entries.is_empty():
		_queues.erase(building_entity_id)
		return &""
	var front: Dictionary = entries[0] as Dictionary
	var duration: float = float(front.get("duration", 0.0))
	if duration <= 0.0:
		entries.remove_at(0)
		state["progress"] = 0.0
		if entries.is_empty():
			_queues.erase(building_entity_id)
		return &""
	state["progress"] = float(state.get("progress", 0.0)) + delta
	if float(state["progress"]) + 0.000001 < duration:
		return &""
	var unit_id: StringName = front.get("unit_id", &"") as StringName
	entries.remove_at(0)
	state["progress"] = 0.0
	if entries.is_empty():
		_queues.erase(building_entity_id)
	return unit_id


func clear(building_entity_id: int) -> void:
	_queues.erase(building_entity_id)


func has_active_queue(building_entity_id: int) -> bool:
	return _queues.has(building_entity_id)


func _resolve_duration(unit_id: StringName, duration_override: float) -> float:
	if duration_override > 0.0 and is_finite(duration_override):
		return duration_override
	var definition: UnitDefinition = _unit_definitions.get(unit_id) as UnitDefinition
	if definition == null:
		return 0.0
	return definition.train_time_seconds
