extends "res://tests/framework/test_case.gd"
## Headless tests for the presentation-only RTS camera rig.

const TEST_BOUNDS := Rect2(-20.0, -17.0, 40.0, 34.0)
const MISSING_SETTINGS_PATH: String = "user://__missing_camera_test_settings.cfg"


func before_each() -> void:
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func after_each() -> void:
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func test_rig_builds_camera_looking_at_focus() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.configure_bounds(TEST_BOUNDS)
	rig.set_focus_immediate(Vector3(2.0, 0.0, -3.0))
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	assert_not_null(camera, "rig must expose its Camera3D")
	if camera == null:
		return
	assert_true(camera.current, "camera should be active for viewport projection")
	assert_almost_eq(rig.get_focus_point().x, 2.0)
	assert_almost_eq(rig.get_focus_point().z, -3.0)
	var to_focus: Vector3 = (rig.global_position - camera.global_position).normalized()
	var view_forward: Vector3 = -camera.global_transform.basis.z
	assert_almost_eq(view_forward.dot(to_focus), 1.0, 0.001, "camera forward should aim at the focus")


func test_focus_and_yaw_are_clamped_to_bounds() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.configure_bounds(TEST_BOUNDS)
	rig.set_focus_immediate(Vector3(100.0, 0.0, -100.0))
	assert_almost_eq(rig.get_focus_point().x, 20.0)
	assert_almost_eq(rig.get_focus_point().z, -17.0)
	rig.set_focus_immediate(Vector3(-100.0, 0.0, 100.0))
	assert_almost_eq(rig.get_focus_point().x, -20.0)
	assert_almost_eq(rig.get_focus_point().z, 17.0)
	rig.rotate_by(deg_to_rad(120.0))
	assert_almost_eq(rig.get_yaw_radians(), deg_to_rad(155.0), 0.001)
	rig.rotate_by(deg_to_rad(360.0))
	assert_true(rig.get_yaw_radians() >= -PI and rig.get_yaw_radians() <= PI, "yaw must stay wrapped")


func test_pan_offset_moves_focus_and_respects_bounds() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	rig.configure_bounds(TEST_BOUNDS)
	rig.set_focus_immediate(Vector3.ZERO)
	rig.pan_by_world_offset(Vector3(5.0, 99.0, 4.0))
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_focus_point().x, 5.0)
	assert_almost_eq(rig.get_focus_point().z, 4.0)
	assert_almost_eq(rig.get_focus_point().y, 0.0, 0.001, "ground pan ignores Y input")
	rig.pan_by_world_offset(Vector3(100.0, 0.0, 100.0))
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_focus_point().x, 20.0)
	assert_almost_eq(rig.get_focus_point().z, 17.0)


func test_zoom_steps_clamp_distance() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	var initial_distance: float = camera.position.length()
	assert_almost_eq(initial_distance, rig.starting_distance, 0.01)
	rig.zoom_by(100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), rig.min_distance, 0.01, "zoom-in clamps to min_distance")
	rig.zoom_by(-100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), rig.max_distance, 0.01, "zoom-out clamps to max_distance")


func test_wheel_and_drag_input_events_modify_camera() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	rig.configure_bounds(TEST_BOUNDS)
	rig.set_focus_immediate(Vector3.ZERO)
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	var start_distance: float = camera.position.length()

	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	rig._unhandled_input(wheel)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), start_distance - rig.zoom_step, 0.01, "wheel up should zoom in one step")

	var yaw_before: float = rig.get_yaw_radians()
	var right_before: Vector3 = Vector3(cos(yaw_before), 0.0, -sin(yaw_before))
	rig.set_focus_immediate(Vector3.ZERO)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_MIDDLE
	press.pressed = true
	rig._unhandled_input(press)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(40.0, 0.0)
	rig._unhandled_input(motion)
	await get_scene_tree().process_frame
	var delta: Vector3 = rig.get_focus_point()
	assert_less_equal(delta.length(), 5.0)
	assert_true(delta.dot(-right_before) > 0.0, "dragging right should move the focus left relative to view")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_MIDDLE
	release.pressed = false
	rig._unhandled_input(release)
	var pause_focus: Vector3 = rig.get_focus_point()
	rig._unhandled_input(motion)
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_focus_point().distance_to(pause_focus), 0.0, 0.001, "motion after release must not drag")


func test_q_and_e_do_not_rotate_camera() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.configure_bounds(TEST_BOUNDS)
	rig.set_focus_immediate(Vector3.ZERO)
	rig.edge_pan_enabled = false
	await get_scene_tree().process_frame
	var start_yaw: float = rig.get_yaw_radians()
	for key: Key in [KEY_Q, KEY_E]:
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			event.pressed = pressed
			rig._unhandled_input(event)
			get_scene_tree().root.push_input(event)
			await get_scene_tree().process_frame
	for _index: int in range(4):
		await get_scene_tree().process_frame
	assert_almost_eq(rig.get_yaw_radians(), start_yaw, 0.0001, "Q/E never rotate the RTS camera")
	assert_almost_eq(
		rig.get_yaw_radians(), deg_to_rad(rig.starting_yaw_degrees), 0.0001,
		"camera keeps its authored starting yaw"
	)


func test_text_field_focus_blocks_polled_pan_and_zoom() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	rig.configure_bounds(TEST_BOUNDS)
	rig.set_focus_immediate(Vector3.ZERO)
	rig.edge_pan_enabled = false
	var edit := LineEdit.new()
	edit.name = "FocusField"
	rig.add_child(edit)
	await get_scene_tree().process_frame
	edit.grab_focus()
	await get_scene_tree().process_frame
	assert_true(TextFocusGuard.is_text_input_focused(rig.get_viewport()), "line edit owns focus")
	assert_true(rig.is_text_input_focus_blocking(), "rig reports text focus blocking")
	var start_focus: Vector3 = rig.get_focus_point()
	var start_yaw: float = rig.get_yaw_radians()
	var camera: Camera3D = rig.get_camera()
	assert_not_null(camera)
	if camera == null:
		edit.release_focus()
		return
	var start_distance: float = camera.position.length()
	Input.action_press("camera_pan_right")
	Input.action_press("camera_pan_up")
	var zoom := InputEventAction.new()
	zoom.action = &"camera_zoom_in"
	zoom.pressed = true
	rig._unhandled_input(zoom)
	for _index: int in range(4):
		await get_scene_tree().process_frame
	var held_focus: Vector3 = rig.get_focus_point()
	var held_yaw: float = rig.get_yaw_radians()
	var held_distance: float = camera.position.length()
	edit.release_focus()
	await get_scene_tree().process_frame
	assert_false(rig.is_text_input_focus_blocking(), "blur unblocks the camera")
	for _index: int in range(3):
		await get_scene_tree().process_frame
	Input.action_release("camera_pan_right")
	Input.action_release("camera_pan_up")
	assert_almost_eq(held_focus.distance_to(start_focus), 0.0, 0.0001, "text focus blocks polled pan")
	assert_almost_eq(held_yaw, start_yaw, 0.0001, "yaw stays fixed while focus is held")
	assert_almost_eq(held_distance, start_distance, 0.001, "text focus blocks zoom input")
	assert_greater(rig.get_focus_point().distance_to(held_focus), 0.05, "camera pans again after blur")
	assert_almost_eq(rig.get_yaw_radians(), held_yaw, 0.0001, "yaw never drifts after blur")
	edit.queue_free()


func test_effective_speeds_follow_game_settings_live() -> void:
	var rig: RtsCameraController = _spawn_rig()
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed, 0.001, "default pan multiplier 1.0")
	assert_almost_eq(rig.get_effective_zoom_step(), rig.zoom_step, 0.001, "default zoom multiplier 1.0")
	assert_true(rig.is_edge_pan_active(), "edge pan active by default")
	GameSettings.set_value(&"camera_pan_speed", 1.5)
	GameSettings.set_value(&"camera_zoom_speed", 0.5)
	GameSettings.set_value(&"camera_edge_pan", false)
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed * 1.5, 0.001, "pan speed reflects setting")
	assert_almost_eq(rig.get_effective_zoom_step(), rig.zoom_step * 0.5, 0.001, "zoom step reflects setting")
	assert_false(rig.is_edge_pan_active(), "edge pan disabled by setting")
	rig.edge_pan_enabled = false
	GameSettings.set_value(&"camera_edge_pan", true)
	assert_false(rig.is_edge_pan_active(), "rig edge_pan_enabled still gates edge pan")
	rig.smooth_speed = 0.0
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	var before: float = camera.position.length()
	rig.zoom_by(1.0)
	await get_scene_tree().process_frame
	var expected: float = clampf(before - rig.zoom_step * 0.5, rig.min_distance, rig.max_distance)
	assert_almost_eq(camera.position.length(), expected, 0.01, "zoom_by uses the effective zoom step")


func test_expanded_view_distance_defaults() -> void:
	var rig: RtsCameraController = _spawn_rig()
	await get_scene_tree().process_frame
	assert_greater(rig.max_distance, 36.0, "max view distance raised past the old 36 m limit")
	assert_almost_eq(rig.max_distance, 60.0, 0.001, "default max distance is 60 m")
	assert_true(rig.min_distance >= 10.0 and rig.min_distance <= 12.0, "min distance stays in the 10-12 m band")
	assert_almost_eq(rig.min_distance, 12.0, 0.001, "default min distance is 12 m")
	assert_almost_eq(rig.starting_distance, 32.0, 0.001, "default starting distance is 32 m")
	assert_true(rig.starting_distance > rig.min_distance and rig.starting_distance < rig.max_distance)
	var camera: Camera3D = rig.get_camera()
	assert_almost_eq(camera.position.length(), rig.starting_distance, 0.01, "rig starts at starting_distance")
	assert_almost_eq(camera.fov, RtsCameraController.CAMERA_FOV_DEGREES, 0.001, "FOV unchanged")
	assert_greater(camera.far, rig.max_distance * 2.0, "far plane clears max zoom and map depth")


func test_scene_camera_rig_exports_meet_new_targets() -> void:
	var expectations: Dictionary = {
		"res://scenes/match/skirmish_match.tscn": {"min": 12.0, "max": 60.0, "start": 32.0},
		"res://scenes/match/network_skirmish_match.tscn": {"min": 12.0, "max": 60.0, "start": 32.0},
	}
	for scene_path: String in expectations.keys():
		var expected: Dictionary = expectations[scene_path] as Dictionary
		var packed: PackedScene = load(scene_path) as PackedScene
		assert_not_null(packed, "%s loads" % scene_path)
		if packed == null:
			continue
		var instance: Node = packed.instantiate()
		var rig: RtsCameraController = instance.get_node_or_null("CameraRig") as RtsCameraController
		assert_not_null(rig, "%s has a CameraRig" % scene_path)
		if rig != null:
			assert_greater(rig.max_distance, 36.0, "%s max_distance exceeds the old 36 m limit" % scene_path)
			assert_almost_eq(rig.max_distance, float(expected["max"]), 0.001, "%s max_distance" % scene_path)
			assert_almost_eq(rig.min_distance, float(expected["min"]), 0.001, "%s min_distance" % scene_path)
			assert_almost_eq(rig.starting_distance, float(expected["start"]), 0.001, "%s starting_distance" % scene_path)
			assert_true(rig.starting_distance >= 30.0 and rig.starting_distance <= 34.0, "%s starts in the 30-34 m band" % scene_path)
			assert_true(rig.starting_distance > rig.min_distance and rig.starting_distance < rig.max_distance)
		instance.free()


func test_rig_raises_legacy_scene_camera_far_plane() -> void:
	var rig: RtsCameraController = _spawn_rig()
	var camera: Camera3D = rig.get_camera()
	camera.far = 150.0
	rig._ensure_camera()
	await get_scene_tree().process_frame
	assert_greater(camera.far, camera.position.length() * 2.0, "far plane covers the extended view")
	assert_almost_eq(camera.far, RtsCameraController.CAMERA_FAR, 0.01, "legacy 150 m far plane is raised to CAMERA_FAR")
	camera.far = 500.0
	rig._ensure_camera()
	assert_almost_eq(camera.far, 500.0, 0.01, "a larger custom far plane is never reduced")


func test_proportional_zoom_steps_and_wheel_notch_count() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	assert_almost_eq(rig.get_zoom_step_at_distance(rig.starting_distance), rig.zoom_step, 0.001, "nominal step at starting distance")
	assert_almost_eq(rig.get_zoom_step_at_distance(rig.max_distance), rig.zoom_step * 1.875, 0.001, "step scales up at max distance")
	assert_almost_eq(rig.get_zoom_step_at_distance(rig.min_distance), rig.zoom_step * 0.5, 0.001, "step floors at 0.5x at min distance")
	assert_greater(rig.get_zoom_step_at_distance(40.0), rig.get_zoom_step_at_distance(20.0), "step grows monotonically with distance")

	# Zoom all the way in, then count wheel notches back out to max.
	rig.zoom_by(100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), rig.min_distance, 0.01, "starts at min distance")
	var notches_out: int = await _wheel_until_limit(rig, MOUSE_BUTTON_WHEEL_DOWN)
	assert_almost_eq(camera.position.length(), rig.max_distance, 0.01, "wheel zoom-out reaches the new max distance")
	assert_true(notches_out >= 10 and notches_out <= 14, "min->max takes 10-14 wheel notches (got %d)" % notches_out)
	var notches_in: int = await _wheel_until_limit(rig, MOUSE_BUTTON_WHEEL_UP)
	assert_almost_eq(camera.position.length(), rig.min_distance, 0.01, "wheel zoom-in reaches min distance")
	assert_true(notches_in >= 10 and notches_in <= 14, "max->min takes 10-14 wheel notches (got %d)" % notches_in)


func test_max_zoom_wheel_never_exceeds_max_distance_or_ground() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	rig.configure_bounds(TEST_BOUNDS)
	rig.set_focus_immediate(Vector3.ZERO)
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	for _index: int in range(30):
		rig._unhandled_input(_wheel_event(MOUSE_BUTTON_WHEEL_DOWN))
		await get_scene_tree().process_frame
		assert_less_equal(camera.position.length(), rig.max_distance + 0.001, "distance never exceeds max_distance")
	assert_almost_eq(camera.position.length(), rig.max_distance, 0.01, "30 wheel notches clamp at the new max")
	assert_greater(camera.global_position.y, 0.0, "camera stays above ground at max zoom")
	var to_focus: Vector3 = (rig.global_position - camera.global_position).normalized()
	var view_forward: Vector3 = -camera.global_transform.basis.z
	assert_almost_eq(view_forward.dot(to_focus), 1.0, 0.001, "camera still aims at the focus at max zoom")
	assert_almost_eq(camera.position.y, rig.max_distance * sin(deg_to_rad(rig.pitch_degrees)), 0.01, "boom height matches pitch at max zoom")
	assert_false(camera.is_position_behind(rig.get_focus_point()), "focus stays in front of the camera at max zoom")


func test_programmatic_distance_limit_changes_are_respected() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	rig.zoom_by(-100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), 60.0, 0.01, "reaches default max first")
	rig.max_distance = 40.0
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), 40.0, 0.01, "lowering max_distance clamps the live distance")
	rig.zoom_by(-100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), 40.0, 0.01, "zoom_by clamps to the lowered max_distance")
	rig.max_distance = 72.0
	rig.zoom_by(-100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), 72.0, 0.01, "zoom_by uses a raised max_distance")
	rig.min_distance = 20.0
	rig.zoom_by(100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), 20.0, 0.01, "zoom_by clamps to a raised min_distance")
	rig.max_distance = 18.0
	rig.zoom_by(-100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), 20.0, 0.01, "inverted limits clamp zoom-out to the higher bound")
	rig.zoom_by(100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(camera.position.length(), 18.0, 0.01, "inverted limits clamp zoom-in to the lower bound")


func test_pan_speed_scales_with_view_distance() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_distance_pan_multiplier(), 1.0, 0.001, "pan multiplier is 1.0 at starting distance")
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed, 0.001, "start pan speed equals pan_speed")
	rig.zoom_by(-100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_distance_pan_multiplier(), 1.8, 0.001, "far zoom clamps the pan multiplier at 1.8x")
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed * 1.8, 0.001, "far zoom pans faster")
	rig.zoom_by(100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_distance_pan_multiplier(), 0.8, 0.001, "near zoom clamps the pan multiplier at 0.8x")
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed * 0.8, 0.001, "near zoom pans slower")
	GameSettings.set_value(&"camera_pan_speed", 1.5)
	rig.zoom_by(-100.0)
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed * 1.5 * 1.8, 0.001, "setting and distance multipliers stack")


func test_focus_bounds_cover_large_map_at_new_max_zoom() -> void:
	var rig: RtsCameraController = _spawn_rig()
	rig.smooth_speed = 0.0
	await get_scene_tree().process_frame
	var playable_size: Vector2 = MapSizePreset.get_preset(MapSizePreset.ID_HUGE)["playable_size"] as Vector2
	var huge_bounds := Rect2(-playable_size * 0.5, playable_size)
	rig.configure_bounds(huge_bounds)
	rig.zoom_by(-100.0)
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	assert_almost_eq(camera.position.length(), rig.max_distance, 0.01, "max zoom reached on huge bounds")
	var corners: Array[Vector2] = [
		huge_bounds.position,
		Vector2(huge_bounds.end.x, huge_bounds.position.y),
		huge_bounds.end,
		Vector2(huge_bounds.position.x, huge_bounds.end.y),
	]
	for corner: Vector2 in corners:
		rig.set_focus_immediate(Vector3(corner.x, 0.0, corner.y))
		assert_almost_eq(rig.get_focus_point().x, corner.x, 0.001, "corner X reachable at max zoom")
		assert_almost_eq(rig.get_focus_point().z, corner.y, 0.001, "corner Z reachable at max zoom")
		assert_almost_eq(camera.position.length(), rig.max_distance, 0.01, "bounds changes never alter zoom distance")
		assert_greater(camera.global_position.y, 0.0, "camera above ground at map corners")
		var to_focus: Vector3 = (rig.global_position - camera.global_position).normalized()
		assert_almost_eq((-camera.global_transform.basis.z).dot(to_focus), 1.0, 0.001, "aim stays on focus at corners")
	rig.set_focus_immediate(Vector3(500.0, 0.0, 500.0))
	assert_almost_eq(rig.get_focus_point().x, huge_bounds.end.x, 0.001, "focus still clamps to the huge map edge")
	assert_almost_eq(rig.get_focus_point().z, huge_bounds.end.y, 0.001, "focus still clamps to the huge map edge")
	# Max-zoom ground footprint must cover a full duel-size valley around the focus.
	var duel_bounds: Rect2 = TEST_BOUNDS
	rig.configure_bounds(duel_bounds)
	rig.set_focus_immediate(Vector3.ZERO)
	var pitch: float = deg_to_rad(rig.pitch_degrees)
	var height: float = camera.position.length() * sin(pitch)
	var forward_reach: float = height / tan(pitch - deg_to_rad(RtsCameraController.CAMERA_FOV_DEGREES * 0.5))
	var behind_reach: float = height / tan(pitch + deg_to_rad(RtsCameraController.CAMERA_FOV_DEGREES * 0.5)) - camera.position.length() * cos(pitch)
	assert_greater(forward_reach, 40.0, "max zoom sees well past the focus")
	assert_greater(-behind_reach, 20.0, "max zoom also frames ground behind the focus")


func _wheel_until_limit(rig: RtsCameraController, button_index: MouseButton) -> int:
	var notches: int = 0
	var last_distance: float = rig.get_camera().position.length()
	while notches < 60:
		rig._unhandled_input(_wheel_event(button_index))
		await get_scene_tree().process_frame
		var distance: float = rig.get_camera().position.length()
		if is_equal_approx(distance, last_distance):
			break
		notches += 1
		last_distance = distance
	return notches


func _wheel_event(button_index: MouseButton) -> InputEventMouseButton:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = button_index
	wheel.pressed = true
	return wheel


func _spawn_rig() -> RtsCameraController:
	var rig := RtsCameraController.new()
	rig.name = "TestCameraRig"
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	add_root_node(rig)
	return rig
