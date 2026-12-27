extends "res://tests/framework/test_case.gd"
## QA regression: real mouse clicks on the Skirmish HUD must reach the buttons.
##
## Repro for QA-R1-01: SkirmishHud._input() consumes every mouse button event
## over a visible HUD card (set_input_as_handled), and Node._input runs before
## GUI dispatch, so no HUD button ever receives a real mouse press. Existing
## tests only emitted Button.pressed directly and missed this.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1


func _spawn_match() -> SkirmishMatch:
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn must load")
	if packed == null:
		return null
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _first_worker(world: Variant) -> Variant:
	for unit: Variant in world.call("get_units", PLAYER):
		if unit != null and is_instance_valid(unit) and bool(unit.call("is_worker")):
			return unit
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


func _real_click(position: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	get_scene_tree().root.push_input(motion)
	await get_scene_tree().process_frame
	_push_button(position, button, true)
	await get_scene_tree().process_frame
	_push_button(position, button, false)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func test_real_mouse_click_on_build_tile_starts_placement() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var hud: SkirmishHud = match_scene.get_hud()
	var worker: Variant = _first_worker(match_scene.get_world())
	assert_not_null(worker, "skirmish starts with an own Worker")
	if worker == null:
		return
	match_scene.get_selection().select_only(worker)
	await wait_physics_frames(3)
	await get_scene_tree().process_frame
	assert_true(hud.is_command_menu_visible(), "selecting a Worker opens the CommandMenu")
	assert_true(hud.is_build_bar_visible(), "worker context shows the Build page")
	var campfire_button: Button = hud.get_build_button(&"building.campfire")
	assert_not_null(campfire_button, "campfire build tile exists")
	if campfire_button == null:
		return
	var center: Vector2 = campfire_button.get_global_rect().get_center()
	await _real_click(center)
	assert_true(
		hud.is_build_mode_active(),
		"real mouse click on the Campfire tile must enter placement mode (HUD _input must not swallow button clicks)"
	)
	assert_eq(
		hud.get_build_mode_id(), &"building.campfire",
		"real mouse click must select the clicked building id"
	)


func _push_action(action_name: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = true
	get_scene_tree().root.push_input(event)


func test_bottom_right_buttons_removed_and_toggle_hud_action_still_works() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var hud: SkirmishHud = match_scene.get_hud()
	for removed_name: String in ["CombatLogButton", "HelpToggleTile", "HudToggleTile"]:
		assert_null(hud.find_child(removed_name, true, false), "bottom-right button %s removed" % removed_name)
	assert_true(match_scene.is_hud_visible(), "HUD starts visible")
	var viewport_size: Vector2 = get_scene_tree().root.get_visible_rect().size
	var old_log_button_center := Vector2(viewport_size.x - 42.0, viewport_size.y - 214.0)
	await _real_click(old_log_button_center)
	assert_true(match_scene.is_hud_visible(), "real click on the old bottom-right slot no longer hides the HUD")
	_push_action(&"toggle_hud")
	await get_scene_tree().process_frame
	assert_false(match_scene.is_hud_visible(), "toggle_hud action hides the HUD through the input layer")
	_push_action(&"toggle_hud")
	await get_scene_tree().process_frame
	assert_true(match_scene.is_hud_visible(), "toggle_hud action restores the HUD")


func test_real_mouse_click_on_dimmed_tile_is_ignored_and_pager_click_turns_page() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var worker: Variant = _first_worker(match_scene.get_world())
	assert_not_null(worker, "skirmish starts with an own Worker")
	if worker == null:
		return
	match_scene.get_selection().select_only(worker)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	await get_scene_tree().process_frame
	# Page 2 via a real click on the pager next button.
	await _real_click(menu.get_pager_next_button().get_global_rect().get_center())
	assert_eq(menu.get_page(), 1, "real click on the next pager turns to page 2")
	assert_false(menu.get_tile_ids().is_empty(), "page 2 shows tiles")
	await _real_click(menu.get_pager_prev_button().get_global_rect().get_center())
	assert_eq(menu.get_page(), 0, "real click on the prev pager returns to page 1")
	# Prerequisite dimming (when the world gate exists) ignores real clicks.
	var world: Variant = match_scene.get_world()
	if world.has_method("can_build_building"):
		var archery_button: Button = hud.get_build_button(&"building.archery_range")
		assert_not_null(archery_button, "Archery Range tile exists")
		assert_true(archery_button.disabled, "Archery Range dimmed until a Barracks is completed")
		await _real_click(archery_button.get_global_rect().get_center())
		assert_false(hud.is_build_mode_active(), "real click on a dimmed prerequisite tile starts no placement")
