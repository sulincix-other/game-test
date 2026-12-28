extends "res://tests/framework/test_case.gd"
## Integration tests for the 3D bird's-eye map preview inside the Map Select
## screen: every card and the hero panel host an active [MapPreview3D]
## SubViewport diorama that fills its rect, follows card hover/preview/keyboard
## focus, stays inside the hero panel/cards at 1600x900 and 1280x720, and never
## intercepts pointer input.

const SCENE_MAP_SELECT: String = "res://scenes/menus/map_select.tscn"
const TEMP_SETTINGS_PATH: String = "user://test_map_select_3d_settings.cfg"
const MISSING_SETTINGS_PATH: String = "user://__missing_map_select_3d_settings.cfg"
const BASE_SIZE: Vector2i = Vector2i(1600, 900)

var _saved_root_size: Vector2i = BASE_SIZE


func before_each() -> void:
	var root: Window = get_scene_tree().root
	_saved_root_size = root.size
	_reset_root(root)
	MatchSetupState.reset()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)


func after_each() -> void:
	var root: Window = get_scene_tree().root
	root.size = _saved_root_size
	_reset_root(root)
	MatchSetupState.reset()
	GameSettings.set_save_path_override("")
	if FileAccess.file_exists(TEMP_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SETTINGS_PATH))
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func _reset_root(root: Window) -> void:
	root.content_scale_size = BASE_SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL


func _spawn_map_select(viewport: Vector2i) -> MapSelect:
	await cleanup_root_nodes()
	var tree: SceneTree = get_scene_tree()
	_reset_root(tree.root)
	tree.root.size = viewport
	await tree.process_frame
	await tree.process_frame
	var packed: PackedScene = load(SCENE_MAP_SELECT) as PackedScene
	assert_not_null(packed, "map_select.tscn loads")
	if packed == null:
		return null
	var screen: MapSelect = packed.instantiate() as MapSelect
	screen.navigation_enabled = false
	add_root_node(screen)
	await wait_physics_frames(3)
	await tree.process_frame
	await tree.process_frame
	return screen


func _rect_inside(inner: Rect2, outer: Rect2) -> bool:
	return (
		inner.position.x >= outer.position.x - 1.0
		and inner.position.y >= outer.position.y - 1.0
		and inner.end.x <= outer.end.x + 1.0
		and inner.end.y <= outer.end.y + 1.0
	)


func _assert_diorama_fills(preview: MapPreview, label: String) -> void:
	assert_not_null(preview, "%s preview exists" % label)
	if preview == null:
		return
	assert_true(preview.is_3d_active(), "%s 3D diorama active" % label)
	var view: MapPreview3D = preview.get_3d_preview()
	assert_not_null(view, "%s has MapPreview3D" % label)
	if view == null:
		return
	assert_true(view.is_visible_in_tree(), "%s 3D view visible" % label)
	var preview_rect: Rect2 = preview.get_global_rect()
	var view_rect: Rect2 = view.get_global_rect()
	assert_true(_rect_inside(view_rect, preview_rect), "%s 3D view fits preview rect %s in %s" % [label, str(view_rect), str(preview_rect)])
	assert_true(absf(view_rect.size.x - preview_rect.size.x) <= 2.5, "%s 3D view matches preview width" % label)
	assert_true(absf(view_rect.size.y - preview_rect.size.y) <= 2.5, "%s 3D view matches preview height" % label)
	assert_eq(view.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s 3D view never blocks input" % label)
	var sub: SubViewport = view.get_sub_viewport()
	assert_not_null(sub, "%s has SubViewport" % label)
	if sub != null:
		assert_true(sub.size.x >= 16 and sub.size.y >= 16, "%s viewport has real render size %s" % [label, str(sub.size)])
		assert_not_null(sub.get_camera_3d(), "%s viewport camera exists" % label)
	assert_true(view.get_landmark_count() >= 1, "%s shows capture-site landmarks" % label)
	assert_true(view.get_spawn_camp_count() >= 2, "%s shows spawn camps" % label)


func test_every_card_and_hero_host_active_3d_dioramas_at_1600x900() -> void:
	await _assert_screen_layout(Vector2i(1600, 900))


func test_every_card_and_hero_host_active_3d_dioramas_at_1280x720() -> void:
	await _assert_screen_layout(Vector2i(1280, 720))


func _assert_screen_layout(viewport: Vector2i) -> void:
	var screen: MapSelect = await _spawn_map_select(viewport)
	if screen == null:
		return
	var tag: String = "%dx%d" % [viewport.x, viewport.y]
	var hero_panel: Control = screen.get_hero_panel()
	var hero_preview: MapPreview = screen.get_hero_preview()
	_assert_diorama_fills(hero_preview, "%s hero" % tag)
	if hero_preview != null:
		var hero_rect: Rect2 = hero_preview.get_global_rect()
		assert_true(hero_rect.size.x > 300.0 and hero_rect.size.y > 200.0, "%s hero diorama large enough %s" % [tag, str(hero_rect.size)])
		assert_true(hero_panel.get_global_rect().encloses(hero_rect), "%s hero diorama inside hero panel" % tag)
	for map_type_id: StringName in screen.get_card_ids():
		var card: Button = screen.get_card(map_type_id)
		var preview: MapPreview = screen.get_card_preview(map_type_id)
		_assert_diorama_fills(preview, "%s card %s" % [tag, String(map_type_id)])
		if card == null or preview == null:
			continue
		var card_rect: Rect2 = card.get_global_rect()
		var preview_rect: Rect2 = preview.get_global_rect()
		assert_true(card_rect.encloses(preview_rect), "%s card %s preview inside card" % [tag, String(map_type_id)])
		assert_true(preview_rect.size.x > 100.0 and preview_rect.size.y > 50.0,
			"%s card %s diorama readable size %s" % [tag, String(map_type_id), str(preview_rect.size)])
		var view: MapPreview3D = preview.get_3d_preview()
		if view != null:
			assert_true(card_rect.encloses(view.get_global_rect()), "%s card %s 3D view inside card" % [tag, String(map_type_id)])
			assert_true(view.get_diorama_node_count() > 20, "%s card %s diorama built" % [tag, String(map_type_id)])


func test_hero_preview_updates_on_hover_focus_and_preview_and_stays_in_panel() -> void:
	MatchSetupState.reset()
	var screen: MapSelect = await _spawn_map_select(BASE_SIZE)
	if screen == null:
		return
	var hero_preview: MapPreview = screen.get_hero_preview()
	if hero_preview == null:
		return
	var hero_view: MapPreview3D = hero_preview.get_3d_preview()
	if hero_view == null:
		return
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	var selected_id: StringName = screen.get_selected_type_id()
	assert_eq(screen.get_hero_type_id(), selected_id, "hero starts on selected archetype")
	assert_eq(hero_view.get_landmark_count(), (hero_preview.get_diorama_spec()["sites"] as Array).size(),
		"hero diorama shows capture-site landmarks")
	var rebuilds_before: int = hero_view.get_rebuild_count()
	var target_id: StringName = ids[0]
	for entry: StringName in ids:
		if entry != selected_id:
			target_id = entry
			break
	# Keyboard focus previews the other archetype in the hero diorama.
	var target_card: Button = screen.get_card(target_id)
	assert_not_null(target_card, "alternate card exists")
	if target_card != null:
		target_card.grab_focus()
		await get_scene_tree().process_frame
		await get_scene_tree().process_frame
		assert_eq(screen.get_hero_type_id(), target_id, "focus updates hero type")
		assert_eq(hero_preview.get_diorama_spec(), MapPreview3DModel.build_diorama(MapTypeCatalog.get_preview(target_id)),
			"hero 3D diorama follows keyboard focus")
		assert_true(hero_view.get_rebuild_count() > rebuilds_before, "focus change rebuilt diorama")
	# preview_card() updates the hero diorama as well (hover automation path).
	var second_id: StringName = selected_id
	var previous_type: StringName = screen.get_hero_type_id()
	if ids.size() > 2:
		for entry: StringName in ids:
			if entry != second_id and entry != previous_type:
				second_id = entry
				break
	var count_before: int = hero_view.get_rebuild_count()
	assert_true(screen.preview_card(second_id), "preview_card accepts known id")
	await get_scene_tree().process_frame
	assert_eq(screen.get_hero_type_id(), second_id, "preview_card updates hero type")
	assert_eq(hero_preview.get_3d_preview().get_landmark_count(),
		(hero_preview.get_diorama_spec()["sites"] as Array).size(), "landmarks follow previewed archetype")
	if second_id != previous_type:
		assert_true(hero_view.get_rebuild_count() > count_before, "preview_card rebuilt the 3D diorama")
	var panel_rect: Rect2 = screen.get_hero_panel().get_global_rect()
	assert_true(panel_rect.encloses(hero_view.get_global_rect()), "hero 3D view stays inside hero panel after updates")
	assert_true(hero_view.get_diorama_node_count() < 400, "hero diorama node count stays bounded")
