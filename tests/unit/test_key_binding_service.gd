extends "res://tests/framework/test_case.gd"
## Unit tests for KeyBindingService: defaults, live InputMap rebinding,
## conflict detection / swap, persistence round trips and corrupt-file fallback.

const TEMP_PATH: String = "user://test_keybinds_service.cfg"
const MISSING_PATH: String = "user://__missing_keybinds_service.cfg"
const CORRUPT_PATH: String = "user://__corrupt_keybinds_service.cfg"


func before_each() -> void:
	_delete_temp()
	KeyBindingService.set_save_path_override(TEMP_PATH)
	KeyBindingService.load_and_apply(MISSING_PATH)


func after_each() -> void:
	KeyBindingService.reset_all()
	KeyBindingService.set_save_path_override("")
	_delete_temp()


func _delete_temp() -> void:
	for path: String in [TEMP_PATH, CORRUPT_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _key(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.pressed = true
	return event


func _key_trigger(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.device = KeyBindingService.KEY_DEVICE
	return event


func _mouse_trigger(button: int) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button as MouseButton
	event.device = KeyBindingService.MOUSE_DEVICE
	return event


func test_defaults_cover_every_managed_action_from_project_input_map() -> void:
	var actions: Array[StringName] = KeyBindingService.get_actions()
	assert_eq(actions.size(), 40, "40 managed actions including toggle_help, garrison_alarm and patrol (Q/E rotate removed)")
	assert_eq(actions.size(), KeyBindingService.ACTION_SPECS.size())
	assert_eq(KeyBindingService.get_save_path(), TEMP_PATH, "test override controls save path")
	for action: StringName in actions:
		assert_true(InputMap.has_action(action), "InputMap defines %s" % action)
		assert_false(KeyBindingService.get_bound_keys(action).is_empty(), "%s has default keys" % action)
		assert_false(KeyBindingService.is_rebound(action), "%s starts at default" % action)
		assert_true(KeyBindingService.has_action(action), "service knows %s" % action)
		assert_false(KeyBindingService.get_action_label(action).is_empty(), "%s has a label" % action)
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String])
	assert_eq(KeyBindingService.get_bound_keys(&"camera_zoom_in"), ["Wheel Up"] as Array[String])
	assert_eq(KeyBindingService.get_bound_keys(&"select"), ["Left Click"] as Array[String])
	assert_eq(KeyBindingService.get_bound_keys(&"command"), ["Right Click"] as Array[String])
	assert_eq(KeyBindingService.get_bound_keys(&"select_idle_worker"), ["Period"] as Array[String])
	assert_eq(KeyBindingService.get_bound_keys(&"cancel_action"), ["Esc"] as Array[String])
	assert_eq(KeyBindingService.get_bound_keys(&"add_to_selection"), ["Shift"] as Array[String])
	assert_eq(KeyBindingService.get_primary_key_label(&"camera_pan_up"), "W")
	assert_eq(KeyBindingService.get_primary_key_label(&"hero_skill_mount"), "1")
	assert_eq(KeyBindingService.get_action_label(&"hero_skill_mend"), "Hero skill: Mend")
	assert_eq(KeyBindingService.get_action_group(&"toggle_combat_log"), KeyBindingService.GROUP_HERO)
	assert_eq(KeyBindingService.get_actions_in_group(KeyBindingService.GROUP_HERO).size(), 10, "HERO & ACTIONS group has ten actions")
	assert_eq(KeyBindingService.get_actions_in_group(KeyBindingService.GROUP_SELECTION).size(), 18, "SELECTION & ORDERS group has eighteen actions")
	assert_eq(KeyBindingService.get_bound_keys(&"patrol"), ["P"] as Array[String], "patrol defaults to P")
	assert_eq(KeyBindingService.get_action_label(&"patrol"), "Patrol")
	assert_true(KeyBindingService.has_action(&"garrison_alarm"), "garrison_alarm is a managed action")
	assert_eq(KeyBindingService.get_bound_keys(&"garrison_alarm"), ["G"] as Array[String], "garrison_alarm defaults to G")
	assert_eq(KeyBindingService.get_primary_key_label(&"garrison_alarm"), "G")
	assert_eq(KeyBindingService.get_action_label(&"garrison_alarm"), "Garrison alarm")
	assert_eq(KeyBindingService.get_action_group(&"garrison_alarm"), KeyBindingService.GROUP_SELECTION)
	assert_true(KeyBindingService.has_action(&"toggle_help"), "toggle_help is a managed action")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F1"] as Array[String], "toggle_help defaults to F1")
	assert_eq(KeyBindingService.get_primary_key_label(&"toggle_help"), "F1")
	assert_eq(KeyBindingService.get_action_label(&"toggle_help"), "Help Codex")
	assert_eq(KeyBindingService.get_action_group(&"toggle_help"), KeyBindingService.GROUP_MATCH)
	assert_eq(
		KeyBindingService.get_actions_in_group(KeyBindingService.GROUP_MATCH).size(), 4,
		"MATCH & HUD group has four actions (Help, Cancel, HUD, Restart)"
	)
	assert_false(KeyBindingService.has_action(&"bogus_action"))
	assert_false(KeyBindingService.reset_action(&"bogus_action"), "unknown action reset rejected")
	assert_eq(int(KeyBindingService.rebind(&"bogus_action", _key(KEY_I)).get("reason", "") == "unknown_action"), 1)
	assert_eq(KeyBindingService.format_event_label(_key(KEY_ESCAPE)), "Esc")
	assert_eq(KeyBindingService.format_event_label(_mouse_trigger(MOUSE_BUTTON_MIDDLE)), "Middle Click")
	assert_eq(KeyBindingService.format_event_label(_mouse_trigger(MOUSE_BUTTON_WHEEL_DOWN)), "Wheel Down")


func test_rebind_applies_to_input_map_and_reset_restores() -> void:
	assert_true(InputMap.event_is_action(_key_trigger(KEY_W), &"camera_pan_up"), "W drives pan up by default")
	var result: Dictionary = KeyBindingService.rebind(&"camera_pan_up", _key(KEY_I))
	assert_true(bool(result.get("ok", false)), "rebind succeeds: %s" % str(result))
	assert_eq(String(result.get("reason", "")), "ok")
	assert_true(KeyBindingService.is_rebound(&"camera_pan_up"))
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["I", "↑"] as Array[String], "primary replaced, arrow kept")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_I), &"camera_pan_up"), "I drives pan up live")
	assert_false(InputMap.event_is_action(_key_trigger(KEY_W), &"camera_pan_up"), "W released")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_S), &"camera_pan_down"), "other actions untouched")
	# Rebinding a mouse action to a free key and a key action to a freed mouse button.
	var drag_result: Dictionary = KeyBindingService.rebind(&"camera_drag", _key(KEY_J))
	assert_true(bool(drag_result.get("ok", false)), "drag pan to J")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_drag"), ["J"] as Array[String])
	var stance_result: Dictionary = KeyBindingService.rebind(&"cycle_stance", _mouse_trigger(MOUSE_BUTTON_MIDDLE))
	assert_true(bool(stance_result.get("ok", false)), "cycle stance to middle click")
	assert_eq(KeyBindingService.get_bound_keys(&"cycle_stance"), ["Middle Click"] as Array[String])
	assert_true(
		InputMap.event_is_action(_mouse_trigger(MOUSE_BUTTON_MIDDLE), &"cycle_stance"),
		"mouse rebind matches InputMap"
	)
	# Same-key rebind is a no-op.
	var unchanged: Dictionary = KeyBindingService.rebind(&"camera_pan_up", _key(KEY_I))
	assert_true(bool(unchanged.get("ok", false)))
	assert_eq(String(unchanged.get("reason", "")), "unchanged")
	# Invalid / reserved events are rejected without changes.
	assert_eq(String(KeyBindingService.rebind(&"camera_pan_up", _key(KEY_ESCAPE)).get("reason", "")), "invalid_event")
	assert_eq(String(KeyBindingService.rebind(&"camera_pan_up", _key(KEY_SHIFT)).get("reason", "")), "invalid_event")
	assert_eq(String(KeyBindingService.rebind(&"camera_pan_up", _key(KEY_CTRL)).get("reason", "")), "invalid_event")
	assert_eq(String(KeyBindingService.rebind(&"camera_pan_up", InputEventAction.new()).get("reason", "")), "invalid_event")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["I", "↑"] as Array[String], "rejections keep binding")
	# Per-action reset restores only that action.
	assert_true(KeyBindingService.reset_action(&"camera_pan_up"))
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"))
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_W), &"camera_pan_up"), "W pan restored in InputMap")
	assert_true(KeyBindingService.is_rebound(&"camera_drag"), "other rebound action kept")
	# Reset all restores everything.
	KeyBindingService.reset_all()
	assert_false(KeyBindingService.is_rebound(&"camera_drag"))
	assert_false(KeyBindingService.is_rebound(&"cycle_stance"))
	assert_eq(KeyBindingService.get_bound_keys(&"cycle_stance"), ["V"] as Array[String])
	assert_false(InputMap.event_is_action(_mouse_trigger(MOUSE_BUTTON_MIDDLE), &"cycle_stance"), "old mouse binding cleared")
	assert_true(InputMap.event_is_action(_mouse_trigger(MOUSE_BUTTON_MIDDLE), &"camera_drag"), "drag pan restored")


func test_conflict_detection_swap_and_swap_blocked() -> void:
	var conflict: Dictionary = KeyBindingService.rebind(&"camera_pan_up", _key(KEY_S))
	assert_false(bool(conflict.get("ok", true)), "conflict rejected without swap")
	assert_eq(String(conflict.get("reason", "")), "conflict")
	assert_eq(conflict.get("conflict_action"), &"camera_pan_down", "names conflicting action")
	assert_eq(String(conflict.get("conflict_label", "")), "Pan down")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String], "rejection changes nothing")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_down"), ["S", "↓"] as Array[String], "conflict untouched")
	# Explicit swap exchanges the primary bindings.
	var swapped: Dictionary = KeyBindingService.rebind(&"camera_pan_up", _key(KEY_S), true)
	assert_true(bool(swapped.get("ok", false)), "swap accepted: %s" % str(swapped))
	assert_true(bool(swapped.get("swapped", false)))
	assert_eq(String(swapped.get("reason", "")), "swapped")
	assert_eq(swapped.get("conflict_action"), &"camera_pan_down")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["S", "↑"] as Array[String])
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_down"), ["W", "↓"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_S), &"camera_pan_up"), "S now pans up")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_W), &"camera_pan_down"), "W now pans down")
	# Swapping an action whose old key is shared by a third default action is blocked
	# because the conflicting action has no other binding to receive.
	KeyBindingService.reset_all()
	var blocked: Dictionary = KeyBindingService.rebind(&"group_1", _key(KEY_2), true)
	assert_false(bool(blocked.get("ok", true)), "swap blocked when target has one binding and old key is shared")
	assert_eq(String(blocked.get("reason", "")), "swap_blocked")
	assert_eq(blocked.get("conflict_action"), &"group_2")
	assert_eq(KeyBindingService.get_bound_keys(&"group_1"), ["1"] as Array[String], "blocked swap changes nothing")
	assert_eq(KeyBindingService.get_bound_keys(&"group_2"), ["2"] as Array[String])
	# Rebinding a shared default key to a free key is allowed; the freed key stays with others.
	var mount_to_m: Dictionary = KeyBindingService.rebind(&"hero_skill_mount", _key(KEY_M))
	assert_true(bool(mount_to_m.get("ok", false)), "hero skill Mount moved to M")
	assert_false(InputMap.event_is_action(_key_trigger(KEY_1), &"hero_skill_mount"))
	assert_true(InputMap.event_is_action(_key_trigger(KEY_M), &"hero_skill_mount"), "M drives hero skill Mount")
	assert_eq(KeyBindingService.get_bound_keys(&"hero_skill_mount"), ["M"] as Array[String])
	KeyBindingService.reset_all()
	assert_true(InputMap.event_is_action(_key_trigger(KEY_M), &"hero_skill_mount") == false, "M freed after reset")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_1), &"hero_skill_mount"), "1 restored for hero skill Mount")


func test_garrison_alarm_rebinds_detects_conflict_and_resets() -> void:
	assert_true(InputMap.event_is_action(_key_trigger(KEY_G), &"garrison_alarm"), "G triggers garrison_alarm by default")
	var result: Dictionary = KeyBindingService.rebind(&"garrison_alarm", _key(KEY_J))
	assert_true(bool(result.get("ok", false)), "garrison_alarm rebinds to J: %s" % str(result))
	assert_eq(String(result.get("reason", "")), "ok")
	assert_true(KeyBindingService.is_rebound(&"garrison_alarm"))
	assert_eq(KeyBindingService.get_bound_keys(&"garrison_alarm"), ["J"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_J), &"garrison_alarm"), "J triggers garrison_alarm live")
	assert_false(InputMap.event_is_action(_key_trigger(KEY_G), &"garrison_alarm"), "G released after rebind")
	var conflict: Dictionary = KeyBindingService.rebind(&"garrison_alarm", _key(KEY_H))
	assert_false(bool(conflict.get("ok", true)), "H conflicts with toggle_hud")
	assert_eq(conflict.get("conflict_action"), &"toggle_hud")
	assert_eq(KeyBindingService.get_bound_keys(&"garrison_alarm"), ["J"] as Array[String], "conflict changes nothing")
	assert_true(KeyBindingService.reset_action(&"garrison_alarm"))
	assert_false(KeyBindingService.is_rebound(&"garrison_alarm"))
	assert_eq(KeyBindingService.get_bound_keys(&"garrison_alarm"), ["G"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_G), &"garrison_alarm"), "G restored in InputMap")


func test_toggle_help_rebinds_persists_detects_conflicts_and_resets() -> void:
	# Default F1 binding is live in InputMap.
	assert_true(InputMap.event_is_action(_key_trigger(KEY_F1), &"toggle_help"), "F1 opens Help by default")
	# Rebind to a free key: applies live, marks rebound, survives save/load.
	var result: Dictionary = KeyBindingService.rebind(&"toggle_help", _key(KEY_F9))
	assert_true(bool(result.get("ok", false)), "toggle_help rebinds to F9: %s" % str(result))
	assert_eq(String(result.get("reason", "")), "ok")
	assert_true(KeyBindingService.is_rebound(&"toggle_help"))
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F9"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_F9), &"toggle_help"), "F9 opens Help live")
	assert_false(InputMap.event_is_action(_key_trigger(KEY_F1), &"toggle_help"), "F1 released after rebind")
	assert_true(KeyBindingService.save(), "keybinds save")
	KeyBindingService.reset_all()
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F1"] as Array[String], "reset_all restores F1")
	assert_false(KeyBindingService.is_rebound(&"toggle_help"))
	assert_true(KeyBindingService.load_and_apply(TEMP_PATH), "saved keybinds load")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F9"] as Array[String], "rebound Help key persisted")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_F9), &"toggle_help"), "loaded Help key applied to InputMap")
	# Conflict detection: H belongs to toggle_hud; rejected without swap, swapped with it.
	var conflict: Dictionary = KeyBindingService.rebind(&"toggle_help", _key(KEY_H))
	assert_false(bool(conflict.get("ok", true)), "H conflicts with the HUD toggle")
	assert_eq(String(conflict.get("reason", "")), "conflict")
	assert_eq(conflict.get("conflict_action"), &"toggle_hud")
	assert_eq(String(conflict.get("conflict_label", "")), "Hide / show HUD")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F9"] as Array[String], "conflict changes nothing")
	var swapped: Dictionary = KeyBindingService.rebind(&"toggle_help", _key(KEY_H), true)
	assert_true(bool(swapped.get("ok", false)), "swap accepted: %s" % str(swapped))
	assert_eq(String(swapped.get("reason", "")), "swapped")
	assert_eq(swapped.get("conflict_action"), &"toggle_hud")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["H"] as Array[String])
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_hud"), ["F9", "F10"] as Array[String], "HUD toggle receives the old Help key")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_H), &"toggle_help"), "H opens Help after swap")
	# Per-action reset restores only toggle_help.
	assert_true(KeyBindingService.reset_action(&"toggle_help"))
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F1"] as Array[String])
	assert_false(KeyBindingService.is_rebound(&"toggle_help"))
	assert_true(InputMap.event_is_action(_key_trigger(KEY_F1), &"toggle_help"), "F1 restored in InputMap")
	assert_true(KeyBindingService.is_rebound(&"toggle_hud"), "other rebound action untouched by single reset")
	KeyBindingService.reset_all()
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_hud"), ["H", "F10"] as Array[String], "reset_all restores HUD toggle")


func test_persistence_round_trip_and_corrupt_or_invalid_files_fall_back() -> void:
	assert_true(KeyBindingService.rebind(&"camera_pan_up", _key(KEY_I)).get("ok", false))
	var mouse_conflict: Dictionary = KeyBindingService.rebind(&"cycle_stance", _mouse_trigger(MOUSE_BUTTON_RIGHT))
	assert_false(bool(mouse_conflict.get("ok", true)), "right click conflicts with command")
	assert_eq(mouse_conflict.get("conflict_action"), &"command")
	assert_true(bool(KeyBindingService.rebind(&"hero_skill_mend", _key(KEY_K)).get("ok", false)), "hero skill Mend to K")
	assert_true(KeyBindingService.save(), "save to override path")
	assert_true(FileAccess.file_exists(TEMP_PATH), "keybinds file written")
	KeyBindingService.reset_all()
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"))
	assert_true(KeyBindingService.load_and_apply(TEMP_PATH), "load saved file")
	assert_true(KeyBindingService.is_rebound(&"camera_pan_up"))
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["I", "↑"] as Array[String], "key persisted")
	assert_eq(KeyBindingService.get_bound_keys(&"hero_skill_mend"), ["K"] as Array[String], "second key persisted")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_I), &"camera_pan_up"), "loaded bindings applied to InputMap")
	assert_false(KeyBindingService.load_and_apply(MISSING_PATH), "missing file reports false")
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"), "missing file restores defaults")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String])
	# Corrupt file falls back to defaults and still applies them.
	var corrupt: FileAccess = FileAccess.open(CORRUPT_PATH, FileAccess.WRITE)
	if corrupt != null:
		corrupt.store_string("[[[ not a ConfigFile at all")
		corrupt.close()
	assert_true(FileAccess.file_exists(CORRUPT_PATH), "corrupt file exists")
	assert_false(KeyBindingService.load_and_apply(CORRUPT_PATH), "corrupt file reports false")
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"), "corrupt file falls back to defaults")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_W), &"camera_pan_up"), "defaults applied after corrupt load")
	# Invalid entries fall back per action while valid entries still load.
	var config := ConfigFile.new()
	config.set_value("keybinds", "camera_pan_up", [{"type": "key", "code": KEY_ESCAPE}])
	config.set_value("keybinds", "camera_pan_down", [{"type": "bogus", "code": 1}])
	config.set_value("keybinds", "camera_zoom_in", "not-an-array")
	config.set_value("keybinds", "camera_zoom_out", [])
	config.set_value("keybinds", "toggle_combat_log", [{"type": "key", "code": KEY_K}])
	config.set_value("keybinds", "unknown_action", [{"type": "key", "code": KEY_Z}])
	assert_eq(config.save(TEMP_PATH), OK)
	assert_true(KeyBindingService.load_and_apply(TEMP_PATH), "file with some invalid entries loads")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String], "reserved Esc entry rejected")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_down"), ["S", "↓"] as Array[String], "unknown entry type rejected")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_zoom_in"), ["Wheel Up"] as Array[String], "non-array rejected")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_zoom_out"), ["Wheel Down"] as Array[String], "empty array cannot unbind")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_combat_log"), ["K"] as Array[String], "valid entry still applied")
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"), "invalid entry falls back to default")
	# Save path override + default save() target.
	KeyBindingService.reset_all()
	assert_true(KeyBindingService.rebind(&"stop", _key(KEY_Z)).get("ok", false))
	assert_true(KeyBindingService.save())
	assert_true(KeyBindingService.load_and_apply(), "empty path uses save path override")
	assert_eq(KeyBindingService.get_bound_keys(&"stop"), ["Z"] as Array[String], "saved stop remap reloaded")
