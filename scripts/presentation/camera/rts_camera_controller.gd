class_name RtsCameraController
extends Node3D
## Presentation-only RTS camera rig.
##
## The rig's own position is the focus point on the ground and rotation.y is the
## yaw. A child Camera3D sits behind and above the focus, pitched down so it
## always looks at the focus. The camera never owns gameplay state; gameplay
## reads the focus point and yaw for spawning or selection helpers.
##
## Input routing: only `_unhandled_input` (wheel zoom, middle-mouse drag) and
## polled actions (keyboard pan) are used, so events consumed by UI Controls
## never move the camera. Map rotation via Q/E has been removed; the rig keeps
## its authored starting yaw for the whole match.

const CAMERA_FOV_DEGREES: float = 45.0
const CAMERA_NEAR: float = 0.1
const CAMERA_FAR: float = 400.0
const FOCUS_SNAP_EPSILON_SQUARED: float = 0.000001
## A wheel notch moves `zoom_step * clamp(distance / starting_distance, MIN, MAX)`
## metres, so zooming feels proportional: fine near the ground, fast when far.
const ZOOM_STEP_DISTANCE_SCALE_MIN: float = 0.5
const ZOOM_STEP_DISTANCE_SCALE_MAX: float = 2.0
## Keyboard/edge pan scales with zoom distance inside these multiples so far
## zoom does not feel sluggish and near zoom stays controllable.
const PAN_DISTANCE_SCALE_MIN: float = 0.8
const PAN_DISTANCE_SCALE_MAX: float = 1.8

@export var pan_speed: float = 18.0
@export var edge_pan_margin: float = 14.0
@export var edge_pan_speed: float = 20.0
@export var drag_sensitivity: float = 0.0025
## Nominal metres per wheel notch at [member starting_distance]; the effective
## step scales with distance (min->max takes ~12-14 notches at 1.0x setting).
@export var zoom_step: float = 4.0
@export var min_distance: float = 12.0
@export var max_distance: float = 60.0
@export var starting_distance: float = 32.0
@export var starting_yaw_degrees: float = 35.0
@export var pitch_degrees: float = 52.0
@export var smooth_speed: float = 12.0
@export var edge_pan_enabled: bool = true

## Ground-plane XZ limits for the focus point (Rect2.position is min X/Z, size is extents).
var focus_bounds: Rect2 = Rect2(-20.0, -17.0, 40.0, 34.0)

var _camera: Camera3D
var _focus_current: Vector3 = Vector3.ZERO
var _focus_target: Vector3 = Vector3.ZERO
var _distance_current: float = 32.0
var _distance_target: float = 32.0
var _yaw: float = 0.0
var _dragging: bool = false
var _initialized: bool = false
var _edge_pan_suppressed: bool = false
var _camera_prepared: bool = false
var _applied_valid: bool = false
var _applied_focus: Vector3 = Vector3.ZERO
var _applied_distance: float = NAN
var _applied_yaw: float = NAN


func _ready() -> void:
	_ensure_camera()
	if not _initialized:
		_initialize_from_exports()
		if is_inside_tree():
			# Start from wherever the rig was placed in the scene, clamped to bounds.
			_focus_current = _clamp_focus(global_position)
			_focus_target = _focus_current
		_initialized = true
	_apply_transform()
	if not _camera.current:
		_camera.current = true


func _process(delta: float) -> void:
	if _camera == null or not is_instance_valid(_camera) or not _camera_prepared:
		_ensure_camera()
	_ensure_initialized()

	# Polled input bypasses GUI focus, so yield while a text field is focused
	# (typing WASD in chat or the Help search must never move the camera).
	if not is_text_input_focus_blocking():
		var key_pan: Vector2 = _poll_keyboard_pan()
		if not key_pan.is_zero_approx():
			_apply_planar_pan(key_pan, get_effective_pan_speed(), delta)

		var edge_pan: Vector2 = _poll_edge_pan()
		if not edge_pan.is_zero_approx():
			_apply_planar_pan(
				edge_pan, edge_pan_speed * _pan_speed_multiplier() * get_distance_pan_multiplier(), delta
			)
	else:
		_dragging = false

	_smooth_toward_targets(delta)
	_apply_transform()


func _unhandled_input(event: InputEvent) -> void:
	if is_text_input_focus_blocking():
		_dragging = false
		return
	if event.is_action_pressed("camera_zoom_in"):
		zoom_by(1.0)
		_consume_event()
		return
	if event.is_action_pressed("camera_zoom_out"):
		zoom_by(-1.0)
		_consume_event()
		return
	if event.is_action_pressed("camera_drag"):
		# Reaching _unhandled_input means no UI Control consumed the press.
		_dragging = true
		_consume_event()
		return
	if event.is_action_released("camera_drag"):
		_dragging = false
		return
	if _dragging and event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_drag_pan_by_pixels(motion.relative)
		_consume_event()


## True while an editable text field owns GUI focus (camera input paused).
func is_text_input_focus_blocking() -> bool:
	return TextFocusGuard.has_text_focus(self)


func _notification(what: int) -> void:
	# A release can be lost when the window loses focus mid-drag.
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_dragging = false


## Restricts focus to the given ground-plane rectangle. Accepts any Rect2 orientation.
func configure_bounds(bounds: Rect2) -> void:
	focus_bounds = bounds
	if not _initialized:
		return
	_focus_target = _clamp_focus(_focus_target)
	_focus_current = _clamp_focus(_focus_current)
	_apply_transform()


## Snaps the focus point (and the rig) immediately, bypassing smoothing.
func set_focus_immediate(point: Vector3) -> void:
	_ensure_initialized()
	var clamped: Vector3 = _clamp_focus(point)
	_focus_current = clamped
	_focus_target = clamped
	_apply_transform()


## Current (smoothed) ground focus point. Equals the rig's world position.
func get_focus_point() -> Vector3:
	_ensure_initialized()
	return _focus_current


## Current yaw in radians (rotation.y of the rig).
func get_yaw_radians() -> float:
	_ensure_initialized()
	return _yaw


## Child camera used for picking and rendering.
func get_camera() -> Camera3D:
	_ensure_camera()
	return _camera


## Effective keyboard pan speed after the live GameSettings multiplier and the
## distance-based pan scaling ([method get_distance_pan_multiplier]).
func get_effective_pan_speed() -> float:
	return pan_speed * _pan_speed_multiplier() * get_distance_pan_multiplier()


## Effective zoom step after the live GameSettings multiplier. This is the
## nominal step at [member starting_distance]; [method get_zoom_step_at_distance]
## returns the distance-scaled step actually applied by [method zoom_by].
func get_effective_zoom_step() -> float:
	return zoom_step * float(GameSettings.get_value(&"camera_zoom_speed"))


## Pan speed multiplier relative to [member starting_distance]: 1.0 at the
## starting distance, clamped to PAN_DISTANCE_SCALE_MIN..MAX so far zoom pans
## faster and near zoom stays controllable.
func get_distance_pan_multiplier() -> float:
	_ensure_initialized()
	var reference: float = maxf(starting_distance, 0.001)
	return clampf(_distance_current / reference, PAN_DISTANCE_SCALE_MIN, PAN_DISTANCE_SCALE_MAX)


## World-space metres moved per wheel notch at the given rig [param distance].
func get_zoom_step_at_distance(distance: float) -> float:
	var reference: float = maxf(starting_distance, 0.001)
	var scale: float = clampf(
		distance / reference, ZOOM_STEP_DISTANCE_SCALE_MIN, ZOOM_STEP_DISTANCE_SCALE_MAX
	)
	return get_effective_zoom_step() * scale


## True when the rig allows edge panning and the user setting enables it.
func is_edge_pan_active() -> bool:
	return edge_pan_enabled and bool(GameSettings.get_value(&"camera_edge_pan"))


## Touch input has no persistent pointer, so edge panning (which polls the
## emulated mouse position) is suppressed once a touch device is in use.
## Keyboard/WASD pan, wheel zoom and touch pan/pinch remain fully available.
func set_edge_pan_suppressed(suppressed: bool) -> void:
	_edge_pan_suppressed = suppressed


func is_edge_pan_suppressed() -> bool:
	return _edge_pan_suppressed


## Effective smoothing rate: 0 when reduced_motion is enabled, which snaps pan
## and zoom directly to their targets instead of easing toward them.
func get_effective_smooth_speed() -> float:
	if GameSettings.is_reduced_motion():
		return 0.0
	return smooth_speed


## Positive steps zoom in (reduce distance), negative steps zoom out.
## Each step scales with the current target distance, then clamps to
## [member min_distance]..[member max_distance] on every path.
func zoom_by(steps: float) -> void:
	_ensure_initialized()
	if is_zero_approx(steps):
		return
	var step_world: float = get_zoom_step_at_distance(_distance_target)
	_distance_target = _clamp_distance(_distance_target - steps * step_world)


## Shifts the desired focus by a world-space ground offset (Y is ignored).
func pan_by_world_offset(offset: Vector3) -> void:
	_ensure_initialized()
	if is_zero_approx(offset.x) and is_zero_approx(offset.z):
		return
	_focus_target = _clamp_focus(_focus_target + Vector3(offset.x, 0.0, offset.z))


## Rotates the rig around Y by the given radians (programmatic/scripted use
## only; player Q/E rotation input was removed). Positive turns the view left.
func rotate_by(radians: float) -> void:
	_ensure_initialized()
	if is_zero_approx(radians):
		return
	_yaw = wrapf(_yaw + radians, -PI, PI)
	_apply_transform()


func _ensure_camera() -> void:
	if _camera != null and is_instance_valid(_camera):
		if _camera_prepared:
			return
	else:
		_camera = null
		_camera_prepared = false
		_applied_valid = false
		for child: Node in get_children():
			if child is Camera3D:
				_camera = child as Camera3D
				break
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		_camera.near = CAMERA_NEAR
		_camera.far = CAMERA_FAR
		add_child(_camera)
	# Camera projection/far plane are prepared once per camera instance instead
	# of re-writing properties every frame.
	_camera.fov = CAMERA_FOV_DEGREES
	# The rig can zoom out to 60 m and look across large maps; never let a legacy
	# scene-authored far plane (150 m) clip terrain beyond the focus.
	if _camera.far < CAMERA_FAR:
		_camera.far = CAMERA_FAR
	_camera_prepared = true


func _initialize_from_exports() -> void:
	_distance_current = _clamp_distance(starting_distance)
	_distance_target = _distance_current
	_yaw = wrapf(deg_to_rad(starting_yaw_degrees), -PI, PI)
	_focus_current = _clamp_focus(Vector3.ZERO)
	_focus_target = _focus_current


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialize_from_exports()
	_initialized = true


func _apply_transform() -> void:
	if (
		_applied_valid
		and _applied_focus.is_equal_approx(_focus_current)
		and is_equal_approx(_applied_distance, _distance_current)
		and is_equal_approx(_applied_yaw, _yaw)
	):
		return
	position = _focus_current
	rotation = Vector3(0.0, _yaw, 0.0)
	if _camera == null or not is_instance_valid(_camera):
		return
	var pitch: float = deg_to_rad(pitch_degrees)
	_camera.position = Vector3(
		0.0,
		_distance_current * sin(pitch),
		_distance_current * cos(pitch)
	)
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)
	_applied_valid = true
	_applied_focus = _focus_current
	_applied_distance = _distance_current
	_applied_yaw = _yaw


func _clamp_focus(point: Vector3) -> Vector3:
	var min_x: float = minf(focus_bounds.position.x, focus_bounds.end.x)
	var max_x: float = maxf(focus_bounds.position.x, focus_bounds.end.x)
	var min_z: float = minf(focus_bounds.position.y, focus_bounds.end.y)
	var max_z: float = maxf(focus_bounds.position.y, focus_bounds.end.y)
	return Vector3(
		clampf(point.x, min_x, max_x),
		point.y,
		clampf(point.z, min_z, max_z)
	)


func _clamp_distance(value: float) -> float:
	var low: float = minf(min_distance, max_distance)
	var high: float = maxf(min_distance, max_distance)
	return clampf(value, low, high)


func _yaw_right() -> Vector3:
	return Vector3(cos(_yaw), 0.0, -sin(_yaw))


func _yaw_forward() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw))


func _apply_planar_pan(pan_input: Vector2, speed: float, delta: float) -> void:
	# pan_input.x: +1 = right, pan_input.y: +1 = toward the bottom of the screen.
	var clamped_input: Vector2 = pan_input.limit_length(1.0)
	var offset: Vector3 = (
		_yaw_right() * clamped_input.x - _yaw_forward() * clamped_input.y
	) * speed * delta
	pan_by_world_offset(offset)


func _smooth_toward_targets(delta: float) -> void:
	if (
		_focus_current.is_equal_approx(_focus_target)
		and is_equal_approx(_distance_current, _distance_target)
	):
		return
	_focus_target = _clamp_focus(_focus_target)
	_distance_target = _clamp_distance(_distance_target)
	var blend: float = 1.0
	var effective_speed: float = get_effective_smooth_speed()
	if effective_speed > 0.0:
		blend = 1.0 - exp(-effective_speed * maxf(delta, 0.0))
	_focus_current = _clamp_focus(_focus_current.lerp(_focus_target, blend))
	if _focus_current.distance_squared_to(_focus_target) <= FOCUS_SNAP_EPSILON_SQUARED:
		_focus_current = _focus_target
	_distance_current = _clamp_distance(lerpf(_distance_current, _distance_target, blend))


func _poll_keyboard_pan() -> Vector2:
	# Input.get_vector(negative_x, positive_x, negative_y, positive_y); y < 0 is "up".
	return Input.get_vector("camera_pan_left", "camera_pan_right", "camera_pan_up", "camera_pan_down")


func _pan_speed_multiplier() -> float:
	return float(GameSettings.get_value(&"camera_pan_speed"))


func _poll_edge_pan() -> Vector2:
	if not is_edge_pan_active() or _edge_pan_suppressed:
		return Vector2.ZERO
	if DisplayServer.get_name() == "headless":
		return Vector2.ZERO
	if not is_inside_tree():
		return Vector2.ZERO
	var viewport: Viewport = get_viewport()
	if viewport == null or viewport.gui_get_hovered_control() != null:
		return Vector2.ZERO
	var viewport_size: Vector2 = viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0 or edge_pan_margin <= 0.0:
		return Vector2.ZERO
	var mouse_position: Vector2 = viewport.get_mouse_position()
	if not Rect2(Vector2.ZERO, viewport_size).has_point(mouse_position):
		return Vector2.ZERO
	var edge: Vector2 = Vector2.ZERO
	if mouse_position.x < edge_pan_margin:
		edge.x = -1.0 + clampf(mouse_position.x / edge_pan_margin, 0.0, 1.0)
	elif mouse_position.x > viewport_size.x - edge_pan_margin:
		edge.x = 1.0 - clampf((viewport_size.x - mouse_position.x) / edge_pan_margin, 0.0, 1.0)
	if mouse_position.y < edge_pan_margin:
		edge.y = -1.0 + clampf(mouse_position.y / edge_pan_margin, 0.0, 1.0)
	elif mouse_position.y > viewport_size.y - edge_pan_margin:
		edge.y = 1.0 - clampf((viewport_size.y - mouse_position.y) / edge_pan_margin, 0.0, 1.0)
	return edge.limit_length(1.0)


## Pans the ground focus so world content follows a screen-space drag of
## [param pixel_delta] (for example a two-finger pan centroid delta). Uses the
## live yaw and zoom distance, and always clamps to [member focus_bounds].
func pan_by_screen_pixels(pixel_delta: Vector2) -> void:
	if pixel_delta.is_zero_approx():
		return
	_ensure_initialized()
	# Content follows the fingers: dragging right moves the focus left, dragging
	# down moves the focus forward (toward the top of the screen).
	var world_offset: Vector3 = (
		-_yaw_right() * pixel_delta.x + _yaw_forward() * pixel_delta.y
	) * drag_sensitivity * _distance_current
	pan_by_world_offset(world_offset)


func _drag_pan_by_pixels(relative: Vector2) -> void:
	pan_by_screen_pixels(relative)


func _consume_event() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()
