extends "res://tests/framework/test_case.gd"
## Verifies the input map required by AGENTS.md section 12.1.

const REQUIRED_ACTIONS: Array[StringName] = [
	&"camera_pan_up", &"camera_pan_down", &"camera_pan_left", &"camera_pan_right",
	&"camera_drag", &"camera_zoom_in", &"camera_zoom_out",
	&"select", &"command", &"add_to_selection", &"queue_order", &"stop",
	&"restart_match",
	&"attack_move", &"patrol", &"group_1", &"group_2", &"group_3", &"group_4", &"group_5",
	&"toggle_build_menu", &"cancel_action",
	&"focus_selection", &"cycle_stance", &"toggle_hud",
	&"select_idle_worker", &"select_all_army", &"garrison_alarm",
]


func test_all_required_actions_exist_with_bindings() -> void:
	for action: StringName in REQUIRED_ACTIONS:
		assert_true(InputMap.has_action(action), "missing input action %s" % String(action))
		if InputMap.has_action(action):
			assert_greater(float(InputMap.action_get_events(action).size()), 0.0, "no events for %s" % String(action))


func test_camera_bindings_match_default_input_events() -> void:
	_assert_key(KEY_W, &"camera_pan_up")
	_assert_key(KEY_UP, &"camera_pan_up")
	_assert_key(KEY_S, &"camera_pan_down")
	_assert_key(KEY_DOWN, &"camera_pan_down")
	_assert_key(KEY_A, &"camera_pan_left")
	_assert_key(KEY_LEFT, &"camera_pan_left")
	_assert_key(KEY_D, &"camera_pan_right")
	_assert_key(KEY_RIGHT, &"camera_pan_right")
	assert_false(InputMap.has_action(&"camera_rotate_left"), "Q/E rotate-left action removed")
	assert_false(InputMap.has_action(&"camera_rotate_right"), "Q/E rotate-right action removed")
	for key: Key in [KEY_Q, KEY_E]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = true
		assert_false(InputMap.event_is_action(event, &"camera_pan_left"), "Q/E never pans")
		assert_false(InputMap.event_is_action(event, &"camera_pan_right"), "Q/E never pans")
	_assert_mouse(MOUSE_BUTTON_MIDDLE, &"camera_drag")
	_assert_mouse(MOUSE_BUTTON_WHEEL_UP, &"camera_zoom_in")
	_assert_mouse(MOUSE_BUTTON_WHEEL_DOWN, &"camera_zoom_out")


func test_order_and_misc_bindings_match_default_input_events() -> void:
	_assert_mouse(MOUSE_BUTTON_LEFT, &"select")
	_assert_mouse(MOUSE_BUTTON_RIGHT, &"command")
	_assert_key(KEY_SHIFT, &"add_to_selection")
	_assert_key(KEY_SHIFT, &"queue_order")
	_assert_key(KEY_X, &"stop")
	_assert_key(KEY_ENTER, &"restart_match")
	_assert_key(KEY_R, &"attack_move")
	_assert_key(KEY_P, &"patrol")
	_assert_key(KEY_1, &"group_1")
	_assert_key(KEY_2, &"group_2")
	_assert_key(KEY_3, &"group_3")
	_assert_key(KEY_4, &"group_4")
	_assert_key(KEY_5, &"group_5")
	_assert_key(KEY_B, &"toggle_build_menu")
	_assert_key(KEY_ESCAPE, &"cancel_action")
	_assert_key(KEY_SPACE, &"focus_selection")
	_assert_key(KEY_F, &"focus_selection")
	_assert_key(KEY_V, &"cycle_stance")
	_assert_key(KEY_H, &"toggle_hud")
	_assert_key(KEY_F10, &"toggle_hud")
	_assert_key(KEY_PERIOD, &"select_idle_worker")
	_assert_key(KEY_F2, &"select_all_army")
	_assert_ctrl_key(KEY_A, &"select_all_army")
	_assert_key(KEY_G, &"garrison_alarm")


func test_select_all_army_ctrl_a_requires_ctrl() -> void:
	var plain := InputEventKey.new()
	plain.physical_keycode = KEY_A
	plain.pressed = true
	assert_false(InputMap.event_is_action(plain, &"select_all_army"), "plain A stays camera_pan_left only")
	assert_true(InputMap.event_is_action(plain, &"camera_pan_left"), "plain A keeps panning the camera")


func test_unmapped_input_does_not_trigger_actions() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_Z
	event.pressed = true
	assert_false(InputMap.event_is_action(event, &"select"))
	assert_false(InputMap.event_is_action(event, &"stop"))


func _assert_key(keycode: Key, action: StringName) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	assert_true(InputMap.event_is_action(event, action), "%s should trigger %s" % [OS.get_keycode_string(keycode), String(action)])


func _assert_ctrl_key(keycode: Key, action: StringName) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.ctrl_pressed = true
	event.pressed = true
	assert_true(InputMap.event_is_action(event, action), "Ctrl+%s should trigger %s" % [OS.get_keycode_string(keycode), String(action)])


func _assert_mouse(button: MouseButton, action: StringName) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	assert_true(InputMap.event_is_action(event, action), "mouse button %d should trigger %s" % [int(button), String(action)])
