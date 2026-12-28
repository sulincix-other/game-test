extends "res://tests/framework/test_case.gd"
## Integration tests for the HUD full-screen inspect menu on the real
## SkirmishMatch composition: right-clicking command-menu tiles (build, train,
## research, age, upgrade, hero skill, recall, specialization, drill) and the
## selection card / hero header opens the correct full-viewport inspect page
## without firing the tile action, spending resources or closing the menu;
## left-click behavior stays unchanged; while open the overlay blocks world,
## camera, HUD and hotkeys, closes on Esc/X/Close, restores pause state and
## coexists with Help, pause menu and result overlays at 1600x900 and 1280x720.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const SEED: int = 4242


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", SEED, &"duel", {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
	})
	MatchSetupState.resolve_and_store(SEED)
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
	var hud: SkirmishHud = match_scene.get_hud()
	hud.onboarding_hints_enabled = false
	hud.dismiss_onboarding_hints()
	hud.show_feedback("", false)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _workers(world: Variant, player_id: int = PLAYER) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and is_instance_valid(unit) and bool(unit.call("is_worker")):
			result.append(unit)
	return result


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


func _build_and_finish(match_scene: SkirmishMatch, building_id: StringName) -> Variant:
	var world: Variant = match_scene.get_world()
	var worker_ids: Array[int] = []
	for worker: Variant in _workers(world):
		worker_ids.append(int(worker.get("entity_id")))
	var position: Vector3 = _find_build_position(world, building_id)
	var result: Variant = world.call("request_build", PLAYER, worker_ids, building_id, position)
	if not (result is Dictionary and bool((result as Dictionary).get("ok", false))):
		return null
	var building: Variant = _owned_building(world, building_id)
	_advance_until(world, func() -> bool: return building != null and bool(building.call("is_constructed")), 90.0)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	return building


func _select(match_scene: SkirmishMatch, entities: Array) -> void:
	match_scene.get_selection().select_many(entities)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


func _wait_frames(count: int = 2) -> void:
	for _index: int in range(maxi(count, 1)):
		await get_scene_tree().process_frame


func _push_button(position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = position
	event.global_position = position
	if pressed and button == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	if pressed and button == MOUSE_BUTTON_RIGHT:
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	get_scene_tree().root.push_input(event)


func _real_click(position: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var window: Window = get_scene_tree().root
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	window.push_input(motion)
	await _wait_frames(1)
	_push_button(position, button, true)
	await _wait_frames(1)
	_push_button(position, button, false)
	await _wait_frames(2)


func _click_control(control: Control, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	if control == null:
		return
	await _real_click(control.get_global_rect().get_center(), button)


func _push_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)


func _push_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await _wait_frames(1)


func _section_titles(page: Dictionary) -> Array[String]:
	var titles: Array[String] = []
	for raw: Variant in page.get("sections", []) as Array:
		if raw is Dictionary:
			titles.append(str((raw as Dictionary).get("title", "")))
	return titles


func _resources(world: Variant) -> Dictionary:
	return (world.call("get_player_resources", PLAYER) as Dictionary).duplicate(true)

func _assert_inspect_layout(hud: SkirmishHud, context: String) -> void:
	var overlay: InspectOverlay = hud.get_inspect_overlay()
	assert_not_null(overlay, "%s: inspect overlay exists" % context)
	if overlay == null:
		return
	assert_true(overlay.is_open(), "%s: overlay reports open" % context)
	assert_eq(overlay.layer, 46, "%s: overlay draws above Help and HUD" % context)
	assert_eq(overlay.process_mode, Node.PROCESS_MODE_ALWAYS, "%s: overlay processes while paused" % context)
	var root_control: Control = overlay.get_overlay_root()
	var viewport_size: Vector2 = overlay.get_viewport().get_visible_rect().size
	assert_not_null(root_control, "%s: root control exists" % context)
	if root_control != null:
		assert_eq(root_control.mouse_filter, Control.MOUSE_FILTER_STOP, "%s: root consumes mouse input" % context)
		assert_almost_eq(root_control.size.x, viewport_size.x, 1.0, "%s: root spans viewport width" % context)
		assert_almost_eq(root_control.size.y, viewport_size.y, 1.0, "%s: root spans viewport height" % context)
	assert_not_null(overlay.get_backdrop(), "%s: backdrop exists" % context)
	if overlay.get_backdrop() != null:
		assert_eq(overlay.get_backdrop().mouse_filter, Control.MOUSE_FILTER_STOP, "%s: backdrop blocks clicks" % context)
		assert_greater(overlay.get_backdrop().color.a, 0.7, "%s: backdrop dims the match" % context)
	var panel_rect: Rect2 = overlay.get_panel_rect()
	assert_true(
		Rect2(Vector2.ZERO, viewport_size).grow(0.5).encloses(panel_rect),
		"%s: panel fits the viewport (%s in %s)" % [context, str(panel_rect), str(viewport_size)]
	)
	assert_true(panel_rect.size.x >= viewport_size.x - 64.0, "%s: panel is nearly full width: %s" % [context, str(panel_rect.size)])
	assert_true(panel_rect.size.y >= InspectOverlay.PANEL_MIN_HEIGHT - 1.0, "%s: panel keeps minimum readable height: %s" % [context, str(panel_rect.size)])
	assert_true(panel_rect.size.y <= viewport_size.y - 36.0 + 1.0, "%s: panel fits the viewport: %s" % [context, str(panel_rect.size)])
	assert_not_null(overlay.get_scroll(), "%s: content scroll exists" % context)
	if overlay.get_scroll() != null:
		assert_eq(overlay.get_scroll().horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED, "%s: no horizontal scroll" % context)
		assert_eq(overlay.get_scroll().vertical_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_ALWAYS, "%s: vertical scrollbar stays discoverable" % context)
		assert_greater(overlay.get_scroll().size.y, 120.0, "%s: scroll area has usable height" % context)
	var labels: Array[Label] = []
	_collect_labels(root_control, labels)
	assert_false(labels.is_empty(), "%s: rendered labels exist" % context)
	for label: Label in labels:
		assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING, "%s: %s never abbreviates" % [context, label.name])
		assert_false(label.text.contains("...") or label.text.contains("…"), "%s: %s has no ellipsis" % [context, label.name])


func _collect_labels(node: Node, out: Array[Label]) -> void:
	if node is Label:
		out.append(node as Label)
	for child: Node in node.get_children():
		_collect_labels(child, out)


func _page_section_text(page: Dictionary, section_id: String) -> String:
	for raw: Variant in page.get("sections", []) as Array:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == section_id:
			return InspectContentBuilder.flatten_page_text({"sections": [raw]})
	return ""


func test_right_click_build_train_and_age_tiles_open_inspect_without_actions() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var overlay: InspectOverlay = hud.get_inspect_overlay()
	assert_not_null(overlay, "HUD hosts the inspect overlay")
	if overlay == null:
		return
	var toggled: Array[bool] = []
	hud.inspect_toggled.connect(func(open: bool) -> void: toggled.append(open))
	var builds: Array[StringName] = []
	hud.build_button_pressed.connect(func(building_id: StringName) -> void: builds.append(building_id))
	var trains: Array[StringName] = []
	hud.train_button_pressed.connect(func(unit_id: StringName) -> void: trains.append(unit_id))
	var age_starts: Array[int] = []
	hud.age_advance_requested.connect(func() -> void: age_starts.append(1))
	await _select(match_scene, _workers(world))
	assert_eq(menu.get_context(), &"worker", "worker selected opens the worker command menu")
	assert_eq(hud.get_active_tab(), &"build", "Build tab is active by default")
	var resources_before: Dictionary = _resources(world)

	# Right-click the Barracks build tile: full-screen building page, no placement.
	var barracks_button: Button = hud.get_build_button(&"building.barracks")
	assert_not_null(barracks_button, "Barracks tile rendered")
	await _click_control(barracks_button, MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on a build tile opens inspect")
	assert_true(get_scene_tree().paused, "inspect pauses the scene tree")
	assert_eq(toggled, [true], "inspect_toggled(true) emitted once")
	await _wait_frames(2)
	await _assert_inspect_layout(hud, "build tile")
	var build_page: Dictionary = overlay.get_page()
	assert_eq(build_page.get("kind"), &"building", "build tile inspects a building")
	assert_eq(build_page.get("title"), "Barracks", "build tile page names Barracks")
	assert_true(_section_titles(build_page).has("CONSTRUCTION & ATTRIBUTES"), "building page lists construction")
	assert_true(overlay.get_page_text().contains("Prerequisites"), "building page carries structured data")
	assert_true(overlay.get_rendered_texts().has("Barracks"), "rendered labels show the building name")
	assert_true(overlay.get_close_button().has_focus(), "close X receives keyboard focus on open")
	assert_true(builds.is_empty(), "right-click never emits build_button_pressed")
	assert_false(hud.is_build_mode_active(), "right-click never enters build placement")
	assert_eq(menu.get_context(), &"worker", "menu context stays on the Worker")
	assert_eq(hud.get_active_tab(), &"build", "active tab unchanged by inspect")
	assert_eq(_resources(world), resources_before, "right-click spends no resources")
	assert_false(match_scene.is_pause_menu_open(), "Esc path does not open the pause menu")

	# Esc closes inspect and restores gameplay state.
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes inspect")
	assert_false(get_scene_tree().paused, "Esc restores the tree pause state")
	assert_eq(toggled, [true, false], "inspect_toggled(false) emitted on close")
	assert_false(match_scene.is_pause_menu_open(), "Esc closed inspect instead of opening pause")
	assert_eq(hud.get_active_tab(), &"build", "menu tab survives inspect")

	# Left-click on the same tile still starts placement.
	await _click_control(barracks_button, MOUSE_BUTTON_LEFT)
	assert_true(hud.is_build_mode_active(), "left-click still starts build placement")
	assert_eq(builds, [&"building.barracks"], "left-click still emits the build intent")
	var placer: SkirmishBuildPlacer = match_scene.get_build_placer()
	if placer != null and placer.is_active():
		placer.cancel(false)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	assert_eq(_resources(world), resources_before, "cancelled placement spends nothing")

	# Right-click also works on a dimmed/disabled build tile.
	var disabled_id: String = ""
	for tile_id: String in menu.get_tile_ids():
		var tile_button: Button = menu.get_tile_button(tile_id)
		if tile_button != null and tile_button.disabled:
			disabled_id = tile_id
			break
	assert_false(disabled_id.is_empty(), "a locked/disabled build tile exists on page 1")
	if not disabled_id.is_empty():
		await _click_control(menu.get_tile_button(disabled_id), MOUSE_BUTTON_RIGHT)
		assert_true(hud.is_inspect_open(), "right-click on a dimmed tile opens inspect (%s)" % disabled_id)
		await _wait_frames(2)
		assert_eq(overlay.get_page().get("kind"), &"building", "disabled tile inspects its building")
		assert_false(str(overlay.get_page().get("title", "")).is_empty(), "disabled tile page has a title")
		assert_true(builds.size() == 1, "right-click on a disabled tile fires no action")
		await _real_click(overlay.get_done_button().get_global_rect().get_center())
		assert_false(hud.is_inspect_open(), "Close button closes inspect")
		assert_false(get_scene_tree().paused, "Close button restores the tree pause state")

	# Town Center Train tab: right-click Worker shows the effective wood/food mix.
	var town_center: Variant = _owned_building(world, &"building.town_center")
	assert_not_null(town_center, "player starts with a Town Center")
	await _select(match_scene, [town_center])
	assert_eq(menu.get_context(), &"building", "Town Center opens building context")
	assert_eq(hud.get_active_tab(), &"train", "Train tab is default for the Town Center")
	var queue_before: Array = (world.call("get_production_queue_entries", int(town_center.get("entity_id"))) as Array).duplicate(true)
	var worker_button: Button = hud.get_train_button(&"unit.worker")
	assert_not_null(worker_button, "Worker train tile present")
	await _click_control(worker_button, MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on a train tile opens inspect")
	await _wait_frames(2)
	var worker_page: Dictionary = overlay.get_page()
	assert_eq(worker_page.get("kind"), &"unit", "train tile inspects the unit")
	assert_eq(worker_page.get("title"), "Worker", "train tile page names the Worker")
	var training_text: String = _page_section_text(worker_page, "training")
	assert_true(training_text.contains("15 wood, 35 food"), "Worker inspect shows Aurelith 15 wood + 35 food cost")
	assert_false(training_text.to_lower().contains("stone"), "Worker inspect cost has no stone")
	assert_false(training_text.to_lower().contains("gold"), "Worker inspect cost has no gold")
	assert_true(overlay.get_rendered_texts().has("15 wood, 35 food"), "Worker cost is rendered on screen")
	assert_true(trains.is_empty(), "right-click never emits train_button_pressed")
	assert_eq(
		(world.call("get_production_queue_entries", int(town_center.get("entity_id"))) as Array), queue_before,
		"right-click never queues a unit"
	)
	assert_eq(_resources(world), resources_before, "right-click train tile spends nothing")
	await _real_click(overlay.get_close_button().get_global_rect().get_center())
	assert_false(hud.is_inspect_open(), "header close X closes inspect")
	assert_false(get_scene_tree().paused, "X close restores the tree pause state")

	# Age tab: right-click the advance tile opens the age page without advancing.
	hud.select_command_tab(&"age")
	await _wait_frames(2)
	assert_eq(hud.get_active_tab(), &"age", "Age tab selected")
	var age_tile_id: String = ""
	for tile_id: String in menu.get_all_tile_ids():
		if tile_id.begins_with("age:"):
			age_tile_id = tile_id
			break
	assert_false(age_tile_id.is_empty(), "an age tile is rendered")
	if not age_tile_id.is_empty():
		await _click_control(menu.get_tile_button(age_tile_id), MOUSE_BUTTON_RIGHT)
		assert_true(hud.is_inspect_open(), "right-click on an age tile opens inspect")
		await _wait_frames(2)
		var age_page: Dictionary = overlay.get_page()
		assert_eq(age_page.get("kind"), &"age", "age tile inspects an age")
		assert_true(str(age_page.get("title", "")).contains("Age"), "age page title names the age")
		assert_true(overlay.get_page_text().contains("Advance time"), "age page shows advance data")
		assert_true(overlay.get_page_text().contains("Unlocks units"), "age page lists unlocks")
		assert_true(age_starts.is_empty(), "right-click never emits age_advance_requested")
		assert_false(bool(world.call("is_advancing_age", PLAYER)), "right-click does not start an age advance")
		assert_eq(_resources(world), resources_before, "right-click age tile spends nothing")
		await _push_key(KEY_ESCAPE)
		assert_false(hud.is_inspect_open(), "Esc closes the age inspect page")

func test_right_click_hero_skill_recall_and_selection_cards_open_inspect() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var overlay: InspectOverlay = hud.get_inspect_overlay()
	assert_not_null(overlay, "HUD hosts the inspect overlay")
	if overlay == null:
		return
	var skill_requests: Array[StringName] = []
	hud.hero_skill_requested.connect(func(ability_id: StringName) -> void: skill_requests.append(ability_id))
	var recall_requests: Array[int] = []
	hud.hero_recall_requested.connect(func() -> void: recall_requests.append(1))

	# Own hero selected: Hero skills tab.
	var hero: Variant = world.call("get_hero_unit", PLAYER)
	assert_not_null(hero, "player has a nation hero")
	await _select(match_scene, [hero])
	assert_eq(menu.get_context(), &"hero", "own hero opens the hero skills context")
	assert_eq(hud.get_active_tab(), &"hero", "Hero tab active")
	var skill_tile_ids: Array[String] = hud.get_hero_skill_tile_ids()
	assert_false(skill_tile_ids.is_empty(), "hero skill tiles rendered")
	var warhorse_tile: String = "hero_skill:ability.warhorse"
	if not skill_tile_ids.has(warhorse_tile):
		warhorse_tile = skill_tile_ids[0]
	var warhorse_button: Button = menu.get_tile_button(warhorse_tile)
	assert_not_null(warhorse_button, "hero skill tile button exists")
	await _click_control(warhorse_button, MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on a hero skill tile opens inspect")
	await _wait_frames(2)
	await _assert_inspect_layout(hud, "hero skill tile")
	var skill_page: Dictionary = overlay.get_page()
	assert_eq(skill_page.get("kind"), &"ability", "hero skill tile inspects an ability")
	if warhorse_tile == "hero_skill:ability.warhorse":
		assert_eq(skill_page.get("title"), "Warhorse", "Warhorse skill page title")
		assert_true(overlay.get_page_text().contains("+45%"), "Warhorse page explains the mount bonus")
		assert_true(overlay.get_page_text().contains("Cooldown"), "ability page lists cooldown")
		assert_true(overlay.get_page_text().contains("Heroes"), "ability page lists heroes")
	assert_true(skill_requests.is_empty(), "right-click never emits hero_skill_requested")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes the hero skill inspect page")

	# Right-click on the selection card / hero status header inspects the hero.
	var header: Control = menu.get_header_panel()
	assert_not_null(header, "command menu exposes its identity header panel")
	assert_eq(header.mouse_filter, Control.MOUSE_FILTER_STOP, "identity header receives right-clicks")
	var header_name: Label = menu.get_header_name_label()
	await _real_click(header_name.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on the hero status header opens inspect")
	assert_true(get_scene_tree().paused, "header inspect pauses the tree")
	await _wait_frames(2)
	var hero_page: Dictionary = overlay.get_page()
	assert_eq(hero_page.get("kind"), &"hero", "hero header inspects the selected hero")
	assert_eq(hero_page.get("title"), "Aurelith Dawnmarshal", "hero page names the nation hero")
	var hero_text: String = overlay.get_page_text()
	for expected: String in [
		"Aurelith Compact", "Commander", "+45% move speed while mounted", "150 gold, 100 food",
		"Dawn Benediction", "CURRENT SELECTION", "HP ",
	]:
		assert_true(hero_text.contains(expected), "hero inspect page contains %s" % expected)
	var target: Dictionary = hud.get_inspect_target()
	assert_eq(target.get("kind"), &"hero", "resolved inspect target kind is hero")
	assert_eq(str(target.get("id", "")), "hero.aurelith_dawnmarshal", "resolved inspect target id is the hero")
	assert_eq(match_scene.get_selection().get_selected(), [hero], "inspect never changes the selection")
	assert_true(skill_requests.is_empty(), "header inspect never fires hero skills")
	await _real_click(overlay.get_close_button().get_global_rect().get_center())
	assert_false(hud.is_inspect_open(), "X closes the hero inspect page")
	assert_false(get_scene_tree().paused, "hero inspect close restores pause state")

	# Town Center Hero tab: right-click the recall tile inspects recall.
	var town_center: Variant = _owned_building(world, &"building.town_center")
	assert_not_null(town_center, "Town Center exists")
	await _select(match_scene, [town_center])
	hud.select_command_tab(&"hero")
	await _wait_frames(2)
	assert_eq(hud.get_active_tab(), &"hero", "Town Center Hero tab selected")
	var recall_button: Button = menu.get_tile_button("recall_hero")
	assert_not_null(recall_button, "recall tile rendered on the Town Center Hero tab")
	await _click_control(recall_button, MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on the recall tile opens inspect")
	await _wait_frames(2)
	var recall_page: Dictionary = overlay.get_page()
	assert_eq(recall_page.get("kind"), &"recall", "recall tile inspects the recall feature")
	assert_true(str(recall_page.get("title", "")).contains("Recall"), "recall page title names recall")
	var recall_text: String = overlay.get_page_text()
	assert_true(recall_text.contains("Town Center") and recall_text.contains("Hero tab"), "recall page explains where to recall")
	assert_true(recall_text.contains("150 gold, 100 food"), "recall page shows the authored recall cost")
	assert_true(recall_text.contains("fallen hero"), "recall page explains the fallen-hero requirement")
	assert_true(recall_requests.is_empty(), "right-click never emits hero_recall_requested")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes the recall inspect page")

	# Right-click on the building selection card/header inspects the Town Center.
	header_name = menu.get_header_name_label()
	await _real_click(header_name.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on the Town Center card opens inspect")
	await _wait_frames(2)
	var building_page: Dictionary = overlay.get_page()
	assert_eq(building_page.get("kind"), &"building", "Town Center card inspects the building")
	assert_eq(building_page.get("title"), "Town Center", "building card names Town Center")
	var building_text: String = overlay.get_page_text()
	assert_true(building_text.contains("Wood, Stone, Gold, Food"), "Town Center page lists drop-off kinds")
	assert_true(building_text.contains("Trains"), "Town Center page lists trained units")
	assert_true(building_text.contains("CURRENT SELECTION"), "selected building page shows current selection")
	assert_true(recall_requests.is_empty(), "building card inspect fires no recall intent")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes the building card inspect page")

	# Worker selection card and multi-worker header inspect the worker.
	var workers: Array = _workers(world)
	assert_false(workers.is_empty(), "player has workers")
	await _select(match_scene, [workers[0]])
	header_name = menu.get_header_name_label()
	await _real_click(header_name.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on a worker selection card opens inspect")
	await _wait_frames(2)
	var worker_page: Dictionary = overlay.get_page()
	assert_eq(worker_page.get("kind"), &"unit", "worker card inspects a unit")
	assert_eq(worker_page.get("title"), "Worker", "worker card names Worker")
	assert_true(overlay.get_page_text().contains("15 wood, 35 food"), "worker selection card shows the effective wood/food mix")
	assert_true(overlay.get_page_text().contains("CURRENT SELECTION"), "worker card carries the selected HP/status block")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes the worker card inspect page")
	if workers.size() >= 2:
		await _select(match_scene, [workers[0], workers[1]])
		assert_true(str(menu.get_header_kicker_label().text).contains("Workers"), "two workers group header names Workers")
		await _real_click(menu.get_header_name_label().get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		assert_true(hud.is_inspect_open(), "right-click on the multi-unit selection card opens inspect")
		await _wait_frames(2)
		assert_eq(overlay.get_page().get("kind"), &"unit", "single-type worker group inspects the Worker")
		assert_eq(overlay.get_page().get("title"), "Worker", "group card names Worker")
		await _push_key(KEY_ESCAPE)
		assert_false(hud.is_inspect_open(), "Esc closes the group card inspect page")

func test_right_click_research_specialize_drill_and_upgrade_tiles_open_inspect() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var overlay: InspectOverlay = hud.get_inspect_overlay()
	assert_not_null(overlay, "HUD hosts the inspect overlay")
	if overlay == null:
		return
	var research_starts: Array[StringName] = []
	hud.research_requested.connect(func(tech_id: StringName) -> void: research_starts.append(tech_id))
	var spec_starts: Array[StringName] = []
	hud.specialize_button_pressed.connect(func(spec_id: StringName) -> void: spec_starts.append(spec_id))
	var drill_starts: Array[Dictionary] = []
	hud.drill_button_pressed.connect(func(entity_id: int, unit_id: StringName) -> void: drill_starts.append({"entity_id": entity_id, "unit_id": unit_id}))
	var upgrades: Array[int] = []
	hud.upgrade_requested.connect(func(entity_id: int) -> void: upgrades.append(entity_id))
	var upgrade_options: Array[Dictionary] = []
	hud.upgrade_option_requested.connect(func(entity_id: int, target_id: StringName) -> void: upgrade_options.append({"entity_id": entity_id, "target_id": target_id}))

	# Research tab: construct a Resource Camp, select it and right-click Agriculture.
	var camp: Variant = await _build_and_finish(match_scene, &"building.resource_camp")
	assert_not_null(camp, "Resource Camp constructed")
	if camp == null:
		return
	var resources_before: Dictionary = _resources(world)
	await _select(match_scene, [camp])
	assert_eq(menu.get_context(), &"building", "Resource Camp opens building context")
	assert_eq(hud.get_active_tab(), &"research", "Resource Camp opens the Research tab")
	var agriculture_button: Button = menu.get_tile_button("tech.agriculture")
	assert_not_null(agriculture_button, "Agriculture research tile rendered")
	await _click_control(agriculture_button, MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on a research tile opens inspect")
	await _wait_frames(2)
	await _assert_inspect_layout(hud, "research tile")
	var tech_page: Dictionary = overlay.get_page()
	assert_eq(tech_page.get("kind"), &"technology", "research tile inspects a technology")
	assert_eq(tech_page.get("title"), "Agriculture", "research tile page names Agriculture")
	var tech_text: String = overlay.get_page_text()
	for expected: String in ["Resource Camp", "20 wood, 50 food", "16 s", "Gather rate +15%", "Host building"]:
		assert_true(tech_text.contains(expected), "technology page contains %s" % expected)
	assert_true(research_starts.is_empty(), "right-click never emits research_requested")
	assert_eq(StringName(str(world.call("get_active_research", PLAYER))), &"", "right-click never starts research")
	assert_eq(_resources(world), resources_before, "right-click research tile spends nothing")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes the research inspect page")

	# Worker tab: right-click specialization and drill tiles.
	var workers: Array = _workers(world)
	assert_false(workers.is_empty(), "player has workers")
	await _select(match_scene, [workers[0]])
	assert_eq(menu.get_context(), &"worker", "worker selected")
	var drill_entity_id: int = 77
	hud.show_worker_actions([{
		"spec_id": &"worker.farmer", "display_name": "Farmer",
		"description": "Forages and harvests.", "bonus_summary": "+60% gathering",
		"drawback_summary": "-25% build speed", "cost": {&"wood": 5, &"stone": 5, &"gold": 15},
	}], [{
		"building_entity_id": drill_entity_id, "building_id": &"building.barracks",
		"building_name": "Barracks", "unit_id": &"unit.swordsman", "unit_name": "Swordsman",
		"cost": {&"wood": 12, &"gold": 8}, "time": 9.0,
	}])
	hud.select_command_tab(&"worker")
	await _wait_frames(2)
	var spec_button: Button = hud.get_specialize_button(&"worker.farmer")
	assert_not_null(spec_button, "specialization tile rendered")
	await _click_control(spec_button, MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on a specialization tile opens inspect")
	await _wait_frames(2)
	var spec_page: Dictionary = overlay.get_page()
	assert_eq(spec_page.get("kind"), &"specialization", "specialization tile inspects a specialization")
	assert_eq(spec_page.get("title"), "Farmer", "specialization page names Farmer")
	var spec_text: String = overlay.get_page_text()
	for expected: String in ["5 wood, 5 stone, 15 gold", "+60%", "-20%", "-25%", "Farmer"]:
		assert_true(spec_text.contains(expected), "specialization page contains %s" % expected)
	assert_true(spec_starts.is_empty(), "right-click never emits specialize_button_pressed")
	assert_eq(_resources(world), resources_before, "right-click specialization spends nothing")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes the specialization inspect page")
	var drill_button: Button = hud.get_drill_button(drill_entity_id, &"unit.swordsman")
	assert_not_null(drill_button, "drill tile rendered")
	await _click_control(drill_button, MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on a drill tile opens inspect")
	await _wait_frames(2)
	var drill_page: Dictionary = overlay.get_page()
	assert_eq(drill_page.get("kind"), &"unit", "drill tile inspects the drilled unit")
	assert_eq(drill_page.get("title"), "Swordsman", "drill page names Swordsman")
	var drill_text: String = _page_section_text(drill_page, "drill")
	for expected: String in ["Drill cost", "12 wood, 8 gold", "Drill time", "9 s", "Host building", "Barracks"]:
		assert_true(drill_text.contains(expected), "drill section contains %s" % expected)
	assert_true(drill_starts.is_empty(), "right-click never emits drill_button_pressed")
	assert_eq(_resources(world), resources_before, "right-click drill tile spends nothing")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes the drill inspect page")

	# Upgrade tab: right-click an upgrade tile inspects the target building.
	var town_center: Variant = _owned_building(world, &"building.town_center")
	assert_not_null(town_center, "Town Center exists")
	await _select(match_scene, [town_center])
	var tc_entity_id: int = int(town_center.get("entity_id"))
	hud.show_upgrade_option(tc_entity_id, "Guard Tower", {&"wood": 50, &"stone": 60}, false, 0.0, "", &"building.guard_tower", 20.0)
	hud.select_command_tab(&"upgrade")
	await _wait_frames(2)
	assert_eq(hud.get_active_tab(), &"upgrade", "Upgrade tab selected")
	var upgrade_button: Button = menu.get_tile_button("upgrade")
	assert_not_null(upgrade_button, "upgrade tile rendered")
	await _click_control(upgrade_button, MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "right-click on an upgrade tile opens inspect")
	await _wait_frames(2)
	var upgrade_page: Dictionary = overlay.get_page()
	assert_eq(upgrade_page.get("kind"), &"building", "upgrade tile inspects the target building")
	assert_eq(upgrade_page.get("title"), "Guard Tower", "upgrade page names the target building")
	var upgrade_text: String = _page_section_text(upgrade_page, "upgrade")
	for expected: String in ["Upgrade from", "Town Center", "Upgrade cost", "50 wood, 60 stone", "Upgrade time", "20 s", "Status", "Click to upgrade"]:
		assert_true(upgrade_text.contains(expected), "upgrade section contains %s" % expected)
	assert_true(upgrades.is_empty(), "right-click never emits upgrade_requested")
	assert_true(upgrade_options.is_empty(), "right-click never emits upgrade_option_requested")
	assert_eq(
		StringName(str((town_center.call("get_definition") as Variant).get("building_id"))), &"building.town_center",
		"right-click upgrade never mutates the selected building"
	)
	assert_eq(_resources(world), resources_before, "right-click upgrade tile spends nothing")
	await _real_click(overlay.get_done_button().get_global_rect().get_center())
	assert_false(hud.is_inspect_open(), "Close button closes the upgrade inspect page")
	assert_false(get_scene_tree().paused, "upgrade inspect close restores pause state")

func test_inspect_overlay_fullscreen_input_blocking_and_pause_coexistence() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var overlay: InspectOverlay = hud.get_inspect_overlay()
	assert_not_null(overlay, "HUD hosts the inspect overlay")
	if overlay == null:
		return
	var hero: Variant = world.call("get_hero_unit", PLAYER)
	assert_not_null(hero, "player has a hero")
	await _select(match_scene, [hero])
	var hero_position_before: Vector3 = (hero as Node3D).global_position
	var camera: Camera3D = match_scene.get_camera_rig().get_camera()
	var camera_position_before: Vector3 = camera.global_position
	var camera_rotation_before: Vector3 = camera.global_rotation
	var resources_before: Dictionary = _resources(world)

	# 1600x900: open inspect from the hero selection card.
	await _real_click(menu.get_header_name_label().get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "hero header opens inspect at 1600x900")
	await _wait_frames(2)
	assert_almost_eq(overlay.get_viewport().get_visible_rect().size.x, 1600.0, 0.5, "1600x900 logical viewport width")
	assert_almost_eq(overlay.get_viewport().get_visible_rect().size.y, 900.0, 0.5, "1600x900 logical viewport height")
	await _assert_inspect_layout(hud, "1600x900 hero")
	assert_eq(overlay.get_columns(), 2, "two section columns at 1600x900")
	var hero_section_titles: Array = _section_titles(overlay.get_page())
	for guide_title: String in ["COMMAND TILES & ACTIONS", "HOW TO COUNTER IT", "COUNTER PLAY & DEFENCE", "HOW TO UPGRADE & IMPROVE"]:
		assert_true(hero_section_titles.has(guide_title), "hero inspect page shows guide section %s" % guide_title)
	assert_true(overlay.get_rendered_texts().has("Hero Mode"), "hero inspect page renders guide tile chips")
	assert_true(overlay.get_rendered_texts().has("Focus fire"), "hero inspect page renders counter tip rows")
	assert_true(overlay.get_rendered_texts().has("COMMAND TILES & ACTIONS"), "hero inspect page renders guide heading label")
	var hero_content: Control = overlay.get_sections_container()
	var scroll_view: ScrollContainer = overlay.get_scroll()
	assert_true(hero_content.size.y > scroll_view.size.y, "hero inspect content is taller than the scroll area and scrolls")
	var scroll_bar: VScrollBar = scroll_view.get_v_scroll_bar()
	assert_true(scroll_bar.max_value > scroll_view.size.y, "vertical scrollbar range covers the overflowing hero page")
	scroll_view.scroll_vertical = 120
	await _wait_frames(2)
	assert_greater(float(scroll_view.scroll_vertical), 0.0, "inspect content scrolls vertically")

	# While inspect is open, gameplay input, camera keys, hotkeys and world clicks are blocked.
	for keycode: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		await _push_key(keycode)
	for action: StringName in [&"attack_move", &"stop", &"focus_selection", &"toggle_hud", &"toggle_combat_log", &"hero_skill_mount", &"camera_pan_up", &"camera_zoom_in"]:
		await _push_action(action)
	await _real_click(Vector2(6.0, 6.0), MOUSE_BUTTON_LEFT)
	await _real_click(Vector2(1594.0, 6.0), MOUSE_BUTTON_RIGHT)
	await _wait_frames(2)
	assert_true(hud.is_inspect_open(), "backdrop clicks never close inspect")
	assert_true(hud.is_hud_visible(), "HUD visibility hotkey is blocked while inspect is open")
	assert_false(hud.is_combat_log_open(), "combat log hotkey is blocked while inspect is open")
	assert_eq(match_scene.get_selection().get_selected(), [hero], "selection cannot change while inspect is open")
	assert_eq(_resources(world), resources_before, "resources cannot change while inspect is open")
	assert_almost_eq(camera.global_position.distance_to(camera_position_before), 0.0, 0.01, "camera pan/zoom keys are blocked")
	assert_eq(camera.global_rotation, camera_rotation_before, "camera rotation keys are blocked")
	assert_almost_eq((hero as Node3D).global_position.distance_to(hero_position_before), 0.001, 0.001, "hero cannot move while inspect is open")
	assert_true(get_scene_tree().paused, "tree stays paused during blocked input")
	assert_false(match_scene.is_pause_menu_open(), "Esc was not consumed by the match pause flow")

	# Esc closes inspect first and leaves gameplay unpaused.
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes inspect")
	assert_false(get_scene_tree().paused, "Esc restores the unpaused tree")
	assert_false(match_scene.is_pause_menu_open(), "Esc closes inspect before opening the pause menu")
	assert_false(match_scene.is_menu_paused(), "match is not menu-paused after closing inspect")

	# 1280x720 logical viewport: overlay still fills the viewport and scrolls.
	var window: Window = get_scene_tree().root
	window.size = Vector2i(1280, 720)
	window.content_scale_size = Vector2i(1280, 720)
	await _wait_frames(3)
	await _real_click(menu.get_header_name_label().get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_true(hud.is_inspect_open(), "hero header opens inspect at 1280x720")
	await _wait_frames(3)
	var viewport_1280: Vector2 = overlay.get_viewport().get_visible_rect().size
	assert_almost_eq(viewport_1280.x, 1280.0, 0.5, "1280x720 logical viewport width")
	assert_almost_eq(viewport_1280.y, 720.0, 0.5, "1280x720 logical viewport height")
	await _assert_inspect_layout(hud, "1280x720 hero")
	assert_eq(overlay.get_columns(), 2, "two section columns at 1280x720")
	assert_true(_section_titles(overlay.get_page()).has("HOW TO UPGRADE & IMPROVE"), "guide upgrades visible at 1280x720")
	assert_true(overlay.get_sections_container().size.y > overlay.get_scroll().size.y, "hero page overflows the 1280x720 scroll area")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes the 1280x720 inspect page")
	window.size = Vector2i(1600, 900)
	window.content_scale_size = Vector2i(1600, 900)
	await _wait_frames(3)

	# Help open + open inspect: Help closes first, inspect owns the pause.
	var help_events: Array[bool] = []
	hud.help_toggled.connect(func(open: bool) -> void: help_events.append(open))
	hud.open_help(&"start")
	assert_true(hud.is_help_open(), "Help opened")
	assert_true(get_scene_tree().paused, "Help paused the tree")
	assert_true(hud.open_selection_inspect(), "inspect opens while Help is open")
	assert_false(hud.is_help_open(), "opening inspect closes Help first")
	assert_true(hud.is_inspect_open(), "inspect is open over the match")
	assert_true(get_scene_tree().paused, "inspect keeps the tree paused")
	assert_eq(help_events, [true, false], "Help reported open then close")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes inspect once Help is already closed")
	assert_false(get_scene_tree().paused, "tree unpauses after closing inspect")

	# Externally paused tree is preserved when inspect closes.
	get_scene_tree().paused = true
	assert_true(hud.open_selection_inspect(), "inspect opens on an already paused tree")
	assert_true(hud.is_inspect_open(), "inspect open under external pause")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes inspect under external pause")
	assert_true(get_scene_tree().paused, "closing inspect never clears an external pause")
	get_scene_tree().paused = false

	# Pause menu open: inspect layers above it and Esc closes only inspect.
	match_scene.open_pause_menu()
	assert_true(match_scene.is_pause_menu_open(), "pause menu opened")
	assert_true(match_scene.is_menu_paused(), "match menu-paused")
	assert_true(hud.open_selection_inspect(), "inspect opens above the pause menu")
	assert_true(hud.is_inspect_open(), "inspect is open above pause menu")
	assert_true(get_scene_tree().paused, "inspect pauses the tree above the pause menu")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes inspect first when the pause menu is open")
	assert_false(get_scene_tree().paused, "closing inspect does not leave the tree paused")
	assert_true(match_scene.is_pause_menu_open(), "pause menu remains open underneath")
	assert_true(match_scene.is_menu_paused(), "match stays menu-paused while the pause menu is open")
	match_scene.close_pause_menu()
	assert_false(match_scene.is_pause_menu_open(), "pause menu closed cleanly")

	# Result overlay visible: inspect opens above it and Esc closes inspect first.
	hud.show_result("VICTORY", "Test result")
	assert_true(hud.is_result_visible(), "result overlay shown")
	assert_true(hud.open_selection_inspect(), "inspect opens above the result overlay")
	assert_true(hud.is_inspect_open(), "inspect open over result")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_inspect_open(), "Esc closes inspect before touching the result overlay")
	assert_true(hud.is_result_visible(), "result overlay survives closing inspect")
	hud.hide_result()
	assert_false(hud.is_result_visible(), "result overlay hidden for cleanup")

