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
## entry as a worker conversion for HUD/feedback purposes; [param paid_cost]
## snapshots the exact resources spent so cancellation refunds cannot drift
## with later cost modifiers. [method get_entries] keeps its public two-key
## shape; stored cost is exposed through [method get_entry_cost].
func enqueue(
	building_entity_id: int,
	unit_id: StringName,
	duration_override: float = -1.0,
	is_drill: bool = false,
	paid_cost: Dictionary = {}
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
		"paid_cost": _sanitize_cost(paid_cost),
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


## Paid cost snapshot for the entry at [param index] (-1 = last). Returns an
## empty dictionary when the queue/index is invalid or no cost was recorded.
func get_entry_cost(building_entity_id: int, index: int = -1) -> Dictionary:
	var state: Dictionary = _queues.get(building_entity_id, {}) as Dictionary
	if state.is_empty():
		return {}
	var entries: Array = state.get("entries", []) as Array
	var resolved: int = _resolve_index(entries, index)
	if resolved < 0 or resolved >= entries.size():
		return {}
	var entry: Dictionary = entries[resolved] as Dictionary
	return _sanitize_cost(entry.get("paid_cost", {}) as Dictionary)


## Resolves a queue index (-1 = last). Returns -1 when empty/out of range.
func resolve_index(building_entity_id: int, index: int) -> int:
	var state: Dictionary = _queues.get(building_entity_id, {}) as Dictionary
	if state.is_empty():
		return -1
	var entries: Array = state.get("entries", []) as Array
	return _resolve_index(entries, index)


## Removes one queue entry atomically without touching resources (the world
## refunds the returned paid cost once). Canceling the front entry resets its
## progress so the next entry starts cleanly; canceling a later entry keeps
## the active progress. Returns `{ok, reason, unit_id, is_drill, cost, index,
## was_front, queue_length}`.
func cancel_entry(building_entity_id: int, index: int = -1) -> Dictionary:
	var state: Dictionary = _queues.get(building_entity_id, {}) as Dictionary
	if state.is_empty():
		return {"ok": false, "reason": &"empty_queue"}
	var entries: Array = state.get("entries", []) as Array
	if entries.is_empty():
		_queues.erase(building_entity_id)
		return {"ok": false, "reason": &"empty_queue"}
	var resolved: int = _resolve_index(entries, index)
	if resolved < 0 or resolved >= entries.size():
		return {"ok": false, "reason": &"invalid_index"}
	var entry: Dictionary = entries[resolved] as Dictionary
	var unit_id: StringName = entry.get("unit_id", &"") as StringName
	var is_drill: bool = bool(entry.get("is_drill", false))
	var cost: Dictionary = _sanitize_cost(entry.get("paid_cost", {}) as Dictionary)
	entries.remove_at(resolved)
	if resolved == 0:
		state["progress"] = 0.0
	if entries.is_empty():
		_queues.erase(building_entity_id)
	return {
		"ok": true,
		"reason": &"ok",
		"unit_id": unit_id,
		"is_drill": is_drill,
		"cost": cost,
		"index": resolved,
		"was_front": resolved == 0,
		"queue_length": entries.size(),
	}


func clear(building_entity_id: int) -> void:
	_queues.erase(building_entity_id)


func has_active_queue(building_entity_id: int) -> bool:
	return _queues.has(building_entity_id)


func _resolve_index(entries: Array, index: int) -> int:
	if entries.is_empty():
		return -1
	if index < 0:
		return entries.size() - 1
	if index >= entries.size():
		return -1
	return index


func _sanitize_cost(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if raw.is_empty():
		return result
	for raw_kind: Variant in raw.keys():
		var key_type: int = typeof(raw_kind)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			continue
		var raw_amount: Variant = raw[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount: int = int(raw_amount)
		if amount > 0:
			result[String(raw_kind)] = amount
	return result


func _resolve_duration(unit_id: StringName, duration_override: float) -> float:
	if duration_override > 0.0 and is_finite(duration_override):
		return duration_override
	var definition: UnitDefinition = _unit_definitions.get(unit_id) as UnitDefinition
	if definition == null:
		return 0.0
	return definition.train_time_seconds
