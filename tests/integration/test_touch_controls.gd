extends "res://tests/framework/test_case.gd"
## Headless integration tests for SkirmishTouchControls in the real SkirmishMatch
## scene: touch events go through Input.parse_input_event (so Godot's emulated
## mouse runs exactly as on a device), while real mouse/keyboard events are
## pushed beside them to prove they keep working.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1


func before_each() -> void:
	SkirmishTouchControls.reset_hint_session_for_tests()


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	var rig: RtsCameraController = match_scene.get_camera_rig()
	rig.edge_pan_enabled = false
	rig.smooth_speed = 0.0
	await wait_physics_frames(4)
	# Let the first frames settle so viewport rect/UI layout are final.
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return match_scene


func _worker(world: Variant) -> Variant:
	for unit: Variant in world.call("get_units", PLAYER):
		if unit != null and bool(unit.call("is_worker")):
			return unit
	return null


func _to_window(canvas_position: Vector2) -> Vector2:
	return get_scene_tree().root.get_final_transform() * canvas_position


func _touch(index: int, pressed: bool, canvas_position: Vector2) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = _to_window(canvas_position)
	Input.parse_input_event(event)
	await get_scene_tree().process_frame


func _drag(index: int, canvas_position: Vector2, relative: Vector2 = Vector2.ZERO) -> void:
	var event: InputEventScreenDrag = InputEventScreenDrag.new()
	event.index = index
	event.position = _to_window(canvas_position)
	event.relative = relative
	Input.parse_input_event(event)
	await get_scene_tree().process_frame


func _two_finger_tap(centroid: Vector2, spread: float = 40.0) -> void:
	await _touch(0, true, centroid + Vector2(-spread, 0.0))
	await _touch(1, true, centroid + Vector2(spread, 0.0))
	await _drag(0, centroid + Vector2(-spread + 2.0, 1.0))
	await _drag(1, centroid + Vector2(spread - 2.0, 1.0))
	await _touch(0, false, centroid + Vector2(-spread + 2.0, 1.0))
	await _touch(1, false, centroid + Vector2(spread - 2.0, 1.0))


func _world_point(match_scene: SkirmishMatch, unit: Variant, offset: Vector2) -> Vector2:
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var base: Vector3 = (unit as Node3D).global_position
	rig.set_focus_immediate(base)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var map: Node = match_scene.get_map()
	var target := Vector3(base.x + offset.x, base.y, base.z + offset.y)
	if map != null and map.has_method("get_ground_height"):
		target.y = float(map.call("get_ground_height", target))
	return rig.get_camera().unproject_position(target)


func _expected_ground(match_scene: SkirmishMatch, screen_position: Vector2) -> Dictionary:
	return SkirmishPicking.pick_ground(
		match_scene.get_world_picker(), match_scene.get_map(), match_scene.get_camera_rig().get_camera(), screen_position
	)


func test_match_auto_attaches_touch_layer_and_hint_is_non_blocking() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	assert_not_null(world, "match backend ready")
	var touch: SkirmishTouchControls = match_scene.get_touch_controls()
	assert_not_null(touch, "SkirmishMatch auto-attaches the touch layer")
	if touch == null:
		return
	assert_eq(touch.name, &"SkirmishTouch")
	assert_not_null(touch.get_parent(), "layer lives in the match tree")
	assert_eq(touch.get_node_or_null("SkirmishTouch") == touch, false, "no duplicate layer")
	assert_true(touch.get_rules().is_idle(), "idle before any touch")
	assert_false(touch.was_touch_seen(), "desktop session has no touch yet")
	assert_false(touch.is_hint_visible(), "hint hidden before first touch on desktop")
	assert_false(SkirmishTouchControls.is_mobile_platform(), "headless linux is not mobile")
	var text: String = touch.get_hint_text()
	assert_true(text.contains("two-finger tap"), "hint documents two-finger command")
	assert_true(text.contains("Pinch: zoom"), "hint documents pinch zoom")
	assert_true(text.contains("Two-finger drag: pan"), "hint documents two-finger pan")
	touch.show_hint()
	assert_true(touch.is_hint_visible(), "show_hint makes it visible")
	var panel: PanelContainer = touch.get_hint_panel()
	assert_not_null(panel, "hint panel exists")
	if panel != null:
		assert_true(panel.visible, "panel visible with hint")
		assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_IGNORE, "hint never blocks touch/click input")
		var label: Label = panel.get_node("TouchHintLabel") as Label
		assert_not_null(label, "hint label exists")
		if label != null:
			assert_eq(label.mouse_filter, Control.MOUSE_FILTER_IGNORE, "hint label never blocks input")
			assert_true(label.get_theme_font_size("font_size") >= 16, "hint uses readable scaled font size")
			assert_eq(label.text, text)
		assert_true(panel.get_global_rect().size.y > 40.0, "three-line hint has height")
		assert_true(panel.get_global_rect().position.y >= 100.0, "hint sits below the top resource bar")
	assert_eq(touch.get_hint_layer().layer, SkirmishTouchControls.HINT_LAYER)
	assert_true(touch.get_hint_layer().layer < 30, "hint stays below the pause menu layer")
	assert_true(touch.get_ripple_layer().layer < 10, "ripple stays below the HUD layer")
	touch.hide_hint()
	assert_false(touch.is_hint_visible(), "hide_hint hides it")
	if panel != null:
		assert_false(panel.visible)
	# Advancing the overlay timer auto-hides a visible hint.
	touch.show_hint()
	touch._process(SkirmishTouchControls.HINT_DURATION_SECONDS + 0.1)
	assert_false(touch.is_hint_visible(), "hint auto-hides after its duration")
	await wait_physics_frames(1)


func test_touch_emulation_project_settings_match_layer_assumptions() -> void:
	assert_true(
		bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)),
		"emulate_mouse_from_touch must stay enabled (default true)"
	)
	assert_false(
		bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)),
		"emulate_touch_from_mouse must stay disabled so mice never create touches"
	)
	var orientation: int = int(ProjectSettings.get_setting("display/window/handheld/orientation", 0))
	assert_true(orientation == 0 or orientation == 4, "handheld orientation should be landscape/sensor-landscape")


func test_one_finger_tap_selects_and_two_finger_tap_issues_context_command() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var selection: SkirmishSelection = match_scene.get_selection()
	var input_controller: SkirmishInputController = match_scene.get_input_controller()
	var touch: SkirmishTouchControls = match_scene.get_touch_controls()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var worker: Variant = _worker(world)
	assert_not_null(worker, "player owns a worker")
	if worker == null or touch == null:
		return
	rig.set_focus_immediate((worker as Node3D).global_position)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var worker_screen: Vector2 = input_controller.get_entity_screen_point(worker)
	selection.clear()
	# One-finger tap: Godot's emulated mouse selects; the layer adds nothing.
	await _touch(0, true, worker_screen)
	await _touch(0, false, worker_screen)
	assert_true(selection.get_selected().has(worker), "one-finger tap selects through emulated mouse")
	assert_eq(touch.get_command_gesture_count(), 0, "one-finger tap issues no touch command")
	assert_true(touch.get_rules().is_idle(), "one-finger tap ends idle")
	assert_true(touch.was_touch_seen(), "touch device detected on first world tap")
	assert_true(touch.is_hint_visible(), "first touch shows the gesture hint")
	assert_true(rig.is_edge_pan_suppressed(), "touch disables mouse edge pan")
	assert_true(touch.get_consumed_emulated_mouse_count() == 0, "single-finger touch never swallows emulated mouse")

	# One-finger drag stays on the emulated-mouse box-select path.
	selection.clear()
	var box_start := Vector2(260.0, 1080.0)
	await _touch(0, true, box_start)
	await _drag(0, box_start + Vector2(60.0, 40.0), Vector2(60.0, 40.0))
	await _drag(0, box_start + Vector2(160.0, 120.0), Vector2(100.0, 80.0))
	assert_true(input_controller.is_box_selecting(), "one-finger drag still draws the selection box")
	assert_false(touch.is_suppressing_emulated_mouse(), "one-finger drag never suppresses the emulated mouse")
	await _touch(0, false, box_start + Vector2(160.0, 120.0))
	assert_false(input_controller.is_box_selecting(), "box select ends on finger lift")
	assert_eq(touch.get_command_gesture_count(), 0, "one-finger box drag issues no touch command")
	assert_true(touch.get_rules().is_idle(), "box drag ends idle")
	selection.select_only(worker)

	# Two-finger tap over a ground destination issues one move order at the centroid.
	var centroid: Vector2 = await _world_point(match_scene, worker, Vector2(2.5, 1.5))
	var expected: Dictionary = _expected_ground(match_scene, centroid)
	assert_true(bool(expected.get("hit", false)), "test centroid hits walkable ground")
	await _two_finger_tap(centroid)
	assert_eq(touch.get_command_gesture_count(), 1, "two-finger tap issues exactly one command")
	assert_eq(touch.get_last_command_source(), &"two_finger_tap")
	assert_almost_eq(touch.get_last_command_position().x, centroid.x, 4.0, "command at centroid x")
	assert_almost_eq(touch.get_last_command_position().y, centroid.y, 4.0, "command at centroid y")
	assert_true(selection.get_selected().has(worker), "selection survives the two-finger tap")
	assert_eq(selection.get_selected().size(), 1, "no extra selection from emulated left release")
	assert_true(bool(worker.call("is_moving")), "selected worker received the move order")
	if bool(expected.get("hit", false)):
		var destination: Vector3 = expected.get("position", Vector3.ZERO) as Vector3
		var move_target: Vector3 = worker.call("get_move_target")
		assert_true(move_target.distance_to(destination) < 1.0, "move target matches ground under centroid")
	assert_true(touch.is_ripple_active(), "command shows the cosmetic ripple ring")
	assert_false(touch.is_suppressing_emulated_mouse(), "suppression ends once all fingers lift")
	assert_true(touch.get_consumed_emulated_mouse_count() >= 2, "emulated drag/release were swallowed")
	assert_false(input_controller.is_box_selecting(), "no selection box left over")
	assert_false(touch.is_hint_visible(), "first two-finger gesture hides the hint")
	await wait_physics_frames(1)


func test_long_press_issues_one_context_command_and_keeps_selection() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var selection: SkirmishSelection = match_scene.get_selection()
	var input_controller: SkirmishInputController = match_scene.get_input_controller()
	var touch: SkirmishTouchControls = match_scene.get_touch_controls()
	var worker: Variant = _worker(world)
	if worker == null or touch == null:
		fail("match setup incomplete")
		return
	selection.select_only(worker)
	var target_screen: Vector2 = await _world_point(match_scene, worker, Vector2(-3.0, 2.0))
	var expected: Dictionary = _expected_ground(match_scene, target_screen)
	await _touch(0, true, target_screen)
	assert_eq(touch.get_rules().get_state(), TouchGestureRules.State.ONE_FINGER, "press starts tracking")
	await get_scene_tree().create_timer(0.2).timeout
	assert_eq(touch.get_command_gesture_count(), 0, "no command before the long-press threshold")
	await get_scene_tree().create_timer(0.36).timeout
	assert_eq(touch.get_command_gesture_count(), 1, "long-press fires one context command")
	assert_eq(touch.get_last_command_source(), &"long_press")
	assert_true(touch.is_suppressing_emulated_mouse(), "long-press suppresses the pending left release")
	assert_true(selection.get_selected().has(worker), "selection kept")
	assert_eq(selection.get_selected().size(), 1, "no click-select on long-press")
	assert_true(bool(worker.call("is_moving")), "worker got the long-press move order")
	if bool(expected.get("hit", false)):
		var destination: Vector3 = expected.get("position", Vector3.ZERO) as Vector3
		assert_true((worker.call("get_move_target") as Vector3).distance_to(destination) < 1.0)
	await get_scene_tree().create_timer(0.2).timeout
	assert_eq(touch.get_command_gesture_count(), 1, "long-press never repeats while held")
	# Dragging after the long-press fired must not pan/zoom or click.
	var distance_before: float = match_scene.get_camera_rig().get_camera().position.length()
	var focus_before: Vector3 = match_scene.get_camera_rig().get_focus_point()
	await _drag(0, target_screen + Vector2(40.0, 12.0), Vector2(40.0, 12.0))
	await _touch(0, false, target_screen + Vector2(40.0, 12.0))
	assert_eq(touch.get_command_gesture_count(), 1, "release after long-press issues nothing more")
	assert_true(selection.get_selected().has(worker), "emulated left release was swallowed, selection kept")
	assert_true(touch.get_rules().is_idle(), "gesture ends after release")
	assert_false(touch.is_suppressing_emulated_mouse())
	assert_almost_eq(match_scene.get_camera_rig().get_camera().position.length(), distance_before, 0.01)
	assert_almost_eq(match_scene.get_camera_rig().get_focus_point().distance_to(focus_before), 0.0, 0.01)
	assert_false(input_controller.is_box_selecting(), "no box-select left behind")
	await wait_physics_frames(1)


func _pinch(touch: SkirmishTouchControls, center: Vector2, start_gap: float, end_gap: float) -> void:
	await _touch(0, true, center + Vector2(-start_gap * 0.5, 0.0))
	await _touch(1, true, center + Vector2(start_gap * 0.5, 0.0))
	await _drag(1, center + Vector2(end_gap * 0.5, 0.0), Vector2((end_gap - start_gap) * 0.5, 0.0))
	await _touch(1, false, center + Vector2(end_gap * 0.5, 0.0))
	await _touch(0, false, center + Vector2(-start_gap * 0.5, 0.0))


func test_pinch_zoom_and_two_finger_pan_drive_camera_within_clamps() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var touch: SkirmishTouchControls = match_scene.get_touch_controls()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	if touch == null:
		fail("touch layer missing")
		return
	var view_center: Vector2 = get_scene_tree().root.get_visible_rect().size * 0.5
	var center: Vector2 = view_center
	rig.set_focus_immediate(match_scene.get_map().get_spawn_position())
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var start_distance: float = rig.get_camera().position.length()
	assert_almost_eq(start_distance, rig.starting_distance, 0.05)

	# Fingers move apart (20 -> 200 px): one two-finger gesture zooms in.
	await _touch(0, true, center + Vector2(-10.0, 0.0))
	await _touch(1, true, center + Vector2(10.0, 0.0))
	assert_eq(touch.get_rules().get_state(), TouchGestureRules.State.MULTI, "two world touches start multi")
	assert_true(touch.is_suppressing_emulated_mouse(), "pinch suppresses emulated mouse")
	await _drag(1, center + Vector2(100.0, 0.0), Vector2(90.0, 0.0))
	await get_scene_tree().process_frame
	var zoomed_in: float = rig.get_camera().position.length()
	assert_true(zoomed_in < start_distance - 0.5, "pinch apart zooms the camera in")
	assert_true(zoomed_in >= rig.min_distance - 0.01, "zoom stays inside min clamp")
	await _touch(1, false, center + Vector2(100.0, 0.0))
	await _touch(0, false, center + Vector2(-10.0, 0.0))
	assert_true(touch.get_rules().is_idle())
	assert_false(touch.is_suppressing_emulated_mouse())
	assert_eq(touch.get_command_gesture_count(), 0, "pinch never issues commands")

	# Repeated pinch-in gestures saturate at min_distance and never pass it.
	for _i: int in range(8):
		await _pinch(touch, center, 20.0, 200.0)
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_camera().position.length(), rig.min_distance, 0.05, "pinch-in clamps at min_distance")
	# Repeated pinch-out gestures saturate at max_distance and never pass it.
	for _i: int in range(10):
		await _pinch(touch, center, 200.0, 20.0)
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_camera().position.length(), rig.max_distance, 0.05, "pinch-out clamps at max_distance")
	assert_true(touch.get_rules().is_idle(), "every pinch gesture cleaned up")

	# Two-finger pan follows the centroid and respects focus bounds.
	rig.smooth_speed = 0.0
	rig.set_focus_immediate(Vector3.ZERO)
	await get_scene_tree().process_frame
	var yaw: float = rig.get_yaw_radians()
	var yaw_right: Vector3 = Vector3(cos(yaw), 0.0, -sin(yaw))
	var yaw_forward: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw))
	var a: Vector2 = center + Vector2(-60.0, 0.0)
	var b: Vector2 = center + Vector2(60.0, 0.0)
	await _touch(0, true, a)
	await _touch(1, true, b)
	await _drag(0, a + Vector2(64.0, 0.0), Vector2(64.0, 0.0))
	await _drag(1, b + Vector2(64.0, 0.0), Vector2(64.0, 0.0))
	await get_scene_tree().process_frame
	var focus: Vector3 = rig.get_focus_point()
	assert_true(focus.length() > 0.5, "two-finger drag pans the camera focus")
	assert_true(focus.dot(yaw_right) < -0.05, "dragging fingers right moves focus left (content follows fingers)")
	assert_almost_eq(focus.dot(yaw_forward), 0.0, 0.2, "horizontal drag stays on the yaw-right axis")
	# Drag far toward the bottom-right over several events: focus must move
	# forward on the ground plane and clamp inside focus_bounds.
	var last_delta := Vector2.ZERO
	for _step: int in range(10):
		var target_a: Vector2 = center + Vector2(700.0, 700.0 + float(_step) * 10.0)
		var target_b: Vector2 = center + Vector2(820.0, 700.0 + float(_step) * 10.0)
		last_delta = Vector2(0.0, 0.0)
		await _drag(0, target_a, last_delta)
		await _drag(1, target_b, last_delta)
	await get_scene_tree().process_frame
	focus = rig.get_focus_point()
	var bounds: Rect2 = rig.focus_bounds
	assert_true(focus.dot(yaw_forward) > 0.5, "pan moved forward on the ground plane")
	assert_true(focus.x >= bounds.position.x - 0.01 and focus.x <= bounds.end.x + 0.01, "pan clamps x to bounds")
	assert_true(focus.z >= bounds.position.y - 0.01 and focus.z <= bounds.end.y + 0.01, "pan clamps z to bounds")
	assert_true(focus.x < -5.0 or focus.z > 5.0, "a large drag actually reached a bound")
	assert_true(touch.get_rules().is_multi_activated(), "pan registered as an active multi gesture")
	assert_eq(touch.get_command_gesture_count(), 0, "pan never issues commands")
	await _touch(1, false, center + Vector2(820.0, 790.0))
	await _touch(0, false, center + Vector2(700.0, 790.0))
	assert_true(touch.get_rules().is_idle())
	await wait_physics_frames(1)


func _push_mouse_button(canvas_position: Vector2, pressed: bool, button_index: MouseButton) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = pressed
	event.position = canvas_position
	event.global_position = canvas_position
	if pressed:
		if button_index == MOUSE_BUTTON_LEFT:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		elif button_index == MOUSE_BUTTON_RIGHT:
			event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	get_scene_tree().root.push_input(event)


func _project_worker(match_scene: SkirmishMatch, worker: Variant) -> Vector2:
	var rig: RtsCameraController = match_scene.get_camera_rig()
	rig.set_focus_immediate((worker as Node3D).global_position)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return match_scene.get_input_controller().get_entity_screen_point(worker)


func _mouse_click(canvas_position: Vector2, button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = canvas_position
	motion.global_position = canvas_position
	get_scene_tree().root.push_input(motion)
	await get_scene_tree().process_frame
	_push_mouse_button(canvas_position, true, button_index)
	await get_scene_tree().process_frame
	_push_mouse_button(canvas_position, false, button_index)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _set_viewport_size(size: Vector2i) -> void:
	var window: Window = get_scene_tree().root
	if window.content_scale_size != size:
		window.content_scale_size = size
	if window.size != size:
		window.size = size
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func test_hud_touch_is_left_to_gui_and_mouse_keyboard_still_work() -> void:
	var window: Window = get_scene_tree().root
	var previous_scale: Vector2i = window.content_scale_size
	var previous_size: Vector2i = window.size
	await _set_viewport_size(Vector2i(1600, 900))
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var selection: SkirmishSelection = match_scene.get_selection()
	var input_controller: SkirmishInputController = match_scene.get_input_controller()
	var touch: SkirmishTouchControls = match_scene.get_touch_controls()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var worker: Variant = _worker(world)
	if worker == null or touch == null:
		fail("match setup incomplete")
		return
	rig.set_focus_immediate((worker as Node3D).global_position)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var worker_screen: Vector2 = input_controller.get_entity_screen_point(worker)
	var view_center: Vector2 = get_scene_tree().root.get_visible_rect().size * 0.5

	# Real mouse: left-click selects, right-click issues a context move order.
	selection.clear()
	await _mouse_click(worker_screen, MOUSE_BUTTON_LEFT)
	assert_true(selection.get_selected().has(worker), "mouse left-click still selects")
	var before_mouse_order: Vector3 = worker.call("get_move_target")
	var ground_screen: Vector2 = Vector2.ZERO
	var found_ground: bool = false
	for offset: Vector2 in [Vector2(7.0, 4.0), Vector2(-7.0, 4.0), Vector2(7.0, -4.0), Vector2(-7.0, -4.0)]:
		ground_screen = await _world_point(match_scene, worker, offset)
		if input_controller.pick_entity(ground_screen) == null:
			found_ground = true
			break
	assert_true(found_ground, "found open ground beside the spawn for the mouse right-click")
	await _mouse_click(ground_screen, MOUSE_BUTTON_RIGHT)
	assert_true(bool(worker.call("is_moving")), "mouse right-click still orders movement")
	assert_true((worker.call("get_move_target") as Vector3).distance_to(before_mouse_order) > 0.3, "move target changed")
	assert_eq(touch.get_command_gesture_count(), 0, "mouse path does not touch the touch counters")
	assert_false(touch.was_touch_seen(), "mouse input never marks touch as seen")

	# HUD gestures (start on the minimap control) are GUI-owned: no world
	# command, no camera gesture, nothing left stuck.
	var minimap: Control = match_scene.get_hud().get_minimap() as Control
	assert_not_null(minimap, "HUD minimap exists")
	if minimap == null:
		return
	var minimap_center: Vector2 = minimap.get_global_rect().get_center()
	var distance_before: float = rig.get_camera().position.length()
	await _touch(0, true, minimap_center)
	assert_true(touch.get_rules().is_idle(), "touch over HUD does not start a world gesture")
	assert_true(touch.has_passive_gesture(), "HUD-owned touch is tracked as passive")
	await _touch(1, true, view_center)
	assert_true(touch.get_rules().is_idle(), "second finger cannot hijack a HUD-owned gesture")
	await _drag(0, minimap_center + Vector2(40.0, 0.0), Vector2(40.0, 0.0))
	await _drag(1, view_center + Vector2(90.0, 0.0), Vector2(90.0, 0.0))
	await _touch(0, false, minimap_center + Vector2(40.0, 0.0))
	await _touch(1, false, view_center + Vector2(90.0, 0.0))
	assert_false(touch.has_passive_gesture(), "passive gesture clears when fingers lift")
	assert_eq(touch.get_command_gesture_count(), 0, "HUD gesture issued no world command")
	assert_almost_eq(rig.get_camera().position.length(), distance_before, 0.1, "HUD gesture never pinches the camera")
	assert_false(touch.is_suppressing_emulated_mouse(), "HUD gesture never swallows emulated mouse")
	assert_true(touch.get_rules().is_idle())

	# After a HUD gesture the world area still accepts touch commands.
	if not selection.get_selected().has(worker):
		selection.select_only(worker)
	var distance_after_hud: float = rig.get_camera().position.length()
	await _two_finger_tap(view_center)
	assert_eq(touch.get_command_gesture_count(), 1, "world two-finger tap works again after HUD gesture")
	assert_almost_eq(rig.get_camera().position.length(), distance_after_hud, 0.05, "two-finger tap does not zoom")

	# Mouse wheel zoom and input actions remain unaffected after touch use.
	# (Re-project: the minimap emulated click may have panned the camera.)
	worker_screen = await _project_worker(match_scene, worker)
	selection.clear()
	await _mouse_click(worker_screen, MOUSE_BUTTON_LEFT)
	assert_true(selection.get_selected().has(worker), "mouse selection still works after touch")
	await get_scene_tree().process_frame
	var before_wheel: float = rig.get_camera().position.length()
	_push_mouse_button(view_center, true, MOUSE_BUTTON_WHEEL_UP)
	_push_mouse_button(view_center, false, MOUSE_BUTTON_WHEEL_UP)
	await get_scene_tree().process_frame
	assert_true(rig.get_camera().position.length() < before_wheel - 0.1, "mouse wheel still zooms in")
	var before_action: float = rig.get_camera().position.length()
	for pressed: bool in [true, false]:
		var action_event: InputEventAction = InputEventAction.new()
		action_event.action = &"camera_zoom_out"
		action_event.pressed = pressed
		get_scene_tree().root.push_input(action_event)
		await get_scene_tree().process_frame
	assert_true(rig.get_camera().position.length() > before_action + 0.1, "keyboard/gamepad zoom action still zooms out")
	await wait_physics_frames(1)
	await cleanup_root_nodes()
	window.content_scale_size = previous_scale
	window.size = previous_size
	await get_scene_tree().process_frame


func test_pause_help_and_focus_loss_block_or_cancel_gestures() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var selection: SkirmishSelection = match_scene.get_selection()
	var input_controller: SkirmishInputController = match_scene.get_input_controller()
	var touch: SkirmishTouchControls = match_scene.get_touch_controls()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var worker: Variant = _worker(world)
	if worker == null or touch == null:
		fail("match setup incomplete")
		return
	selection.select_only(worker)
	var view_center: Vector2 = get_scene_tree().root.get_visible_rect().size * 0.5
	var distance_start: float = rig.get_camera().position.length()

	# Pause menu: commands are disabled, touch gestures are ignored entirely.
	match_scene.open_pause_menu()
	await get_scene_tree().process_frame
	assert_true(match_scene.is_pause_menu_open(), "pause menu open")
	assert_false(input_controller.are_commands_enabled(), "pause disables world commands")
	await _two_finger_tap(view_center)
	assert_eq(touch.get_command_gesture_count(), 0, "no command while paused")
	assert_true(touch.get_rules().is_idle(), "no gesture tracked while paused")
	assert_false(touch.is_suppressing_emulated_mouse(), "paused touches never suppress UI mouse")
	assert_almost_eq(rig.get_camera().position.length(), distance_start, 0.05, "no pinch zoom while paused")
	match_scene.close_pause_menu()
	await get_scene_tree().process_frame
	assert_true(input_controller.are_commands_enabled(), "closing pause restores commands")

	# Modal Help overlay: extra interactive gate blocks world gestures.
	match_scene.get_hud().open_help(&"")
	await get_scene_tree().process_frame
	assert_true(match_scene.get_hud().is_help_open(), "help overlay open")
	await _two_finger_tap(view_center)
	assert_eq(touch.get_command_gesture_count(), 0, "no command while Help is open")
	assert_almost_eq(rig.get_camera().position.length(), distance_start, 0.05, "no zoom while Help is open")
	match_scene.get_hud().close_help()
	await get_scene_tree().process_frame
	await _two_finger_tap(view_center)
	assert_eq(touch.get_command_gesture_count(), 1, "gestures resume after closing Help")

	# Focus loss mid-gesture cancels tracking and suppression.
	await _touch(0, true, view_center + Vector2(-50.0, 0.0))
	await _touch(1, true, view_center + Vector2(50.0, 0.0))
	assert_true(touch.is_suppressing_emulated_mouse(), "multi-touch suppressing before focus loss")
	touch.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_true(touch.get_rules().is_idle(), "focus loss resets the gesture")
	assert_false(touch.is_suppressing_emulated_mouse(), "focus loss clears mouse suppression")
	assert_false(touch.has_passive_gesture())
	await _touch(0, false, view_center + Vector2(-50.0, 0.0))
	await _touch(1, false, view_center + Vector2(50.0, 0.0))
	assert_eq(touch.get_command_gesture_count(), 1, "cancelled gesture emits nothing")

	# Pausing in the middle of a gesture cancels it on the next frame.
	await _touch(0, true, view_center + Vector2(-50.0, 0.0))
	await _touch(1, true, view_center + Vector2(50.0, 0.0))
	assert_true(touch.is_suppressing_emulated_mouse())
	match_scene.open_pause_menu()
	await get_scene_tree().process_frame
	assert_true(touch.get_rules().is_idle(), "pause cancels an in-flight gesture")
	assert_false(touch.is_suppressing_emulated_mouse(), "pause clears suppression")
	await _touch(0, false, view_center + Vector2(-50.0, 0.0))
	await _touch(1, false, view_center + Vector2(50.0, 0.0))
	assert_eq(touch.get_command_gesture_count(), 1, "interrupted gesture issues no command")
	assert_true(selection.get_selected().has(worker), "selection untouched throughout")
	match_scene.close_pause_menu()
	await get_scene_tree().process_frame
	await _two_finger_tap(view_center)
	assert_eq(touch.get_command_gesture_count(), 2, "gestures work after resuming")
	await wait_physics_frames(1)
