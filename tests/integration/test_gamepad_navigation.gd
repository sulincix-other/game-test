extends "res://tests/framework/test_case.gd"
## Controller/gamepad navigation across menus, overlays, lobby and result UI.
## Joypad buttons are pushed through the real Viewport so InputMap -> GUI focus
## -> ui_accept/ui_cancel wiring is exercised headlessly.

const MISSING_PATH: String = "user://__missing_gamepad_nav.cfg"
const TEMP_SETTINGS_PATH: String = "user://test_gamepad_nav_settings.cfg"
const SCENE_MENU: String = "res://scenes/menus/main_menu.tscn"
const SCENE_NATION: String = "res://scenes/menus/nation_select.tscn"
const SCENE_MAP: String = "res://scenes/menus/map_select.tscn"
const SCENE_SETUP: String = "res://scenes/menus/game_setup.tscn"
const SCENE_PAUSE: String = "res://scenes/ui/pause_menu.tscn"
const SCENE_HELP: String = "res://scenes/ui/help_overlay.tscn"
const SCENE_SETTINGS: String = "res://scenes/ui/settings_overlay.tscn"


func before_each() -> void:
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)
	KeyBindingService.reset_action(&"toggle_help")
	ControllerHintBar.reset_device_memory()
	MatchSetupState.reset()
	NetworkLaunchConfig.reset()


func after_each() -> void:
	ControllerHintBar.reset_device_memory()
	MatchSetupState.reset()
	NetworkLaunchConfig.reset()
	GameSettings.set_save_path_override("")
	GameSettings.load_settings(MISSING_PATH)
	KeyBindingService.reset_action(&"toggle_help")
	_delete_temp()


func _delete_temp() -> void:
	if FileAccess.file_exists(TEMP_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SETTINGS_PATH))


func _frames(count: int = 1) -> void:
	for _index: int in range(maxi(count, 1)):
		await get_scene_tree().process_frame


func _push_joy(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _frames(1)


func _push_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.device = 0
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _frames(1)


func _scene(path: String) -> Node:
	var packed: PackedScene = load(path) as PackedScene
	assert_not_null(packed, "%s loads" % path)
	if packed == null:
		return null
	var node: Node = packed.instantiate()
	add_root_node(node)
	await _frames(2)
	return node


func _focus(owner_node: Node) -> Control:
	return owner_node.get_viewport().gui_get_focus_owner()


func _hint_bar(root: Node) -> ControllerHintBar:
	return root.get_node_or_null(ControllerHintBar.NODE_NAME) as ControllerHintBar


func test_input_map_has_gamepad_accept_cancel_and_navigation() -> void:
	for pair: Array in [
		[JOY_BUTTON_A, &"ui_accept"], [JOY_BUTTON_B, &"ui_cancel"],
		[JOY_BUTTON_START, &"ui_cancel"], [JOY_BUTTON_DPAD_UP, &"ui_up"],
		[JOY_BUTTON_DPAD_DOWN, &"ui_down"], [JOY_BUTTON_DPAD_LEFT, &"ui_left"],
		[JOY_BUTTON_DPAD_RIGHT, &"ui_right"],
	]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = pair[0] as JoyButton
		event.pressed = true
		assert_true(InputMap.event_is_action(event, pair[1] as StringName), "%s maps to %s" % [str(pair[0]), String(pair[1])])
	# Keyboard defaults are preserved alongside the joypad events.
	for pair: Array in [[KEY_ENTER, &"ui_accept"], [KEY_SPACE, &"ui_accept"], [KEY_ESCAPE, &"ui_cancel"]]:
		var key_event := InputEventKey.new()
		key_event.keycode = pair[0] as Key
		key_event.physical_keycode = pair[0] as Key
		key_event.pressed = true
		assert_true(InputMap.event_is_action(key_event, pair[1] as StringName), "keyboard %s still maps to %s" % [OS.get_keycode_string(pair[0] as Key), String(pair[1])])
	# Left stick motion covers vertical/horizontal navigation too.
	var axis_event := InputEventJoypadMotion.new()
	axis_event.device = 0
	axis_event.axis = JOY_AXIS_LEFT_X
	axis_event.axis_value = 1.0
	assert_true(InputMap.event_is_action(axis_event, &"ui_right"), "left stick right maps to ui_right")


func test_controller_hint_bar_shows_for_joypad_and_hides_for_keyboard() -> void:
	var root := Control.new()
	root.name = "HintHost"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_root_node(root)
	var bar: ControllerHintBar = ControllerHintBar.attach(root, ControllerHintBar.standard_hints())
	assert_not_null(bar, "hint bar attaches")
	if bar == null:
		return
	await _frames(1)
	assert_false(bar.is_hint_visible(), "hidden before any input")
	assert_true(bar.get_hint_text().contains("[A] Select") and bar.get_hint_text().contains("[B] Back"), "text lists A/B glyphs")
	await _push_joy(JOY_BUTTON_DPAD_DOWN)
	assert_true(bar.is_hint_visible(), "visible after joypad input")
	assert_true(bar.is_visible_in_tree(), "bar node visible in tree")
	await _push_key(KEY_TAB)
	assert_false(bar.is_hint_visible(), "hidden again after keyboard input")
	bar.force_visible(true)
	assert_true(bar.is_hint_visible(), "force_visible shows bar")
	bar.force_visible(false)
	assert_false(bar.is_hint_visible(), "force_visible(false) hides bar")


func test_main_menu_joypad_focus_accept_and_modal_overlays() -> void:
	var menu: MainMenu = await _scene(SCENE_MENU) as MainMenu
	if menu == null:
		return
	menu.navigation_enabled = false
	var emitted: Array[String] = []
	menu.navigation_requested.connect(func(path: String) -> void: emitted.append(path))
	await _frames(1)
	var skirmish: Button = menu.get_node("%SkirmishButton") as Button
	var multiplayer: Button = menu.get_node("%MultiplayerButton") as Button
	assert_eq(_focus(menu), skirmish, "Skirmish has initial focus")
	await _push_joy(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_focus(menu), multiplayer, "D-pad down moves focus to Multiplayer")
	await _push_joy(JOY_BUTTON_DPAD_UP)
	assert_eq(_focus(menu), skirmish, "D-pad up returns to Skirmish")
	var bar: ControllerHintBar = _hint_bar(menu)
	assert_true(bar != null and bar.is_hint_visible(), "menu hint bar visible after joypad input")
	await _push_joy(JOY_BUTTON_A)
	assert_eq(emitted, ["res://scenes/menus/nation_select.tscn"] as Array[String], "A accepts the focused Skirmish button")
	emitted.clear()
	# Settings modal: B closes it and restores focus to the Settings button.
	menu.open_settings(&"game")
	await _frames(1)
	assert_true(menu.is_settings_open(), "settings open")
	assert_eq(skirmish.focus_mode, Control.FOCUS_NONE, "menu buttons blocked under modal")
	await _push_joy(JOY_BUTTON_B)
	await _frames(1)
	assert_false(menu.is_settings_open(), "joypad B closes Settings")
	assert_eq(_focus(menu), menu.get_settings_button(), "focus returns to Settings button")
	assert_eq(skirmish.focus_mode, Control.FOCUS_ALL, "menu buttons focusable again")
	# Help modal: D-pad right cycles sections, B closes and restores focus.
	menu.open_help(&"")
	await _frames(1)
	var help: HelpOverlay = menu.get_help_overlay()
	assert_eq(help.get_active_section(), &"start")
	await _push_joy(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(help.get_active_section(), &"controls", "D-pad right cycles Help sections")
	await _push_joy(JOY_BUTTON_DPAD_LEFT)
	assert_eq(help.get_active_section(), &"start", "D-pad left cycles back")
	await _push_joy(JOY_BUTTON_B)
	await _frames(1)
	assert_false(menu.is_help_open(), "joypad B closes Help")
	assert_eq(_focus(menu), menu.get_help_button(), "focus returns to Help button")
	assert_true(emitted.is_empty(), "blocked menu actions never fired")


func test_settings_overlay_joypad_tabs_toggles_sliders_and_text_rebuild() -> void:
	var overlay: SettingsOverlay = await _scene(SCENE_SETTINGS) as SettingsOverlay
	if overlay == null:
		return
	overlay.handle_cancel_input = true
	overlay.open(&"game")
	await _frames(2)
	var game_tab: Button = overlay.get_tab_button(&"game")
	var controls_tab: Button = overlay.get_tab_button(&"controls")
	assert_eq(_focus(overlay), game_tab, "Game tab owns initial focus")
	assert_true(_hint_bar(overlay.get_overlay_root()) != null, "settings hint bar attached")
	await _push_joy(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_focus(overlay), controls_tab, "D-pad right moves between tab buttons")
	await _push_joy(JOY_BUTTON_A)
	await _frames(1)
	assert_eq(overlay.get_active_tab(), &"controls", "A activates Controls tab")
	await _push_joy(JOY_BUTTON_DPAD_LEFT)
	assert_eq(_focus(overlay), game_tab, "D-pad left back to Game tab")
	await _push_joy(JOY_BUTTON_A)
	await _frames(1)
	assert_eq(overlay.get_active_tab(), &"game", "A activates Game tab")
	# Toggle button responds to joypad A.
	var toggle: Button = overlay.find_child("Toggle_reduced_motion", true, false) as Button
	assert_not_null(toggle, "reduced motion toggle exists")
	if toggle != null:
		assert_eq(toggle.focus_mode, Control.FOCUS_ALL, "toggle is focusable")
		toggle.grab_focus()
		await _frames(1)
		assert_eq(_focus(overlay), toggle)
		await _push_joy(JOY_BUTTON_A)
		await _frames(1)
		assert_true(bool(GameSettings.get_value(&"reduced_motion")), "A toggles reduced motion")
		await _push_joy(JOY_BUTTON_A)
		await _frames(1)
		assert_false(bool(GameSettings.get_value(&"reduced_motion")), "A toggles it back off")
	# Choice row: changing text size rebuilds rows and restores focus to the row.
	var choice: OptionButton = overlay.get_choice_control(&"text_size")
	assert_not_null(choice, "text size choice exists")
	if choice != null:
		assert_eq(choice.focus_mode, Control.FOCUS_ALL, "choice row focusable")
		choice.grab_focus()
		await _frames(1)
		assert_eq(_focus(overlay), choice, "choice row focused")
		await _push_joy(JOY_BUTTON_DPAD_RIGHT)
		await _frames(2)
		assert_eq(int(GameSettings.get_value(&"text_size")), GameSettings.TEXT_SIZE_LARGE, "D-pad right changes text size choice")
		var rebuilt: OptionButton = overlay.get_choice_control(&"text_size")
		assert_true(rebuilt != null and rebuilt != choice, "rows rebuilt for large text")
		assert_eq(_focus(overlay), rebuilt, "focus stays on the rebuilt text-size choice")
		if rebuilt != null:
			assert_eq(rebuilt.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(13), "rebuilt choice font scaled")
		await _push_joy(JOY_BUTTON_DPAD_LEFT)
		await _frames(2)
		assert_eq(int(GameSettings.get_value(&"text_size")), GameSettings.TEXT_SIZE_NORMAL, "D-pad left restores normal text size")
		assert_eq(_focus(overlay), overlay.get_choice_control(&"text_size"), "focus follows the choice after rebuild")
	# Slider focus shows a larger bright grabber and D-pad Left/Right adjusts it.
	var slider: HSlider = overlay.find_child("Slider_ui_scale", true, false) as HSlider
	assert_not_null(slider, "UI scale slider exists")
	if slider != null:
		assert_eq(slider.focus_mode, Control.FOCUS_ALL, "slider focusable")
		var normal_icon: Texture2D = slider.get_theme_icon("grabber")
		slider.grab_focus()
		await _frames(1)
		assert_eq(_focus(overlay), slider)
		var focus_icon: Texture2D = slider.get_theme_icon("grabber")
		assert_true(focus_icon != normal_icon and focus_icon.get_width() > normal_icon.get_width(), "slider focus changes grabber size")
		var before: float = float(GameSettings.get_value(&"ui_scale"))
		await _push_joy(JOY_BUTTON_DPAD_RIGHT)
		assert_true(float(GameSettings.get_value(&"ui_scale")) > before, "D-pad right raises the slider value")
		await _push_joy(JOY_BUTTON_DPAD_LEFT)
		assert_almost_eq(float(GameSettings.get_value(&"ui_scale")), before, 0.001, "D-pad left restores the slider value")
		GameSettings.apply_to_engine()
	# B closes the overlay from any tab.
	await _push_joy(JOY_BUTTON_B)
	await _frames(1)
	assert_false(overlay.is_open(), "joypad B closes Settings overlay")


func test_nation_map_and_setup_menus_are_gamepad_navigable() -> void:
	# --- Nation select ---
	var nation: NationSelect = await _scene(SCENE_NATION) as NationSelect
	if nation != null:
		nation.navigation_enabled = false
		await _frames(1)
		var back_reqs: Array[int] = [0]
		nation.back_requested.connect(func() -> void: back_reqs[0] += 1)
		var enemy_btn: Button = nation.get_enemy_button(&"nation.ironvale")
		assert_not_null(enemy_btn, "enemy nation button exists")
		if enemy_btn != null:
			assert_eq(enemy_btn.focus_mode, Control.FOCUS_ALL, "enemy nation button is focusable (no mouse-only dead end)")
			enemy_btn.grab_focus()
			await _frames(1)
			assert_eq(_focus(nation), enemy_btn, "enemy button takes focus")
			await _push_joy(JOY_BUTTON_A)
			await _frames(1)
			assert_eq(nation.get_enemy_choice(), &"nation.ironvale", "A selects the focused enemy nation")
		var start_btn: Button = nation.get_start_button()
		start_btn.grab_focus()
		await _frames(1)
		await _push_joy(JOY_BUTTON_DPAD_LEFT)
		assert_true(_focus(nation) != start_btn, "D-pad left leaves Start toward another control")
		await _push_joy(JOY_BUTTON_B)
		await _frames(1)
		assert_eq(back_reqs[0], 1, "B triggers back from nation select")
		var size_btn: Button = nation.get_map_size_button(MapSizePreset.all_ids()[0])
		if size_btn != null:
			assert_eq(size_btn.focus_mode, Control.FOCUS_ALL, "start-settings map size chips are focusable")
		await cleanup_root_nodes()
		await _frames(1)
	# --- Map select ---
	var map_select: MapSelect = await _scene(SCENE_MAP) as MapSelect
	if map_select != null:
		map_select.navigation_enabled = false
		await _frames(1)
		var map_backs: Array[int] = [0]
		map_select.back_requested.connect(func() -> void: map_backs[0] += 1)
		var ids: Array[StringName] = map_select.get_card_ids()
		assert_greater(float(ids.size()), 1.0, "multiple map cards exist")
		if ids.size() > 1:
			var first: Button = map_select.get_card(ids[0])
			first.grab_focus()
			await _frames(1)
			assert_eq(_focus(map_select), first)
			await _push_joy(JOY_BUTTON_DPAD_RIGHT)
			var after_right: Control = _focus(map_select)
			assert_true(after_right != null and after_right != first, "D-pad right moves to the next map card")
			var pressed_cards: Array[int] = [0]
			if after_right is Button:
				(after_right as Button).pressed.connect(func() -> void: pressed_cards[0] += 1)
			await _push_joy(JOY_BUTTON_A)
			await _frames(1)
			assert_eq(pressed_cards[0], 1, "A selects the focused map card")
		await _push_joy(JOY_BUTTON_B)
		await _frames(1)
		assert_eq(map_backs[0], 1, "B triggers back from map select")
		await cleanup_root_nodes()
		await _frames(1)
	# --- Game setup ---
	var setup: GameSetup = await _scene(SCENE_SETUP) as GameSetup
	if setup != null:
		setup.navigation_enabled = false
		await _frames(1)
		var setup_backs: Array[int] = [0]
		setup.back_requested.connect(func() -> void: setup_backs[0] += 1)
		var setup_back: Button = setup.get_back_button()
		assert_eq(_focus(setup), setup_back, "back button has initial focus")
		await _push_joy(JOY_BUTTON_DPAD_UP)
		var moved: Control = _focus(setup)
		assert_true(moved != null and moved != setup_back, "D-pad up moves focus into setup controls")
		var age_btn: Button = setup.get_starting_age_button(&"age.feudal")
		assert_not_null(age_btn, "starting age button exists")
		if age_btn != null:
			assert_eq(age_btn.focus_mode, Control.FOCUS_ALL, "age chip focusable")
			var age_hits: Array[int] = [0]
			age_btn.pressed.connect(func() -> void: age_hits[0] += 1)
			age_btn.grab_focus()
			await _frames(1)
			await _push_joy(JOY_BUTTON_A)
			await _frames(1)
			assert_eq(age_hits[0], 1, "A activates starting age chip")
		await _push_joy(JOY_BUTTON_B)
		await _frames(1)
		assert_eq(setup_backs[0], 1, "B triggers back from game setup")
		var setup_bar_hint: ControllerHintBar = _hint_bar(setup)
		assert_true(setup_bar_hint != null and setup_bar_hint.is_hint_visible(), "setup hint bar visible on joypad")


func test_pause_help_inspect_and_result_panels_work_with_joypad() -> void:
	# --- Pause menu ---
	var pause: PauseMenu = await _scene(SCENE_PAUSE) as PauseMenu
	if pause != null:
		await _push_joy(JOY_BUTTON_DPAD_UP)
		pause.set_surrender_available(true)
		pause.open()
		await _frames(1)
		assert_eq(_focus(pause), pause.get_resume_button(), "Resume focused on open")
		assert_true(_hint_bar(pause.get_overlay_root()).is_hint_visible(), "pause hint bar visible")
		var settings_tabs: Array[StringName] = []
		pause.settings_requested.connect(func(tab: StringName) -> void: settings_tabs.append(tab))
		await _push_joy(JOY_BUTTON_DPAD_DOWN)
		assert_eq(_focus(pause), pause.get_settings_button(), "D-pad down moves to Settings")
		await _push_joy(JOY_BUTTON_A)
		await _frames(1)
		assert_eq(settings_tabs, [SettingsOverlay.TAB_GAME] as Array[StringName], "A opens Settings from pause")
		assert_true(pause.open_surrender_confirm(), "surrender confirm opens")
		await _frames(1)
		assert_eq(_focus(pause), pause.get_surrender_cancel_button(), "Cancel focused in confirm modal")
		await _push_joy(JOY_BUTTON_DPAD_RIGHT)
		assert_eq(_focus(pause), pause.get_surrender_confirm_button(), "D-pad right moves to Confirm Surrender")
		var surrenders: Array[int] = [0]
		pause.surrender_requested.connect(func() -> void: surrenders[0] += 1)
		await _push_joy(JOY_BUTTON_A)
		await _frames(1)
		assert_eq(surrenders[0], 1, "A confirms surrender")
		await cleanup_root_nodes()
		await _frames(1)
	# --- Help overlay standalone ---
	var help: HelpOverlay = await _scene(SCENE_HELP) as HelpOverlay
	if help != null:
		help.open(&"start")
		await _frames(1)
		assert_true(_hint_bar(help.get_overlay_root()).is_hint_visible(), "help hint bar visible")
		await _push_joy(JOY_BUTTON_DPAD_RIGHT)
		assert_eq(help.get_active_section(), &"controls", "D-pad right switches help section")
		await _push_joy(JOY_BUTTON_B)
		await _frames(1)
		assert_false(help.is_open(), "B closes help codex")
		await cleanup_root_nodes()
		await _frames(1)
	# --- Inspect overlay ---
	var inspect := InspectOverlay.new()
	add_root_node(inspect)
	await _frames(1)
	inspect.open({
		"kicker": "TEST", "title": "Inspect Entry", "subtitle": "Subtitle", "summary": "Summary line.",
		"sections": [{"id": "s", "title": "Section", "note": "Note", "rows": [{"label": "Row", "value": "Value", "detail": "", "cost": {}}]}],
		"footer": "Footer",
	})
	await _frames(2)
	assert_eq(_focus(inspect), inspect.get_close_button(), "close X focused on inspect open")
	await _push_joy(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_focus(inspect), inspect.get_scroll(), "D-pad down moves focus from close to scroll")
	await _push_joy(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_focus(inspect), inspect.get_done_button(), "D-pad down moves from scroll to Close button")
	await _push_joy(JOY_BUTTON_B)
	await _frames(1)
	assert_false(inspect.is_open(), "B closes inspect overlay")
	inspect.open({"kicker": "T", "title": "Second", "sections": [], "footer": ""})
	await _frames(2)
	await _push_joy(JOY_BUTTON_DPAD_DOWN)
	await _push_joy(JOY_BUTTON_DPAD_DOWN)
	await _push_joy(JOY_BUTTON_A)
	await _frames(1)
	assert_false(inspect.is_open(), "A on Close button closes inspect")
	await cleanup_root_nodes()
	await _frames(1)
	# --- Result panel ---
	var result := MatchResultPanel.new()
	add_root_node(result)
	await _frames(1)
	result.apply_view({
		"reason_text": "Enemy Town Center destroyed.", "winner_text": "Winner: Blue",
		"meta_text": "Test Valley", "rematch_label": "Rematch", "menu_label": "Return to Menu",
		"stats": [{"key": "kills", "label": "Units defeated", "value": "12"}],
	})
	await _frames(2)
	assert_eq(_focus(result), result.get_rematch_button(), "Rematch gets focus when result shows")
	await _push_joy(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_focus(result), result.get_return_button(), "D-pad right moves to Return to Menu")
	assert_true(result.get_controller_hint_label() != null and result.get_controller_hint_label().visible, "controller hint row shown on joypad")
	var returns: Array[int] = [0]
	result.return_to_menu_requested.connect(func() -> void: returns[0] += 1)
	await _push_joy(JOY_BUTTON_A)
	await _frames(1)
	assert_eq(returns[0], 1, "A activates Return to Menu")


func test_lobby_is_gamepad_navigable_and_escape_uses_ui_cancel() -> void:
	var lobby := SkirmishLobby.new()
	lobby.name = "DedicatedServer"
	lobby.set_auto_connect(false)
	lobby.navigation_enabled = false
	add_root_node(lobby)
	await _frames(2)
	assert_true(_hint_bar(lobby) != null, "lobby attaches controller hint bar")
	var backs: Array[int] = [0]
	lobby.back_to_browser_requested.connect(func() -> void: backs[0] += 1)
	await _push_joy(JOY_BUTTON_DPAD_DOWN)
	await _frames(1)
	var focus_owner: Control = _focus(lobby)
	assert_true(focus_owner != null, "joypad navigation focuses a lobby control")
	if focus_owner != null:
		assert_true(focus_owner.focus_mode != Control.FOCUS_NONE, "focused lobby control accepts focus")
	await _push_joy(JOY_BUTTON_B)
	await _frames(2)
	assert_eq(backs[0], 1, "joypad B leaves the lobby via ui_cancel")
