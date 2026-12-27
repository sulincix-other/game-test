extends "res://tests/framework/test_case.gd"
## Integration tests for the nation selection screen: scene contents, real
## mouse/keyboard input, selection/detail/status updates, Random resolution via
## MatchSetupState, navigation signals and clipping-free layouts at 1600x900
## and 1280x720.

const SCENE_SELECT: String = "res://scenes/menus/nation_select.tscn"
const CARD_SHORTS: Array[StringName] = [&"aurelith", &"ironvale", &"thornwood", &"dunescar", &"random"]
const ENEMY_SHORTS: Array[StringName] = [&"random", &"aurelith", &"ironvale", &"thornwood", &"dunescar"]
const START_SETTING_KEYS: Array[StringName] = [
	&"auto_attack_enabled", &"fog_of_war_enabled", &"fog_start_explored",
]
const TEMP_SETTINGS_PATH: String = "user://test_nation_select_settings.cfg"
const MISSING_SETTINGS_PATH: String = "user://__missing_nation_select_settings.cfg"

var _saved_root_size: Vector2i = Vector2i(1600, 900)


func before_each() -> void:
	_saved_root_size = get_scene_tree().root.size
	MatchSetupState.reset()
	_delete_temp_settings()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)


func after_each() -> void:
	get_scene_tree().root.size = _saved_root_size
	MatchSetupState.reset()
	GameSettings.set_save_path_override("")
	_delete_temp_settings()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func _delete_temp_settings() -> void:
	if FileAccess.file_exists(TEMP_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SETTINGS_PATH))


# --- Helpers ----------------------------------------------------------------

func _spawn_select(viewport: Vector2i = Vector2i(1600, 900), keep_existing: bool = false) -> NationSelect:
	if not keep_existing:
		await cleanup_root_nodes()
	var tree: SceneTree = get_scene_tree()
	tree.root.size = viewport
	await tree.process_frame
	await tree.process_frame
	MatchSetupState.reset()
	var packed: PackedScene = load(SCENE_SELECT) as PackedScene
	assert_not_null(packed, "nation_select.tscn must load")
	if packed == null:
		return null
	var select: NationSelect = packed.instantiate() as NationSelect
	assert_not_null(select)
	if select == null:
		return null
	select.navigation_enabled = false
	add_root_node(select)
	await wait_physics_frames(3)
	await tree.process_frame
	return select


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
	var window: Window = get_scene_tree().root
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	window.push_input(motion)
	await get_scene_tree().process_frame
	_push_button(position, MOUSE_BUTTON_LEFT, true)
	await get_scene_tree().process_frame
	_push_button(position, MOUSE_BUTTON_LEFT, false)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _click_control(control: Control) -> void:
	assert_not_null(control, "click target must exist")
	if control == null:
		return
	await _real_click(control.get_global_rect().get_center())


func _push_key(keycode: Key) -> void:
	var window: Window = get_scene_tree().root
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		window.push_input(event)
		await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	if node == null:
		return result
	for child: Node in node.get_children():
		result.append(child)
		result.append_array(_descendants(child))
	return result


func _collect_text(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for child: Node in _descendants(node):
		if child is Label:
			var label: Label = child as Label
			if label.visible:
				parts.append(label.text)
		elif child is Button:
			var button: Button = child as Button
			if not button.text.is_empty():
				parts.append(button.text)
	return "\n".join(parts)


func _find_selected_marker(card: Button) -> Label:
	if card == null:
		return null
	for child: Node in _descendants(card):
		if child is Label:
			var label: Label = child as Label
			if label.text.strip_edges().to_upper() == "SELECTED":
				return label
	return null


func _rect_inside(inner: Rect2, outer: Rect2, margin: float = 2.0) -> bool:
	return outer.grow(margin).encloses(inner)


# --- Tests ------------------------------------------------------------------

func test_scene_builds_nation_cards_enemy_buttons_and_defaults() -> void:
	var select: NationSelect = await _spawn_select()
	assert_not_null(select)
	if select == null:
		return
	for short_id: StringName in CARD_SHORTS:
		var card: Button = select.get_nation_card(short_id)
		assert_not_null(card, "player card %s exists" % String(short_id))
		if card != null:
			assert_true(card.is_visible_in_tree(), "player card %s visible" % String(short_id))
			assert_greater(card.size.x, 100.0, "player card %s has width" % String(short_id))
			assert_greater(card.size.y, 30.0, "player card %s has height" % String(short_id))
		var enemy_button: Button = select.get_enemy_button(short_id)
		assert_not_null(enemy_button, "enemy button %s exists" % String(short_id))
		if enemy_button != null:
			assert_true(enemy_button.is_visible_in_tree())
			assert_false(enemy_button.text.strip_edges().is_empty())
	assert_not_null(select.get_nation_card(&"nation.aurelith"), "full nation id resolves card")
	assert_not_null(select.get_enemy_button(&"nation.ironvale"), "full nation id resolves enemy button")
	assert_null(select.get_nation_card(&"nation.unknown"))
	assert_null(select.get_nation_card(&"random.nonsense"))
	assert_null(select.get_enemy_button(&"nonsense"))
	var start_button: Button = select.get_start_button()
	var back_button: Button = select.get_back_button()
	assert_not_null(start_button)
	assert_not_null(back_button)
	if start_button != null:
		assert_eq(start_button.text, "Start Skirmish")
	if back_button != null:
		assert_eq(back_button.text, "Back to Menu")
	# Default state: Aurelith selected, AI opponent Random.
	assert_eq(select.get_selected_player_choice(), &"nation.aurelith")
	assert_eq(select.get_enemy_choice(), &"random")
	assert_eq((select.get_node(^"%DetailName") as Label).text, "Aurelith Compact")
	assert_eq((select.get_node(^"%DetailMotto") as Label).text, "\"Gold, lore and the long dawn.\"")
	assert_true(_find_selected_marker(select.get_nation_card(&"aurelith")).visible)
	assert_false(_find_selected_marker(select.get_nation_card(&"ironvale")).visible)
	assert_false(_find_selected_marker(select.get_nation_card(&"random")).visible)
	var roster_text: String = _collect_text(select.get_node(^"%DetailRoster"))
	for expected: String in ["Dawnspire Sanctum", "Dawnblade", "Luminarch", "Feudal Age", "Castle Age"]:
		assert_true(roster_text.contains(expected), "detail roster shows %s" % expected)
	var strengths_text: String = _collect_text(select.get_node(^"%DetailStrengths"))
	var weaknesses_text: String = _collect_text(select.get_node(^"%DetailWeaknesses"))
	assert_true(strengths_text.contains("+15% gold income"))
	assert_true(strengths_text.contains("+15% research speed"))
	assert_true(strengths_text.contains("Starts with +50 gold"))
	assert_true(weaknesses_text.contains("−10% wood gathering"))
	assert_true(weaknesses_text.contains("−10% building health"))
	var card_text: String = _collect_text(select.get_nation_card(&"aurelith"))
	assert_true(card_text.contains("Aurelith Compact"))
	assert_true(card_text.contains("Gold, lore and the long dawn."))
	assert_true(card_text.contains("+15% research speed"))
	assert_true(card_text.contains("−10% building health"))
	var random_text: String = _collect_text(select.get_nation_card(&"random"))
	assert_true(random_text.contains("Random"))
	assert_true(random_text.contains("fates choose"))
	var enemy_value: Label = select.get_node(^"%EnemyValue") as Label
	assert_true(enemy_value.text.contains("Random"))
	assert_eq(select.get_status_text(),
		"Your nation: Aurelith Compact   ·   Opponent (AI): Random (fates choose)")
	assert_eq((select.get_node(^"%StatusLabel") as Label).text, select.get_status_text())
	assert_true((select.get_node(^"%DetailNationInfo") as Control).visible)
	assert_false((select.get_node(^"%DetailRandomNote") as Label).visible)


func test_start_setting_chips_load_toggle_persist_and_emit() -> void:
	# Pre-existing persisted values are reflected on ready.
	GameSettings.set_value(&"auto_attack_enabled", false)
	GameSettings.set_value(&"fog_of_war_enabled", false)
	GameSettings.set_value(&"fog_start_explored", true)
	var select: NationSelect = await _spawn_select()
	if select == null:
		return
	var auto_chip: Button = select.get_start_setting_button(&"auto_attack_enabled")
	var fog_chip: Button = select.get_start_setting_button(&"fog_of_war_enabled")
	var explored_chip: Button = select.get_start_setting_button(&"fog_start_explored")
	assert_not_null(auto_chip, "auto-attack chip exists")
	assert_not_null(fog_chip, "fog chip exists")
	assert_not_null(explored_chip, "explored chip exists")
	if auto_chip == null or fog_chip == null or explored_chip == null:
		return
	var screen_text: String = _collect_text(select)
	assert_true(screen_text.contains("START SETTINGS"), "pre-match screen labels Start Settings")
	assert_eq(auto_chip.text, "✕ Auto-attack", "off chip shows cross + label")
	assert_eq(fog_chip.text, "✕ Fog of War", "off chip shows cross + label")
	assert_eq(explored_chip.text, "✓ Map starts explored", "on chip shows check + label")
	assert_false(auto_chip.button_pressed, "auto chip pressed state mirrors Off")
	assert_false(fog_chip.button_pressed, "fog chip pressed state mirrors Off")
	assert_true(explored_chip.button_pressed, "explored chip pressed state mirrors On")
	assert_true(auto_chip.tooltip_text.contains("vision"), "auto chip carries helper tooltip")
	assert_true(fog_chip.tooltip_text.contains("dimmed"), "fog chip carries helper tooltip")
	assert_true(explored_chip.tooltip_text.contains("whole map"), "explored chip carries helper tooltip")
	assert_eq(select.get_start_setting_keys(), START_SETTING_KEYS as Array[StringName], "chip keys mirror GameSettings")
	var events: Array = []
	select.start_setting_changed.connect(func(key: StringName, value: Variant) -> void:
		events.append([key, value])
	)
	# Real mouse click on a chip flips GameSettings, saves, refreshes and emits.
	await _click_control(auto_chip)
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), true, "auto-attack chip click updates GameSettings")
	assert_eq(auto_chip.text, "✓ Auto-attack", "auto chip label refreshed")
	assert_true(auto_chip.button_pressed, "auto chip pressed state refreshed")
	assert_eq(events.size(), 1, "click emitted start_setting_changed once")
	assert_eq(events[0], [&"auto_attack_enabled", true] as Array)
	assert_true(FileAccess.file_exists(TEMP_SETTINGS_PATH), "chip click auto-saved settings")
	# API path toggles the remaining rules and persists each change.
	assert_true(select.press_start_setting(&"fog_of_war_enabled"))
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), true)
	assert_eq(fog_chip.text, "✓ Fog of War")
	assert_eq(events[events.size() - 1], [&"fog_of_war_enabled", true] as Array)
	assert_true(select.press_start_setting(&"fog_start_explored"))
	assert_eq(GameSettings.get_value(&"fog_start_explored"), false)
	assert_eq(explored_chip.text, "✕ Map starts explored")
	assert_eq(events[events.size() - 1], [&"fog_start_explored", false] as Array)
	var options: Dictionary = GameSettings.get_match_options()
	assert_eq(options.get("auto_attack_enabled"), true)
	assert_eq(options.get("fog_of_war_enabled"), true)
	assert_eq(options.get("fog_start_explored"), false)
	var config := ConfigFile.new()
	assert_eq(config.load(TEMP_SETTINGS_PATH), OK)
	assert_eq(bool(config.get_value(&"settings", "auto_attack_enabled", false)), true, "auto saved")
	assert_eq(bool(config.get_value(&"settings", "fog_of_war_enabled", false)), true, "fog saved")
	assert_eq(bool(config.get_value(&"settings", "fog_start_explored", true)), false, "explored saved")
	# Round-trip: clearing memory and reloading the saved file keeps the values.
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), true, "defaults before reload")
	assert_true(GameSettings.load_settings(TEMP_SETTINGS_PATH), "saved settings reload")
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), true)
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), true)
	assert_eq(GameSettings.get_value(&"fog_start_explored"), false)
	# Unknown keys are ignored and do not emit or touch GameSettings.
	var count_before: int = events.size()
	assert_null(select.get_start_setting_button(&"bogus_setting"), "unknown key has no chip")
	assert_false(select.press_start_setting(&"bogus_setting"), "unknown key rejected")
	assert_eq(events.size(), count_before, "unknown key does not emit")
	# Nation selection behavior stays intact around the chips.
	assert_eq(select.get_selected_player_choice(), &"nation.aurelith")
	assert_eq(select.get_enemy_choice(), &"random")
	assert_true(select.select_player_choice(&"ironvale"))
	assert_eq(select.get_selected_player_choice(), &"nation.ironvale")


func test_real_mouse_clicks_select_cards_and_update_detail() -> void:
	var select: NationSelect = await _spawn_select()
	if select == null:
		return
	await _click_control(select.get_nation_card(&"thornwood"))
	assert_eq(select.get_selected_player_choice(), &"nation.thornwood", "Thornwood selected by real click")
	assert_eq((select.get_node(^"%DetailName") as Label).text, "Thornwood Wardens")
	assert_eq((select.get_node(^"%DetailMotto") as Label).text, "\"The forest looses, the arrow answers.\"")
	var roster_text: String = _collect_text(select.get_node(^"%DetailRoster"))
	for expected: String in ["Wardengrove Lodge", "Thornstalker", "Stagrider"]:
		assert_true(roster_text.contains(expected), "detail roster shows %s" % expected)
	var status: String = select.get_status_text()
	assert_true(status.contains("Thornwood Wardens"))
	assert_true(status.contains("Opponent (AI): Random"))
	assert_eq((select.get_node(^"%StatusLabel") as Label).text, status)
	assert_true(_find_selected_marker(select.get_nation_card(&"thornwood")).visible)
	assert_false(_find_selected_marker(select.get_nation_card(&"aurelith")).visible)
	# Every other nation card reacts to real mouse input.
	for case: Array in [
		[&"ironvale", "Ironvale Clans"],
		[&"dunescar", "Dunescar Nomads"],
		[&"aurelith", "Aurelith Compact"],
	]:
		var short_id: StringName = case[0] as StringName
		var display_name: String = case[1] as String
		await _click_control(select.get_nation_card(short_id))
		assert_eq(select.get_selected_player_choice(), StringName("nation.%s" % String(short_id)))
		assert_eq((select.get_node(^"%DetailName") as Label).text, display_name)
		assert_true(select.get_status_text().contains(display_name))
		assert_true(_find_selected_marker(select.get_nation_card(short_id)).visible)
	# Random card switches the detail panel to the Random explanation.
	await _click_control(select.get_nation_card(&"random"))
	assert_eq(select.get_selected_player_choice(), &"random", "Random selected by real click")
	assert_eq((select.get_node(^"%DetailName") as Label).text, "Random")
	assert_false((select.get_node(^"%DetailNationInfo") as Control).visible)
	var random_note: Label = select.get_node(^"%DetailRandomNote") as Label
	assert_true(random_note.visible)
	assert_true(random_note.text.contains("rolled once"))
	assert_eq(select.get_status_text(),
		"Your nation: Random (fates choose)   ·   Opponent (AI): Random (fates choose)")
	assert_true(_find_selected_marker(select.get_nation_card(&"random")).visible)
	assert_false(_find_selected_marker(select.get_nation_card(&"aurelith")).visible)
	assert_false(select.select_player_choice(&"nation.bogus"))
	assert_eq(select.get_selected_player_choice(), &"random", "invalid selection keeps the choice")


func test_real_mouse_clicks_select_enemy_nation_buttons() -> void:
	var select: NationSelect = await _spawn_select()
	if select == null:
		return
	var enemy_value: Label = select.get_node(^"%EnemyValue") as Label
	for case: Array in [
		[&"aurelith", "Aurelith Compact"],
		[&"ironvale", "Ironvale Clans"],
		[&"thornwood", "Thornwood Wardens"],
		[&"dunescar", "Dunescar Nomads"],
	]:
		var short_id: StringName = case[0] as StringName
		var display_name: String = case[1] as String
		await _click_control(select.get_enemy_button(short_id))
		assert_eq(select.get_enemy_choice(), StringName("nation.%s" % String(short_id)))
		assert_eq(enemy_value.text, display_name)
		assert_true(select.get_status_text().contains("Opponent (AI): %s" % display_name))
		var selected_button: Button = select.get_enemy_button(short_id)
		assert_true(selected_button.text.begins_with("● "), "selected enemy button has dot marker")
		assert_false(select.get_enemy_button(&"random").text.begins_with("● "))
	await _click_control(select.get_enemy_button(&"random"))
	assert_eq(select.get_enemy_choice(), &"random")
	assert_true(enemy_value.text.contains("Random"))
	assert_true(select.get_status_text().contains("Opponent (AI): Random (fates choose)"))
	assert_true(select.get_enemy_button(&"random").text.begins_with("● "))
	assert_false(select.select_enemy_choice(&"nation.nope"))
	assert_eq(select.get_enemy_choice(), &"random")


func test_random_choices_start_resolves_stores_and_emits_request() -> void:
	var select: NationSelect = await _spawn_select()
	if select == null:
		return
	var started: Array = []
	var navigations: Array[String] = []
	select.start_requested.connect(func(player_id: StringName, enemy_id: StringName) -> void:
		started.append([player_id, enemy_id]))
	select.navigation_requested.connect(func(scene_path: String) -> void:
		navigations.append(scene_path))
	await _click_control(select.get_nation_card(&"random"))
	await _click_control(select.get_start_button())
	await wait_physics_frames(2)
	assert_eq(started.size(), 1, "start_requested emitted once")
	assert_eq(navigations.size(), 1, "navigation_requested emitted once")
	assert_eq(navigations[navigations.size() - 1], NationSelect.SCENE_SKIRMISH)
	assert_true(select.is_inside_tree(), "navigation disabled keeps the screen loaded")
	var player_id: StringName = (started[0] as Array)[0] as StringName
	var enemy_id: StringName = (started[0] as Array)[1] as StringName
	assert_not_null(NationRegistry.get_nation_definition(player_id), "resolved player nation valid")
	assert_not_null(NationRegistry.get_nation_definition(enemy_id), "resolved enemy nation valid")
	assert_eq(MatchSetupState.player_choice, &"random")
	assert_eq(MatchSetupState.enemy_choice, &"random")
	assert_true(MatchSetupState.player_rolled, "random player choice marked rolled")
	assert_true(MatchSetupState.enemy_rolled, "random enemy choice marked rolled")
	assert_eq(MatchSetupState.player_nation_id, player_id)
	assert_eq(MatchSetupState.enemy_nation_id, enemy_id)
	assert_eq(MatchSetupState.get_player_nation_id(), player_id)
	assert_eq(MatchSetupState.get_enemy_nation_id(), enemy_id)
	assert_true(MatchSetupState.has_pending)
	assert_greater(float(MatchSetupState.random_seed), 0.0)
	var status: String = select.get_status_text()
	assert_true(status.begins_with("Starting skirmish — "))
	assert_true(status.contains("fates rolled"))
	var player_def: NationDefinition = NationRegistry.get_nation_definition(player_id)
	var enemy_def: NationDefinition = NationRegistry.get_nation_definition(enemy_id)
	if player_def != null and enemy_def != null:
		assert_true(status.contains(player_def.display_name))
		assert_true(status.contains(enemy_def.display_name))
	assert_eq((select.get_node(^"%StatusLabel") as Label).text, status)
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["player_nation_id"], player_id)
	assert_eq(consumed["enemy_nation_id"], enemy_id)
	assert_true(bool(consumed["player_rolled"]))
	assert_true(bool(consumed["enemy_rolled"]))
	assert_true(bool(consumed["had_setup"]))
	assert_false(MatchSetupState.has_pending)


func test_explicit_selection_start_stores_exact_ids() -> void:
	var select: NationSelect = await _spawn_select()
	if select == null:
		return
	var started: Array = []
	select.start_requested.connect(func(player_id: StringName, enemy_id: StringName) -> void:
		started.append([player_id, enemy_id]))
	await _click_control(select.get_nation_card(&"ironvale"))
	await _click_control(select.get_enemy_button(&"dunescar"))
	assert_eq(select.get_selected_player_choice(), &"nation.ironvale")
	assert_eq(select.get_enemy_choice(), &"nation.dunescar")
	await _click_control(select.get_start_button())
	assert_eq(started.size(), 1)
	assert_eq(started[0], [&"nation.ironvale", &"nation.dunescar"] as Array)
	assert_eq(MatchSetupState.player_choice, &"nation.ironvale")
	assert_eq(MatchSetupState.enemy_choice, &"nation.dunescar")
	assert_eq(MatchSetupState.player_nation_id, &"nation.ironvale")
	assert_eq(MatchSetupState.enemy_nation_id, &"nation.dunescar")
	assert_false(MatchSetupState.player_rolled)
	assert_false(MatchSetupState.enemy_rolled)
	assert_true(MatchSetupState.has_pending)
	assert_false(select.get_status_text().contains("fates rolled"))
	assert_true(select.get_status_text().contains("Ironvale Clans vs Dunescar Nomads"))
	# Explicit player + random enemy marks only the enemy as rolled.
	await _click_control(select.get_enemy_button(&"random"))
	await _click_control(select.get_start_button())
	assert_eq(started.size(), 2)
	var second: Array = started[1] as Array
	assert_eq(second[0], &"nation.ironvale")
	var rolled_enemy: StringName = second[1] as StringName
	assert_not_null(NationRegistry.get_nation_definition(rolled_enemy), "random enemy resolved to a nation")
	assert_false(MatchSetupState.player_rolled)
	assert_true(MatchSetupState.enemy_rolled)
	assert_eq(MatchSetupState.player_choice, &"nation.ironvale")
	assert_eq(MatchSetupState.enemy_choice, &"random")
	assert_eq(MatchSetupState.player_nation_id, &"nation.ironvale")
	assert_eq(MatchSetupState.enemy_nation_id, rolled_enemy)
	assert_true(select.get_status_text().contains("your opponent"))


func test_back_button_and_escape_emit_back_and_menu_navigation() -> void:
	var select: NationSelect = await _spawn_select()
	if select == null:
		return
	var backs: Array[int] = [0]
	var navigations: Array[String] = []
	select.back_requested.connect(func() -> void:
		backs[0] = int(backs[0]) + 1)
	select.navigation_requested.connect(func(scene_path: String) -> void:
		navigations.append(scene_path))
	await _click_control(select.get_back_button())
	assert_eq(int(backs[0]), 1, "Back button emits back_requested")
	assert_eq(navigations.size(), 1)
	assert_eq(navigations[navigations.size() - 1], NationSelect.SCENE_MAIN_MENU)
	assert_true(select.is_inside_tree(), "navigation disabled keeps the screen loaded")
	assert_true(select.press_back())
	assert_eq(int(backs[0]), 2)
	assert_eq(navigations[navigations.size() - 1], NationSelect.SCENE_MAIN_MENU)
	await _push_key(KEY_ESCAPE)
	assert_eq(int(backs[0]), 3, "Esc emits back_requested")
	assert_eq(navigations[navigations.size() - 1], NationSelect.SCENE_MAIN_MENU)
	assert_true(select.is_inside_tree())


func _assert_layout_clean(viewport: Vector2i) -> void:
	var select: NationSelect = await _spawn_select(viewport)
	if select == null:
		return
	var tag: String = "%dx%d" % [viewport.x, viewport.y]
	# Project stretch mode "canvas_items" keeps the logical 1600x900 canvas and
	# scales it to the physical window; verify logical containment plus the
	# physical pixel transform for the window size.
	var stretch: Vector2 = get_scene_tree().root.get_final_transform().get_scale()
	assert_almost_eq(stretch.x, float(viewport.x) / 1600.0, 0.02, "%s horizontal pixel scale" % tag)
	assert_almost_eq(stretch.y, float(viewport.y) / 900.0, 0.02, "%s vertical pixel scale" % tag)
	var viewport_rect := Rect2(Vector2.ZERO, select.size)
	assert_eq(select.size, Vector2(1600.0, 900.0), "%s logical canvas stays 1600x900" % tag)
	var physical_rect := Rect2(Vector2.ZERO, Vector2(viewport))
	var cards: Array[Control] = []
	for short_id: StringName in CARD_SHORTS:
		var card: Button = select.get_nation_card(short_id)
		assert_not_null(card)
		if card == null:
			continue
		var rect: Rect2 = card.get_global_rect()
		assert_true(_rect_inside(rect, viewport_rect), "%s card %s inside viewport %s" % [tag, String(short_id), str(rect)])
		assert_greater(rect.size.x, 100.0, "%s card %s width" % [tag, String(short_id)])
		assert_greater(rect.size.y, 35.0, "%s card %s height" % [tag, String(short_id)])
		cards.append(card)
		assert_true(physical_rect.grow(1.0).encloses(Rect2(rect.position * stretch, rect.size * stretch)),
			"%s card %s fits physical window" % [tag, String(short_id)])
		for child: Node in _descendants(card):
			if child is Label and (child as Label).is_visible_in_tree():
				var label: Label = child as Label
				assert_true(_rect_inside(label.get_global_rect(), rect),
					"%s card %s label '%s' not clipped" % [tag, String(short_id), label.text.left(28)])
	for i: int in range(cards.size()):
		for j: int in range(i + 1, cards.size()):
			assert_false(cards[i].get_global_rect().intersects(cards[j].get_global_rect()),
				"%s player cards %d/%d do not overlap" % [tag, i, j])
	var enemy_buttons: Array[Control] = []
	for short_id: StringName in ENEMY_SHORTS:
		var button: Button = select.get_enemy_button(short_id)
		assert_not_null(button)
		if button == null:
			continue
		var rect: Rect2 = button.get_global_rect()
		assert_true(_rect_inside(rect, viewport_rect), "%s enemy button %s inside viewport" % [tag, String(short_id)])
		assert_greater(rect.size.x, 30.0, "%s enemy button %s width" % [tag, String(short_id)])
		var min_width: float = button.get_minimum_size().x
		assert_true(min_width <= rect.size.x + 1.0,
			"%s enemy button %s text fits (%.1f <= %.1f)" % [tag, String(short_id), min_width, rect.size.x])
		enemy_buttons.append(button)
	for i: int in range(enemy_buttons.size()):
		for j: int in range(i + 1, enemy_buttons.size()):
			assert_false(enemy_buttons[i].get_global_rect().intersects(enemy_buttons[j].get_global_rect()),
				"%s enemy buttons %d/%d do not overlap" % [tag, i, j])
	var start_button: Button = select.get_start_button()
	var back_button: Button = select.get_back_button()
	assert_true(_rect_inside(start_button.get_global_rect(), viewport_rect), "%s start inside viewport" % tag)
	assert_true(_rect_inside(back_button.get_global_rect(), viewport_rect), "%s back inside viewport" % tag)
	assert_false(start_button.get_global_rect().intersects(back_button.get_global_rect()), "%s start/back overlap" % tag)
	assert_greater(start_button.get_global_rect().size.x, 100.0, "%s start button width" % tag)
	var detail_panel: Control = select.get_node(^"PageMargin/Page/Body/DetailPanel") as Control
	assert_not_null(detail_panel)
	if detail_panel == null:
		return
	var panel_rect: Rect2 = detail_panel.get_global_rect()
	assert_true(_rect_inside(panel_rect, viewport_rect), "%s detail panel inside viewport" % tag)
	assert_true(physical_rect.grow(1.0).encloses(Rect2(panel_rect.position * stretch, panel_rect.size * stretch)),
		"%s detail panel fits physical window" % tag)
	for child: Node in _descendants(detail_panel):
		if child is Label and (child as Label).is_visible_in_tree():
			var label: Label = child as Label
			var lrect: Rect2 = label.get_global_rect()
			assert_true(_rect_inside(lrect, panel_rect),
				"%s detail label '%s' inside panel" % [tag, label.text.left(32)])
			var min_size: Vector2 = label.get_minimum_size()
			assert_true(lrect.size.x + 1.5 >= min_size.x,
				"%s detail label '%s' width %.1f < min %.1f" % [tag, label.text.left(24), lrect.size.x, min_size.x])
			assert_true(lrect.size.y + 1.5 >= min_size.y,
				"%s detail label '%s' height %.1f < min %.1f" % [tag, label.text.left(24), lrect.size.y, min_size.y])
	var status_label: Label = select.get_node(^"%StatusLabel") as Label
	assert_true(_rect_inside(status_label.get_global_rect(), viewport_rect), "%s status inside viewport" % tag)
	assert_false(status_label.get_global_rect().intersects(back_button.get_global_rect()), "%s status overlaps back" % tag)
	assert_false(status_label.get_global_rect().intersects(start_button.get_global_rect()), "%s status overlaps start" % tag)
	var min_status: Vector2 = status_label.get_minimum_size()
	assert_true(status_label.get_global_rect().size.x + 1.5 >= min_status.x,
		"%s status label not truncated (%.1f >= %.1f)" % [tag, status_label.get_global_rect().size.x, min_status.x])
	var enemy_value: Label = select.get_node(^"%EnemyValue") as Label
	assert_true(enemy_value.get_global_rect().size.x + 1.5 >= enemy_value.get_minimum_size().x,
		"%s enemy value not truncated" % tag)
	# Start Settings chips: inside header/viewport, not overlapping or truncated.
	var header: Control = select.get_node(^"PageMargin/Page/Header") as Control
	var header_rect: Rect2 = header.get_global_rect()
	var chip_rects: Array[Rect2] = []
	for key: StringName in START_SETTING_KEYS:
		var chip: Button = select.get_start_setting_button(key)
		assert_not_null(chip, "%s start setting chip %s exists" % [tag, String(key)])
		if chip == null:
			continue
		assert_true(chip.is_visible_in_tree(), "%s chip %s visible" % [tag, String(key)])
		var rect: Rect2 = chip.get_global_rect()
		assert_true(_rect_inside(rect, viewport_rect), "%s chip %s inside viewport %s" % [tag, String(key), str(rect)])
		assert_true(_rect_inside(rect, header_rect), "%s chip %s inside header %s" % [tag, String(key), str(rect)])
		assert_true(physical_rect.grow(1.0).encloses(Rect2(rect.position * stretch, rect.size * stretch)),
			"%s chip %s fits physical window" % [tag, String(key)])
		assert_true(rect.size.x + 1.5 >= chip.get_minimum_size().x,
			"%s chip %s text not truncated (%.1f >= %.1f)" % [tag, String(key), rect.size.x, chip.get_minimum_size().x])
		assert_true(rect.size.y + 1.5 >= chip.get_minimum_size().y, "%s chip %s height fits" % [tag, String(key)])
		for other: Rect2 in chip_rects:
			assert_false(rect.intersects(other), "%s chip %s overlaps another chip" % [tag, String(key)])
		chip_rects.append(rect)
	var body: Control = select.get_node(^"PageMargin/Page/Body") as Control
	assert_false(header_rect.intersects(body.get_global_rect()), "%s header/chips do not overlap the body" % tag)
	# A selected non-default nation (full roster + text) still fits the panel.
	select.select_player_choice(&"nation.dunescar")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	for child: Node in _descendants(detail_panel):
		if child is Label and (child as Label).is_visible_in_tree():
			var label: Label = child as Label
			var lrect: Rect2 = label.get_global_rect()
			assert_true(_rect_inside(lrect, panel_rect),
				"%s dunescar detail label '%s' inside panel" % [tag, label.text.left(32)])
			var min_size: Vector2 = label.get_minimum_size()
			assert_true(lrect.size.y + 1.5 >= min_size.y,
				"%s dunescar detail label '%s' height %.1f < min %.1f" % [tag, label.text.left(24), lrect.size.y, min_size.y])


func test_layout_fits_at_1600x900_and_1280x720_without_clipping() -> void:
	var fit_1600: Dictionary = NationSelect.compute_canvas_fit(Vector2(1600.0, 900.0))
	assert_almost_eq(float(fit_1600["scale"]), 1.0, 0.0001)
	assert_eq(fit_1600["origin"], Vector2.ZERO)
	var fit_1280: Dictionary = NationSelect.compute_canvas_fit(Vector2(1280.0, 720.0))
	assert_almost_eq(float(fit_1280["scale"]), 0.8, 0.0001)
	assert_eq(fit_1280["origin"], Vector2.ZERO)
	await _assert_layout_clean(Vector2i(1600, 900))
	await _assert_layout_clean(Vector2i(1280, 720))
