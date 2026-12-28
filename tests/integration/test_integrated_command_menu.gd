extends "res://tests/framework/test_case.gd"
## Integration tests for HUD Pass 3e on the real SkirmishMatch composition:
## ONE integrated icon-first paged CommandMenu docked in the minimap band,
## dynamic selection contexts (worker / building / unit / multi / enemy / node
## / log), building-hosted Research and Age pages, dimmed unavailable tiles
## that ignore clicks, and live dim/brighten refresh.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func _spawn_match(options: Dictionary = {}) -> SkirmishMatch:
	if options.is_empty():
		MatchSetupState.reset()
	else:
		MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 4242, &"duel", options)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn must load")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _workers(world: Variant, player_id: int = PLAYER) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and is_instance_valid(unit) and bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _soldier(world: Variant, player_id: int = PLAYER) -> Variant:
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and is_instance_valid(unit) and not bool(unit.call("is_worker")):
			return unit
	return null


func _owned_building(world: Variant, building_id: StringName) -> Variant:
	for building: Variant in world.call("get_buildings", PLAYER):
		if building == null or not is_instance_valid(building):
			continue
		var definition: Variant = building.call("get_definition")
		if definition != null and StringName(str(definition.get("building_id"))) == building_id:
			return building
	return null


func _advance_until(world: Variant, condition: Callable, max_seconds: float, step: float = 0.1) -> float:
	var elapsed: float = 0.0
	while not bool(condition.call()) and elapsed < max_seconds:
		world.call("advance", step)
		elapsed += step
	return elapsed if bool(condition.call()) else -1.0


func _find_build_position(world: Variant, building_id: StringName) -> Vector3:
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var base: Vector3 = Vector3.ZERO
	var own_buildings: Array = world.call("get_buildings", PLAYER)
	if not own_buildings.is_empty():
		base = (own_buildings[0] as Node3D).global_position
	for radius: int in range(3, 22):
		for step: int in range(0, 24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = base.x + cos(angle) * float(radius)
			var z: float = base.z + sin(angle) * float(radius)
			if not bounds.has_point(Vector2(x, z)):
				continue
			var position := Vector3(x, 0.0, z)
			var check: Variant = world.call("can_place_building", PLAYER, building_id, position, true)
			if check is Dictionary and bool((check as Dictionary).get("ok", false)):
				return position
	return Vector3(9999.0, 0.0, 9999.0)


func _build_and_finish(match_scene: SkirmishMatch, building_id: StringName) -> Variant:
	var world: Variant = match_scene.get_world()
	var worker_ids: Array[int] = []
	for worker: Variant in _workers(world):
		worker_ids.append(int(worker.get("entity_id")))
	var position: Vector3 = _find_build_position(world, building_id)
	var result: Variant = world.call("request_build", PLAYER, worker_ids, building_id, position)
	assert_true(result is Dictionary and bool((result as Dictionary).get("ok", false)), "build request for %s succeeds (%s)" % [building_id, str(result)])
	var building: Variant = _owned_building(world, building_id)
	_advance_until(world, func() -> bool: return building != null and bool(building.call("is_constructed")), 60.0)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	return building


func _select(match_scene: SkirmishMatch, entities: Array) -> void:
	match_scene.get_selection().select_many(entities)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


func _clear_selection(match_scene: SkirmishMatch) -> void:
	match_scene.get_selection().clear()
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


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
	await _real_click(control.get_global_rect().get_center())


func _all_visible_band_controls_inside(hud: SkirmishHud, menu: SkirmishCommandMenu, viewport_rect: Rect2, label: String) -> void:
	var menu_rect: Rect2 = menu.get_global_rect()
	var grid_rect: Rect2 = menu.get_tiles_grid().get_global_rect()
	assert_true(menu_rect.encloses(grid_rect), "%s: tiles grid inside menu (%s in %s)" % [label, grid_rect, menu_rect])
	for tile_id: String in menu.get_tile_ids():
		var button: Button = menu.get_tile_button(tile_id)
		if button != null and button.is_visible_in_tree():
			var tile_rect: Rect2 = button.get_global_rect()
			assert_true(menu_rect.encloses(tile_rect), "%s: tile %s inside menu" % [label, tile_id])
			assert_true(button.size.x >= 72.0 - 0.6, "%s: tile %s is at least 72 px wide" % [label, tile_id])
			assert_almost_eq(button.size.y, 84.0, 0.6, "%s: tile %s is at least 72x84 with a wrapping name row" % [label, tile_id])
			var render: TextureRect = button.get_node_or_null(^"TileRender") as TextureRect
			var name_label: Label = button.get_node_or_null(^"NameLabel") as Label
			assert_true(render != null, "%s: tile %s has a render slot" % [label, tile_id])
			assert_true(name_label != null, "%s: tile %s has a name label" % [label, tile_id])
			if render != null and name_label != null:
				assert_true(tile_rect.encloses(render.get_global_rect()), "%s: tile %s render inside tile" % [label, tile_id])
				assert_true(tile_rect.encloses(name_label.get_global_rect()), "%s: tile %s name inside tile" % [label, tile_id])
				assert_true(name_label.visible and not name_label.text.strip_edges().is_empty(), "%s: tile %s shows its name" % [label, tile_id])
				assert_true(name_label.get_global_rect().position.y >= render.get_global_rect().end.y - 0.5, "%s: tile %s name sits under the render" % [label, tile_id])
				assert_false(name_label.clip_text, "%s: tile %s name label never clips its text" % [label, tile_id])
				assert_eq(name_label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING, "%s: tile %s name never abbreviates" % [label, tile_id])
				assert_true(name_label.get_visible_line_count() >= name_label.get_line_count(), "%s: tile %s shows every name line" % [label, tile_id])
	for tab_id: StringName in menu.get_tab_ids():
		var tab_button: Button = menu.get_tab_button(tab_id)
		if tab_button != null and tab_button.is_visible_in_tree():
			assert_true(menu_rect.encloses(tab_button.get_global_rect()), "%s: tab %s inside menu" % [label, tab_id])
	for control: Control in [menu.get_pager_prev_button(), menu.get_pager_label(), menu.get_pager_next_button(), menu.get_status_label(), menu.get_detail_title_label()]:
		if control != null and control.is_visible_in_tree():
			assert_true(menu_rect.encloses(control.get_global_rect()), "%s: %s inside menu" % [label, control.name])
	var status_bar: ProgressBar = menu.get_status_progress_bar()
	if status_bar != null:
		assert_true(menu_rect.encloses(status_bar.get_global_rect()), "%s: status bar inside menu" % label)
	for removed_name: String in ["CombatLogButton", "HelpToggleTile", "HudToggleTile"]:
		assert_null(hud.find_child(removed_name, true, false), "%s: removed bottom-right button %s is absent" % [label, removed_name])
	assert_true(viewport_rect.encloses(menu_rect), "%s: CommandMenu stays inside the viewport" % label)


func test_single_menu_band_geometry_at_1600x900_and_1280x720() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var minimap: Control = hud.get_minimap()
	var viewport_rect := Rect2(0.0, 0.0, 1600.0, 900.0)
	assert_eq(get_scene_tree().root.get_visible_rect().size, Vector2(1600.0, 900.0), "logical viewport starts at 1600x900")
	assert_eq(hud.find_children("*", "SkirmishCommandMenu", true, false).size(), 1, "exactly one integrated CommandMenu in the match HUD")
	assert_true(hud.find_children("*", "ScrollContainer", true, false).is_empty(), "no ScrollContainer anywhere in the match HUD")
	assert_false(menu.is_visible_in_tree(), "clean no-selection HUD hides the CommandMenu")
	assert_false(hud.is_command_menu_visible())
	await _select(match_scene, _workers(world))
	assert_true(menu.is_visible_in_tree(), "selecting a Worker opens the CommandMenu")
	var minimap_rect: Rect2 = minimap.get_global_rect()
	var menu_rect: Rect2 = menu.get_global_rect()
	var expected_right: float = viewport_rect.size.x - 20.0
	assert_almost_eq(menu_rect.position.x, minimap_rect.end.x + 10.0, 0.5, "menu starts 10 px right of minimap")
	assert_almost_eq(menu_rect.end.x, expected_right, 0.5, "menu ends at the 20 px right margin with no right slot")
	assert_almost_eq(menu_rect.position.y, minimap_rect.position.y, 0.5, "menu top aligns with minimap top")
	assert_almost_eq(menu_rect.end.y, minimap_rect.end.y, 0.5, "menu bottom aligns with minimap bottom")
	assert_almost_eq(menu_rect.size.y, minimap_rect.size.y, 0.5, "menu height equals minimap height")
	assert_almost_eq(minimap_rect.size.y, 216.0, 0.5, "minimap band is 216 px tall")
	assert_false(menu_rect.intersects(minimap_rect), "menu never overlaps the minimap")
	# The bottom-right buttons are gone: the menu reaches the right margin and
	# the old slot corner is no longer a HUD card.
	for removed_name: String in ["CombatLogButton", "HelpToggleTile", "HudToggleTile"]:
		assert_null(hud.find_child(removed_name, true, false), "bottom-right button %s removed from the HUD" % removed_name)
	assert_false(hud._is_point_over_visible_card(Vector2(1594.0, 888.0)), "bottom-right corner is clean world space")
	assert_true(hud._is_point_over_visible_card(menu_rect.get_center()), "CommandMenu still consumes clicks inside its band")
	for other: Control in [hud.get_match_strip(), hud.get_top_right_bar(), hud.get_resource_column(), hud.get_idle_workers_button()]:
		assert_not_null(other, "top/bottom band card exists")
		if other != null:
			assert_false(menu_rect.intersects(other.get_global_rect()), "menu never overlaps %s" % other.name)
	var toast: Control = hud.get_node(^"%FeedbackToast") as Control
	hud.show_feedback("Geometry toast", false)
	await get_scene_tree().process_frame
	assert_true(toast.visible, "toast visible for overlap check")
	assert_false(menu_rect.intersects(toast.get_global_rect()), "menu never overlaps the feedback toast")
	assert_true(minimap_rect.position.y > toast.get_global_rect().position.y, "toast sits above the minimap band")
	_all_visible_band_controls_inside(hud, menu, viewport_rect, "1600x900")
	assert_eq(menu.get_header_icon().texture, SkirmishHudIcons.get_icon(&"unit.worker"), "identity header shows selection icon")
	assert_false(menu.get_header_kicker_label().text.is_empty(), "identity header carries a kicker")
	assert_false(menu.get_header_name_label().text.is_empty(), "identity header carries the selection name")
	assert_true(menu.get_header_hp_bar().visible, "identity header shows HP bar")
	assert_true(menu.get_header_hp_label().text.begins_with("HP "), "identity header shows HP numbers")
	assert_true(menu.get_focus_button().visible, "focus button available for the selection")
	# True logical 1280x720 viewport (content scale matches window size).
	var root: Window = get_scene_tree().root
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	await wait_physics_frames(3)
	assert_eq(root.get_visible_rect().size, Vector2(1280.0, 720.0), "logical viewport switches to 1280x720")
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	var viewport_small := Rect2(0.0, 0.0, 1280.0, 720.0)
	var minimap_small: Rect2 = minimap.get_global_rect()
	var menu_small: Rect2 = menu.get_global_rect()
	assert_almost_eq(menu_small.position.x, minimap_small.end.x + 10.0, 0.5, "1280x720: menu starts 10 px right of minimap")
	assert_almost_eq(menu_small.end.x, 1280.0 - 20.0, 0.5, "1280x720: menu ends at the 20 px right margin")
	assert_almost_eq(menu_small.position.y, 720.0 - 20.0 - 216.0, 0.5, "1280x720: menu top at minimap top")
	assert_almost_eq(menu_small.end.y, 700.0, 0.5, "1280x720: menu bottom at minimap bottom")
	assert_almost_eq(menu_small.size.y, 216.0, 0.5, "1280x720: band height stays 216")
	assert_true(viewport_small.encloses(menu_small), "1280x720: menu inside viewport")
	assert_true(viewport_small.encloses(minimap_small), "1280x720: minimap inside viewport")
	_all_visible_band_controls_inside(hud, menu, viewport_small, "1280x720")
	# Back to 1600x900 default.
	root.content_scale_size = Vector2i(0, 0)
	root.size = Vector2i(1600, 900)
	await wait_physics_frames(3)
	assert_eq(root.get_visible_rect().size, Vector2(1600.0, 900.0), "logical viewport restored to 1600x900")


func test_context_switching_between_worker_building_unit_multi_enemy_node_and_log() -> void:
	# Fog is disabled so far-away enemy units and resource nodes are selectable
	# for inspection on this screen.
	var match_scene: SkirmishMatch = await _spawn_match({"fog_of_war_enabled": false})
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_false(menu.is_visible_in_tree(), "empty selection hides the menu")
	var workers: Array = _workers(world)
	assert_true(workers.size() >= 1, "match starts with own workers")
	# Own workers -> worker context with Build + Worker tabs.
	await _select(match_scene, workers)
	assert_eq(menu.get_context(), &"worker", "own worker(s) open the worker context")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker"], "worker tabs: Build then Worker")
	assert_eq(menu.get_active_tab(), &"build", "Build is the default tab")
	assert_eq(menu.get_header_kicker_label().text, "Your Workers" if workers.size() > 1 else "Your Worker", "header kicker names own workers")
	var expected_build_ids: Array = world.call("get_buildable_building_ids_for_player", PLAYER) as Array
	var tile_ids: Array[String] = []
	for index: int in range(menu.get_page_count()):
		menu.turn_page(index)
		for tile_id: String in menu.get_tile_ids():
			tile_ids.append(tile_id)
		if index > 0:
			menu.turn_page(-index)
	assert_eq(tile_ids.size(), expected_build_ids.size(), "Build pages cover every world-offered building")
	for index: int in range(expected_build_ids.size()):
		assert_eq(tile_ids[index], String(expected_build_ids[index]), "build tile order follows world helper")
	assert_false(tile_ids.has("building.forgehold"), "foreign nation-unique building never appears")
	assert_eq(menu.get_page_count(), 2, "23 tiles -> two grid pages")
	# Mixed selection containing an own worker keeps the worker context.
	var soldier: Variant = _soldier(world)
	assert_not_null(soldier, "match starts with a non-worker soldier")
	await _select(match_scene, [soldier, workers[0]])
	assert_eq(menu.get_context(), &"worker", "mixed selection with an own worker keeps worker context")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker"], "mixed worker selection keeps worker tabs")
	assert_eq(menu.get_header_kicker_label().text, "Your Units", "mixed group header says Your Units")
	# Own soldier alone -> identity card only.
	await _select(match_scene, [soldier])
	assert_eq(menu.get_context(), &"card", "own soldier opens the identity card")
	assert_eq(menu.get_tab_ids().size(), 0, "identity card has no tabs")
	assert_eq(menu.get_view().get("mode", ""), "list", "identity card renders as compact rows")
	assert_eq(menu.get_header_name_label().text, "Militia", "header names the soldier")
	assert_true(menu.get_header_hp_label().text.begins_with("HP "), "header shows HP numbers")
	var icon_rect: TextureRect = menu.get_header_icon()
	assert_eq(icon_rect.texture, SkirmishHudIcons.get_icon(&"unit.militia"), "header shows unit icon")
	for info_id: String in menu.get_all_tile_ids():
		assert_true(info_id.begins_with("info:"), "card only shows info rows, never action tiles")
	# Own constructed building (Town Center) -> Train + Age, never foreign tiles.
	var town_center: Variant = _owned_building(world, &"building.town_center")
	assert_not_null(town_center, "player owns a Town Center")
	await _select(match_scene, [town_center])
	assert_eq(menu.get_context(), &"building", "own constructed building opens building context")
	assert_eq(menu.get_tab_ids(), [&"train", &"age", &"hero", &"garrison"], "Town Center tabs: Train + Age + Hero recall + Garrison")
	assert_false(menu.get_tab_ids().has(&"research"), "Town Center hosts no technologies in Outpost Age")
	assert_eq(menu.get_active_tab(), &"train", "Train is the default building tab")
	assert_eq(menu.get_all_tile_ids(), ["unit.worker"], "Town Center train page lists Worker")
	assert_false(menu.get_all_tile_ids().has("age:age.feudal"), "Age tile never leaks into the Train tab")
	menu.tab_selected.emit(&"age")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"age")
	assert_eq(menu.get_all_tile_ids(), ["age:age.feudal"], "Age tab holds only the age tile")
	# Enemy unit -> identity card only, never own tabs/tiles.
	var enemy_units: Array = world.call("get_units", ENEMY)
	assert_false(enemy_units.is_empty(), "enemy has units")
	await _select(match_scene, [enemy_units[0]])
	assert_eq(menu.get_context(), &"card", "enemy unit opens identity card only")
	assert_eq(menu.get_tab_ids().size(), 0, "enemy card exposes no actions")
	assert_eq(menu.get_header_kicker_label().text, "Enemy Unit", "header marks enemy ownership")
	var enemy_tiles: Array[String] = menu.get_all_tile_ids()
	for tile_id: String in enemy_tiles:
		assert_true(tile_id.begins_with("info:"), "enemy card shows info rows only")
	# Resource node -> identity card with resource icon + remaining amount.
	var nodes: Array = world.call("get_resource_nodes")
	assert_false(nodes.is_empty(), "map has resource nodes")
	var node: Variant = nodes[0]
	await _select(match_scene, [node])
	assert_eq(menu.get_context(), &"card", "resource node opens identity card only")
	assert_eq(menu.get_tab_ids().size(), 0, "resource node has no action tabs")
	assert_eq(menu.get_header_kicker_label().text, "Resource Node", "node header kicker")
	var resource_kind: StringName = StringName(str(node.get("resource_kind")))
	assert_eq(menu.get_header_icon().texture, SkirmishHudIcons.get_icon(StringName("resource.%s" % String(resource_kind))), "node header shows its resource icon")
	assert_true(menu.get_header_status_label().tooltip_text.contains("remaining"), "node status carries remaining amount")
	# Empty again -> hidden.
	await _clear_selection(match_scene)
	assert_false(menu.is_visible_in_tree(), "clearing selection hides the menu again")
	assert_false(hud.is_command_menu_visible())


func test_real_clicks_on_pager_tabs_build_tiles_specialize_and_dim_ignored() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var placer: SkirmishBuildPlacer = match_scene.get_build_placer()
	var workers: Array = _workers(world)
	await _select(match_scene, workers)
	# Real click on the pager next button flips to page 2, prev flips back.
	await _click_control(menu.get_pager_next_button())
	assert_eq(menu.get_page(), 1, "real click on next pager turns to page 2")
	assert_true(menu.get_tile_ids().has("building.farm") or menu.get_tile_ids().has("building.field"), "page 2 holds late roster tiles")
	await _click_control(menu.get_pager_prev_button())
	assert_eq(menu.get_page(), 0, "real click on prev pager returns to page 1")
	# Real click on an affordable tile starts placement; clicking again cancels.
	var barracks_button: Button = hud.get_build_button(&"building.barracks")
	assert_not_null(barracks_button, "Barracks tile on page 1")
	assert_false(barracks_button.disabled, "Barracks is unlocked by the starting Campfire and affordable")
	await _click_control(barracks_button)
	assert_true(placer.is_active(), "real click on Barracks tile starts build placement")
	assert_eq(placer.get_active_building_id(), &"building.barracks", "placement uses the clicked building")
	await wait_physics_frames(2)
	barracks_button = hud.get_build_button(&"building.barracks")
	var badge: Label = barracks_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(badge != null and badge.visible, "placing tile shows selected badge")
	assert_true(menu.get_tile_tooltip("building.barracks").contains("Placing"), "placing tile tooltip shows placing state")
	await _click_control(barracks_button)
	assert_false(placer.is_active(), "clicking the placing tile again cancels placement")
	# Dimmed prerequisite tile ignores real clicks (when the world gate exists).
	if world.has_method("can_build_building"):
		var archery_button: Button = hud.get_build_button(&"building.archery_range")
		assert_not_null(archery_button, "Archery Range tile present")
		assert_true(archery_button.disabled, "Archery Range dimmed until a Barracks is completed")
		assert_true(archery_button.modulate.r < 0.75, "Archery Range darkened")
		assert_true(menu.get_tile_tooltip("building.archery_range").contains("Requires Barracks"), "tooltip names missing prerequisite")
		var buildings_before: int = (world.call("get_buildings", PLAYER) as Array).size()
		await _click_control(archery_button)
		assert_false(placer.is_active(), "real click on dimmed prerequisite tile starts nothing")
		assert_eq((world.call("get_buildings", PLAYER) as Array).size(), buildings_before, "no building placed from dimmed click")
	# Real click on the Worker tab shows specialization tiles; clicking one specializes.
	await _click_control(menu.get_tab_button(&"worker"))
	await wait_physics_frames(2)
	assert_eq(menu.get_active_tab(), &"worker", "real click on Worker tab switches tab")
	var spec_tile_id: String = ""
	for candidate: String in menu.get_all_tile_ids():
		if candidate.begins_with("spec:"):
			spec_tile_id = candidate
			break
	assert_false(spec_tile_id.is_empty(), "Worker tab lists specialization tiles")
	var spec_button: Button = menu.get_tile_button(spec_tile_id)
	assert_not_null(spec_button, "specialize tile rendered")
	assert_false(spec_button.disabled, "free specialization tile enabled")
	await _click_control(spec_button)
	assert_eq(StringName(str(workers[0].call("get_specialization"))), StringName(spec_tile_id.trim_prefix("spec:")), "real click specializes the selected worker")
	# Page 2 real click: Field tile (requires Campfire, 50 wood) starts placement.
	await _click_control(menu.get_tab_button(&"build"))
	await wait_physics_frames(2)
	await _click_control(menu.get_pager_next_button())
	assert_eq(menu.get_page(), 1, "back on page 2")
	var field_button: Button = hud.get_build_button(&"building.field")
	if field_button == null:
		field_button = hud.get_build_button(&"building.farm")
	assert_not_null(field_button, "Farm or Field tile reachable on page 2")
	assert_false(field_button.disabled, "late page build tile enabled")
	await _click_control(field_button)
	assert_true(placer.is_active(), "real click on page 2 tile starts placement")
	placer.cancel(false)
	match_scene.refresh_hud()
	await wait_physics_frames(2)


func test_host_building_research_page_active_progress_completion_and_log() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var camp: Variant = await _build_and_finish(match_scene, &"building.resource_camp")
	assert_not_null(camp, "Resource Camp constructed")
	# Worker context must not show any research/age progress pill.
	await _select(match_scene, _workers(world))
	assert_eq(menu.get_context(), &"worker", "workers selected for pill check")
	assert_false(menu.get_status_progress_bar().visible, "no global progression pill in worker context")
	assert_false(menu.get_tab_ids().has(&"research"), "worker tabs never include research")
	assert_false(menu.get_tab_ids().has(&"age"), "worker tabs never include age")
	# Selecting the Resource Camp shows only its hosted technologies.
	await _select(match_scene, [camp])
	assert_eq(menu.get_context(), &"building", "Resource Camp opens building context")
	assert_eq(menu.get_tab_ids(), [&"research"], "Resource Camp hosts Research only (no train, no age)")
	assert_eq(menu.get_active_tab(), &"research", "Research is the default (only) tab")
	var hosted_raw: Variant = world.call("get_technologies_for_building", &"building.resource_camp")
	assert_true(hosted_raw is Array and not (hosted_raw as Array).is_empty(), "world lists Resource Camp technologies")
	var hosted: Array = hosted_raw as Array
	assert_true(hosted.has(&"tech.agriculture"), "Agriculture is hosted by Resource Camp")
	var tile_ids: Array[String] = menu.get_all_tile_ids()
	assert_eq(tile_ids.size(), hosted.size(), "Research page lists exactly the hosted techs")
	for tech_id: Variant in hosted:
		assert_true(tile_ids.has(String(tech_id)), "hosted tech %s present" % str(tech_id))
	for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
		if hosted.has(tech_id):
			continue
		assert_false(tile_ids.has(String(tech_id)), "foreign tech %s never appears in Resource Camp" % tech_id)
		assert_null(menu.get_tile_button(String(tech_id)), "no tile button for foreign tech %s" % tech_id)
	# Locked/prereq techs stay visible but dimmed with a short reason.
	var toolmaking_button: Button = menu.get_tile_button("tech.toolmaking")
	assert_not_null(toolmaking_button, "Toolmaking tile stays visible")
	assert_true(toolmaking_button.disabled, "Toolmaking dimmed/disabled before prerequisites")
	assert_true(toolmaking_button.modulate.r < 0.75, "Toolmaking tile darkened")
	assert_false(menu.get_tile_tooltip("tech.toolmaking").is_empty(), "Toolmaking tooltip carries block reason")
	# Real click on Agriculture starts research; resources are spent once.
	var before: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	var agriculture_button: Button = menu.get_tile_button("tech.agriculture")
	assert_not_null(agriculture_button, "Agriculture tile on Research page")
	assert_false(agriculture_button.disabled, "Agriculture is available in the starting age and affordable")
	await _click_control(agriculture_button)
	assert_eq(StringName(str(world.call("get_active_research", PLAYER))), &"tech.agriculture", "real click starts Agriculture research")
	var after: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	var agriculture_def: TechnologyDefinition = world.call("get_technology_definition", &"tech.agriculture") as TechnologyDefinition
	assert_not_null(agriculture_def, "Agriculture definition exists")
	if agriculture_def != null:
		var agriculture_cost: Dictionary = agriculture_def.resource_cost as Dictionary
		for kind: String in ["wood", "stone", "gold", "food"]:
			assert_eq(
				int(before.get(kind, 0)) - int(after.get(kind, 0)),
				int(agriculture_cost.get(kind, 0)),
				"Agriculture spent authored %s cost" % kind
			)
	await wait_physics_frames(2)
	agriculture_button = menu.get_tile_button("tech.agriculture")
	assert_true(agriculture_button.disabled, "active research tile locked while researching")
	assert_almost_eq(agriculture_button.modulate.r, 1.0, 0.02, "active tile stays bright (not dimmed)")
	var mini_bar: ProgressBar = agriculture_button.get_node_or_null(^"MiniBar") as ProgressBar
	assert_true(mini_bar != null and mini_bar.visible, "active research tile shows progress bar")
	assert_true(menu.get_status_progress_bar().visible, "Research page status strip shows progress")
	assert_true(menu.get_status_label().text.contains("Researching"), "status strip says Researching")
	var badge: Label = agriculture_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(badge != null and badge.text.ends_with("%"), "active tile carries percent badge")
	# World ticks: progress advances inside the host page only.
	world.call("advance", 6.0)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	mini_bar = _mini_bar(menu, "tech.agriculture")
	assert_true(mini_bar != null and mini_bar.visible, "progress bar persists during research")
	assert_almost_eq(mini_bar.value, 0.5, 0.12, "progress bar tracks world research progress")
	assert_true(menu.get_status_label().text.contains("Researching"), "status keeps Researching mid-way")
	var elapsed: float = _advance_until(world, func() -> bool: return (world.call("get_researched_technologies", PLAYER) as Array).has(&"tech.agriculture"), 15.0)
	assert_true(elapsed > 0.0, "Agriculture finishes through world.advance")
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	agriculture_button = menu.get_tile_button("tech.agriculture")
	var done_badge: Label = agriculture_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(done_badge != null and done_badge.text == "✓", "researched tile shows check badge")
	assert_true(agriculture_button.disabled, "researched tile not clickable")
	assert_almost_eq(agriculture_button.modulate.r, 1.0, 0.02, "researched tile stays bright")
	assert_true(menu.get_tile_tooltip("tech.agriculture").contains("Researched"), "researched tooltip state")
	assert_false(menu.get_status_progress_bar().visible, "status progress clears when research completes")
	assert_true(hud.get_combat_log_entry_texts().has("Agriculture research complete."), "completion logged to the combat log")
	# In-band log toggle opens the log section even while a building is selected.
	hud.set_combat_log_open(true)
	await wait_physics_frames(2)
	assert_true(menu.is_visible_in_tree(), "log section visible")
	assert_eq(menu.get_context(), &"log", "log overrides the menu")
	assert_eq(menu.get_view().get("mode", ""), "list", "log renders as compact rows")
	var log_ids: Array[String] = menu.get_all_tile_ids()
	assert_false(log_ids.is_empty(), "log lists recent entries")
	var newest_row: Button = menu.get_tile_button("log:0")
	assert_not_null(newest_row, "newest log entry on first page")
	var newest_label: Label = newest_row.find_child("RowLabel", true, false) as Label
	assert_true(newest_label != null and newest_label.text.contains("Agriculture research complete"), "newest log entry is the completion message")
	# Selection context change auto-closes the log and restores the building menu.
	await _clear_selection(match_scene)
	assert_false(hud.is_combat_log_open(), "selection change auto-closes the log")
	await _select(match_scene, [camp])
	assert_eq(menu.get_context(), &"building", "building context restored after log auto-close")
	assert_eq(menu.get_active_tab(), &"research", "Research tab restored after auto-close")


func _mini_bar(menu: SkirmishCommandMenu, tile_id: String) -> ProgressBar:
	var button: Button = menu.get_tile_button(tile_id)
	if button == null:
		return null
	return button.get_node_or_null(^"MiniBar") as ProgressBar


func test_campfire_age_page_real_click_progress_and_train_queue() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var town_center: Variant = _owned_building(world, &"building.town_center")
	assert_not_null(town_center, "player starts with a Town Center")
	var feudal_def: Variant = world.call("get_next_age_definition", PLAYER)
	assert_not_null(feudal_def, "Outpost offers Feudal Age next")
	if feudal_def == null:
		return
	var feudal_cost: Dictionary = feudal_def.get("resource_cost") as Dictionary
	var feudal_time: float = float(feudal_def.get("research_time"))
	# Fixture top-up: the authored Feudal cost (250 food) plus training budget
	# must be affordable in this presentation-flow test.
	var current_res: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for kind: String in ["wood", "stone", "gold", "food"]:
		var needed: int = int(feudal_cost.get(kind, 0)) + 100
		var shortfall: int = needed - int(current_res.get(kind, 0))
		if shortfall > 0:
			world.call("deposit_resource", PLAYER, StringName(kind), shortfall)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	await _select(match_scene, [town_center])
	assert_eq(menu.get_tab_ids(), [&"train", &"age", &"hero", &"garrison"], "Town Center hosts Train + Age + Hero recall + Garrison tabs")
	# Real click on the Age tab shows the next-age tile.
	await _click_control(menu.get_tab_button(&"age"))
	await wait_physics_frames(2)
	assert_eq(menu.get_active_tab(), &"age", "real click switches to Age tab")
	assert_eq(menu.get_all_tile_ids(), ["age:age.feudal"], "Outpost Age offers advance to Feudal Age")
	var age_button: Button = menu.get_tile_button("age:age.feudal")
	assert_not_null(age_button, "age tile rendered")
	assert_false(age_button.disabled, "Feudal Age is affordable and unobstructed at start")
	var age_tip: String = menu.get_tile_tooltip("age:age.feudal")
	var authored_cost_in_tip: bool = true
	for kind: String in ["wood", "stone", "gold", "food"]:
		var amount: int = int(feudal_cost.get(kind, 0))
		if amount > 0 and not age_tip.contains("%d %s" % [amount, kind]):
			authored_cost_in_tip = false
	assert_true(
		age_tip.contains("Feudal Age") and authored_cost_in_tip,
		"age tooltip carries target and authored cost: %s" % age_tip
	)
	assert_false(age_button.disabled == true, "age tile is clickable")
	var before: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	await _click_control(age_button)
	assert_true(bool(world.call("is_advancing_age", PLAYER)), "real click on age tile starts advancing")
	var after: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for kind: String in ["wood", "stone", "gold", "food"]:
		assert_eq(
			int(before.get(kind, 0)) - int(after.get(kind, 0)),
			int(feudal_cost.get(kind, 0)),
			"age advance spent authored %s cost" % kind
		)
	await wait_physics_frames(2)
	age_button = menu.get_tile_button("age:age.feudal")
	assert_true(age_button.disabled, "advancing age tile is not clickable")
	assert_almost_eq(age_button.modulate.r, 1.0, 0.02, "active age tile stays bright")
	var mini_bar: ProgressBar = age_button.get_node_or_null(^"MiniBar") as ProgressBar
	assert_true(mini_bar != null and mini_bar.visible, "advancing age tile shows progress bar")
	var badge: Label = age_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(badge != null and badge.text.ends_with("%"), "advancing age tile carries percent badge")
	assert_true(menu.get_status_progress_bar().visible, "status strip shows age advance progress")
	assert_true(menu.get_status_label().text.contains("Advancing"), "status strip names advancing")
	var progress_before: float = mini_bar.value
	world.call("advance", 3.0)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	mini_bar = _mini_bar(menu, "age:age.feudal")
	assert_true(mini_bar != null and mini_bar.value > progress_before, "age tile progress advances with world ticks")
	# No global progression pill leaks into other selections.
	await _select(match_scene, [_soldier(world)])
	assert_eq(menu.get_context(), &"card", "soldier selected during age advance")
	assert_false(menu.get_status_progress_bar().visible, "no age progress pill on unit card")
	assert_false(menu.get_status_label().text.contains("Advancing"), "no age status text on unit card")
	assert_false(menu.get_tab_ids().has(&"age"), "unit card has no Age tab")
	# Back to Town Center: default tab is Train again; Age tab keeps live progress.
	await _select(match_scene, [town_center])
	assert_eq(menu.get_active_tab(), &"train", "reselection returns to default Train tab")
	await _click_control(menu.get_tab_button(&"age"))
	await wait_physics_frames(2)
	mini_bar = _mini_bar(menu, "age:age.feudal")
	assert_true(mini_bar != null and mini_bar.value > progress_before and mini_bar.value < 1.0, "advancing progress persists in Age page")
	# Finish advancing to Feudal Age; Castle Age tile shows blocked prerequisites.
	var elapsed: float = _advance_until(world, func() -> bool:
		var age_def: Variant = world.call("get_current_age_definition", PLAYER)
		return age_def != null and StringName(str(age_def.get("age_id"))) == &"age.feudal"
	, feudal_time + 10.0)
	assert_true(elapsed > 0.0, "age advance completes through world.advance")
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	assert_eq(menu.get_all_tile_ids(), ["age:age.castle"], "Feudal Age offers advance to Castle Age")
	var castle_button: Button = menu.get_tile_button("age:age.castle")
	assert_not_null(castle_button, "Castle Age tile visible")
	assert_true(castle_button.disabled, "Castle Age blocked without Barracks + Blacksmith")
	assert_true(castle_button.modulate.r < 0.75, "blocked Castle Age tile dimmed")
	assert_true(menu.get_tile_tooltip("age:age.castle").contains("Requires Barracks, Blacksmith"), "blocked age tooltip names required buildings")
	assert_false(menu.get_status_progress_bar().visible, "age progress bar hides once idle")
	# Train tab: real click queues a Worker; queue progress shows on tile + strip.
	await _click_control(menu.get_tab_button(&"train"))
	await wait_physics_frames(2)
	assert_eq(menu.get_active_tab(), &"train", "Train tab active")
	var worker_button: Button = menu.get_tile_button("unit.worker")
	assert_not_null(worker_button, "Town Center Worker train tile present")
	var before_worker_train: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	var worker_cost: Dictionary = world.call("get_unit_cost", PLAYER, &"unit.worker") as Dictionary
	if not worker_button.disabled:
		await _click_control(worker_button)
		var queue_raw: Variant = world.call("get_production_queue_entries", int(town_center.get("entity_id")))
		assert_true(queue_raw is Array and not (queue_raw as Array).is_empty(), "real click queues a Worker")
		var after_worker_train: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
		for kind: String in ["wood", "stone", "gold", "food"]:
			assert_eq(
				int(before_worker_train.get(kind, 0)) - int(after_worker_train.get(kind, 0)),
				int(worker_cost.get(kind, 0)),
				"Worker training spent authored %s cost" % kind
			)
		world.call("advance", 2.0)
		match_scene.refresh_hud()
		await wait_physics_frames(2)
		worker_button = menu.get_tile_button("unit.worker")
		var train_bar: ProgressBar = worker_button.get_node_or_null(^"MiniBar") as ProgressBar
		assert_true(train_bar != null and train_bar.visible, "training Worker tile shows progress bar")
		assert_almost_eq(train_bar.value, 0.25, 0.08, "train progress tracks 2s of 8s")
		var train_badge: Label = worker_button.get_node_or_null(^"BadgeLabel") as Label
		assert_true(train_badge != null and train_badge.text.ends_with("%"), "training tile shows percent badge")
		assert_true(menu.get_status_label().text.contains("Worker"), "status strip names the queued unit")
	else:
		assert_true(menu.get_tile_tooltip("unit.worker").contains("Need"), "unaffordable Worker tile explains need")
