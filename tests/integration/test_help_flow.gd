extends "res://tests/framework/test_case.gd"
## Integration tests for the Help Codex entry points: main menu Help button,
## pause menu Help button (standalone and inside a real SkirmishMatch) and the
## HUD toggle_help (F1) shortcut.

const MAIN_MENU_PATH: String = "res://scenes/menus/main_menu.tscn"
const PAUSE_PATH: String = "res://scenes/ui/pause_menu.tscn"
const MATCH_PATH: String = "res://scenes/match/skirmish_match.tscn"
const HUD_PATH: String = "res://scenes/ui/skirmish_hud.tscn"
const TEMP_ONBOARDING_PATH: String = "user://test_help_flow_onboarding.cfg"
const TEMP_SETTINGS_PATH: String = "user://test_help_flow_settings.cfg"
const MISSING_SETTINGS_PATH: String = "user://__missing_help_flow.cfg"


func before_each() -> void:
	_delete_temp_files()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)
	OnboardingHints.set_save_path_override(TEMP_ONBOARDING_PATH)
	OnboardingHints.clear_seen()
	OnboardingHints.set_force_visible(false)
	KeyBindingService.reset_action(&"toggle_help")
	if get_scene_tree().paused:
		get_scene_tree().paused = false
	var window: Window = get_scene_tree().root
	if window.size != Vector2i(1600, 900):
		window.size = Vector2i(1600, 900)


func after_each() -> void:
	if get_scene_tree().paused:
		get_scene_tree().paused = false
	KeyBindingService.reset_action(&"toggle_help")
	OnboardingHints.set_force_visible(false)
	OnboardingHints.set_save_path_override("")
	OnboardingHints.clear_seen()
	GameSettings.set_save_path_override("")
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	_delete_temp_files()


func _delete_temp_files() -> void:
	for path: String in [TEMP_ONBOARDING_PATH, TEMP_SETTINGS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _wait_frames(count: int) -> void:
	for _index: int in range(maxi(count, 1)):
		await get_scene_tree().process_frame


func _push_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)


func _push_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)


func _real_click(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	get_scene_tree().root.push_input(motion)
	await _wait_frames(1)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = position
		event.global_position = position
		if pressed:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)
	await _wait_frames(1)


func _esc_event() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"cancel_action"
	event.pressed = true
	return event


func _spawn_menu() -> MainMenu:
	var packed: PackedScene = load(MAIN_MENU_PATH) as PackedScene
	assert_not_null(packed, "main_menu.tscn loads")
	if packed == null:
		return null
	var menu: MainMenu = packed.instantiate() as MainMenu
	menu.navigation_enabled = false
	add_root_node(menu)
	await wait_physics_frames(3)
	return menu


func _spawn_pause_menu() -> PauseMenu:
	var packed: PackedScene = load(PAUSE_PATH) as PackedScene
	assert_not_null(packed, "pause_menu.tscn loads")
	if packed == null:
		return null
	var menu: PauseMenu = packed.instantiate() as PauseMenu
	add_root_node(menu)
	await wait_physics_frames(2)
	return menu


func _spawn_hud() -> SkirmishHud:
	var packed: PackedScene = load(HUD_PATH) as PackedScene
	assert_not_null(packed, "skirmish_hud.tscn loads")
	if packed == null:
		return null
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	await wait_physics_frames(2)
	return hud


func _spawn_match() -> SkirmishMatch:
	var packed: PackedScene = load(MATCH_PATH) as PackedScene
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
	await wait_physics_frames(4)
	return match_scene


# ---------------------------------------------------------------------------
# Main menu
# ---------------------------------------------------------------------------

func test_main_menu_help_button_opens_and_closes_overlay() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var nav_paths: Array[String] = []
	menu.navigation_requested.connect(func(path: String) -> void: nav_paths.append(path))
	var help_button: Button = menu.get_help_button()
	var overlay: HelpOverlay = menu.get_help_overlay()
	assert_not_null(help_button, "main menu exposes a Help button")
	assert_not_null(overlay, "main menu hosts a HelpOverlay")
	if help_button == null or overlay == null:
		return
	assert_eq(help_button.text, "Help")
	assert_eq(help_button, menu.get_node(^"PageMargin/Page/TopBar/HelpButton") as Button, "Help button lives in the TopBar")
	assert_false(menu.is_help_open(), "help closed by default")
	assert_false(overlay.is_open(), "overlay closed by default")
	var closed_count: Array[int] = [0]
	overlay.closed.connect(func() -> void: closed_count[0] += 1)

	# Real click on the Help button opens the codex over the menu.
	await _real_click(help_button.get_global_rect().get_center())
	await _wait_frames(1)
	assert_true(menu.is_help_open(), "Help button opens the codex")
	assert_true(overlay.is_open(), "overlay reports open")
	assert_eq(overlay.get_active_section(), &"start", "opens on Start Here")
	assert_true((overlay.get_overlay_root() as Control).is_visible_in_tree(), "overlay root visible")
	assert_eq((overlay.get_overlay_root() as Control).mouse_filter, Control.MOUSE_FILTER_STOP, "overlay consumes clicks")
	for button: Button in [menu.get_node(^"%SkirmishButton") as Button, menu.get_node(^"%OnlineRoomsButton") as Button, help_button]:
		if button != null:
			assert_eq(button.focus_mode, Control.FOCUS_NONE, "%s loses focus under the codex" % button.name)

	# Underlying menu buttons are inert while the codex is open.
	var skirmish_button: Button = menu.get_node(^"%SkirmishButton") as Button
	if skirmish_button != null:
		skirmish_button.pressed.emit()
		await _real_click(skirmish_button.get_global_rect().get_center())
	assert_true(nav_paths.is_empty(), "menu actions stay blocked while help is open")
	assert_true(menu.is_help_open(), "blocked menu clicks leave help open")

	# Keyboard navigation works inside the menu-hosted overlay.
	await _push_key(KEY_RIGHT)
	assert_eq(overlay.get_active_section(), &"controls", "Right arrow switches section in the menu overlay")
	assert_true(overlay.get_visible_card_titles().has("CAMERA"), "controls cards render")
	overlay.get_section_button(&"heroes").pressed.emit()
	await _wait_frames(1)
	assert_eq(overlay.get_active_section(), &"heroes", "nav button selects Heroes & Abilities")

	# Esc closes the codex, re-enables menu buttons and restores focus to Help.
	await _push_key(KEY_ESCAPE)
	await _wait_frames(1)
	assert_false(menu.is_help_open(), "Esc closes the menu codex")
	assert_false(overlay.is_open(), "overlay reports closed")
	assert_eq(closed_count[0], 1, "closed emitted once")
	assert_eq(skirmish_button.focus_mode, Control.FOCUS_ALL, "menu buttons accept focus again")
	assert_eq(menu.get_viewport().gui_get_focus_owner(), help_button, "focus returns to the Help button")
	await _real_click(skirmish_button.get_global_rect().get_center())
	assert_eq(nav_paths.size(), 1, "menu navigation works again after closing help")

	# Reopen and close through the overlay's own buttons.
	help_button.pressed.emit()
	await _wait_frames(1)
	assert_true(menu.is_help_open(), "Help button reopens the codex")
	overlay.get_done_button().pressed.emit()
	assert_false(menu.is_help_open(), "Close button closes the menu codex")
	help_button.pressed.emit()
	await _wait_frames(1)
	overlay.get_close_button().pressed.emit()
	assert_false(menu.is_help_open(), "X closes the menu codex")

	# Settings and Help are mutually exclusive overlays.
	help_button.pressed.emit()
	await _wait_frames(1)
	menu.open_settings(&"controls")
	await _wait_frames(1)
	assert_false(menu.is_help_open(), "opening Settings closes the codex")
	assert_true(menu.is_settings_open(), "Settings opens on top")
	assert_eq(menu.get_settings_overlay().get_active_tab(), &"controls", "Settings keeps its requested tab")
	menu.open_help(&"economy")
	await _wait_frames(1)
	assert_false(menu.is_settings_open(), "opening Help closes Settings")
	assert_true(menu.is_help_open(), "Help opens")
	assert_eq(overlay.get_active_section(), &"economy", "open_help honours the requested section")
	menu.close_help()
	await _wait_frames(1)
	assert_false(menu.is_help_open(), "close_help closes the codex")
	assert_eq(menu.get_viewport().gui_get_focus_owner(), help_button, "close_help restores focus to Help")

	# Help button stays inside the viewport and clear of the Settings button.
	var help_rect: Rect2 = help_button.get_global_rect()
	var settings_rect: Rect2 = (menu.get_settings_button() as Button).get_global_rect()
	assert_true(Rect2(0, 0, 1600, 900).encloses(help_rect), "Help button fits 1600x900")
	assert_false(help_rect.intersects(settings_rect), "Help button never overlaps Settings")


# ---------------------------------------------------------------------------
# Pause menu
# ---------------------------------------------------------------------------

func test_pause_menu_help_button_opens_overlay_standalone_and_in_live_match() -> void:
	# Standalone pause menu (no match required).
	var pause_menu: PauseMenu = await _spawn_pause_menu()
	if pause_menu == null:
		return
	pause_menu.open()
	await _wait_frames(1)
	var help_signals: Array[int] = [0]
	pause_menu.help_requested.connect(func() -> void: help_signals[0] += 1)
	var help_button: Button = pause_menu.get_help_button()
	assert_not_null(help_button, "pause menu exposes a Help button")
	if help_button == null:
		return
	assert_eq(help_button.text, "Help")
	assert_false(pause_menu.is_help_open(), "help closed before pressing Help")
	help_button.pressed.emit()
	await _wait_frames(1)
	assert_eq(help_signals[0], 1, "help_requested emitted")
	assert_true(pause_menu.is_help_open(), "Help button opens the embedded codex")
	assert_true(pause_menu.is_open(), "pause menu stays open under the codex")
	var overlay: HelpOverlay = pause_menu.get_help_overlay()
	assert_not_null(overlay, "pause menu hosts a HelpOverlay")
	if overlay != null:
		assert_true(overlay.is_open(), "embedded overlay is open")
		assert_eq(overlay.get_active_section(), &"start", "codex opens on Start Here")
		for button: Button in [
			pause_menu.get_resume_button(), pause_menu.get_settings_button(),
			pause_menu.get_controls_button(), help_button,
			pause_menu.get_restart_button(), pause_menu.get_main_menu_button(),
		]:
			if button != null:
				assert_eq(button.focus_mode, Control.FOCUS_NONE, "%s loses focus while help is open" % button.name)
		var closed_count: Array[int] = [0]
		overlay.closed.connect(func() -> void: closed_count[0] += 1)
		await _push_key(KEY_ESCAPE)
		await _wait_frames(1)
		assert_false(pause_menu.is_help_open(), "Esc closes the embedded codex first")
		assert_eq(closed_count[0], 1, "embedded overlay emitted closed once")
		assert_true(pause_menu.is_open(), "pause menu remains open after closing help")
		assert_eq(pause_menu.get_viewport().gui_get_focus_owner(), help_button, "focus returns to the pause Help button")
		assert_eq(pause_menu.get_resume_button().focus_mode, Control.FOCUS_ALL, "pause buttons accept focus again")
	pause_menu.close()
	await _wait_frames(1)
	assert_false(pause_menu.is_open(), "pause menu closes normally")

	# Live match: pause menu Help opens above the paused skirmish.
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var match_pause: PauseMenu = match_scene.get_pause_menu()
	var hud: SkirmishHud = match_scene.get_hud()
	assert_not_null(match_pause, "match owns a PauseMenu")
	assert_not_null(hud, "match owns the HUD")
	if match_pause == null or hud == null:
		return
	match_scene.open_pause_menu()
	await _wait_frames(1)
	assert_true(match_scene.is_pause_menu_open(), "pause menu opens")
	assert_true(match_scene.is_menu_paused(), "match pauses")
	match_pause.get_help_button().pressed.emit()
	await _wait_frames(1)
	var match_overlay: HelpOverlay = match_pause.get_help_overlay()
	assert_true(match_pause.is_help_open(), "Help opens the codex in a live match")
	assert_true(match_overlay != null and match_overlay.is_open(), "codex overlay is open in the match")
	assert_true(match_scene.is_pause_menu_open(), "pause menu stays underneath the codex")
	assert_true(match_scene.is_menu_paused(), "match stays paused while the codex is open")
	assert_eq(match_pause.get_resume_button().focus_mode, Control.FOCUS_NONE, "pause buttons stay unfocused under the codex")

	# F1 while the pause menu is open never opens a HUD-hosted codex (HUD input
	# is blocked); instead the overlay's toggle_help handling closes itself.
	await _push_key(KEY_F1)
	await _wait_frames(1)
	assert_false(hud.is_help_open(), "HUD help does not open while HUD input is blocked by the pause menu")
	assert_false(match_pause.is_help_open(), "toggle_help (F1) closes the pause-hosted codex")
	assert_true(match_scene.is_pause_menu_open(), "pause menu stays open after F1 closes the codex")
	assert_true(match_scene.is_menu_paused(), "match stays paused after F1 closes the codex")

	# Reopen via the Help button; Esc closes the codex only, leaving pause open.
	match_pause.get_help_button().pressed.emit()
	await _wait_frames(1)
	assert_true(match_pause.is_help_open(), "Help reopens with the Help button")
	await _push_key(KEY_ESCAPE)
	await _wait_frames(1)
	assert_false(match_pause.is_help_open(), "Esc closes the codex first")
	assert_false(match_overlay != null and match_overlay.is_open(), "overlay closed")
	assert_true(match_scene.is_pause_menu_open(), "pause menu remains open after codex closes")
	assert_true(match_scene.is_menu_paused(), "match remains paused under the pause menu")
	assert_eq(match_pause.get_resume_button().focus_mode, Control.FOCUS_ALL, "pause buttons regain focus")

	# Esc with only the pause menu open resumes the match.
	await _push_key(KEY_ESCAPE)
	await _wait_frames(1)
	assert_false(match_scene.is_pause_menu_open(), "Esc resumes from the pause menu after the codex is closed")
	assert_false(match_scene.is_menu_paused(), "match resumes")
	assert_false(match_pause.is_help_open(), "no codex remains open after resume")
	assert_false(FileAccess.file_exists(TEMP_SETTINGS_PATH), "help flow writes no settings file")


# ---------------------------------------------------------------------------
# HUD shortcut (toggle_help / F1)
# ---------------------------------------------------------------------------

func test_hud_toggle_help_f1_opens_codex_and_pauses_until_closed() -> void:
	assert_true(InputMap.has_action(&"toggle_help"), "toggle_help action exists in project settings")
	assert_true(HelpContentBuilder.get_action_keys(&"toggle_help").has("F1"), "toggle_help defaults to F1")
	var hud: SkirmishHud = await _spawn_hud()
	if hud == null:
		return
	var toggles: Array[bool] = []
	hud.help_toggled.connect(func(open: bool) -> void: toggles.append(open))
	assert_not_null(hud.get_help_overlay(), "HUD lazily creates its HelpOverlay")
	assert_false(hud.is_help_open(), "HUD help starts closed")
	assert_false(get_scene_tree().paused, "tree starts unpaused")

	# Physical F1 key through the existing HUD input path.
	await _push_key(KEY_F1)
	await _wait_frames(1)
	var overlay: HelpOverlay = hud.get_help_overlay()
	assert_not_null(overlay, "HUD help overlay exists after F1")
	if overlay == null:
		return
	assert_true(hud.is_help_open(), "F1 opens the Help Codex from the HUD")
	assert_true(overlay.is_open(), "overlay reports open")
	assert_eq(overlay.get_active_section(), &"start", "HUD codex opens on Start Here")
	assert_true(get_scene_tree().paused, "opening help in a match pauses the battle tree")
	assert_true(hud.is_hud_visible(), "HUD stays visible under the codex")
	assert_eq(toggles, [true] as Array[bool], "help_toggled(true) emitted")

	# Overlay handles Esc while the tree is paused (process_mode ALWAYS).
	await _push_key(KEY_ESCAPE)
	await _wait_frames(1)
	assert_false(hud.is_help_open(), "Esc closes the HUD codex while paused")
	assert_false(overlay.is_open(), "overlay reports closed")
	assert_false(get_scene_tree().paused, "closing help restores the unpaused tree")
	assert_eq(toggles, [true, false] as Array[bool], "help_toggled(false) emitted")

	# toggle_help action toggles both ways.
	await _push_action(&"toggle_help")
	await _wait_frames(1)
	assert_true(hud.is_help_open(), "toggle_help action opens the codex")
	assert_true(get_scene_tree().paused, "tree paused again")
	await _push_action(&"toggle_help")
	await _wait_frames(1)
	assert_false(hud.is_help_open(), "toggle_help action closes the active codex")
	assert_false(get_scene_tree().paused, "tree unpaused again")

	# Public API opens a requested section; F1 closes it.
	hud.open_help(&"heroes")
	await _wait_frames(1)
	assert_true(hud.is_help_open(), "open_help API opens the codex")
	assert_eq(overlay.get_active_section(), &"heroes", "open_help honours the section")
	assert_true(get_scene_tree().paused, "API open pauses the tree")
	await _push_key(KEY_F1)
	await _wait_frames(1)
	assert_false(hud.is_help_open(), "F1 closes the codex opened through the API")
	assert_false(get_scene_tree().paused, "tree unpaused after F1 close")

	# Chat typing keeps F1 from stealing input.
	var chat_input: LineEdit = hud.get_node(^"%ChatInput") as LineEdit
	if chat_input != null:
		chat_input.grab_focus()
		await _wait_frames(1)
		await _push_key(KEY_F1)
		chat_input.release_focus()
		await _wait_frames(1)
		assert_false(hud.is_help_open(), "F1 does not open help while typing in chat")
		assert_false(get_scene_tree().paused, "chat F1 leaves the tree unpaused")
	hud.close_help()

	# End-to-end inside a real SkirmishMatch: F1 pauses, closes, Esc still pauses.
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var match_hud: SkirmishHud = match_scene.get_hud()
	if match_hud == null:
		return
	await _push_key(KEY_F1)
	await _wait_frames(2)
	assert_true(match_hud.is_help_open(), "F1 opens the HUD codex in a live match")
	assert_true(get_scene_tree().paused, "live match tree pauses under the codex")
	assert_false(match_scene.is_pause_menu_open(), "the pause menu is not opened by F1")
	await _push_key(KEY_F1)
	await _wait_frames(2)
	assert_false(match_hud.is_help_open(), "F1 closes the codex in a live match")
	assert_false(get_scene_tree().paused, "live match tree resumes after closing help")
	assert_false(match_scene.is_pause_menu_open(), "closing help does not open the pause menu")
	await _push_key(KEY_ESCAPE)
	await _wait_frames(2)
	assert_true(match_scene.is_pause_menu_open(), "Esc opens the pause menu after help is closed")
	await _push_key(KEY_ESCAPE)
	await _wait_frames(2)
	assert_false(match_scene.is_pause_menu_open(), "Esc closes the pause menu again")
	assert_false(get_scene_tree().paused, "match is never left paused after the help flow")


func _rebind_key_event(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.pressed = true
	return event


func _find_row(rows: Array[Dictionary], label: String) -> Dictionary:
	for row: Dictionary in rows:
		if String(row.get("label", "")) == label:
			return row
	return {}


func test_rebound_help_key_drives_hud_shortcut_hints_and_pause_footer() -> void:
	assert_true(InputMap.has_action(&"toggle_help"), "toggle_help action exists")
	assert_true(KeyBindingService.has_action(&"toggle_help"), "KeyBindingService manages toggle_help")
	# Rebind through the service to a free key (F9).
	var rebind: Dictionary = KeyBindingService.rebind(&"toggle_help", _rebind_key_event(KEY_F9))
	assert_true(bool(rebind.get("ok", false)), "toggle_help rebinds to F9: %s" % str(rebind))
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F9"] as Array[String])

	# First-match hint 4 names the rebound key and drops the old one.
	var hints: Array[String] = OnboardingHints.get_hints()
	assert_true(hints[3].contains("F9"), "hint 4 names the rebound Help key")
	assert_false(hints[3].contains("F1"), "hint 4 no longer names F1")
	assert_true(hints[3].contains("L"), "hint 4 still names the combat log key")

	# HUD shortcut path: F1 no longer opens Help, F9 does (and pauses the tree).
	var hud: SkirmishHud = await _spawn_hud()
	if hud == null:
		return
	await _push_key(KEY_F1)
	await _wait_frames(1)
	assert_false(hud.is_help_open(), "F1 no longer opens the HUD codex after rebinding")
	await _push_key(KEY_F9)
	await _wait_frames(1)
	assert_true(hud.is_help_open(), "rebound F9 opens the HUD codex")
	assert_true(get_scene_tree().paused, "rebound Help key pauses the battle tree")
	var hud_overlay: HelpOverlay = hud.get_help_overlay()
	if hud_overlay != null:
		assert_true(hud_overlay.is_open(), "HUD overlay open on F9")
		var hud_footer: Label = hud_overlay.get_node(^"%FooterHintLabel") as Label
		assert_true(hud_footer.text.contains("F9"), "HUD codex footer names F9")
		assert_false(hud_footer.text.contains("F1"), "HUD codex footer drops F1")
		hud_overlay.select_section(&"controls")
		await _wait_frames(1)
		var control_rows: Array[Dictionary] = []
		for card: Dictionary in hud_overlay.get_section(&"controls").get("cards", []) as Array:
			for raw_row: Variant in (card as Dictionary).get("rows", []) as Array:
				control_rows.append(raw_row as Dictionary)
		var help_row: Dictionary = _find_row(control_rows, "Help Codex")
		assert_eq(help_row.get("keys", []) as Array, ["F9"] as Array, "Controls row lists F9 for Help Codex")
		hud_overlay.select_section(&"victory")
		await _wait_frames(1)
		var flow_rows: Array[Dictionary] = []
		for card: Dictionary in hud_overlay.get_section(&"victory").get("cards", []) as Array:
			for raw_row: Variant in (card as Dictionary).get("rows", []) as Array:
				flow_rows.append(raw_row as Dictionary)
		var flow_row: Dictionary = _find_row(flow_rows, "Help during a match")
		assert_true(String(flow_row.get("detail", "")).contains("F9"), "victory flow copy names F9")
	await _push_key(KEY_F9)
	await _wait_frames(1)
	assert_false(hud.is_help_open(), "rebound F9 closes the HUD codex")
	assert_false(get_scene_tree().paused, "tree unpaused after F9 closes help")

	# Pause menu footer and embedded codex follow the rebound key.
	var pause_menu: PauseMenu = await _spawn_pause_menu()
	if pause_menu == null:
		return
	pause_menu.open()
	await _wait_frames(1)
	assert_eq(
		pause_menu.get_footer_hint_text(), "Esc — resume · F9 — Help · H / F10 — toggle HUD",
		"pause footer names the rebound Help key"
	)
	pause_menu.get_help_button().pressed.emit()
	await _wait_frames(1)
	assert_true(pause_menu.is_help_open(), "pause Help button still opens the codex")
	var pause_overlay: HelpOverlay = pause_menu.get_help_overlay()
	if pause_overlay != null:
		var pause_footer: Label = pause_overlay.get_node(^"%FooterHintLabel") as Label
		assert_true(pause_footer.text.contains("F9"), "pause-hosted codex footer names F9")
		pause_overlay.select_section(&"controls")
		await _wait_frames(1)
		var pause_rows: Array[Dictionary] = []
		for card: Dictionary in pause_overlay.get_section(&"controls").get("cards", []) as Array:
			for raw_row: Variant in (card as Dictionary).get("rows", []) as Array:
				pause_rows.append(raw_row as Dictionary)
		var pause_help_row: Dictionary = _find_row(pause_rows, "Help Codex")
		assert_eq(pause_help_row.get("keys", []) as Array, ["F9"] as Array, "pause-hosted codex Controls row lists F9")
	pause_menu.close_help()
	pause_menu.close()

	# Reset restores F1 everywhere.
	assert_true(KeyBindingService.reset_action(&"toggle_help"), "reset toggle_help succeeds")
	assert_eq(OnboardingHints.get_hints()[3].contains("F1"), true, "hint 4 returns to F1 after reset")
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F1"] as Array[String], "default F1 restored")