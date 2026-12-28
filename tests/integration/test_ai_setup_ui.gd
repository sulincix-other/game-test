extends "res://tests/framework/test_case.gd"
## AI profile setup UX + controller plumbing: Game Setup selector, persistence,
## invalid normalization, summary/nation mirror, layout and world profile wiring.

const SCENE_SETUP: String = "res://scenes/menus/game_setup.tscn"
const SCENE_SELECT: String = "res://scenes/menus/nation_select.tscn"
const MISSING_SETTINGS_PATH: String = "user://__missing_ai_setup_ui.cfg"
const TEMP_SETTINGS_PATH: String = "user://test_ai_setup_ui_settings.cfg"
const ALL_IDS: Array[StringName] = [
	&"ai_profile.aggressive_rusher", &"ai_profile.turtle_defender",
	&"ai_profile.economic_boomer", &"ai_profile.naval_dominator", &"ai_profile.magic_arcane",
]


func before_each() -> void:
	MatchSetupState.reset()
	GameSettings.load_settings(MISSING_SETTINGS_PATH)
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)


func after_each() -> void:
	MatchSetupState.reset()
	GameSettings.set_save_path_override("")
	GameSettings.load_settings(MISSING_SETTINGS_PATH)


func _reset_root(viewport: Vector2i) -> void:
	var root: Window = get_scene_tree().root
	root.content_scale_size = Vector2i(1600, 900)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	root.size = viewport


func _spawn_page(scene_path: String, viewport: Vector2i = Vector2i(1600, 900)) -> Control:
	await cleanup_root_nodes()
	var tree: SceneTree = get_scene_tree()
	_reset_root(viewport)
	await tree.process_frame
	await tree.process_frame
	var packed: PackedScene = load(scene_path) as PackedScene
	assert_not_null(packed, "%s loads" % scene_path)
	if packed == null:
		return null
	var page: Control = packed.instantiate() as Control
	if page == null:
		return null
	if "navigation_enabled" in page:
		page.set("navigation_enabled", false)
	add_root_node(page)
	await wait_physics_frames(3)
	await tree.process_frame
	return page


func _collect_text(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if node is Label:
		parts.append((node as Label).text)
	elif node is Button:
		parts.append((node as Button).text)
	for child: Node in node.get_children():
		parts.append(_collect_text(child))
	return " ".join(parts)


func _spawn_world(profile_id: StringName, use_setup_state: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	if use_setup_state:
		MatchSetupState.set_ai_profile_id(profile_id)
	var world := SkirmishWorld.new()
	world.name = "AiProfileWorld"
	add_root_node(world)
	if use_setup_state:
		world.configure(map)
	else:
		world.configure(map, {}, {}, null, profile_id)
	world.set_ai_enabled(true)
	world.start_match()
	world.set_physics_process(false)
	return world


func _spawn_army(world: SkirmishWorld, player_id: int, count: int, center: Vector3) -> Array[SkirmishUnitEntity]:
	var units: Array[SkirmishUnitEntity] = []
	for index: int in range(count):
		var angle: float = TAU * float(index) / float(maxi(count, 1))
		var spot := Vector3(center.x + cos(angle) * 2.2, 0.0, center.z + sin(angle) * 2.2)
		var unit: SkirmishUnitEntity = world._spawn_unit(player_id, &"unit.militia", spot) as SkirmishUnitEntity
		if unit != null:
			units.append(unit)
	return units


func test_game_setup_ai_profile_selector_persists_rejects_invalid_and_mirrors_summary() -> void:
	var page: GameSetup = await _spawn_page(SCENE_SETUP) as GameSetup
	if page == null:
		return
	var emitted: Array = []
	page.option_changed.connect(func(key: StringName, value: Variant) -> void:
		emitted.append([key, value]))
	assert_eq(page.get_ai_profile_ids(), AiProfileCatalog.get_ids(), "selector offers catalog order")
	for expected: StringName in ALL_IDS:
		assert_true(page.get_ai_profile_ids().has(expected), "selector offers %s" % String(expected))
	assert_eq(page.get_ai_profile_id(), &"ai_profile.aggressive_rusher", "default profile is aggressive rusher")
	var buttons: Dictionary = page.get_ai_profile_buttons()
	assert_eq(buttons.size(), 5, "five profile buttons built")
	for profile_id: StringName in ALL_IDS:
		var button: Button = page.get_ai_profile_button(profile_id)
		assert_not_null(button, "button for %s" % String(profile_id))
		if button == null:
			continue
		assert_true(button.is_visible_in_tree())
		assert_true(button.toggle_mode)
		assert_eq(button.text, AiProfileCatalog.get_label(profile_id))
		assert_true(button.tooltip_text.contains(AiProfileCatalog.get_description(profile_id)), "tooltip describes profile")
		assert_eq(button.button_pressed, profile_id == &"ai_profile.aggressive_rusher", "only default pressed")
	assert_null(page.get_ai_profile_button(&"ai_profile.unknown"), "unknown profile has no button")
	var description: String = page.get_ai_profile_description_text()
	assert_true(description.contains("Aggressive Rusher"))
	assert_true(description.contains(AiProfileCatalog.get_description(&"ai_profile.aggressive_rusher")))
	assert_true(description.contains("rush"), "reveals profile tags")
	var summary: String = page.get_summary_text()
	assert_true(summary.contains("AI Profile: Aggressive Rusher"), "summary shows active profile")
	var screen_text: String = _collect_text(page)
	assert_true(screen_text.contains("AI OPPONENT PROFILE"), "section title visible")
	# Selection persists in MatchSetupState, emits and refreshes UI.
	assert_true(page.press_ai_profile(&"ai_profile.turtle_defender"))
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.turtle_defender")
	assert_true(page.get_ai_profile_button(&"ai_profile.turtle_defender").button_pressed)
	assert_false(page.get_ai_profile_button(&"ai_profile.aggressive_rusher").button_pressed)
	assert_true(page.get_ai_profile_description_text().contains("Turtle Defender"))
	assert_true(page.get_summary_text().contains("AI Profile: Turtle Defender"))
	assert_eq(emitted.size(), 1, "option_changed emitted once")
	if emitted.size() == 1:
		assert_eq(emitted[0][0], &"ai_profile_id")
		assert_eq(emitted[0][1], &"ai_profile.turtle_defender")
	# Invalid ids are rejected without changing state or emitting.
	assert_false(page.press_ai_profile(&"ai_profile.bogus"))
	assert_eq(page.get_ai_profile_id(), &"ai_profile.turtle_defender")
	assert_eq(emitted.size(), 1, "rejected press emits nothing")
	# Persistence across reopening the page.
	await cleanup_root_nodes()
	var reopened: GameSetup = await _spawn_page(SCENE_SETUP) as GameSetup
	assert_eq(reopened.get_ai_profile_id(), &"ai_profile.turtle_defender", "reopened page keeps selection")
	assert_true(reopened.get_ai_profile_button(&"ai_profile.turtle_defender").button_pressed)
	assert_true(reopened.press_ai_profile(&"ai_profile.naval_dominator"))
	# Nation select header mirrors the AI profile and Start carries it.
	await cleanup_root_nodes()
	var select: NationSelect = await _spawn_page(SCENE_SELECT) as NationSelect
	assert_true(select.get_setup_summary_text().contains("AI: Naval Dominator"), "nation select summary mirrors profile")
	assert_true(select.press_start())
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["ai_profile_id"], &"ai_profile.naval_dominator", "Start freezes/carries profile")
	assert_eq(MatchSetupState.get_ai_profile_id(), &"ai_profile.naval_dominator", "resolved profile stays readable")
	assert_eq(MatchSetupState.consume()["ai_profile_id"], &"ai_profile.naval_dominator", "restart keeps profile")


func test_ai_profile_card_fits_1600x900_and_1280x720() -> void:
	for viewport: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		var page: GameSetup = await _spawn_page(SCENE_SETUP, viewport) as GameSetup
		if page == null:
			continue
		var tag: String = "%dx%d" % [viewport.x, viewport.y]
		var viewport_rect := Rect2(Vector2.ZERO, page.size)
		var card: Control = page.get_node(^"PageMargin/Page/Body/RightColumn/AiProfileCard") as Control
		var footer: Control = page.get_node(^"PageMargin/Page/Footer") as Control
		assert_not_null(card, "%s AI profile card exists" % tag)
		if card == null:
			continue
		var rect: Rect2 = card.get_global_rect()
		assert_true(viewport_rect.encloses(rect), "%s AI profile card inside viewport %s" % [tag, str(rect)])
		assert_true(card.get_global_rect().size.y + 1.5 >= card.get_combined_minimum_size().y,
			"%s AI card height fits content" % tag)
		assert_true(rect.end.y <= footer.get_global_rect().position.y + 0.5, "%s AI card above footer" % tag)
		for profile_id: StringName in ALL_IDS:
			var button: Button = page.get_ai_profile_button(profile_id)
			assert_not_null(button)
			if button == null:
				continue
			assert_true(button.is_visible_in_tree(), "%s profile button visible" % tag)
			assert_true(_rect_inside(button.get_global_rect(), viewport_rect), "%s profile button inside viewport" % tag)


func _rect_inside(rect: Rect2, bounds: Rect2) -> bool:
	return (
		rect.position.x >= bounds.position.x - 0.5 and rect.position.y >= bounds.position.y - 0.5
		and rect.end.x <= bounds.end.x + 0.5 and rect.end.y <= bounds.end.y + 0.5
	)


func test_world_controller_uses_selected_profile_and_profiles_change_planning_and_attack() -> void:
	# MatchSetupState selection flows into world.configure -> AI controllers.
	var selected_world: SkirmishWorld = await _spawn_world(&"ai_profile.turtle_defender", true)
	var selected_ai: SkirmishAiController = selected_world.get_ai_controller(2)
	assert_not_null(selected_ai)
	if selected_ai == null:
		return
	assert_eq(selected_world.get_ai_profile_id(), &"ai_profile.turtle_defender")
	assert_eq(selected_ai.get_profile_id(), &"ai_profile.turtle_defender", "controller uses setup profile")
	assert_eq(selected_ai.get_planner().get_profile_id(), &"ai_profile.turtle_defender")
	assert_eq(selected_ai.get_planner().get_profile(), selected_ai.get_profile())
	# Explicit world override rebuilds the controller with the new profile.
	assert_true(selected_world.set_ai_profile_id(&"ai_profile.naval_dominator"))
	var rebuilt_ai: SkirmishAiController = selected_world.get_ai_controller(2)
	assert_not_null(rebuilt_ai)
	if rebuilt_ai != null:
		assert_eq(rebuilt_ai.get_profile_id(), &"ai_profile.naval_dominator")
	assert_false(selected_world.set_ai_profile_id(&"ai_profile.bogus"), "invalid world profile rejected")
	assert_eq(selected_world.get_ai_profile_id(), &"ai_profile.naval_dominator")
	# Default world without setup/profile uses aggressive rusher.
	MatchSetupState.reset()
	var default_world: SkirmishWorld = await _spawn_world(&"", false)
	var default_ai: SkirmishAiController = default_world.get_ai_controller(2)
	assert_not_null(default_ai)
	if default_ai != null:
		assert_eq(default_ai.get_profile_id(), &"ai_profile.aggressive_rusher", "empty profile defaults to aggressive")
	# Same spawn/state setup: aggressive attacks at 60s, turtle waits for 420s.
	var aggressive_world: SkirmishWorld = await _spawn_world(&"ai_profile.aggressive_rusher", false)
	var turtle_world: SkirmishWorld = await _spawn_world(&"ai_profile.turtle_defender", false)
	var aggressive_ai: SkirmishAiController = aggressive_world.get_ai_controller(2)
	var turtle_ai: SkirmishAiController = turtle_world.get_ai_controller(2)
	assert_not_null(aggressive_ai)
	assert_not_null(turtle_ai)
	if aggressive_ai == null or turtle_ai == null:
		return
	var ai_spawn: Vector3 = aggressive_world._spawn_position_for_player(2)
	var player_spawn: Vector3 = aggressive_world._spawn_position_for_player(1)
	var target_spot: Vector3 = ai_spawn.lerp(player_spawn, 0.55)
	var aggressive_army: Array[SkirmishUnitEntity] = _spawn_army(aggressive_world, 2, 5, ai_spawn + Vector3(4.0, 0.0, 0.0))
	var turtle_army: Array[SkirmishUnitEntity] = _spawn_army(turtle_world, 2, 5, ai_spawn + Vector3(4.0, 0.0, 0.0))
	_spawn_army(aggressive_world, 1, 1, target_spot)
	_spawn_army(turtle_world, 1, 1, target_spot)
	assert_eq(aggressive_army.size(), 5)
	assert_eq(turtle_army.size(), 5)
	aggressive_ai._elapsed = 60.0
	aggressive_ai._refresh_strategic_plan()
	var aggressive_plan: Dictionary = aggressive_ai.get_last_plan()
	assert_eq(aggressive_plan.get("profile_id"), &"ai_profile.aggressive_rusher")
	assert_true(bool(aggressive_plan.get("attack", false)), "aggressive profile plans attack at 60s vs weaker observed force")
	aggressive_ai._run_attack_step()
	var aggressive_attacking: int = 0
	for unit: SkirmishUnitEntity in aggressive_army:
		if unit.is_alive() and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			aggressive_attacking += 1
	assert_greater(float(aggressive_attacking), 0.0, "aggressive controller issues public attack orders")
	turtle_ai._elapsed = 60.0
	turtle_ai._refresh_strategic_plan()
	var turtle_plan: Dictionary = turtle_ai.get_last_plan()
	assert_eq(turtle_plan.get("profile_id"), &"ai_profile.turtle_defender")
	assert_false(bool(turtle_plan.get("attack", false)), "turtle profile holds attack before 420s timing")
	turtle_ai._run_attack_step()
	var turtle_attacking: int = 0
	for unit: SkirmishUnitEntity in turtle_army:
		if unit.is_alive() and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			turtle_attacking += 1
	assert_eq(turtle_attacking, 0, "turtle controller does not attack at 60s")
	# Planning is deterministic for the same profile/state.
	var replay_world: SkirmishWorld = await _spawn_world(&"ai_profile.aggressive_rusher", false)
	var replay_ai: SkirmishAiController = replay_world.get_ai_controller(2)
	assert_not_null(replay_ai)
	if replay_ai != null:
		_spawn_army(replay_world, 2, 5, ai_spawn + Vector3(4.0, 0.0, 0.0))
		_spawn_army(replay_world, 1, 1, target_spot)
		replay_ai._elapsed = 60.0
		replay_ai._refresh_strategic_plan()
		var replay_plan: Dictionary = replay_ai.get_last_plan()
		assert_eq(replay_plan.get("profile_id"), aggressive_plan.get("profile_id"))
		assert_eq(replay_plan.get("stance"), aggressive_plan.get("stance"))
		assert_eq(replay_plan.get("attack"), aggressive_plan.get("attack"))
		assert_eq(replay_plan.get("reasons"), aggressive_plan.get("reasons"))
