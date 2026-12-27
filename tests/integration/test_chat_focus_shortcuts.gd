extends "res://tests/framework/test_case.gd"
## Integration tests for text-focus protection on the real SkirmishMatch:
## clicking/focusing the chat bubble must stop WASD camera pan/rotate and game
## hotkeys while typing, typing must stay in the LineEdit, Enter/Esc/click-out
## flows must behave, and blur restores camera + shortcuts. Also covers the
## pause-menu Help search field blocking the camera.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const VIEWPORT_SIZE := Vector2i(1600, 900)


func after_each() -> void:
	for action: StringName in [
		&"camera_pan_left", &"camera_pan_right", &"camera_pan_up", &"camera_pan_down",
		&"camera_rotate_left", &"camera_rotate_right",
	]:
		if Input.is_action_pressed(action):
			Input.action_release(action)
	if get_scene_tree().paused:
		get_scene_tree().paused = false
	var window: Window = get_scene_tree().root
	if window.size != VIEWPORT_SIZE:
		window.size = VIEWPORT_SIZE
	if window.content_scale_size != VIEWPORT_SIZE:
		window.content_scale_size = VIEWPORT_SIZE
	await get_scene_tree().process_frame


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 4242, &"duel", {
		"fog_of_war_enabled": false,
	})
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	if packed == null:
		return null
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
	rig.set_focus_immediate(Vector3.ZERO)
	await wait_physics_frames(6)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	return match_scene


func _set_viewport_size(size: Vector2i) -> void:
	var window: Window = get_scene_tree().root
	if window.content_scale_size != size:
		window.content_scale_size = size
	if window.size != size:
		window.size = size
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _push_mouse_button(position: Vector2, pressed: bool, button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = pressed
	event.position = position
	event.global_position = position
	if pressed:
		if button_index == MOUSE_BUTTON_LEFT:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		elif button_index == MOUSE_BUTTON_RIGHT:
			event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	get_scene_tree().root.push_input(event)


func _real_click(position: Vector2, button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var window: Window = get_scene_tree().root
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	window.push_input(motion)
	await get_scene_tree().process_frame
	_push_mouse_button(position, true, button_index)
	await get_scene_tree().process_frame
	_push_mouse_button(position, false, button_index)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _push_key(keycode: Key, pressed: bool, unicode: int = 0) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	event.unicode = unicode
	get_scene_tree().root.push_input(event)


func _tap_key(keycode: Key, unicode: int = 0) -> void:
	_push_key(keycode, true, unicode)
	await get_scene_tree().process_frame
	_push_key(keycode, false, unicode)
	await get_scene_tree().process_frame


func _push_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await get_scene_tree().process_frame


func _hold_camera_actions() -> void:
	Input.action_press("camera_pan_right")
	Input.action_press("camera_pan_up")
	Input.action_press("camera_rotate_left")


func _release_camera_actions() -> void:
	for action: StringName in ["camera_pan_right", "camera_pan_up", "camera_rotate_left"]:
		if Input.is_action_pressed(action):
			Input.action_release(action)


func _push_zoom_action() -> void:
	var zoom := InputEventAction.new()
	zoom.action = &"camera_zoom_in"
	zoom.pressed = true
	get_scene_tree().root.push_input(zoom)
	await get_scene_tree().process_frame


func _wait_process_frames(count: int) -> void:
	for _index: int in range(count):
		await get_scene_tree().process_frame


func _selected_ids(match_scene: SkirmishMatch) -> Array[int]:
	var ids: Array[int] = []
	for entity: Variant in match_scene.get_selection().get_selected():
		if entity != null and entity is Object and is_instance_valid(entity as Object):
			ids.append(int((entity as Object).get("entity_id")))
	ids.sort()
	return ids


func _bubble_click_point(chat_box: Control) -> Vector2:
	var box_rect: Rect2 = chat_box.get_global_rect()
	return Vector2(box_rect.position.x + 8.0, box_rect.get_center().y)


func test_chat_bubble_focus_blocks_camera_and_shortcuts_while_typing() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	await _set_viewport_size(VIEWPORT_SIZE)
	match_scene.refresh_hud()
	await _wait_process_frames(2)
	var hud: SkirmishHud = match_scene.get_hud()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var world: Variant = match_scene.get_world()
	var chat_box: Control = hud.get_chat_box()
	var chat_input: LineEdit = hud.get_chat_input()
	chat_input.text = ""
	var units: Array = world.call("get_units", PLAYER) as Array
	assert_greater(units.size(), 0, "own units exist for selection tracking")
	var unit: Variant = units[0] if units.size() > 0 else null
	match_scene.get_selection().select_only(unit)
	match_scene.refresh_hud()
	await _wait_process_frames(2)
	var selected_before: Array[int] = _selected_ids(match_scene)
	assert_greater(selected_before.size(), 0, "unit selected before chat click")

	# Real click on the chat bubble padding/glyph focuses the chat input.
	var bubble_point: Vector2 = _bubble_click_point(chat_box)
	await _real_click(bubble_point)
	assert_true(hud.is_chat_input_focused(), "clicking the chat bubble focuses ChatInput")
	assert_true(hud.is_chat_log_open(), "focusing chat opens the chat log")
	assert_true(hud.is_text_input_focused(), "HUD sees text input focus")
	assert_true(rig.is_text_input_focus_blocking(), "camera rig sees text input focus")
	assert_eq(_selected_ids(match_scene), selected_before, "chat bubble click never changes selection")

	# Holding camera actions + zoom events while chat is focused: nothing moves.
	var start_focus: Vector3 = rig.get_focus_point()
	var start_yaw: float = rig.get_yaw_radians()
	var camera: Camera3D = rig.get_camera()
	assert_not_null(camera)
	if camera == null:
		return
	var start_distance: float = camera.position.length()
	_hold_camera_actions()
	await _push_zoom_action()
	await _wait_process_frames(4)
	var held_focus: Vector3 = rig.get_focus_point()
	var held_yaw: float = rig.get_yaw_radians()
	var held_distance: float = camera.position.length()
	# Hotkey/action events must not fire while typing.
	for action: StringName in [
		&"toggle_hud", &"toggle_help", &"toggle_hero_mode", &"focus_selection",
		&"group_1", &"select_all_army", &"camera_zoom_in",
	]:
		await _push_action(action)
	await _tap_key(KEY_F1)
	await _tap_key(KEY_F2)
	assert_true(hud.is_hud_visible(), "toggle_hud ignored while chat focused")
	assert_false(hud.is_help_open(), "toggle_help (F1) ignored while chat focused")
	assert_false(match_scene.get_hero_controller().is_hero_mode_active(), "hero mode T ignored while chat focused")
	assert_eq(_selected_ids(match_scene), selected_before, "selection hotkeys ignored while chat focused")
	# Typing WASD (and an H) inserts text instead of moving camera/HUD.
	for entry: Array in [
		[KEY_W, 119], [KEY_A, 97], [KEY_S, 115], [KEY_D, 100], [KEY_H, 104],
	]:
		await _tap_key(entry[0] as Key, int(entry[1]))
	await _wait_process_frames(3)
	assert_eq(hud.get_chat_input_text(), "wasdh", "typed characters stay in the chat LineEdit")
	assert_true(hud.is_chat_input_focused(), "chat keeps focus while typing")
	assert_true(hud.is_hud_visible(), "typing H never hides the HUD")
	assert_almost_eq(rig.get_focus_point().distance_to(held_focus), 0.0, 0.0001, "WASD typing never pans camera")
	assert_almost_eq(rig.get_yaw_radians(), held_yaw, 0.0001, "Q/E typing never rotates camera")
	assert_almost_eq(camera.position.length(), held_distance, 0.001, "zoom input ignored while chat focused")
	assert_almost_eq(held_focus.distance_to(start_focus), 0.0, 0.0001, "camera stayed at start focus")
	assert_almost_eq(held_yaw, start_yaw, 0.0001, "camera stayed at start yaw")
	assert_almost_eq(held_distance, start_distance, 0.001, "camera stayed at start distance")
	assert_eq(_selected_ids(match_scene), selected_before, "typing issues no world orders")

	# Enter submits (existing contract: keeps focus for follow-up messages).
	var lines_before: int = hud.get_chat_rendered_lines().size()
	await _tap_key(KEY_ENTER)
	var lines: Array[String] = hud.get_chat_rendered_lines()
	assert_eq(lines.size(), lines_before + 1, "Enter submits the typed chat line")
	assert_true(lines[lines.size() - 1].contains("wasdh"), "submitted line echoes typed text")
	assert_eq(hud.get_chat_input_text(), "", "submitted text clears the input")
	assert_true(hud.is_chat_input_focused(), "Enter keeps focus for follow-up messages (existing contract)")
	assert_almost_eq(rig.get_focus_point().distance_to(held_focus), 0.0, 0.0001, "Enter never moves camera")

	# Esc releases focus and closes the log without opening the pause menu.
	await _tap_key(KEY_ESCAPE)
	assert_false(hud.is_chat_input_focused(), "Esc releases chat focus")
	assert_false(hud.is_chat_log_open(), "Esc closes the chat log")
	assert_false(match_scene.is_pause_menu_open(), "Esc in chat never opens the pause menu")
	assert_true(hud.is_hud_visible(), "Esc in chat never hides the HUD")
	assert_false(rig.is_text_input_focus_blocking(), "blur clears camera text-focus guard")

	# With focus released, the still-held camera actions pan/rotate again.
	await _wait_process_frames(3)
	_release_camera_actions()
	assert_greater(rig.get_focus_point().distance_to(held_focus), 0.05, "camera pans after chat blur")
	assert_greater(absf(rig.get_yaw_radians() - held_yaw), 0.01, "camera rotates after chat blur")
	# HUD hotkey works again after blur.
	await _push_action(&"toggle_hud")
	assert_false(hud.is_hud_visible(), "toggle_hud works again after blur")
	await _push_action(&"toggle_hud")
	assert_true(hud.is_hud_visible(), "toggle_hud restores HUD")
	await _hold_camera_actions()
	await _release_camera_actions()


func test_chat_blur_world_click_is_consumed_and_help_search_blocks_camera() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	await _set_viewport_size(VIEWPORT_SIZE)
	match_scene.refresh_hud()
	await _wait_process_frames(2)
	var hud: SkirmishHud = match_scene.get_hud()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var world: Variant = match_scene.get_world()
	var chat_box: Control = hud.get_chat_box()
	var units: Array = world.call("get_units", PLAYER) as Array
	var unit: Variant = units[0] if units.size() > 0 else null
	match_scene.get_selection().select_only(unit)
	match_scene.refresh_hud()
	await _wait_process_frames(2)
	var selected_before: Array[int] = _selected_ids(match_scene)
	assert_greater(selected_before.size(), 0, "unit selected before blur test")

	# Focus chat, then click the world: the blur click is consumed (no order).
	await _real_click(_bubble_click_point(chat_box))
	assert_true(hud.is_chat_input_focused() and hud.is_chat_log_open(), "chat focused before world click")
	var world_point := Vector2(VIEWPORT_SIZE.x * 0.5, VIEWPORT_SIZE.y * 0.42)
	assert_false(hud._is_point_over_visible_card(world_point), "chosen world point is clear of HUD cards")
	await _real_click(world_point)
	assert_false(hud.is_chat_input_focused(), "world click releases chat focus")
	assert_false(hud.is_chat_log_open(), "world click closes the chat log")
	assert_eq(_selected_ids(match_scene), selected_before, "blur click never leaks a deselect/order to the world")
	assert_false(match_scene.is_pause_menu_open(), "blur click never opens pause")
	# A second world click (already blurred) reaches normal selection handling.
	await _real_click(world_point)
	assert_eq(_selected_ids(match_scene).size(), 0, "next world click clears selection normally")

	# Right-click over the world while chat is focused also blurs (and is
	# consumed), so no stray move order reaches the selected unit.
	match_scene.get_selection().select_only(unit)
	match_scene.refresh_hud()
	await _wait_process_frames(2)
	assert_greater(_selected_ids(match_scene).size(), 0, "unit reselected before right-click blur")
	await _real_click(_bubble_click_point(chat_box))
	assert_true(hud.is_chat_input_focused(), "chat focused before right-click")
	var move_target_before: Vector3 = Vector3.ZERO
	var task_before: StringName = &""
	if unit != null and unit.has_method("get_move_target") and unit.has_method("get_task"):
		move_target_before = unit.call("get_move_target") as Vector3
		task_before = StringName(unit.call("get_task"))
	await _real_click(world_point, MOUSE_BUTTON_RIGHT)
	assert_false(hud.is_chat_input_focused(), "right-click on the world releases chat focus")
	assert_false(hud.is_chat_log_open(), "right-click on the world closes the chat log")
	assert_eq(_selected_ids(match_scene), selected_before, "right-click blur keeps the selection")
	if unit != null and unit.has_method("get_move_target") and unit.has_method("get_task"):
		assert_eq(StringName(unit.call("get_task")), task_before, "right-click blur issues no unit order")
		assert_almost_eq((unit.call("get_move_target") as Vector3).distance_to(move_target_before), 0.0, 0.001, "unit move target unchanged by blur click")

	# Pause menu Help search focus blocks camera input and keeps pause open on Esc.
	await _hold_camera_actions()
	await _wait_process_frames(2)
	_release_camera_actions()
	rig.set_focus_immediate(Vector3.ZERO)
	await _wait_process_frames(1)
	var pause: PauseMenu = match_scene.get_pause_menu()
	match_scene.open_pause_menu()
	await _wait_process_frames(1)
	pause.open_help()
	await _wait_process_frames(1)
	var overlay: HelpOverlay = pause.get_help_overlay()
	assert_not_null(overlay, "pause Help overlay exists")
	if overlay == null:
		return
	assert_true(overlay.is_open(), "Help overlay open above pause menu")
	var search: LineEdit = overlay.get_search_input()
	assert_not_null(search, "Help search field exists")
	if search == null:
		return
	search.text = ""
	search.grab_focus()
	await _wait_process_frames(1)
	assert_true(TextFocusGuard.is_text_input_focused(rig.get_viewport()), "Help search owns text focus")
	assert_true(rig.is_text_input_focus_blocking(), "rig sees Help search focus")
	var focus_before: Vector3 = rig.get_focus_point()
	var yaw_before: float = rig.get_yaw_radians()
	var camera: Camera3D = rig.get_camera()
	if camera == null:
		return
	var distance_before: float = camera.position.length()
	_hold_camera_actions()
	await _push_zoom_action()
	await _wait_process_frames(4)
	await _push_action(&"toggle_hud")
	await _push_action(&"toggle_hero_mode")
	await _push_action(&"focus_selection")
	await _tap_key(KEY_F2)
	await _tap_key(KEY_W, 119)
	assert_almost_eq(rig.get_focus_point().distance_to(focus_before), 0.0, 0.0001, "Help search focus blocks camera pan")
	assert_almost_eq(rig.get_yaw_radians(), yaw_before, 0.0001, "Help search focus blocks camera rotation")
	assert_almost_eq(camera.position.length(), distance_before, 0.001, "Help search focus blocks zoom")
	assert_true(match_scene.is_hud_visible(), "toggle_hud ignored while Help search focused")
	assert_false(match_scene.get_hero_controller().is_hero_mode_active(), "hero mode ignored while Help search focused")
	assert_eq(search.text, "w", "W keystroke is typed into the Help search field")
	_release_camera_actions()
	# Esc closes only the Help overlay; pause menu stays open underneath.
	await _tap_key(KEY_ESCAPE)
	assert_false(overlay.is_open(), "Esc closes Help overlay first")
	assert_true(match_scene.is_pause_menu_open(), "pause menu stays open after closing Help")
	assert_false(TextFocusGuard.is_text_input_focused(rig.get_viewport()), "closing Help releases search focus")
	match_scene.close_pause_menu()
	await _wait_process_frames(1)
	assert_false(match_scene.is_pause_menu_open(), "pause closes cleanly")
	# Camera works again after pause/help focus is gone.
	_hold_camera_actions()
	await _wait_process_frames(3)
	_release_camera_actions()
	assert_greater(rig.get_focus_point().distance_to(focus_before), 0.05, "camera pans again after Help closes")
