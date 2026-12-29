extends RefCounted
## Right-button hold + drag rotation gesture routing for [SkirmishInputController].
## Pure presentation input glue; the placer/world still own validation. Returns
## true when the event was consumed by the placement rotation gesture.


## Handles right-button press/release and held-motion rotation while any
## building is being placed. A right-click tap without drag cancels placement
## (legacy behaviour); a drag release keeps the rotated preview.
static func handle_event(
	controller: Node, event: InputEvent, gesture: PlacementHoldRotate
) -> bool:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if not key.pressed or key.echo or not key.shift_pressed:
			return false
		if not bool(controller.call("is_build_mode")):
			return false
		var code: int = key.keycode if key.keycode != 0 else key.physical_keycode
		if code == KEY_Q:
			controller.call("rotate_build_preview", -1, false)
			return true
		if code == KEY_E:
			controller.call("rotate_build_preview", 1, false)
			return true
		return false
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse.button_index != MOUSE_BUTTON_RIGHT:
			return false
		if not bool(controller.call("is_build_mode")):
			return false
		if mouse.pressed:
			var press_placer: SkirmishBuildPlacer = controller.call("get_build_placer") as SkirmishBuildPlacer
			if press_placer == null:
				return false
			if press_placer.is_wall_drag_tracking() or press_placer.is_wall_drag_dragging():
				return false
			gesture.begin(mouse.position)
			return true
		if not gesture.is_pressed():
			return false
		var dragged: bool = gesture.end()
		if not dragged:
			var release_placer: SkirmishBuildPlacer = controller.call("get_build_placer") as SkirmishBuildPlacer
			if release_placer != null:
				release_placer.cancel()
		return true
	if event is InputEventMouseMotion:
		if not gesture.is_pressed():
			return false
		if not bool(controller.call("is_build_mode")):
			gesture.cancel()
			return false
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var placer: SkirmishBuildPlacer = controller.call("get_build_placer") as SkirmishBuildPlacer
		if placer == null or not placer.is_active():
			gesture.cancel()
			return false
		var delta_yaw: float = gesture.update(motion.position)
		if (
			not is_zero_approx(delta_yaw)
			and not placer.is_wall_drag_tracking()
			and not placer.is_wall_drag_dragging()
		):
			placer.set_preview_yaw(placer.get_preview_yaw() + delta_yaw)
		return true
	return false
