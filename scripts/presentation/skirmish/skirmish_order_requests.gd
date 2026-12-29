class_name SkirmishOrderRequests
extends RefCounted
## Contextual order helpers split out of [SkirmishInputController] to keep the
## controller inside its line budget. Duck-typed against the controller:
## world validation/authority stays in SkirmishWorld, feedback goes through the
## controller's `feedback` signal.


static func request_gather(controller: Object, worker_ids: Array[int], node: Variant) -> void:
	if not bool(controller.call("_world_has", &"request_gather")):
		controller.emit_signal(&"feedback", "Skirmish world is not ready.", true)
		return
	if not bool(controller.call("_is_entity_visible", node)):
		controller.emit_signal(&"feedback", "Target is hidden by fog of war.", true)
		return
	var ok: bool = bool(controller.get("_world").call(
		"request_gather", int(controller.get("_local_player_id")), worker_ids, int(node.entity_id)
	))
	if ok:
		controller.emit_signal(&"feedback", "Workers sent to gather %s." % String(node.get_display_name()), false)
	else:
		controller.emit_signal(&"feedback", "Those Workers cannot gather there.", true)


## Converts [param target] with every selected living ready own Priest.
static func request_conversion(controller: Object, own_units: Array, target: Variant, target_kind: StringName) -> bool:
	if target_kind != &"unit" or not bool(controller.call("_world_has", &"request_convert_unit")):
		return false
	if target == null or not is_instance_valid(target):
		return false
	if target.has_method("is_alive") and not bool(target.call("is_alive")):
		return false
	var target_owner: int = int(target.get("owner_player_id"))
	var local_player_id: int = int(controller.get("_local_player_id"))
	if target_owner == 0 or target_owner == local_player_id:
		return false
	var target_id: int = int(target.get("entity_id"))
	var world: Object = controller.get("_world")
	var accepted: bool = false
	for unit: Variant in own_units:
		if unit == null or not is_instance_valid(unit):
			continue
		var definition: Variant = unit.get("definition")
		if definition == null or not bool(definition.get("can_convert")):
			continue
		if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
			continue
		var unit_id: int = int(unit.get("entity_id"))
		if bool(controller.call("_world_has", &"is_priest_channeling")) and bool(world.call("is_priest_channeling", unit_id)):
			continue
		if (
			bool(controller.call("_world_has", &"get_priest_cooldown_remaining"))
			and float(world.call("get_priest_cooldown_remaining", unit_id)) > 0.0
		):
			continue
		if bool(world.call("request_convert_unit", local_player_id, unit_id, target_id)):
			accepted = true
	return accepted


static func non_converter_ids(own_units: Array) -> Array[int]:
	var result: Array[int] = []
	for unit: Variant in own_units:
		if unit == null or not is_instance_valid(unit):
			continue
		var definition: Variant = unit.get("definition")
		if definition != null and bool(definition.get("can_convert")):
			continue
		result.append(int(unit.get("entity_id")))
	return result


static func request_attack(controller: Object, unit_ids: Array[int], target: Variant, queued: bool = false) -> void:
	if not bool(controller.call("_world_has", &"request_attack")):
		controller.emit_signal(&"feedback", "Skirmish world is not ready.", true)
		return
	if not bool(controller.call("_is_entity_visible", target)):
		controller.emit_signal(&"feedback", "Target is hidden by fog of war.", true)
		return
	var ok: bool = bool(controller.get("_world").call(
		"request_attack", int(controller.get("_local_player_id")), unit_ids, int(target.entity_id), queued
	))
	if ok:
		var prefix: String = "Queued attack on " if queued else "Attacking "
		controller.emit_signal(&"feedback", "%s%s!" % [prefix, String(target.get_display_name())], false)
	else:
		controller.emit_signal(&"feedback", "Cannot attack %s." % String(target.get_display_name()), true)


static func request_assign_build(controller: Object, worker_ids: Array[int], building: Variant) -> void:
	if not bool(controller.call("_world_has", &"request_assign_build")):
		controller.emit_signal(&"feedback", "Skirmish world is not ready.", true)
		return
	var ok: bool = bool(controller.get("_world").call(
		"request_assign_build", int(controller.get("_local_player_id")), worker_ids, int(building.entity_id)
	))
	if ok:
		controller.emit_signal(&"feedback", "Workers assigned to build %s." % String(building.get_display_name()), false)
	else:
		controller.emit_signal(&"feedback", "Those Workers cannot build there.", true)


static func request_work_field(controller: Object, worker_ids: Array[int], building: Variant) -> void:
	if not bool(controller.call("_world_has", &"request_work_field")):
		controller.emit_signal(&"feedback", "Skirmish world is not ready.", true)
		return
	var ok: bool = bool(controller.get("_world").call(
		"request_work_field", int(controller.get("_local_player_id")), worker_ids, int(building.entity_id)
	))
	if ok:
		controller.emit_signal(&"feedback", "Workers sent to tend the %s." % String(building.get_display_name()), false)
	else:
		controller.emit_signal(&"feedback", "Those Workers cannot tend that field.", true)


static func try_command_transport(
	controller: Object, screen_position: Vector2, own_units: Array, target: Variant,
	target_kind: StringName, target_owner: int
) -> bool:
	if not bool(controller.call("_world_has", &"request_embark_unit")) or not bool(controller.call("_world_has", &"request_ship_landing")):
		return false
	var ground: Dictionary = {}
	if target == null or (target_kind != &"unit" and target_kind != &"building"):
		ground = controller.call("_pick_ground", screen_position) as Dictionary
	var result: Dictionary = SkirmishTransportInput.try_command_result(
		controller.get("_world"), int(controller.get("_local_player_id")), own_units, target,
		target_kind, target_owner, ground
	)
	if not bool(result.get("consumed", false)):
		# A loaded ship right-clicked onto an invalid dry landing spot reports
		# the specific landing failure instead of falling through to the
		# generic land-move rejection ("Ships can only move on water.").
		if not bool(result.get("blocking_landing", false)):
			return false
		var blocked_message: String = str(result.get("message", "")).strip_edges()
		if not blocked_message.is_empty():
			controller.emit_signal(&"feedback", blocked_message, true)
		return true
	var message: String = str(result.get("message", "")).strip_edges()
	if not message.is_empty():
		controller.emit_signal(&"feedback", message, bool(result.get("is_error", false)))
	return true


## No own units selected: right-click ground sets the rally point of selected
## own production buildings (world validates ownership etc.).
static func try_command_building_rally(controller: Object, screen_position: Vector2) -> bool:
	var selection: Variant = controller.get("_selection")
	if selection == null:
		return false
	var own_buildings: Array = selection.call("get_owned_buildings", int(controller.get("_local_player_id"))) as Array
	if own_buildings.is_empty():
		return false
	if not bool(controller.call("_world_has", &"request_set_rally_point")):
		controller.emit_signal(&"feedback", "Skirmish world is not ready.", true)
		return true
	var destination: Dictionary = controller.call("_pick_ground", screen_position) as Dictionary
	if not bool(destination.get("hit", false)):
		controller.emit_signal(&"feedback", "Cannot set a rally point there.", true)
		return true
	var building_ids: Array[int] = SkirmishSelection.collect_entity_ids(own_buildings)
	var position: Vector3 = destination.get("position", Vector3.ZERO) as Vector3
	var raw: Variant = controller.get("_world").call(
		"request_set_rally_point", int(controller.get("_local_player_id")), building_ids, position
	)
	var result: Dictionary = raw as Dictionary if raw is Dictionary else {}
	var ok: bool = bool(result.get("ok", false))
	var message: String = str(result.get("message", "")).strip_edges()
	if message.is_empty():
		message = "Rally point set." if ok else "Cannot set a rally point there."
	controller.emit_signal(&"feedback", message, not ok)
	return true


static func request_deliver_resources(controller: Object, worker_ids: Array[int], building: Variant) -> void:
	if not bool(controller.call("_world_has", &"request_deliver_resources")):
		controller.emit_signal(&"feedback", "Skirmish world is not ready.", true)
		return
	var raw: Variant = controller.get("_world").call(
		"request_deliver_resources", int(controller.get("_local_player_id")), worker_ids, int(building.entity_id)
	)
	var result: Dictionary = raw as Dictionary if raw is Dictionary else {}
	var ok: bool = bool(result.get("ok", false))
	var message: String = str(result.get("message", "")).strip_edges()
	if message.is_empty():
		message = "Workers delivering resources." if ok else "Those Workers cannot deliver there."
	controller.emit_signal(&"feedback", message, not ok)


## Issues a demolition intent for [param worker_ids] on a neutral bridge/ditch.
## World feedback (also mirrored by the server) is authoritative; only stub
## worlds without a `feedback` signal fall back to controller feedback.
static func request_demolish(controller: Object, worker_ids: Array[int], target: Variant) -> bool:
	if not bool(controller.call("_world_has", &"request_demolish")):
		controller.emit_signal(&"feedback", "Skirmish world is not ready.", true)
		return false
	if not bool(controller.call("_is_entity_visible", target)):
		controller.emit_signal(&"feedback", "Target is hidden by fog of war.", true)
		return false
	var world: Object = controller.get("_world")
	if not SkirmishPicking.is_demolishable_neutral_feature(target):
		controller.emit_signal(&"feedback", "Only neutral bridges and ditches can be dismantled.", true)
		return false
	var raw: Variant = world.call(
		"request_demolish", int(controller.get("_local_player_id")), worker_ids, int(target.entity_id)
	)
	var result: Dictionary = raw as Dictionary if raw is Dictionary else {}
	var ok: bool = bool(result.get("ok", false))
	if not world.has_signal("feedback"):
		var fallback: String = "Dismantling %s." % str(target.call("get_display_name")) if ok else "Cannot dismantle that."
		controller.emit_signal(&"feedback", fallback, not ok)
	return ok


## Left-click target-mode handler for Dismantle: picks a neutral bridge/ditch
## under the cursor and orders the selected own Workers to demolish it.
static func request_demolish_mode_click(controller: Object, screen_position: Vector2) -> bool:
	var selection: Variant = controller.get("_selection")
	var worker_ids: Array[int] = []
	if selection != null:
		for raw_id: Variant in selection.call("get_owned_worker_ids", int(controller.get("_local_player_id"))) as Array:
			worker_ids.append(int(raw_id))
	if worker_ids.is_empty():
		controller.emit_signal(&"feedback", "Select your own Worker first.", true)
		return false
	var target: Variant = _pick_demolish_target(controller, screen_position)
	if target == null:
		controller.emit_signal(&"feedback", "Select a neutral wooden bridge or ditch.", true)
		return false
	return request_demolish(controller, worker_ids, target)


## Contextual right-click helper: returns true (consuming the click) when a
## neutral bridge/ditch is under the cursor and Workers are selected.
static func try_command_demolish(controller: Object, screen_position: Vector2, worker_ids: Array[int]) -> bool:
	if worker_ids.is_empty() or not bool(controller.call("_world_has", &"request_demolish")):
		return false
	var target: Variant = _pick_demolish_target(controller, screen_position)
	if target == null:
		return false
	request_demolish(controller, worker_ids, target)
	return true


static func _pick_demolish_target(controller: Object, screen_position: Vector2) -> Variant:
	return SkirmishPicking.pick_demolish_target(
		controller.get("_camera") as Camera3D,
		screen_position,
		controller.get("_world") as Object,
		Callable(controller, "_is_entity_visible")
	)


static func request_move(controller: Object, unit_ids: Array[int], destination: Vector3, queued: bool = false) -> void:
	if not bool(controller.call("_world_has", &"request_move")):
		controller.emit_signal(&"feedback", "Skirmish world is not ready.", true)
		return
	var ok: bool = bool(controller.get("_world").call(
		"request_move", int(controller.get("_local_player_id")), unit_ids, destination, &"", queued
	))
	if ok:
		controller.emit_signal(&"feedback", "Queued move." if queued else "Moving.", false)
	else:
		controller.emit_signal(&"feedback", "Cannot move there — outside the valley.", true)
