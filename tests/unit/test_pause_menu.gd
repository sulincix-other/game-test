extends "res://tests/framework/test_case.gd"
## Tests for the in-match pause menu, Esc priority, pause freeze semantics,
## clean HUD defaults and live settings wiring.

const MATCH_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PAUSE_PATH: String = "res://scenes/ui/pause_menu.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const MISSING_PATH: String = "user://__missing_pause_menu_test.cfg"
const TEMP_PATH: String = "user://test_pause_menu_settings.cfg"


func before_each() -> void:
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)
	GameSettings.set_save_path_override(TEMP_PATH)
	KeyBindingService.reset_action(&"toggle_help")


func after_each() -> void:
	KeyBindingService.reset_action(&"toggle_help")
	GameSettings.set_save_path_override("")
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)


func _delete_temp() -> void:
	if FileAccess.file_exists(TEMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_PATH))


func _spawn_match(simulate: bool = false) -> SkirmishMatch:
	var packed: PackedScene = load(MATCH_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	if packed == null:
		return null
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if not simulate and world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _spawn_pause_menu() -> PauseMenu:
	var packed: PackedScene = load(PAUSE_PATH) as PackedScene
	assert_not_null(packed, "pause_menu.tscn loads")
	if packed == null:
		return null
	var menu: PauseMenu = packed.instantiate() as PauseMenu
	add_root_node(menu)
	await wait_physics_frames(2)
	return menu


func _esc_event() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"cancel_action"
	event.pressed = true
	return event


func _militia(world: Variant, player_id: int = PLAYER) -> Variant:
	for unit: Variant in world.call("get_units", player_id):
		if not bool(unit.call("is_worker")):
			return unit
	return null


func _collect_labels(node: Node, out: Array[String]) -> void:
	for child: Node in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		elif child is Button:
			out.append((child as Button).text)
		_collect_labels(child, out)


func test_pause_menu_scene_structure_signals_and_layout() -> void:
	var menu: PauseMenu = await _spawn_pause_menu()
	if menu == null:
		return
	assert_false(menu.is_open(), "pause menu starts closed")
	assert_false(menu.visible, "CanvasLayer hidden initially")
	var root_control: Control = menu.get_overlay_root()
	assert_not_null(root_control)
	assert_eq(root_control.mouse_filter, Control.MOUSE_FILTER_STOP, "pause root blocks clicks")
	var backdrop: ColorRect = menu.get_node(^"Root/Backdrop") as ColorRect
	assert_not_null(backdrop)
	assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "backdrop blocks world clicks")
	assert_true(backdrop.color.a >= 0.6 and backdrop.color.a <= 0.8, "backdrop dimmed")
	var outer: PanelContainer = menu.get_node(^"Root/Center/PanelBorder") as PanelContainer
	var inner: PanelContainer = menu.get_node(^"Root/Center/PanelBorder/BorderMargin/Panel") as PanelContainer
	assert_not_null(outer)
	assert_not_null(inner)
	var outer_style: StyleBoxFlat = outer.get_theme_stylebox("panel") as StyleBoxFlat
	var inner_style: StyleBoxFlat = inner.get_theme_stylebox("panel") as StyleBoxFlat
	if outer_style != null and inner_style != null:
		assert_true(outer_style.border_width_left >= 1 and inner_style.border_width_left >= 1, "double border")
		assert_true(inner_style.bg_color.b > inner_style.bg_color.r, "slate panel")

	var labels: Array[String] = []
	_collect_labels(menu, labels)
	var joined: String = "\n".join(labels)
	for text: String in [
		"PAUSED", "Skirmish vs AI — Test Valley", "Resume", "Settings", "Controls", "Help",
		"Restart Skirmish", "Main Menu", "Esc — resume · F1 — Help · H / F10 — toggle HUD",
	]:
		assert_true(joined.contains(text), "pause menu shows '%s'" % text)
	menu.set_subtitle("Greenvale — Skirmish vs AI")
	assert_eq(menu.get_subtitle_text(), "Greenvale — Skirmish vs AI")
	menu.set_subtitle("   ")
	assert_true(menu.get_subtitle_text().contains("Skirmish vs AI"), "blank subtitle falls back to default")

	var resumed: Array[int] = [0]
	var restarted: Array[int] = [0]
	var to_menu: Array[int] = [0]
	var settings_tabs: Array[StringName] = []
	menu.resumed.connect(func() -> void: resumed[0] += 1)
	menu.restart_requested.connect(func() -> void: restarted[0] += 1)
	menu.main_menu_requested.connect(func() -> void: to_menu[0] += 1)
	menu.settings_requested.connect(func(tab: StringName) -> void: settings_tabs.append(tab))

	menu.open()
	assert_true(menu.is_open(), "open sets is_open")
	assert_true(menu.visible, "CanvasLayer visible when open")
	await wait_physics_frames(2)
	var panel_rect: Rect2 = outer.get_global_rect()
	assert_true(Rect2(0, 0, 1600, 900).encloses(panel_rect), "panel fits 1600x900 (%s)" % panel_rect)
	assert_true(panel_rect.size.x <= 560.0, "pause panel is compact, got width %s" % panel_rect.size.x)
	var button_rects: Array[Rect2] = []
	for button: Button in [
		menu.get_resume_button(), menu.get_settings_button(), menu.get_controls_button(),
		menu.get_help_button(), menu.get_restart_button(), menu.get_main_menu_button(),
	]:
		assert_not_null(button, "pause button exists")
		if button == null:
			continue
		var rect: Rect2 = button.get_global_rect()
		assert_true(panel_rect.encloses(rect), "%s inside panel" % button.name)
		for other: Rect2 in button_rects:
			assert_false(rect.intersects(other), "%s overlaps another button" % button.name)
		button_rects.append(rect)
		assert_true(button.custom_minimum_size.y >= 40.0, "%s has an adequate target" % button.name)
	var resume_box: StyleBoxFlat = menu.get_resume_button().get_theme_stylebox("normal") as StyleBoxFlat
	var settings_box: StyleBoxFlat = menu.get_settings_button().get_theme_stylebox("normal") as StyleBoxFlat
	if resume_box != null and settings_box != null:
		assert_greater(resume_box.bg_color.r, resume_box.bg_color.b + 0.3, "Resume is gold primary")
		assert_true(resume_box.bg_color.get_luminance() > settings_box.bg_color.get_luminance() + 0.2, "Resume outshines secondary buttons")

	menu.get_settings_button().pressed.emit()
	menu.get_controls_button().pressed.emit()
	assert_eq(settings_tabs, [&"game", &"controls"] as Array[StringName], "Settings/Controls request correct tabs")
	menu.get_restart_button().pressed.emit()
	menu.get_main_menu_button().pressed.emit()
	assert_eq(restarted[0], 1, "restart_requested emitted")
	assert_eq(to_menu[0], 1, "main_menu_requested emitted")
	assert_true(menu.is_open(), "Settings/Controls/Restart/Main Menu buttons leave closing to the match")
	menu.get_resume_button().pressed.emit()
	assert_false(menu.is_open(), "Resume closes the pause menu")
	assert_eq(resumed[0], 1, "Resume emits resumed")
	menu.open()
	menu.close()
	assert_false(menu.is_open(), "close() closes")
	assert_eq(resumed[0], 1, "programmatic close does not emit resumed")


func test_esc_priority_pause_settings_tabs_and_close_flow() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var toggles: Array[bool] = []
	match_scene.pause_menu_toggled.connect(func(paused: bool) -> void: toggles.append(paused))
	assert_false(match_scene.is_pause_menu_open(), "pause closed initially")
	assert_false(match_scene.is_menu_paused())
	assert_not_null(match_scene.get_pause_menu(), "match owns a PauseMenu")
	assert_not_null(match_scene.get_settings_overlay(), "match owns a SettingsOverlay")

	# 1) Esc with placement active cancels placement first and never opens pause.
	var world: Variant = match_scene.get_world()
	var worker: Variant = null
	for unit: Variant in world.call("get_units", PLAYER):
		if bool(unit.call("is_worker")):
			worker = unit
			break
	match_scene.get_camera_rig().set_focus_immediate(worker.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(worker))
	assert_true(controller.begin_build_placement(&"building.campfire"), "placement mode starts")
	assert_true(match_scene.get_build_placer().is_active())
	match_scene._unhandled_input(_esc_event())
	assert_false(match_scene.is_pause_menu_open(), "Esc during placement does not open pause")
	assert_true(match_scene.get_build_placer().is_active(), "match defers placement cancel to the input controller")
	controller._unhandled_input(_esc_event())
	assert_false(match_scene.get_build_placer().is_active(), "Esc cancels placement")
	assert_false(match_scene.is_pause_menu_open(), "still no pause after cancelling placement")

	# 2) Esc when idle opens the pause menu.
	match_scene._unhandled_input(_esc_event())
	assert_true(match_scene.is_pause_menu_open(), "Esc opens pause menu when idle")
	assert_true(match_scene.is_menu_paused(), "opening pause pauses the match")
	assert_eq(toggles, [true] as Array[bool], "pause_menu_toggled(true)")
	assert_false(controller.are_commands_enabled(), "input commands disabled while paused")

	# Settings button opens the shared overlay on the Game tab above the pause menu.
	var pause_menu: PauseMenu = match_scene.get_pause_menu()
	var overlay: SettingsOverlay = match_scene.get_settings_overlay()
	pause_menu.get_settings_button().pressed.emit()
	assert_true(match_scene.is_settings_open(), "Settings opens overlay")
	assert_eq(overlay.get_active_tab(), &"game", "Settings opens Game tab")
	assert_true(match_scene.is_pause_menu_open(), "pause menu stays underneath")
	assert_true(match_scene.is_menu_paused(), "still paused with settings open")
	assert_eq(pause_menu.get_resume_button().focus_mode, Control.FOCUS_NONE, "pause buttons lose focus under modal settings")
	# Esc closes settings first; pause stays open.
	match_scene._unhandled_input(_esc_event())
	assert_false(match_scene.is_settings_open(), "Esc closes settings first")
	assert_true(match_scene.is_pause_menu_open(), "pause menu remains after closing settings")
	assert_true(match_scene.is_menu_paused(), "still paused under pause menu")
	assert_eq(pause_menu.get_resume_button().focus_mode, Control.FOCUS_ALL, "pause buttons regain focus after closing settings")
	# Controls button opens overlay on Controls tab; overlay Esc (match path) closes it.
	pause_menu.get_controls_button().pressed.emit()
	assert_true(match_scene.is_settings_open(), "Controls opens overlay")
	assert_eq(overlay.get_active_tab(), &"controls", "Controls opens Controls tab")
	match_scene._unhandled_input(_esc_event())
	assert_false(match_scene.is_settings_open(), "Esc closes Controls overlay")
	assert_true(match_scene.is_pause_menu_open())
	# Closing settings via its own ✕ returns to the pause menu.
	pause_menu.get_settings_button().pressed.emit()
	(overlay.get_node(^"%CloseButton") as Button).pressed.emit()
	assert_false(match_scene.is_settings_open(), "✕ closes settings")
	assert_true(match_scene.is_pause_menu_open(), "closing settings returns to pause menu")
	# Esc with only pause open resumes.
	match_scene._unhandled_input(_esc_event())
	assert_false(match_scene.is_pause_menu_open(), "Esc closes pause menu")
	assert_false(match_scene.is_menu_paused(), "closing pause unpauses")
	assert_eq(toggles, [true, false] as Array[bool], "pause_menu_toggled(false)")
	assert_true(controller.are_commands_enabled(), "commands re-enabled on resume")

	# 3) Resume button closes and unpauses as well.
	match_scene.open_pause_menu()
	assert_true(match_scene.is_pause_menu_open())
	pause_menu.get_resume_button().pressed.emit()
	assert_false(match_scene.is_pause_menu_open(), "Resume closes pause")
	assert_false(match_scene.is_menu_paused(), "Resume unpauses")
	assert_eq(toggles, [true, false, true, false] as Array[bool])

func test_pause_freezes_world_and_resume_advances_again() -> void:
	var match_scene: SkirmishMatch = await _spawn_match(true)
	if match_scene == null:
		return
	var world: Variant = match_scene.get_world()
	var animations: SkirmishAnimationController = match_scene.get_animation_controller()
	var vfx: BattlefieldVfxController = match_scene.get_vfx_controller()
	var militia: Variant = _militia(world)
	assert_not_null(militia, "a Militia exists")
	if militia == null:
		return
	var entity_id: int = int(militia.get("entity_id"))
	var start_pos: Vector3 = militia.global_position
	var destination: Vector3 = start_pos + Vector3(8.0, 0.0, 0.0)
	var move_ids: Array[int] = [entity_id]
	assert_true(bool(world.call("request_move", PLAYER, move_ids, destination)), "move order accepted")
	await wait_physics_frames(6)
	var moving_pos: Vector3 = militia.global_position
	assert_greater(moving_pos.distance_to(start_pos), 0.005, "world simulation advances before pause")
	var resources_before: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate()

	match_scene.open_pause_menu()
	assert_true(match_scene.is_menu_paused(), "pause state set")
	assert_false(match_scene.get_world().is_physics_processing(), "world physics stopped during pause")
	assert_false(animations.is_auto_processing(), "animation auto-process paused")
	assert_false(vfx.is_auto_processing(), "vfx auto-process paused")
	assert_false(match_scene.get_input_controller().are_commands_enabled(), "input orders disabled")
	var frozen_positions: Dictionary = {}
	for unit: Variant in world.call("get_units", PLAYER):
		frozen_positions[int(unit.get("entity_id"))] = unit.global_position
	await wait_physics_frames(8)
	assert_almost_eq(militia.global_position.distance_to(frozen_positions[entity_id]), 0.0, 0.0001, "unit position frozen while paused")
	for unit: Variant in world.call("get_units", PLAYER):
		var uid: int = int(unit.get("entity_id"))
		if frozen_positions.has(uid):
			assert_almost_eq(unit.global_position.distance_to(Vector3(frozen_positions[uid])), 0.0, 0.0001, "all units frozen")
	var resources_during: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for resource_key: Variant in resources_before.keys():
		assert_eq(
			resources_during.get(resource_key),
			resources_before[resource_key],
			"resource %s unchanged while paused" % str(resource_key)
		)
	# World API orders are ignored through the controller while paused.
	match_scene.get_input_controller().handle_stop()
	assert_true(bool(militia.call("is_moving")), "stop command ignored while paused")

	match_scene.close_pause_menu()
	assert_false(match_scene.is_menu_paused(), "resume clears pause state")
	assert_true(match_scene.get_world().is_physics_processing(), "world physics restored")
	assert_true(animations.is_auto_processing(), "animations restored")
	assert_true(vfx.is_auto_processing(), "vfx restored")
	assert_true(match_scene.get_input_controller().are_commands_enabled(), "input orders restored")
	await wait_physics_frames(8)
	assert_greater(militia.global_position.distance_to(Vector3(frozen_positions[entity_id])), 0.005, "simulation advances again after resume")


func test_clean_hud_defaults_live_settings_and_start_visibility() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var hud: SkirmishHud = match_scene.get_hud()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	assert_true(match_scene.is_hud_visible(), "HUD visible at start by default")
	assert_false(hud.is_controls_card_visible(), "controls card hidden by default (clean HUD)")
	assert_true(rig.is_edge_pan_active(), "edge pan default on")

	# Settings overlay pauses the match and applies changes live.
	match_scene._unhandled_input(_esc_event())
	match_scene.get_pause_menu().get_settings_button().pressed.emit()
	var overlay: SettingsOverlay = match_scene.get_settings_overlay()
	assert_true(match_scene.is_settings_open(), "settings open over paused match")
	assert_true(match_scene.is_menu_paused(), "match paused under settings")
	assert_true(overlay.press_setting(&"show_controls_in_match"), "setting toggled")
	assert_true(hud.is_controls_card_visible(), "controls card appears live when enabled")
	assert_true(overlay.press_setting(&"show_controls_in_match"))
	assert_false(hud.is_controls_card_visible(), "controls card hides live again")
	assert_true(overlay.set_slider_value(&"camera_pan_speed", 1.5))
	assert_true(overlay.set_slider_value(&"camera_zoom_speed", 0.5))
	assert_true(overlay.set_slider_value(&"camera_rotate_speed", 2.0))
	assert_true(overlay.press_setting(&"camera_edge_pan"))
	assert_almost_eq(rig.get_effective_pan_speed(), rig.pan_speed * 1.5, 0.001, "live pan multiplier")
	assert_almost_eq(rig.get_effective_zoom_step(), rig.zoom_step * 0.5, 0.001, "live zoom multiplier")
	assert_almost_eq(rig.get_effective_rotation_speed(), rig.rotation_speed_degrees * 2.0, 0.001, "live rotation multiplier")
	assert_false(rig.is_edge_pan_active(), "live edge pan toggle")
	# H/F10 toggle still works while paused.
	var toggle := InputEventAction.new()
	toggle.action = &"toggle_hud"
	toggle.pressed = true
	match_scene._unhandled_input(toggle)
	assert_false(match_scene.is_hud_visible(), "toggle_hud hides HUD while paused")
	match_scene._unhandled_input(toggle)
	assert_true(match_scene.is_hud_visible(), "toggle_hud restores HUD while paused")
	match_scene.close_pause_menu()
	assert_false(match_scene.is_settings_open(), "closing pause also closes settings")
	assert_false(match_scene.is_menu_paused(), "closing unpauses")

	# A new match honours start_hud_visible=false; H / F10 still restores the HUD.
	GameSettings.load_settings(MISSING_PATH)
	assert_true(GameSettings.set_value(&"start_hud_visible", false))
	assert_true(GameSettings.set_value(&"show_controls_in_match", true))
	var hidden_match: SkirmishMatch = await _spawn_match()
	if hidden_match == null:
		return
	var hidden_hud: SkirmishHud = hidden_match.get_hud()
	assert_false(hidden_match.is_hud_visible(), "start_hud_visible=false hides HUD at match start")
	assert_false(hidden_hud.is_hud_visible())
	var hint: Control = hidden_hud.get_hud_hidden_hint()
	assert_not_null(hint)
	if hint != null:
		assert_true(hint.visible, "hidden-HUD restore hint shown at start")
	hidden_match._unhandled_input(toggle)
	assert_true(hidden_match.is_hud_visible(), "toggle_hud still shows the HUD")
	assert_true(hidden_hud.is_controls_card_visible(), "controls card visible when setting enabled")


func test_restart_main_menu_signals_and_game_over_pause() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var menu: PauseMenu = match_scene.get_pause_menu()
	var restarts: Array[int] = [0]
	var to_menu: Array[int] = [0]
	match_scene.restart_requested.connect(func() -> void: restarts[0] += 1)
	match_scene.main_menu_requested.connect(func() -> void: to_menu[0] += 1)

	match_scene.set_hud_visible(false)
	match_scene.open_pause_menu()
	menu.get_restart_button().pressed.emit()
	assert_eq(restarts[0], 1, "restart requested from pause menu")
	assert_false(match_scene.is_pause_menu_open(), "pause overlay closed on restart")
	assert_false(match_scene.is_menu_paused(), "restart unpauses")
	assert_true(match_scene.is_hud_visible(), "restart restores HUD visible per default setting")
	# start_hud_visible=false is respected on restart as well.
	GameSettings.set_value(&"start_hud_visible", false)
	match_scene.open_pause_menu()
	menu.get_restart_button().pressed.emit()
	assert_eq(restarts[0], 2)
	assert_false(match_scene.is_menu_paused())
	assert_false(match_scene.is_hud_visible(), "restart keeps HUD hidden when start_hud_visible=false")
	GameSettings.set_value(&"start_hud_visible", true)
	match_scene.set_hud_visible(true)

	# Main Menu button / API: embedded match emits signal, unpauses, never swaps scenes.
	var scene_before: Node = get_scene_tree().current_scene
	match_scene.open_pause_menu()
	menu.get_main_menu_button().pressed.emit()
	assert_eq(to_menu[0], 1, "main_menu_requested emitted from pause menu")
	assert_false(match_scene.is_pause_menu_open(), "main menu request closes pause")
	assert_false(match_scene.is_menu_paused(), "main menu request unpauses")
	assert_eq(get_scene_tree().current_scene, scene_before, "embedded match must not swap the active scene")
	match_scene.return_to_main_menu()
	assert_eq(to_menu[0], 2, "return_to_main_menu emits when not the current scene")
	assert_eq(get_scene_tree().current_scene, scene_before)

	# Game over: pause can still open/close, result stays, restart still works.
	var world: Variant = match_scene.get_world()
	var enemy_town_center: Variant = null
	for building: Variant in world.call("get_buildings", ENEMY):
		var definition: Variant = building.get("definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			enemy_town_center = building
	assert_not_null(enemy_town_center, "enemy town center exists")
	if enemy_town_center == null:
		return
	enemy_town_center.call("get_state").call("apply_damage", 100000.0)
	await wait_physics_frames(2)
	assert_true(match_scene.is_match_over(), "match ends")
	var hud: SkirmishHud = match_scene.get_hud()
	assert_true(hud.is_result_visible(), "result overlay visible at match end")
	match_scene._unhandled_input(_esc_event())
	assert_true(match_scene.is_pause_menu_open(), "Esc opens pause at game over")
	assert_false(match_scene.get_input_controller().are_commands_enabled(), "commands disabled at game over")
	match_scene._unhandled_input(_esc_event())
	assert_false(match_scene.is_pause_menu_open(), "Esc closes pause at game over")
	assert_false(match_scene.is_menu_paused(), "resuming at game over clears pause state")
	assert_false(match_scene.get_input_controller().are_commands_enabled(), "commands stay disabled after game-over resume")
	assert_true(hud.is_result_visible(), "result overlay remains after closing pause")
	match_scene.open_pause_menu()
	menu.get_resume_button().pressed.emit()
	assert_false(match_scene.is_pause_menu_open(), "Resume closes pause at game over")
	match_scene.open_pause_menu()
	menu.get_restart_button().pressed.emit()
	assert_eq(restarts[0], 3, "Restart button works at game over")
	assert_false(match_scene.is_pause_menu_open(), "pause closed after game-over restart")


func _rebind_key_event(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.pressed = true
	return event


func _row_by_label(rows: Array[Dictionary], label: String) -> Dictionary:
	for row: Dictionary in rows:
		if String(row.get("label", "")) == label:
			return row
	return {}


func test_pause_footer_and_help_overlay_reflect_rebound_help_key() -> void:
	var menu: PauseMenu = await _spawn_pause_menu()
	if menu == null:
		return
	menu.open()
	await wait_physics_frames(1)
	assert_eq(
		menu.get_footer_hint_text(), "Esc — resume · F1 — Help · H / F10 — toggle HUD",
		"default pause footer names F1"
	)
	var footer_label: Label = menu.get_node_or_null(^"%FooterHint") as Label
	assert_not_null(footer_label, "FooterHint label is addressable")
	if footer_label != null:
		assert_eq(footer_label.text, menu.get_footer_hint_text(), "getter mirrors the rendered footer")

	# Rebind through KeyBindingService, then refresh explicitly.
	var rebind_result: Dictionary = KeyBindingService.rebind(&"toggle_help", _rebind_key_event(KEY_F9))
	assert_true(bool(rebind_result.get("ok", false)), "toggle_help rebinds to F9: %s" % str(rebind_result))
	menu.refresh_binding_hints()
	assert_eq(
		menu.get_footer_hint_text(), "Esc — resume · F9 — Help · H / F10 — toggle HUD",
		"refresh_binding_hints updates the footer to the bound Help key"
	)
	if footer_label != null:
		assert_eq(footer_label.text, "Esc — resume · F9 — Help · H / F10 — toggle HUD")
	assert_true(menu.get_help_button().tooltip_text.contains("F9"), "Help button tooltip names the bound Help key")

	# Rebinding again while the pause menu is open refreshes on its own.
	assert_true(bool(KeyBindingService.rebind(&"toggle_help", _rebind_key_event(KEY_F8)).get("ok", false)), "toggle_help rebinds to F8")
	await wait_physics_frames(2)
	assert_eq(
		menu.get_footer_hint_text(), "Esc — resume · F8 — Help · H / F10 — toggle HUD",
		"open pause menu tracks live rebinds without manual refresh"
	)
	if footer_label != null:
		assert_eq(footer_label.text, menu.get_footer_hint_text())

	# Embedded Help Codex reflects the rebound key in its Controls row, footer and copy.
	menu.get_help_button().pressed.emit()
	await wait_physics_frames(1)
	var overlay: HelpOverlay = menu.get_help_overlay()
	assert_not_null(overlay, "pause menu hosts the codex")
	if overlay != null and overlay.is_open():
		var overlay_footer: Label = overlay.get_node(^"%FooterHintLabel") as Label
		assert_true(overlay_footer.text.contains("F8"), "codex footer names F8")
		overlay.select_section(&"controls")
		await wait_physics_frames(1)
		var control_rows: Array[Dictionary] = []
		for card: Dictionary in overlay.get_section(&"controls").get("cards", []) as Array:
			for raw_row: Variant in (card as Dictionary).get("rows", []) as Array:
				control_rows.append(raw_row as Dictionary)
		var help_row: Dictionary = _row_by_label(control_rows, "Help Codex")
		assert_false(help_row.is_empty(), "Help Codex controls row exists")
		if not help_row.is_empty():
			assert_eq(help_row.get("keys", []) as Array, ["F8"] as Array, "codex Controls row shows F8")
		overlay.select_section(&"victory")
		await wait_physics_frames(1)
		var flow_rows: Array[Dictionary] = []
		for card: Dictionary in overlay.get_section(&"victory").get("cards", []) as Array:
			for raw_row: Variant in (card as Dictionary).get("rows", []) as Array:
				flow_rows.append(raw_row as Dictionary)
		var flow_row: Dictionary = _row_by_label(flow_rows, "Help during a match")
		assert_true(String(flow_row.get("detail", "")).contains("F8"), "victory flow copy names F8")
	menu.close_help()
	await wait_physics_frames(1)
	assert_eq(
		menu.get_footer_hint_text(), "Esc — resume · F8 — Help · H / F10 — toggle HUD",
		"closing the codex keeps the rebound footer"
	)

	# Reset restores the default footer text.
	assert_true(KeyBindingService.reset_action(&"toggle_help"), "reset toggle_help succeeds")
	menu.refresh_binding_hints()
	assert_eq(
		menu.get_footer_hint_text(), "Esc — resume · F1 — Help · H / F10 — toggle HUD",
		"resetting the Help key restores the F1 footer"
	)
	menu.close()



func test_pause_footer_hides_keyboard_line_for_gamepad_and_keeps_hint_pill() -> void:
	ControllerHintBar.reset_device_memory()
	var menu: PauseMenu = await _spawn_pause_menu()
	if menu == null:
		return
	menu.open()
	await wait_physics_frames(1)
	var footer: Label = menu.get_node_or_null(^"%FooterHint") as Label
	var hints: ControllerHintBar = menu.get_overlay_root().get_node_or_null(ControllerHintBar.NODE_NAME) as ControllerHintBar
	assert_not_null(footer, "FooterHint label exists")
	assert_not_null(hints, "pause hosts the controller hint bar")
	if footer == null or hints == null:
		return
	assert_true(footer.visible, "keyboard footer visible before any gamepad input")
	for pressed: bool in [true, false]:
		var joy := InputEventJoypadButton.new()
		joy.device = 0
		joy.button_index = JOY_BUTTON_DPAD_DOWN
		joy.pressed = pressed
		get_scene_tree().root.push_input(joy)
		await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(footer.visible, "keyboard footer hidden on gamepad input")
	assert_true(hints.is_hint_visible(), "controller hint pill stays visible on gamepad input")
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	get_scene_tree().root.push_input(key)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(footer.visible, "keyboard footer returns on keyboard input")
	assert_false(hints.is_hint_visible(), "controller hint pill hides on keyboard input")
	menu.close()
	ControllerHintBar.reset_device_memory()
	await cleanup_root_nodes()


func test_surrender_button_availability_and_confirm_dialog() -> void:
	var menu: PauseMenu = await _spawn_pause_menu()
	if menu == null:
		return
	var button: Button = menu.get_surrender_button()
	assert_not_null(button, "surrender button exists in pause scene")
	if button == null:
		return
	assert_false(menu.is_surrender_available(), "surrender unavailable by default without world API")
	assert_false(button.visible, "Surrender button hidden by default")
	assert_false(menu.open_surrender_confirm(), "confirmation cannot open while unavailable")
	menu.set_surrender_available(true)
	menu.open()
	await wait_physics_frames(1)
	assert_true(button.visible, "Surrender button shown when available")
	button.pressed.emit()
	assert_true(menu.is_surrender_confirm_open(), "Surrender opens confirmation modal")
	assert_eq(menu.get_surrender_confirm_text(), "Surrender and end the match?")
	assert_eq(menu.get_resume_button().focus_mode, Control.FOCUS_NONE, "modal blocks pause buttons")
	menu.close_surrender_confirm()
	assert_false(menu.is_surrender_confirm_open(), "confirmation closes")
	assert_true(menu.is_open(), "closing confirmation keeps pause open")
	assert_eq(menu.get_resume_button().focus_mode, Control.FOCUS_ALL, "pause buttons focus again")
	menu.close()
