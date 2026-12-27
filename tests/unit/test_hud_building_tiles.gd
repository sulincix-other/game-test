extends "res://tests/framework/test_case.gd"
## Unit tests for HUD building tiles: every command-menu tile carries a visible
## name row under its render slot; building tiles show the cached 3D thumbnail
## once [BuildingThumbnailCache] emits it and fall back to the 2D building icon
## while pending/headless; dimmed/locked tiles keep readable names; non-building
## tiles keep their 2D icons; building headers and upgrade tiles use the same
## building-id resolution.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"

const BUILDABLE_IDS: Array[StringName] = [
	&"building.campfire", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.workshop",
	&"building.watchtower", &"building.blacksmith", &"building.healing_shrine",
	&"building.wooden_wall", &"building.stone_wall", &"building.market",
	&"building.tavern", &"building.siege_foundry", &"building.command_post",
	&"building.university", &"building.dock", &"building.farm", &"building.field",
	&"building.hunting_lodge", &"building.grand_armory", &"building.monastery",
	&"building.dawnspire_sanctum",
]


class StubWorld extends Node3D:
	var buildable_ids: Array[StringName] = BUILDABLE_IDS.duplicate()
	var locked_ids: Array[StringName] = []
	var build_gates: Dictionary = {}

	func get_buildable_building_ids_for_player(_player_id: int) -> Array[StringName]:
		return buildable_ids.duplicate()

	func is_building_unlocked(_player_id: int, building_id: StringName) -> bool:
		return not locked_ids.has(building_id)

	func get_unlocking_age_definition(_item_id: StringName) -> Variant:
		return {"display_name": "Feudal Age"}

	func can_build_building(_player_id: int, building_id: StringName, _include_cost: bool = true) -> Dictionary:
		if build_gates.has(building_id):
			return (build_gates[building_id] as Dictionary).duplicate()
		return {"ok": true, "reason": &"ok", "missing_prerequisites": []}

	func get_building_role_summary(_building_id: StringName) -> String:
		return ""

	func get_player_nation_id(_player_id: int) -> StringName:
		return &"nation.aurelith"

	func get_building_definition(building_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func get_unit_definition(unit_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_unit_definition(unit_id)

	func get_technology_definition(tech_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_technology_definition(tech_id)

	func get_technologies_for_building(building_id: StringName) -> Array[StringName]:
		var ids: Array[StringName] = []
		for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
			var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
			if definition != null and definition.required_building == building_id:
				ids.append(tech_id)
		return ids

	func is_unit_unlocked(_player_id: int, _unit_id: StringName) -> bool:
		return true


## Test double: pretends the renderer is available, stores a caller-provided
## stub texture per building id, and completes captures after one frame so the
## menu's thumbnail_ready refresh path runs unmodified.
class FakeThumbnailCache extends BuildingThumbnailCache:
	var stub_textures: Dictionary = {}
	var blank_ids: Array[StringName] = []

	func is_available() -> bool:
		return true

	func stub_texture(building_id: StringName, color: Color = Color(0.3, 0.5, 0.7, 1.0)) -> Texture2D:
		if not stub_textures.has(building_id):
			var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
			image.fill(color)
			stub_textures[building_id] = ImageTexture.create_from_image(image)
		return stub_textures[building_id] as Texture2D

	func _render_batch(batch: Array[StringName]) -> void:
		await get_tree().process_frame
		for id: StringName in batch:
			if blank_ids.has(id) or not _pending.has(id):
				continue
			_cache[id] = stub_texture(id)


func _worker_context() -> Dictionary:
	return {
		"empty": false, "kind": "unit", "owner": "own", "context_key": "unit:3:1",
		"icon_key": &"unit.worker", "kicker": "Your Worker", "title": "Worker",
		"hp_current": 60.0, "hp_max": 60.0, "health_text": "HP 60 / 60",
		"status": "Idle", "has_own_worker": true, "show_focus": true,
	}


func _building_context(building_id: StringName, entity_id: int = 5) -> Dictionary:
	return {
		"empty": false, "kind": "building", "owner": "own",
		"context_key": "building:%d:1" % entity_id,
		"icon_key": building_id, "kicker": "Your Building",
		"title": str(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id))),
		"hp_current": 400.0, "hp_max": 400.0, "health_text": "HP 400 / 400",
		"status": "Operational", "has_own_worker": false,
		"building_id": building_id, "building_entity_id": entity_id,
		"constructed": true, "build_progress": 1.0, "show_focus": true,
	}


func _spawn(resources: Array[int] = [400, 300, 300, 100]) -> Array:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	var world := StubWorld.new()
	world.name = "StubWorld"
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	if resources.size() >= 4:
		hud.update_resources(resources[0], resources[1], resources[2], resources[3])
	hud.set_selection_context(_worker_context())
	hud.set_build_menu_available(true)
	await wait_physics_frames(1)
	await get_scene_tree().process_frame
	return [hud, world]


func _display_name(building_id: StringName) -> String:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
	return definition.display_name if definition != null else String(building_id)


func _wait_frames(count: int = 3) -> void:
	for _index: int in range(count):
		await get_scene_tree().process_frame


func _snapshot_tile(menu: SkirmishCommandMenu, tile_id: String) -> Dictionary:
	var button: Button = menu.get_tile_button(tile_id)
	var label: Label = menu.get_tile_name_label(tile_id)
	var render: TextureRect = menu.get_tile_render(tile_id)
	return {
		"id": tile_id,
		"has_button": button != null,
		"has_label": label != null,
		"has_render": render != null,
		"label_is_child": button != null and label != null and button.get_node_or_null(^"NameLabel") == label,
		"tile_rect": button.get_global_rect() if button != null else Rect2(),
		"tile_size": button.size if button != null else Vector2.ZERO,
		"label_visible": label != null and label.is_visible_in_tree(),
		"label_text": label.text if label != null else "",
		"label_rect": label.get_global_rect() if label != null else Rect2(),
		"label_clip": label.clip_text if label != null else true,
		"label_overrun": label.text_overrun_behavior if label != null else TextServer.OVERRUN_TRIM_ELLIPSIS,
		"label_wrap": label.autowrap_mode if label != null else TextServer.AUTOWRAP_OFF,
		"label_visible_lines": label.get_visible_line_count() if label != null else 0,
		"label_total_lines": label.get_line_count() if label != null else 0,
		"label_font_size": label.get_theme_font_size("font_size") if label != null else 0,
		"label_alpha": float(label.get_theme_color("font_color").a) if label != null else 0.0,
		"render_visible": render != null and render.is_visible_in_tree(),
		"render_rect": render.get_global_rect() if render != null else Rect2(),
		"render_texture": render.texture if render != null else null,
		"render_mouse_filter": render.mouse_filter if render != null else -1,
		"disabled": button.disabled if button != null else false,
		"modulate": button.modulate if button != null else Color.WHITE,
		"button_icon": button.icon if button != null else null,
		"button_text": button.text if button != null else "",
		"building_meta": button.get_meta(&"building_id", &"") if button != null else &"",
		"button_tooltip": button.tooltip_text if button != null else "",
		"tooltip": menu.get_tile_tooltip(tile_id),
	}


func _collect_all_build_tiles(menu: SkirmishCommandMenu) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var original_page: int = menu.get_page()
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		for tile_id: String in menu.get_tile_ids():
			rows.append(_snapshot_tile(menu, tile_id))
	menu.turn_page(original_page - menu.get_page())
	return rows


## Asserts a tile snapshot carries a visible name row directly beneath a
## non-empty render slot, all inside the tile rect.
func _assert_snapshot_name(row: Dictionary, expected_text: String, context: String) -> void:
	assert_true(bool(row["has_button"]), "%s: tile exists" % context)
	assert_true(bool(row["has_label"]), "%s: name label exists" % context)
	assert_true(bool(row["has_render"]), "%s: render slot exists" % context)
	if not (bool(row["has_button"]) and bool(row["has_label"]) and bool(row["has_render"])):
		return
	var tile_rect: Rect2 = row["tile_rect"] as Rect2
	var label_rect: Rect2 = row["label_rect"] as Rect2
	var render_rect: Rect2 = row["render_rect"] as Rect2
	assert_true(bool(row["label_is_child"]), "%s: name label is the tile's NameLabel child" % context)
	assert_true(bool(row["label_visible"]), "%s: name label visible" % context)
	assert_true(bool(row["render_visible"]), "%s: render slot visible" % context)
	assert_eq(str(row["label_text"]), expected_text, "%s: name label shows the display name" % context)
	assert_true(tile_rect.encloses(render_rect), "%s: render slot inside tile" % context)
	assert_true(tile_rect.encloses(label_rect), "%s: name label inside tile" % context)
	assert_true(label_rect.position.y >= render_rect.end.y - 0.5, "%s: name sits beneath the render" % context)
	assert_true(label_rect.size.y >= 12.0, "%s: name row is tall enough to read" % context)
	assert_false(bool(row["label_clip"]), "%s: name label never clips its text" % context)
	assert_eq(int(row["label_overrun"]), TextServer.OVERRUN_NO_TRIMMING, "%s: name label never abbreviates" % context)
	assert_eq(int(row["label_wrap"]), TextServer.AUTOWRAP_WORD_SMART, "%s: name label wraps long names" % context)
	assert_true(int(row["label_total_lines"]) >= 1, "%s: name label lays out its line" % context)
	assert_true(int(row["label_visible_lines"]) >= int(row["label_total_lines"]), "%s: every name line stays visible" % context)
	assert_not_null(row["render_texture"], "%s: render slot has a texture" % context)
	assert_false(str(row["tooltip"]).strip_edges().is_empty(), "%s: tile keeps its tooltip" % context)
	assert_false(str(row["button_tooltip"]).strip_edges().is_empty(), "%s: button tooltip stays set" % context)


func _assert_name_under_render(button: Button, label: Label, render: TextureRect, expected_text: String, context: String) -> void:
	assert_not_null(button, "%s: tile exists" % context)
	assert_not_null(label, "%s: name label exists" % context)
	assert_not_null(render, "%s: render slot exists" % context)
	if button == null or label == null or render == null:
		return
	var tile_rect: Rect2 = button.get_global_rect()
	assert_true(label.visible, "%s: name label visible" % context)
	assert_eq(label.text, expected_text, "%s: name label shows the display name" % context)
	assert_true(tile_rect.encloses(render.get_global_rect()), "%s: render slot inside tile" % context)
	assert_true(tile_rect.encloses(label.get_global_rect()), "%s: name label inside tile" % context)
	assert_true(label.get_global_rect().position.y >= render.get_global_rect().end.y - 0.5, "%s: name sits beneath the render" % context)
	assert_true(label.get_global_rect().size.y >= 12.0, "%s: name row is tall enough to read" % context)
	assert_false(label.clip_text, "%s: name label never clips its text" % context)
	assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING, "%s: name label never abbreviates" % context)
	assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "%s: name label wraps long names" % context)
	assert_true(label.get_line_count() >= 1, "%s: name label lays out its line" % context)
	assert_true(label.get_visible_line_count() >= label.get_line_count(), "%s: every name line stays visible" % context)
	assert_not_null(render.texture, "%s: render slot has a texture" % context)
	assert_false(button.tooltip_text.strip_edges().is_empty(), "%s: tile keeps its tooltip" % context)


func test_build_page_tiles_have_names_and_headless_icon_fallback() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var cache: BuildingThumbnailCache = hud.get_building_thumbnail_cache()
	assert_not_null(cache, "HUD creates the building thumbnail cache")
	assert_true(menu.get_thumbnail_cache() == cache, "menu is wired to the HUD cache")
	if DisplayServer.get_name() == "headless":
		assert_false(cache.is_available(), "headless cache reports unavailable")
		assert_eq(cache.get_pending_count(), 0, "headless preload queues no captures")
	assert_eq(hud.get_build_button_ids(), BUILDABLE_IDS, "build roster mirrors the world buildable list")
	var rows: Array[Dictionary] = _collect_all_build_tiles(menu)
	assert_eq(rows.size(), BUILDABLE_IDS.size(), "paging reaches every buildable tile")
	assert_eq(rows.size(), 23, "all 23 player-buildable buildings have tiles")
	for row: Dictionary in rows:
		var tile_id: String = str(row["id"])
		var building_id: StringName = StringName(tile_id)
		var expected_name: String = _display_name(building_id)
		_assert_snapshot_name(row, expected_name, tile_id)
		if not (bool(row["has_button"]) and bool(row["has_render"])):
			continue
		var tile_size: Vector2 = row["tile_size"] as Vector2
		assert_true(tile_size.x >= 72.0 - 0.5, "%s: tile is at least 72 px wide (got %.1f)" % [tile_id, tile_size.x])
		assert_almost_eq(tile_size.y, 84.0, 0.5, "%s: tile is at least 72x84 with a wrapping name row" % tile_id)
		assert_null(row["button_icon"], "%s: tile does not use Button.icon" % tile_id)
		assert_eq(str(row["button_text"]), "", "%s: tile carries no paragraph text" % tile_id)
		assert_eq(row["building_meta"], building_id, "%s: tile carries its building id" % tile_id)
		assert_eq(row["render_texture"], SkirmishHudIcons.get_icon(building_id), "%s: headless render falls back to the 2D building icon" % tile_id)
		assert_eq(int(row["render_mouse_filter"]), Control.MOUSE_FILTER_IGNORE, "%s: render slot ignores mouse" % tile_id)
		assert_true(str(row["tooltip"]).contains(expected_name), "%s: tooltip names the building" % tile_id)
		assert_eq(int(row["label_font_size"]), 9, "%s: name row uses the compact 9 px font" % tile_id)
	# Long names stay intact in the label text and wrap instead of abbreviating.
	var long_row: Dictionary = {}
	for row: Dictionary in rows:
		if str(row["id"]) == "building.dawnspire_sanctum":
			long_row = row
			break
	assert_false(long_row.is_empty(), "Dawnspire Sanctum tile exists on page 2")
	if not long_row.is_empty():
		assert_eq(str(long_row["label_text"]), "Dawnspire Sanctum", "long building names are not truncated in the label data")
		assert_false(bool(long_row["label_clip"]), "long building names are never clipped")
		assert_true(int(long_row["label_visible_lines"]) >= 1, "long building names stay fully visible")
		assert_true(str(long_row["tooltip"]).contains("Dawnspire Sanctum"), "long name stays recoverable via tooltip")


func test_dimmed_locked_and_unaffordable_tiles_keep_readable_names() -> void:
	var spawned: Array = await _spawn([0, 0, 0, 0])
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var world: StubWorld = spawned[1] as StubWorld
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	world.locked_ids.append(&"building.barracks")
	world.build_gates[&"building.archery_range"] = {
		"ok": false, "reason": &"missing_prerequisite",
		"missing_prerequisites": [&"building.barracks"],
	}
	hud.select_command_tab(&"build")
	await wait_physics_frames(1)
	await _wait_frames(2)
	var rows: Array[Dictionary] = _collect_all_build_tiles(menu)
	assert_eq(rows.size(), BUILDABLE_IDS.size(), "dimmed pass still reaches every build tile")
	var checked_dimmed: int = 0
	var saw_locked: bool = false
	var saw_prereq: bool = false
	var saw_unaffordable: bool = false
	for row: Dictionary in rows:
		var tile_id: String = str(row["id"])
		var building_id: StringName = StringName(tile_id)
		_assert_snapshot_name(row, _display_name(building_id), tile_id)
		if not (bool(row["has_button"]) and bool(row["has_render"])):
			continue
		var modulate: Color = row["modulate"] as Color
		assert_true(bool(row["disabled"]), "%s: unpaid tile ignores clicks" % tile_id)
		assert_true(modulate.r < 0.75 and modulate.a > 0.95, "%s: unpaid tile is dimmed without turning transparent" % tile_id)
		assert_almost_eq(float(row["label_alpha"]), 1.0, 0.01, "%s: label color keeps full alpha" % tile_id)
		assert_not_null(row["render_texture"], "%s: dimmed tile keeps its render" % tile_id)
		checked_dimmed += 1
		var tip: String = str(row["tooltip"])
		if string_contains(tip, "Feudal") or string_contains(tip, "Age"):
			saw_locked = true
		if tip.contains("Requires Barracks"):
			saw_prereq = true
		if tip.contains("Need "):
			saw_unaffordable = true
	assert_eq(checked_dimmed, 23, "every build tile was dimmed and still carried a readable name")
	assert_true(saw_locked, "age-locked tiles surface the unlock age in their tooltip")
	assert_true(saw_prereq, "prerequisite-gated tiles surface the missing prerequisite")
	assert_true(saw_unaffordable, "unaffordable tiles surface what is missing")


func string_contains(haystack: String, needle: String) -> bool:
	return haystack.find(needle) >= 0


func test_non_building_tiles_use_2d_icons_and_still_show_names() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var fake := FakeThumbnailCache.new()
	fake.name = "FakeThumbnails"
	add_root_node(fake)
	menu.set_thumbnail_cache(fake)
	await _wait_frames(2)
	hud.show_worker_actions(
		[{"spec_id": &"worker.farmer", "display_name": "Farmer", "description": "", "bonus_summary": "+grain", "cost": {}}],
		[{"building_entity_id": 9, "unit_id": &"unit.swordsman", "unit_name": "Swordsman", "building_name": "Barracks", "building_id": &"building.barracks", "cost": {&"food": 10}, "time": 4.0}]
	)
	hud.select_command_tab(&"worker")
	await _wait_frames(2)
	assert_eq(menu.get_active_tab(), &"worker", "Worker tab is active")
	var fake_before: int = fake.get_cached_count()
	var spec_button: Button = menu.get_tile_button("spec:worker.farmer")
	var spec_label: Label = menu.get_tile_name_label("spec:worker.farmer")
	var spec_render: TextureRect = menu.get_tile_render("spec:worker.farmer")
	_assert_name_under_render(spec_button, spec_label, spec_render, "Farmer", "spec:worker.farmer")
	if spec_render != null:
		assert_eq(spec_render.texture, SkirmishHudIcons.get_icon(&"worker.farmer"), "specialization tile keeps its 2D icon")
	var drill_id: String = "drill:9:unit.swordsman"
	var drill_button: Button = menu.get_tile_button(drill_id)
	var drill_label: Label = menu.get_tile_name_label(drill_id)
	var drill_render: TextureRect = menu.get_tile_render(drill_id)
	_assert_name_under_render(drill_button, drill_label, drill_render, "Swordsman", drill_id)
	if drill_render != null:
		assert_eq(drill_render.texture, SkirmishHudIcons.get_icon(&"unit.swordsman"), "drill tile keeps its 2D unit icon")
	assert_eq(fake.get_pending_count(), 0, "non-building tiles request no 3D thumbnail captures")
	assert_eq(fake.get_cached_count(), fake_before, "non-building tiles do not fill the thumbnail cache with their own keys")
	await _wait_frames(2)
	if drill_render != null:
		assert_eq(drill_render.texture, SkirmishHudIcons.get_icon(&"unit.swordsman"), "drill tile stays on its 2D icon after cache settles")


func test_building_tiles_and_header_swap_to_3d_thumbnail_when_ready() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var world: StubWorld = spawned[1] as StubWorld
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	world.build_gates[&"building.archery_range"] = {
		"ok": false, "reason": &"missing_prerequisite",
		"missing_prerequisites": [&"building.barracks"],
	}
	hud.select_command_tab(&"build")
	await wait_physics_frames(1)
	await _wait_frames(1)
	var fake := FakeThumbnailCache.new()
	fake.name = "FakeThumbnails"
	add_root_node(fake)
	var barracks_stub: Texture2D = fake.stub_texture(&"building.barracks", Color(0.8, 0.4, 0.2, 1.0))
	var archery_stub: Texture2D = fake.stub_texture(&"building.archery_range", Color(0.2, 0.7, 0.4, 1.0))
	menu.set_thumbnail_cache(fake)
	await _wait_frames(1)
	# While captures are pending every building tile falls back to its 2D icon.
	var barracks_render: TextureRect = menu.get_tile_render("building.barracks")
	var archery_render: TextureRect = menu.get_tile_render("building.archery_range")
	assert_not_null(barracks_render, "Barracks tile has a render slot")
	if barracks_render != null:
		assert_eq(barracks_render.texture, SkirmishHudIcons.get_icon(&"building.barracks"), "pending capture shows the 2D fallback")
	assert_true(fake.is_pending(&"building.barracks"), "Barracks capture is queued by the tile")
	assert_true(fake.is_pending(&"building.archery_range"), "locked Archery Range tile also queues a capture")
	var frames: int = 0
	while fake.get_pending_count() > 0 and frames < 40:
		await get_scene_tree().process_frame
		frames += 1
	await _wait_frames(2)
	assert_eq(fake.get_pending_count(), 0, "all first-page building captures complete")
	assert_true(fake.has_texture(&"building.barracks"), "Barracks thumbnail is cached")
	if barracks_render != null:
		assert_eq(barracks_render.texture, barracks_stub, "ready thumbnail swaps into the Barracks tile render slot")
		assert_true(barracks_render.texture != SkirmishHudIcons.get_icon(&"building.barracks"), "3D render replaces the 2D icon")
	if archery_render != null:
		assert_eq(archery_render.texture, archery_stub, "dimmed prerequisite tile also shows its 3D render")
	var barracks_label: Label = menu.get_tile_name_label("building.barracks")
	assert_true(barracks_label != null and barracks_label.text == "Barracks", "name row is unchanged by the thumbnail swap")
	assert_true(menu.get_tile_button("building.barracks").disabled == false, "Barracks stays enabled")
	assert_true(menu.get_tile_button("building.archery_range").disabled, "Archery Range stays disabled after refresh")
	# Toggling the tab re-applies the cached thumbnail without re-capturing.
	var cached_before: int = fake.get_cached_count()
	hud.select_command_tab(&"worker")
	await _wait_frames(1)
	hud.select_command_tab(&"build")
	await _wait_frames(1)
	var fresh_render: TextureRect = menu.get_tile_render("building.barracks")
	assert_true(fresh_render != null, "Barracks tile has a render slot after tab switch")
	if fresh_render != null:
		assert_eq(fresh_render.texture, barracks_stub, "tab switch re-applies the cached 3D thumbnail")
	assert_eq(fake.get_cached_count(), cached_before, "tab switch causes no recapture")

	# Header icon: a building selection defers a capture for its own building id
	# and swaps the header glyph once the thumbnail arrives.
	var guard_stub: Texture2D = fake.stub_texture(&"building.guard_tower", Color(0.3, 0.3, 0.9, 1.0))
	hud.set_selection_context(_building_context(&"building.guard_tower", 12))
	var header_icon: TextureRect = menu.get_header_icon()
	assert_not_null(header_icon, "menu header icon exists")
	assert_true(fake.is_pending(&"building.guard_tower"), "building selection queues a header thumbnail capture")
	if header_icon != null:
		assert_eq(header_icon.texture, SkirmishHudIcons.get_icon(&"building.guard_tower"), "pending header capture falls back to the 2D building icon")
	await wait_physics_frames(1)
	await _wait_frames(2)
	if header_icon != null:
		assert_eq(header_icon.texture, guard_stub, "header icon swaps to the 3D building render when ready")
		assert_true(header_icon.visible, "header icon stays visible")


func test_upgrade_tile_targets_next_building_name_and_render() -> void:
	var spawned: Array = await _spawn()
	var hud: SkirmishHud = spawned[0] as SkirmishHud
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var fake := FakeThumbnailCache.new()
	fake.name = "FakeThumbnails"
	add_root_node(fake)
	var guard_stub: Texture2D = fake.stub_texture(&"building.guard_tower", Color(0.6, 0.6, 0.2, 1.0))
	menu.set_thumbnail_cache(fake)
	await _wait_frames(2)
	hud.set_selection_context(_building_context(&"building.watchtower", 5))
	await wait_physics_frames(1)
	hud.show_upgrade_option(5, "Guard Tower", {&"wood": 100, &"stone": 50}, false, 0.0, "Requires a later age")
	await wait_physics_frames(1)
	hud.select_command_tab(&"upgrade")
	await _wait_frames(2)
	assert_eq(menu.get_active_tab(), &"upgrade", "Upgrade tab is active")
	var button: Button = menu.get_tile_button("upgrade")
	var label: Label = menu.get_tile_name_label("upgrade")
	var render: TextureRect = menu.get_tile_render("upgrade")
	_assert_name_under_render(button, label, render, "Guard Tower", "upgrade tile")
	if button == null or render == null or label == null:
		return
	assert_eq(button.get_meta(&"building_id", &""), &"building.guard_tower", "upgrade tile resolves the target building id from its display name")
	assert_true(button.disabled, "upgrade tile dims while a later age is required")
	var frames: int = 0
	while fake.get_pending_count() > 0 and frames < 40:
		await get_scene_tree().process_frame
		frames += 1
	await _wait_frames(2)
	assert_true(fake.has_texture(&"building.guard_tower"), "upgrade target thumbnail is requested and cached")
	assert_eq(render.texture, guard_stub, "upgrade tile shows the target building's 3D render")
	assert_true(label.visible and label.text == "Guard Tower", "dimmed upgrade tile keeps its readable name")
	var watchtower_stub: Texture2D = fake.stub_textures.get(&"building.watchtower") as Texture2D
	assert_not_null(watchtower_stub, "Watchtower thumbnail was captured for the header")
	assert_eq(menu.get_header_icon().texture, watchtower_stub, "header shows the selected Watchtower's own 3D render")
