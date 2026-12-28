class_name GarrisonAlarmInput
extends RefCounted
## Presentation-side helper for the G / garrison_alarm hotkey.
##
## Collects selected own completed Town Center / defensive tower ids and asks
## the authoritative world to toggle the alarm (empty list = all own hosts).
## No gameplay state is decided here; the world validates and returns the
## result dictionary, whose message is forwarded to the controller feedback
## signal through [method Object.emit_signal].

static func collect_selected_host_ids(selection: Variant, local_player_id: int) -> Array[int]:
	var host_ids: Array[int] = []
	if selection == null or not is_instance_valid(selection):
		return host_ids
	if not (selection is Object) or not (selection as Object).has_method("get_owned_buildings"):
		return host_ids
	var raw_buildings: Variant = (selection as Object).call("get_owned_buildings", local_player_id)
	if not (raw_buildings is Array):
		return host_ids
	for entity: Variant in raw_buildings as Array:
		if entity == null or not (entity is Object) or not is_instance_valid(entity):
			continue
		var object: Object = entity as Object
		if not object.has_method("get_definition") or not object.has_method("is_constructed"):
			continue
		if object.has_method("is_alive") and not bool(object.call("is_alive")):
			continue
		if not bool(object.call("is_constructed")):
			continue
		var definition: Variant = object.call("get_definition")
		if definition == null or not (definition is Object) or not is_instance_valid(definition):
			continue
		var building_id: StringName = StringName(str((definition as Object).get("building_id")))
		if not GarrisonCatalog.is_host(building_id):
			continue
		var raw_id: Variant = object.get("entity_id")
		var entity_id: int = int(raw_id) if raw_id != null else 0
		if entity_id > 0 and not host_ids.has(entity_id):
			host_ids.append(entity_id)
	host_ids.sort()
	return host_ids


## Toggles the alarm for the local selection (or all own hosts when no valid
## host is selected) and forwards the world message to [param emitter]'s
## `feedback(message, is_error)` signal when available.
static func handle(emitter: Object, world: Variant, selection: Variant, local_player_id: int) -> bool:
	if world == null or not (world is Object) or not is_instance_valid(world):
		_emit_feedback(emitter, "Garrison alarm is unavailable.", true)
		return false
	if not (world as Object).has_method("request_garrison_alarm"):
		_emit_feedback(emitter, "Garrison alarm is unavailable.", true)
		return false
	var host_ids: Array[int] = collect_selected_host_ids(selection, local_player_id)
	var raw: Variant = (world as Object).call("request_garrison_alarm", local_player_id, host_ids, -1)
	if not (raw is Dictionary):
		return false
	var result: Dictionary = raw as Dictionary
	var message: String = String(result.get("message", ""))
	if not message.is_empty():
		_emit_feedback(emitter, message, not bool(result.get("ok", false)))
	return bool(result.get("ok", false))


static func _emit_feedback(emitter: Object, message: String, is_error: bool) -> void:
	if emitter == null or not is_instance_valid(emitter):
		return
	if emitter.has_method("emit_signal"):
		emitter.call("emit_signal", &"feedback", message, is_error)
