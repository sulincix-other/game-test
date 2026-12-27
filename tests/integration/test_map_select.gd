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
	assert_true(screen.get_title_text().contains("Harita"), "title names the map picker")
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
	assert_not_null(type_button, "Game Setup exposes Harita Seç button")
	if type_button == null:
		return
	assert_eq(type_button.text, "Harita Seç", "map type button label")
	assert_eq(page.get_map_type_name_text(), default_label, "Game Setup shows current type label")
	assert_not_null(page.get_map_type_preview(), "Game Setup shows mini preview")
	assert_true(page.get_summary_text().contains("Harita Türü: %s" % default_label), "summary shows map type")
	var opens: Array[int] = []
	var navs: Array[String] = []
	page.map_select_requested.connect(func() -> void:
		opens.append(1))
	page.navigation_requested.connect(func(scene_path: String) -> void:
		navs.append(scene_path))
	await _click_control(type_button)
	assert_eq(opens.size(), 1, "Harita Seç click emits map_select_requested")
	assert_eq(navs.size(), 1, "Harita Seç requests map select scene")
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
	assert_true(reopened.get_summary_text().contains("Harita Türü: %s" % target_label),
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
	assert_true(select.get_setup_summary_text().contains("Harita Türü: %s" % target_label),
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
	for control: Control in [header, footer, scroll, grid, title, subtitle, hint, back]:
		assert_not_null(control, "%s %s exists" % [tag, control.name if control != null else "control"])
		if control == null:
			return
		var rect: Rect2 = control.get_global_rect()
		assert_true(_rect_inside(rect, viewport_rect), "%s %s inside viewport %s" % [tag, control.name, str(rect)])
		assert_true(physical_rect.grow(1.0).encloses(Rect2(rect.position * stretch, rect.size * stretch)),
			"%s %s fits physical window" % [tag, control.name])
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
		assert_true(_rect_inside(rect, viewport_rect), "%s card %s inside viewport %s" % [tag, String(map_type_id), str(rect)])
		if fits_without_scroll:
			assert_true(_rect_inside(rect, scroll.get_global_rect()),
				"%s card %s fully visible in cards area %s" % [tag, String(map_type_id), str(rect)])
		else:
			assert_true(rect.position.y >= scroll.get_global_rect().position.y - 0.5,
				"%s card %s starts inside cards area" % [tag, String(map_type_id)])
		assert_true(physical_rect.grow(1.0).encloses(Rect2(rect.position * stretch, rect.size * stretch)),
			"%s card %s fits physical window" % [tag, String(map_type_id)])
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
