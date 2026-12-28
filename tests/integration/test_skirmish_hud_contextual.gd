extends "res://tests/framework/test_case.gd"
## Integration tests for HUD Pass 3e contextual behavior on the real
## SkirmishMatch composition: ONE CommandMenu docked right of the minimap,
## dynamic context switching (worker / building / unit / enemy / empty),
## dangling build-placement cancellation, construction progress, death cleanup,
## band layout at 1600x900 and 1280x720, and wheel paging without camera zoom.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2

const REMOVED_PANEL_NODES: Array[String] = [
	"BuildBar", "TrainPanel", "WorkerPanel", "SelectionPanel",
	"ProgressionCard", "CombatLogPanel", "ControlsCard", "ResearchOverlay",
	"BuildScroll", "TrainScroll", "WorkerScroll", "ResearchScroll", "DrillScroll",
]


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn must load")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	# Enemy selection fixtures sit across the larger map: reveal them by
	# disabling fog for this HUD-context test.
	if world != null and world.has_method("set_match_options"):
		world.call("set_match_options", {"fog_of_war_enabled": false})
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
	for radius: int in range(3, 24):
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


func _place_building(world: Variant, building_id: StringName) -> Variant:
	var workers: Array = _workers(world)
	if workers.is_empty():
		return null
	var worker_ids: Array[int] = []
	for worker: Variant in workers:
		worker_ids.append(int(worker.get("entity_id")))
	var position: Vector3 = _find_build_position(world, building_id)
	if position.x > 9000.0:
		return null
	var placed: Variant = world.call("request_build", PLAYER, worker_ids, building_id, position)
	if placed is Dictionary and bool((placed as Dictionary).get("ok", false)):
		return (placed as Dictionary).get("building")
	return null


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


func _real_wheel(position: Vector2, button: MouseButton) -> void:
	var window: Window = get_scene_tree().root
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	window.push_input(motion)
	await get_scene_tree().process_frame
	var wheel := InputEventMouseButton.new()
	wheel.button_index = button
	wheel.pressed = true
	wheel.factor = 1.0
	wheel.position = position
	wheel.global_position = position
	window.push_input(wheel)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _assert_menu_hidden(hud: SkirmishHud, label: String) -> void:
	assert_false(hud.is_command_menu_visible(), "%s: CommandMenu hidden" % label)
	assert_false(hud.get_command_menu().is_visible_in_tree(), "%s: CommandMenu node hidden" % label)
	assert_eq(hud.get_command_menu_context(), &"hidden", "%s: context is hidden" % label)
	assert_false(hud.is_build_bar_visible(), "%s: legacy build-bar query false" % label)
	assert_false(hud.is_train_panel_visible(), "%s: legacy train-panel query false" % label)


func _select(match_scene: SkirmishMatch, entity: Variant) -> void:
	match_scene.get_selection().select_only(entity)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


func _select_many(match_scene: SkirmishMatch, entities: Array) -> void:
	match_scene.get_selection().select_many(entities)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


func test_command_menu_follows_selection_hides_cleanly_and_cancels_placement() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var selection: SkirmishSelection = match_scene.get_selection()
	_assert_menu_hidden(hud, "no selection")
	for node_name: String in REMOVED_PANEL_NODES:
		assert_null(hud.find_child(node_name, true, false), "legacy node %s is gone" % node_name)
	assert_true(hud.find_children("*", "ScrollContainer", true, false).is_empty(), "no ScrollContainer anywhere in the HUD")
	assert_eq(hud.find_children("*", "SkirmishCommandMenu", true, false).size(), 1, "exactly one CommandMenu")
	var workers: Array = _workers(world)
	var soldier: Variant = _soldier(world, PLAYER)
	var enemy_workers: Array = _workers(world, ENEMY)
	var enemy_worker: Variant = enemy_workers[0] if not enemy_workers.is_empty() else null
	var enemy_buildings: Array = world.call("get_buildings", ENEMY)
	var enemy_building: Variant = enemy_buildings[0] if not enemy_buildings.is_empty() else null
	var enemy_soldier: Variant = _soldier(world, ENEMY)
	assert_greater(float(workers.size()), 0.0, "own workers exist")
	assert_not_null(soldier, "own soldier exists")
	if workers.is_empty() or soldier == null:
		return
	# Own Worker: worker context with Build + Worker tabs, Build default.
	await _select(match_scene, workers[0])
	assert_true(hud.is_command_menu_visible(), "own Worker opens the CommandMenu")
	assert_eq(menu.get_context(), &"worker", "own Worker uses worker context")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker", &"plant"], "Worker tabs are Build + Worker + Plant")
	assert_eq(menu.get_active_tab(), &"build", "Build tab is default")
	assert_true(hud.is_build_bar_visible(), "worker context satisfies legacy build-bar query")
	assert_false(hud.is_train_panel_visible(), "worker context is not a train panel")
	assert_true(menu.get_global_rect().has_point(menu.get_global_rect().get_center()), "menu has a real rect")
	# Real click on a build tile starts placement; selecting a soldier cancels it.
	var tile: Button = hud.get_build_button(&"building.campfire")
	assert_not_null(tile, "Campfire build tile exists")
	if tile == null:
		return
	await _real_click(tile.get_global_rect().get_center())
	assert_true(hud.is_build_mode_active(), "clicking the Campfire tile starts placement")
	assert_true(match_scene.get_build_placer().is_active(), "build placer active after tile click")
	await _select(match_scene, soldier)
	assert_false(match_scene.get_build_placer().is_active(), "losing the last own Worker cancels placement")
	assert_false(hud.is_build_mode_active(), "build mode clears when the menu leaves worker context")
	assert_eq(menu.get_context(), &"card", "own soldier uses identity card context")
	assert_eq(menu.get_tab_ids().size(), 0, "soldier card has no tabs")
	assert_false(hud.is_build_bar_visible(), "soldier-only hides build context")
	# Mixed selection (Worker + soldier) keeps the worker context.
	await _select_many(match_scene, [workers[0], soldier])
	assert_eq(menu.get_context(), &"worker", "mixed selection with an own Worker keeps worker context")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker", &"plant"], "mixed selection keeps worker tabs")
	assert_true(hud.is_build_bar_visible(), "mixed selection keeps Build page")
	# Starting placement then clearing selection cancels it and hides the menu.
	await _select(match_scene, workers[0])
	var second_tile: Button = hud.get_build_button(&"building.resource_camp")
	assert_not_null(second_tile, "Resource Camp tile exists")
	if second_tile != null:
		await _real_click(second_tile.get_global_rect().get_center())
		assert_true(match_scene.get_build_placer().is_active(), "Resource Camp placement active")
		selection.clear()
		match_scene.refresh_hud()
		await wait_physics_frames(2)
		await get_scene_tree().process_frame
		assert_false(match_scene.get_build_placer().is_active(), "clearing selection cancels dangling placement")
		assert_false(hud.is_build_mode_active(), "build mode cleared by empty selection")
		_assert_menu_hidden(hud, "cleared selection")
	# Enemy entities never show own action menus.
	if enemy_worker != null:
		await _select(match_scene, enemy_worker)
		assert_eq(menu.get_context(), &"card", "enemy Worker uses identity card")
		assert_eq(menu.get_tab_ids().size(), 0, "enemy Worker exposes no tabs")
		assert_false(hud.is_build_bar_visible(), "enemy Worker hides build context")
	if enemy_building != null:
		await _select(match_scene, enemy_building)
		assert_eq(menu.get_context(), &"card", "enemy building uses identity card")
		assert_eq(menu.get_tab_ids().size(), 0, "enemy building exposes no tabs")
		assert_true(menu.get_header_kicker_label().text.contains("Enemy"), "enemy building header marked")
	if enemy_soldier != null:
		await _select(match_scene, enemy_soldier)
		assert_eq(menu.get_context(), &"card", "enemy soldier uses identity card")
		assert_eq(menu.get_tab_ids().size(), 0, "enemy soldier exposes no tabs")
	# Own Worker reopens the menu cleanly; empty hides again.
	await _select(match_scene, workers[0])
	assert_eq(menu.get_context(), &"worker", "own Worker reopens worker context")
	selection.clear()
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	_assert_menu_hidden(hud, "cleared selection again")


func test_constructed_buildings_construction_progress_tabs_and_death_cleanup() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var selection: SkirmishSelection = match_scene.get_selection()
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		world.call("deposit_resource", PLAYER, kind, 500)
	# Under-construction Barracks: identity + build progress rows, no tabs.
	var barracks: Variant = _place_building(world, &"building.barracks")
	assert_not_null(barracks, "Barracks placed")
	if barracks == null:
		return
	assert_false(bool(barracks.call("is_constructed")), "fresh Barracks starts under construction")
	await _select(match_scene, barracks)
	assert_eq(menu.get_context(), &"building_progress", "under-construction own building uses build-progress context")
	assert_eq(menu.get_tab_ids().size(), 0, "under-construction building exposes no tabs")
	assert_eq(menu.get_view().get("mode", ""), "list", "build progress renders as compact rows")
	var rows: Array[String] = menu.get_all_tile_ids()
	assert_true(rows.has("info:0") and rows.has("info:1"), "build progress rows present")
	var progress_row: Button = menu.get_tile_button("info:0")
	var progress_label: Label = progress_row.find_child("RowLabel", true, false) as Label
	assert_true(progress_label != null and progress_label.text.contains("Under construction"), "progress row names construction (%s)" % (progress_label.text if progress_label != null else "null"))
	assert_true(menu.get_status_progress_bar().visible, "status strip shows build progress bar")
	assert_true(menu.get_status_label().text.contains("Under construction"), "status strip names construction")
	assert_false(hud.is_train_panel_visible(), "under-construction building has no Train page")
	assert_false(hud.is_build_bar_visible(), "under-construction building has no Build page")
	# Finish construction: Barracks hosts Train + Research, never Age.
	var elapsed: float = _advance_until(world, func() -> bool: return bool(barracks.call("is_constructed")), 120.0)
	assert_true(elapsed >= 0.0, "Barracks finishes construction")
	await _select(match_scene, barracks)
	assert_eq(menu.get_tab_ids(), [&"train", &"research", &"upgrade"], "Barracks tabs are Train + Research + Upgrade")
	assert_eq(menu.get_active_tab(), &"train", "Train is the default building tab")
	assert_greater(float(hud.get_train_button_ids().size()), 0.0, "Barracks exposes a non-empty train roster")
	assert_false(menu.get_all_tile_ids().has("age:age.feudal"), "Age tile never leaks into Barracks")
	await _click_control(menu.get_tab_button(&"research"))
	await wait_physics_frames(2)
	assert_eq(menu.get_active_tab(), &"research", "Research tab clickable")
	var research_ids: Array[String] = menu.get_all_tile_ids()
	assert_true(research_ids.has("tech.chain_mail") or research_ids.has("tech.conscription"), "Barracks research lists its hosted techs")
	assert_false(research_ids.has("tech.agriculture"), "Resource Camp tech never appears on Barracks")
	# Resource Camp: Research only (no train, no age).
	var camp: Variant = _place_building(world, &"building.resource_camp")
	assert_not_null(camp, "Resource Camp placed")
	if camp != null:
		_advance_until(world, func() -> bool: return bool(camp.call("is_constructed")), 90.0)
		await _select(match_scene, camp)
		assert_eq(menu.get_tab_ids(), [&"research"], "Resource Camp shows Research only")
		assert_eq(menu.get_active_tab(), &"research", "Research active by default on Resource Camp")
		assert_true(menu.get_all_tile_ids().has("tech.agriculture"), "Agriculture hosted by Resource Camp")
		assert_false(menu.get_all_tile_ids().has("tech.chain_mail"), "Blacksmith tech never appears on Resource Camp")
	# Own non-training Field: identity card only, no tabs.
	var field: Variant = _place_building(world, &"building.field")
	assert_not_null(field, "Field placed")
	if field != null:
		_advance_until(world, func() -> bool: return bool(field.call("is_constructed")), 90.0)
		await _select(match_scene, field)
		assert_eq(menu.get_context(), &"building", "Field uses building identity card")
		assert_eq(menu.get_tab_ids().size(), 0, "Field exposes no action tabs")
		assert_true(hud.get_selection_title().to_lower().contains("field"), "Field title shown (%s)" % hud.get_selection_title())
		assert_false(menu.get_header_status_label().text.strip_edges().is_empty(), "Field shows a status line (%s)" % menu.get_header_status_label().text)
		assert_false(hud.is_train_panel_visible(), "Field hides Train page")
		assert_false(hud.is_build_bar_visible(), "Field hides Build page")
	# Starting Town Center trains Workers and hosts Age: Train + Age.
	var own_buildings: Array = world.call("get_buildings", PLAYER)
	var town_center: Variant = null
	for building: Variant in own_buildings:
		var definition: Variant = building.call("get_definition") if building != null and is_instance_valid(building) else null
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			town_center = building
			break
	assert_not_null(town_center, "own Town Center exists")
	if town_center != null:
		await _select(match_scene, town_center)
		assert_eq(menu.get_tab_ids().slice(0, 2), [&"train", &"age"], "Town Center tabs start with Train + Age")
		assert_true(menu.get_tab_ids().has(&"garrison"), "Town Center exposes the Garrison tab")
		assert_true(menu.get_tab_ids().has(&"train") and menu.get_tab_ids().has(&"age"), "Town Center exposes Train and Age tabs")
		assert_false(menu.get_tab_ids().has(&"research"), "Town Center hosts no technologies in Outpost Age")
	# Watchtower exposes its Upgrade + Garrison tabs.
	var tower: Variant = _place_building(world, &"building.watchtower")
	assert_not_null(tower, "Watchtower placed")
	if tower != null:
		_advance_until(world, func() -> bool: return bool(tower.call("is_constructed")), 90.0)
		await _select(match_scene, tower)
		assert_eq(menu.get_tab_ids(), [&"upgrade", &"garrison"], "Watchtower exposes Upgrade + Garrison tabs")
		assert_true(hud.is_upgrade_option_visible(), "upgrade option exposed in Upgrade tab")
	# Selected unit death prunes selection and hides the menu cleanly.
	var workers: Array = _workers(world)
	if not workers.is_empty():
		var doomed: Variant = workers[0]
		await _select(match_scene, doomed)
		assert_true(hud.is_command_menu_visible(), "Worker selected before death")
		doomed.call("get_state").call("apply_damage", 100000.0)
		world.call("advance", 0.2)
		selection.prune_invalid()
		match_scene.refresh_hud()
		await wait_physics_frames(2)
		_assert_menu_hidden(hud, "selected Worker died")
	# Selected enemy building death hides the menu too.
	var enemy_buildings: Array = world.call("get_buildings", ENEMY)
	if not enemy_buildings.is_empty():
		var enemy_camp: Variant = enemy_buildings[0]
		await _select(match_scene, enemy_camp)
		assert_true(menu.is_visible_in_tree(), "enemy Town Center selected")
		enemy_camp.call("get_state").call("apply_damage", 100000.0)
		world.call("advance", 0.2)
		selection.prune_invalid()
		match_scene.refresh_hud()
		await wait_physics_frames(2)
		_assert_menu_hidden(hud, "destroyed enemy selection")



func _set_viewport_size(size: Vector2i) -> void:
	var window: Window = get_scene_tree().root
	if window.content_scale_size != size:
		window.content_scale_size = size
	if window.size != size:
		window.size = size
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _assert_band(hud: SkirmishHud, menu: SkirmishCommandMenu, viewport: Vector2, label: String) -> void:
	var viewport_rect := Rect2(Vector2.ZERO, viewport)
	var minimap: Control = hud.get_minimap()
	var minimap_rect: Rect2 = minimap.get_global_rect()
	var menu_rect: Rect2 = menu.get_global_rect()
	assert_almost_eq(minimap_rect.end.y, viewport.y - 20.0, 1.0, "%s: minimap 20 px from bottom" % label)
	assert_almost_eq(minimap_rect.size.y, 216.0, 1.0, "%s: minimap 216 px tall" % label)
	assert_true(menu.is_visible_in_tree(), "%s: CommandMenu visible for layout check" % label)
	assert_true(viewport_rect.encloses(menu_rect), "%s: menu fits viewport (%s)" % [label, menu_rect])
	assert_almost_eq(menu_rect.position.x, minimap_rect.end.x + 10.0, 0.6, "%s: menu starts 10 px right of minimap" % label)
	assert_almost_eq(menu_rect.end.x, viewport.x - 20.0, 0.6, "%s: menu ends at the 20 px right margin" % label)
	assert_almost_eq(menu_rect.position.y, minimap_rect.position.y, 0.6, "%s: menu top aligns with minimap top" % label)
	assert_almost_eq(menu_rect.end.y, minimap_rect.end.y, 0.6, "%s: menu bottom aligns with minimap bottom" % label)
	assert_almost_eq(menu_rect.size.y, minimap_rect.size.y, 0.6, "%s: menu shares minimap height" % label)
	assert_false(menu_rect.intersects(minimap_rect), "%s: menu never overlaps minimap" % label)
	for other: Control in [hud.get_match_strip(), hud.get_top_right_bar(), hud.get_resource_column()]:
		assert_not_null(other, "%s: %s exists" % [label, other.name if other != null else "HUD card"])
		if other != null:
			assert_false(menu_rect.intersects(other.get_global_rect()), "%s: menu clear of %s" % [label, other.name])
	var toast: Control = hud.get_node(^"%FeedbackToast") as Control
	if toast.visible:
		assert_false(menu_rect.intersects(toast.get_global_rect()), "%s: menu clear of FeedbackToast" % label)
	for removed_name: String in ["CombatLogButton", "HelpToggleTile", "HudToggleTile"]:
		assert_null(hud.find_child(removed_name, true, false), "%s: bottom-right button %s is absent" % [label, removed_name])
	assert_false(hud._is_point_over_visible_card(Vector2(viewport.x - 6.0, viewport.y - 10.0)), "%s: bottom-right corner stays clean" % label)
	assert_true(menu_rect.encloses(menu.get_tiles_grid().get_global_rect()), "%s: tiles grid inside menu" % label)
	for tab_id: StringName in menu.get_tab_ids():
		var tab_button: Button = menu.get_tab_button(tab_id)
		if tab_button != null and tab_button.is_visible_in_tree():
			assert_true(menu_rect.encloses(tab_button.get_global_rect()), "%s: tab %s inside menu" % [label, tab_id])
	for tile_id: String in menu.get_tile_ids():
		var tile_button: Button = menu.get_tile_button(tile_id)
		if tile_button != null and tile_button.is_visible_in_tree():
			assert_true(menu_rect.encloses(tile_button.get_global_rect()), "%s: tile %s inside menu" % [label, tile_id])
	assert_true(hud.find_children("*", "ScrollContainer", true, false).is_empty(), "%s: still zero ScrollContainers" % label)


func test_bottom_band_layout_and_wheel_paging_at_two_resolutions() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var workers: Array = _workers(world)
	assert_greater(float(workers.size()), 0.0, "own Worker exists")
	if workers.is_empty():
		return
	var campfire: Variant = null
	for building: Variant in world.call("get_buildings", PLAYER):
		var definition: Variant = building.call("get_definition") if building != null and is_instance_valid(building) else null
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.campfire":
			campfire = building
			break
	await _select(match_scene, workers[0])
	assert_eq(menu.get_context(), &"worker", "Worker selected for layout test")
	for target: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		await _set_viewport_size(target)
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		await get_scene_tree().process_frame
		var tag: String = "worker@%dx%d" % [target.x, target.y]
		var viewport := Vector2(target)
		hud.show_feedback("Layout toast", false)
		await get_scene_tree().process_frame
		_assert_band(hud, menu, viewport, tag)
		# Build roster has two pages; wheel over the menu flips pages and is consumed.
		assert_eq(menu.get_page_count(), 2, "%s: Build roster pages into 2 pages" % tag)
		assert_eq(menu.get_page(), 0, "%s: starts on page 1" % tag)
		var zoom_before: float = float(rig.get("_distance_target"))
		var center: Vector2 = menu.get_global_rect().get_center()
		await _real_wheel(center, MOUSE_BUTTON_WHEEL_DOWN)
		assert_eq(menu.get_page(), 1, "%s: wheel down over menu turns to page 2" % tag)
		assert_almost_eq(float(rig.get("_distance_target")), zoom_before, 0.001, "%s: wheel over menu never zooms" % tag)
		var page_two_ids: Array[String] = menu.get_tile_ids()
		assert_greater(float(page_two_ids.size()), 0.0, "%s: page 2 carries tiles" % tag)
		await _real_wheel(center, MOUSE_BUTTON_WHEEL_DOWN)
		assert_eq(menu.get_page(), 1, "%s: wheel down clamps on the last page" % tag)
		assert_almost_eq(float(rig.get("_distance_target")), zoom_before, 0.001, "%s: clamped wheel stays consumed" % tag)
		await _real_wheel(center, MOUSE_BUTTON_WHEEL_UP)
		assert_eq(menu.get_page(), 0, "%s: wheel up returns to page 1" % tag)
		assert_almost_eq(float(rig.get("_distance_target")), zoom_before, 0.001, "%s: wheel up over menu never zooms" % tag)
		await _real_wheel(center, MOUSE_BUTTON_WHEEL_UP)
		assert_eq(menu.get_page(), 0, "%s: wheel up clamps on the first page" % tag)
		assert_almost_eq(float(rig.get("_distance_target")), zoom_before, 0.001, "%s: first-page clamp stays consumed" % tag)
		# Pager dot / label are visible and inside the band.
		assert_true(menu.get_global_rect().encloses(menu.get_pager_label().get_global_rect()), "%s: pager label inside menu" % tag)
		assert_true(menu.get_pager_label().text.begins_with("1/2"), "%s: pager label shows 1/2" % tag)
		# Campfire context keeps the same docked band.
		if campfire != null:
			await _select(match_scene, campfire)
			match_scene.refresh_hud()
			await get_scene_tree().process_frame
			await get_scene_tree().process_frame
			assert_eq(menu.get_active_tab(), &"train", "%s: Campfire defaults to Train" % tag)
			_assert_band(hud, menu, viewport, "campfire@%dx%d" % [target.x, target.y])
			await _select(match_scene, workers[0])
			match_scene.refresh_hud()
			await get_scene_tree().process_frame
			await get_scene_tree().process_frame
	# Wheel over the world (outside the menu) still reaches the camera.
	var world_point := Vector2(800.0, 300.0)
	var zoom_world_before: float = float(rig.get("_distance_target"))
	var page_world_before: int = menu.get_page()
	await _real_wheel(world_point, MOUSE_BUTTON_WHEEL_UP)
	await get_scene_tree().process_frame
	assert_eq(menu.get_page(), page_world_before, "wheel over the world never flips menu pages")
	assert_true(not is_equal_approx(float(rig.get("_distance_target")), zoom_world_before), "wheel over the world zooms the camera")
	# Restore the default logical viewport.
	var root: Window = get_scene_tree().root
	root.content_scale_size = Vector2i(0, 0)
	root.size = Vector2i(1600, 900)
	await wait_physics_frames(3)
	assert_eq(root.get_visible_rect().size, Vector2(1600.0, 900.0), "logical viewport restored to 1600x900")
