extends "res://tests/framework/test_case.gd"
## QA regression: real mouse clicks on the main menu and shared settings overlay.
##
## Covers QA Round 1 menu sweep: every remaining main menu button reacts to a
## real left click at its center, removed duel/LAN controls are gone, keyboard
## Enter activates the initial focus, and the Settings overlay
## opens/blocks/closes via real clicks.

const MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const TEMP_PATH: String = "user://test_qa_menu_clicks.cfg"
const MISSING_PATH: String = "user://__missing_qa_menu_clicks.cfg"


func before_each() -> void:
	NetworkLaunchConfig.reset()
	_delete_temp()
	GameSettings.ensure_loaded(MISSING_PATH)
	GameSettings.load_settings(MISSING_PATH)
	GameSettings.set_save_path_override(TEMP_PATH)


func after_each() -> void:
	GameSettings.set_save_path_override("")
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)
	NetworkLaunchConfig.reset()


func _delete_temp() -> void:
	if FileAccess.file_exists(TEMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_PATH))


func _spawn_menu() -> MainMenu:
	var packed: PackedScene = load(MENU_SCENE_PATH) as PackedScene
	assert_not_null(packed, "main_menu.tscn must load")
	if packed == null:
		return null
	var menu: MainMenu = packed.instantiate() as MainMenu
	menu.navigation_enabled = false
	add_root_node(menu)
	await wait_physics_frames(3)
	return menu


func _push_button(position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = position
	event.global_position = position
	if pressed and button == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_scene_tree().root.push_input(event)


func _real_click(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	get_scene_tree().root.push_input(motion)
	await get_scene_tree().process_frame
	_push_button(position, MOUSE_BUTTON_LEFT, true)
	await get_scene_tree().process_frame
	_push_button(position, MOUSE_BUTTON_LEFT, false)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _push_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await get_scene_tree().process_frame


func test_real_mouse_clicks_navigate_from_every_menu_button() -> void:
	var cases: Array[Dictionary] = [
		{"name": "SkirmishButton", "path": "res://scenes/menus/nation_select.tscn"},
		{"name": "MultiplayerButton", "path": "res://scenes/multiplayer/server_browser.tscn"},
	]
	for entry: Dictionary in cases:
		var menu: MainMenu = await _spawn_menu()
		if menu == null:
			return
		var navs: Array[String] = []
		menu.navigation_requested.connect(func(path: String) -> void: navs.append(path))
		var button: Button = menu.find_child(String(entry["name"]), true, false) as Button
		assert_not_null(button, "%s must exist" % String(entry["name"]))
		if button == null:
			continue
		assert_true(button.is_visible_in_tree(), "%s must be visible" % String(entry["name"]))
		await _real_click(button.get_global_rect().get_center())
		assert_eq(navs.size(), 1, "%s real click emits exactly one navigation" % String(entry["name"]))
		if navs.size() == 1:
			assert_eq(navs[0], String(entry["path"]), "%s navigates to its scene" % String(entry["name"]))
		cleanup_root_nodes()
		await get_scene_tree().process_frame


func test_removed_duel_controls_are_gone_and_enter_activates_initial_focus() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	for removed_name: String in [
		"DuelVsAiButton", "HostButton", "JoinButton", "AddressInput", "PortInput",
		"DuelGlyphHost", "FieldsRow", "MultiButtons", "MultiEnterHint",
		"MultiplayerCard", "MultiGlyphHost", "OnlineRoomsButton", "MultiKicker",
		"MultiHeading", "MultiHelper", "StatusSlot",
	]:
		assert_null(
			menu.find_child(removed_name, true, false),
			"%s must not exist in the menu scene" % removed_name
		)
	var visible_buttons: Array[String] = []
	for node: Node in menu.find_children("*", "Button", true, false):
		if (node as Button).is_visible_in_tree():
			var label: String = (node as Button).text
			visible_buttons.append(label)
			assert_false(label.contains("Online Rooms"), "No player-facing Online Rooms button remains: %s" % label)
	assert_eq(visible_buttons.size(), 5, "Menu exposes exactly Skirmish, Multiplayer, Help, Settings and Quit buttons: %s" % str(visible_buttons))
	assert_true(visible_buttons.has("Multiplayer"), "Multiplayer option button is visible on the main menu")
	var navs: Array[String] = []
	menu.navigation_requested.connect(func(path: String) -> void: navs.append(path))
	var skirmish_button: Button = menu.get_node(^"%SkirmishButton") as Button
	assert_not_null(skirmish_button, "SkirmishButton exists")
	if skirmish_button == null:
		return
	assert_eq(
		menu.get_viewport().gui_get_focus_owner(), skirmish_button,
		"SkirmishButton holds initial keyboard focus"
	)
	await _push_key(KEY_ENTER)
	assert_eq(navs.size(), 1, "Enter on initial focus navigates exactly once")
	if navs.size() == 1:
		assert_eq(navs[0], "res://scenes/menus/nation_select.tscn", "Enter on Skirmish opens nation select")


func test_settings_overlay_real_clicks_block_menu_toggle_persist_and_esc() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var navs: Array[String] = []
	menu.navigation_requested.connect(func(path: String) -> void: navs.append(path))
	var settings_button: Button = menu.find_child("SettingsButton", true, false) as Button
	assert_not_null(settings_button, "SettingsButton must exist")
	if settings_button == null:
		return
	await _real_click(settings_button.get_global_rect().get_center())
	var overlay: SettingsOverlay = menu.get_settings_overlay()
	assert_not_null(overlay, "settings overlay exists")
	if overlay == null:
		return
	assert_true(overlay.is_open(), "real click on Settings opens the overlay")
	# Overlay blocks clicks aimed at the menu underneath.
	var skirmish_button: Button = menu.find_child("SkirmishButton", true, false) as Button
	if skirmish_button != null:
		await _real_click(skirmish_button.get_global_rect().get_center())
	assert_true(navs.is_empty(), "open settings overlay blocks underlying menu clicks")
	# Real click on a toggle flips the setting, updates label, persists to disk.
	var toggle_row: Control = overlay.get_setting_control(&"show_controls_in_match") as Control
	assert_not_null(toggle_row, "show_controls_in_match row exists")
	var controls_button: BaseButton = null
	if toggle_row != null:
		controls_button = toggle_row.find_child("Toggle_show_controls_in_match", true, false) as BaseButton
	assert_not_null(controls_button, "show_controls_in_match toggle exists")
	if controls_button != null:
		var before_value: bool = bool(GameSettings.get_value(&"show_controls_in_match"))
		await _real_click(controls_button.get_global_rect().get_center())
		assert_eq(bool(GameSettings.get_value(&"show_controls_in_match")), not before_value, "toggle real click flips value")
		var config := ConfigFile.new()
		assert_eq(config.load(TEMP_PATH), OK, "toggle change persists the settings file")
		assert_eq(bool(config.get_value("settings", "show_controls_in_match", before_value)), not before_value, "persisted file holds new value")
		await _real_click(controls_button.get_global_rect().get_center())
		assert_eq(bool(GameSettings.get_value(&"show_controls_in_match")), before_value, "second click restores value")
	# Esc closes the overlay; menu buttons accept real clicks again.
	await _push_key(KEY_ESCAPE)
	assert_false(overlay.is_open(), "Esc closes the settings overlay")
	if skirmish_button != null:
		await _real_click(skirmish_button.get_global_rect().get_center())
	assert_eq(navs.size(), 1, "menu button works again after the overlay closes")
