extends "res://tests/framework/test_case.gd"
## Integration tests for the Controls tab rebinding flow: Rebind buttons,
## "Press a key" capture dialog, conflict rejection + swap, Esc cancel, reset.

const OVERLAY_PATH: String = "res://scenes/ui/settings_overlay.tscn"
const TEMP_SETTINGS: String = "user://test_key_rebinding_ui_settings.cfg"
const MISSING_SETTINGS: String = "user://__missing_key_rebinding_ui_settings.cfg"
const TEMP_KEYBINDS: String = "user://test_key_rebinding_ui_keybinds.cfg"
const MISSING_KEYBINDS: String = "user://__missing_key_rebinding_ui_keybinds.cfg"


func before_each() -> void:
	_delete_temps()
	GameSettings.load_settings(MISSING_SETTINGS)
	GameSettings.set_save_path_override(TEMP_SETTINGS)
	KeyBindingService.load_and_apply(MISSING_KEYBINDS)
	KeyBindingService.set_save_path_override(TEMP_KEYBINDS)


func after_each() -> void:
	GameSettings.set_save_path_override("")
	KeyBindingService.set_save_path_override("")
	KeyBindingService.reset_all()
	_delete_temps()
	GameSettings.load_settings(MISSING_SETTINGS)


func _delete_temps() -> void:
	for path: String in [TEMP_SETTINGS, TEMP_KEYBINDS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _spawn_overlay() -> SettingsOverlay:
	var packed: PackedScene = load(OVERLAY_PATH) as PackedScene
	assert_not_null(packed, "settings_overlay.tscn loads")
	if packed == null:
		return null
	var overlay: SettingsOverlay = packed.instantiate() as SettingsOverlay
	add_root_node(overlay)
	await wait_physics_frames(2)
	overlay.open(&"controls")
	await wait_physics_frames(1)
	return overlay


func _find_named(node: Node, target_name: String) -> Node:
	if node == null:
		return null
	if node.name == target_name:
		return node
	for child: Node in node.get_children():
		var found: Node = _find_named(child, target_name)
		if found != null:
			return found
	return null


func _press_key(overlay: SettingsOverlay, code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.device = KeyBindingService.KEY_DEVICE
	event.pressed = true
	overlay._input(event)


func _key_trigger(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.device = KeyBindingService.KEY_DEVICE
	return event


func _chip_texts(row_control: Control) -> Array[String]:
	var texts: Array[String] = []
	if row_control == null:
		return texts
	var keys_box: Node = _find_named(row_control, "Keys")
	if keys_box == null:
		return texts
	for chip: Node in keys_box.get_children():
		for child: Node in chip.get_children():
			if child is Label:
				texts.append((child as Label).text)
	return texts


func _row_for_action(overlay: SettingsOverlay, action: StringName) -> Control:
	var button: Button = overlay.get_rebind_button(action)
	if button == null:
		return null
	return button.get_parent() as Control


func test_rebind_buttons_exist_for_every_action_with_live_key_chips() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	assert_eq(overlay.get_active_tab(), &"controls")
	for action: StringName in KeyBindingService.get_actions():
		var button: Button = overlay.get_rebind_button(action)
		assert_not_null(button, "Rebind button for %s" % action)
		if button == null:
			continue
		assert_eq(button.text, "Rebind")
		assert_eq(button.focus_mode, Control.FOCUS_ALL, "%s Rebind is keyboard focusable" % action)
		var chips: Array[String] = _chip_texts(_row_for_action(overlay, action))
		assert_false(chips.is_empty(), "%s row shows current key chips" % action)
		for label: String in SettingsOverlay.get_action_key_labels(action):
			assert_true(chips.has(label), "%s chip %s comes from InputMap" % [action, label])
		var tag: Label = _find_named(_row_for_action(overlay, action), "Rebound_%s" % String(action)) as Label
		assert_not_null(tag, "%s has a Custom tag" % action)
		if tag != null:
			assert_false(tag.visible, "%s starts without Custom tag" % action)
	assert_not_null(overlay.get_reset_all_keybinds_button(), "Reset all bindings button exists")
	assert_not_null(overlay.get_capture_cancel_button(), "capture dialog Cancel button exists")
	assert_false(overlay.is_rebind_capture_active(), "capture dialog hidden initially")


func test_rebind_capture_accepts_key_updates_label_and_persists() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	var changed_count: Array[int] = [0]
	overlay.keybinds_changed.connect(func() -> void: changed_count[0] += 1)
	var button: Button = overlay.get_rebind_button(&"camera_pan_up")
	assert_not_null(button)
	if button == null:
		return
	button.pressed.emit()
	assert_true(overlay.is_rebind_capture_active(), "Rebind opens capture dialog")
	assert_eq(overlay.get_capture_action(), &"camera_pan_up")
	assert_eq(overlay.get_capture_title_text(), "REBIND PAN UP")
	assert_eq(overlay.get_capture_prompt_text(), "Press a key. Esc cancels.")
	assert_eq(overlay.get_capture_status_text(), "", "no conflict text initially")
	assert_false(overlay.get_capture_swap_button().visible, "Swap hidden before conflict")
	_press_key(overlay, KEY_I)
	assert_false(overlay.is_rebind_capture_active(), "capture closes after a valid key")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["I", "↑"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_I), &"camera_pan_up"), "InputMap updated live")
	assert_false(InputMap.event_is_action(_key_trigger(KEY_W), &"camera_pan_up"), "old key released")
	var chips: Array[String] = _chip_texts(_row_for_action(overlay, &"camera_pan_up"))
	assert_true(chips.has("I") and chips.has("↑"), "row chips show I and ↑ (%s)" % str(chips))
	var tag: Label = _find_named(_row_for_action(overlay, &"camera_pan_up"), "Rebound_camera_pan_up") as Label
	assert_true(tag != null and tag.visible, "Custom tag shown for rebound action")
	assert_eq(overlay.get_rebind_status_text(), "Pan up rebound to I.")
	assert_eq(changed_count[0], 1, "keybinds_changed emitted once")
	assert_true(FileAccess.file_exists(TEMP_KEYBINDS), "keybinds auto-saved to override path")
	KeyBindingService.reset_all()
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"))
	assert_true(KeyBindingService.load_and_apply(TEMP_KEYBINDS), "saved rebind reloads")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["I", "↑"] as Array[String])
	# Invalid capture input keeps the dialog open with feedback.
	button = overlay.get_rebind_button(&"stop")
	button.pressed.emit()
	_press_key(overlay, KEY_SHIFT)
	assert_true(overlay.is_rebind_capture_active(), "modifier key does not close capture")
	assert_true(overlay.get_capture_status_text().contains("cannot be bound"), "invalid key feedback shown")
	assert_eq(KeyBindingService.get_bound_keys(&"stop"), ["X"] as Array[String], "invalid key changes nothing")
	_press_key(overlay, KEY_Z)
	assert_false(overlay.is_rebind_capture_active())
	assert_eq(KeyBindingService.get_bound_keys(&"stop"), ["Z"] as Array[String])


func test_capture_conflict_is_rejected_then_swap_succeeds() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.get_rebind_button(&"camera_pan_up").pressed.emit()
	_press_key(overlay, KEY_S)
	assert_true(overlay.is_rebind_capture_active(), "conflict keeps capture dialog open")
	assert_true(overlay.get_capture_status_text().contains("S is already bound to Pan down"), "conflict names owner: %s" % overlay.get_capture_status_text())
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String], "conflict changes nothing")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_down"), ["S", "↓"] as Array[String])
	assert_true(overlay.get_capture_swap_button().visible, "Swap button offered on conflict")
	assert_eq(overlay.get_capture_swap_button().text, "Swap with Pan down")
	assert_false(FileAccess.file_exists(TEMP_KEYBINDS), "rejected conflict does not save")
	overlay.get_capture_swap_button().pressed.emit()
	assert_false(overlay.is_rebind_capture_active(), "swap closes capture dialog")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["S", "↑"] as Array[String], "Pan up took S")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_down"), ["W", "↓"] as Array[String], "Pan down took W")
	assert_true(InputMap.event_is_action(_key_trigger(KEY_S), &"camera_pan_up"))
	assert_true(InputMap.event_is_action(_key_trigger(KEY_W), &"camera_pan_down"))
	assert_eq(overlay.get_rebind_status_text(), "Pan up and Pan down swapped.")
	var up_chips: Array[String] = _chip_texts(_row_for_action(overlay, &"camera_pan_up"))
	var down_chips: Array[String] = _chip_texts(_row_for_action(overlay, &"camera_pan_down"))
	assert_true(up_chips.has("S") and down_chips.has("W"), "both rows refresh after swap")
	assert_true(FileAccess.file_exists(TEMP_KEYBINDS), "swap saved")
	KeyBindingService.reset_all()
	assert_true(KeyBindingService.load_and_apply(TEMP_KEYBINDS))
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["S", "↑"] as Array[String], "swap persisted")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_down"), ["W", "↓"] as Array[String], "swap persisted for both")
	# Swapping back through the UI restores the default layout too.
	overlay.get_rebind_button(&"camera_pan_up").pressed.emit()
	_press_key(overlay, KEY_W)
	assert_true(overlay.get_capture_swap_button().visible)
	overlay.get_capture_swap_button().pressed.emit()
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"), "second swap restores default")
	assert_false(KeyBindingService.is_rebound(&"camera_pan_down"))


func test_escape_cancels_capture_without_closing_overlay() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.get_rebind_button(&"camera_pan_up").pressed.emit()
	assert_true(overlay.is_rebind_capture_active())
	_press_key(overlay, KEY_ESCAPE)
	assert_false(overlay.is_rebind_capture_active(), "Esc cancels capture")
	assert_true(overlay.is_open(), "overlay stays open after cancelling capture")
	assert_eq(overlay.get_active_tab(), &"controls", "Controls tab stays active")
	assert_eq(overlay.get_rebind_status_text(), "Rebind cancelled.")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String], "cancel changes nothing")
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"))
	# Cancel button click also closes the dialog.
	overlay.get_rebind_button(&"stop").pressed.emit()
	overlay.get_capture_cancel_button().pressed.emit()
	assert_false(overlay.is_rebind_capture_active(), "Cancel button closes capture")
	# With no capture active, Esc closes the overlay as before.
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	overlay._input(cancel)
	assert_false(overlay.is_open(), "Esc closes the overlay when not capturing")


func test_reset_action_and_reset_all_bindings_buttons() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.get_rebind_button(&"camera_pan_up").pressed.emit()
	_press_key(overlay, KEY_I)
	overlay.get_rebind_button(&"stop").pressed.emit()
	_press_key(overlay, KEY_Z)
	assert_true(KeyBindingService.is_rebound(&"camera_pan_up"))
	assert_true(KeyBindingService.is_rebound(&"stop"))
	assert_true(overlay.reset_keybind(&"camera_pan_up"), "reset single action succeeds")
	assert_false(KeyBindingService.is_rebound(&"camera_pan_up"), "Pan up reset")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_W), &"camera_pan_up"), "W pans up again")
	assert_true(KeyBindingService.is_rebound(&"stop"), "other rebound action untouched")
	assert_eq(overlay.get_rebind_status_text(), "Pan up reset to default.")
	var tag: Label = _find_named(_row_for_action(overlay, &"camera_pan_up"), "Rebound_camera_pan_up") as Label
	assert_false(tag.visible, "Custom tag hidden after single reset")
	assert_false(overlay.reset_keybind(&"bogus_action"), "unknown action reset rejected")
	var reset_all: Button = overlay.get_reset_all_keybinds_button()
	assert_not_null(reset_all)
	reset_all.pressed.emit()
	assert_false(KeyBindingService.is_rebound(&"stop"), "Reset all bindings restores stop")
	assert_eq(KeyBindingService.get_bound_keys(&"stop"), ["X"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_X), &"stop"))
	assert_false(InputMap.event_is_action(_key_trigger(KEY_Z), &"stop"), "custom key released")
	assert_eq(overlay.get_rebind_status_text(), "All key bindings reset to defaults.")
	var stop_tag: Label = _find_named(_row_for_action(overlay, &"stop"), "Rebound_stop") as Label
	assert_false(stop_tag.visible, "Custom tag cleared after Reset all")
	KeyBindingService.reset_all()
	assert_true(KeyBindingService.load_and_apply(TEMP_KEYBINDS), "reset-all file loads")
	assert_false(KeyBindingService.is_rebound(&"stop"), "reset-all persisted defaults")
	assert_eq(KeyBindingService.get_bound_keys(&"camera_pan_up"), ["W", "↑"] as Array[String])


func test_help_codex_row_rebinds_through_ui_and_shows_custom_tag() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	var button: Button = overlay.get_rebind_button(&"toggle_help")
	assert_not_null(button, "Rebind button exists for toggle_help (Help Codex)")
	if button == null:
		return
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F1"] as Array[String], "Help Codex starts on F1")
	var chips_before: Array[String] = _chip_texts(_row_for_action(overlay, &"toggle_help"))
	assert_true(chips_before.has("F1"), "Help row starts with the F1 chip (%s)" % str(chips_before))
	button.pressed.emit()
	assert_true(overlay.is_rebind_capture_active(), "Rebind opens the capture dialog for Help")
	assert_eq(overlay.get_capture_action(), &"toggle_help")
	assert_eq(overlay.get_capture_title_text(), "REBIND HELP CODEX")
	_press_key(overlay, KEY_F9)
	assert_false(overlay.is_rebind_capture_active(), "capture closes after binding F9")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F9"] as Array[String])
	assert_true(InputMap.event_is_action(_key_trigger(KEY_F9), &"toggle_help"), "F9 opens Help live in InputMap")
	assert_false(InputMap.event_is_action(_key_trigger(KEY_F1), &"toggle_help"), "F1 released")
	var chips_after: Array[String] = _chip_texts(_row_for_action(overlay, &"toggle_help"))
	assert_true(chips_after.has("F9") and not chips_after.has("F1"), "row chips show F9 only (%s)" % str(chips_after))
	var tag: Label = _find_named(_row_for_action(overlay, &"toggle_help"), "Rebound_toggle_help") as Label
	assert_true(tag != null and tag.visible, "Custom tag shown for Help Codex")
	assert_eq(overlay.get_rebind_status_text(), "Help Codex rebound to F9.")
	assert_true(FileAccess.file_exists(TEMP_KEYBINDS), "rebound Help key auto-saved")
	KeyBindingService.reset_all()
	assert_true(KeyBindingService.load_and_apply(TEMP_KEYBINDS), "saved Help key reloads")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F9"] as Array[String], "Help key persisted")
	assert_true(overlay.reset_keybind(&"toggle_help"), "reset single Help binding succeeds")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F1"] as Array[String], "Help reset restores F1")
	assert_false(KeyBindingService.is_rebound(&"toggle_help"))
	assert_eq(overlay.get_rebind_status_text(), "Help Codex reset to default.")
