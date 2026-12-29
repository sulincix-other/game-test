class_name PlacementHoldRotate
extends RefCounted
## Pure state machine for hold-right-mouse + drag rotation while placing a
## building. Pressing right starts a pending gesture; movement past
## [constant DRAG_THRESHOLD_PX] turns it into a drag and horizontal delta maps
## continuously to yaw; releasing after a drag keeps the preview, while a press
## and release without drag is reported as a tap (the caller cancels).

const DRAG_THRESHOLD_PX: float = 6.0
## Radians of yaw per horizontal pixel dragged (about 0.57 deg/px).
const RADIANS_PER_PIXEL: float = 0.01

var _pressed: bool = false
var _dragging: bool = false
var _last_position: Vector2 = Vector2.ZERO
var _accumulated_dx: float = 0.0
var _accumulated_distance: float = 0.0


## Horizontal drag delta in pixels -> yaw delta in radians (drag right turns
## the preview clockwise, i.e. negative Godot rotation.y). Non-finite or tiny
## input returns 0.
static func yaw_delta_for_dx(
	delta_x_px: float, radians_per_pixel: float = RADIANS_PER_PIXEL
) -> float:
	if not is_finite(delta_x_px) or not is_finite(radians_per_pixel):
		return 0.0
	if absf(delta_x_px) <= 0.0001 or absf(radians_per_pixel) <= 0.000001:
		return 0.0
	return -delta_x_px * radians_per_pixel


## Starts tracking a right-button press at [param position]. A second begin
## resets the gesture cleanly.
func begin(position: Vector2) -> void:
	_pressed = true
	_dragging = false
	_last_position = position
	_accumulated_dx = 0.0
	_accumulated_distance = 0.0


## Consumes pointer motion while the right button is held. Returns the yaw
## delta (radians) to apply this motion; 0 before the drag threshold or when no
## gesture is active. Once dragging, the pending accumulated horizontal delta is
## emitted first so rotation tracks the whole drag smoothly.
func update(position: Vector2) -> float:
	if not _pressed or not position.is_finite():
		return 0.0
	var delta: Vector2 = position - _last_position
	_last_position = position
	_accumulated_dx += delta.x
	_accumulated_distance += delta.length()
	if not _dragging:
		if _accumulated_distance < DRAG_THRESHOLD_PX:
			return 0.0
		_dragging = true
		var pending: float = _accumulated_dx
		_accumulated_dx = 0.0
		return yaw_delta_for_dx(pending)
	_accumulated_dx = 0.0
	return yaw_delta_for_dx(delta.x)


## Ends the gesture. Returns true when it was a drag (keep preview), false for
## a plain right-click tap (caller cancels placement) or when inactive.
func end() -> bool:
	var was_dragging: bool = _pressed and _dragging
	_pressed = false
	_dragging = false
	_accumulated_dx = 0.0
	_accumulated_distance = 0.0
	return was_dragging


## Drops the gesture without reporting a drag or tap (cancel/Esc/disable).
func cancel() -> void:
	_pressed = false
	_dragging = false
	_accumulated_dx = 0.0
	_accumulated_distance = 0.0


func is_pressed() -> bool:
	return _pressed


func is_dragging() -> bool:
	return _pressed and _dragging
