extends "res://tests/framework/test_case.gd"
## Integration tests for the guided first-match tutorial in the real local
## SkirmishMatch: auto-show/persistence, real world-state progression through
## every step, collapse/skip/reopen wiring, pause/help/inspect/HUD/result
## interplay and zero gameplay mutation. Pure model predicates live in
## tests/unit/test_guided_tutorial_model.gd.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const TEMP_STATE_PATH: String = "user://test_guided_tutorial_match.cfg"
const PLAYER: int = 1
const ENEMY: int = 2
const WINDOW_SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1280, 720)]


func before_each() -> void:
	GuidedTutorialState.set_save_path_override(TEMP_STATE_PATH)
	GuidedTutorialState.clear_progress()
	GuidedTutorialState.set_force_visible(true)
	if get_scene_tree() != null:
		get_scene_tree().paused = false
		get_scene_tree().root.size = Vector2i(1600, 900)


func after_each() -> void:
	if get_scene_tree() != null:
		get_scene_tree().paused = false
		get_scene_tree().root.size = Vector2i(1600, 900)
	GuidedTutorialState.set_force_visible(false)
	GuidedTutorialState.set_save_path_override("")
	GuidedTutorialState.clear_progress()
	MatchSetupState.reset()


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	if packed == null:
		return null
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null:
		if world.has_method("set_ai_enabled"):
			world.call("set_ai_enabled", false)
		if world.has_method("set_physics_process"):
			world.call("set_physics_process", false)
	await wait_physics_frames(4)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return match_scene


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _workers(world: Variant, player_id: int = PLAYER) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", player_id) as Array:
		if bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _town_center(world: Variant, player_id: int) -> Variant:
	for building: Variant in world.call("get_buildings", player_id) as Array:
		if building == null:
			continue
		var definition: Variant = building.get("definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			return building
	return null


func _unit_count(world: Variant, player_id: int) -> int:
	return (world.call("get_units", player_id) as Array).size()


func _building_count(world: Variant, player_id: int) -> int:
	return (world.call("get_buildings", player_id) as Array).size()


func _advance_until(world: Variant, condition: Callable, max_steps: int, step: float = 0.1) -> bool:
	var steps: int = 0
	while steps < max_steps and not bool(condition.call()):
		world.call("advance", step)
		steps += 1
	return bool(condition.call())


func _find_open_position(world: Variant, building_id: StringName, center: Vector3) -> Vector3:
	for ring: int in range(1, 16):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			var raw: Variant = world.call("can_place_building", PLAYER, building_id, candidate, false)
			if raw is Dictionary and bool((raw as Dictionary).get("ok", false)):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _complete_building(world: Variant, worker_ids: Array[int], building_id: StringName, center: Vector3) -> Variant:
	var position: Vector3 = _find_open_position(world, building_id, center)
	assert_true(is_finite(position.x), "open position exists for %s" % String(building_id))
	if not is_finite(position.x):
		return null
	var raw: Variant = world.call("request_build", PLAYER, worker_ids, building_id, position)
	assert_true(raw is Dictionary and bool((raw as Dictionary).get("ok", false)), "request_build %s accepted: %s" % [String(building_id), str(raw)])
	if not (raw is Dictionary) or not bool((raw as Dictionary).get("ok", false)):
		return null
	var building: Variant = (raw as Dictionary).get("building")
	assert_not_null(building)
	if building == null:
		return null
	var built: bool = _advance_until(world, func() -> bool: return bool(building.call("is_constructed")), 400)
	assert_true(built, "%s finishes construction" % String(building_id))
	return building


func _nearest_tree(world: Variant, from: Vector3) -> Variant:
	var best: Variant = null
	var best_distance: float = INF
	for node: Variant in world.call("get_tree_nodes") as Array:
		var node_position: Vector3 = node.global_position
		var distance: float = Vector2(node_position.x - from.x, node_position.z - from.z).length()
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _assert_panel_clear_of_hud(match_scene: SkirmishMatch, label: String) -> void:
	var panel: GuidedTutorialPanel = match_scene.get_guided_tutorial_panel()
	var hud: SkirmishHud = match_scene.get_hud()
	var root: Window = get_scene_tree().root
	# canvas_items stretch keeps the 1600x900 logical layout at every window size.
	var logical_rect := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var stretch: Vector2 = root.get_final_transform().get_scale()
	var physical_rect := Rect2(Vector2.ZERO, root.size as Vector2)
	var card_rect: Rect2 = panel.get_card_rect()
	assert_true(card_rect.size.x > 100.0 and card_rect.size.y > 40.0, "%s: card has a real size %s" % [label, str(card_rect)])
	assert_true(logical_rect.encloses(card_rect), "%s: tutorial card fits the logical viewport %s" % [label, str(card_rect)])
	var physical_card := Rect2(card_rect.position * stretch, card_rect.size * stretch)
	assert_true(physical_rect.encloses(physical_card), "%s: tutorial card fits the physical window %s" % [label, str(physical_card)])
	var avoid_paths: Array[String] = [
		"Root/MatchStrip", "Root/TopRightBar", "Root/Minimap",
		"Root/ResourceColumn", "Root/TerritoryPanel",
	]
	for path: String in avoid_paths:
		var node: Control = hud.get_node_or_null(path) as Control
		if node == null or not node.visible:
			continue
		var other: Rect2 = node.get_global_rect()
		assert_false(card_rect.intersects(other), "%s: tutorial card %s avoids %s %s" % [label, str(card_rect), path, str(other)])
	var pill: Control = hud.get_onboarding_hint_pill()
	if pill != null:
		assert_false(card_rect.intersects(pill.get_global_rect()), "%s: tutorial card avoids onboarding hint pill" % label)
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	if menu != null and menu.is_visible_in_tree():
		assert_false(card_rect.intersects(menu.get_global_rect()), "%s: tutorial card avoids the command menu" % label)
	var toast: Control = hud.get_node_or_null("Root/FeedbackToast") as Control
	if toast != null and toast.visible:
		assert_false(card_rect.intersects(toast.get_global_rect()), "%s: tutorial card avoids the feedback toast" % label)


func _push_joy_button(button: int) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button as JoyButton
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await get_scene_tree().process_frame


func test_hidden_tutorial_panel_does_not_swallow_pause_gamepad_focus() -> void:
	ControllerHintBar.reset_device_memory()
	# Completed profile: mode inactive, CanvasLayer hidden, but the legacy view
	# still leaves the card's own visible flag true. This was the P0 repro.
	GuidedTutorialState.clear_progress()
	assert_true(GuidedTutorialState.mark_completed())
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var panel: GuidedTutorialPanel = match_scene.get_guided_tutorial_panel()
	var pause: PauseMenu = match_scene.get_pause_menu()
	assert_not_null(panel, "tutorial panel exists")
	assert_not_null(pause, "pause menu exists")
	if panel != null and pause != null:
		assert_eq(match_scene.get_guided_tutorial_mode(), &"inactive", "completed profile starts inactive")
		assert_false(match_scene.is_guided_tutorial_visible(), "completed tutorial panel is hidden")
		assert_true(panel.is_card_visible(), "legacy card visible flag stays true while hidden")
		match_scene.open_pause_menu()
		for _index: int in range(3):
			await get_scene_tree().process_frame
		assert_true(pause.is_open(), "pause menu open")
		assert_true(get_scene_tree().root.gui_get_focus_owner() == pause.get_resume_button(), "Resume focused on pause open")
		await _push_joy_button(JOY_BUTTON_DPAD_DOWN)
		for _index: int in range(2):
			await get_scene_tree().process_frame
		assert_true(
			get_scene_tree().root.gui_get_focus_owner() == pause.get_settings_button(),
			"D-pad down moves pause focus to Settings despite hidden completed tutorial"
		)
		var hint_bar: ControllerHintBar = pause.get_overlay_root().get_node_or_null(ControllerHintBar.NODE_NAME) as ControllerHintBar
		assert_not_null(hint_bar, "pause hint bar exists")
		if hint_bar != null:
			assert_true(hint_bar.is_hint_visible(), "controller hint pill shows after gamepad input")
		assert_false(panel.is_tutorial_control_focused(), "hidden tutorial never owns focus")
		match_scene.close_pause_menu()
		_free_match(match_scene)
	# Active fresh tutorial: pause hides it, so pause D-pad must still work.
	ControllerHintBar.reset_device_memory()
	GuidedTutorialState.clear_progress()
	var fresh_match: SkirmishMatch = await _spawn_match()
	if fresh_match == null:
		return
	var fresh_panel: GuidedTutorialPanel = fresh_match.get_guided_tutorial_panel()
	var fresh_pause: PauseMenu = fresh_match.get_pause_menu()
	assert_not_null(fresh_panel, "fresh tutorial panel exists")
	assert_not_null(fresh_pause, "fresh pause menu exists")
	if fresh_panel != null and fresh_pause != null:
		assert_true(fresh_match.is_guided_tutorial_visible(), "fresh tutorial starts visible")
		fresh_match.open_pause_menu()
		for _index: int in range(3):
			await get_scene_tree().process_frame
		assert_false(fresh_panel.visible, "pause hides the tutorial layer")
		await _push_joy_button(JOY_BUTTON_DPAD_DOWN)
		for _index: int in range(2):
			await get_scene_tree().process_frame
		assert_true(
			get_scene_tree().root.gui_get_focus_owner() == fresh_pause.get_settings_button(),
			"D-pad navigates pause while the expanded tutorial is hidden"
		)
		fresh_match.close_pause_menu()
		_free_match(fresh_match)
	ControllerHintBar.reset_device_memory()


func _free_match(match_scene: SkirmishMatch) -> void:
	if match_scene == null or not is_instance_valid(match_scene):
		return
	if match_scene.get_parent() != null:
		match_scene.get_parent().remove_child(match_scene)
	match_scene.free()


# ---------------------------------------------------------------------------
# Auto-show, placement and HUD isolation
# ---------------------------------------------------------------------------

func test_first_local_match_shows_panel_clear_of_hud_regions() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var panel: GuidedTutorialPanel = match_scene.get_guided_tutorial_panel()
	var model: GuidedTutorialModel = match_scene.get_guided_tutorial_model()
	var hud: SkirmishHud = match_scene.get_hud()
	assert_not_null(panel, "local SkirmishMatch creates the tutorial panel")
	assert_not_null(model, "local SkirmishMatch creates the tutorial model")
	if panel == null or model == null:
		return
	assert_eq(panel.get_parent(), match_scene, "panel is a child of SkirmishMatch, not the shared HUD")
	assert_eq(hud.get_node_or_null("GuidedTutorialPanel"), null, "HUD CanvasLayer gains no tutorial child")
	assert_eq(hud.get_hud_root().find_child("TutorialCard", true, false), null, "HUD root gains no tutorial card")
	assert_eq(panel.layer, GuidedTutorialPanel.LAYER, "tutorial layer sits above HUD and below Help")
	assert_true(panel.layer > 10 and panel.layer < 30, "layer keeps Help (45) and pause (30) above the panel")
	assert_eq(match_scene.get_guided_tutorial_mode(), &"expanded", "first local match auto-expands the tutorial")
	assert_true(match_scene.is_guided_tutorial_visible(), "tutorial panel is visible")
	assert_true(match_scene.is_guided_tutorial_card_visible(), "expanded card is visible")
	assert_eq(panel.get_mode(), &"expanded")
	assert_eq(panel.get_title_label().text, "Select a Worker", "step 1 title")
	assert_true(panel.get_kicker_label().text.contains("1 / 10"), "kicker shows step counter: %s" % panel.get_kicker_label().text)
	assert_true(panel.get_kicker_label().text.contains("GUIDED TUTORIAL"), "kicker names the guided tutorial: %s" % panel.get_kicker_label().text)
	assert_false(panel.get_instruction_label().text.strip_edges().is_empty(), "instruction copy present")
	assert_false(panel.get_hint_label().text.strip_edges().is_empty(), "hint copy present")
	assert_true(panel.get_progress_bar().is_visible_in_tree(), "progress bar visible on step 1")
	assert_eq(panel.get_progress_label().text, "0 / 1 selected", "progress text starts empty")
	assert_eq(panel.get_card().mouse_filter, Control.MOUSE_FILTER_STOP, "card consumes clicks so world clicks never leak")
	assert_eq(panel.get_hide_button().focus_mode, Control.FOCUS_NONE, "Hide button never steals keyboard focus")
	assert_eq(panel.get_skip_button().focus_mode, Control.FOCUS_NONE, "Skip button never steals keyboard focus")
	assert_eq(model.get_step_count(), 10, "default local match keeps Hero and Territory steps")
	assert_eq(model.get_options(), {"heroes_enabled": true, "territory_enabled": true})

	# Select a worker so the docked command menu and territory widget show too.
	var world: Variant = match_scene.get_world()
	var worker: Variant = _workers(world)[0]
	match_scene.get_selection().select_many([worker])
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.is_territory_hud_visible(), "territory HUD widget is active in the default local match")
	assert_true(match_scene.is_guided_tutorial_card_visible(), "card stays visible after selection refresh")
	for size: Vector2i in WINDOW_SIZES:
		get_scene_tree().root.size = size
		match_scene.refresh_hud()
		for _index: int in range(3):
			await get_scene_tree().process_frame
		await wait_physics_frames(1)
		_assert_panel_clear_of_hud(match_scene, "tutorial card @%dx%d" % [size.x, size.y])
		assert_true(panel.get_card_rect().position.x > panel.get_card_rect().size.x, "card is anchored to the right half at %dx%d" % [size.x, size.y])
	assert_eq(model.get_current_step_id(), &"gather_wood", "selecting a Worker advanced the tutorial")


# ---------------------------------------------------------------------------
# Full real-world step progression
# ---------------------------------------------------------------------------

func test_full_step_progression_from_real_world_state() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var world: Variant = match_scene.get_world()
	var panel: GuidedTutorialPanel = match_scene.get_guided_tutorial_panel()
	var model: GuidedTutorialModel = match_scene.get_guided_tutorial_model()
	var tc: Variant = _town_center(world, PLAYER)
	var enemy_tc: Variant = _town_center(world, ENEMY)
	var workers: Array = _workers(world)
	assert_not_null(tc)
	assert_not_null(enemy_tc)
	assert_greater(float(workers.size()), 0.0, "local match starts with Workers")
	var worker: Variant = workers[0]
	var worker_ids: Array[int] = []
	for current_worker: Variant in workers:
		worker_ids.append(int(current_worker.entity_id))

	# 1) Select a Worker.
	match_scene.get_selection().select_many([worker])
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(model.is_step_completed(&"select_worker"), "select Worker step completed")
	assert_eq(model.get_current_step_id(), &"gather_wood")
	assert_eq(panel.get_title_label().text, "Gather 20 Wood")
	assert_true(panel.get_kicker_label().text.contains("2 / 10"), "kicker advanced to step 2: %s" % panel.get_kicker_label().text)

	# 2) Gather wood from a real tree with the selected Worker.
	var tree: Variant = _nearest_tree(world, tc.global_position)
	assert_not_null(tree)
	if tree != null:
		worker.global_position = tree.global_position + Vector3(1.3, 0.0, 0.0)
		world.call("snap_unit_to_ground", worker)
		assert_true(bool(world.call("request_gather", PLAYER, _ids([worker.entity_id]), int(tree.entity_id))))
		var gathered: bool = _advance_until(
			world,
			func() -> bool: return int((world.call("get_match_resources_gathered", PLAYER) as Dictionary).get("wood", 0)) >= 20,
			1200
		)
		assert_true(gathered, "Worker gathers at least 20 wood from a tree")
		match_scene.refresh_hud()
		assert_true(model.is_step_completed(&"gather_wood"), "gather wood step completed from real gathered total")
		assert_eq(model.get_current_step_id(), &"build_house")
		assert_eq(panel.get_title_label().text, "Build a House")
	world.call("request_stop", PLAYER, _ids([worker.entity_id]))
	for current_worker: Variant in workers:
		current_worker.global_position = tc.global_position + Vector3(2.5, 0.0, 2.5)
		world.call("snap_unit_to_ground", current_worker)

	# 3) Build a House.
	var house: Variant = _complete_building(world, worker_ids, &"building.house", tc.global_position)
	assert_not_null(house)
	match_scene.refresh_hud()
	assert_true(model.is_step_completed(&"build_house"), "House step completed")
	assert_eq(model.get_current_step_id(), &"build_barracks")
	assert_eq(panel.get_title_label().text, "Build a Barracks")

	# 4) Build a Barracks.
	var barracks: Variant = _complete_building(world, worker_ids, &"building.barracks", tc.global_position)
	assert_not_null(barracks)
	match_scene.refresh_hud()
	assert_true(model.is_step_completed(&"build_barracks"), "Barracks step completed")
	assert_eq(model.get_current_step_id(), &"advance_feudal")
	assert_eq(panel.get_title_label().text, "Advance to Feudal Age")
	# Food stockpile progress comes from the authoritative resource total.
	assert_eq(panel.get_progress_caption().text, "Food stockpile")
	assert_eq(panel.get_progress_label().text, "100 / 250 food", "Feudal food progress reads the real stockpile")
	assert_almost_eq(panel.get_progress_bar().value, 40.0, 0.5, "progress bar mirrors food ratio")

	# 5) Advance to Feudal Age (top up food like a real food economy would).
	var inventory: Variant = (world.call("get_economy") as Dictionary).get(PLAYER)
	inventory.call("add", &"food", 500)
	match_scene.refresh_guided_tutorial()
	assert_eq(panel.get_progress_label().text, "250 / 250 food", "progress caps at the age cost")
	var age_result: Variant = world.call("request_advance_age", PLAYER)
	assert_true(age_result is Dictionary and bool((age_result as Dictionary).get("ok", false)), "Feudal advance accepted: %s" % str(age_result))
	var advanced: bool = _advance_until(
		world,
		func() -> bool: return StringName(str(world.call("get_current_age", PLAYER))) == &"age.feudal" and not bool(world.call("is_advancing_age", PLAYER)),
		900
	)
	assert_true(advanced, "Feudal Age reached")
	match_scene.refresh_hud()
	assert_true(model.is_step_completed(&"advance_feudal"), "Feudal step completed")
	assert_eq(model.get_current_step_id(), &"upgrade_barracks")
	assert_eq(panel.get_title_label().text, "Upgrade to Veteran Barracks")

	# 6) Upgrade Barracks to Veteran Barracks.
	var upgrade_result: Variant = world.call("request_upgrade_building", PLAYER, int(barracks.entity_id), &"building.barracks_veteran")
	assert_true(upgrade_result is Dictionary and bool((upgrade_result as Dictionary).get("ok", false)), "Veteran upgrade accepted: %s" % str(upgrade_result))
	var upgraded: bool = _advance_until(
		world,
		func() -> bool:
			var definition: Variant = barracks.get("definition")
			return definition != null and StringName(str(definition.get("building_id"))) == &"building.barracks_veteran" and not bool(barracks.call("is_upgrading")),
		300
	)
	assert_true(upgraded, "Veteran Barracks upgrade completed")
	match_scene.refresh_hud()
	assert_true(model.is_step_completed(&"upgrade_barracks"), "Veteran Barracks step completed")
	assert_eq(model.get_current_step_id(), &"train_military")
	assert_eq(panel.get_title_label().text, "Train a Military Unit")

	# 7) Train any military unit (Militia from the upgraded Barracks).
	var units_before: int = _unit_count(world, PLAYER)
	var train_result: Variant = world.call("request_train", PLAYER, int(barracks.entity_id), &"unit.militia")
	assert_true(train_result is Dictionary and bool((train_result as Dictionary).get("ok", false)), "Militia training accepted: %s" % str(train_result))
	var trained: bool = _advance_until(world, func() -> bool: return _unit_count(world, PLAYER) > units_before, 400)
	assert_true(trained, "Militia finished training")
	match_scene.refresh_hud()
	assert_true(model.is_step_completed(&"train_military"), "train military step completed")
	assert_eq(int(match_scene.get_guided_tutorial_snapshot().get("military_trained", 0)), 1, "only trained military units count (starting Militia excluded)")
	assert_eq(model.get_current_step_id(), &"hero_skill")
	assert_eq(panel.get_title_label().text, "Use a Hero Skill")

	# 8) Use a hero skill: toggle Warhorse mount through the authoritative world.
	var mount_result: Variant = world.call("request_hero_toggle_mount", PLAYER)
	assert_true(mount_result is Dictionary and bool((mount_result as Dictionary).get("ok", false)), "Warhorse mount accepted: %s" % str(mount_result))
	match_scene.refresh_hud()
	assert_true(model.is_step_completed(&"hero_skill"), "hero skill step completed from hero_skill_used/mounted")
	assert_eq(model.get_current_step_id(), &"capture_site")
	assert_eq(panel.get_title_label().text, "Capture a Territory Site")

	# 9) Capture a real territory site with a local unit.
	var sites: Array = world.call("get_capture_sites") as Array
	assert_greater(float(sites.size()), 0.0, "territory sites exist in the default local match")
	var target_site: Dictionary = {}
	for raw_site: Variant in sites:
		var site: Dictionary = raw_site as Dictionary
		if int(site.get("owner_team", 0)) == 0:
			target_site = site
			break
	assert_false(target_site.is_empty(), "a neutral site is available to capture")
	if not target_site.is_empty():
		var site_id: StringName = target_site.get("site_id", &"") as StringName
		var site_position: Vector3 = target_site.get("position", Vector3.ZERO) as Vector3
		worker.global_position = site_position + Vector3(1.0, 0.0, 0.5)
		world.call("snap_unit_to_ground", worker)
		# Advance partway to verify live capture progress feeds the panel.
		for _index: int in range(40):
			world.call("advance", 0.1)
		match_scene.refresh_guided_tutorial()
		assert_eq(model.get_current_step_id(), &"capture_site", "partial capture keeps the step open")
		var progress_text: String = panel.get_progress_label().text
		assert_true(progress_text.ends_with("% captured"), "progress text shows capture percent: %s" % progress_text)
		assert_true(panel.get_progress_bar().value > 10.0 and panel.get_progress_bar().value < 90.0, "capture bar is mid-progress")
		var captured: bool = _advance_until(
			world,
			func() -> bool: return int(world.call("get_site_owner_team", site_id)) == PLAYER,
			120
		)
		assert_true(captured, "local unit captures the neutral site")
		match_scene.refresh_hud()
		assert_true(model.is_step_completed(&"capture_site"), "capture site step completed")
		assert_eq(model.get_current_step_id(), &"win_match")
		assert_eq(panel.get_title_label().text, "Win the Match")

	# 10) Win the match by destroying the enemy Town Center.
	enemy_tc.get_state().apply_damage(99999.0)
	assert_true(match_scene.is_match_over(), "match ends when the enemy Town Center falls")
	assert_true(model.is_completed(), "tutorial completes on victory")
	assert_eq(match_scene.get_guided_tutorial_mode(), &"completed", "completed celebration mode")
	assert_true(match_scene.is_guided_tutorial_card_visible(), "completed card stays above the result overlay briefly")
	assert_eq(panel.get_title_label().text, "Tutorial complete!")
	assert_eq(panel.get_progress_label().text, "10 / 10 steps")
	assert_false(panel.get_skip_button().visible, "Skip button hidden on the completed card")
	assert_eq(panel.get_hide_button().text, "Close")
	assert_true(GuidedTutorialState.has_completed(), "completion persisted to the tutorial state file")
	assert_false(GuidedTutorialState.is_skipped())
	var timer: float = match_scene.get_guided_tutorial_complete_timer()
	assert_true(timer > 0.0 and timer <= SkirmishMatch.TUTORIAL_COMPLETE_HOLD_SECONDS, "auto-dismiss timer armed")
	# Auto-dismiss after the hold window; the result overlay stays up.
	match_scene._process(SkirmishMatch.TUTORIAL_COMPLETE_HOLD_SECONDS + 0.2)
	assert_eq(match_scene.get_guided_tutorial_mode(), &"inactive", "completed card auto-dismisses")
	assert_false(match_scene.is_guided_tutorial_visible(), "panel hidden after auto-dismiss")
	# Reopen API shows the completed card again without a countdown; Close hides it.
	assert_true(match_scene.open_guided_tutorial(), "open_guided_tutorial reopens the completed card")
	assert_eq(match_scene.get_guided_tutorial_mode(), &"completed")
	assert_true(match_scene.is_guided_tutorial_card_visible(), "completed card visible after reopen")
	assert_almost_eq(match_scene.get_guided_tutorial_complete_timer(), 0.0, 0.001, "reopened card does not auto-dismiss")
	panel.get_hide_button().pressed.emit()
	assert_eq(match_scene.get_guided_tutorial_mode(), &"inactive", "Close dismisses the reopened card")
	assert_false(match_scene.is_guided_tutorial_visible())


# ---------------------------------------------------------------------------
# Collapse, skip, reopen and no gameplay mutation
# ---------------------------------------------------------------------------

func test_collapse_skip_reopen_wiring_and_no_gameplay_mutation() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var panel: GuidedTutorialPanel = match_scene.get_guided_tutorial_panel()
	var model: GuidedTutorialModel = match_scene.get_guided_tutorial_model()
	var world: Variant = match_scene.get_world()
	var worker: Variant = _workers(world)[0]
	var resources_before: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate(true)
	var units_before: int = _unit_count(world, PLAYER)
	var buildings_before: int = _building_count(world, PLAYER)
	var elapsed_before: float = float(world.call("get_match_elapsed_seconds"))

	# Hide button collapses the card into a compact "Tutorial 1 / 10" chip.
	panel.get_hide_button().pressed.emit()
	assert_eq(match_scene.get_guided_tutorial_mode(), &"collapsed", "Hide collapses the card")
	assert_true(match_scene.is_guided_tutorial_visible(), "collapsed chip stays visible")
	assert_false(panel.is_card_visible(), "card hidden while collapsed")
	assert_true(panel.is_chip_visible(), "chip visible while collapsed")
	assert_eq(panel.get_chip().text, "Tutorial 1 / 10", "chip carries the step counter")
	assert_false(GuidedTutorialState.is_skipped(), "collapsing never persists a skip")
	assert_false(GuidedTutorialState.has_completed(), "collapsing never persists completion")
	assert_true(panel.get_chip().get_global_rect().size.x >= GuidedTutorialPanel.CHIP_MIN_WIDTH - 1.0, "chip has a readable minimum width")

	# Chip press expands the card again.
	panel.get_chip().pressed.emit()
	assert_eq(match_scene.get_guided_tutorial_mode(), &"expanded", "chip press expands the card")
	assert_true(panel.is_card_visible(), "card visible again")
	assert_false(panel.is_chip_visible(), "chip hidden while expanded")
	assert_eq(panel.get_title_label().text, "Select a Worker")

	# Selecting a Worker advances to step 2; collapsing shows the new counter.
	match_scene.get_selection().select_many([worker])
	match_scene.refresh_hud()
	assert_eq(model.get_current_step_id(), &"gather_wood")
	panel.get_hide_button().pressed.emit()
	assert_eq(panel.get_chip().text, "Tutorial 2 / 10", "chip counter follows progress")
	assert_true(match_scene.expand_guided_tutorial(), "public expand API works from the collapsed chip")
	assert_eq(match_scene.get_guided_tutorial_mode(), &"expanded")

	# Skip button stops tracking, persists the skip and leaves a "Tutorial" chip.
	panel.get_skip_button().pressed.emit()
	assert_eq(match_scene.get_guided_tutorial_mode(), &"launcher", "Skip collapses to the launcher chip")
	assert_true(model.is_skipped(), "model marked skipped")
	assert_true(GuidedTutorialState.is_skipped(), "skip persisted in the tutorial state file")
	assert_false(GuidedTutorialState.has_completed())
	assert_false(GuidedTutorialState.should_auto_show(), "skipped profile will not auto-expand next time")
	assert_true(match_scene.is_guided_tutorial_visible(), "launcher chip stays visible")
	assert_false(panel.is_card_visible(), "card hidden while skipped")
	assert_true(panel.is_chip_visible(), "launcher chip visible while skipped")
	assert_eq(panel.get_chip().text, "Tutorial", "launcher chip label")
	assert_false(match_scene.skip_guided_tutorial(), "second skip is rejected")
	assert_false(match_scene.expand_guided_tutorial(), "expand is inert while skipped")

	# Snapshots are ignored while skipped: selecting/deselecting never advances.
	match_scene.get_selection().clear()
	match_scene.refresh_hud()
	match_scene.get_selection().select_many([worker])
	match_scene.refresh_hud()
	assert_eq(model.get_current_index(), 1, "progress frozen at step 2 while skipped")
	assert_eq(panel.get_chip().text, "Tutorial")

	# Chip press reopens from the kept step and clears the persisted skip.
	panel.get_chip().pressed.emit()
	assert_eq(match_scene.get_guided_tutorial_mode(), &"expanded", "chip reopens the tutorial")
	assert_false(model.is_skipped(), "model resumed")
	assert_false(GuidedTutorialState.is_skipped(), "reopen clears the persisted skip")
	assert_eq(model.get_current_step_id(), &"gather_wood", "resumes at the kept step")
	assert_eq(panel.get_title_label().text, "Gather 20 Wood")
	assert_true(panel.get_card().get_global_rect().size.x <= GuidedTutorialPanel.WIDTH + 2.0, "card respects its compact width (%s)" % str(panel.get_card().get_global_rect().size))

	# Tutorial UI never touches resources, units, buildings or the match clock.
	assert_eq(world.call("get_player_resources", PLAYER), resources_before, "tutorial UI leaves resources untouched")
	assert_eq(_unit_count(world, PLAYER), units_before, "tutorial UI never spawns or removes units")
	assert_eq(_building_count(world, PLAYER), buildings_before, "tutorial UI never spawns or removes buildings")
	assert_almost_eq(float(world.call("get_match_elapsed_seconds")), elapsed_before, 0.0001, "tutorial UI never advances the match clock")


# ---------------------------------------------------------------------------
# Pause, Help, Inspect, HUD toggle and early result interplay
# ---------------------------------------------------------------------------

func test_pause_help_inspect_hud_toggle_and_early_result_hide_panel() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var hud: SkirmishHud = match_scene.get_hud()
	var model: GuidedTutorialModel = match_scene.get_guided_tutorial_model()
	var panel: GuidedTutorialPanel = match_scene.get_guided_tutorial_panel()
	var world: Variant = match_scene.get_world()
	assert_true(match_scene.is_guided_tutorial_visible(), "panel starts visible")
	match_scene.get_selection().select_many([_workers(world)[0]])
	match_scene.refresh_hud()
	await get_scene_tree().process_frame

	# Pause menu hides the panel and restores it on close.
	match_scene.open_pause_menu()
	assert_true(match_scene.is_pause_menu_open(), "pause menu opened")
	assert_false(match_scene.is_guided_tutorial_visible(), "panel hidden while pause menu is open")
	match_scene.close_pause_menu()
	assert_false(match_scene.is_pause_menu_open())
	assert_true(match_scene.is_guided_tutorial_visible(), "panel returns after pause closes")

	# Help Codex pauses the tree and hides the panel; closing restores both.
	hud.open_help()
	assert_true(hud.is_help_open(), "Help Codex opened")
	assert_true(get_scene_tree().paused, "Help pauses the scene tree")
	assert_false(match_scene.is_guided_tutorial_visible(), "panel hidden while Help is open")
	hud.close_help()
	assert_false(hud.is_help_open())
	assert_false(get_scene_tree().paused, "Help close releases the tree pause")
	assert_true(match_scene.is_guided_tutorial_visible(), "panel returns after Help closes")

	# Inspect overlay pauses the tree and hides the panel; closing restores both.
	var inspect_opened: bool = hud.open_selection_inspect()
	assert_true(inspect_opened, "selection card opens the inspect page for the selected Worker")
	if inspect_opened:
		assert_true(hud.is_inspect_open())
		assert_true(get_scene_tree().paused, "Inspect pauses the scene tree")
		assert_false(match_scene.is_guided_tutorial_visible(), "panel hidden while Inspect is open")
		hud.close_inspect()
		assert_false(hud.is_inspect_open())
		assert_false(get_scene_tree().paused, "Inspect close releases the tree pause")
		assert_true(match_scene.is_guided_tutorial_visible(), "panel returns after Inspect closes")

	# HUD toggle hides the panel with the rest of the HUD.
	match_scene.toggle_hud()
	assert_false(hud.is_hud_visible(), "HUD hidden by toggle")
	assert_false(match_scene.is_guided_tutorial_visible(), "panel hidden with the HUD")
	match_scene.toggle_hud()
	assert_true(hud.is_hud_visible(), "HUD visible again")
	assert_true(match_scene.is_guided_tutorial_visible(), "panel returns with the HUD")

	# Early defeat (unfinished tutorial) hides the panel under the result overlay.
	var local_tc: Variant = _town_center(world, PLAYER)
	assert_not_null(local_tc)
	local_tc.get_state().apply_damage(99999.0)
	assert_true(match_scene.is_match_over(), "local Town Center destruction ends the match")
	assert_true(hud.is_result_visible(), "result overlay is up")
	assert_false(model.is_completed(), "tutorial was not completed by an early defeat")
	assert_eq(match_scene.get_guided_tutorial_mode(), &"expanded", "mode stays mid-tutorial")
	assert_false(match_scene.is_guided_tutorial_visible(), "panel hidden under an early result overlay")
	assert_false(panel.visible, "panel canvas layer fully hidden on unfinished result")
	assert_false(match_scene.is_guided_tutorial_card_visible(), "card is not shown in tree on unfinished result")
	assert_false(GuidedTutorialState.has_completed(), "early defeat never persists completion")
	assert_true(match_scene.open_guided_tutorial(), "open API accepts the request without touching gameplay")
	assert_eq(match_scene.get_guided_tutorial_mode(), &"expanded", "mode stays mid-tutorial")
	assert_false(match_scene.is_guided_tutorial_card_visible(), "result overlay remains modal and keeps the card hidden")


# ---------------------------------------------------------------------------
# Persisted startup modes, headless skip and shared-HUD/network isolation
# ---------------------------------------------------------------------------

func test_persisted_skip_completion_headless_skip_and_shared_hud_isolation() -> void:
	# Persisted skip: startup shows only the launcher chip; clicking reopens.
	assert_true(GuidedTutorialState.mark_skipped())
	var skipped_match: SkirmishMatch = await _spawn_match()
	if skipped_match == null:
		return
	var skipped_panel: GuidedTutorialPanel = skipped_match.get_guided_tutorial_panel()
	assert_eq(skipped_match.get_guided_tutorial_mode(), &"launcher", "skipped profile starts collapsed to the launcher chip")
	assert_true(skipped_match.is_guided_tutorial_visible(), "launcher chip shown for a skipped profile")
	assert_false(skipped_panel.is_card_visible(), "no card before the player reopens")
	assert_eq(skipped_panel.get_chip().text, "Tutorial")
	skipped_panel.get_chip().pressed.emit()
	assert_eq(skipped_match.get_guided_tutorial_mode(), &"expanded")
	assert_false(GuidedTutorialState.is_skipped(), "manual reopen clears the persisted skip")
	_free_match(skipped_match)

	# Persisted completion: inactive startup; open API shows the completed card.
	GuidedTutorialState.clear_progress()
	assert_true(GuidedTutorialState.mark_completed())
	var done_match: SkirmishMatch = await _spawn_match()
	if done_match == null:
		return
	var done_panel: GuidedTutorialPanel = done_match.get_guided_tutorial_panel()
	var done_model: GuidedTutorialModel = done_match.get_guided_tutorial_model()
	assert_eq(done_match.get_guided_tutorial_mode(), &"inactive", "completed profile never auto-shows")
	assert_false(done_match.is_guided_tutorial_visible(), "panel hidden for a completed profile")
	assert_true(done_model.is_completed(), "model reflects the persisted completion")
	assert_true(done_match.open_guided_tutorial(), "open API reopens the completed card")
	assert_eq(done_match.get_guided_tutorial_mode(), &"completed")
	assert_true(done_match.is_guided_tutorial_card_visible(), "completed card visible after reopen")
	assert_eq(done_panel.get_title_label().text, "Tutorial complete!")
	assert_false(done_panel.get_skip_button().visible, "completed card has no Skip button")
	_free_match(done_match)

	# Headless default (force off, fresh profile): panel stays inactive.
	GuidedTutorialState.clear_progress()
	GuidedTutorialState.set_force_visible(false)
	var headless_match: SkirmishMatch = await _spawn_match()
	if headless_match == null:
		return
	assert_eq(headless_match.get_guided_tutorial_mode(), &"inactive", "headless runs skip the panel unless forced")
	assert_false(headless_match.is_guided_tutorial_visible(), "headless panel hidden")
	assert_false(FileAccess.file_exists(TEMP_STATE_PATH), "hidden headless panel writes no tutorial state file")
	_free_match(headless_match)
	GuidedTutorialState.set_force_visible(true)

	# Shared HUD scene and network match stay untouched by the local tutorial.
	var hud_scene_text: String = FileAccess.get_file_as_string("res://scenes/ui/skirmish_hud.tscn")
	assert_false(hud_scene_text.contains("Tutorial") or hud_scene_text.contains("guided_tutorial"), "shared HUD scene has no tutorial nodes")
	var hud_script_text: String = FileAccess.get_file_as_string("res://scripts/presentation/skirmish/skirmish_hud.gd")
	assert_false(hud_script_text.contains("GuidedTutorial"), "shared HUD script has no tutorial dependency")
	var network_scene_text: String = FileAccess.get_file_as_string("res://scenes/match/network_skirmish_match.tscn")
	assert_false(network_scene_text.contains("GuidedTutorial"), "network match scene never instances the local tutorial")
	var network_script_text: String = FileAccess.get_file_as_string("res://scripts/presentation/match/network_skirmish_match.gd")
	assert_false(network_script_text.contains("GuidedTutorial") or network_script_text.contains("guided_tutorial"), "network match script never wires the local tutorial")
	var fresh_hud: SkirmishHud = (load("res://scenes/ui/skirmish_hud.tscn") as PackedScene).instantiate() as SkirmishHud
	assert_not_null(fresh_hud)
	if fresh_hud != null:
		assert_eq(fresh_hud.find_child("TutorialCard", true, false), null, "standalone HUD has no tutorial card")
		assert_eq(fresh_hud.find_child("TutorialChip", true, false), null, "standalone HUD has no tutorial chip")
		fresh_hud.free()
