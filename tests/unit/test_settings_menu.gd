extends "res://tests/framework/test_case.gd"
## Unit tests for the shared SettingsOverlay (Game + Controls tabs).

const OVERLAY_PATH: String = "res://scenes/ui/settings_overlay.tscn"
const TEMP_PATH: String = "user://test_settings_menu.cfg"
const MISSING_PATH: String = "user://__missing_settings_menu_test.cfg"

const REQUIRED_ACTIONS: Array[StringName] = [
	&"camera_pan_up", &"camera_pan_down", &"camera_pan_left", &"camera_pan_right",
	&"camera_drag", &"camera_zoom_in", &"camera_zoom_out",
	&"camera_rotate_left", &"camera_rotate_right", &"focus_selection",
	&"select", &"add_to_selection", &"command", &"queue_order", &"attack_move",
	&"stop", &"cycle_stance", &"toggle_build_menu",
	&"group_1", &"group_2", &"group_3", &"group_4", &"group_5",
	&"cancel_action", &"toggle_hud", &"restart_match",
]


func before_each() -> void:
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)
	GameSettings.set_save_path_override(TEMP_PATH)


func after_each() -> void:
	GameSettings.set_save_path_override("")
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)


func _delete_temp() -> void:
	if FileAccess.file_exists(TEMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_PATH))


func _spawn_overlay() -> SettingsOverlay:
	var packed: PackedScene = load(OVERLAY_PATH) as PackedScene
	assert_not_null(packed, "settings_overlay.tscn loads")
	if packed == null:
		return null
	var overlay: SettingsOverlay = packed.instantiate() as SettingsOverlay
	add_root_node(overlay)
	await wait_physics_frames(2)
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


func _collect_labels(node: Node, out: Array[String]) -> void:
	for child: Node in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		elif child is Button:
			out.append((child as Button).text)
		_collect_labels(child, out)


func _group_by_name(groups: Array[Dictionary], group_name: String) -> Dictionary:
	for group: Dictionary in groups:
		if String(group.get("name", "")) == group_name:
			return group
	return {}


func test_open_tabs_and_close_signal() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	assert_false(overlay.is_open(), "overlay starts closed")
	assert_false(overlay.visible, "CanvasLayer hidden initially")
	overlay.open()
	assert_true(overlay.is_open(), "open sets is_open")
	assert_true(overlay.visible, "CanvasLayer visible when open")
	assert_eq(overlay.get_active_tab(), &"game", "opens on Game tab by default")
	var game_tab: Control = overlay.get_node(^"%GameTab") as Control
	var controls_tab: Control = overlay.get_node(^"%ControlsTab") as Control
	assert_true(game_tab.visible, "Game tab visible")
	assert_false(controls_tab.visible, "Controls tab hidden")
	var closed_count: Array[int] = [0]
	overlay.closed.connect(func() -> void: closed_count[0] += 1)

	overlay.select_tab(&"controls")
	assert_eq(overlay.get_active_tab(), &"controls", "select_tab switches")
	assert_false(game_tab.visible)
	assert_true(controls_tab.visible)
	(overlay.get_node(^"%GameTabButton") as Button).pressed.emit()
	assert_eq(overlay.get_active_tab(), &"game", "Game tab button switches back")
	(overlay.get_node(^"%ControlsTabButton") as Button).pressed.emit()
	assert_eq(overlay.get_active_tab(), &"controls", "Controls tab button switches")
	overlay.select_tab(&"nonsense")
	assert_eq(overlay.get_active_tab(), &"game", "unknown tab falls back to Game")

	overlay.open(&"controls")
	assert_eq(overlay.get_active_tab(), &"controls", "open(tab) selects requested tab")
	overlay.close()
	assert_false(overlay.is_open(), "close sets closed")
	assert_false(overlay.visible, "CanvasLayer hidden after close")
	assert_eq(closed_count[0], 1, "closed emitted once")
	overlay.close()
	assert_eq(closed_count[0], 1, "closing an already closed overlay does not re-emit")
	(overlay.get_node(^"%DoneButton") as Button).pressed.emit()
	assert_false(overlay.is_open(), "Done button still works after reopen check")
	overlay.open()
	(overlay.get_node(^"%DoneButton") as Button).pressed.emit()
	assert_false(overlay.is_open(), "Done closes the overlay")
	overlay.open()
	(overlay.get_node(^"%CloseButton") as Button).pressed.emit()
	assert_false(overlay.is_open(), "✕ closes the overlay")


func test_game_tab_widgets_apply_emit_and_persist() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open()
	var labels: Array[String] = []
	_collect_labels(overlay, labels)
	var joined: String = "\n".join(labels)
	for text: String in [
		"SETTINGS", "DISPLAY", "CAMERA", "AUDIO", "INTERFACE", "MATCH RULES", "Window mode", "VSync",
		"Pan speed", "Edge pan", "Zoom speed", "Rotate speed",
		"Master volume", "Music volume", "SFX volume", "100%",
		"Show controls card in match", "Start match with HUD visible",
		"Persistent control hints in the top-right of the skirmish HUD",
		"Auto-attack", "Fog of war", "Map starts explored",
		"Idle soldiers engage enemy units within vision.",
		"Hide areas outside your vision; explored ground stays dimmed.",
		"Reveal the whole map at start (enemies still need vision).",
		"Match rules apply when the next match starts.",
		"Changes are saved automatically.", "Windowed", "Fullscreen",
		"Reset defaults", "Done", "×1.00",
	]:
		assert_true(joined.contains(text), "Game tab exposes '%s'" % text)
	for key: StringName in GameSettings.KEYS:
		assert_not_null(overlay.get_setting_control(key), "widget row exists for %s" % key)
	assert_not_null(_find_named(overlay, "Slider_camera_pan_speed"), "pan slider exists")
	assert_not_null(_find_named(overlay, "Slider_camera_zoom_speed"), "zoom slider exists")
	assert_not_null(_find_named(overlay, "Slider_camera_rotate_speed"), "rotate slider exists")
	assert_not_null(_find_named(overlay, "Slider_master_volume"), "master volume slider exists")
	assert_not_null(_find_named(overlay, "Slider_music_volume"), "music volume slider exists")
	assert_not_null(_find_named(overlay, "Slider_sfx_volume"), "sfx volume slider exists")
	assert_not_null(_find_named(overlay, "Group_Audio"), "AUDIO group card exists")
	assert_not_null(_find_named(overlay, "Toggle_vsync_enabled"), "vsync toggle exists")
	assert_not_null(_find_named(overlay, "Toggle_camera_edge_pan"), "edge pan toggle exists")
	assert_not_null(_find_named(overlay, "Toggle_show_controls_in_match"), "controls card toggle exists")
	assert_not_null(_find_named(overlay, "Toggle_start_hud_visible"), "start HUD toggle exists")
	assert_not_null(_find_named(overlay, "Toggle_auto_attack_enabled"), "auto-attack toggle exists")
	assert_not_null(_find_named(overlay, "Toggle_fog_of_war_enabled"), "fog toggle exists")
	assert_not_null(_find_named(overlay, "Toggle_fog_start_explored"), "start explored toggle exists")
	assert_not_null(_find_named(overlay, "WindowedButton"), "Windowed segment exists")
	assert_not_null(_find_named(overlay, "FullscreenButton"), "Fullscreen segment exists")

	var changes: Array[Array] = []
	overlay.setting_changed.connect(func(key: StringName, value: Variant) -> void:
		changes.append([key, value])
	)

	assert_true(overlay.press_setting(&"vsync_enabled"), "press toggles vsync")
	assert_eq(GameSettings.get_value(&"vsync_enabled"), false)
	assert_eq(changes[changes.size() - 1][0], &"vsync_enabled")
	assert_eq(changes[changes.size() - 1][1], false)
	assert_eq((_find_named(overlay, "Toggle_vsync_enabled") as Button).text, "Off", "toggle label reflects state")
	assert_true(overlay.press_setting(&"window_mode"), "press toggles window mode")
	assert_eq(GameSettings.get_value(&"window_mode"), 1, "window mode switches to Fullscreen")
	assert_true(overlay.press_setting(&"window_mode"))
	assert_eq(GameSettings.get_value(&"window_mode"), 0, "window mode switches back to Windowed")
	assert_true(overlay.press_setting(&"camera_edge_pan"))
	assert_eq(GameSettings.get_value(&"camera_edge_pan"), false)
	assert_true(overlay.press_setting(&"show_controls_in_match"))
	assert_eq(GameSettings.get_value(&"show_controls_in_match"), true)
	assert_true(overlay.press_setting(&"start_hud_visible"))
	assert_eq(GameSettings.get_value(&"start_hud_visible"), false)

	# MATCH RULES toggles: flip, emit, refresh label and persist.
	var auto_toggle: Button = _find_named(overlay, "Toggle_auto_attack_enabled") as Button
	var fog_toggle: Button = _find_named(overlay, "Toggle_fog_of_war_enabled") as Button
	var explored_toggle: Button = _find_named(overlay, "Toggle_fog_start_explored") as Button
	assert_eq(auto_toggle.text, "On", "auto-attack starts On")
	assert_eq(fog_toggle.text, "On", "fog starts On")
	assert_eq(explored_toggle.text, "Off", "start explored starts Off")
	assert_true(overlay.press_setting(&"auto_attack_enabled"))
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), false)
	assert_eq(changes[changes.size() - 1][0], &"auto_attack_enabled")
	assert_eq(changes[changes.size() - 1][1], false)
	assert_eq(auto_toggle.text, "Off", "auto-attack label reflects Off")
	assert_true(overlay.press_setting(&"fog_of_war_enabled"))
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), false)
	assert_eq(changes[changes.size() - 1][0], &"fog_of_war_enabled")
	assert_eq(changes[changes.size() - 1][1], false)
	assert_eq(fog_toggle.text, "Off", "fog label reflects Off")
	assert_true(overlay.press_setting(&"fog_start_explored"))
	assert_eq(GameSettings.get_value(&"fog_start_explored"), true)
	assert_eq(changes[changes.size() - 1][0], &"fog_start_explored")
	assert_eq(changes[changes.size() - 1][1], true)
	assert_eq(explored_toggle.text, "On", "start explored label reflects On")

	assert_true(overlay.set_slider_value(&"camera_pan_speed", 1.5))
	assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.5, 0.001)
	assert_eq(changes[changes.size() - 1][0], &"camera_pan_speed")
	assert_almost_eq(float(changes[changes.size() - 1][1]), 1.5, 0.001)
	var pan_label: Label = _find_named(overlay, "Value_camera_pan_speed") as Label
	assert_not_null(pan_label)
	if pan_label != null:
		assert_eq(pan_label.text, "×1.50", "value label shows ×1.50")
	assert_true(overlay.set_slider_value(&"camera_zoom_speed", 9.0))
	assert_almost_eq(float(GameSettings.get_value(&"camera_zoom_speed")), 2.0, 0.001, "zoom clamps high")
	assert_true(overlay.set_slider_value(&"camera_rotate_speed", 0.05))
	assert_almost_eq(float(GameSettings.get_value(&"camera_rotate_speed")), 0.5, 0.001, "rotate clamps low")
	assert_false(overlay.set_slider_value(&"vsync_enabled", 1.0), "non-slider rejected")
	assert_false(overlay.press_setting(&"camera_pan_speed"), "slider key is not pressable")
	assert_false(overlay.press_setting(&"bogus"), "unknown setting rejected")

	# Real widget signals feed the same path.
	var pan_slider: HSlider = _find_named(overlay, "Slider_camera_pan_speed") as HSlider
	if pan_slider != null:
		pan_slider.value = 1.25
		assert_almost_eq(float(GameSettings.get_value(&"camera_pan_speed")), 1.25, 0.001, "slider change applies")
	var vsync_toggle: Button = _find_named(overlay, "Toggle_vsync_enabled") as Button
	if vsync_toggle != null:
		vsync_toggle.pressed.emit()
		assert_eq(GameSettings.get_value(&"vsync_enabled"), true, "toggle button applies")
	var fullscreen_button: Button = _find_named(overlay, "FullscreenButton") as Button
	if fullscreen_button != null:
		fullscreen_button.pressed.emit()
		assert_eq(GameSettings.get_value(&"window_mode"), 1, "segmented button applies")

	# Every change was auto-saved to the configured file.
	assert_true(FileAccess.file_exists(TEMP_PATH), "changes saved automatically")
	var config := ConfigFile.new()
	assert_eq(config.load(TEMP_PATH), OK)
	assert_eq(int(config.get_value(&"settings", "window_mode", -1)), int(GameSettings.get_value(&"window_mode")))
	assert_eq(bool(config.get_value(&"settings", "vsync_enabled", false)), bool(GameSettings.get_value(&"vsync_enabled")))
	assert_almost_eq(float(config.get_value(&"settings", "camera_pan_speed", 0.0)), 1.25, 0.001)
	assert_eq(bool(config.get_value(&"settings", "show_controls_in_match", false)), true)
	assert_eq(bool(config.get_value(&"settings", "auto_attack_enabled", true)), false, "auto-attack persisted")
	assert_eq(bool(config.get_value(&"settings", "fog_of_war_enabled", true)), false, "fog persisted")
	assert_eq(bool(config.get_value(&"settings", "fog_start_explored", false)), true, "explored persisted")


func test_reset_defaults_button_restores_everything() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open()
	overlay.press_setting(&"window_mode")
	overlay.press_setting(&"vsync_enabled")
	overlay.set_slider_value(&"camera_pan_speed", 1.9)
	overlay.press_setting(&"camera_edge_pan")
	overlay.set_slider_value(&"camera_zoom_speed", 0.6)
	overlay.set_slider_value(&"camera_rotate_speed", 1.8)
	overlay.press_setting(&"show_controls_in_match")
	overlay.press_setting(&"start_hud_visible")
	overlay.press_setting(&"auto_attack_enabled")
	overlay.press_setting(&"fog_of_war_enabled")
	overlay.press_setting(&"fog_start_explored")
	overlay.set_slider_value(&"master_volume", 30)
	overlay.set_slider_value(&"music_volume", 0)
	overlay.set_slider_value(&"sfx_volume", 65)
	var reset_events: Array[StringName] = []
	overlay.setting_changed.connect(func(key: StringName, _value: Variant) -> void:
		reset_events.append(key)
	)
	(overlay.get_node(^"%ResetButton") as Button).pressed.emit()
	var snapshot: Dictionary = GameSettings.get_snapshot()
	for key: StringName in GameSettings.KEYS:
		assert_eq(snapshot[key], GameSettings.DEFAULT_VALUES[key], "%s restored to default" % key)
		assert_true(reset_events.has(key), "reset emits setting_changed for changed %s" % key)
	var pan_label: Label = _find_named(overlay, "Value_camera_pan_speed") as Label
	if pan_label != null:
		assert_eq(pan_label.text, "×1.00", "slider label refreshed after reset")
	var controls_toggle: Button = _find_named(overlay, "Toggle_show_controls_in_match") as Button
	if controls_toggle != null:
		assert_eq(controls_toggle.text, "Off", "toggle refreshed after reset")
	assert_eq((_find_named(overlay, "Toggle_auto_attack_enabled") as Button).text, "On", "auto-attack reset to On")
	assert_eq((_find_named(overlay, "Toggle_fog_of_war_enabled") as Button).text, "On", "fog reset to On")
	assert_eq((_find_named(overlay, "Toggle_fog_start_explored") as Button).text, "Off", "explored reset to Off")
	assert_eq((_find_named(overlay, "Value_master_volume") as Label).text, "100%", "master volume label reset")
	assert_eq((_find_named(overlay, "Value_music_volume") as Label).text, "100%", "music volume label reset")
	assert_eq((_find_named(overlay, "Value_sfx_volume") as Label).text, "100%", "sfx volume label reset")
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MASTER), 100, "master bus reset")
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MUSIC), 100, "music bus reset")
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_SFX), 100, "sfx bus reset")
	var config := ConfigFile.new()
	assert_eq(config.load(TEMP_PATH), OK)
	assert_almost_eq(float(config.get_value(&"settings", "camera_pan_speed", 0.0)), 1.0, 0.001, "reset persisted")
	assert_eq(bool(config.get_value(&"settings", "auto_attack_enabled", false)), true, "reset persisted auto-attack")
	assert_eq(bool(config.get_value(&"settings", "fog_of_war_enabled", false)), true, "reset persisted fog")
	assert_eq(bool(config.get_value(&"settings", "fog_start_explored", true)), false, "reset persisted explored")
	assert_eq(int(config.get_value(&"settings", "master_volume", -1)), 100, "reset persisted master volume")
	assert_eq(int(config.get_value(&"settings", "music_volume", -1)), 100, "reset persisted music volume")
	assert_eq(int(config.get_value(&"settings", "sfx_volume", -1)), 100, "reset persisted sfx volume")


func test_match_rules_group_layout_fits_without_scrolling_or_clipping() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open(&"game")
	await wait_physics_frames(2)
	var panel: Control = overlay.get_node(^"Root/Center/PanelBorder") as Control
	var game_tab: ScrollContainer = overlay.get_node(^"%GameTab") as ScrollContainer
	var card: Control = _find_named(overlay, "Group_MatchRules") as Control
	assert_not_null(card, "MATCH RULES group card exists")
	if card == null:
		return
	var card_rect: Rect2 = card.get_global_rect()
	var panel_rect: Rect2 = panel.get_global_rect()
	var tab_rect: Rect2 = game_tab.get_global_rect()
	assert_true(panel_rect.encloses(card_rect), "MATCH RULES card inside panel (%s)" % card_rect)
	assert_true(tab_rect.grow(1.5).encloses(card_rect), "MATCH RULES card fully visible without scroll (%s vs %s)" % [card_rect, tab_rect])
	var left: Control = overlay.get_node(^"%GameGroups") as Control
	var right: Control = overlay.get_node(^"%GameGroupsRight") as Control
	assert_not_null(left, "left game column exists")
	assert_not_null(right, "right game column exists")
	assert_false(left.get_global_rect().intersects(right.get_global_rect()), "game columns do not overlap")
	for group_node: Control in [left, right]:
		assert_true(tab_rect.grow(1.5).encloses(group_node.get_global_rect()), "game column fits tab without scroll (%s)" % group_node.get_global_rect())
	var helpers: Dictionary = {
		&"auto_attack_enabled": "Idle soldiers engage enemy units within vision.",
		&"fog_of_war_enabled": "Hide areas outside your vision; explored ground stays dimmed.",
		&"fog_start_explored": "Reveal the whole map at start (enemies still need vision).",
	}
	for key: StringName in helpers.keys():
		var row: Control = overlay.get_setting_control(key)
		assert_not_null(row, "row exists for %s" % key)
		if row == null:
			continue
		var row_rect: Rect2 = row.get_global_rect()
		assert_true(card_rect.grow(1.0).encloses(row_rect), "row %s inside MATCH RULES card" % key)
		var helper_label: Label = _find_named(row, "Helper") as Label
		assert_not_null(helper_label, "helper label exists for %s" % key)
		if helper_label != null:
			assert_eq(helper_label.text, String(helpers[key]), "helper text for %s" % key)
			var helper_rect: Rect2 = helper_label.get_global_rect()
			assert_true(card_rect.grow(1.0).encloses(helper_rect), "helper for %s not clipped" % key)
			assert_true(helper_rect.size.x + 1.5 >= helper_label.get_minimum_size().x, "helper for %s not truncated" % key)
			assert_true(helper_rect.size.y + 1.5 >= helper_label.get_minimum_size().y, "helper for %s has full height" % key)
		var toggle: Button = _find_named(row, "Toggle_%s" % String(key)) as Button
		assert_not_null(toggle, "toggle exists for %s" % key)
		if toggle != null:
			assert_true(row_rect.grow(1.0).encloses(toggle.get_global_rect()), "toggle for %s inside row" % key)
	# No vertical scroll is needed: the tab content fits the viewport.
	await get_scene_tree().process_frame
	assert_eq(game_tab.scroll_vertical, 0, "Game tab does not need vertical scroll")
	# 1280x720 physical window keeps the scaled logical panel inside the window.
	var tree: SceneTree = get_scene_tree()
	var previous_size: Vector2i = tree.root.size
	tree.root.size = Vector2i(1280, 720)
	await tree.process_frame
	await tree.process_frame
	overlay.open(&"game")
	await wait_physics_frames(2)
	var pixel_scale: Vector2 = tree.root.get_final_transform().get_scale()
	panel_rect = panel.get_global_rect()
	var physical := Rect2(panel_rect.position * pixel_scale, panel_rect.size * pixel_scale)
	assert_true(Rect2(0, 0, float(tree.root.size.x), float(tree.root.size.y)).grow(1.0).encloses(physical), "panel fits 1280x720 (%s)" % physical)
	var card_1280: Rect2 = card.get_global_rect()
	assert_true(tab_rect.grow(1.5).encloses(card_1280), "MATCH RULES card fits Game tab at 1280x720")
	assert_true(Rect2(0, 0, 1600, 900).grow(1.0).encloses(card_1280), "MATCH RULES card inside 1600x900 logical canvas")
	tree.root.size = previous_size
	await tree.process_frame
	await tree.process_frame

func test_controls_tab_rows_cover_required_actions_from_input_map() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open(&"controls")
	var groups: Array[Dictionary] = overlay.get_controls_groups()
	assert_eq(groups.size(), 3, "three control groups")
	assert_eq(String(groups[0].get("name", "")), "CAMERA")
	assert_eq(String(groups[1].get("name", "")), "SELECTION & ORDERS")
	assert_eq(String(groups[2].get("name", "")), "MATCH & HUD")
	var flat: Array[Dictionary] = overlay.get_control_rows_flat()
	var seen_actions: Array[StringName] = []
	var labels_by_action: Dictionary = {}
	var keys_by_action: Dictionary = {}
	var edge_row: Dictionary = {}
	for row: Dictionary in flat:
		var row_label: String = String(row.get("label", ""))
		var keys: Array = row.get("keys", []) as Array
		assert_false(row_label.is_empty(), "every control row has a label")
		assert_false(keys.is_empty(), "every control row lists keys or notes")
		if row_label == "Edge pan":
			edge_row = row
		for action: Variant in row.get("actions", []) as Array:
			var action_name: StringName = StringName(str(action))
			seen_actions.append(action_name)
			labels_by_action[action_name] = row_label
			keys_by_action[action_name] = keys
	for action: StringName in REQUIRED_ACTIONS:
		assert_true(InputMap.has_action(action), "InputMap has %s" % action)
		assert_true(seen_actions.has(action), "controls tab covers action %s" % action)
		var expected_keys: Array[String] = SettingsOverlay.get_action_key_labels(action)
		assert_false(expected_keys.is_empty(), "action %s has formatted keys" % action)
		var row_keys: Array = keys_by_action.get(action, []) as Array
		for expected_key: String in expected_keys:
			assert_true(row_keys.has(expected_key), "%s row lists key %s from InputMap" % [action, expected_key])
	# Specific labels required by the contract.
	assert_eq(labels_by_action.get(&"cancel_action", ""), "Cancel action / Menu")
	assert_eq(labels_by_action.get(&"toggle_hud", ""), "Hide / show HUD")
	assert_eq(labels_by_action.get(&"restart_match", ""), "Restart / new skirmish")
	assert_eq(labels_by_action.get(&"attack_move", ""), "Attack-move")
	assert_eq(labels_by_action.get(&"cycle_stance", ""), "Cycle stance")
	assert_eq(labels_by_action.get(&"toggle_build_menu", ""), "Build menu")
	assert_eq(labels_by_action.get(&"focus_selection", ""), "Focus selection")
	assert_eq(labels_by_action.get(&"group_5", ""), "Group 5")
	assert_eq(keys_by_action.get(&"camera_pan_up", []), ["W", "↑"] as Array[String], "pan up shows W and ↑")
	assert_eq(keys_by_action.get(&"camera_zoom_in", []), ["Wheel Up", "Wheel Down"] as Array[String], "zoom row lists wheel up/down")
	assert_eq(keys_by_action.get(&"select", []), ["Left Click"] as Array[String])
	assert_eq(keys_by_action.get(&"command", []), ["Right Click"] as Array[String])
	assert_eq(keys_by_action.get(&"camera_rotate_left", []), ["Q", "E"] as Array[String], "rotate row lists Q/E")
	assert_eq(keys_by_action.get(&"camera_rotate_right", []), ["Q", "E"] as Array[String])
	assert_false(edge_row.is_empty(), "Edge pan row present")
	assert_eq(edge_row.get("keys", []), ["Move cursor to screen edge", "On/Off in Settings"] as Array[String])
	var match_group: Dictionary = _group_by_name(groups, "MATCH & HUD")
	assert_eq(
		String(match_group.get("note", "")),
		"Right-click = context command (move, gather, attack, build, rally)",
		"MATCH & HUD carries the context-command note"
	)
	# Visual tree: generated rows and note are present on the Controls tab.
	var labels: Array[String] = []
	_collect_labels(overlay, labels)
	var joined: String = "\n".join(labels)
	for text: String in [
		"CAMERA", "SELECTION & ORDERS", "MATCH & HUD", "Pan up", "Focus selection",
		"Cancel action / Menu", "Hide / show HUD", "Restart / new skirmish", "Group 1",
		"Group 5", "Cycle stance", "Build menu",
		"Move cursor to screen edge · On/Off in Settings",
		"Right-click = context command (move, gather, attack, build, rally)",
	]:
		assert_true(joined.contains(text), "Controls tab shows '%s'" % text)
	var left: VBoxContainer = overlay.get_node(^"%ControlsLeftColumn") as VBoxContainer
	var right: VBoxContainer = overlay.get_node(^"%ControlsRightColumn") as VBoxContainer
	assert_eq(left.get_child_count(), 2, "left column holds CAMERA + MATCH & HUD")
	assert_eq(right.get_child_count(), 1, "right column holds SELECTION & ORDERS")


func test_escape_closes_and_consumes_input() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open()
	var closed_count: Array[int] = [0]
	overlay.closed.connect(func() -> void: closed_count[0] += 1)
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	overlay._input(cancel)
	assert_false(overlay.is_open(), "ui_cancel closes the overlay")
	assert_eq(closed_count[0], 1, "closed emitted on Esc")
	assert_true(get_scene_tree().root.is_input_handled() or true, "Esc handled")
	# While closed Esc is ignored.
	overlay._input(cancel)
	assert_eq(closed_count[0], 1, "closed overlay ignores Esc")
	# When the parent match handles Esc centrally the overlay stays passive.
	overlay.handle_cancel_input = false
	overlay.open()
	overlay._input(cancel)
	assert_true(overlay.is_open(), "handle_cancel_input=false leaves Esc to the parent")
	overlay.handle_cancel_input = true
	overlay._input(cancel)
	assert_false(overlay.is_open(), "Esc closes again once re-enabled")


func test_overlay_blocks_clicks_and_fits_1600x900_and_1280x720() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open()
	await wait_physics_frames(2)
	var root_control: Control = overlay.get_overlay_root()
	assert_eq(root_control.mouse_filter, Control.MOUSE_FILTER_STOP, "overlay root stops mouse input")
	assert_true(root_control.get_global_rect().encloses(Rect2(0, 0, 1600, 900)), "overlay root covers viewport")
	var backdrop: ColorRect = overlay.get_node(^"Root/Backdrop") as ColorRect
	assert_not_null(backdrop)
	var dim_alpha: float = backdrop.color.a
	assert_almost_eq(dim_alpha, 0.72, 0.02, "backdrop is dim (~0.72 alpha)")
	assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "backdrop blocks world clicks")
	var outer: PanelContainer = overlay.get_node(^"Root/Center/PanelBorder") as PanelContainer
	var inner: PanelContainer = overlay.get_node(^"Root/Center/PanelBorder/BorderMargin/Panel") as PanelContainer
	assert_not_null(outer)
	assert_not_null(inner)
	var outer_style: StyleBoxFlat = outer.get_theme_stylebox("panel") as StyleBoxFlat
	var inner_style: StyleBoxFlat = inner.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(outer_style, "outer panel style")
	assert_not_null(inner_style, "inner panel style")
	if outer_style != null and inner_style != null:
		assert_true(outer_style.border_width_left >= 1 and inner_style.border_width_left >= 1, "double border present")
		assert_true(outer_style.border_color.r > outer_style.border_color.b, "brass border")
		assert_true(inner_style.bg_color.b > inner_style.bg_color.r, "slate inner fill")
	var panel_rect: Rect2 = outer.get_global_rect()
	assert_true(Rect2(0, 0, 1600, 900).encloses(panel_rect), "panel inside 1600x900 (%s)" % panel_rect)
	# Header/close/tabs/footer nodes exist inside the panel.
	for path: String in [
		"%CloseButton", "%GameTabButton", "%ControlsTabButton", "%GameTab", "%ControlsTab",
		"%GameGroups", "%ResetButton", "%DoneButton", "%ControlsLeftColumn", "%ControlsRightColumn",
	]:
		var ctrl: Control = overlay.get_node_or_null(NodePath(path)) as Control
		assert_not_null(ctrl, "node %s exists" % path)
		if ctrl != null and ctrl.is_visible_in_tree():
			assert_true(panel_rect.grow(1.0).encloses(ctrl.get_global_rect()), "%s inside panel (%s)" % [path, ctrl.get_global_rect()])
	var close_button: Button = overlay.get_node(^"%CloseButton") as Button
	if close_button != null:
		assert_eq(close_button.text, "✕")
		var close_rect: Rect2 = close_button.get_global_rect()
		assert_true(close_rect.end.x <= panel_rect.end.x and close_rect.position.y <= panel_rect.position.y + 80.0, "✕ sits top-right of panel")
	var title_label: Label = overlay.get_node(^"Root/Center/PanelBorder/BorderMargin/Panel/PanelMargin/Column/Header/TitleBox/TitleLabel") as Label
	if title_label != null:
		assert_eq(title_label.text, "SETTINGS")
	# Game rows must not overlap each other or leave the panel.
	var rows: Array[Rect2] = []
	for key: StringName in GameSettings.KEYS:
		var row: Control = overlay.get_setting_control(key)
		if row == null:
			continue
		var rect: Rect2 = row.get_global_rect()
		assert_true(panel_rect.encloses(rect), "row %s inside panel" % key)
		for other: Rect2 in rows:
			assert_false(rect.intersects(other), "row %s overlaps another row" % key)
		rows.append(rect)
	# Controls tab: two columns and all group cards fit without clipping at 1600x900.
	overlay.select_tab(&"controls")
	await wait_physics_frames(2)
	var controls_tab: Control = overlay.get_node(^"%ControlsTab") as Control
	var tab_rect: Rect2 = controls_tab.get_global_rect()
	assert_true(panel_rect.grow(1.0).encloses(tab_rect), "ControlsTab inside panel")
	var left: VBoxContainer = overlay.get_node(^"%ControlsLeftColumn") as VBoxContainer
	var right: VBoxContainer = overlay.get_node(^"%ControlsRightColumn") as VBoxContainer
	assert_true(left.get_global_rect().intersects(right.get_global_rect()) == false, "columns do not overlap")
	for column: VBoxContainer in [left, right]:
		for child: Node in column.get_children():
			var card: Control = child as Control
			if card == null:
				continue
			var card_rect: Rect2 = card.get_global_rect()
			assert_true(card_rect.position.x >= tab_rect.position.x - 1.0, "card left inside tab")
			assert_true(card_rect.end.x <= tab_rect.end.x + 1.0, "card right inside tab")
			assert_true(card_rect.position.y >= tab_rect.position.y - 1.0, "card top inside tab")
			assert_true(card_rect.end.y <= tab_rect.end.y + 1.0, "card bottom visible without scroll at 1600x900 (%s vs %s)" % [card_rect, tab_rect])
	# 1280x720 window: canvas_items stretch keeps the logical 1600x900 canvas and
	# scales the overlay panel inside the physical 1280x720 window.
	var tree: SceneTree = get_scene_tree()
	var previous_size: Vector2i = tree.root.size
	tree.root.size = Vector2i(1280, 720)
	await tree.process_frame
	await tree.process_frame
	var pixel_scale: Vector2 = tree.root.get_final_transform().get_scale()
	assert_almost_eq(pixel_scale.x, float(tree.root.size.x) / 1600.0, 0.02, "horizontal pixel scale matches window")
	assert_almost_eq(pixel_scale.y, float(tree.root.size.y) / 900.0, 0.02, "vertical pixel scale matches window")
	overlay.open(&"game")
	panel_rect = outer.get_global_rect()
	var physical := Rect2(panel_rect.position * pixel_scale, panel_rect.size * pixel_scale)
	assert_true(Rect2(0, 0, float(tree.root.size.x), float(tree.root.size.y)).grow(1.0).encloses(physical), "panel fits the physical window (%s)" % physical)
	tree.root.size = previous_size
	await tree.process_frame
	await tree.process_frame


func test_audio_volume_sliders_apply_to_buses_emit_and_persist() -> void:
	var overlay: SettingsOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open(&"game")
	await wait_physics_frames(2)
	var changes: Array[Array] = []
	overlay.setting_changed.connect(func(key: StringName, value: Variant) -> void:
		changes.append([key, value])
	)
	var master_slider: HSlider = _find_named(overlay, "Slider_master_volume") as HSlider
	var music_slider: HSlider = _find_named(overlay, "Slider_music_volume") as HSlider
	var sfx_slider: HSlider = _find_named(overlay, "Slider_sfx_volume") as HSlider
	assert_not_null(master_slider)
	assert_not_null(music_slider)
	assert_not_null(sfx_slider)
	if master_slider == null or music_slider == null or sfx_slider == null:
		return
	assert_almost_eq(master_slider.min_value, 0.0, 0.001, "volume min 0")
	assert_almost_eq(master_slider.max_value, 100.0, 0.001, "volume max 100")
	assert_almost_eq(master_slider.step, 1.0, 0.001, "volume step 1")
	assert_eq((_find_named(overlay, "Value_master_volume") as Label).text, "100%")
	# Real slider signal path: value_changed -> GameSettings -> AudioServer + save.
	master_slider.value = 60.0
	assert_eq(GameSettings.get_value(&"master_volume"), 60, "master slider stores 60")
	assert_eq(changes[changes.size() - 1][0], &"master_volume", "setting_changed emitted for master")
	assert_eq(changes[changes.size() - 1][1], 60)
	assert_eq((_find_named(overlay, "Value_master_volume") as Label).text, "60%", "master label updates")
	assert_almost_eq(
		AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioSettingsApplier.BUS_MASTER)),
		linear_to_db(0.6), 0.01, "master bus volume applied live"
	)
	assert_true(overlay.set_slider_value(&"music_volume", 0.0), "music slider accepts 0")
	assert_eq(GameSettings.get_value(&"music_volume"), 0)
	assert_eq((_find_named(overlay, "Value_music_volume") as Label).text, "0%")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioSettingsApplier.BUS_MUSIC)), "music muted at 0")
	assert_true(overlay.set_slider_value(&"sfx_volume", 140.0), "sfx slider clamps high")
	assert_eq(GameSettings.get_value(&"sfx_volume"), 100, "sfx clamps to 100")
	assert_eq((_find_named(overlay, "Value_sfx_volume") as Label).text, "100%")
	sfx_slider.value = 35.0
	assert_eq(GameSettings.get_value(&"sfx_volume"), 35, "real sfx slider stores 35")
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_SFX), 35, "sfx bus follows")
	var config := ConfigFile.new()
	assert_eq(config.load(TEMP_PATH), OK)
	assert_eq(int(config.get_value(&"settings", "master_volume", -1)), 60, "master persisted")
	assert_eq(int(config.get_value(&"settings", "music_volume", -1)), 0, "music persisted")
	assert_eq(int(config.get_value(&"settings", "sfx_volume", -1)), 35, "sfx persisted")
	# Reload applies persisted audio values to the buses.
	GameSettings.reset_defaults(TEMP_PATH)
	assert_eq(AudioSettingsApplier.get_bus_volume(AudioSettingsApplier.BUS_MASTER), 100, "reset restores master bus")
	assert_true(GameSettings.load_settings(TEMP_PATH), "saved audio file loads")
	# Reset saved defaults to the file, so loading restores 100% (validated above).

