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
	"starting_age_id": "age.outpost",
}
const RULE_TOGGLE_KEYS: Array[StringName] = [
	&"fog_of_war_enabled", &"fog_start_explored", &"auto_attack_enabled",
]
const DEFAULT_STARTING_AGE_LABELS: Dictionary = {
	&"age.outpost": "Outpost Age", &"age.feudal": "Feudal Age",
	&"age.castle": "Castle Age", &"age.imperial": "Imperial Age",
}

const BASE_SIZE: Vector2i = Vector2i(1600, 900)

var _saved_root_size: Vector2i = BASE_SIZE
var _saved_scale_size: Vector2i = BASE_SIZE
var _saved_scale_mode: int = 0
var _saved_scale_aspect: int = 0
var _saved_scale_stretch: int = 0


func before_each() -> void:
	var root: Window = get_scene_tree().root
	_saved_root_size = root.size
	_saved_scale_size = root.content_scale_size
	_saved_scale_mode = int(root.content_scale_mode)
	_saved_scale_aspect = int(root.content_scale_aspect)
	_saved_scale_stretch = int(root.content_scale_stretch)
	_reset_root_to_project_base(root)
	MatchSetupState.reset()
	_delete_temp_settings()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)


func after_each() -> void:
	var root: Window = get_scene_tree().root
	root.size = _saved_root_size
	_reset_root_to_project_base(root)
	if _saved_scale_size != Vector2i.ZERO:
		root.content_scale_size = _saved_scale_size
		root.content_scale_mode = _saved_scale_mode as Window.ContentScaleMode
		root.content_scale_aspect = _saved_scale_aspect as Window.ContentScaleAspect
		root.content_scale_stretch = _saved_scale_stretch as Window.ContentScaleStretch
	MatchSetupState.reset()
	GameSettings.set_save_path_override("")
	_delete_temp_settings()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


## Restores the project's authored 1600x900 canvas_items/expand stretch state so
## tests pass even when an earlier suite leaked a custom content_scale_size.
func _reset_root_to_project_base(root: Window) -> void:
	root.content_scale_size = BASE_SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL


func _delete_temp_settings() -> void:
	if FileAccess.file_exists(TEMP_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SETTINGS_PATH))


# --- Helpers ----------------------------------------------------------------

func _spawn_setup(viewport: Vector2i = Vector2i(1600, 900)) -> GameSetup:
	await cleanup_root_nodes()
	var tree: SceneTree = get_scene_tree()
	_reset_root_to_project_base(tree.root)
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


func _read_saved_string(key: StringName) -> String:
	var config := ConfigFile.new()
	var error: Error = config.load(TEMP_SETTINGS_PATH)
	assert_eq(error, OK, "settings file exists after save")
	return String(config.get_value(&"settings", String(key), ""))


# --- Scene content ----------------------------------------------------------

func test_scene_builds_rules_map_sizes_seed_and_summary() -> void:
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	var screen_text: String = _collect_text(page)
	for text: String in [
		"Game Setup", "MATCH RULES", "BATTLEFIELD", "MATCH SUMMARY",
		"Fog of War", "Map starts explored", "Auto-attack",
		"Starting Age", "Begin the match in this age.",
		"Outpost Age", "Feudal Age", "Castle Age", "Imperial Age",
		"Hide areas outside your vision; explored ground stays dimmed.",
		"Reveal the whole map at start (enemies still need vision). Applies while Fog of War is on.",
		"Idle soldiers engage enemy units within vision.",
		"Map size", "Map seed", "Back to Nation Select", "PRE-MATCH ONLY",
	]:
		assert_true(screen_text.contains(text), "Game Setup exposes '%s'" % text)
	var option_keys: Array[StringName] = page.get_option_keys()
	assert_eq(option_keys, RULE_TOGGLE_KEYS, "one toggle per boolean setup-only rule")
	for key: StringName in RULE_TOGGLE_KEYS:
		assert_true(GameSettings.MATCH_OPTION_KEYS.has(key), "MATCH_OPTION_KEYS lists %s" % String(key))
	assert_true(GameSettings.MATCH_OPTION_KEYS.has(&"starting_age_id"), "MATCH_OPTION_KEYS lists starting_age_id")
	assert_eq(GameSettings.MATCH_OPTION_KEYS.size(), option_keys.size() + 1, "three toggles + starting age")
	# Starting Age selector row: 4 age buttons, default Outpost selected.
	assert_not_null(page.find_child("Row_starting_age_id", true, false), "starting age row card exists")
	assert_not_null(page.find_child("StartingAgeRow", true, false), "starting age chips row exists")
	assert_eq(page.get_starting_age_ids(), GameSettings.STARTING_AGE_IDS, "offers every valid starting age id")
	var age_buttons: Dictionary = page.get_starting_age_buttons()
	assert_eq(age_buttons.size(), 4, "four starting age buttons")
	assert_eq(page.get_starting_age_id(), &"age.outpost", "default starting age id is Outpost")
	for age_id: StringName in GameSettings.STARTING_AGE_IDS:
		var age_button: Button = page.get_starting_age_button(age_id)
		assert_not_null(age_button, "starting age button %s exists" % String(age_id))
		if age_button == null:
			continue
		assert_true(age_button.is_visible_in_tree())
		assert_true(age_button.toggle_mode)
		assert_eq(age_button.text, String(DEFAULT_STARTING_AGE_LABELS[age_id]), "label for %s" % String(age_id))
		assert_eq(age_button.button_pressed, age_id == &"age.outpost", "only Outpost selected by default")
		var suffix: String = String(age_id).get_slice(".", 1)
		assert_eq(page.find_child("StartingAge_%s" % suffix, true, false), age_button,
			"named starting age button %s exists" % suffix)
	assert_null(page.get_starting_age_button(&"age.bronze"), "unknown starting age returns null")
	for key: StringName in RULE_TOGGLE_KEYS:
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
		assert_eq(seed_input.placeholder_text, "Random")
		assert_eq(seed_input.max_length, 10)
	assert_eq(page.get_seed_error_text(), "", "no seed error initially")
	assert_eq(page.get_map_type_name_text(), MatchSetupState.get_map_type_label(), "map type card shows current label")
	assert_eq(page.get_map_type_button().text, "Select Map", "map type card has select button")
	assert_not_null(page.get_map_type_preview(), "map type card has procedural preview")
	var summary: String = page.get_summary_text()
	assert_true(summary.contains("Map Type: %s" % MatchSetupState.get_map_type_label()), "summary shows map type")
	assert_true(summary.contains("Map: 2 Players"), "summary shows map size")
	assert_true(summary.contains("Seed: Random (rolled at match start)"), "summary shows random seed")
	assert_true(summary.contains("Fog of War: On"), "summary shows fog")
	assert_true(summary.contains("Map starts explored: Off"), "summary shows explored")
	assert_true(summary.contains("Auto-attack: On"), "summary shows auto-attack")
	assert_true(summary.contains("Starting Age: Outpost Age"), "summary shows starting age")


# --- Starting Age selector --------------------------------------------------

func test_starting_age_selector_persists_emits_refreshes_and_stays_frozen() -> void:
	# Snapshot a running match first: page edits must not alter it.
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 321, &"duel", DEFAULT_OPTIONS)
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	var events: Array = []
	page.option_changed.connect(func(key: StringName, value: Variant) -> void:
		events.append([key, value])
	)
	# Real mouse click on Feudal Age selects it.
	await _click_control(page.get_starting_age_button(&"age.feudal"))
	assert_eq(page.get_starting_age_id(), &"age.feudal", "click selects Feudal Age")
	assert_eq(GameSettings.get_starting_age_id(), &"age.feudal")
	assert_eq(GameSettings.get_value(&"starting_age_id"), "age.feudal", "stored as String id")
	var feudal_button: Button = page.get_starting_age_button(&"age.feudal")
	assert_true(feudal_button.button_pressed, "Feudal chip highlighted")
	assert_eq(feudal_button.text, "Feudal Age")
	assert_false(page.get_starting_age_button(&"age.outpost").button_pressed, "Outpost highlight cleared")
	assert_eq(_read_saved_string(&"starting_age_id"), "age.feudal", "starting age change persisted to disk")
	assert_eq(events.size(), 1, "one option_changed emitted")
	assert_eq(events[0][0], &"starting_age_id")
	assert_eq(String(events[0][1]), "age.feudal")
	assert_true(page.get_summary_text().contains("Starting Age: Feudal Age"), "summary reflects Feudal Age")
	# Public API cycles through Castle / Imperial / back to Outpost.
	assert_true(page.press_starting_age(&"age.castle"))
	assert_eq(page.get_starting_age_id(), &"age.castle")
	assert_true(page.get_starting_age_button(&"age.castle").button_pressed)
	assert_false(feudal_button.button_pressed)
	assert_eq(_read_saved_string(&"starting_age_id"), "age.castle")
	assert_true(page.get_summary_text().contains("Starting Age: Castle Age"))
	assert_true(page.press_starting_age(&"age.imperial"))
	assert_true(page.get_starting_age_button(&"age.imperial").button_pressed)
	assert_true(page.get_summary_text().contains("Starting Age: Imperial Age"))
	assert_eq(events.size(), 3, "each selection emits one option_changed")
	assert_eq(String(events[2][1]), "age.imperial")
	assert_true(page.press_starting_age(&"age.outpost"))
	assert_eq(page.get_starting_age_id(), &"age.outpost")
	assert_true(page.get_starting_age_button(&"age.outpost").button_pressed)
	assert_true(page.get_summary_text().contains("Starting Age: Outpost Age"))
	# Unknown ids are rejected and never write settings or emit.
	assert_false(page.press_starting_age(&"age.bronze"), "unknown age rejected")
	assert_eq(page.get_starting_age_id(), &"age.outpost", "rejected age keeps selection")
	assert_eq(events.size(), 4, "rejected age emits nothing")
	assert_true(page.press_starting_age(&"age.imperial"))
	# The already-started match keeps its Start-time snapshot.
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["options"], DEFAULT_OPTIONS, "running snapshot untouched by Game Setup starting age edits")
	assert_eq(MatchSetupState.consume()["options"], DEFAULT_OPTIONS)
	# A fresh page instance restores the persisted selection.
	var second: GameSetup = await _spawn_setup()
	if second == null:
		return
	assert_eq(second.get_starting_age_id(), &"age.imperial", "reopened page reads persisted starting age")
	assert_true(second.get_starting_age_button(&"age.imperial").button_pressed, "reopened page highlights persisted age")
	assert_false(second.get_starting_age_button(&"age.outpost").button_pressed)
	assert_true(second.get_summary_text().contains("Starting Age: Imperial Age"))
	# A fresh GameSettings load (new process) restores the persisted value too.
	GameSettings.load_settings(TEMP_SETTINGS_PATH)
	assert_eq(GameSettings.get_starting_age_id(), &"age.imperial", "starting age survives a reload from disk")
	assert_eq(GameSettings.get_match_options().get("starting_age_id"), "age.imperial")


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
		"starting_age_id": "age.outpost",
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
		"starting_age_id": "age.outpost",
	} as Dictionary, "rules survive a reload from disk")


# --- Map size ---------------------------------------------------------------

func test_map_size_selection_updates_state_description_summary_and_persists() -> void:
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	var changes: Array[StringName] = []
	page.map_size_changed.connect(func(size_id: StringName) -> void: changes.append(size_id))
	var initial_desc: String = page.get_map_size_description_text()
	var duel_preset: Dictionary = MapSizePreset.get_preset(&"duel")
	assert_true(initial_desc.contains(MapSizePreset.get_label(&"duel")), "description names current size")
	assert_true(initial_desc.contains("Capacity: up to %d players" % MapSizePreset.get_capacity(&"duel")), "description shows capacity")
	assert_true(initial_desc.contains(String(duel_preset.get("description", ""))), "description shows preset flavor")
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
	var huge_preset: Dictionary = MapSizePreset.get_preset(&"huge")
	var huge_desc: String = page.get_map_size_description_text()
	assert_true(huge_desc.contains(MapSizePreset.get_label(&"huge")), "huge description names the size")
	assert_true(huge_desc.contains(String(huge_preset.get("description", ""))), "huge description shows preset flavor")
	var huge_multiplier: float = float(huge_preset.get("resource_multiplier", 1.0))
	assert_greater(huge_multiplier, 1.0, "huge preset has a resource bonus")
	assert_true(huge_desc.contains("Resource yield ×%.1f" % huge_multiplier), "huge explains yield bonus")
	assert_true(page.get_summary_text().contains("Map: %s" % MapSizePreset.get_label(&"huge")))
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
	assert_true(second.get_map_size_description_text().contains(MapSizePreset.get_label(&"huge")))
	assert_true(second.get_summary_text().contains("Map: %s" % MapSizePreset.get_label(&"huge")))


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
	var invalid_seeds: Dictionary = {
		"abc": "whole number", "12.5": "whole number", "1e6": "whole number",
		"0": "1 or more", "-5": "1 or more",
		"2147483648": "2147483647", "99999999999": "2147483647",
	}
	for invalid: String in invalid_seeds.keys():
		assert_false(page.commit_seed_text(invalid), "invalid seed '%s' rejected" % invalid)
		assert_eq(MatchSetupState.get_map_seed(), 77, "invalid seed '%s' keeps stored value" % invalid)
		assert_true(page.get_seed_error_text().contains(String(invalid_seeds[invalid])),
			"invalid seed '%s' shows reason '%s' (got '%s')" % [invalid, String(invalid_seeds[invalid]), page.get_seed_error_text()])
		assert_false(page.get_summary_text().contains(invalid), "summary never shows invalid seed")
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
	assert_eq(seed_input.placeholder_text, "Random")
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


# --- Shared pending setup ---------------------------------------------------

func test_nation_select_and_game_setup_share_pending_setup() -> void:
	var page: GameSetup = await _spawn_setup()
	if page == null:
		return
	assert_true(page.press_option(&"fog_of_war_enabled"), "fog default On -> Off")
	assert_true(page.press_option(&"fog_start_explored"), "explored default Off -> On")
	assert_true(page.press_starting_age(&"age.castle"), "starting age set to Castle")
	assert_true(page.press_map_size(&"six"))
	assert_true(page.commit_seed_text("24680"))
	await cleanup_root_nodes()
	var packed: PackedScene = load(SCENE_SELECT) as PackedScene
	assert_not_null(packed, "nation_select.tscn must load")
	if packed == null:
		return
	var select: NationSelect = packed.instantiate() as NationSelect
	select.navigation_enabled = false
	add_root_node(select)
	await wait_physics_frames(3)
	await get_scene_tree().process_frame
	var six_chip: Button = select.get_map_size_button(&"six")
	assert_not_null(six_chip)
	if six_chip != null:
		assert_true(six_chip.button_pressed, "nation select mirrors Game Setup map size")
	assert_eq(select.get_seed_input().text, "24680", "nation select mirrors Game Setup seed")
	var summary: String = select.get_setup_summary_text()
	assert_true(summary.contains("Fog of War: Off"), "summary mirrors fog off")
	assert_true(summary.contains("Explored start: On"), "summary mirrors explored on")
	assert_true(summary.contains("Auto-attack: On"), "summary mirrors auto-attack on")
	assert_true(summary.contains("Starting Age: Castle Age"), "summary mirrors starting age")
	# Edit from the nation select header, then reopen Game Setup and verify mirror.
	assert_true(select.press_map_size(&"eight"))
	assert_true(select.commit_seed_text("1357"))
	GameSettings.set_value(&"auto_attack_enabled", false)
	var reopened: GameSetup = await _spawn_setup()
	if reopened == null:
		return
	assert_true(reopened.get_map_size_button(&"eight").button_pressed, "Game Setup mirrors nation select map size")
	assert_eq(reopened.get_seed_input().text, "1357", "Game Setup mirrors nation select seed")
	assert_eq(reopened.get_option_toggle(&"auto_attack_enabled").button_pressed, false, "Game Setup mirrors auto-attack")
	assert_eq(reopened.get_option_toggle(&"auto_attack_enabled").text, "Off")
	assert_eq(reopened.get_starting_age_id(), &"age.castle", "Game Setup mirrors starting age")
	assert_true(reopened.get_starting_age_button(&"age.castle").button_pressed)
	# Starting from nation select snapshots the shared pending setup.
	await cleanup_root_nodes()
	var starter: NationSelect = packed.instantiate() as NationSelect
	starter.navigation_enabled = false
	add_root_node(starter)
	await wait_physics_frames(3)
	assert_true(starter.press_start())
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["map_size_id"], &"eight", "Start carries Game Setup map size")
	assert_eq(int(consumed["seed"]), 1357, "Start carries Game Setup seed")
	assert_eq(consumed["options"], {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
		"starting_age_id": "age.castle",
	} as Dictionary, "Start snapshots Game Setup match rules and starting age")


# --- Layout -----------------------------------------------------------------

func _assert_layout_clean(viewport: Vector2i) -> void:
	var page: GameSetup = await _spawn_setup(viewport)
	if page == null:
		return
	var tag: String = "%dx%d" % [viewport.x, viewport.y]
	var tree: SceneTree = get_scene_tree()
	var stretch: Vector2 = tree.root.get_final_transform().get_scale()
	assert_almost_eq(stretch.x, float(viewport.x) / 1600.0, 0.02, "%s horizontal pixel scale" % tag)
	assert_almost_eq(stretch.y, float(viewport.y) / 900.0, 0.02, "%s vertical pixel scale" % tag)
	var viewport_rect := Rect2(Vector2.ZERO, page.size)
	assert_eq(page.size, Vector2(1600.0, 900.0), "%s logical canvas stays 1600x900" % tag)
	var physical_rect := Rect2(Vector2.ZERO, Vector2(viewport))
	var rules_card: Control = page.get_node(^"PageMargin/Page/Body/LeftColumn/RulesCard") as Control
	var map_type_card: Control = page.get_node(^"PageMargin/Page/Body/LeftColumn/MapTypeCard") as Control
	var battlefield_card: Control = page.get_node(^"PageMargin/Page/Body/RightColumn/BattlefieldCard") as Control
	var summary_card: Control = page.get_node(^"PageMargin/Page/Body/RightColumn/SummaryCard") as Control
	var footer: Control = page.get_node(^"PageMargin/Page/Footer") as Control
	for card: Control in [rules_card, map_type_card, battlefield_card, summary_card, footer]:
		assert_not_null(card)
		if card == null:
			return
		var rect: Rect2 = card.get_global_rect()
		assert_true(_rect_inside(rect, viewport_rect), "%s %s inside viewport %s" % [tag, card.name, str(rect)])
		assert_true(physical_rect.grow(1.0).encloses(Rect2(rect.position * stretch, rect.size * stretch)),
			"%s %s fits physical window" % [tag, card.name])
	assert_false(rules_card.get_global_rect().intersects(map_type_card.get_global_rect()),
		"%s rules/map type cards do not overlap" % tag)
	assert_false(rules_card.get_global_rect().intersects(battlefield_card.get_global_rect()),
		"%s rules/battlefield cards do not overlap" % tag)
	assert_false(map_type_card.get_global_rect().intersects(battlefield_card.get_global_rect()),
		"%s map type/battlefield cards do not overlap" % tag)
	assert_false(battlefield_card.get_global_rect().intersects(summary_card.get_global_rect()),
		"%s battlefield/summary cards do not overlap" % tag)
	assert_false(rules_card.get_global_rect().intersects(summary_card.get_global_rect()),
		"%s rules/summary cards do not overlap" % tag)
	assert_true(rules_card.get_global_rect().end.y <= footer.get_global_rect().position.y + 0.5,
		"%s rules card stays above footer" % tag)
	assert_true(map_type_card.get_global_rect().end.y <= footer.get_global_rect().position.y + 0.5,
		"%s map type card stays above footer" % tag)
	for card_control: Control in [rules_card, map_type_card, battlefield_card, summary_card]:
		var card_bottom: float = card_control.get_global_rect().end.y
		var min_card_height: float = card_control.get_combined_minimum_size().y
		assert_true(card_control.get_global_rect().size.y + 1.5 >= min_card_height,
			"%s %s height %.1f >= min %.1f" % [tag, card_control.name, card_control.get_global_rect().size.y, min_card_height])
		assert_true(card_bottom <= footer.get_global_rect().position.y + 0.5,
			"%s %s stays above footer" % [tag, card_control.name])
	assert_true(summary_card.get_global_rect().end.y <= footer.get_global_rect().position.y + 0.5,
		"%s summary card stays above footer" % tag)
	var footer_hint: Control = page.get_node(^"PageMargin/Page/Footer/FooterHint") as Control
	var back_button: Button = page.get_back_button()
	if footer_hint != null and back_button != null:
		assert_false(footer_hint.get_global_rect().intersects(back_button.get_global_rect()),
			"%s footer hint does not overlap Back button" % tag)
	var controls: Array[Control] = []
	for key: StringName in page.get_option_keys():
		controls.append(page.get_option_toggle(key))
	for age_id: StringName in GameSettings.STARTING_AGE_IDS:
		controls.append(page.get_starting_age_button(age_id))
	for size_id: StringName in MapSizePreset.all_ids():
		controls.append(page.get_map_size_button(size_id))
	controls.append(page.get_seed_input())
	controls.append(page.get_seed_random_button())
	controls.append(page.get_seed_roll_button())
	controls.append(page.get_map_type_button())
	controls.append(back_button)
	controls.append(page.get_node(^"%SeedErrorLabel") as Control)
	controls.append(page.get_node(^"%SummaryLabel") as Control)
	var rects: Array[Rect2] = []
	for control: Control in controls:
		assert_not_null(control, "%s interactive control exists" % tag)
		if control == null:
			continue
		assert_true(control.is_visible_in_tree(), "%s control %s visible" % [tag, control.name])
		var rect: Rect2 = control.get_global_rect()
		assert_true(_rect_inside(rect, viewport_rect), "%s control %s inside viewport %s" % [tag, control.name, str(rect)])
		assert_true(physical_rect.grow(1.0).encloses(Rect2(rect.position * stretch, rect.size * stretch)),
			"%s control %s fits physical window" % [tag, control.name])
		var min_size: Vector2 = control.get_minimum_size()
		assert_true(rect.size.x + 1.5 >= min_size.x,
			"%s control %s width %.1f < min %.1f" % [tag, control.name, rect.size.x, min_size.x])
		if control is Button or control is LineEdit:
			assert_true(rect.size.y + 1.5 >= min_size.y,
				"%s control %s height %.1f < min %.1f" % [tag, control.name, rect.size.y, min_size.y])
		for other: Rect2 in rects:
			assert_false(rect.intersects(other), "%s control %s overlaps another control" % [tag, control.name])
		rects.append(rect)
	# Every label inside the cards stays within its card and shows all wrapped lines.
	for card: Control in [rules_card, map_type_card, battlefield_card, summary_card]:
		var card_rect: Rect2 = card.get_global_rect()
		for child: Node in _descendants(card):
			if child is Label and (child as Label).is_visible_in_tree():
				var label: Label = child as Label
				var lrect: Rect2 = label.get_global_rect()
				assert_true(_rect_inside(lrect, card_rect),
					"%s label '%s' inside %s" % [tag, label.text.left(32), card.name])
				var lmin: Vector2 = label.get_minimum_size()
				assert_true(lrect.size.x + 1.5 >= lmin.x,
					"%s label '%s' width %.1f < min %.1f" % [tag, label.text.left(24), lrect.size.x, lmin.x])
				assert_true(lrect.size.y + 1.5 >= lmin.y,
					"%s label '%s' height %.1f < min %.1f" % [tag, label.text.left(24), lrect.size.y, lmin.y])
				if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
					assert_true(label.get_visible_line_count() >= label.get_line_count(),
						"%s label '%s' shows %d of %d wrapped lines" % [
							tag, label.text.left(24), label.get_visible_line_count(), label.get_line_count(),
						])


func test_layout_fits_at_1600x900_and_1280x720_without_clipping() -> void:
	var fit_1600: Dictionary = GameSetup.compute_canvas_fit(Vector2(1600.0, 900.0))
	assert_almost_eq(float(fit_1600["scale"]), 1.0, 0.0001)
	assert_eq(fit_1600["origin"], Vector2.ZERO)
	var fit_1280: Dictionary = GameSetup.compute_canvas_fit(Vector2(1280.0, 720.0))
	assert_almost_eq(float(fit_1280["scale"]), 0.8, 0.0001)
	assert_eq(fit_1280["origin"], Vector2.ZERO)
	await _assert_layout_clean(Vector2i(1600, 900))
	await _assert_layout_clean(Vector2i(1280, 720))
