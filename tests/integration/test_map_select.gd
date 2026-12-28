extends "res://tests/framework/test_case.gd"
## Integration tests for the map archetype selection screen: registry-driven
## cards, procedural MapPreview schematics (including empty/malformed fallback
## data), selection writes into MatchSetupState, open/back/cancel navigation,
## Game Setup + nation select mirroring and clipping-free layouts at 1600x900
## and 1280x720.

const SCENE_MAP_SELECT: String = "res://scenes/menus/map_select.tscn"
const SCENE_SETUP: String = "res://scenes/menus/game_setup.tscn"
const SCENE_SELECT: String = "res://scenes/menus/nation_select.tscn"
const TEMP_SETTINGS_PATH: String = "user://test_map_select_settings.cfg"
const MISSING_SETTINGS_PATH: String = "user://__missing_map_select_settings.cfg"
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

func _spawn_map_select(viewport: Vector2i = BASE_SIZE) -> MapSelect:
	await cleanup_root_nodes()
	var tree: SceneTree = get_scene_tree()
	_reset_root_to_project_base(tree.root)
	tree.root.size = viewport
	await tree.process_frame
	await tree.process_frame
	var packed: PackedScene = load(SCENE_MAP_SELECT) as PackedScene
	assert_not_null(packed, "map_select.tscn must load")
	if packed == null:
		return null
	var screen: MapSelect = packed.instantiate() as MapSelect
	assert_not_null(screen)
	if screen == null:
		return null
	screen.navigation_enabled = false
	add_root_node(screen)
	await wait_physics_frames(3)
	await tree.process_frame
	await tree.process_frame
	return screen


func _push_button(position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = position
	event.global_position = position
	if pressed and button == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_scene_tree().root.push_input(event)


func _push_motion(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	get_scene_tree().root.push_input(motion)


func _wait_frames(count: int = 3) -> void:
	for _index: int in range(count):
		await get_scene_tree().process_frame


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


func _first_label(node: Node, label_name: String) -> Label:
	var found: Node = node.find_child(label_name, true, false) if node != null else null
	return found as Label


func _collect_text(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for child: Node in _descendants(node):
		if child is Label:
			var label: Label = child as Label
			if label.visible and not label.text.is_empty():
				parts.append(label.text)
		elif child is Button:
			var button: Button = child as Button
			if button.text.is_empty():
				continue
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


## A registry id different from the current default when one exists, else the
## default itself (so tests stay data-driven while only one archetype exists).
func _alternate_type_id() -> StringName:
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	var current: StringName = MatchSetupState.get_map_type_id()
	for entry: StringName in ids:
		if entry != current:
			return entry
	return ids[0] if not ids.is_empty() else current


# --- Registry-driven cards --------------------------------------------------

func test_cards_match_registry_archetypes() -> void:
	var screen: MapSelect = await _spawn_map_select()
	if screen == null:
		return
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	assert_eq(screen.get_card_ids(), ids, "cards follow registry order")
	assert_eq(screen.get_card_count(), ids.size(), "one card per archetype")
	assert_true(ids.size() >= 1, "at least one archetype available")
	assert_true(screen.get_title_text().contains("Map"), "title names the map picker")
	assert_false(screen.get_subtitle_text().is_empty(), "subtitle explains the picker")
	assert_true(screen.get_footer_hint_text().contains(MatchSetupState.get_map_type_label()),
		"footer hint shows the current selection")
	var selected_id: StringName = MatchSetupState.get_map_type_id()
	for map_type_id: StringName in ids:
		var card: Button = screen.get_card(map_type_id)
		assert_not_null(card, "card %s exists" % String(map_type_id))
		if card == null:
			continue
		assert_true(card.is_visible_in_tree(), "card %s visible" % String(map_type_id))
		var preview: MapPreview = screen.get_card_preview(map_type_id)
		assert_not_null(preview, "card %s has preview" % String(map_type_id))
		if preview != null:
			assert_true(preview.is_visible_in_tree(), "card %s preview visible" % String(map_type_id))
			assert_true(preview.get_global_rect().size.x > 40.0, "card %s preview has area" % String(map_type_id))
		var title: Label = _first_label(card, "Title")
		assert_not_null(title, "card %s has title" % String(map_type_id))
		if title != null:
			assert_eq(title.text, MapTypeCatalog.get_label(map_type_id), "card title uses registry label")
			assert_false(title.text.is_empty(), "card title not empty")
		var badge: Label = _first_label(card, "SelectedBadge")
		assert_not_null(badge, "card %s has selected badge" % String(map_type_id))
		if badge != null:
			assert_eq(badge.visible, map_type_id == selected_id, "only selected card shows badge")
		var tags_row: Node = card.find_child("Tags", true, false)
		var expected_tags: PackedStringArray = PackedStringArray()
		for tag: String in MapTypeCatalog.get_tags(map_type_id):
			if not tag.strip_edges().is_empty():
				expected_tags.append(tag.strip_edges())
		if not expected_tags.is_empty():
			assert_not_null(tags_row, "card %s shows tag row" % String(map_type_id))
			if tags_row != null:
				assert_eq(tags_row.get_child_count(), expected_tags.size(), "card %s tag chip count" % String(map_type_id))
				for index: int in range(expected_tags.size()):
					var chip: Label = tags_row.get_child(index) as Label
					assert_eq(chip.text, expected_tags[index], "card %s tag %d text" % [String(map_type_id), index])
		var description: Label = _first_label(card, "Description")
		var expected_desc: String = MapTypeCatalog.get_description(map_type_id).strip_edges()
		if not expected_desc.is_empty():
			assert_not_null(description, "card %s has description" % String(map_type_id))
			if description != null:
				assert_eq(description.text, expected_desc, "card %s description text" % String(map_type_id))


func test_preview_control_handles_valid_empty_and_malformed_data() -> void:
	var empty_model: Dictionary = MapPreview.build_draw_model({})
	assert_eq((empty_model["land"] as Array).size(), 1, "empty preview falls back to one landmass")
	assert_eq((empty_model["water"] as Array).size(), 0, "empty preview has no water bodies")
	assert_eq((empty_model["ponds"] as Array).size(), 0, "empty preview has no ponds")
	assert_eq((empty_model["river"] as PackedVector2Array).size(), 0, "empty preview has no river")
	assert_eq(empty_model["has_data"], false, "empty preview flagged as fallback")
	assert_eq(empty_model["accent"], MapPreview.DEFAULT_ACCENT, "empty preview uses default accent")
	var malformed: Dictionary = MapPreview.build_draw_model({
		"land": "not-an-array", "water": [{"center": "bad", "radius": 0.3}, {"center": Vector2(0.1, -0.2), "radius": 0.2}, {"center": Vector2(0.0, 0.0), "radius": 1.2}],
		"river": [Vector2.ZERO, 5], "accent": "gold", "kind": 7,
	})
	assert_eq((malformed["water"] as Array).size(), 1, "only valid water shape is kept")
	assert_eq((malformed["ponds"] as Array).size(), 1, "small water shape becomes a pond")
	assert_eq((malformed["river"] as PackedVector2Array).size(), 0, "river needs two valid points")
	assert_eq(malformed["accent"], MapPreview.DEFAULT_ACCENT, "invalid accent falls back")
	assert_eq(malformed["kind"], &"", "invalid kind falls back to empty")
	var valid: Dictionary = MapPreview.build_draw_model({
		"kind": &"island", "accent": Color(0.2, 0.8, 0.9),
		"land": [{"center": Vector2(-0.4, 0.0), "radius": 0.5}, {"center": Vector2(8.0, 0.1), "radius": -2.0}],
		"water": [{"center": Vector2(0.0, 0.0), "radius": 1.1}, {"center": Vector2(0.1, 0.2), "radius": 0.2}],
		"river": PackedVector2Array([Vector2(-1, 0), Vector2(0, 0.4), Vector2(1, 0)]),
	})
	assert_eq((valid["land"] as Array).size(), 2, "valid land shapes kept")
	assert_eq(((valid["land"] as Array)[1] as Dictionary)["center"], Vector2(1.6, 0.1), "center clamped")
	assert_eq(float(((valid["land"] as Array)[1] as Dictionary)["radius"]), MapPreview.MIN_RADIUS, "radius clamped")
	assert_eq((valid["water"] as Array).size(), 1, "large water body behind land")
	assert_eq((valid["ponds"] as Array).size(), 1, "small water body drawn as pond")
	assert_eq((valid["river"] as PackedVector2Array).size(), 3, "river points kept")
	assert_eq(valid["accent"], Color(0.2, 0.8, 0.9), "valid accent kept")
	assert_eq(valid["kind"], &"island", "valid kind kept")
	assert_eq(valid["has_data"], true, "valid preview flagged as data")
	var screen: MapSelect = await _spawn_map_select()
	if screen == null:
		return
	for map_type_id: StringName in MapTypeCatalog.get_ids():
		var preview: MapPreview = screen.get_card_preview(map_type_id)
		if preview == null:
			continue
		preview.set_preview_for_type(map_type_id)
		preview.set_preview(MapTypeCatalog.get_preview(map_type_id))
		await get_scene_tree().process_frame
		# Empty and malformed payloads must still draw the fallback schematic.
		preview.set_preview({})
		await get_scene_tree().process_frame
		assert_eq(preview.get_model()["has_data"], false, "fallback preview model %s" % String(map_type_id))
		preview.set_preview({"land": "bad", "water": [{"center": 3, "radius": "x"}], "river": "no", "accent": 12})
		await get_scene_tree().process_frame
		assert_eq((preview.get_model()["land"] as Array).size(), 1, "malformed preview still draws land %s" % String(map_type_id))
		preview.set_preview_for_type(map_type_id)
		await get_scene_tree().process_frame


func _spawn_control(scene_path: String, viewport: Vector2i = BASE_SIZE) -> Control:
	await cleanup_root_nodes()
	var tree: SceneTree = get_scene_tree()
	_reset_root_to_project_base(tree.root)
	tree.root.size = viewport
	await tree.process_frame
	await tree.process_frame
	var packed: PackedScene = load(scene_path) as PackedScene
	assert_not_null(packed, "%s must load" % scene_path)
	if packed == null:
		return null
	var node: Control = packed.instantiate() as Control
	if node != null:
		node.set("navigation_enabled", false)
		add_root_node(node)
		await wait_physics_frames(3)
		await tree.process_frame
		await tree.process_frame
	return node


# --- Selection and navigation ------------------------------------------------

func test_clicking_card_updates_match_setup_state_and_returns() -> void:
	var screen: MapSelect = await _spawn_map_select()
	if screen == null:
		return
	var selected_events: Array[StringName] = []
	var navigations: Array[String] = []
	var backs: Array[int] = []
	screen.selection_made.connect(func(map_type_id: StringName) -> void:
		selected_events.append(map_type_id))
	screen.navigation_requested.connect(func(scene_path: String) -> void:
		navigations.append(scene_path))
	screen.back_requested.connect(func() -> void:
		backs.append(1))
	var current_id: StringName = MatchSetupState.get_map_type_id()
	assert_eq(current_id, MapTypeCatalog.normalize(&""), "initial state is registry default")
	assert_eq(screen.get_selected_type_id(), current_id, "screen mirrors MatchSetupState")
	var target_id: StringName = _alternate_type_id()
	var card: Button = screen.get_card(target_id)
	assert_not_null(card)
	if card == null:
		return
	await _click_control(card)
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "click stores the archetype")
	assert_eq(selected_events.size(), 1, "selection_made emitted once")
	if not selected_events.is_empty():
		assert_eq(selected_events[0], target_id, "selection_made carries the archetype")
	assert_eq(navigations.size(), 1, "navigation requested once")
	if not navigations.is_empty():
		assert_eq(navigations[0], MapSelect.SCENE_GAME_SETUP, "returns to Game Setup")
	assert_true(backs.is_empty(), "selection is not a cancel")
	assert_true(card.button_pressed, "clicked card becomes highlighted")
	var badge: Label = _first_label(card, "SelectedBadge")
	assert_not_null(badge)
	if badge != null:
		assert_true(badge.visible, "clicked card shows selected badge")
	for other_id: StringName in screen.get_card_ids():
		if other_id == target_id:
			continue
		var other: Button = screen.get_card(other_id)
		assert_false(other.button_pressed, "other card %s unhighlighted" % String(other_id))
	assert_true(screen.is_inside_tree(), "navigation disabled keeps the screen loaded")
	assert_false(screen.press_card(&"definitely_not_a_type"), "unknown archetype rejected")
	assert_eq(selected_events.size(), 1, "rejected type emits nothing")
	assert_eq(navigations.size(), 1, "rejected type does not navigate")
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "rejected type keeps selection")


func test_enter_on_focused_card_selects_it() -> void:
	MatchSetupState.set_map_type(_alternate_type_id())
	var screen: MapSelect = await _spawn_map_select()
	if screen == null:
		return
	var selected_events: Array[StringName] = []
	var navigations: Array[String] = []
	screen.selection_made.connect(func(map_type_id: StringName) -> void:
		selected_events.append(map_type_id))
	screen.navigation_requested.connect(func(scene_path: String) -> void:
		navigations.append(scene_path))
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	var target_id: StringName = ids[0]
	var card: Button = screen.get_card(target_id)
	assert_not_null(card)
	if card == null:
		return
	card.grab_focus()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(get_scene_tree().root.gui_get_focus_owner(), card, "card accepts keyboard focus")
	await _push_key(KEY_ENTER)
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "Enter selects focused card")
	assert_eq(selected_events.size(), 1, "Enter emits selection_made")
	if not selected_events.is_empty():
		assert_eq(selected_events[0], target_id, "Enter selection id")
	assert_eq(navigations.size(), 1, "Enter returns to Game Setup")
	if not navigations.is_empty():
		assert_eq(navigations[0], MapSelect.SCENE_GAME_SETUP, "Enter navigation target")


func test_back_button_and_escape_cancel_without_changing_selection() -> void:
	var target_id: StringName = _alternate_type_id()
	assert_true(MatchSetupState.set_map_type(target_id))
	var screen: MapSelect = await _spawn_map_select()
	if screen == null:
		return
	var backs: Array[int] = []
	var navigations: Array[String] = []
	var selections: Array[StringName] = []
	screen.back_requested.connect(func() -> void:
		backs.append(1))
	screen.navigation_requested.connect(func(scene_path: String) -> void:
		navigations.append(scene_path))
	screen.selection_made.connect(func(map_type_id: StringName) -> void:
		selections.append(map_type_id))
	assert_true(screen.press_back(), "press_back reports handled")
	assert_eq(backs.size(), 1, "press_back emits back_requested")
	assert_eq(navigations.size(), 1, "press_back requests Game Setup")
	if not navigations.is_empty():
		assert_eq(navigations[0], MapSelect.SCENE_GAME_SETUP)
	await _click_control(screen.get_back_button())
	assert_eq(backs.size(), 2, "Back button click emits back_requested")
	assert_eq(navigations.size(), 2, "Back button click requests Game Setup")
	await _push_key(KEY_ESCAPE)
	assert_eq(backs.size(), 3, "Esc emits back_requested")
	assert_eq(navigations.size(), 3, "Esc requests Game Setup")
	if not navigations.is_empty():
		assert_eq(navigations[2], MapSelect.SCENE_GAME_SETUP)
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "cancel leaves pending selection untouched")
	assert_true(selections.is_empty(), "cancel emits no selection")
	assert_true(screen.is_inside_tree(), "navigation disabled keeps screen loaded after cancel")


# --- Cross-screen integration ------------------------------------------------

func test_game_setup_opens_map_select_and_reflects_selection() -> void:
	var page: GameSetup = await _spawn_control(SCENE_SETUP) as GameSetup
	if page == null:
		return
	var default_label: String = MapTypeCatalog.get_label(MatchSetupState.get_map_type_id())
	var type_button: Button = page.get_map_type_button()
	assert_not_null(type_button, "Game Setup exposes Select Map button")
	if type_button == null:
		return
	assert_eq(type_button.text, "Select Map", "map type button label")
	assert_eq(page.get_map_type_name_text(), default_label, "Game Setup shows current type label")
	assert_not_null(page.get_map_type_preview(), "Game Setup shows mini preview")
	assert_true(page.get_summary_text().contains("Map Type: %s" % default_label), "summary shows map type")
	var opens: Array[int] = []
	var navs: Array[String] = []
	page.map_select_requested.connect(func() -> void:
		opens.append(1))
	page.navigation_requested.connect(func(scene_path: String) -> void:
		navs.append(scene_path))
	await _click_control(type_button)
	assert_eq(opens.size(), 1, "Select Map click emits map_select_requested")
	assert_eq(navs.size(), 1, "Select Map requests map select scene")
	if not navs.is_empty():
		assert_eq(navs[0], "res://scenes/menus/map_select.tscn", "opens map_select.tscn")
	assert_true(page.is_inside_tree(), "navigation disabled keeps Game Setup loaded")
	# Open the map picker, choose a type, then reopen Game Setup.
	var picker: MapSelect = await _spawn_map_select()
	if picker == null:
		return
	var target_id: StringName = _alternate_type_id()
	var card: Button = picker.get_card(target_id)
	if card != null:
		await _click_control(card)
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "picker wrote selection")
	var target_label: String = MapTypeCatalog.get_label(target_id)
	var reopened: GameSetup = await _spawn_control(SCENE_SETUP) as GameSetup
	if reopened == null:
		return
	assert_eq(reopened.get_map_type_name_text(), target_label, "Game Setup reflects chosen type label")
	assert_true(reopened.get_summary_text().contains("Map Type: %s" % target_label),
		"summary reflects chosen type")
	var preview: MapPreview = reopened.get_map_type_preview()
	assert_not_null(preview)
	if preview != null:
		var expected_model: Dictionary = MapPreview.build_draw_model(MapTypeCatalog.get_preview(target_id))
		assert_eq(preview.get_model(), expected_model, "mini preview redraws chosen archetype")
	var description: Label = reopened.get_node(^"%MapTypeDescription") as Label
	var expected_desc: String = MapTypeCatalog.get_description(target_id).strip_edges()
	assert_not_null(description, "map type description exists")
	if description != null and not expected_desc.is_empty():
		assert_eq(description.text, expected_desc, "description reflects chosen type")
	# Nation select header strip/summary mirrors the map type too.
	var select: NationSelect = await _spawn_control(SCENE_SELECT) as NationSelect
	if select == null:
		return
	assert_true(select.get_setup_summary_text().contains("Map Type: %s" % target_label),
		"nation select summary mirrors map type")
	assert_true(select.press_start(), "Start proceeds with chosen map type")
	assert_true(select.get_status_text().contains(target_label), "status line names the map type")
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["map_type_id"], target_id, "Start snapshots the map type")


# --- Layout ------------------------------------------------------------------

func test_layout_fits_at_1600x900() -> void:
	await _assert_layout_clean(Vector2i(1600, 900))


func test_layout_fits_at_1280x720() -> void:
	await _assert_layout_clean(Vector2i(1280, 720))


func _assert_layout_clean(viewport: Vector2i) -> void:
	var screen: MapSelect = await _spawn_map_select(viewport)
	if screen == null:
		return
	var tag: String = "%dx%d" % [viewport.x, viewport.y]
	var tree: SceneTree = get_scene_tree()
	var stretch: Vector2 = tree.root.get_final_transform().get_scale()
	assert_almost_eq(stretch.x, float(viewport.x) / 1600.0, 0.02, "%s horizontal pixel scale" % tag)
	assert_almost_eq(stretch.y, float(viewport.y) / 900.0, 0.02, "%s vertical pixel scale" % tag)
	var viewport_rect := Rect2(Vector2.ZERO, screen.size)
	assert_eq(screen.size, Vector2(1600.0, 900.0), "%s logical canvas stays 1600x900" % tag)
	var physical_rect := Rect2(Vector2.ZERO, Vector2(viewport))
	var header: Control = screen.get_node(^"PageMargin/Page/Header") as Control
	var footer: Control = screen.get_node(^"PageMargin/Page/Footer") as Control
	var scroll: ScrollContainer = screen.get_node(^"%CardsScroll") as ScrollContainer
	var grid: GridContainer = screen.get_node(^"%CardsGrid") as GridContainer
	var title: Label = screen.get_node(^"%TitleLabel") as Label
	var subtitle: Label = screen.get_node(^"%SubtitleLabel") as Label
	var hint: Label = screen.get_node(^"%FooterHint") as Label
	var back: Button = screen.get_back_button()
	for control: Control in [header, footer, scroll, title, subtitle, hint, back]:
		assert_not_null(control, "%s %s exists" % [tag, control.name if control != null else "control"])
		if control == null:
			return
		var rect: Rect2 = control.get_global_rect()
		assert_true(_rect_inside(rect, viewport_rect), "%s %s inside viewport %s" % [tag, control.name, str(rect)])
		assert_true(physical_rect.grow(1.0).encloses(Rect2(rect.position * stretch, rect.size * stretch)),
			"%s %s fits physical window" % [tag, control.name])
	var grid_rect: Rect2 = grid.get_global_rect()
	assert_true(grid_rect.position.x >= viewport_rect.position.x - 0.5 and grid_rect.end.x <= viewport_rect.end.x + 0.5,
		"%s CardsGrid stays inside viewport horizontally" % tag)
	assert_true(grid_rect.position.y >= scroll.get_global_rect().position.y - 0.5,
		"%s CardsGrid starts inside the scroll area" % tag)
	for label: Label in [title, subtitle]:
		var lrect: Rect2 = label.get_global_rect()
		var lmin: Vector2 = label.get_minimum_size()
		assert_true(_rect_inside(lrect, header.get_global_rect()), "%s %s inside header" % [tag, label.name])
		assert_true(lrect.size.x + 1.5 >= lmin.x, "%s %s width %.1f < min %.1f" % [tag, label.name, lrect.size.x, lmin.x])
		assert_true(lrect.size.y + 1.5 >= lmin.y, "%s %s height %.1f < min %.1f" % [tag, label.name, lrect.size.y, lmin.y])
	assert_false(title.get_global_rect().intersects(subtitle.get_global_rect()), "%s title/subtitle do not overlap" % tag)
	assert_true(header.get_global_rect().end.y <= scroll.get_global_rect().position.y + 0.5,
		"%s header stays above cards" % tag)
	assert_true(scroll.get_global_rect().end.y <= footer.get_global_rect().position.y + 0.5,
		"%s cards stay above footer" % tag)
	assert_false(hint.get_global_rect().intersects(back.get_global_rect()), "%s footer hint avoids Back" % tag)
	assert_true(back.get_global_rect().size.x + 1.0 >= back.get_minimum_size().x, "%s Back width fits" % tag)
	assert_true(back.get_global_rect().size.y + 1.0 >= back.get_minimum_size().y, "%s Back height fits" % tag)
	assert_true(hint.get_global_rect().size.x + 1.5 >= hint.get_minimum_size().x, "%s hint text not truncated" % tag)
	assert_true(hint.get_global_rect().size.y + 1.5 >= hint.get_minimum_size().y, "%s hint height fits" % tag)
	# Card grid fits without scrolling for the current registry; if more
	# archetypes land the scroll container is still bounded by the viewport.
	var grid_min: Vector2 = grid.get_combined_minimum_size()
	var scroll_size: Vector2 = scroll.get_global_rect().size
	var fits_without_scroll: bool = grid_min.y <= scroll_size.y + 1.0
	if fits_without_scroll:
		var bar: VScrollBar = scroll.get_v_scroll_bar()
		assert_true(bar.max_value <= bar.page + 1.0, "%s no hidden vertical overflow" % tag)
	var card_rects: Array[Rect2] = []
	for map_type_id: StringName in screen.get_card_ids():
		var card: Button = screen.get_card(map_type_id)
		assert_not_null(card)
		if card == null:
			continue
		var rect: Rect2 = card.get_global_rect()
		if fits_without_scroll:
			assert_true(_rect_inside(rect, viewport_rect), "%s card %s inside viewport %s" % [tag, String(map_type_id), str(rect)])
			assert_true(_rect_inside(rect, scroll.get_global_rect()),
				"%s card %s fully visible in cards area %s" % [tag, String(map_type_id), str(rect)])
			assert_true(physical_rect.grow(1.0).encloses(Rect2(rect.position * stretch, rect.size * stretch)),
				"%s card %s fits physical window" % [tag, String(map_type_id)])
		else:
			assert_true(rect.position.x >= viewport_rect.position.x - 0.5 and rect.end.x <= viewport_rect.end.x + 0.5,
				"%s card %s stays inside viewport horizontally %s" % [tag, String(map_type_id), str(rect)])
			assert_true(rect.position.y >= scroll.get_global_rect().position.y - 0.5,
				"%s card %s starts inside cards area" % [tag, String(map_type_id)])
			assert_true(rect.size.x * stretch.x <= float(viewport.x) + 1.0,
				"%s card %s fits physical window width" % [tag, String(map_type_id)])
		var cmin: Vector2 = card.get_combined_minimum_size()
		assert_true(rect.size.x + 1.0 >= cmin.x, "%s card %s width fits (%.1f >= %.1f)" % [tag, String(map_type_id), rect.size.x, cmin.x])
		for other: Rect2 in card_rects:
			assert_false(rect.intersects(other), "%s card %s overlaps another card" % [tag, String(map_type_id)])
		card_rects.append(rect)
		var preview: MapPreview = screen.get_card_preview(map_type_id)
		if preview != null:
			assert_true(preview.get_global_rect().size.x > 40.0 and preview.get_global_rect().size.y > 40.0,
				"%s card %s preview has drawable area" % [tag, String(map_type_id)])
		for child: Node in _descendants(card):
			if child is Label and (child as Label).is_visible_in_tree():
				var label: Label = child as Label
				var lrect: Rect2 = label.get_global_rect()
				var lmin: Vector2 = label.get_minimum_size()
				assert_true(lrect.size.x + 1.5 >= lmin.x,
					"%s card label '%s' width %.1f < min %.1f" % [tag, label.text.left(24), lrect.size.x, lmin.x])
				assert_true(lrect.size.y + 1.5 >= lmin.y,
					"%s card label '%s' height %.1f < min %.1f" % [tag, label.text.left(24), lrect.size.y, lmin.y])


func test_card_descriptions_use_clean_word_ellipsis_and_keep_eight_cards_visible() -> void:
	for viewport: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		var tag: String = "%dx%d" % [viewport.x, viewport.y]
		var screen: MapSelect = await _spawn_map_select(viewport)
		if screen == null:
			return
		var scroll: ScrollContainer = screen.get_node(^"%CardsScroll") as ScrollContainer
		var scroll_rect: Rect2 = scroll.get_global_rect()
		var fully_visible: int = 0
		for map_type_id: StringName in screen.get_card_ids():
			var card: Button = screen.get_card(map_type_id)
			assert_not_null(card, "%s card %s exists" % [tag, String(map_type_id)])
			if card == null:
				continue
			assert_almost_eq(card.size.y, MapSelect.CARD_MIN_HEIGHT, 1.0, "%s card %s keeps 156 px height" % [tag, String(map_type_id)])
			var card_rect: Rect2 = card.get_global_rect()
			var content_rect := Rect2(
				card_rect.position,
				card_rect.size - Vector2(0.0, float(MapSelect.CARD_PADDING))
			)
			if _rect_inside(content_rect, scroll_rect):
				fully_visible += 1
			var description: Label = _first_label(card, "Description")
			var expected: String = MapTypeCatalog.get_description(map_type_id).strip_edges()
			if expected.is_empty():
				continue
			assert_not_null(description, "%s card %s description exists" % [tag, String(map_type_id)])
			if description == null:
				continue
			assert_eq(description.text, expected, "%s card %s keeps full description text" % [tag, String(map_type_id)])
			assert_eq(description.tooltip_text, expected, "%s card %s tooltip carries full sentence" % [tag, String(map_type_id)])
			assert_eq(description.autowrap_mode, TextServer.AUTOWRAP_OFF, "%s card %s description stays single-line" % [tag, String(map_type_id)])
			assert_true(description.clip_text, "%s card %s description clips inside the card" % [tag, String(map_type_id)])
			assert_eq(
				description.text_overrun_behavior, TextServer.OVERRUN_TRIM_WORD_ELLIPSIS,
				"%s card %s description trims on a word boundary with ellipsis" % [tag, String(map_type_id)]
			)
			var font: Font = description.get_theme_font("font")
			var font_size: int = description.get_theme_font_size("font_size")
			var text_width: float = font.get_string_size(expected, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var rect: Rect2 = description.get_global_rect()
			assert_true(rect.size.y + 0.5 >= description.get_minimum_size().y, "%s card %s description row height fits" % [tag, String(map_type_id)])
			if text_width > rect.size.x + 0.5:
				assert_true(description.get_line_count() <= 1, "%s card %s overflowing description never spills to extra lines" % [tag, String(map_type_id)])
			else:
				assert_true(text_width <= rect.size.x + 0.5, "%s card %s full description fits when shorter than the row" % [tag, String(map_type_id)])
		assert_true(fully_visible >= 8, "%s keeps at least 8 of %d cards fully visible (got %d)" % [tag, screen.get_card_ids().size(), fully_visible])


# --- Hero detail panel, card states and keyboard preview ---------------------

func test_hero_detail_panel_and_card_states() -> void:
	MatchSetupState.reset()
	var screen: MapSelect = await _spawn_map_select()
	if screen == null:
		return
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	var selected_id: StringName = screen.get_selected_type_id()
	var hero_panel: Control = screen.get_hero_panel()
	assert_not_null(hero_panel, "hero detail panel exists")
	if hero_panel == null:
		return
	assert_true(hero_panel.is_visible_in_tree(), "hero panel visible")
	var hero_preview: MapPreview = screen.get_hero_preview()
	assert_not_null(hero_preview, "hero preview exists")
	if hero_preview != null:
		assert_true(hero_preview.is_visible_in_tree(), "hero preview visible")
		var hrect: Rect2 = hero_preview.get_global_rect()
		assert_true(hrect.size.x > 300.0 and hrect.size.y > 200.0, "hero preview is large %s" % str(hrect.size))
		assert_true(hero_panel.get_global_rect().encloses(hrect), "hero preview sits inside hero panel")
		assert_eq(hero_preview.get_model(), MapPreview.build_draw_model(MapTypeCatalog.get_preview(selected_id)),
			"hero preview shows the selected archetype")
		assert_true(hero_preview.is_selected_state(), "hero preview flagged selected for current choice")
		assert_true(hero_preview.ambient_motion, "hero preview animates gently")
	assert_eq(screen.get_hero_type_id(), selected_id, "hero starts on the pending selection")
	assert_eq(screen.get_hero_title_text(), MapTypeCatalog.get_label(selected_id), "hero title matches label")
	var expected_desc: String = MapTypeCatalog.get_description(selected_id).strip_edges()
	if not expected_desc.is_empty():
		assert_eq(screen.get_hero_description_text(), expected_desc, "hero description matches registry")
	var hero_model: Dictionary = MapPreview.build_draw_model(MapTypeCatalog.get_preview(selected_id))
	assert_true(screen.get_hero_players_text().begins_with("Recommended: "), "hero names recommended players")
	assert_true(screen.get_hero_players_text().ends_with(hero_model["recommended_players"] as String),
		"hero player count comes from the preview model")
	var chip_texts: Array[String] = screen.get_hero_chip_texts()
	assert_true(chip_texts.has(hero_model["biome_label"] as String), "hero shows biome chip")
	for tag: String in MapTypeCatalog.get_tags(selected_id):
		var cleaned: String = tag.strip_edges()
		if not cleaned.is_empty():
			assert_true(chip_texts.has(cleaned), "hero chip lists tag %s" % cleaned)
	var select_button: Button = screen.get_hero_select_button()
	assert_not_null(select_button, "hero Select button exists")
	if select_button != null:
		assert_true(hero_panel.get_global_rect().encloses(select_button.get_global_rect()), "Select button inside hero panel")
		assert_false(select_button.disabled, "hero Select button is enabled")
		assert_eq(select_button.focus_mode, Control.FOCUS_ALL, "hero Select button is keyboard focusable")
	assert_eq(screen.get_hero_select_button_text(), MapSelect.HERO_BUTTON_SELECTED_TEXT, "selected type shows Selected")
	assert_true(screen.is_hero_selected_state(), "hero selected state mirrors MatchSetupState")
	var state_badge: Label = screen.get_hero_state_badge()
	assert_not_null(state_badge, "hero state badge exists")
	if state_badge != null:
		assert_true(state_badge.is_visible_in_tree(), "selected hero shows badge")
	assert_true(screen.get_picker_count_text().contains(str(ids.size())), "picker count names registry size")
	for map_type_id: StringName in ids:
		var card: Button = screen.get_card(map_type_id)
		assert_not_null(card)
		if card == null:
			continue
		assert_false(card.disabled, "card %s is not a disabled placeholder" % String(map_type_id))
		assert_eq(card.focus_mode, Control.FOCUS_ALL, "card %s accepts keyboard focus" % String(map_type_id))
		assert_true(card.is_visible_in_tree(), "card %s visible" % String(map_type_id))
		assert_eq(card.tooltip_text, "", "card tooltip removed to keep the picker uncluttered")
		var preview: MapPreview = screen.get_card_preview(map_type_id)
		var model: Dictionary = preview.get_model() if preview != null else {}
		assert_eq(model.get("has_data", false), true, "card %s preview has archetype data" % String(map_type_id))
		assert_true((model.get("shoreline", []) as Array).size() >= 1, "card %s preview has shoreline" % String(map_type_id))
		assert_true((model.get("forests", []) as Array).size() >= 1, "card %s preview has forests" % String(map_type_id))
		assert_true((model.get("markers", []) as Array).size() >= 2, "card %s preview has markers" % String(map_type_id))
	var selected_card: Button = screen.get_card(selected_id)
	var selected_preview: MapPreview = screen.get_card_preview(selected_id)
	if selected_card != null:
		assert_true(selected_card.button_pressed, "selected card is highlighted")
		var selected_badge: Label = _first_label(selected_card, "SelectedBadge")
		assert_not_null(selected_badge, "selected card has badge")
		if selected_badge != null:
			assert_true(selected_badge.is_visible_in_tree(), "selected card badge visible")
	if selected_preview != null:
		assert_true(selected_preview.is_selected_state(), "selected card preview flagged selected")
	# Hovering another card previews it in the hero panel without changing the
	# pending selection; leaving the card keeps the preview (sticky detail pane).
	var alt_id: StringName = _alternate_type_id()
	var alt_card: Button = screen.get_card(alt_id)
	assert_not_null(alt_card)
	if alt_card == null:
		return
	var scroll: ScrollContainer = screen.get_node(^"%CardsScroll") as ScrollContainer
	scroll.ensure_control_visible(alt_card)
	await _wait_frames(3)
	var hover_pos: Vector2 = alt_card.get_global_rect().get_center()
	_push_motion(hover_pos)
	await _wait_frames(4)
	assert_eq(screen.get_hero_type_id(), alt_id, "hovering a card previews it in the hero panel")
	assert_eq(screen.get_hero_select_button_text(), MapSelect.HERO_BUTTON_SELECT_TEXT, "previewed card offers Select")
	assert_false(screen.is_hero_selected_state(), "previewed card is not marked as the current selection")
	if state_badge != null:
		assert_false(state_badge.is_visible_in_tree(), "badge hidden while previewing another card")
	if hero_preview != null:
		assert_eq(hero_preview.get_model(), MapPreview.build_draw_model(MapTypeCatalog.get_preview(alt_id)),
			"hero preview shows hovered archetype")
		assert_false(hero_preview.is_selected_state(), "hero ring clears while previewing another card")
	var alt_preview: MapPreview = screen.get_card_preview(alt_id)
	if alt_preview != null:
		assert_true(alt_preview.is_hover_state(), "hovered card preview flagged hovered")
		assert_false(alt_preview.is_selected_state(), "hovered card is not flagged selected")
	if selected_preview != null:
		assert_true(selected_preview.is_selected_state(), "selected card stays marked during preview")
	_push_motion(Vector2(4.0, 4.0))
	await _wait_frames(4)
	assert_eq(screen.get_hero_type_id(), alt_id, "detail pane keeps the previewed card after hover ends")
	if alt_preview != null:
		assert_false(alt_preview.is_hover_state(), "hover flag clears when the pointer leaves")
	assert_eq(MatchSetupState.get_map_type_id(), selected_id, "hover never changes the pending selection")
	assert_true(screen.preview_card(alt_id), "preview_card accepts a known archetype")
	assert_false(screen.preview_card(&"definitely_not_a_map_type"), "preview_card rejects unknown ids")
	var selections: Array[StringName] = []
	var navigations: Array[String] = []
	screen.selection_made.connect(func(map_type_id: StringName) -> void:
		selections.append(map_type_id))
	screen.navigation_requested.connect(func(scene_path: String) -> void:
		navigations.append(scene_path))
	if select_button != null:
		await _click_control(select_button)
	assert_eq(MatchSetupState.get_map_type_id(), alt_id, "hero Select button commits the previewed archetype")
	assert_eq(selections.size(), 1, "hero Select emits selection_made once")
	if not selections.is_empty():
		assert_eq(selections[0], alt_id, "hero Select emits the previewed archetype")
	assert_eq(navigations.size(), 1, "hero Select returns to Game Setup")
	if not navigations.is_empty():
		assert_eq(navigations[0], MapSelect.SCENE_GAME_SETUP, "hero Select navigates to Game Setup")
	assert_eq(screen.get_hero_select_button_text(), MapSelect.HERO_BUTTON_SELECTED_TEXT, "button flips to Selected")
	assert_true(screen.is_hero_selected_state(), "hero selected state follows new selection")
	if state_badge != null:
		assert_true(state_badge.is_visible_in_tree(), "badge visible after selecting")
	if alt_card != null:
		assert_true(alt_card.button_pressed, "newly selected card highlighted")
	var alt_badge: Label = _first_label(alt_card, "SelectedBadge")
	if alt_badge != null:
		assert_true(alt_badge.is_visible_in_tree(), "newly selected card badge visible")
	if selected_card != null:
		assert_false(selected_card.button_pressed, "previous card unhighlighted")
	var all_text: String = _collect_text(screen)
	assert_false(all_text.contains("..."), "screen copy never uses ASCII ellipsis truncation")
	assert_false(all_text.contains("…"), "screen copy never uses an ellipsis character")
	assert_true(screen.get_hero_type_id() == alt_id, "hero remains on committed card")


func test_keyboard_arrows_preview_cards_and_enter_selects() -> void:
	MatchSetupState.reset()
	var screen: MapSelect = await _spawn_map_select()
	if screen == null:
		return
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	assert_true(ids.size() >= 1, "registry has archetypes")
	if ids.is_empty():
		return
	var first_id: StringName = ids[0]
	var first_card: Button = screen.get_card(first_id)
	first_card.grab_focus()
	await _wait_frames(3)
	assert_eq(get_scene_tree().root.gui_get_focus_owner(), first_card, "first card receives focus")
	if ids.size() >= 2:
		await _push_key(KEY_RIGHT)
		var second_card: Button = screen.get_card(ids[1])
		assert_eq(get_scene_tree().root.gui_get_focus_owner(), second_card, "Right arrow moves focus to the next card")
		assert_eq(screen.get_hero_type_id(), ids[1], "focused card previews in hero panel")
		var second_preview: MapPreview = screen.get_card_preview(ids[1])
		if second_preview != null:
			assert_true(second_preview.is_focus_state(), "focused card preview flagged focused")
	if ids.size() >= 4:
		await _push_key(KEY_DOWN)
		var below_card: Button = screen.get_card(ids[3])
		assert_eq(get_scene_tree().root.gui_get_focus_owner(), below_card, "Down arrow moves focus to the next row")
		assert_eq(screen.get_hero_type_id(), ids[3], "hero follows keyboard focus down")
		await _push_key(KEY_LEFT)
		var left_card: Button = screen.get_card(ids[2])
		assert_eq(get_scene_tree().root.gui_get_focus_owner(), left_card, "Left arrow moves focus back a column")
		assert_eq(screen.get_hero_type_id(), ids[2], "hero follows keyboard focus left")
		await _push_key(KEY_UP)
		assert_eq(get_scene_tree().root.gui_get_focus_owner(), first_card, "Up arrow returns to the first row")
		assert_eq(screen.get_hero_type_id(), first_id, "hero follows keyboard focus up")
		await _push_key(KEY_RIGHT)
	var target_id: StringName = ids[1] if ids.size() >= 2 else ids[0]
	var target_card: Button = screen.get_card(target_id)
	target_card.grab_focus()
	await _wait_frames(3)
	var selections: Array[StringName] = []
	var navigations: Array[String] = []
	screen.selection_made.connect(func(map_type_id: StringName) -> void:
		selections.append(map_type_id))
	screen.navigation_requested.connect(func(scene_path: String) -> void:
		navigations.append(scene_path))
	await _push_key(KEY_ENTER)
	assert_eq(MatchSetupState.get_map_type_id(), target_id, "Enter commits the focused card")
	assert_eq(selections.size(), 1, "Enter emits selection_made once")
	if not selections.is_empty():
		assert_eq(selections[0], target_id, "Enter emits the focused archetype")
	assert_eq(navigations.size(), 1, "Enter returns to Game Setup")
	if not navigations.is_empty():
		assert_eq(navigations[0], MapSelect.SCENE_GAME_SETUP, "Enter navigates to Game Setup")
	assert_eq(screen.get_hero_type_id(), target_id, "hero shows the committed card")
	assert_true(screen.is_hero_selected_state(), "hero reports selected state after Enter")
	assert_eq(screen.get_hero_select_button_text(), MapSelect.HERO_BUTTON_SELECTED_TEXT, "hero button flips to Selected")


func test_grid_budget_scrolls_for_many_cards_without_overlap() -> void:
	for viewport: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		await _assert_grid_budget(viewport)


func _assert_grid_budget(viewport: Vector2i) -> void:
	MatchSetupState.reset()
	var screen: MapSelect = await _spawn_map_select(viewport)
	if screen == null:
		return
	var tag: String = "%dx%d" % [viewport.x, viewport.y]
	var scroll: ScrollContainer = screen.get_node(^"%CardsScroll") as ScrollContainer
	var grid: GridContainer = screen.get_node(^"%CardsGrid") as GridContainer
	var hero_panel: Control = screen.get_hero_panel()
	var footer: Control = screen.get_node(^"PageMargin/Page/Footer") as Control
	assert_eq(grid.columns, MapSelect.COLUMNS, "%s picker uses two columns" % tag)
	assert_true(scroll.follow_focus, "%s scroll follows keyboard focus" % tag)
	assert_eq(scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED, "%s no horizontal scroll" % tag)
	var scroll_rect: Rect2 = scroll.get_global_rect()
	assert_true(scroll_rect.end.y <= footer.get_global_rect().position.y + 0.5, "%s card area stays above footer" % tag)
	assert_true(scroll_rect.position.x >= hero_panel.get_global_rect().end.x - 0.5, "%s card area stays right of hero panel" % tag)
	assert_false(scroll_rect.intersects(hero_panel.get_global_rect()), "%s card area avoids hero panel" % tag)
	var rects: Array[Rect2] = []
	var ids: Array[StringName] = screen.get_card_ids()
	for map_type_id: StringName in ids:
		var card: Button = screen.get_card(map_type_id)
		if card == null:
			continue
		var rect: Rect2 = card.get_global_rect()
		assert_true(rect.size.x >= 160.0, "%s card %s keeps readable width" % [tag, String(map_type_id)])
		assert_true(rect.size.y + 0.5 >= MapSelect.CARD_MIN_HEIGHT, "%s card %s keeps minimum height" % [tag, String(map_type_id)])
		for other: Rect2 in rects:
			assert_false(rect.intersects(other), "%s card %s overlaps another card" % [tag, String(map_type_id)])
		rects.append(rect)
	# Twelve archetypes fit into six scrollable rows instead of clipping.
	var rows_twelve: int = ceili(12.0 / float(MapSelect.COLUMNS))
	var needed_twelve: float = float(rows_twelve) * MapSelect.CARD_MIN_HEIGHT + float(rows_twelve - 1) * float(MapSelect.CARD_SEPARATION)
	assert_true(needed_twelve > scroll_rect.size.y, "%s 12-archetype grid needs scrolling rather than clipping" % tag)
	var row_count: int = ceili(float(ids.size()) / float(MapSelect.COLUMNS))
	var needed_current: float = float(row_count) * MapSelect.CARD_MIN_HEIGHT + float(row_count - 1) * float(MapSelect.CARD_SEPARATION)
	assert_true(needed_current > scroll_rect.size.y, "%s %d-archetype grid needs scrolling rather than clipping" % [tag, ids.size()])
	var grid_min: Vector2 = grid.get_combined_minimum_size()
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	if grid_min.y <= scroll_rect.size.y + 1.0:
		assert_true(bar.max_value <= bar.page + 1.0, "%s no hidden vertical overflow when grid fits" % tag)
	else:
		assert_true(bar.max_value > bar.page + 1.0, "%s scrollbar active when grid exceeds the card area" % tag)
		assert_true(scroll_rect.size.x >= grid_min.x + bar.size.x - 1.0 or grid_min.x <= scroll_rect.size.x,
			"%s grid width fits scroll viewport" % tag)
		scroll.scroll_vertical = int(bar.max_value)
		await _wait_frames(3)
		var last_card: Button = screen.get_card(ids[ids.size() - 1])
		if last_card != null:
			var last_rect: Rect2 = last_card.get_global_rect()
			assert_true(last_rect.end.y <= scroll_rect.end.y + 2.0, "%s last card reachable by scrolling" % tag)
			assert_true(last_rect.position.y >= scroll_rect.position.y - 2.0, "%s last card fully visible at scroll end" % tag)
		scroll.scroll_vertical = 0
		await _wait_frames(2)


func test_game_setup_map_card_preview_uses_upgraded_layers() -> void:
	var page: GameSetup = await _spawn_control(SCENE_SETUP) as GameSetup
	if page == null:
		return
	var preview: MapPreview = page.get_map_type_preview()
	assert_not_null(preview, "Game Setup map card preview exists")
	if preview == null:
		return
	var type_id: StringName = MatchSetupState.get_map_type_id()
	var expected: Dictionary = MapPreview.build_draw_model(MapTypeCatalog.get_preview(type_id))
	assert_eq(preview.get_model(), expected, "Game Setup preview model shows current archetype")
	assert_true((expected["shoreline"] as Array).size() >= 1, "Game Setup preview draws shorelines")
	assert_true((expected["forests"] as Array).size() >= 1, "Game Setup preview draws forests")
	assert_true((expected["markers"] as Array).size() >= 2, "Game Setup preview draws markers")
	var rect: Rect2 = preview.get_global_rect()
	assert_true(rect.size.x >= 200.0 and rect.size.y >= 110.0, "Game Setup preview is large enough %s" % str(rect.size))
	var card: Control = page.get_node(^"PageMargin/Page/Body/LeftColumn/MapTypeCard") as Control
	assert_true(card.get_global_rect().encloses(rect), "preview stays inside the map type card")
	var target_id: StringName = _alternate_type_id()
	if MatchSetupState.set_map_type(target_id):
		var reopened: GameSetup = await _spawn_control(SCENE_SETUP) as GameSetup
		if reopened != null:
			var reopened_preview: MapPreview = reopened.get_map_type_preview()
			assert_not_null(reopened_preview)
			if reopened_preview != null:
				assert_eq(reopened_preview.get_model(), MapPreview.build_draw_model(MapTypeCatalog.get_preview(target_id)),
					"Game Setup preview redraws the chosen archetype")
