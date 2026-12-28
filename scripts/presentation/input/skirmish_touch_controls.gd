class_name SkirmishTouchControls
extends Node
## Touch-first RTS gesture layer for local Skirmish matches.
##
## Sits beside [SkirmishInputController] and never replaces mouse/keyboard
## input. Godot's emulated mouse (input_devices/pointing/emulate_mouse_from_touch,
## enabled by default) handles one-finger tap selection, drag box-select and all
## HUD Controls. This layer only listens to ScreenTouch/ScreenDrag events and adds:
##   * long-press -> context command (same path as right-click)
##   * two-finger tap -> context command at the centroid
##   * pinch -> camera zoom; two-finger drag -> camera pan (combined allowed)
##
## Emulated mouse events generated from the primary touch are swallowed while a
## multi-touch gesture or fired long-press is active, so they cannot draw a
## selection box, click-select on release or press HUD Controls. A gesture that
## starts over a GUI Control is left entirely to the GUI. Pause/menu/hero-mode
## disable the layer through [method SkirmishInputController.are_commands_enabled].

signal touch_gesture(kind: StringName, screen_position: Vector2, detail: Dictionary)

const RIPPLE_LAYER: int = 5
const HINT_LAYER: int = 14
const HINT_DURATION_SECONDS: float = 7.0
const HINT_FADE_SECONDS: float = 0.6
const HINT_TOP_OFFSET: float = 132.0
const HINT_WIDTH: float = 560.0
const HINT_TEXT: String = (
	"Tap: select  |  Drag: box select\n"
	+ "Long-press or two-finger tap: command\n"
	+ "Pinch: zoom  |  Two-finger drag: pan"
)
const RIPPLE_DURATION_SECONDS: float = 0.42
const RIPPLE_START_RADIUS: float = 14.0
const RIPPLE_END_RADIUS: float = 46.0
const RIPPLE_COLOR: Color = Color(0.933, 0.82, 0.549, 1.0)
const HINT_BG_COLOR: Color = Color(0.045, 0.062, 0.086, 0.88)
const HINT_BORDER_COLOR: Color = Color(0.82, 0.69, 0.43, 0.65)
const HINT_TEXT_COLOR: Color = Color(0.945, 0.925, 0.875, 0.96)

static var _hint_shown_this_session: bool = false

var _input_controller: TouchCommandController = null
var _camera_rig: RtsCameraController = null
var _interactive_check: Callable = Callable()
var _configured: bool = false
var _rules: TouchGestureRules = TouchGestureRules.new()
var _suppress_emulated_mouse: bool = false
var _consumed_emulated_mouse: int = 0
var _passive_indices: Dictionary = {}
var _touch_seen: bool = false
var _command_gesture_count: int = 0
var _last_command_position: Vector2 = Vector2.ZERO
var _last_command_source: StringName = &""
var _ripple_layer: CanvasLayer = null
var _ripple_view: RippleView = null
var _ripple_elapsed: float = 0.0
var _ripple_active: bool = false
var _hint_layer: CanvasLayer = null
var _hint_panel: PanelContainer = null
var _hint_label: Label = null
var _hint_visible: bool = false
var _hint_remaining: float = 0.0


## Full-rect overlay drawing the short command ripple ring (purely cosmetic).
class RippleView extends Control:
	var center: Vector2 = Vector2.ZERO
	var progress: float = 0.0
	var active: bool = false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if not active:
			return
		var clamped: float = clampf(progress, 0.0, 1.0)
		var radius: float = lerpf(
			SkirmishTouchControls.RIPPLE_START_RADIUS,
			SkirmishTouchControls.RIPPLE_END_RADIUS,
			clamped
		)
		var alpha: float = clampf(1.0 - clamped, 0.0, 1.0)
		var base: Color = SkirmishTouchControls.RIPPLE_COLOR
		draw_arc(center, radius, 0.0, TAU, 40, Color(base.r, base.g, base.b, 0.9 * alpha), 3.0, true)
		draw_circle(center, 5.0, Color(base.r, base.g, base.b, 0.55 * alpha))


func _ready() -> void:
	_ensure_overlay()


func _exit_tree() -> void:
	_rules.reset()
	_suppress_emulated_mouse = false
	_passive_indices.clear()


func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
		or what == NOTIFICATION_APPLICATION_FOCUS_OUT
		or what == NOTIFICATION_APPLICATION_PAUSED
	):
		cancel_gesture()


## Binds the layer to a [TouchCommandController] (local or networked input) and RTS camera rig.
## [param interactive_check] is an optional extra gate (false while menus or
## modal HUD overlays are open); commands-disabled already blocks pause, hero
## mode and match-over.
func configure(
	input_controller: TouchCommandController,
	camera_rig: RtsCameraController,
	interactive_check: Callable = Callable()
) -> void:
	_input_controller = input_controller
	_camera_rig = camera_rig
	_interactive_check = interactive_check
	_configured = true
	_ensure_overlay()
	if is_mobile_platform():
		_show_hint_once()


func get_rules() -> TouchGestureRules:
	return _rules


func is_suppressing_emulated_mouse() -> bool:
	return _suppress_emulated_mouse


func get_consumed_emulated_mouse_count() -> int:
	return _consumed_emulated_mouse


func was_touch_seen() -> bool:
	return _touch_seen


func get_command_gesture_count() -> int:
	return _command_gesture_count


func get_last_command_source() -> StringName:
	return _last_command_source


func get_last_command_position() -> Vector2:
	return _last_command_position


func is_hint_visible() -> bool:
	return _hint_visible


func get_hint_text() -> String:
	return HINT_TEXT


func is_ripple_active() -> bool:
	return _ripple_active


## True while fingers that started on HUD/UI (or while input was blocked) are
## still down and owning the gesture.
func has_passive_gesture() -> bool:
	return not _passive_indices.is_empty()


func get_ripple_layer() -> CanvasLayer:
	return _ripple_layer


func get_hint_layer() -> CanvasLayer:
	return _hint_layer


func get_hint_panel() -> PanelContainer:
	return _hint_panel


## True on Android/iOS (native or mobile web), used to show the touch hint
## without waiting for a first touch.
static func is_mobile_platform() -> bool:
	return (
		OS.has_feature("mobile")
		or OS.has_feature("web_android")
		or OS.has_feature("web_ios")
	)


static func reset_hint_session_for_tests() -> void:
	_hint_shown_this_session = false


## Cancels any active gesture, drops suppression and returns to idle.
func cancel_gesture() -> void:
	var had_gesture: bool = not _rules.is_idle()
	_rules.reset()
	_passive_indices.clear()
	_suppress_emulated_mouse = false
	if had_gesture:
		touch_gesture.emit(&"cancelled", Vector2.ZERO, {})


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		if _suppress_emulated_mouse:
			_consumed_emulated_mouse += 1
			if is_inside_tree():
				get_viewport().set_input_as_handled()
		return
	if not _configured or not is_inside_tree():
		return
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)


func _process(delta: float) -> void:
	_update_overlay(delta)
	if not _configured:
		return
	if not _can_handle_world_gestures():
		if not _rules.is_idle() or _suppress_emulated_mouse:
			cancel_gesture()
		return
	if _rules.get_state() == TouchGestureRules.State.ONE_FINGER:
		_apply_action(_rules.tick(_now_seconds()))


func _handle_screen_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		_handle_touch_press(touch.index, touch.position)
	else:
		_handle_touch_release(touch.index, touch.position)


func _handle_touch_press(index: int, position: Vector2) -> void:
	if not _can_handle_world_gestures():
		_passive_indices[index] = true
		return
	if not _passive_indices.is_empty():
		# A gesture that began over HUD/UI, or while input was blocked, stays
		# GUI-owned until every one of its fingers lifts.
		_passive_indices[index] = true
		return
	var was_idle: bool = _rules.is_idle()
	if was_idle:
		if _is_over_ui(position):
			_passive_indices[index] = true
			return
		_note_touch_seen()
	else:
		_begin_emulated_mouse_suppression()
	var action: Dictionary = _rules.press(index, position, _now_seconds())
	_apply_action(action)
	if _rules.requires_mouse_suppression():
		_begin_emulated_mouse_suppression()


func _handle_touch_release(index: int, position: Vector2) -> void:
	if _passive_indices.has(index):
		_passive_indices.erase(index)
		return
	if not _can_handle_world_gestures():
		if not _rules.is_idle() or _suppress_emulated_mouse:
			cancel_gesture()
		return
	var action: Dictionary = _rules.release(index, position, _now_seconds())
	_apply_action(action)
	if _rules.is_idle():
		_suppress_emulated_mouse = false


func _handle_screen_drag(drag: InputEventScreenDrag) -> void:
	if not _configured or _passive_indices.has(drag.index):
		return
	if not _can_handle_world_gestures():
		return
	_apply_action(_rules.drag(drag.index, drag.position, _now_seconds()))


func _can_handle_world_gestures() -> bool:
	if not _configured or not is_inside_tree():
		return false
	if _input_controller == null or not is_instance_valid(_input_controller):
		return false
	if not _input_controller.are_commands_enabled():
		return false
	if TextFocusGuard.is_text_input_focused(get_viewport()):
		return false
	if _interactive_check.is_valid() and not bool(_interactive_check.call()):
		return false
	return true


func _begin_emulated_mouse_suppression() -> void:
	if _input_controller != null and is_instance_valid(_input_controller):
		_input_controller.cancel_pointer_press()
	_suppress_emulated_mouse = true


func _note_touch_seen() -> void:
	if _touch_seen:
		return
	_touch_seen = true
	# Touch has no persistent pointer: stop mouse-edge panning from drifting
	# toward wherever the last touch happened to land.
	if _camera_rig != null and is_instance_valid(_camera_rig):
		_camera_rig.set_edge_pan_suppressed(true)
	_show_hint_once()


func _apply_action(action: Dictionary) -> void:
	if action.is_empty():
		return
	var kind: StringName = StringName(str(action.get("type", "")))
	match kind:
		&"multi_started":
			_begin_emulated_mouse_suppression()
			hide_hint()
			touch_gesture.emit(kind, action.get("centroid", Vector2.ZERO) as Vector2, action)
		&"long_press":
			_begin_emulated_mouse_suppression()
			_issue_context_command(action.get("position", Vector2.ZERO) as Vector2, &"long_press")
		&"two_finger_tap":
			_issue_context_command(action.get("position", Vector2.ZERO) as Vector2, &"two_finger_tap")
		&"multi_drag":
			_apply_camera_drag(action)
			touch_gesture.emit(kind, action.get("centroid", Vector2.ZERO) as Vector2, action)
		&"gesture_ended":
			touch_gesture.emit(kind, Vector2.ZERO, action)
		_:
			pass


func _apply_camera_drag(action: Dictionary) -> void:
	if _camera_rig == null or not is_instance_valid(_camera_rig):
		return
	var delta: Vector2 = action.get("pan_delta", Vector2.ZERO) as Vector2
	if not delta.is_zero_approx():
		_camera_rig.pan_by_screen_pixels(delta)
	var steps: float = float(action.get("zoom_steps", 0.0))
	if not is_zero_approx(steps):
		_camera_rig.zoom_by(steps)


func _issue_context_command(position: Vector2, source: StringName) -> void:
	if not _can_handle_world_gestures():
		return
	if _input_controller == null or not is_instance_valid(_input_controller):
		return
	_command_gesture_count += 1
	_last_command_position = position
	_last_command_source = source
	_spawn_ripple(position)
	hide_hint()
	_input_controller.handle_command(position, false)
	touch_gesture.emit(source, position, {"type": source, "position": position})


func _is_over_ui(position: Vector2) -> bool:
	if not is_inside_tree():
		return false
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return false
	var hovered: Control = viewport.gui_get_hovered_control()
	if hovered == null or not is_instance_valid(hovered) or not hovered.is_visible_in_tree():
		return false
	return hovered.get_global_rect().has_point(position)


func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) * 0.001


# --- Cosmetic overlay (ripple ring + first-touch hint) -----------------------

## Shows the touch hint immediately and marks it as seen for this session.
func show_hint() -> void:
	_ensure_overlay()
	_hint_shown_this_session = true
	_hint_visible = true
	_hint_remaining = HINT_DURATION_SECONDS
	if _hint_panel != null and is_instance_valid(_hint_panel):
		_hint_panel.visible = true
		_hint_panel.modulate.a = 1.0


func hide_hint() -> void:
	_hint_visible = false
	_hint_remaining = 0.0
	if _hint_panel != null and is_instance_valid(_hint_panel):
		_hint_panel.visible = false
		_hint_panel.modulate.a = 1.0


func _show_hint_once() -> void:
	if _hint_shown_this_session or _hint_visible:
		return
	show_hint()


func _spawn_ripple(position: Vector2) -> void:
	_ensure_overlay()
	if _ripple_view == null or not is_instance_valid(_ripple_view):
		return
	_ripple_view.center = position
	_ripple_view.progress = 0.0
	_ripple_view.active = true
	_ripple_view.queue_redraw()
	_ripple_elapsed = 0.0
	_ripple_active = true


func _update_overlay(delta: float) -> void:
	var step: float = maxf(delta, 0.0)
	if _ripple_active and _ripple_view != null and is_instance_valid(_ripple_view):
		_ripple_elapsed += step
		var progress: float = clampf(_ripple_elapsed / RIPPLE_DURATION_SECONDS, 0.0, 1.0)
		_ripple_view.progress = progress
		_ripple_view.queue_redraw()
		if progress >= 1.0:
			_ripple_active = false
			_ripple_view.active = false
			_ripple_view.queue_redraw()
	if _hint_visible and _hint_panel != null and is_instance_valid(_hint_panel):
		_hint_remaining -= step
		if _hint_remaining <= 0.0:
			hide_hint()
		elif _hint_remaining < HINT_FADE_SECONDS:
			_hint_panel.modulate.a = clampf(_hint_remaining / HINT_FADE_SECONDS, 0.0, 1.0)


func _ensure_overlay() -> void:
	if _ripple_layer != null and is_instance_valid(_ripple_layer):
		return
	_ripple_layer = CanvasLayer.new()
	_ripple_layer.name = "TouchRippleLayer"
	_ripple_layer.layer = RIPPLE_LAYER
	add_child(_ripple_layer)
	_ripple_view = RippleView.new()
	_ripple_view.name = "TouchRipple"
	_ripple_layer.add_child(_ripple_view)
	_ripple_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_hint_layer = CanvasLayer.new()
	_hint_layer.name = "TouchHintLayer"
	_hint_layer.layer = HINT_LAYER
	add_child(_hint_layer)
	_hint_panel = PanelContainer.new()
	_hint_panel.name = "TouchHint"
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.anchor_left = 0.5
	_hint_panel.anchor_right = 0.5
	_hint_panel.offset_left = -HINT_WIDTH * 0.5
	_hint_panel.offset_right = HINT_WIDTH * 0.5
	_hint_panel.offset_top = HINT_TOP_OFFSET
	_hint_panel.offset_bottom = HINT_TOP_OFFSET
	_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_panel.grow_vertical = Control.GROW_DIRECTION_END
	_hint_panel.add_theme_stylebox_override("panel", _make_hint_stylebox())
	_hint_layer.add_child(_hint_panel)
	_hint_label = Label.new()
	_hint_label.name = "TouchHintLabel"
	_hint_label.text = HINT_TEXT
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(16))
	_hint_label.add_theme_color_override("font_color", HINT_TEXT_COLOR)
	_hint_panel.add_child(_hint_label)
	_hint_panel.visible = false


func _make_hint_stylebox() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = HINT_BG_COLOR
	style.border_color = HINT_BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 9.0
	style.content_margin_bottom = 10.0
	return style
