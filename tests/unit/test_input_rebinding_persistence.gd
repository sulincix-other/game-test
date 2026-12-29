extends "res://tests/framework/test_case.gd"
## Tests persistent key-rebinding save/load with KeyBindingService.

const TEST_DIR: String = "user://"


func after_each() -> void:
	KeyBindingService.set_save_path_override("")
	KeyBindingService.reset_for_testing()


func _key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.device = KeyBindingService.KEY_DEVICE
	return event


func _has_key(events: Array[InputEvent], code: Key) -> bool:
	for event: InputEvent in events:
		if event is InputEventKey:
			var key_event: InputEventKey = event as InputEventKey
			if key_event.physical_keycode == code or key_event.keycode == code:
				return true
	return false


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _fresh_service(path: String) -> void:
	_remove_if_exists(path)
	KeyBindingService.set_save_path_override(path)
	KeyBindingService.reset_for_testing()
	KeyBindingService.ensure_loaded()


func test_keybinding_service_loads_on_bootstrap() -> void:
	KeyBindingService.set_save_path_override(TEST_DIR + "test_keybinds_bootstrap.cfg")
	KeyBindingService.ensure_loaded()
	assert_true(KeyBindingService.is_initialized(), "KeyBindingService should be initialized after bootstrap")


func test_keybinding_persist_save_and_load() -> void:
	var test_path: String = TEST_DIR + "test_keybinds_save_load.cfg"
	_fresh_service(test_path)
	var action: StringName = &"focus_selection"
	var result: Dictionary = KeyBindingService.rebind(action, _key_event(KEY_F8))
	assert_true(bool(result.get("ok", false)), "F8 should be free and accepted: %s" % str(result))
	assert_eq(String(result.get("reason", "")), "ok", "rebind should report ok")
	assert_true(_has_key(InputMap.action_get_events(action), KEY_F8), "live InputMap should use F8")
	assert_true(KeyBindingService.save(), "save should succeed")

	KeyBindingService.reset_for_testing()
	KeyBindingService.set_save_path_override(test_path)
	KeyBindingService.ensure_loaded()
	assert_true(
		_has_key(InputMap.action_get_events(action), KEY_F8),
		"F8 binding should persist after save/load"
	)
	_remove_if_exists(test_path)


func test_keybinding_conflict_detection() -> void:
	var test_path: String = TEST_DIR + "test_keybinds_conflict.cfg"
	_fresh_service(test_path)
	var key_event: InputEventKey = _key_event(KEY_F9)
	var first: Dictionary = KeyBindingService.rebind(&"focus_selection", key_event)
	assert_true(bool(first.get("ok", false)), "first bind to F9 should succeed: %s" % str(first))
	var second: Dictionary = KeyBindingService.rebind(&"camera_drag", key_event)
	assert_false(bool(second.get("ok", true)), "second bind to same key should be rejected")
	assert_eq(String(second.get("reason", "")), "conflict", "rejection reason should be conflict")
	assert_eq(second.get("conflict_action"), &"focus_selection", "conflict owner should be reported")


func test_keybinding_reset_to_defaults() -> void:
	var test_path: String = TEST_DIR + "test_keybinds_reset.cfg"
	_fresh_service(test_path)
	var action: StringName = &"focus_selection"
	var default_events: Array[InputEvent] = KeyBindingService.get_default_events(action)
	assert_false(_has_key(default_events, KEY_F7), "F7 is not a shipped default")
	var result: Dictionary = KeyBindingService.rebind(action, _key_event(KEY_F7))
	assert_true(bool(result.get("ok", false)), "F7 rebind should succeed: %s" % str(result))
	assert_true(_has_key(InputMap.action_get_events(action), KEY_F7), "live InputMap should use F7")

	KeyBindingService.reset_all()
	assert_false(_has_key(InputMap.action_get_events(action), KEY_F7), "F7 removed after reset")
	for event: InputEvent in default_events:
		if event is InputEventKey:
			assert_true(
				_has_key(InputMap.action_get_events(action), (event as InputEventKey).physical_keycode),
				"default binding restored after reset"
			)


func test_keybinding_action_specs_coverage() -> void:
	for spec: Dictionary in KeyBindingService.ACTION_SPECS:
		assert_true(spec.has("action"), "Spec should have 'action' field")
		assert_true(spec.has("label"), "Spec should have 'label' field")
		assert_true(spec.has("group"), "Spec should have 'group' field")
		assert_true(spec.action is StringName, "action should be StringName")
		assert_true(spec.label is String, "label should be String")
		assert_true(spec.group in KeyBindingService.GROUP_ORDER, "group should be in GROUP_ORDER")


func test_keybinding_pure_modifier_rejection() -> void:
	_fresh_service(TEST_DIR + "test_keybinds_modifiers.cfg")
	var result: Dictionary = KeyBindingService.rebind(&"camera_pan_up", _key_event(KEY_SHIFT))
	assert_false(bool(result.get("ok", true)), "pure modifier keys should be rejected: %s" % str(result))
	assert_eq(String(result.get("reason", "")), "invalid_event", "invalid event reason expected")


func test_keybinding_escape_rejection() -> void:
	_fresh_service(TEST_DIR + "test_keybinds_escape.cfg")
	var result: Dictionary = KeyBindingService.rebind(&"camera_pan_up", _key_event(KEY_ESCAPE))
	assert_false(bool(result.get("ok", true)), "Escape should be rejected: %s" % str(result))
	assert_eq(String(result.get("reason", "")), "invalid_event", "invalid event reason expected")
