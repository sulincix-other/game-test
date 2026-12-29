class_name SkirmishInputController
extends TouchCommandController
## Translates skirmish mouse/keyboard world input into selection and order intents.
##
## Only `_unhandled_input` is observed, so HUD Controls that consume clicks take
## priority. Picking is geometric (screen-space projection of selectable entities
## from world.get_selectables()) and never depends on physics layers. Gameplay
## effects are requested through the dynamic SkirmishWorld contract API.

signal feedback(message: String, is_error: bool)

const BOX_DRAG_THRESHOLD: float = 8.0
const DOUBLE_CLICK_SECONDS: float = 0.4
const BOX_FILL_COLOR := Color(0.847, 0.722, 0.451, 0.16)
const BOX_BORDER_COLOR := Color(0.847, 0.722, 0.451, 0.95)
const SELECTION_BOX = preload("res://scripts/presentation/skirmish/skirmish_selection_box_rules.gd")
const BUILD_ROTATE_INPUT = preload("res://scripts/presentation/skirmish/skirmish_build_rotate_input.gd")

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
var _hover_pick_cache: SkirmishHoverPickCache = SkirmishHoverPickCache.new()
var _pick_event_bridge: SkirmishPickEventBridge = SkirmishPickEventBridge.new()
var _hotkeys: SkirmishSelectionHotkeys = SkirmishSelectionHotkeys.new()
var _command_input: SkirmishCommandInput = SkirmishCommandInput.new()
var _hold_rotate: PlacementHoldRotate = PlacementHoldRotate.new()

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
	_pick_event_bridge.bind(_hover_pick_cache, _world)
	if _selection != null and _selection.has_method("set_visibility_context"):
		_selection.call("set_visibility_context", _world, _local_player_id)
	if _selection != null:
		_selection.selection_changed.connect(func() -> void: _hotkeys.sync_selection(_selected_entity_ids()))

func set_commands_enabled(enabled: bool) -> void:
	_commands_enabled = enabled
	if not enabled:
		_reset_box_state()
		_hold_rotate.cancel()
		_command_input.cancel()
		if _build_placer != null and _build_placer.is_wall_drag_tracking():
			_build_placer.cancel_wall_drag()

func are_commands_enabled() -> bool: return _commands_enabled


## Drops an in-progress left-press / box-select / wall-drag without issuing a
## selection or order. Used by touch controls when a second finger turns the
## primary touch into a multi-touch gesture or after a long-press command.
func cancel_pointer_press() -> void:
	_reset_box_state()
	_hold_rotate.cancel()
	if _build_placer != null and _build_placer.is_wall_drag_tracking():
		_build_placer.cancel_wall_drag()

func get_local_owner_id() -> int: return _local_player_id

func _ready() -> void:
	_ensure_selection_box()

func _exit_tree() -> void:
	_pick_event_bridge.dispose()

func is_hover_pick_event_driven() -> bool:
	return _hover_pick_cache.is_event_driven()

func get_pick_event_connection_count() -> int:
	return _pick_event_bridge.connection_count()


## Optional explicit rig binding; otherwise the camera's parent rig is used.
func set_camera_rig(camera_rig: Node) -> void:
	_camera_rig = camera_rig

func _unhandled_input(event: InputEvent) -> void:
	if not _commands_enabled:
		return
	# Typing in chat/Help search must never issue world orders or hotkeys.
	if TextFocusGuard.is_text_input_focused(get_viewport()):
		return
	if BUILD_ROTATE_INPUT.handle_event(self, event, _hold_rotate):
		_consume_event()
		return
	if event is InputEventMouseMotion:
		if _box_pressed:
			handle_select_drag(_screen_position_from_event(event))
			if _box_dragging:
				_consume_event()
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed and (
			mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP
			or mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN
		):
			if _handle_build_rotation_wheel(mouse_event):
				_consume_event()
			return
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var additive: bool = Input.is_action_pressed("add_to_selection") or mouse_event.shift_pressed
			if mouse_event.pressed:
				if is_command_mode() and not is_build_mode():
					handle_command_mode_click(mouse_event.position, mouse_event.shift_pressed)
					_consume_event()
					return
				handle_select_press(mouse_event.position, additive)
				_consume_event()
				return
			if not mouse_event.pressed and (_box_pressed or _box_dragging):
				handle_select_release(mouse_event.position, additive)
				_consume_event()
				return
	if event.is_action_pressed("cancel_action"):
		if is_command_mode():
			cancel_command_mode()
			_consume_event()
		elif is_build_mode():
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
		if is_command_mode():
			cancel_command_mode()
			feedback.emit("Cancelled.", false)
			_consume_event()
			return
		var queued_click: bool = (
			(event is InputEventWithModifiers) and (event as InputEventWithModifiers).shift_pressed
		) or Input.is_action_pressed("queue_order")
		handle_command(_screen_position_from_event(event), queued_click)
		_consume_event()
		return
	if event.is_action_pressed("attack_move"):
		begin_command_mode(SkirmishCommandInput.MODE_ATTACK_MOVE)
		_consume_event()
		return
	if event.is_action_pressed("patrol"):
		begin_command_mode(SkirmishCommandInput.MODE_PATROL)
		_consume_event()
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_DELETE:
		begin_command_mode(SkirmishCommandInput.MODE_DEMOLISH)
		_consume_event()
		return
	if event.is_action_pressed("stop"):
		handle_stop()
		_consume_event()
		return
	if event.is_action_pressed("cycle_stance"):
		handle_cycle_stance()
		_consume_event()
		return
	if _handle_selection_hotkey(event):
		_consume_event()


# --- Selection ---------------------------------------------------------------

## Left-click: confirm a pending placement, select an entity, or clear selection.
## Shift+click toggles own units/buildings (and live sheep) in/out.
func handle_select(screen_position: Vector2, additive: bool = false) -> void:
	if not _commands_enabled:
		return
	if is_command_mode() and not is_build_mode():
		handle_command_mode_click(screen_position, additive)
		return
	if is_build_mode():
		_confirm_placement(screen_position)
		return
	_handle_click_select(screen_position, additive, false)


## Left button pressed on world ground: start a potential box-selection drag.
func handle_select_press(screen_position: Vector2, additive: bool = false) -> void:
	if not _commands_enabled:
		return
	if is_command_mode() and not is_build_mode():
		handle_command_mode_click(screen_position, additive)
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


## Left button released: drag selects own units inside the box (own buildings
## when no unit is boxed, or additionally with Shift); a short press is a
## normal click (with Shift toggle and double-click same-type selection).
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
	var boxed: Array = SELECTION_BOX.box_entities(
		_world, _get_selectables(), _local_player_id, rect, _camera, _is_entity_visible, additive
	)
	if boxed.is_empty():
		if not additive:
			_selection.clear()
		return
	if additive and _selection.get_owned(_local_player_id).size() != _selection.get_count():
		# Never mix inspected enemy/resource entities with own commandables.
		_selection.select_many(boxed, false)
	elif additive:
		_selection.toggle_many(boxed)
	else:
		_selection.select_many(boxed, false)

func is_box_selecting() -> bool: return _box_pressed and _box_dragging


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
	var viewport_rect := Rect2(Vector2.ZERO, Vector2(1600.0, 900.0))
	if is_inside_tree() and get_viewport() != null:
		viewport_rect = get_viewport().get_visible_rect()
	return SkirmishPicking.same_type_on_screen(entity, _own_units(), _camera, viewport_rect)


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
	var entity: Variant = pick_entity(screen_position, true)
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
	if additive and SELECTION_BOX.is_commandable_click(entity, _local_player_id):
		# Never mix inspected enemy/resource entities with commandable own entities.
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
		_hold_rotate.cancel()
		_build_placer.cancel()


# --- Command-layer cursor modes (attack-move / patrol) ----------------------

func is_command_mode() -> bool:
	return _command_input.is_active()

func get_command_mode() -> StringName:
	return _command_input.get_mode()

func get_command_mode_hint() -> String:
	return _command_input.get_hint_text()

func get_command_mode_color() -> Color:
	return _command_input.get_cursor_color()


## Enters the one-shot attack-move or patrol cursor mode (R / P hotkeys or the
## HUD Orders tab). Own units must be selected.
func begin_command_mode(mode: StringName) -> bool:
	if not _commands_enabled or _selection == null or not SkirmishCommandInput.MODES.has(mode):
		return false
	var ids: Array[int] = _selection.get_owned_unit_ids(_local_player_id)
	if ids.is_empty():
		feedback.emit("Select your own units first.", true)
		return false
	if is_build_mode() and _build_placer != null:
		_hold_rotate.cancel()
		_build_placer.cancel()
	_reset_box_state()
	_command_input.begin(mode)
	feedback.emit(_command_input.get_hint_text(), false)
	return true

func cancel_command_mode() -> void:
	_command_input.cancel()


## Left-click while a command mode is active: issues the one-shot order at the
## ground point. Shift (or [param queued]) appends it to the order queue.
func handle_command_mode_click(screen_position: Vector2, queued: bool = false) -> bool:
	if not _commands_enabled or _selection == null or not _command_input.is_active():
		return false
	if _command_input.get_mode() == SkirmishCommandInput.MODE_DEMOLISH:
		_command_input.cancel()
		return SkirmishOrderRequests.request_demolish_mode_click(self, screen_position)
	var ids: Array[int] = _selection.get_owned_unit_ids(_local_player_id)
	var destination: Dictionary = _pick_ground(screen_position)
	if not bool(destination.get("hit", false)):
		_command_input.cancel()
		feedback.emit("Cannot target there.", true)
		return false
	var append: bool = queued or Input.is_action_pressed("queue_order")
	var result: Dictionary = _command_input.issue(
		_world, _local_player_id, ids, destination.get("position", Vector3.ZERO) as Vector3, append
	)
	feedback.emit(str(result.get("message", "")), bool(result.get("is_error", false)))
	return bool(result.get("ok", false))


# --- Contextual right click --------------------------------------------------

## Right-click: cancel build mode, or issue gather / deliver / field / build /
## attack / move orders for selected own units. With no own units selected, own
## buildings instead receive a rally-point order on the ground under the cursor.
func handle_command(screen_position: Vector2, queued: bool = false) -> void:
	if not _commands_enabled:
		return
	if is_command_mode():
		cancel_command_mode()
		return
	if is_build_mode():
		_hold_rotate.cancel()
		_build_placer.cancel()
		return
	queued = queued or Input.is_action_pressed("queue_order")
	if _selection == null:
		return
	var own_units: Array = _selection.get_owned_units(_local_player_id)
	var own_sheep: Array = (
		_selection.get_owned_sheep(_local_player_id)
		if _selection.has_method("get_owned_sheep") else []
	)
	var unit_ids: Array[int] = SkirmishSelection.collect_entity_ids(own_units)
	var sheep_ids: Array[int] = SkirmishSelection.collect_entity_ids(own_sheep)
	if own_units.is_empty() and sheep_ids.is_empty():
		if SkirmishOrderRequests.try_command_building_rally(self, screen_position):
			return
		feedback.emit("Select your own units first.", true)
		return
	var worker_ids: Array[int] = _selection.get_owned_worker_ids(_local_player_id)
	if SkirmishOrderRequests.try_command_demolish(self, screen_position, worker_ids):
		return
	var target: Variant = SkirmishPicking.pick_command_target(_camera, screen_position, _world, _get_selectables(), _is_entity_visible)
	var target_kind: StringName = &""
	var target_owner: int = 0
	if target != null:
		target_kind = StringName(target.get_entity_kind())
		target_owner = int(target.owner_player_id)
	if SkirmishOrderRequests.try_command_transport(self, screen_position, own_units, target, target_kind, target_owner):
		return
	if target != null:
		if target_kind == &"resource_node" and not worker_ids.is_empty():
			if SkirmishLivestockInput.is_live_sheep(target):
				# Plain right-click slaughters a live sheep; the carry modifier
				# (carry_sheep, Ctrl by default) picks it up instead.
				if SkirmishLivestockInput.is_carry_modifier_pressed() and _world_has("request_carry_sheep"):
					if SkirmishLivestockInput.request_carry_sheep(_world, _local_player_id, worker_ids, int(target.entity_id)):
						feedback.emit("Workers sent to carry the sheep.", false)
				else:
					SkirmishOrderRequests.request_gather(self, worker_ids, target)
			else:
				SkirmishOrderRequests.request_gather(self, worker_ids, target)
			return
		if not own_units.is_empty() and target_owner != 0 and target_owner != _local_player_id:
			# Own Priests convert an enemy land unit; other selected units still attack.
			if target_owner > 0 and SkirmishOrderRequests.request_conversion(self, own_units, target, target_kind):
				var attack_ids: Array[int] = SkirmishOrderRequests.non_converter_ids(own_units)
				if not attack_ids.is_empty():
					SkirmishOrderRequests.request_attack(self, attack_ids, target, queued)
				return
			SkirmishOrderRequests.request_attack(self, unit_ids, target, queued)
			return
		if (
			target_kind == &"building"
			and target_owner == _local_player_id
			and bool(target.is_constructed())
			and target.has_method("is_field")
			and bool(target.call("is_field"))
			and not worker_ids.is_empty()
		):
			SkirmishOrderRequests.request_work_field(self, worker_ids, target)
			return
		if (
			target_kind == &"building"
			and target_owner == _local_player_id
			and not bool(target.is_constructed())
			and not worker_ids.is_empty()
		):
			SkirmishOrderRequests.request_assign_build(self, worker_ids, target)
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
			SkirmishOrderRequests.request_deliver_resources(self, worker_ids, target)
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
	if not unit_ids.is_empty():
		SkirmishOrderRequests.request_move(self, unit_ids, move_position, queued)
	if not sheep_ids.is_empty():
		if not _world_has("request_move_livestock"):
			if unit_ids.is_empty():
				feedback.emit("Skirmish world is not ready.", true)
		elif SkirmishLivestockInput.request_move_livestock(_world, _local_player_id, sheep_ids, move_position):
			if unit_ids.is_empty():
				feedback.emit("Moving sheep.", false)


## X: stops the selected own units and/or livestock drive orders.
## V: cycles the combat stance of the selected own units through the
## authoritative world API (request_cycle_stance, or set_stance fallback).
## Reports clearly when the current world does not expose stance support.
func handle_cycle_stance() -> bool:
	if not _commands_enabled or _selection == null:
		return false
	var unit_ids: Array[int] = _selection.get_owned_unit_ids(_local_player_id)
	if unit_ids.is_empty():
		feedback.emit("Select your own units first.", true)
		return false
	if _world == null or not is_instance_valid(_world):
		feedback.emit("Skirmish world is not ready.", true)
		return false
	if _world_has("request_cycle_stance"):
		var raw: Variant = _world.call("request_cycle_stance", _local_player_id, unit_ids)
		var result: Dictionary = raw as Dictionary if raw is Dictionary else {}
		if bool(result.get("ok", false)):
			var stance: StringName = StringName(str(result.get("stance", &"")))
			if CombatStance.is_valid(stance):
				feedback.emit("Stance: %s." % CombatStance.get_display_name(stance), false)
				return true
		feedback.emit("Stance could not be changed.", true)
		return false
	if _world_has("request_set_stance") and _world_has("get_unit_stance"):
		var first_id: int = unit_ids[0]
		var raw_current: Variant = _world.call("get_unit_stance", first_id)
		var current: StringName = CombatStance.normalize(StringName(str(raw_current)))
		var next_stance: StringName = CombatStance.cycle(current)
		if bool(_world.call("request_set_stance", _local_player_id, unit_ids, next_stance)):
			feedback.emit("Stance: %s." % CombatStance.get_display_name(next_stance), false)
			return true
		feedback.emit("Stance could not be changed.", true)
		return false
	feedback.emit("Stances are not available in this match.", true)
	return false

func handle_stop() -> void:
	if not _commands_enabled or _selection == null:
		return
	var unit_ids: Array[int] = _selection.get_owned_unit_ids(_local_player_id)
	var sheep_ids: Array[int] = _selection.get_owned_sheep_ids(_local_player_id)
	if unit_ids.is_empty() and sheep_ids.is_empty():
		feedback.emit("Select your own units first.", true)
		return
	var stopped: bool = false
	if not unit_ids.is_empty() and _world_has("request_stop"):
		stopped = bool(_world.call("request_stop", _local_player_id, unit_ids)) or stopped
	if not sheep_ids.is_empty() and _world_has("request_stop_livestock"):
		stopped = bool(_world.call("request_stop_livestock", _local_player_id, sheep_ids)) or stopped
	if not stopped:
		feedback.emit("Cannot stop those units.", true)
		return
	feedback.emit("Units stopped.", false)


# --- Selection hotkeys (P1-07) ----------------------------------------------

## Idle-worker (`.` / Shift+`.`), all-army (F2 / Ctrl+A) and Ctrl/Shift+1..5
## control-group hotkeys. Returns true when the event was consumed.
func _handle_selection_hotkey(event: InputEvent) -> bool:
	var plan: Dictionary = SkirmishSelectionHotkeys.plan_hotkey(event)
	var kind: StringName = plan.get("kind", &"")
	if kind == &"":
		return false
	if kind == &"army_echo" or (kind == &"army" and bool(plan.get("ctrl", false))):
		# Ctrl+A also matches the polled camera_pan_left action while held.
		Input.action_release(&"camera_pan_left")
	if kind == &"army_echo":
		return true
	var additive: bool = bool(plan.get("additive", false))
	var group: int = int(plan.get("group", 0))
	match kind:
		&"idle_next": select_next_idle_worker()
		&"idle_all": select_all_idle_workers()
		&"army": select_all_army(additive)
		&"group_assign": assign_control_group(group)
		&"group_add": add_to_control_group(group)
		&"group_recall": recall_control_group(group, additive)
		&"garrison_alarm": GarrisonAlarmInput.handle(self, _world, _selection, _local_player_id)
	return true


## `.`: single-selects and focuses the next idle worker; Shift+`.` selects all.
func select_next_idle_worker() -> bool:
	return _select_idle_workers(false)

func select_all_idle_workers() -> bool:
	return _select_idle_workers(true)

func get_idle_worker_ids() -> Array[int]:
	return SkirmishSelectionHotkeys.collect_idle_worker_ids(_own_units(), _local_player_id)

func get_idle_worker_count() -> int:
	return get_idle_worker_ids().size()

func get_idle_cycle_index() -> int:
	_hotkeys.sync_selection(_selected_entity_ids())
	return _hotkeys.get_live_idle_cycle_index(get_idle_worker_ids())


## F2 / Ctrl+A: selects all own living non-worker units (hero included).
func select_all_army(additive: bool = false) -> bool:
	if not _commands_enabled or _selection == null:
		return false
	var units: Array = _own_units()
	var army_ids: Array[int] = SkirmishSelectionHotkeys.collect_army_ids(units, _local_player_id)
	if army_ids.is_empty():
		feedback.emit(SkirmishSelectionHotkeys.MSG_NO_SOLDIERS, true)
		return false
	var entities: Array = SkirmishSelectionHotkeys.entities_with_ids(units, army_ids)
	_selection.select_many(entities, additive)
	feedback.emit(SkirmishSelectionHotkeys.soldiers_message(entities.size()), false)
	return true


## Ctrl+1..5: stores the selected own units/buildings in [param group] (replace).
func assign_control_group(group: int) -> bool:
	return _store_control_group(group, false)


## Ctrl+Shift+1..5: appends the selected own units/buildings to [param group].
func add_to_control_group(group: int) -> bool:
	return _store_control_group(group, true)


## 1..5: recalls [param group] (pruning dead/lost members); Shift adds the
## members to the current selection; a double-tap centers the camera on them.
func recall_control_group(group: int, additive: bool = false) -> bool:
	if not _commands_enabled or _selection == null or not ControlGroups.is_valid_group(group):
		return false
	var by_id: Dictionary = SkirmishSelectionHotkeys.own_entities_by_id(_world, _local_player_id)
	var living_ids: Array[int] = []
	for raw_id: Variant in by_id.keys():
		living_ids.append(int(raw_id))
	var now: float = float(Time.get_ticks_msec()) / 1000.0
	var result: Dictionary = _hotkeys.recall_group(group, living_ids, now, not additive)
	var entities: Array = []
	for member_id: int in result.get("ids", [] as Array[int]) as Array[int]:
		if by_id.has(member_id):
			entities.append(by_id[member_id])
	if not bool(result.get("ok", false)) or entities.is_empty():
		feedback.emit(SkirmishSelectionHotkeys.group_empty_message(group), true)
		return false
	_selection.select_many(entities, additive)
	if bool(result.get("double_tap", false)) and not additive:
		focus_selection()
	feedback.emit(SkirmishSelectionHotkeys.group_recall_message(group, entities.size(), additive), false)
	return true

func get_control_group_ids(group: int) -> Array[int]:
	return _hotkeys.get_group_ids(group)

func get_control_group_count(group: int) -> int:
	return _hotkeys.get_group_count(group)

func _select_idle_workers(all_workers: bool) -> bool:
	if not _commands_enabled or _selection == null:
		return false
	var units: Array = _own_units()
	var idle_ids: Array[int] = SkirmishSelectionHotkeys.collect_idle_worker_ids(units, _local_player_id)
	if idle_ids.is_empty():
		_hotkeys.reset_idle_cycle()
		feedback.emit(SkirmishSelectionHotkeys.MSG_NO_IDLE, true)
		return false
	if all_workers:
		_selection.select_many(SkirmishSelectionHotkeys.entities_with_ids(units, idle_ids), false)
		_hotkeys.reset_idle_cycle()
		feedback.emit(SkirmishSelectionHotkeys.idle_all_message(idle_ids.size()), false)
		return true
	var worker_id: int = _hotkeys.advance_idle_cycle(idle_ids, _selected_entity_ids())
	var worker: Variant = SkirmishSelectionHotkeys.find_entity(units, worker_id)
	if worker == null:
		return false
	_selection.select_only(worker)
	focus_selection()
	feedback.emit(SkirmishSelectionHotkeys.idle_single_message(idle_ids.size()), false)
	return true


func _store_control_group(group: int, append_to_group: bool) -> bool:
	if not _commands_enabled or _selection == null or not ControlGroups.is_valid_group(group):
		return false
	var ids: Array[int] = SkirmishSelection.collect_entity_ids(_selection.get_owned(_local_player_id))
	if ids.is_empty():
		feedback.emit(SkirmishSelectionHotkeys.MSG_NOTHING_TO_ASSIGN, true)
		return false
	var stored: bool = (
		_hotkeys.add_units_to_group(group, ids) if append_to_group
		else _hotkeys.assign_group(group, ids)
	)
	if not stored:
		return false
	var count: int = _hotkeys.get_group_count(group)
	feedback.emit(SkirmishSelectionHotkeys.group_store_message(group, count, append_to_group), false)
	return true


func _selected_entity_ids() -> Array[int]:
	if _selection == null:
		return [] as Array[int]
	return SkirmishSelection.collect_entity_ids(_selection.get_selected())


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


func get_build_placer() -> SkirmishBuildPlacer: return _build_placer


func update_build_preview(screen_position: Vector2) -> Dictionary:
	if _build_placer == null:
		return {"ok": false, "reason": &"not_placing", "position": Vector3.ZERO}
	return _build_placer.update_preview(screen_position)


## Rotates the active placement preview (any building; 15 deg, Shift 5 deg).
func rotate_build_preview(steps: int, fine: bool = false) -> bool:
	if _build_placer == null or not _build_placer.is_active():
		return false
	_build_placer.rotate_preview(steps, fine)
	return true

func _handle_build_rotation_wheel(event: InputEventMouseButton) -> bool:
	var steps: int = 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
	return rotate_build_preview(steps, event.shift_pressed)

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
	return SkirmishPicking.pick_point(entity)


## Screen position of an entity's pick point (used by tests and automation).
func get_entity_screen_point(entity: Variant) -> Vector2:
	return SkirmishPicking.entity_screen_point(_camera, entity)


## Returns the selectable entity nearest `screen_position` (fresh bypasses hover cache).
func pick_entity(screen_position: Vector2, fresh: bool = false) -> Variant:
	if fresh:
		return SkirmishPicking.pick_entity(_camera, screen_position, _get_selectables(), _is_entity_visible)
	return _hover_pick_cache.pick(_camera, screen_position, _get_selectables, _is_entity_visible)


# --- Order helpers -----------------------------------------------------------
# Contextual request helpers live in SkirmishOrderRequests (line-budget split);
# call sites below delegate with `self`.

# --- Internals ---------------------------------------------------------------

func _world_has(method_name: StringName) -> bool:
	return _world != null and is_instance_valid(_world) and _world.has_method(method_name)


## Fog-of-war guard (duck-typed): hidden enemies/neutrals cannot be hovered,
## selected or right-click targeted. Own entities are always allowed; explored
## neutral STATIC resources (tree/stone/gold/berry/fish/wood/logs/carcass) stay
## clickable, while explored live animals (sheep/deer/boar) and other neutrals
## are hidden until VISIBLE so right-clicks fall through to ground orders.
## Worlds without the visibility API behave exactly as before.
func _is_entity_visible(entity: Variant) -> bool:
	if not _is_valid_object(entity):
		return false
	return SkirmishLivestockInput.is_target_visible(_world, _local_player_id, entity)


func _get_selectables() -> Array:
	if not _world_has("get_selectables"):
		return []
	var raw: Variant = _world.call("get_selectables")
	if raw is Array:
		return raw as Array
	return []


func _pick_ground(screen_position: Vector2) -> Dictionary: return SkirmishPicking.pick_ground(_picker, _map, _camera, screen_position)


func _screen_position_from_event(event: InputEvent) -> Vector2:
	if event is InputEventMouse:
		return (event as InputEventMouse).position
	if is_inside_tree():
		return get_viewport().get_mouse_position()
	return Vector2.ZERO


func _consume_event() -> void:
	if is_inside_tree(): get_viewport().set_input_as_handled()

static func _is_valid_object(value: Variant) -> bool:
	return value != null and typeof(value) == TYPE_OBJECT and is_instance_valid(value)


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


func _own_units() -> Array: return SELECTION_BOX.own_units(_world, _get_selectables(), _local_player_id)


func _resolve_camera_rig() -> Node:
	if _camera_rig != null and is_instance_valid(_camera_rig):
		return _camera_rig
	if _camera != null and is_instance_valid(_camera) and _camera.is_inside_tree():
		var parent: Node = _camera.get_parent()
		if parent != null and parent.has_method("set_focus_immediate"):
			_camera_rig = parent
			return parent
	return null
