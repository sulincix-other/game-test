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


func test_effective_speeds_follow_game_settings_live() -> void:
	var rig: RtsCameraController = _spawn_rig()
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed, 0.001, "default pan multiplier 1.0")
	assert_almost_eq(rig.get_effective_zoom_step(), rig.zoom_step, 0.001, "default zoom multiplier 1.0")
	assert_almost_eq(rig.get_effective_rotation_speed(), rig.rotation_speed_degrees, 0.001, "default rotate multiplier 1.0")
	assert_true(rig.is_edge_pan_active(), "edge pan active by default")
	GameSettings.set_value(&"camera_pan_speed", 1.5)
	GameSettings.set_value(&"camera_zoom_speed", 0.5)
	GameSettings.set_value(&"camera_rotate_speed", 2.0)
	GameSettings.set_value(&"camera_edge_pan", false)
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed * 1.5, 0.001, "pan speed reflects setting")
	assert_almost_eq(rig.get_effective_zoom_step(), rig.zoom_step * 0.5, 0.001, "zoom step reflects setting")
	assert_almost_eq(rig.get_effective_rotation_speed(), rig.rotation_speed_degrees * 2.0, 0.001, "rotation reflects setting")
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


func _spawn_rig() -> RtsCameraController:
	var rig := RtsCameraController.new()
	rig.name = "TestCameraRig"
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	add_root_node(rig)
	return rig
