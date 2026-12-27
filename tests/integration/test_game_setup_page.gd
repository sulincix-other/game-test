extends "res://tests/framework/test_case.gd"
## Integration tests for the dedicated pre-match Game Setup page: rule toggles
## persist through GameSettings (never touching the running snapshot), map size
## and seed edits flow through MatchSetupState, seed validation, real mouse and
## keyboard input, navigation signals and clipping-free layouts at 1600x900 and
## 1280x720.

const SCENE_SETUP: String = "res://scenes/menus/game_setup.tscn"
const SCENE_SELECT: String = "res://scenes/menus/nation_select.tscn"
const TEMP_SETTINGS_PATH: String = "user://test_game_setup_page_settings.cfg"
const MISSING_SETTINGS_PATH: String = "user://__missing_game_setup_page_settings.cfg"
const DEFAULT_OPTIONS: Dictionary = {
	"auto_attack_enabled": true, "fog_of_war_enabled": true, "fog_start_explored": false,
}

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

func _spawn_setup(viewport: Vector2i = Vector2i(1600, 900)) -> GameSetup:
	await cleanup_root_nodes()
	var tree: SceneTree = get_scene_tree()
	tree.root.size = viewport
	await tree.process_frame
	await tree.process_frame
	var packed: PackedScene = load(SCENE_SETUP) as PackedScene
	assert_not_null(packed, "game_setup.tscn must load")
	if packed == null:
		return null
	var page: GameSetup = packed.instantiate() as GameSetup
	assert_not_null(page)
	if page == null:
		return null
	page.navigation_enabled = false
	add_root_node(page)
	await wait_physics_frames(3)
	await tree.process_frame
	return page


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
			if label.visible and not label.text.is_empty():
				parts.append(label.text)
		elif child is Button:
			var button: Button = child as Button
			if button.visible and not button.text.is_empty():
				parts.append(button.text)
	return "\n".join(parts)


func _rect_inside(inner: Rect2, outer: Rect2) -> bool:
	return (
		inner.position.x >= outer.position.x - 0.5
		and inner.position.y >= outer.position.y - 0.5
		and inner.end.x <= outer.end.x + 0.5
		and inner.end.y <= outer.end.y + 0.5
	)


func _read_saved_bool(key: StringName) -> bool:
	var config := ConfigFile.new()
	var error: Error = config.load(TEMP_SETTINGS_PATH)
	assert_eq(error, OK, "settings file exists after save")
	return bool(config.get_value(&"settings", String(key), false))


# --- Scene content ----------------------------------------------------------

func test_scene_builds_rules_map_sizes_seed_and_summary() -> void:
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	var screen_text: String = _collect_text(page)
	for text: String in [
		"Game Setup", "MATCH RULES", "BATTLEFIELD", "MATCH SUMMARY",
		"Fog of War", "Map starts explored", "Auto-attack",
		"Hide areas outside your vision; explored ground stays dimmed.",
		"Reveal the whole map at start (enemies still need vision). Applies while Fog of War is on.",
		"Idle soldiers engage enemy units within vision.",
		"Map size", "Map seed", "Back to Nation Select", "PRE-MATCH ONLY",
	]:
		assert_true(screen_text.contains(text), "Game Setup exposes '%s'" % text)
	assert_eq(page.get_option_keys(), GameSettings.MATCH_OPTION_KEYS, "one toggle per setup-only rule")
	for key: StringName in GameSettings.MATCH_OPTION_KEYS:
		var toggle: Button = page.get_option_toggle(key)
		assert_not_null(toggle, "toggle row %s exists" % String(key))
		if toggle == null:
			continue
		assert_true(toggle.is_visible_in_tree())
		assert_true(toggle.toggle_mode)
		assert_eq(toggle.button_pressed, bool(DEFAULT_OPTIONS[String(key)]), "%s reflects default" % String(key))
		assert_eq(toggle.text, "On" if bool(DEFAULT_OPTIONS[String(key)]) else "Off")
		assert_not_null(page.find_child("Row_%s" % String(key), true, false), "row card %s exists" % String(key))
		assert_not_null(page.find_child("Toggle_%s" % String(key), true, false), "named toggle %s exists" % String(key))
	assert_null(page.get_option_toggle(&"fog_radius"), "unknown option key returns null")
	assert_eq(page.get_map_size_ids(), MapSizePreset.all_ids(), "offers every MapSizePreset id")
	for size_id: StringName in MapSizePreset.all_ids():
		var button: Button = page.get_map_size_button(size_id)
		assert_not_null(button, "map size button %s exists" % String(size_id))
		if button == null:
			continue
		assert_eq(button.text, MapSizePreset.get_label(size_id), "full label for %s" % String(size_id))
		assert_eq(button.button_pressed, size_id == &"duel", "only duel selected by default")
		assert_not_null(page.find_child("MapSize_%s" % String(size_id), true, false))
	assert_null(page.get_map_size_button(&"gigantic"), "unknown size returns null")
	assert_true(page.get_map_size_description_text().contains("2 Players"), "description names current size")
	var seed_input: LineEdit = page.get_seed_input()
	assert_not_null(seed_input, "seed input exists")
	assert_not_null(page.get_seed_random_button(), "Random button exists")
	assert_not_null(page.get_seed_roll_button(), "Roll button exists")
	assert_not_null(page.get_back_button(), "Back button exists")
	if seed_input != null:
		assert_eq(seed_input.text, "", "Random default leaves field empty")
		assert_eq(seed_input.placeholder_text, "e.g. 4242")
		assert_eq(seed_input.max_length, 10)
	assert_eq(page.get_seed_error_text(), "", "no seed error initially")
	var summary: String = page.get_summary_text()
	assert_true(summary.contains("Map: 2 Players"), "summary shows map size")
	assert_true(summary.contains("Seed: Random (rolled at match start)"), "summary shows random seed")
	assert_true(summary.contains("Fog of War: On"), "summary shows fog")
	assert_true(summary.contains("Map starts explored: Off"), "summary shows explored")
	assert_true(summary.contains("Auto-attack: On"), "summary shows auto-attack")


# --- Rule toggles -----------------------------------------------------------

func test_rule_toggles_persist_emit_and_leave_running_snapshot_alone() -> void:
	# Snapshot a running match first: page edits must not alter it.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 123, &"duel", DEFAULT_OPTIONS)
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	var events: Array = []
	page.option_changed.connect(func(key: StringName, value: Variant) -> void:
		events.append([key, value])
	)
	# Real click on Fog of War turns it off.
	var fog_toggle: Button = page.get_option_toggle(&"fog_of_war_enabled")
	await _click_control(fog_toggle)
	assert_eq(GameSettings.get_value(&"fog_of_war_enabled"), false, "click flips fog off")
	assert_false(fog_toggle.button_pressed)
	assert_eq(fog_toggle.text, "Off")
	assert_eq(_read_saved_bool(&"fog_of_war_enabled"), false, "fog change persisted to disk")
	assert_eq(events.size(), 1)
	assert_eq(events[0][0], &"fog_of_war_enabled")
	assert_eq(events[0][1], false)
	# Toggle the other two via the public API.
	assert_true(page.press_option(&"fog_start_explored"))
	assert_true(page.press_option(&"auto_attack_enabled"))
	assert_eq(GameSettings.get_value(&"fog_start_explored"), true)
	assert_eq(GameSettings.get_value(&"auto_attack_enabled"), false)
	assert_eq(events.size(), 3, "each toggle emits one option_changed")
	assert_eq(events[2][0], &"auto_attack_enabled")
	assert_eq(events[2][1], false)
	assert_eq(_read_saved_bool(&"fog_start_explored"), true, "explored persisted")
	assert_eq(_read_saved_bool(&"auto_attack_enabled"), false, "auto-attack persisted")
	var summary: String = page.get_summary_text()
	assert_true(summary.contains("Fog of War: Off"), "summary reflects fog off")
	assert_true(summary.contains("Map starts explored: On"), "summary reflects explored on")
	assert_true(summary.contains("Auto-attack: Off"), "summary reflects auto-attack off")
	assert_eq(page.get_option_toggle(&"fog_start_explored").button_pressed, true)
	assert_eq(page.get_option_toggle(&"auto_attack_enabled").text, "Off")
	assert_false(page.press_option(&"not_a_rule"), "unknown key rejected")
	assert_eq(events.size(), 3, "rejected key emits nothing")
	assert_eq(GameSettings.get_match_options(), {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
	} as Dictionary)
	# The already-started match keeps its Start-time snapshot.
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["options"], DEFAULT_OPTIONS, "running snapshot untouched by Game Setup edits")
	var again: Dictionary = MatchSetupState.consume()
	assert_eq(again["options"], DEFAULT_OPTIONS)
	# A fresh GameSettings load (new page/process) restores the persisted rules.
	GameSettings.load_settings(TEMP_SETTINGS_PATH)
	assert_eq(GameSettings.get_match_options(), {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
	} as Dictionary, "rules survive a reload from disk")


# --- Map size ---------------------------------------------------------------

func test_map_size_selection_updates_state_description_summary_and_persists() -> void:
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	var changes: Array[StringName] = []
	page.map_size_changed.connect(func(size_id: StringName) -> void: changes.append(size_id))
	var initial_desc: String = page.get_map_size_description_text()
	assert_true(initial_desc.contains("2 Players"), "description names current size")
	assert_true(initial_desc.contains("Capacity: up to 2 players"), "description shows capacity")
	assert_true(initial_desc.contains("Compact duel valley"), "description shows preset flavor")
	# Real mouse click selects 4P and updates description + summary.
	await _click_control(page.get_map_size_button(&"four"))
	assert_eq(MatchSetupState.get_map_size_id(), &"four", "real click selects 4P")
	assert_true(page.get_map_size_button(&"four").button_pressed)
	assert_false(page.get_map_size_button(&"duel").button_pressed)
	assert_eq(changes.size(), 1)
	assert_eq(changes[0], &"four")
	var desc: String = page.get_map_size_description_text()
	assert_true(desc.contains("4 Players"), "description names 4 Players")
	assert_true(desc.contains("Capacity: up to 4 players"), "description shows 4P capacity")
	assert_true(page.get_summary_text().contains("Map: 4 Players"), "summary updates map size")
	# Huge shows its resource multiplier too.
	assert_true(page.press_map_size(&"huge"))
	assert_eq(MatchSetupState.get_map_size_id(), &"huge")
	assert_true(page.get_map_size_button(&"huge").button_pressed)
	assert_false(page.get_map_size_button(&"four").button_pressed)
	assert_true(page.get_map_size_description_text().contains("Huge (Devasa)"))
	assert_true(page.get_map_size_description_text().contains("Resource yield ×1.5"), "huge explains yield bonus")
	assert_true(page.get_summary_text().contains("Map: Huge (Devasa)"))
	assert_eq(changes.size(), 2)
	assert_eq(changes[1], &"huge")
	assert_false(page.press_map_size(&"gigantic"), "unknown size rejected")
	assert_eq(MatchSetupState.get_map_size_id(), &"huge", "rejected size keeps selection")
	assert_eq(changes.size(), 2, "rejected size emits nothing")
	# Pending size survives a fresh page instance.
	var second: GameSetup = await _spawn_setup()
	if second == null:
		return
	assert_true(second.get_map_size_button(&"huge").button_pressed, "reopened page keeps chosen size")
	assert_true(second.get_map_size_description_text().contains("Huge (Devasa)"))
	assert_true(second.get_summary_text().contains("Map: Huge (Devasa)"))


# --- Seed -------------------------------------------------------------------

func test_seed_validation_roll_random_and_persistence() -> void:
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	var seed_input: LineEdit = page.get_seed_input()
	var events: Array[int] = []
	page.seed_changed.connect(func(seed_value: int) -> void: events.append(seed_value))
	assert_true(page.commit_seed_text("4242"), "valid seed accepted")
	assert_eq(MatchSetupState.get_map_seed(), 4242)
	assert_eq(seed_input.text, "4242", "field shows committed seed")
	assert_eq(page.get_seed_error_text(), "")
	assert_eq(events, [4242] as Array[int])
	assert_true(page.get_summary_text().contains("Seed: 4242"))
	assert_true(page.commit_seed_text(" 77 "), "whitespace trimmed")
	assert_eq(MatchSetupState.get_map_seed(), 77)
	for invalid: String in ["abc", "0", "-5", "12.5", "2147483648", "99999999999", "1e6"]:
		assert_false(page.commit_seed_text(invalid), "invalid seed '%s' rejected" % invalid)
		assert_eq(MatchSetupState.get_map_seed(), 77, "invalid seed '%s' keeps stored value" % invalid)
		assert_false(page.get_seed_error_text().is_empty(), "invalid seed '%s' shows an error" % invalid)
		assert_false(page.get_summary_text().contains(invalid), "summary never shows invalid seed")
	assert_true(page.get_seed_error_text().contains("2147483647"), "oversize message names the limit")
	# Typing again clears the error state immediately.
	seed_input.text = "9"
	seed_input.text_changed.emit("9")
	assert_eq(page.get_seed_error_text(), "", "typing clears the error")
	# Text submitted commits valid text.
	seed_input.text = "31337"
	seed_input.text_submitted.emit("31337")
	assert_eq(MatchSetupState.get_map_seed(), 31337, "text_submitted commits seed")
	assert_eq(seed_input.text, "31337")
	assert_true(page.get_summary_text().contains("Seed: 31337"))
	# Focus exit commits valid text and rejects invalid text.
	seed_input.text = "555"
	seed_input.focus_exited.emit()
	assert_eq(MatchSetupState.get_map_seed(), 555, "focus_exited commits seed")
	seed_input.text = "nope"
	seed_input.focus_exited.emit()
	assert_eq(MatchSetupState.get_map_seed(), 555, "focus_exited rejects invalid seed")
	assert_false(page.get_seed_error_text().is_empty())
	assert_false(page.get_summary_text().contains("nope"))
	# "Random" text / empty / Random button all switch back to seed 0.
	assert_true(page.commit_seed_text("Random"))
	assert_eq(MatchSetupState.get_map_seed(), 0)
	assert_eq(seed_input.text, "", "Random clears the field")
	assert_eq(seed_input.placeholder_text, "e.g. 4242")
	assert_true(page.get_summary_text().contains("Seed: Random (rolled at match start)"))
	assert_true(page.commit_seed_text("888"))
	assert_eq(MatchSetupState.get_map_seed(), 888)
	await _click_control(page.get_seed_random_button())
	assert_eq(MatchSetupState.get_map_seed(), 0, "Random button returns to seed 0")
	assert_eq(seed_input.text, "")
	assert_eq(page.get_seed_error_text(), "", "Random clears any error")
	# Roll button draws and stores a concrete positive seed within MAX_SEED.
	await _click_control(page.get_seed_roll_button())
	var rolled: int = MatchSetupState.get_map_seed()
	assert_greater(float(rolled), 0.0, "Roll stores a positive seed")
	assert_less_equal(float(rolled), float(MatchRoster.MAX_SEED), "Roll within MAX_SEED")
	assert_eq(seed_input.text, str(rolled), "Roll fills the field")
	assert_true(page.get_summary_text().contains("Seed: %d" % rolled))
	# Entering text directly does not alter the stored value until committed.
	seed_input.text = "12"
	assert_eq(MatchSetupState.get_map_seed(), rolled, "uncommitted text does not change state")
	# Seed survives a fresh page instance.
	var second: GameSetup = await _spawn_setup()
	if second == null:
		return
	assert_eq(second.get_seed_input().text, str(rolled), "reopened page restores stored seed")
	assert_eq(second.get_seed_error_text(), "")


# --- Navigation -------------------------------------------------------------

func test_back_button_escape_emit_back_and_navigate() -> void:
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	var backs: Array[int] = [0]
	var navigations: Array[String] = []
	page.back_requested.connect(func() -> void: backs[0] = int(backs[0]) + 1)
	page.navigation_requested.connect(func(scene_path: String) -> void: navigations.append(scene_path))
	var back_button: Button = page.get_back_button()
	assert_not_null(back_button)
	if back_button == null:
		return
	assert_eq(back_button.text, "Back to Nation Select")
	await _click_control(back_button)
	assert_eq(int(backs[0]), 1, "click emits back_requested")
	assert_eq(navigations.size(), 1)
	assert_eq(navigations[0], GameSetup.SCENE_NATION_SELECT, "navigates to nation select")
	assert_eq(GameSetup.SCENE_NATION_SELECT, "res://scenes/menus/nation_select.tscn")
	assert_true(page.is_inside_tree(), "navigation disabled keeps the page loaded")
	await _push_key(KEY_ESCAPE)
	assert_eq(int(backs[0]), 2, "Escape triggers back")
	assert_eq(navigations.size(), 2)
	assert_eq(navigations[1], GameSetup.SCENE_NATION_SELECT)
	assert_true(page.press_back())
	assert_eq(int(backs[0]), 3, "API back emits too")
