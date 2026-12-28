extends "res://tests/framework/test_case.gd"
## Unit tests for the HelpOverlay codex: data-driven sections, live InputMap
## controls, abilities, keyboard navigation, search, layout and side effects.

const OVERLAY_PATH: String = "res://scenes/ui/help_overlay.tscn"
const REQUIRED_SECTIONS: Array[StringName] = [
	&"start", &"controls", &"economy", &"ages", &"counters", &"heroes", &"map", &"victory",
]
const HERO_SKILL_IDS: Array[StringName] = [
	&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue",
	&"ability.dawn_benediction", &"ability.sandstorm", &"ability.iron_oath", &"ability.hawkeye_volley",
]
const TURKISH_CHARACTERS: String = "çğıöşüÇĞİÖŞÜ"
const TEMP_SETTINGS_PATH: String = "user://test_help_overlay_settings.cfg"


func before_each() -> void:
	_delete_temp_settings()
	GameSettings.load_settings("user://__missing_help_overlay_test.cfg")
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)
	KeyBindingService.reset_action(&"toggle_help")
	_set_window_size(Vector2i(1600, 900))


func after_each() -> void:
	KeyBindingService.reset_action(&"toggle_help")
	GameSettings.set_save_path_override("")
	_delete_temp_settings()
	_set_window_size(Vector2i(1600, 900))


func _key_event(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.pressed = true
	return event


func _delete_temp_settings() -> void:
	if FileAccess.file_exists(TEMP_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SETTINGS_PATH))


func _set_window_size(target: Vector2i) -> void:
	var window: Window = get_scene_tree().root
	if window.size != target:
		window.size = target


func _wait_frames(count: int) -> void:
	for _index: int in range(maxi(count, 0)):
		await get_scene_tree().process_frame


func _spawn_overlay() -> HelpOverlay:
	var packed: PackedScene = load(OVERLAY_PATH) as PackedScene
	assert_not_null(packed, "help_overlay.tscn loads")
	if packed == null:
		return null
	var overlay: HelpOverlay = packed.instantiate() as HelpOverlay
	add_root_node(overlay)
	await wait_physics_frames(2)
	return overlay


func test_victory_help_copy_states_unlimited_matches() -> void:
	var section: Dictionary = HelpContentSections.build(&"victory")
	var labels: Array[String] = []
	var details: Array[String] = []
	for raw_card: Variant in section.get("cards", []) as Array:
		for raw_row: Variant in (raw_card as Dictionary).get("rows", []) as Array:
			var row: Dictionary = raw_row as Dictionary
			labels.append(String(row.get("label", "")))
			details.append(String(row.get("detail", "")))
	var joined: String = "\n".join(details)
	assert_true(labels.has("Unlimited matches"), "unlimited match row present")
	assert_true(joined.contains("no sudden death"), "copy states no sudden death")
	assert_true(joined.contains("Only combat elimination"), "copy states combat-only victory")
	assert_true(joined.contains("no time limit"), "copy states matches have no time limit")
	assert_true(joined.contains("elapsed time only"), "copy states HUD shows elapsed only")
	assert_false("\n".join(labels).contains("Time limit"), "old time-limit row removed")
	assert_false(joined.contains("When the time limit expires"), "old timer win wording removed")


func _collect_text(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for child: Node in node.get_children():
		_collect_text(child, out)


func _rendered_text(overlay: HelpOverlay) -> String:
	var texts: Array[String] = []
	_collect_text(overlay, texts)
	return "\n".join(texts)


func _push_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)


func _push_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)


func _find_row(rows: Array[Dictionary], label: String) -> Dictionary:
	for row: Dictionary in rows:
		if String(row.get("label", "")) == label:
			return row
	return {}


func _collect_section_strings(value: Variant, out: Array[String]) -> void:
	if value is String:
		out.append(value as String)
	elif value is StringName:
		out.append(String(value))
	elif value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			_collect_section_strings(key, out)
			_collect_section_strings((value as Dictionary)[key], out)
	elif value is Array:
		for item: Variant in value as Array:
			_collect_section_strings(item, out)


func _section_strings(section: Dictionary) -> Array[String]:
	var out: Array[String] = []
	_collect_section_strings(section, out)
	return out


# ---------------------------------------------------------------------------
# Data-driven build
# ---------------------------------------------------------------------------

func test_overlay_builds_from_data_with_all_required_sections() -> void:
	var overlay: HelpOverlay = await _spawn_overlay()
	if overlay == null:
		return
	assert_false(overlay.is_open(), "overlay starts closed")
	assert_false(overlay.visible, "CanvasLayer hidden initially")
	overlay.open()
	await _wait_frames(1)
	assert_true(overlay.is_open(), "open sets is_open")
	assert_true(overlay.visible, "CanvasLayer visible")
	assert_eq(overlay.get_active_section(), &"start", "opens on Start Here")
	assert_eq(overlay.get_section_ids(), REQUIRED_SECTIONS as Array[StringName], "all eight codex sections exist")
	var sections: Array[Dictionary] = overlay.get_sections()
	assert_eq(sections.size(), REQUIRED_SECTIONS.size(), "sections built from data")
	for section: Dictionary in sections:
		var section_id: StringName = section.get("id", &"") as StringName
		assert_true(bool(section.get("title", "") != ""), "%s has a title" % String(section_id))
		assert_true((section.get("cards", []) as Array).size() > 0, "%s has cards" % String(section_id))
		var nav_button: Button = overlay.get_section_button(section_id)
		assert_not_null(nav_button, "nav button exists for %s" % String(section_id))
		if nav_button != null:
			assert_eq(nav_button.text, String(section.get("title", "")), "nav label matches title")
			assert_true(nav_button.focus_mode != Control.FOCUS_NONE, "nav button is keyboard focusable")
			nav_button.pressed.emit()
			await _wait_frames(1)
			assert_eq(overlay.get_active_section(), section_id, "nav press selects %s" % String(section_id))
			assert_eq(overlay.get_visible_card_titles().size(), (section.get("cards", []) as Array).size(), "all cards render for %s" % String(section_id))
			var section_title: Label = overlay.get_node(^"%SectionTitle") as Label
			assert_eq(section_title.text, String(section.get("title", "")), "header shows section title")
			var body: Control = overlay.get_node(^"%SectionBody") as Control
			assert_true(body.get_child_count() > 0, "section body has rendered cards")

	# Content is data-driven: real names from data/ages, data/abilities, data/nations and sites.
	overlay.select_section(&"ages")
	await _wait_frames(1)
	var ages_text: String = _rendered_text(overlay)
	var feudal_def: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.feudal")
	var feudal_cost_text: String = HelpContentBuilder.format_cost(feudal_def.get_advance_cost()) if feudal_def != null else ""
	for expected: String in ["Outpost Age", "Feudal Age", "Castle Age", "Imperial Age", "Agriculture", "Castle Engineering", feudal_cost_text, "Barracks"]:
		if expected.is_empty():
			continue
		assert_true(ages_text.contains(expected), "Ages & Research shows data value '%s'" % expected)
	overlay.select_section(&"heroes")
	await _wait_frames(1)
	var heroes_text: String = _rendered_text(overlay)
	for expected: String in [
		"Warhorse", "Mend Allies", "Call Retinue", "Dawn Benediction", "Sandstorm", "Iron Oath",
		"Hawkeye Volley", "Aurelith Dawnmarshal", "Dunescar Sandblade", "Ironvale Warden",
		"Thornwood Huntmaster", "150 gold · 100 food", "Healing Aura", "Rally Cry", "Poison Cloud",
	]:
		assert_true(heroes_text.contains(expected), "Heroes & Abilities shows '%s'" % expected)
	overlay.select_section(&"map")
	await _wait_frames(1)
	var map_text: String = _rendered_text(overlay)
	for expected: String in ["Fog of War", "Mountains", "Hills", "Water & fords", "Walls & gates", "Crossroads", "River Ford", "Old Watch"]:
		assert_true(map_text.contains(expected), "Map & Terrain shows '%s'" % expected)
	overlay.select_section(&"counters")
	await _wait_frames(1)
	var counters_text: String = _rendered_text(overlay)
	for expected: String in ["Spearmen beat Cavalry", "Cavalry beat Ranged", "Cavalry beat Siege", "Archers beat Light Infantry", "Crossbows beat Armored Infantry", "Siege beats Fortifications", "×1.50 damage", "Fortified"]:
		assert_true(counters_text.contains(expected), "Counters shows '%s'" % expected)
	overlay.select_section(&"economy")
	await _wait_frames(1)
	var economy_text: String = _rendered_text(overlay)
	for expected: String in ["Sheep: slaughter", "Sheep: carry", "Farmer", "Lumberjack", "Scholar", "Farm", "Field", "Market"]:
		assert_true(economy_text.contains(expected), "Economy shows '%s'" % expected)
	overlay.close()


func test_controls_reflect_live_input_map_and_rebinds() -> void:
	var overlay: HelpOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open(&"controls")
	await _wait_frames(1)
	var rows: Array[Dictionary] = []
	for group: Dictionary in overlay.get_section(&"controls").get("cards", []) as Array:
		for row: Dictionary in (group as Dictionary).get("rows", []) as Array:
			rows.append(row as Dictionary)
	var hero_mode_row: Dictionary = _find_row(rows, "Toggle hero mode")
	var carry_row: Dictionary = _find_row(rows, "Carry sheep (modifier)")
	var log_row: Dictionary = _find_row(rows, "Combat log")
	var help_row: Dictionary = _find_row(rows, "Help Codex")
	var mount_row: Dictionary = _find_row(rows, "Hero skills 1 to 4")
	assert_false(hero_mode_row.is_empty(), "hero mode row exists")
	assert_false(carry_row.is_empty(), "carry sheep row exists")
	assert_false(log_row.is_empty(), "combat log row exists")
	assert_false(help_row.is_empty(), "help row exists")
	assert_false(mount_row.is_empty(), "hero skills row exists")
	if not hero_mode_row.is_empty():
		assert_eq(hero_mode_row.get("keys", []) as Array, HelpContentBuilder.get_action_keys(&"toggle_hero_mode") as Array, "hero mode keys match InputMap")
		assert_true((hero_mode_row.get("keys", []) as Array).has("T"), "T is shown for hero mode")
		assert_true(String(hero_mode_row.get("detail", "")).contains("Esc"), "hero mode row mentions Esc")
	if not carry_row.is_empty():
		assert_eq(carry_row.get("keys", []) as Array, HelpContentBuilder.get_action_keys(&"carry_sheep") as Array, "carry modifier keys match InputMap")
		assert_true((carry_row.get("keys", []) as Array).has("Ctrl"), "Ctrl is shown as the carry modifier")
		assert_true(String(carry_row.get("detail", "")).contains("right-click"), "carry row mentions right-click")
	if not log_row.is_empty():
		assert_true((log_row.get("keys", []) as Array).has("L"), "L is shown for the combat log")
	if not help_row.is_empty():
		assert_true((help_row.get("keys", []) as Array).has("F1"), "F1 is shown for Help")
	if not mount_row.is_empty():
		var skill_keys: Array = mount_row.get("keys", []) as Array
		for key: String in ["1", "2", "3", "4"]:
			assert_true(skill_keys.has(key), "hero skill key %s is shown" % key)
	var groups: Array[Dictionary] = overlay.get_section(&"controls").get("cards", []) as Array
	assert_eq(groups.size(), 4, "four control groups")
	var text: String = _rendered_text(overlay)
	for expected: String in ["CAMERA", "SELECTION & ORDERS", "HERO MODE", "MATCH & HUD", "Right Click", "Left Click", "Carry sheep (modifier)", "Help Codex", "Combat log"]:
		assert_true(text.contains(expected), "controls section renders '%s'" % expected)

	# Rebinding through KeyBindingService updates every generated Help reference
	# the next time the codex opens (Controls row, footer and match-flow copy).
	assert_true(KeyBindingService.has_action(&"toggle_help"), "KeyBindingService manages toggle_help")
	var rebind_result: Dictionary = KeyBindingService.rebind(&"toggle_help", _key_event(KEY_F9))
	assert_true(bool(rebind_result.get("ok", false)), "toggle_help rebinds to F9: %s" % str(rebind_result))
	assert_eq(KeyBindingService.get_bound_keys(&"toggle_help"), ["F9"] as Array[String])
	overlay.close()
	overlay.open(&"controls")
	await _wait_frames(1)
	var rebound_rows: Array[Dictionary] = []
	for card: Dictionary in overlay.get_section(&"controls").get("cards", []) as Array:
		for row: Dictionary in (card as Dictionary).get("rows", []) as Array:
			rebound_rows.append(row as Dictionary)
	var rebound_help: Dictionary = _find_row(rebound_rows, "Help Codex")
	assert_eq(rebound_help.get("keys", []) as Array, ["F9"] as Array, "rebound Help key appears in Controls")
	var footer: Label = overlay.get_node(^"%FooterHintLabel") as Label
	assert_true(footer.text.contains("F9"), "footer hint reflects rebound Help key")
	assert_false(footer.text.contains("F1"), "old Help key is gone from the footer")
	assert_true(_rendered_text(overlay).contains("F9"), "rendered key chip reflects rebound Help key")
	overlay.select_section(&"victory")
	await _wait_frames(1)
	var victory_rows: Array[Dictionary] = []
	for card: Dictionary in overlay.get_section(&"victory").get("cards", []) as Array:
		for row: Dictionary in (card as Dictionary).get("rows", []) as Array:
			victory_rows.append(row as Dictionary)
	var help_flow_row: Dictionary = _find_row(victory_rows, "Help during a match")
	assert_false(help_flow_row.is_empty(), "match-flow help row exists")
	if not help_flow_row.is_empty():
		assert_true(String(help_flow_row.get("detail", "")).contains("F9"), "match-flow help copy uses the rebound key")
	assert_eq(help_flow_row.get("keys", []) as Array, ["F9"] as Array, "match-flow help chips use the rebound key")
	KeyBindingService.reset_action(&"toggle_help")
	overlay.close()
	overlay.open(&"controls")
	await _wait_frames(1)
	assert_true(_rendered_text(overlay).contains("F1"), "Help key returns to F1 after reset")
	overlay.close()


func test_gameplay_copy_matches_current_mechanics() -> void:
	var overlay: HelpOverlay = await _spawn_overlay()
	if overlay == null:
		return
	var sections: Array[Dictionary] = overlay.get_sections()
	var by_id: Dictionary = {}
	var all_strings: Array[String] = []
	for section: Dictionary in sections:
		by_id[section.get("id", &"") as StringName] = section
		_collect_section_strings(section, all_strings)
	var all_text: String = "\n".join(all_strings)

	# Controls: F1 Help, L combat log, T hero mode, 1-4 hero skills, carry modifier.
	overlay.open(&"controls")
	await _wait_frames(1)
	var controls_text: String = _rendered_text(overlay)
	for expected: String in ["Help Codex", "Combat log", "Toggle hero mode", "Hero skills 1 to 4", "Carry sheep (modifier)", "Aim ranged attack", "Shoot / strike", "Warhorse (mount/dismount)"]:
		assert_true(controls_text.contains(expected), "Controls shows '%s'" % expected)

	# Economy: 1x1 trees/wood stacks, AoE2-style gold/stone mine clusters, sheep,
	# deer/boar behavior, fish shoals and Fishing Boats from a Dock.
	var economy_text: String = "\n".join(_section_strings(by_id.get(&"economy", {}) as Dictionary))
	for expected: String in [
		"1×1 tile", "Compact wood stacks", "3-node home gold", "2-node home stone", "contested gold clusters",
		"AoE2-style mine clusters", "Deer graze", "bolt away", "Boar", "enrage", "lure and kite",
		"Fish shoals", "lakes, ponds, oasis pools", "open sea or ocean water", "not rivers",
		"Fishing Boats", "trained at a Dock", "land Workers and soldiers cannot",
	]:
		assert_true(economy_text.contains(expected), "Economy copy mentions '%s'" % expected)

	# Heroes: mount/dismount warhorse +45%, ranged aim RMB / shoot LMB, recall.
	var heroes_text: String = "\n".join(_section_strings(by_id.get(&"heroes", {}) as Dictionary))
	for expected: String in [
		"Warhorse mount / dismount", "animated warhorse", "+45%", "right mouse to aim",
		"left-click to shoot", "Paid recall at the Town Center", "completed Town Center",
	]:
		assert_true(heroes_text.contains(expected), "Heroes copy mentions '%s'" % expected)
	var warhorse_entry: Dictionary = {}
	for entry: Dictionary in HelpContentBuilder.get_hero_skill_abilities():
		if String(entry.get("display_name", "")) == "Warhorse":
			warhorse_entry = entry
	assert_false(warhorse_entry.is_empty(), "Warhorse ability entry exists")
	if not warhorse_entry.is_empty():
		assert_true(String(warhorse_entry.get("summary", "")).contains("+45%"), "Warhorse summary keeps the mounted speed bonus")
		assert_eq(warhorse_entry.get("keys", []) as Array, ["1"] as Array, "Warhorse stays on key slot 1")

	# Map: explored dim static scenery/resources, unexplored black, 1x1 obstacles,
	# buildings solid, walls/gates, fish waters.
	var map_text: String = "\n".join(_section_strings(by_id.get(&"map", {}) as Dictionary))
	for expected: String in [
		"Unexplored ground", "Pure black", "Move a unit or building's vision into unexplored cells",
		"Explored ground", "stay visible dimmed", "selected and gathered", "Enemies & wild animals",
		"Mountains", "Impassable", "Hills", "Walkable high ground", "Water & fords",
		"1×1 tile", "Compact wood stacks", "Buildings are solid", "Construction sites, Fields, Docks and Shipyards do not block",
		"Walls & gates", "friendly units approaching open a gate", "Enemies cannot trigger a gate",
		"only be damaged by siege units", "breached walls leave permanent passage",
	]:
		assert_true(map_text.contains(expected), "Map copy mentions '%s'" % expected)

	# Victory / HUD: contextual world health bars + dynamic Help key wording.
	var victory_text: String = "\n".join(_section_strings(by_id.get(&"victory", {}) as Dictionary))
	for expected: String in [
		"World health bars", "Contextual, only when needed", "under construction", "upgrading",
		"soldiers that are selected, fighting, damaged", "Workers, resource nodes and animals never show bars",
		"hero mode",
	]:
		assert_true(victory_text.contains(expected), "HUD copy mentions '%s'" % expected)
	assert_true(all_text.contains("1×1"), "codex mentions 1×1 tile occupancy")
	overlay.close()


func test_abilities_include_seven_hero_skills_with_real_numbers() -> void:
	var overlay: HelpOverlay = await _spawn_overlay()
	if overlay == null:
		return
	var abilities: Array[Dictionary] = HelpContentBuilder.get_abilities()
	assert_eq(abilities.size(), 16, "16 authored abilities in the codex")
	var hero_abilities: Array[Dictionary] = HelpContentBuilder.get_hero_skill_abilities()
	assert_eq(hero_abilities.size(), 7, "seven hero skills")
	var ids: Array[StringName] = []
	for entry: Dictionary in hero_abilities:
		ids.append(entry.get("ability_id", &"") as StringName)
	assert_eq(ids, HERO_SKILL_IDS as Array[StringName], "hero skill ids match data/abilities")
	var by_id: Dictionary = {}
	for entry: Dictionary in abilities:
		by_id[entry.get("ability_id", &"") as StringName] = entry
	for expected: Array in [
		[&"ability.warhorse", "Warhorse", "+45%", ["1"]],
		[&"ability.mend_allies", "Mend Allies", "Heal 35", ["2"]],
		[&"ability.call_retinue", "Call Retinue", "Up to 8 followers", ["3"]],
		[&"ability.dawn_benediction", "Dawn Benediction", "Heal 70", ["4"]],
		[&"ability.sandstorm", "Sandstorm", "40 pierce damage", ["4"]],
		[&"ability.iron_oath", "Iron Oath", "25 pierce damage", ["4"]],
		[&"ability.hawkeye_volley", "Hawkeye Volley", "14 m range", ["4"]],
	]:
		var ability_id: StringName = expected[0] as StringName
		var entry: Dictionary = by_id.get(ability_id, {}) as Dictionary
		assert_false(entry.is_empty(), "%s is listed" % String(ability_id))
		if entry.is_empty():
			continue
		assert_true(bool(entry.get("hero_skill", false)), "%s is a hero skill" % String(ability_id))
		assert_eq(String(entry.get("display_name", "")), String(expected[1]), "%s name matches data" % String(ability_id))
		assert_true(String(entry.get("summary", "")).contains(String(expected[2])), "%s summary carries the real value '%s'" % [String(ability_id), String(expected[2])])
		assert_eq(entry.get("keys", []) as Array, expected[3] as Array, "%s shows its key slot" % String(ability_id))
	assert_eq(HelpContentBuilder.get_shared_ability_abilities().size(), 9, "nine shared abilities")
	overlay.open(&"heroes")
	await _wait_frames(1)
	assert_true(overlay.get_visible_card_titles().has("Hero skills: keys 1 to 4"), "hero skills card rendered")
	assert_true(overlay.get_visible_card_titles().has("Nation heroes"), "nation heroes card rendered")
	assert_true(overlay.get_visible_card_titles().has("Ability catalogue"), "shared ability card rendered")
	assert_true(overlay.get_visible_card_titles().has("Recall, levels & relics"), "recall and progression card rendered")
	overlay.close()


# ---------------------------------------------------------------------------
# Copy hygiene
# ---------------------------------------------------------------------------

func test_no_ellipsis_or_turkish_characters_in_built_content() -> void:
	var strings: Array[String] = []
	for section: Dictionary in HelpContentBuilder.build_sections():
		_collect_section_strings(section, strings)
	for hint: String in OnboardingHints.get_hints():
		strings.append(hint)
	assert_greater(float(strings.size()), 200.0, "codex exposes a substantial amount of copy")
	var violations: Array[String] = []
	for text: String in strings:
		if text.contains("...") or text.contains("…"):
			violations.append("ellipsis: %s" % text)
		for character: String in TURKISH_CHARACTERS:
			if text.contains(character):
				violations.append("turkish '%s': %s" % [character, text])
				break
	assert_eq(violations.size(), 0, "UI copy hygiene violations:\n%s" % "\n".join(violations))


# ---------------------------------------------------------------------------
# Keyboard and close paths
# ---------------------------------------------------------------------------

func test_escape_arrow_section_switching_and_close_paths() -> void:
	var overlay: HelpOverlay = await _spawn_overlay()
	if overlay == null:
		return
	var closed_count: Array[int] = [0]
	overlay.closed.connect(func() -> void: closed_count[0] += 1)
	overlay.open(&"start")
	await _wait_frames(1)
	await _push_key(KEY_RIGHT)
	assert_eq(overlay.get_active_section(), &"controls", "Right arrow selects the next section")
	await _push_key(KEY_RIGHT)
	assert_eq(overlay.get_active_section(), &"economy", "Right arrow advances again")
	await _push_key(KEY_LEFT)
	assert_eq(overlay.get_active_section(), &"controls", "Left arrow selects the previous section")
	overlay.select_section(&"victory")
	await _push_key(KEY_RIGHT)
	assert_eq(overlay.get_active_section(), &"start", "section cycle wraps from the last to the first")
	await _push_key(KEY_LEFT)
	assert_eq(overlay.get_active_section(), &"victory", "section cycle wraps backwards to the last")
	assert_eq(overlay.cycle_section(0), &"victory", "zero step stays on the active section")

	# Search input focus keeps arrow keys for text editing.
	overlay.select_section(&"controls")
	await _wait_frames(1)
	var search_input: LineEdit = overlay.get_search_input()
	assert_not_null(search_input, "search field exists")
	if search_input != null:
		search_input.grab_focus()
		await _wait_frames(1)
		await _push_key(KEY_RIGHT)
		assert_eq(overlay.get_active_section(), &"controls", "arrows do not switch sections while typing in search")
		search_input.release_focus()
		overlay.get_close_button().grab_focus()
		await _wait_frames(1)

	# Esc closes, is consumed, and emits closed once.
	await _push_key(KEY_ESCAPE)
	assert_false(overlay.is_open(), "Esc closes the overlay")
	assert_eq(closed_count[0], 1, "closed emitted once")
	await _push_key(KEY_ESCAPE)
	assert_eq(closed_count[0], 1, "Esc on a closed overlay does nothing")

	# toggle_help (F1) closes an open overlay.
	overlay.open(&"economy")
	await _wait_frames(1)
	await _push_action(&"toggle_help")
	assert_false(overlay.is_open(), "toggle_help action closes the overlay")
	assert_eq(closed_count[0], 2, "closed emitted on toggle close")

	# Close and Close buttons both close.
	overlay.open()
	overlay.get_done_button().pressed.emit()
	assert_false(overlay.is_open(), "Close button closes the overlay")
	overlay.open()
	overlay.get_close_button().pressed.emit()
	assert_false(overlay.is_open(), "X button closes the overlay")
	assert_eq(closed_count[0], 4, "every close emitted once")

	# handle_cancel_input=false lets the host own Esc (parity with SettingsOverlay).
	overlay.handle_cancel_input = false
	overlay.open()
	await _push_key(KEY_ESCAPE)
	assert_true(overlay.is_open(), "Esc is ignored when handle_cancel_input is false")
	overlay.handle_cancel_input = true
	await _push_key(KEY_ESCAPE)
	assert_false(overlay.is_open(), "Esc closes again once the host re-enables cancel handling")

	# Focus returns to a navigable control on open.
	overlay.open(&"heroes")
	await _wait_frames(1)
	var focus_owner: Control = overlay.get_viewport().gui_get_focus_owner()
	assert_eq(focus_owner, overlay.get_section_button(&"heroes"), "opening focuses the active section button")
	overlay.close()


# ---------------------------------------------------------------------------
# Search
# ---------------------------------------------------------------------------

func test_search_filters_cards_across_sections_and_clear_restores() -> void:
	var overlay: HelpOverlay = await _spawn_overlay()
	if overlay == null:
		return
	overlay.open(&"start")
	await _wait_frames(1)
	overlay.set_search_query("sheep")
	await _wait_frames(1)
	assert_eq(overlay.get_search_query(), "sheep")
	assert_greater(float(overlay.get_search_match_count()), 0.0, "search finds sheep cards")
	assert_true(overlay.get_visible_card_section_ids().has(&"economy"), "results span sections (economy)")
	assert_true(overlay.get_visible_card_section_ids().has(&"start"), "results span sections (start)")
	var body_labels: Array[String] = []
	_collect_text(overlay.get_node(^"%SectionBody") as Node, body_labels)
	var body_text: String = "\n".join(body_labels)
	assert_true(body_text.contains("ECONOMY"), "search result cards carry their section tag")
	assert_true(body_text.to_lower().contains("sheep"), "search results contain the query")
	for section_id: StringName in overlay.get_section_ids():
		var nav_button: Button = overlay.get_section_button(section_id)
		if nav_button != null:
			assert_false(nav_button.button_pressed, "no nav tab stays pressed during search")
	var section_title: Label = overlay.get_node(^"%SectionTitle") as Label
	assert_true(section_title.text.contains("sheep"), "header names the search query")

	# Clicking a section clears the search and returns to that section.
	overlay.get_section_button(&"economy").pressed.emit()
	await _wait_frames(1)
	assert_eq(overlay.get_search_query(), "", "section switch clears the search")
	assert_eq(overlay.get_active_section(), &"economy", "section switch selects economy")
	assert_eq(overlay.get_visible_card_titles().size(), (overlay.get_section(&"economy").get("cards", []) as Array).size(), "full economy cards return")
	assert_eq(overlay.get_search_input().text, "", "search field text is cleared")

	# No matches shows an honest empty state.
	overlay.set_search_query("zzzznotfound")
	await _wait_frames(1)
	assert_eq(overlay.get_search_match_count(), 0, "nonsense query has no matches")
	assert_eq(overlay.get_visible_card_titles(), ["No matches"] as Array[String], "empty state card rendered")
	var empty_text: String = _rendered_text(overlay)
	assert_true(empty_text.contains("No codex entries match"), "empty state explains no matches")

	# Typing into the field and pressing Clear behaves like the API.
	var search_input: LineEdit = overlay.get_search_input()
	search_input.text = "fog"
	search_input.text_changed.emit("fog")
	await _wait_frames(1)
	assert_eq(overlay.get_search_query(), "fog", "text_changed updates the query")
	assert_true(overlay.get_visible_card_section_ids().has(&"map"), "fog search finds Map & Terrain")
	(overlay.get_node(^"%ClearSearchButton") as Button).pressed.emit()
	await _wait_frames(1)
	assert_eq(overlay.get_search_query(), "", "Clear resets the query")
	assert_eq(search_input.text, "", "Clear resets the field")
	assert_eq(overlay.get_active_section(), &"economy", "clearing search returns to the active section")
	assert_eq(overlay.get_visible_card_titles().size(), (overlay.get_section(&"economy").get("cards", []) as Array).size(), "active section cards return after Clear")
	overlay.set_search_query("")
	await _wait_frames(1)
	assert_eq(overlay.get_search_match_count(), 0, "empty query has no search matches")
	overlay.close()


# ---------------------------------------------------------------------------
# Layout and side effects
# ---------------------------------------------------------------------------

func test_layout_fits_1600x900_and_1280x720_without_side_effects() -> void:
	var overlay: HelpOverlay = await _spawn_overlay()
	if overlay == null:
		return
	var settings_before: Dictionary = GameSettings.get_snapshot()
	var action_events_before: Dictionary = _input_map_snapshot()
	var root_control: Control = overlay.get_overlay_root()
	assert_not_null(root_control, "overlay root exists")
	if root_control != null:
		assert_eq(root_control.mouse_filter, Control.MOUSE_FILTER_STOP, "overlay root consumes mouse input")
	var backdrop: ColorRect = overlay.get_node(^"Root/Backdrop") as ColorRect
	assert_not_null(backdrop, "backdrop exists")
	if backdrop != null:
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "backdrop blocks clicks behind the codex")
		assert_greater(backdrop.color.a, 0.7, "backdrop dims the scene behind")

	# 1600x900
	_set_window_size(Vector2i(1600, 900))
	await _wait_frames(3)
	overlay.open(&"heroes")
	await _wait_frames(2)
	var viewport_size: Vector2 = overlay.get_viewport().get_visible_rect().size
	var panel_rect_1600: Rect2 = overlay.get_panel_rect()
	assert_true(Rect2(0, 0, viewport_size.x, viewport_size.y).grow(0.5).encloses(panel_rect_1600), "panel fits 1600x900 viewport: %s in %s" % [str(panel_rect_1600), str(viewport_size)])
	assert_true(panel_rect_1600.size.x >= 1180.0, "panel is generously sized at 1600x900: %s" % str(panel_rect_1600.size))
	var scroll_1600: Control = overlay.get_node(^"%ContentScroll") as Control
	var body_1600: Control = overlay.get_node(^"%SectionBody") as Control
	assert_true(scroll_1600.size.y >= 360.0, "codex scroll area has room at 1600x900, got %s" % str(scroll_1600.size))
	assert_true(body_1600.size.x <= scroll_1600.size.x + 1.0, "content cards stay inside the scroll width")
	for card: Node in body_1600.get_children():
		if card is Control:
			assert_true((card as Control).size.x <= scroll_1600.size.x + 1.0, "card stays inside scroll width")
	overlay.close()

	# 1280x720 (project stretches the 1600x900 logical canvas into the window)
	_set_window_size(Vector2i(1280, 720))
	await _wait_frames(3)
	assert_eq(get_scene_tree().root.size, Vector2i(1280, 720), "window resized to 1280x720 for the HD check")
	overlay.open(&"controls")
	await _wait_frames(2)
	var viewport_hd: Vector2 = overlay.get_viewport().get_visible_rect().size
	var panel_rect_hd: Rect2 = overlay.get_panel_rect()
	assert_true(Rect2(0, 0, viewport_hd.x, viewport_hd.y).grow(0.5).encloses(panel_rect_hd), "panel fits the logical viewport at 1280x720: %s in %s" % [str(panel_rect_hd), str(viewport_hd)])
	var window_transform: Transform2D = overlay.get_viewport().get_final_transform()
	var window_scale: Vector2 = window_transform.get_scale()
	var physical_panel := Rect2(
		window_transform.origin + panel_rect_hd.position * window_scale,
		panel_rect_hd.size * window_scale
	)
	assert_true(Rect2(0, 0, 1280, 720).grow(0.5).encloses(physical_panel), "panel fits the 1280x720 window after stretch: %s (scale %s)" % [str(physical_panel), str(window_scale)])
	assert_almost_eq(window_scale.x, 0.8, 0.01, "16:9 window scales the 1600-wide canvas by 0.8")
	var scroll_hd: Control = overlay.get_node(^"%ContentScroll") as Control
	assert_true(scroll_hd.size.y >= 280.0, "codex scroll area has room at 1280x720, got %s" % str(scroll_hd.size))
	overlay.select_section(&"ages")
	await _wait_frames(1)
	var body_hd: Control = overlay.get_node(^"%SectionBody") as Control
	assert_true(body_hd.size.x <= scroll_hd.size.x + 1.0, "content stays inside the scroll width at 1280x720")
	overlay.close()
	_set_window_size(Vector2i(1600, 900))
	await _wait_frames(2)

	# No persisted side effects.
	assert_eq(GameSettings.get_snapshot(), settings_before, "opening/closing help never changes settings")
	assert_false(FileAccess.file_exists(TEMP_SETTINGS_PATH), "help overlay writes no settings file")
	assert_eq(_input_map_snapshot(), action_events_before, "help overlay leaves the InputMap untouched")


func _input_map_snapshot() -> Dictionary:
	var snapshot: Dictionary = {}
	for action: StringName in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			continue
		snapshot[action] = HelpContentBuilder.get_action_keys(action)
	return snapshot