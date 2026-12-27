class_name SkirmishInputController
extends Node
## Translates skirmish mouse/keyboard world input into selection and order intents.
##
## Only `_unhandled_input` is observed, so HUD Controls that consume clicks take
## priority. Picking is geometric (screen-space projection of selectable entities
## from world.get_selectables()) and never depends on physics layers. Gameplay
## effects are requested through the dynamic SkirmishWorld contract API.

signal feedback(message: String, is_error: bool)

const PICK_MIN_PIXEL_RADIUS: float = 22.0
const PICK_PADDING_PIXELS: float = 8.0
const PICK_MIN_HEIGHT_OFFSET: float = 0.45
const PICK_MAX_HEIGHT_OFFSET: float = 1.5
const BOX_DRAG_THRESHOLD: float = 8.0
const DOUBLE_CLICK_SECONDS: float = 0.4
const BOX_FILL_COLOR := Color(0.847, 0.722, 0.451, 0.16)
const BOX_BORDER_COLOR := Color(0.847, 0.722, 0.451, 0.95)

var _world: Node3D = null
var _camera: Camera3D = null
var _picker: WorldPicker = null
var _map: Node3D = null
var _selection: SkirmishSelection = null
var _build_placer: SkirmishBuildPlacer = null
var _local_player_id: int = 1
var _commands_enabled: bool = true
var _camera_rig: Node = null
var _box_pressed: bool = false
var _box_dragging: bool = false
var _box_origin: Vector2 = Vector2.ZERO
var _box_current: Vector2 = Vector2.ZERO
var _box_press_additive: bool = false
var _selection_box_layer: CanvasLayer = null
var _selection_box: Control = null
var _last_click_entity: Variant = null
var _last_click_time_ms: int = -100000


func configure(
	world: Node3D,
	camera: Camera3D,
	picker: WorldPicker,
	map: Node3D,
	selection: SkirmishSelection,
	build_placer: SkirmishBuildPlacer,
	local_player_id: int = 1
) -> void:
	_world = world
	_camera = camera
	_picker = picker
	_map = map
	_selection = selection
	_build_placer = build_placer
	_local_player_id = local_player_id
	if _selection != null and _selection.has_method("set_visibility_context"):
		_selection.call("set_visibility_context", _world, _local_player_id)


func set_commands_enabled(enabled: bool) -> void:
	_commands_enabled = enabled
	if not enabled:
		_reset_box_state()
		if _build_placer != null and _build_placer.is_wall_drag_tracking():
			_build_placer.cancel_wall_drag()


func are_commands_enabled() -> bool:
	return _commands_enabled


func get_local_owner_id() -> int:
	return _local_player_id


func _ready() -> void:
	_ensure_selection_box()


## Optional explicit rig binding; otherwise the camera's parent rig is used.
func set_camera_rig(camera_rig: Node) -> void:
	_camera_rig = camera_rig


func _unhandled_input(event: InputEvent) -> void:
	if not _commands_enabled:
		return
	if event is InputEventMouseMotion:
		if _box_pressed:
			handle_select_drag(_screen_position_from_event(event))
			if _box_dragging:
				_consume_event()
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var additive: bool = Input.is_action_pressed("add_to_selection") or mouse_event.shift_pressed
			if mouse_event.pressed:
				handle_select_press(mouse_event.position, additive)
				_consume_event()
				return
			if not mouse_event.pressed and (_box_pressed or _box_dragging):
				handle_select_release(mouse_event.position, additive)
				_consume_event()
				return
	if event.is_action_pressed("cancel_action"):
		if is_build_mode():
			handle_cancel()
			_consume_event()
		return
	if event.is_action_pressed("focus_selection"):
		if focus_selection():
			_consume_event()
		return
	if event.is_action_pressed("select"):
		var additive_select: bool = Input.is_action_pressed("add_to_selection")
		if event is InputEventWithModifiers:
			additive_select = additive_select or (event as InputEventWithModifiers).shift_pressed
		handle_select(_screen_position_from_event(event), additive_select)
		_consume_event()
		return
	if event.is_action_pressed("command"):
		handle_command(_screen_position_from_event(event))
		_consume_event()
		return
	if event.is_action_pressed("stop"):
		handle_stop()
		_consume_event()


# --- Selection ---------------------------------------------------------------

## Left-click: confirm a pending placement, select an entity, or clear selection.
## Shift+click toggles own units in/out of the selection.
func handle_select(screen_position: Vector2, additive: bool = false) -> void:
	if not _commands_enabled:
		return
	if is_build_mode():
		_confirm_placement(screen_position)
		return
	_handle_click_select(screen_position, additive, false)


## Left button pressed on world ground: start a potential box-selection drag.
func handle_select_press(screen_position: Vector2, additive: bool = false) -> void:
	if not _commands_enabled:
		return
	if is_build_mode():
		if _begin_wall_drag_press(screen_position, additive):
			return
		_confirm_placement(screen_position)
		return
	_ensure_selection_box()
	_box_pressed = true
	_box_dragging = false
	_box_origin = screen_position
	_box_current = screen_position
	_box_press_additive = additive
	if _selection_box != null and is_instance_valid(_selection_box):
		_selection_box.visible = false


## Pointer moved while pressed: beyond the threshold this becomes a box drag.
func handle_select_drag(screen_position: Vector2) -> void:
	if not _commands_enabled or not _box_pressed:
		return
	if is_build_mode():
		if _build_placer != null and _build_placer.is_wall_drag_tracking():
			_build_placer.update_wall_drag(screen_position)
		return
	_box_current = screen_position
	if not _box_dragging and _box_origin.distance_to(screen_position) > BOX_DRAG_THRESHOLD:
		_box_dragging = true
	if _box_dragging:
		_update_selection_box_view()


## Left button released: drag selects own units inside the box; a short press is
## a normal click (with Shift toggle and double-click same-type selection).
func handle_select_release(screen_position: Vector2, additive: bool = false) -> void:
	if not _commands_enabled:
		_reset_box_state()
		return
	if not _box_pressed and not _box_dragging:
		return
	if is_build_mode():
		_finish_wall_drag_release(screen_position)
		return
	_box_current = screen_position
	if not _box_dragging and _box_origin.distance_to(screen_position) > BOX_DRAG_THRESHOLD:
		_box_dragging = true
	var was_dragging: bool = _box_dragging
	var rect: Rect2 = get_box_rect()
	_reset_box_state()
	if not was_dragging:
		_handle_click_select(screen_position, additive, true)
		return
	if _selection == null:
		return
	var units: Array = _collect_units_in_screen_rect(rect)
	if units.is_empty():
		if not additive:
			_selection.clear()
		return
	_selection.select_many(units, additive)


func is_box_selecting() -> bool:
	return _box_pressed and _box_dragging


## Current selection rectangle in viewport pixels (Rect2() when not dragging).
func get_box_rect() -> Rect2:
	if not _box_dragging:
		return Rect2()
	var top_left: Vector2 = Vector2(
		minf(_box_origin.x, _box_current.x), minf(_box_origin.y, _box_current.y)
	)
	var bottom_right: Vector2 = Vector2(
		maxf(_box_origin.x, _box_current.x), maxf(_box_origin.y, _box_current.y)
	)
	return Rect2(top_left, bottom_right - top_left)


## Overlay Control (name "SelectionBox") drawn above the world while dragging.
func get_selection_box() -> Control:
	_ensure_selection_box()
	return _selection_box


## Camera focus: centroid of selected own units (or any selected entities).
func focus_selection() -> bool:
	if not _commands_enabled or _selection == null:
		return false
	var targets: Array = _selection.get_owned_units(_local_player_id)
	if targets.is_empty():
		targets = _selection.get_selected()
	var centroid := Vector3.ZERO
	var count: int = 0
	for entity: Variant in targets:
		if not _is_valid_object(entity):
			continue
		if not (entity is Node3D):
			continue
		centroid += (entity as Node3D).global_position
		count += 1
	if count == 0:
		feedback.emit("Select units to focus on.", true)
		return false
	centroid /= float(count)
	if _map != null and is_instance_valid(_map) and _map.has_method("get_ground_height"):
		centroid.y = float(_map.call("get_ground_height", centroid))
	else:
		centroid.y = 0.0
	var rig: Node = _resolve_camera_rig()
	if rig == null:
		return false
	rig.call("set_focus_immediate", centroid)
	return true


## Own living units sharing the clicked unit's definition on the visible screen.
func select_same_type_on_screen(entity: Variant) -> Array:
	var result: Array = []
	if not _is_valid_object(entity):
		return result
	var target_type: StringName = _unit_type_id(entity)
	var target_name: String = ""
	if target_type == &"" and entity.has_method("get_display_name"):
		target_name = str(entity.call("get_display_name"))
	var viewport_rect := Rect2(Vector2.ZERO, Vector2(1600.0, 900.0))
	if is_inside_tree() and get_viewport() != null:
		viewport_rect = get_viewport().get_visible_rect()
	for unit: Variant in _own_units():
		if not _is_valid_object(unit):
			continue
		if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
			continue
		var same: bool = false
		if target_type != &"":
			same = _unit_type_id(unit) == target_type
		elif not target_name.is_empty() and unit.has_method("get_display_name"):
			same = str(unit.call("get_display_name")) == target_name
		if not same:
			continue
		if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
			continue
		var center: Vector3 = get_pick_point(unit)
		if _camera.is_position_behind(center):
			continue
		if viewport_rect.has_point(_camera.unproject_position(center)):
			result.append(unit)
	return result


## Double-click on an own unit: select all same-type own units on screen + focus.
func handle_double_click(entity: Variant) -> void:
	if not _commands_enabled or _selection == null or not _is_valid_object(entity):
		return
	if not _is_entity_visible(entity):
		return
	if int(entity.owner_player_id) != _local_player_id:
		return
	if StringName(entity.get_entity_kind()) != &"unit":
		return
	var same_type: Array = select_same_type_on_screen(entity)
	if same_type.is_empty():
		same_type.append(entity)
	_selection.select_many(same_type, false)
	focus_selection()


func _handle_click_select(screen_position: Vector2, additive: bool, allow_double_click: bool) -> void:
	var entity: Variant = pick_entity(screen_position)
	if entity == null:
		_last_click_entity = null
		if not additive and _selection != null:
			_selection.clear()
		return
	if _selection == null:
		return
	var owned_by_local: bool = int(entity.owner_player_id) == _local_player_id
	var kind: StringName = StringName(entity.get_entity_kind())
	if allow_double_click and not additive and owned_by_local and kind == &"unit":
		var now: int = Time.get_ticks_msec()
		if (
			_is_valid_object(_last_click_entity)
			and _last_click_entity == entity
			and now - _last_click_time_ms <= int(DOUBLE_CLICK_SECONDS * 1000.0)
		):
			_last_click_entity = null
			_last_click_time_ms = -100000
			handle_double_click(entity)
			return
		_last_click_entity = entity
		_last_click_time_ms = now
	else:
		_last_click_entity = null
		_last_click_time_ms = -100000
	if additive and owned_by_local and kind == &"unit":
		# Never mix inspected enemy/resource entities with commandable own units.
		if _selection.get_owned(_local_player_id).size() != _selection.get_count():
			_selection.select_only(entity)
		else:
			_selection.toggle(entity)
		return
	_selection.select_only(entity)


## Esc / cancel while placing a building.
func handle_cancel() -> void:
	if not _commands_enabled:
		return
	if is_build_mode():
		_build_placer.cancel()


# --- Contextual right click --------------------------------------------------

## Right-click: cancel build mode, or issue gather / deliver / field / build /
## attack / move orders for selected own units. With no own units selected, own
## buildings instead receive a rally-point order on the ground under the cursor.
func handle_command(screen_position: Vector2) -> void:
	if not _commands_enabled:
		return
	if is_build_mode():
		_build_placer.cancel()
		return
	if _selection == null:
		return
	var own_units: Array = _selection.get_owned_units(_local_player_id)
	if own_units.is_empty():
		if _try_command_building_rally(screen_position):
			return
		feedback.emit("Select your own units first.", true)
		return
	var unit_ids: Array[int] = SkirmishSelection.collect_entity_ids(own_units)
	var worker_ids: Array[int] = _selection.get_owned_worker_ids(_local_player_id)
	var target: Variant = pick_entity(screen_position)
	var target_kind: StringName = &""
	var target_owner: int = 0
	if target != null:
		target_kind = StringName(target.get_entity_kind())
		target_owner = int(target.owner_player_id)
		if target_kind == &"resource_node" and not worker_ids.is_empty():
			if _is_live_sheep_target(target):
				var force_gather: bool = (
					InputMap.has_action("force_gather")
					and Input.is_action_pressed("force_gather")
				)
				if force_gather:
					_request_gather(worker_ids, target)
				elif _world_has("request_carry_sheep"):
					_request_carry_sheep(worker_ids, target)
				else:
					_request_gather(worker_ids, target)
			else:
				_request_gather(worker_ids, target)
			return
		if target_owner != 0 and target_owner != _local_player_id:
			# Own Priests convert an enemy land unit; other selected units still attack.
			if _request_conversion(own_units, target, target_kind):
				var attack_ids: Array[int] = _non_converter_ids(own_units)
				if not attack_ids.is_empty():
					_request_attack(attack_ids, target)
				return
			_request_attack(unit_ids, target)
			return
		if (
			target_kind == &"building"
			and target_owner == _local_player_id
			and bool(target.is_constructed())
			and target.has_method("is_field")
			and bool(target.call("is_field"))
			and not worker_ids.is_empty()
		):
			_request_work_field(worker_ids, target)
			return
		if (
			target_kind == &"building"
			and target_owner == _local_player_id
			and not bool(target.is_constructed())
			and not worker_ids.is_empty()
		):
			_request_assign_build(worker_ids, target)
			return
		# Completed own drop-off (Campfire, Resource Camp, Dock, ...) + Workers:
		# deliver whatever they carry there (the world rejects empty cargo).
		if (
			target_kind == &"building"
			and target_owner == _local_player_id
			and bool(target.is_constructed())
			and not worker_ids.is_empty()
			and SkirmishOrderRouter.is_dropoff_building(target)
		):
			_request_deliver_resources(worker_ids, target)
			return
	# Otherwise move toward the ground point (or the clicked entity's ground spot).
	var destination: Dictionary = _pick_ground(screen_position)
	var move_position: Vector3 = Vector3.ZERO
	if bool(destination.get("hit", false)):
		move_position = destination.get("position", Vector3.ZERO) as Vector3
	elif target != null:
		move_position = target.global_position
		if _map != null and is_instance_valid(_map) and _map.has_method("get_ground_height"):
			move_position.y = float(_map.call("get_ground_height", move_position))
	else:
		feedback.emit("Cannot move there.", true)
		return
	_request_move(unit_ids, move_position)


## X: stops the selected own units.
func handle_stop() -> void:
	if not _commands_enabled or _selection == null:
		return
	var unit_ids: Array[int] = _selection.get_owned_unit_ids(_local_player_id)
	if unit_ids.is_empty():
		feedback.emit("Select your own units first.", true)
		return
	if not _world_has("request_stop") or not bool(_world.call("request_stop", _local_player_id, unit_ids)):
		feedback.emit("Cannot stop those units.", true)
		return
	feedback.emit("Units stopped.", false)


# --- Build placement ---------------------------------------------------------

## Enters placement mode when at least one own Worker is selected.
func begin_build_placement(building_id: StringName) -> bool:
	if not _commands_enabled or _build_placer == null:
		return false
	if _selection == null or _selection.get_owned_worker_ids(_local_player_id).is_empty():
		feedback.emit(SkirmishHudFormat.describe_reason(&"no_workers"), true)
		return false
	return _build_placer.begin(building_id)


func is_build_mode() -> bool:
	return _build_placer != null and _build_placer.is_active()


func get_build_placer() -> SkirmishBuildPlacer:
	return _build_placer


func update_build_preview(screen_position: Vector2) -> Dictionary:
	if _build_placer == null:
		return {"ok": false, "reason": &"not_placing", "position": Vector3.ZERO}
	return _build_placer.update_preview(screen_position)


## Attempts to place the active building at `screen_position`. Public so tests
## and automation can drive placement without synthesized mouse motion.
func place_active_building(screen_position: Vector2) -> Dictionary:
	if _build_placer == null or not _build_placer.is_active():
		return {"ok": false, "reason": &"not_placing", "building": null}
	var worker_ids: Array[int] = []
	if _selection != null:
		worker_ids = _selection.get_owned_worker_ids(_local_player_id)
	return _build_placer.confirm(screen_position, worker_ids)


func _confirm_placement(screen_position: Vector2) -> void:
	# The placer reports the precise rejection/success reason through signals.
	place_active_building(screen_position)


## Wall placement uses the selection-press state as a drag anchor: a plain
## click still places one wall, a drag past the threshold draws a wall line.
func _begin_wall_drag_press(screen_position: Vector2, additive: bool) -> bool:
	if _build_placer == null or not _build_placer.is_wall_placement():
		return false
	if not _build_placer.begin_wall_drag(screen_position):
		return false
	_box_pressed = true
	_box_dragging = false
	_box_origin = screen_position
	_box_current = screen_position
	_box_press_additive = additive
	if _selection_box != null and is_instance_valid(_selection_box):
		_selection_box.visible = false
	return true


func _finish_wall_drag_release(screen_position: Vector2) -> void:
	var drag_origin: Vector2 = _box_origin
	var wall_drag: bool = _build_placer != null and _build_placer.is_wall_drag_tracking()
	_reset_box_state()
	if not wall_drag:
		return
	if drag_origin.distance_to(screen_position) > SkirmishBuildPlacer.WALL_DRAG_THRESHOLD:
		var worker_ids: Array[int] = []
		if _selection != null:
			worker_ids = _selection.get_owned_worker_ids(_local_player_id)
		_build_placer.confirm_wall_chain(drag_origin, screen_position, worker_ids)
		return
	_build_placer.cancel_wall_drag()
	_confirm_placement(screen_position)


# --- Geometric picking -------------------------------------------------------

## World-space point used to project an entity to the screen.
func get_pick_point(entity: Variant) -> Vector3:
	if not _is_valid_object(entity):
		return Vector3.ZERO
	var base: Vector3 = entity.global_position
	var radius: float = 0.6
	if entity.has_method("get_selection_radius"):
		radius = float(entity.call("get_selection_radius"))
	return base + Vector3(0.0, clampf(radius * 0.65, PICK_MIN_HEIGHT_OFFSET, PICK_MAX_HEIGHT_OFFSET), 0.0)


## Screen position of an entity's pick point (used by tests and automation).
func get_entity_screen_point(entity: Variant) -> Vector2:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return Vector2.ZERO
	if not _is_valid_object(entity):
		return Vector2.ZERO
	return _camera.unproject_position(get_pick_point(entity))


## Returns the selectable entity nearest `screen_position` within a pixel
## threshold derived from its selection radius, or null.
func pick_entity(screen_position: Vector2) -> Variant:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return null
	var best: Variant = null
	var best_score: float = INF
	var best_camera_distance: float = INF
	var camera_origin: Vector3 = _camera.global_position
	for entity: Variant in _get_selectables():
		if not _is_valid_object(entity):
			continue
		if not entity.has_method("is_selectable") or not bool(entity.call("is_selectable")):
			continue
		if not _is_entity_visible(entity):
			continue
		var center: Vector3 = get_pick_point(entity)
		if _camera.is_position_behind(center):
			continue
		var screen: Vector2 = _camera.unproject_position(center)
		var pixel_distance: float = screen.distance_to(screen_position)
		var radius: float = 0.6
		if entity.has_method("get_selection_radius"):
			radius = float(entity.call("get_selection_radius"))
		var pixel_radius: float = _project_radius_pixels(center, radius)
		var threshold: float = maxf(PICK_MIN_PIXEL_RADIUS, pixel_radius + PICK_PADDING_PIXELS)
		if pixel_distance > threshold:
			continue
		# Smallest normalized hit wins (cursor nearest a small entity's centre);
		# ties go to the entity closer to the camera.
		var score: float = pixel_distance / threshold
		var camera_distance: float = camera_origin.distance_squared_to(center)
		if score < best_score - 0.0005 or (absf(score - best_score) <= 0.0005 and camera_distance < best_camera_distance):
			best = entity
			best_score = score
			best_camera_distance = camera_distance
	return best


# --- Order helpers -----------------------------------------------------------

func _is_live_sheep_target(target: Variant) -> bool:
	if not _is_valid_object(target):
		return false
	if not target.has_method("get_resource_kind"):
		return false
	if StringName(target.call("get_resource_kind")) != &"sheep":
		return false
	if target.has_method("is_live_animal"):
		return bool(target.call("is_live_animal"))
	return false


func _request_gather(worker_ids: Array[int], node: Variant) -> void:
	if not _world_has("request_gather"):
		feedback.emit("Skirmish world is not ready.", true)
		return
	var ok: bool = bool(_world.call("request_gather", _local_player_id, worker_ids, int(node.entity_id)))
	if ok:
		feedback.emit("Workers sent to gather %s." % String(node.get_display_name()), false)
	else:
		feedback.emit("Those Workers cannot gather there.", true)


## Right-click on a live sheep: carry it instead of slaughtering it. The world
## reports rejection feedback (e.g. another nation's sheep) itself.
func _request_carry_sheep(worker_ids: Array[int], sheep: Variant) -> void:
	if not _world_has("request_carry_sheep"):
		feedback.emit("Skirmish world is not ready.", true)
		return
	var ok: bool = bool(_world.call("request_carry_sheep", _local_player_id, worker_ids, int(sheep.entity_id)))
	if ok:
		feedback.emit("Workers sent to carry the sheep.", false)


## Asks the world to convert [param target] with every selected, living, ready
## own Priest. Returns true when at least one channel was accepted.
func _request_conversion(own_units: Array, target: Variant, target_kind: StringName) -> bool:
	if target_kind != &"unit" or not _world_has("request_convert_unit"):
		return false
	if target == null or not is_instance_valid(target):
		return false
	if target.has_method("is_alive") and not bool(target.call("is_alive")):
		return false
	var target_owner: int = int(target.get("owner_player_id"))
	if target_owner == 0 or target_owner == _local_player_id:
		return false
	var target_id: int = int(target.get("entity_id"))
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
		if _world_has("is_priest_channeling") and bool(_world.call("is_priest_channeling", unit_id)):
			continue
		if (
			_world_has("get_priest_cooldown_remaining")
			and float(_world.call("get_priest_cooldown_remaining", unit_id)) > 0.0
		):
			continue
		if bool(_world.call("request_convert_unit", _local_player_id, unit_id, target_id)):
			accepted = true
	return accepted


func _non_converter_ids(own_units: Array) -> Array[int]:
	var result: Array[int] = []
	for unit: Variant in own_units:
		if unit == null or not is_instance_valid(unit):
			continue
		var definition: Variant = unit.get("definition")
		if definition != null and bool(definition.get("can_convert")):
			continue
		result.append(int(unit.get("entity_id")))
	return result


func _request_attack(unit_ids: Array[int], target: Variant) -> void:
	if not _world_has("request_attack"):
		feedback.emit("Skirmish world is not ready.", true)
		return
	if not _is_entity_visible(target):
		feedback.emit("Target is hidden by fog of war.", true)
		return
	var ok: bool = bool(_world.call("request_attack", _local_player_id, unit_ids, int(target.entity_id)))
	if ok:
		feedback.emit("Attacking %s!" % String(target.get_display_name()), false)
	else:
		feedback.emit("Cannot attack %s." % String(target.get_display_name()), true)


func _request_assign_build(worker_ids: Array[int], building: Variant) -> void:
	if not _world_has("request_assign_build"):
		feedback.emit("Skirmish world is not ready.", true)
		return
	var ok: bool = bool(_world.call("request_assign_build", _local_player_id, worker_ids, int(building.entity_id)))
	if ok:
		feedback.emit("Workers assigned to build %s." % String(building.get_display_name()), false)
	else:
		feedback.emit("Those Workers cannot build there.", true)


func _request_work_field(worker_ids: Array[int], building: Variant) -> void:
	if not _world_has("request_work_field"):
		feedback.emit("Skirmish world is not ready.", true)
		return
	var ok: bool = bool(_world.call("request_work_field", _local_player_id, worker_ids, int(building.entity_id)))
	if ok:
		feedback.emit("Workers sent to tend the %s." % String(building.get_display_name()), false)
	else:
		feedback.emit("Those Workers cannot tend that field.", true)


## No own units selected: right-click ground sets the rally point of every
## selected own building (the world validates ownership/construction/production
## and reports why non-production buildings are rejected). Returns false when no
## own building is selected so the caller keeps its "select units" feedback.
func _try_command_building_rally(screen_position: Vector2) -> bool:
	var own_buildings: Array = _selection.get_owned_buildings(_local_player_id)
	if own_buildings.is_empty():
		return false
	if not _world_has("request_set_rally_point"):
		feedback.emit("Skirmish world is not ready.", true)
		return true
	var destination: Dictionary = _pick_ground(screen_position)
	if not bool(destination.get("hit", false)):
		feedback.emit("Cannot set a rally point there.", true)
		return true
	var building_ids: Array[int] = SkirmishSelection.collect_entity_ids(own_buildings)
	var position: Vector3 = destination.get("position", Vector3.ZERO) as Vector3
	var raw: Variant = _world.call("request_set_rally_point", _local_player_id, building_ids, position)
	var result: Dictionary = raw as Dictionary if raw is Dictionary else {}
	var ok: bool = bool(result.get("ok", false))
	var message: String = str(result.get("message", "")).strip_edges()
	if message.is_empty():
		message = "Rally point set." if ok else "Cannot set a rally point there."
	feedback.emit(message, not ok)
	return true


func _request_deliver_resources(worker_ids: Array[int], building: Variant) -> void:
	if not _world_has("request_deliver_resources"):
		feedback.emit("Skirmish world is not ready.", true)
		return
	var raw: Variant = _world.call(
		"request_deliver_resources", _local_player_id, worker_ids, int(building.entity_id)
	)
	var result: Dictionary = raw as Dictionary if raw is Dictionary else {}
	var ok: bool = bool(result.get("ok", false))
	var message: String = str(result.get("message", "")).strip_edges()
	if message.is_empty():
		message = "Workers delivering resources." if ok else "Those Workers cannot deliver there."
	feedback.emit(message, not ok)


func _request_move(unit_ids: Array[int], destination: Vector3) -> void:
	if not _world_has("request_move"):
		feedback.emit("Skirmish world is not ready.", true)
		return
	var ok: bool = bool(_world.call("request_move", _local_player_id, unit_ids, destination))
	if ok:
		feedback.emit("Moving.", false)
	else:
		feedback.emit("Cannot move there — outside the valley.", true)


# --- Internals ---------------------------------------------------------------

func _world_has(method_name: StringName) -> bool:
	return _world != null and is_instance_valid(_world) and _world.has_method(method_name)


## Fog-of-war guard (duck-typed): hidden enemies/neutrals cannot be hovered,
## selected or right-click targeted. Own entities are always allowed and worlds
## without the visibility API behave exactly as before.
func _is_entity_visible(entity: Variant) -> bool:
	if not _is_valid_object(entity):
		return false
	if not _world_has(&"is_entity_visible_to"):
		return true
	var owner_value: Variant = entity.get("owner_player_id")
	var owner_id: int = int(owner_value) if owner_value != null else 0
	if _local_player_id > 0 and owner_id == _local_player_id:
		return true
	var raw: Variant = _world.call("is_entity_visible_to", _local_player_id, entity)
	if raw is bool and bool(raw):
		return true
	if owner_id == 0 and entity is Node3D and _world_has(&"is_position_explored_to"):
		var explored: Variant = _world.call(
			"is_position_explored_to", _local_player_id, (entity as Node3D).global_position
		)
		if explored is bool and bool(explored):
			return true
	return false if raw is bool else true


func _get_selectables() -> Array:
	if not _world_has("get_selectables"):
		return []
	var raw: Variant = _world.call("get_selectables")
	if raw is Array:
		return raw as Array
	return []


func _project_radius_pixels(center: Vector3, radius: float) -> float:
	var screen_center: Vector2 = _camera.unproject_position(center)
	var right: Vector3 = _camera.global_transform.basis.x.normalized()
	var edge: Vector3 = center + right * maxf(radius, 0.1)
	if _camera.is_position_behind(edge):
		return 0.0
	return absf(_camera.unproject_position(edge).x - screen_center.x)


func _pick_ground(screen_position: Vector2) -> Dictionary:
	if _picker != null and is_instance_valid(_picker):
		var pick: WorldPicker.GroundPickResult = _picker.pick_ground(screen_position)
		if pick != null and pick.has_hit:
			var hit_position: Vector3 = pick.world_position
			if _map != null and is_instance_valid(_map) and _map.has_method("get_ground_height"):
				hit_position.y = float(_map.call("get_ground_height", hit_position))
			return {"hit": true, "position": hit_position}
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return {"hit": false}
	var origin: Vector3 = _camera.project_ray_origin(screen_position)
	var direction: Vector3 = _camera.project_ray_normal(screen_position)
	if direction.y >= -0.001:
		return {"hit": false}
	var distance: float = -origin.y / direction.y
	if distance <= 0.0:
		return {"hit": false}
	var point: Vector3 = origin + direction * distance
	if _map != null and is_instance_valid(_map) and _map.has_method("get_ground_height"):
		point.y = float(_map.call("get_ground_height", point))
	return {"hit": true, "position": point}


func _screen_position_from_event(event: InputEvent) -> Vector2:
	if event is InputEventMouse:
		return (event as InputEventMouse).position
	if is_inside_tree():
		return get_viewport().get_mouse_position()
	return Vector2.ZERO


func _consume_event() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_OBJECT:
		return is_instance_valid(value)
	return false


# --- Box select + focus internals --------------------------------------------

func _reset_box_state() -> void:
	_box_pressed = false
	_box_dragging = false
	_box_origin = Vector2.ZERO
	_box_current = Vector2.ZERO
	if _selection_box != null and is_instance_valid(_selection_box):
		_selection_box.visible = false


func _ensure_selection_box() -> void:
	if _selection_box != null and is_instance_valid(_selection_box):
		return
	if not is_inside_tree():
		return
	_selection_box_layer = CanvasLayer.new()
	_selection_box_layer.name = "SelectionOverlay"
	_selection_box_layer.layer = 2
	add_child(_selection_box_layer)
	var box := Control.new()
	box.name = "SelectionBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.visible = false
	box.draw.connect(_draw_selection_box.bind(box))
	_selection_box_layer.add_child(box)
	_selection_box = box


func _update_selection_box_view() -> void:
	if _selection_box == null or not is_instance_valid(_selection_box):
		return
	var rect: Rect2 = get_box_rect()
	_selection_box.position = rect.position
	_selection_box.size = rect.size
	_selection_box.visible = _box_dragging
	_selection_box.queue_redraw()


func _draw_selection_box(box: Control) -> void:
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	box.draw_rect(Rect2(Vector2.ZERO, box.size), BOX_FILL_COLOR)
	box.draw_rect(Rect2(Vector2.ZERO, box.size), BOX_BORDER_COLOR, false, 2.0)


func _collect_units_in_screen_rect(rect: Rect2) -> Array:
	var units: Array = []
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return units
	for unit: Variant in _own_units():
		if not _is_valid_object(unit):
			continue
		if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
			continue
		if unit.has_method("is_selectable") and not bool(unit.call("is_selectable")):
			continue
		if not _is_entity_visible(unit):
			continue
		var center: Vector3 = get_pick_point(unit)
		if _camera.is_position_behind(center):
			continue
		if rect.has_point(_camera.unproject_position(center)):
			units.append(unit)
	return units


func _own_units() -> Array:
	var result: Array = []
	if _world_has("get_units"):
		var raw: Variant = _world.call("get_units", _local_player_id)
		if raw is Array:
			for entity: Variant in raw as Array:
				if (
					_is_valid_object(entity)
					and StringName(entity.get_entity_kind()) == &"unit"
					and int(entity.owner_player_id) == _local_player_id
				):
					result.append(entity)
			return result
	for entity: Variant in _get_selectables():
		if (
			_is_valid_object(entity)
			and StringName(entity.get_entity_kind()) == &"unit"
			and int(entity.owner_player_id) == _local_player_id
		):
			result.append(entity)
	return result


func _unit_type_id(unit: Variant) -> StringName:
	if not _is_valid_object(unit) or not unit.has_method("get_definition"):
		return &""
	var definition: Variant = unit.call("get_definition")
	if definition == null:
		return &""
	var unit_id: Variant = definition.get("unit_id")
	if unit_id == null:
		return &""
	return StringName(str(unit_id))


func _resolve_camera_rig() -> Node:
	if _camera_rig != null and is_instance_valid(_camera_rig):
		return _camera_rig
	if _camera != null and is_instance_valid(_camera) and _camera.is_inside_tree():
		var parent: Node = _camera.get_parent()
		if parent != null and parent.has_method("set_focus_immediate"):
			_camera_rig = parent
			return parent
	return null
