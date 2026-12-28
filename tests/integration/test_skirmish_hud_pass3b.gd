extends "res://tests/framework/test_case.gd"
## Integration tests for HUD Pass 3b/3e on the real SkirmishMatch composition:
## nations subtitle, providers/audio wiring, building-hosted ages/research/upgrade
## flows with real mouse/wheel/keyboard input, in-menu combat log paging, counter
## hints, minimap water, dimmed tile gating and pause-aware timers.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const VIEWPORT_RECT := Rect2(0.0, 0.0, 1600.0, 900.0)


func _spawn_match(options: Dictionary = {}) -> SkirmishMatch:
	MatchSetupState.reset()
	var spawn_options: Dictionary = {"fog_of_war_enabled": false}
	for key: Variant in options.keys():
		spawn_options[key] = options[key]
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 317, &"duel", spawn_options)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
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


func _press_input_action(action_name: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = true
	get_scene_tree().root.push_input(event)
	await get_scene_tree().process_frame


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


func _push_key(keycode: Key) -> void:
	var window: Window = get_scene_tree().root
	for is_pressed: bool in [true, false]:
		var key_event := InputEventKey.new()
		key_event.keycode = keycode
		key_event.physical_keycode = keycode
		key_event.pressed = is_pressed
		window.push_input(key_event)
		await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _workers(world: Variant, player_id: int = PLAYER) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and is_instance_valid(unit) and bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _non_worker(world: Variant, player_id: int) -> Variant:
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and is_instance_valid(unit) and not bool(unit.call("is_worker")):
			return unit
	return null


func _selected_entities(match_scene: SkirmishMatch, entities: Array) -> void:
	match_scene.get_selection().select_many(entities)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	await get_scene_tree().process_frame


func _selected_one(match_scene: SkirmishMatch, entity: Variant) -> void:
	match_scene.get_selection().select_only(entity)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	await get_scene_tree().process_frame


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
	assert_true(result is Dictionary and bool((result as Dictionary).get("ok", false)), "build request for %s succeeds (%s)" % [building_id, str(result)])
	var building: Variant = _owned_building(world, building_id)
	_advance_until(world, func() -> bool: return building != null and bool(building.call("is_constructed")), 60.0)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	return building


func _tile_mini_bar(menu: SkirmishCommandMenu, tile_id: String) -> ProgressBar:
	var button: Button = menu.get_tile_button(tile_id)
	if button == null:
		return null
	return button.get_node_or_null(^"MiniBar") as ProgressBar


func _tile_badge(menu: SkirmishCommandMenu, tile_id: String) -> Label:
	var button: Button = menu.get_tile_button(tile_id)
	if button == null:
		return null
	return button.get_node_or_null(^"BadgeLabel") as Label


func test_match_wires_seed_subtitle_nations_minimap_water_audio_and_providers() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	assert_false(MatchSetupState.has_pending, "match consumed the pending nation setup before HUD wiring")
	assert_eq(hud.get_map_name(), "Test Valley #317 | Aurelith Compact vs Ironvale Clans | Skirmish", "HUD subtitle carries seed + nations (consumed before HUD wiring)")
	assert_eq(minimap.get_map_title(), "Test Valley #317", "minimap title includes the terrain seed")
	assert_eq(match_scene.get_player_nation_id(), &"nation.aurelith", "local player defaults to Aurelith")
	assert_eq(match_scene.get_enemy_nation_id(), &"nation.ironvale", "enemy defaults to Ironvale")
	assert_eq(world.call("get_player_nation_id", PLAYER), &"nation.aurelith", "world configured with the player nation before start_match")
	assert_eq(world.call("get_player_nation_id", ENEMY), &"nation.ironvale", "world configured with the enemy nation before start_match")
	assert_true(minimap.has_water_rendering(), "minimap renders map water features")
	var counts: Dictionary = minimap.get_water_feature_counts()
	assert_greater(float(counts.get("lake", 0)), 0.0, "minimap draws the lake")
	assert_greater(float(counts.get("river_points", 0)), 1.0, "minimap draws the river polyline")
	assert_greater(float(counts.get("fords", 0)), 0.0, "minimap marks the fords")
	assert_not_null(minimap.get_threat_provider(), "minimap has the threat provider wired")
	var threat_provider: MinimapThreatProvider = minimap.get_threat_provider()
	assert_eq(threat_provider.get_bounds(), world.call("get_bounds") as Rect2, "threat provider uses the world bounds")
	assert_true(minimap.is_auto_processing(), "minimap auto-processes while unpaused")
	var audio: AudioCueService = match_scene.get_node_or_null("AudioCueService") as AudioCueService
	assert_not_null(audio, "AudioCueService child node exists on SkirmishMatch")
	if audio != null:
		assert_true(audio.is_auto_processing(), "audio cues auto-process while unpaused")
		assert_true(audio.is_attached(), "audio cues are attached to the EventBus")
		assert_eq(audio.get_parent(), match_scene, "AudioCueService is a child of SkirmishMatch")
	assert_eq(hud.current_age_button_text(), "Outpost Age", "age badge shows the starting age")
	assert_false(hud.is_combat_log_open(), "combat log closed at match start")
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_false(menu.is_visible_in_tree(), "CommandMenu hidden at match start (clean HUD)")
	# The starting Town Center hosts Train + Age; research is hosted by other buildings only.
	var town_center: Variant = _owned_building(world, &"building.town_center")
	assert_not_null(town_center, "player starts with a Town Center")
	await _selected_one(match_scene, town_center)
	assert_eq(menu.get_tab_ids(), [&"train", &"age", &"hero", &"garrison"], "Town Center hosts Train, Age, Hero recall and Garrison tabs")
	assert_false(menu.get_tab_ids().has(&"research"), "no global research panel/tab on the Town Center")
	assert_false(hud.is_controls_card_visible(), "controls help is folded away by default")


func test_research_flow_hosted_real_clicks_progress_completion_and_esc() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var camp: Variant = await _build_and_finish(match_scene, &"building.resource_camp")
	assert_not_null(camp, "Resource Camp constructed for research host")
	await _selected_one(match_scene, camp)
	assert_eq(menu.get_tab_ids(), [&"research"], "Resource Camp shows Research only")
	assert_eq(menu.get_active_tab(), &"research", "Research is the active tab")
	var agri_def: Variant = world.call("get_technology_definition", &"tech.agriculture")
	assert_not_null(agri_def, "Agriculture definition exists")
	if agri_def == null:
		return
	var agri_cost: Dictionary = agri_def.get("resource_cost") as Dictionary
	var agri_cost_text: String = SkirmishHudFormat.format_cost(agri_cost)
	var tip: String = menu.get_tile_tooltip("tech.agriculture")
	assert_true(tip.contains("Agriculture") and tip.contains(agri_cost_text), "research tooltip carries name and authored cost (%s expected %s)" % [tip, agri_cost_text])
	var row: Button = menu.get_tile_button("tech.agriculture")
	assert_not_null(row, "Agriculture tile exists on the Resource Camp page")
	var before: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	await _click_control(row)
	assert_eq(StringName(str(world.call("get_active_research", PLAYER))), &"tech.agriculture", "real click starts Agriculture research")
	var resources: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for raw_kind: Variant in agri_cost.keys():
		var kind: StringName = StringName(str(raw_kind))
		var expected_spent: int = int(agri_cost[raw_kind])
		assert_eq(
			int(before.get(String(kind), 0)) - int(resources.get(String(kind), 0)), expected_spent,
			"research spent authored %s cost" % String(kind)
		)
	assert_eq(hud.get_feedback_text(), "Researching Agriculture.", "world feedback surfaces on the HUD")
	assert_false(hud.is_feedback_error())
	assert_true(hud.get_active_research_text().contains("Agriculture"), "active research text names Agriculture")
	assert_true(hud.get_combat_log_entry_texts().has("Researching Agriculture."), "world feedback is logged to the combat log")
	await wait_physics_frames(2)
	row = menu.get_tile_button("tech.agriculture")
	assert_true(row.disabled, "active research tile is not clickable")
	assert_almost_eq(row.modulate.r, 1.0, 0.02, "active research tile stays bright")
	var bar: ProgressBar = _tile_mini_bar(menu, "tech.agriculture")
	assert_true(bar != null and bar.visible, "active research tile shows progress bar")
	assert_true(menu.get_status_progress_bar().visible, "status strip shows research progress")
	assert_true(hud.get_active_research_text().contains("Agriculture"), "active label persists during research")
	# World ticks update progress in the host building's page. Derive the
	# effective duration from the definition and the active nation's research
	# speed multiplier so partial progress lands mid-research.
	var research_time: float = float(agri_def.get("research_time"))
	var research_speed: float = float(world.call("get_nation_research_speed_multiplier", PLAYER))
	var effective_research_time: float = research_time / maxf(research_speed, 0.001)
	world.call("advance", maxf(effective_research_time * 0.5, 1.0))
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	bar = _tile_mini_bar(menu, "tech.agriculture")
	assert_true(bar != null and bar.visible, "progress bar persists mid-research")
	var expected_research_progress: float = clampf(float(world.call("get_research_progress", PLAYER)), 0.0, 1.0)
	assert_greater(expected_research_progress, 0.35, "mid-research progress shows clear progress")
	assert_almost_eq(bar.value, expected_research_progress, 0.02, "active research bar tracks world progress")
	var badge: Label = _tile_badge(menu, "tech.agriculture")
	assert_true(badge != null and badge.text.ends_with("%"), "tile shows live percent badge")
	assert_true(menu.get_status_label().text.contains("Researching"), "status strip says Researching")
	# Finish research; completion surfaces through world signal + combat log.
	var elapsed: float = _advance_until(
		world,
		func() -> bool: return (world.call("get_researched_technologies", PLAYER) as Array).has(&"tech.agriculture"),
		effective_research_time + 5.0
	)
	assert_true(elapsed > 0.0, "research completes through world.advance")
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	assert_true(hud.get_feedback_text().contains("Agriculture research complete."), "completion feedback shown (%s)" % hud.get_feedback_text())
	assert_eq(hud.get_active_research_text(), "", "active label clears when research completes")
	row = menu.get_tile_button("tech.agriculture")
	var done_badge: Label = _tile_badge(menu, "tech.agriculture")
	assert_true(done_badge != null and done_badge.text == "✓", "researched tile shows check badge")
	assert_true(row.disabled, "researched tile not clickable")
	assert_almost_eq(row.modulate.r, 1.0, 0.02, "researched tile stays distinct from dimmed")
	assert_true(menu.get_tile_tooltip("tech.agriculture").contains("Researched"), "researched tooltip state")
	assert_false(menu.get_status_progress_bar().visible, "status progress clears when research completes")
	assert_true(hud.get_combat_log_entry_texts().has("Agriculture research complete."), "completion logged")
	# A locked tech stays visible but dimmed; clicking it emits nothing.
	var locked_tile: Button = menu.get_tile_button("tech.toolmaking")
	assert_not_null(locked_tile, "locked hosted tech stays visible")
	assert_true(locked_tile.disabled, "locked tech tile disabled")
	assert_true(locked_tile.modulate.r < 0.75, "locked tech tile dimmed")
	assert_false(menu.get_tile_tooltip("tech.toolmaking").is_empty(), "locked tech tooltip carries a reason")
	await _click_control(locked_tile)
	assert_eq(StringName(str(world.call("get_active_research", PLAYER))), &"", "dimmed locked click starts no research")
	assert_false(hud.is_feedback_error(), "dimmed click produces no error feedback")
	assert_false(hud.press_research_tile(&"tech.toolmaking"), "press_research_tile ignores dimmed tile")
	# Esc closes the in-menu combat log before the pause menu.
	hud.set_combat_log_open(true)
	await wait_physics_frames(2)
	assert_true(hud.is_combat_log_open(), "log opened for Esc priority check")
	await _push_key(KEY_ESCAPE)
	assert_false(hud.is_combat_log_open(), "Esc closes the log section first")
	assert_false(match_scene.is_pause_menu_open(), "Esc closing the log does not open pause")
	assert_eq(menu.get_context(), &"building", "building menu restored after Esc closes the log")
	await _push_key(KEY_ESCAPE)
	assert_true(match_scene.is_pause_menu_open(), "second Esc opens the pause menu")
	match_scene.close_pause_menu()
	await wait_physics_frames(3)


func test_age_advance_real_click_progress_completion_and_icon() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var town_center: Variant = _owned_building(world, &"building.town_center")
	assert_not_null(town_center, "player starts with a Town Center for the age flow")
	await _selected_one(match_scene, town_center)
	await _click_control(menu.get_tab_button(&"age"))
	await wait_physics_frames(2)
	assert_eq(menu.get_active_tab(), &"age", "Age tab active on the Town Center")
	var age_button: Button = menu.get_tile_button(hud.get_age_tile_id())
	assert_not_null(age_button, "next-age tile exists")
	var outpost_texture: Texture2D = SkirmishHudIcons.get_icon(hud.get_age_icon_key())
	var feudal_def: Variant = world.call("get_next_age_definition", PLAYER)
	assert_not_null(feudal_def, "Outpost offers Feudal Age next")
	if feudal_def == null:
		return
	var feudal_cost: Dictionary = feudal_def.get("resource_cost") as Dictionary
	var feudal_name: String = str(feudal_def.get("display_name"))
	var feudal_time: float = float(feudal_def.get("research_time"))
	var age_speed: float = float(world.call("get_nation_research_speed_multiplier", PLAYER))
	var effective_age_time: float = feudal_time / maxf(age_speed, 0.001)
	var tip: String = menu.get_tile_tooltip(hud.get_age_tile_id())
	var expected_cost_text: String = SkirmishHudFormat.format_cost(feudal_cost)
	assert_true(tip.contains(feudal_name), "age tooltip names the target age (%s)" % tip)
	assert_true(tip.contains(expected_cost_text), "age tooltip names the authored advance cost (%s expected %s)" % [tip, expected_cost_text])
	# Fund any deficit against the current wallet so the real click can start
	# the advance with the authored (food-priced) cost.
	var wallet_before: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for raw_kind: Variant in feudal_cost.keys():
		var fund_kind: StringName = StringName(str(raw_kind))
		var amount: int = int(feudal_cost[raw_kind])
		var deficit: int = amount - int(wallet_before.get(String(fund_kind), 0))
		if deficit > 0:
			world.call("deposit_resource", PLAYER, fund_kind, deficit)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	age_button = menu.get_tile_button(hud.get_age_tile_id())
	assert_false(age_button.disabled, "funded age tile is enabled for the real click")
	var before: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	await _click_control(age_button)
	var resources: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for raw_kind: Variant in feudal_cost.keys():
		var cost_kind: StringName = StringName(str(raw_kind))
		var expected_spent: int = int(feudal_cost[raw_kind])
		assert_eq(
			int(before.get(String(cost_kind), 0)) - int(resources.get(String(cost_kind), 0)), expected_spent,
			"age advance spent the authored %s cost" % String(cost_kind)
		)
	var expected_advance_feedback: String = "Advancing to %s." % feudal_name
	assert_eq(hud.get_feedback_text(), expected_advance_feedback, "advance feedback shown")
	assert_true(hud.is_age_advancing(), "HUD tracks advancing state")
	assert_true(hud.get_combat_log_entry_texts().has(expected_advance_feedback), "advance feedback logged")
	await wait_physics_frames(2)
	age_button = menu.get_tile_button(hud.get_age_tile_id())
	var badge: Label = _tile_badge(menu, hud.get_age_tile_id())
	assert_true(badge != null and badge.text.ends_with("%"), "advancing age tile shows progress percent")
	assert_true(age_button.disabled, "advancing age tile not clickable")
	assert_almost_eq(age_button.modulate.r, 1.0, 0.02, "active age tile stays bright")
	var bar: ProgressBar = _tile_mini_bar(menu, hud.get_age_tile_id())
	assert_true(bar != null and bar.visible, "age tile progress bar visible while advancing")
	assert_true(bar.value >= 0.0 and bar.value < 1.0, "age tile progress bar starts mid-advance range")
	assert_true(menu.get_status_progress_bar().visible, "status strip shows age progress")
	var partial_time: float = maxf(effective_age_time * 0.4, 2.0)
	world.call("advance", partial_time)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	var expected: float = clampf(float(world.call("get_age_advance_progress", PLAYER)), 0.0, 1.0)
	assert_greater(expected, 0.35, "40%% of the age advance shows clear progress")
	assert_true(hud.get_age_progress_value() > 0.35, "HUD progress mirrors world age progress")
	assert_almost_eq(hud.get_age_progress_value(), expected, 0.01, "HUD progress mirrors world age progress")
	bar = _tile_mini_bar(menu, hud.get_age_tile_id())
	assert_true(bar != null, "age bar persists mid-advance")
	assert_almost_eq(bar.value, expected, 0.01, "age progress bar mirrors world age progress")
	badge = _tile_badge(menu, hud.get_age_tile_id())
	var expected_badge: String = "%d%%" % int(round(expected * 100.0))
	assert_true(badge != null and badge.text == expected_badge, "age tile badge shows live percent (%s vs %s)" % [badge.text if badge != null else "null", expected_badge])
	var elapsed: float = _advance_until(
		world,
		func() -> bool:
			var current: Variant = world.call("get_current_age_definition", PLAYER)
			return current != null and StringName(str(current.get("age_id"))) == StringName(str(feudal_def.get("age_id"))),
		effective_age_time + 10.0
	)
	assert_true(elapsed > 0.0, "age advance completes through world.advance")
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	assert_false(hud.is_age_advancing(), "advancing state clears on completion")
	var current_after: Variant = world.call("get_current_age_definition", PLAYER)
	var next_after: Variant = world.call("get_next_age_definition", PLAYER)
	assert_not_null(current_after, "current age definition exists after advance")
	assert_not_null(next_after, "next age definition exists after Feudal")
	if current_after == null or next_after == null:
		return
	var current_age_id: StringName = StringName(str(current_after.get("age_id")))
	var current_age_name: String = str(current_after.get("display_name"))
	var next_age_id: StringName = StringName(str(next_after.get("age_id")))
	var next_age_name: String = str(next_after.get("display_name"))
	assert_eq(hud.current_age_button_text(), current_age_name, "age badge shows the completed age")
	assert_eq(hud.get_current_age_id(), current_age_id)
	assert_eq(hud.get_current_age_name(), current_age_name)
	var expected_icon_key: StringName = (
		next_age_id if SkirmishHudIcons.is_known_key(next_age_id) else current_age_id
	)
	assert_eq(hud.get_age_icon_key(), expected_icon_key, "age glyph key follows the known next age after completion")
	assert_true(SkirmishHudIcons.get_icon(hud.get_age_icon_key()) != outpost_texture, "age glyph texture updates")
	assert_eq(hud.get_next_age_name(), next_age_name, "next age updates after completion")
	assert_true(hud.get_feedback_text().contains("%s reached!" % current_age_name), "age completion feedback shown (%s)" % hud.get_feedback_text())
	assert_true(menu.get_tile_tooltip(hud.get_age_tile_id()).contains(next_age_name), "tooltip advertises %s" % next_age_name)
	# After Feudal: the next age tile is visible but dimmed (missing required buildings).
	var required_names: Array[String] = []
	var required_raw: Variant = next_after.get("required_buildings")
	if required_raw is Array:
		for raw_id: Variant in required_raw as Array:
			var required_def: Variant = world.call("get_building_definition", StringName(str(raw_id)))
			if required_def != null:
				required_names.append(str(required_def.get("display_name")))
	var expected_requires: String = "Requires %s" % ", ".join(required_names)
	var castle_button: Button = menu.get_tile_button(hud.get_age_tile_id())
	assert_not_null(castle_button, "Castle Age tile stays visible")
	assert_true(castle_button.disabled, "Castle Age blocked without required buildings (%s)" % expected_requires)
	assert_true(castle_button.modulate.r < 0.75, "blocked Castle Age tile dimmed")
	assert_true(menu.get_tile_tooltip(hud.get_age_tile_id()).contains(expected_requires), "blocked age tooltip names required buildings (%s expected %s)" % [menu.get_tile_tooltip(hud.get_age_tile_id()), expected_requires])
	assert_false(menu.get_status_progress_bar().visible, "age progress strip hides when idle")
	await _click_control(castle_button)
	assert_false(bool(world.call("is_advancing_age", PLAYER)), "dimmed Castle Age click starts nothing")


func test_enemy_selection_counter_hints_and_safe_fallback() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var enemy_unit: Variant = _non_worker(world, ENEMY)
	assert_not_null(enemy_unit, "enemy starts with a non-worker unit")
	if enemy_unit != null:
		await _selected_one(match_scene, enemy_unit)
		var title: String = hud.get_selection_title()
		var status: String = hud.get_selection_status_text()
		assert_eq(menu.get_header_kicker_label().text, "Enemy Unit", "enemy selection header kicker is marked")
		assert_true(title.contains("Militia"), "enemy selection title names the unit (%s)" % title)
		assert_true(status.contains("Counter with:"), "enemy unit selection appends a counter hint (%s)" % status)
		assert_true(status.contains("Archer") or status.contains("Crossbowman"), "Militia suggests ranged counters (%s)" % status)
		assert_eq(menu.get_context(), &"card", "enemy unit uses identity card context")
		assert_eq(menu.get_tab_ids().size(), 0, "enemy identity card exposes no tab")
		assert_false(menu.get_header_status_label().text.contains("Counter with:"), "identity header keeps the first status line only")
		assert_true(menu.get_header_status_label().tooltip_text.contains("Counter with:"), "full counter hint carried by the header tooltip")
		assert_false(hud.is_upgrade_option_visible(), "enemy units never show an upgrade option")
	# Own unit selection carries no counter hint.
	var own_unit: Variant = _non_worker(world, PLAYER)
	if own_unit != null:
		await _selected_one(match_scene, own_unit)
		assert_false(hud.get_selection_status_text().contains("Counter with:"), "own selection has no counter hint")
	# Enemy worker has no counter: safe fallback leaves status untouched.
	var enemy_workers: Array = _workers(world, ENEMY)
	if not enemy_workers.is_empty():
		await _selected_one(match_scene, enemy_workers[0])
		assert_false(hud.get_selection_status_text().contains("Counter with:"), "worker selection has no counter hint")
	# Enemy building: either a valid hint or a clean fallback, never an upgrade tab.
	var enemy_buildings: Array = world.call("get_buildings", ENEMY)
	if not enemy_buildings.is_empty():
		await _selected_one(match_scene, enemy_buildings[0])
		var building_status: String = hud.get_selection_status_text()
		if building_status.contains("Counter with:"):
			assert_true(building_status.contains("Counter with: "), "building hint uses the counter prefix")
		assert_false(hud.is_upgrade_option_visible(), "enemy building has no upgrade button")
		assert_false(menu.get_tab_ids().has(&"upgrade"), "enemy building exposes no Upgrade tab")
		assert_true(hud.get_selection_title().contains("Town Center"), "enemy Town Center selection title (%s)" % hud.get_selection_title())


func test_combat_log_paged_toggle_wheel_and_world_feedback() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	assert_false(hud.is_combat_log_open(), "combat log closed by default")
	EventBus.publish(&"combat_hit", {"attacker_id": 3, "target_id": 9, "damage": 24.0, "position": Vector3.ZERO, "target_owner_player_id": PLAYER})
	EventBus.publish(&"map_event_started", {"event_id": &"event_storm", "position": Vector3(2.0, 0.0, 3.0), "severity": 0.75, "duration": 12.0, "label": "Storm"})
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	for removed_name: String in ["CombatLogButton", "HelpToggleTile", "HudToggleTile"]:
		assert_null(hud.find_child(removed_name, true, false), "bottom-right button %s is removed from the HUD" % removed_name)
	# The bottom-right log button is gone; the project-defined toggle_combat_log
	# input action bridge (L) opens the log inside the CommandMenu.
	assert_true(InputMap.has_action(&"toggle_combat_log"), "toggle_combat_log action is defined in project settings")
	await _press_input_action(&"toggle_combat_log")
	assert_true(hud.is_combat_log_open(), "toggle_combat_log action opens the log section")
	assert_true(menu.is_visible_in_tree(), "log renders inside the integrated CommandMenu")
	assert_eq(menu.get_context(), &"log", "log overrides the menu context")
	assert_eq(menu.get_view().get("mode", ""), "list", "log uses compact list rows")
	var menu_rect: Rect2 = menu.get_global_rect()
	assert_true(VIEWPORT_RECT.encloses(menu_rect), "log section fits inside the minimap band (%s)" % menu_rect)
	var column_rect: Rect2 = hud.get_resource_column().get_global_rect()
	assert_false(menu_rect.intersects(column_rect), "log section clear of the minimap resource column")
	var strip_rect: Rect2 = hud.get_match_strip().get_global_rect()
	assert_false(menu_rect.intersects(strip_rect), "log section clear of the objective strip")
	var texts: Array[String] = hud.get_combat_log_entry_texts()
	assert_true(_any_contains(texts, "hits Entity 9"), "combat hit text logged (%s)" % str(texts))
	assert_true(_any_contains(texts, "event_storm"), "map event text logged (%s)" % str(texts))
	var newest_row: Button = menu.get_tile_button("log:0")
	assert_not_null(newest_row, "newest entry is row log:0")
	var newest_label: Label = newest_row.find_child("RowLabel", true, false) as Label
	assert_true(newest_label != null and newest_label.text.contains("Event event_storm started"), "newest-first ordering puts the map event first (%s)" % (newest_label.text if newest_label != null else "null"))
	var row_icon: TextureRect = newest_row.find_child("RowIcon", true, false) as TextureRect
	assert_true(row_icon != null and row_icon.texture != null, "log row carries a category icon")
	# World feedback is appended live while the log section is open.
	world.call("request_research", PLAYER, &"tech.does_not_exist")
	await wait_physics_frames(3)
	texts = hud.get_combat_log_entry_texts()
	assert_true(_any_contains(texts, "Unknown technology."), "world feedback logged live (%s)" % str(texts))
	assert_true(hud.is_feedback_error(), "unknown tech feedback is an error")
	newest_row = menu.get_tile_button("log:0")
	newest_label = newest_row.find_child("RowLabel", true, false) as Label
	assert_true(newest_label != null and newest_label.text.contains("Unknown technology."), "live feedback becomes the newest row")
	for index: int in range(12):
		EventBus.publish(&"combat_hit", {"attacker_id": 3, "target_id": 9 + index, "damage": 10.0, "position": Vector3.ZERO, "target_owner_player_id": PLAYER})
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	texts = hud.get_combat_log_entry_texts()
	assert_eq(texts.size(), 8, "combat log keeps at most 8 entries")
	assert_eq(menu.get_all_tile_ids().size(), 8, "rendered log rows clamp to 8")
	assert_eq(menu.get_page_count(), 2, "8 rows page as 4 + 4")
	assert_eq(menu.get_tile_ids().size(), 4, "current log page carries 4 rows")
	# Real wheel over the menu flips pages instead of zooming the camera.
	var zoom_before: float = float(rig.get("_distance_target"))
	var center: Vector2 = menu.get_global_rect().get_center()
	await _real_wheel(center, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(menu.get_page(), 1, "wheel down over the menu turns the log page")
	assert_true(menu.get_tile_ids().has("log:7"), "second page carries the oldest entry")
	assert_almost_eq(float(rig.get("_distance_target")), zoom_before, 0.001, "wheel over the menu never zooms the camera")
	await _real_wheel(center, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(menu.get_page(), 1, "page stays clamped on the last page")
	assert_almost_eq(float(rig.get("_distance_target")), zoom_before, 0.001, "clamped wheel at the menu edge stays consumed")
	await _real_wheel(center, MOUSE_BUTTON_WHEEL_UP)
	assert_eq(menu.get_page(), 0, "wheel up returns to the newest rows")
	assert_almost_eq(float(rig.get("_distance_target")), zoom_before, 0.001, "wheel up over the menu does not zoom")
	# Toggling the input action closes the section and restores the clean HUD.
	await _press_input_action(&"toggle_combat_log")
	assert_false(hud.is_combat_log_open(), "toggle_combat_log action closes the log section")
	assert_false(menu.is_visible_in_tree(), "clean HUD hides the menu once the log closes")
	await _press_input_action(&"toggle_combat_log")
	assert_true(hud.is_combat_log_open(), "toggle_combat_log action reopens the section")
	assert_eq(menu.get_all_tile_ids().size(), 8, "reopened log keeps the latest 8 entries")
	hud.set_combat_log_open(false)
	await wait_physics_frames(2)


func _any_contains(values: Array[String], needle: String) -> bool:
	for value: String in values:
		if value.contains(needle):
			return true
	return false


func test_audio_pause_and_threat_markers_are_pause_aware() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	var audio: AudioCueService = match_scene.get_node_or_null("AudioCueService") as AudioCueService
	assert_not_null(audio, "AudioCueService child exists")
	if audio == null:
		return
	var threat_provider: MinimapThreatProvider = minimap.get_threat_provider()
	assert_not_null(threat_provider, "minimap threat provider wired")
	assert_true(audio.is_auto_processing(), "audio auto-process starts enabled")
	assert_true(minimap.is_auto_processing(), "minimap auto-process starts enabled")
	EventBus.publish(&"threat_updated", {"player_id": PLAYER, "threat_level": 0.8, "threats": [{"position": Vector3(4.0, 0.0, 3.0), "severity": 0.9, "label": "Raiders"}]})
	EventBus.publish(&"map_event_started", {"event_id": &"event_test", "position": Vector3(-5.0, 0.0, 5.0), "severity": 0.7, "duration": 10.0, "label": "Storm"})
	EventBus.publish(&"combat_hit", {"attacker_id": 3, "target_id": 9, "damage": 25.0, "position": Vector3(1.0, 0.0, 1.0)})
	for i: int in range(8):
		await get_scene_tree().process_frame
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	assert_greater(float(minimap.get_threat_marker_count()), 1.0, "threat, event and combat markers appear on the minimap")
	var pulse_before: float = minimap.get_pulse_time()
	assert_greater(pulse_before, 0.0, "minimap pulse advances while unpaused")
	match_scene.open_pause_menu()
	await wait_physics_frames(2)
	assert_true(match_scene.is_menu_paused(), "pause menu pauses the match")
	assert_false(audio.is_auto_processing(), "audio cues pause with the pause menu")
	assert_false(minimap.is_auto_processing(), "minimap pauses with the pause menu")
	var pulse_paused: float = minimap.get_pulse_time()
	var markers_paused: int = minimap.get_threat_marker_count()
	for i: int in range(8):
		await get_scene_tree().process_frame
		await get_scene_tree().physics_frame
	assert_almost_eq(minimap.get_pulse_time(), pulse_paused, 0.0001, "minimap pulse stays frozen while paused")
	assert_eq(minimap.get_threat_marker_count(), markers_paused, "threat markers stay frozen while paused")
	match_scene.close_pause_menu()
	await wait_physics_frames(3)
	assert_false(match_scene.is_menu_paused(), "closing pause resumes")
	assert_true(audio.is_auto_processing(), "audio cues resume after unpausing")
	assert_true(minimap.is_auto_processing(), "minimap resumes after unpausing")
	for i: int in range(5):
		await get_scene_tree().process_frame
	assert_greater(minimap.get_pulse_time(), pulse_paused, "minimap pulse resumes after unpausing")
	threat_provider.advance(60.0)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	assert_eq(minimap.get_threat_marker_count(), 0, "expired threat markers disappear from the minimap")


func test_building_upgrade_tab_real_click_dim_gate_and_world_feedback() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var workers: Array = _workers(world)
	assert_greater(float(workers.size()), 0.0, "own workers exist")
	if workers.is_empty():
		return
	var worker_ids: Array[int] = []
	for worker: Variant in workers:
		worker_ids.append(int(worker.get("entity_id")))
	var build_pos: Vector3 = _find_build_position(world, &"building.watchtower")
	assert_true(build_pos.x < 9000.0, "found a valid watchtower placement position")
	var placed: Dictionary = world.call("request_build", PLAYER, worker_ids, &"building.watchtower", build_pos) as Dictionary
	assert_true(bool(placed.get("ok", false)), "world accepts the watchtower placement (%s)" % str(placed))
	var tower: Variant = placed.get("building")
	if tower == null:
		return
	var build_elapsed: float = _advance_until(world, func() -> bool: return bool(tower.call("is_constructed")), 60.0)
	assert_true(build_elapsed > 0.0, "workers complete the watchtower")
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	await _selected_one(match_scene, tower)
	assert_true(hud.is_upgrade_option_visible(), "selecting an owned upgradable building exposes the Upgrade tab")
	# Watchtower is also a garrison host (GarrisonCatalog), so it exposes both tabs.
	assert_eq(menu.get_tab_ids(), [&"upgrade", &"garrison"], "Watchtower exposes Upgrade and Garrison tabs")
	assert_eq(menu.get_active_tab(), &"upgrade", "Upgrade tab active by default")
	var upgrade_button: Button = hud.get_upgrade_button()
	assert_not_null(upgrade_button, "upgrade tile rendered inside the CommandMenu")
	assert_true(menu.get_global_rect().encloses(upgrade_button.get_global_rect()), "upgrade tile lives inside the menu band")
	var tower_display_name: String = str(tower.call("get_display_name"))
	var tower_def_preview: Variant = tower.get("definition")
	var preview_target_id: StringName = StringName(str(tower_def_preview.get("upgrades_to")))
	var preview_target_def: Variant = world.call("get_building_definition", preview_target_id)
	assert_not_null(preview_target_def, "upgrade target definition exists")
	if preview_target_def == null:
		return
	var preview_target_name: String = str(preview_target_def.get("display_name"))
	var preview_target_cost: Dictionary = preview_target_def.call("get_cost") as Dictionary
	var expected_upgrade_text: String = "Upgrade → %s (%s)" % [
		preview_target_name, SkirmishHudFormat.format_compact_cost(preview_target_cost),
	]
	assert_eq(hud.get_upgrade_button_text(), expected_upgrade_text, "upgrade tile names the target and authored cost")
	var tip: String = menu.get_tile_tooltip("upgrade")
	assert_true(tip.contains("Upgrade to %s" % preview_target_name), "upgrade tooltip names the target (%s)" % tip)
	assert_true(tip.contains("Requires a later age"), "upgrade tooltip surfaces the age-lock reason (%s)" % tip)
	assert_true(upgrade_button.disabled, "age-locked upgrade tile is dimmed/disabled")
	assert_true(upgrade_button.modulate.r < 0.75, "age-locked upgrade tile darkened")
	var resources_before: Dictionary = (world.call("get_player_resources", PLAYER) as Dictionary).duplicate()
	await _click_control(upgrade_button)
	await wait_physics_frames(2)
	assert_false(bool(world.call("is_upgrading", PLAYER, int(tower.get("entity_id")))) if world.has_method("is_upgrading") else false, "dimmed upgrade click starts nothing")
	var resources_after_click: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	assert_eq(int(resources_after_click.get("wood", -1)), int(resources_before.get("wood", -2)), "dimmed upgrade click spends no wood")
	assert_eq(int(resources_after_click.get("stone", -1)), int(resources_before.get("stone", -2)), "dimmed upgrade click spends no stone")
	assert_false(hud.is_feedback_error(), "dimmed upgrade click produces no error feedback")
	assert_true(tower.call("is_constructed"), "watchtower stays constructed after the ignored click")
	# Reach Feudal Age so Guard Tower unlocks; top up any authored age cost deficit.
	var next_age_def: Variant = world.call("get_next_age_definition", PLAYER)
	var next_age_time: float = float(next_age_def.get("research_time")) if next_age_def != null else 60.0
	if next_age_def != null:
		var age_cost: Dictionary = next_age_def.get("resource_cost") as Dictionary
		var wallet_before_age: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
		for raw_kind: Variant in age_cost.keys():
			var kind: StringName = StringName(str(raw_kind))
			var deficit: int = int(age_cost[raw_kind]) - int(wallet_before_age.get(kind, 0))
			if deficit > 0:
				world.call("deposit_resource", PLAYER, kind, deficit)
	var advance_result: Variant = world.call("request_advance_age", PLAYER)
	assert_true(advance_result is Dictionary and bool((advance_result as Dictionary).get("ok", false)), "age advance accepted")
	var age_elapsed: float = _advance_until(
		world,
		func() -> bool:
			var current: Variant = world.call("get_current_age_definition", PLAYER)
			return current != null and StringName(str(current.get("age_id"))) == &"age.feudal",
		next_age_time + 10.0
	)
	assert_true(age_elapsed > 0.0, "Feudal Age reached")
	var tower_definition: Variant = tower.get("definition")
	var upgrade_target_id: StringName = StringName(str(tower_definition.get("upgrades_to")))
	var upgrade_target_def: Variant = world.call("get_building_definition", upgrade_target_id)
	var upgrade_cost: Dictionary = upgrade_target_def.call("get_cost") if upgrade_target_def != null else {}
	var upgrade_wood: int = int(upgrade_cost.get("wood", 0))
	var upgrade_stone: int = int(upgrade_cost.get("stone", 0))
	var wallet_after_age: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for raw_kind: Variant in upgrade_cost.keys():
		var kind: StringName = StringName(str(raw_kind))
		var upgrade_deficit: int = int(upgrade_cost[raw_kind]) + 10 - int(wallet_after_age.get(kind, 0))
		if upgrade_deficit > 0:
			world.call("deposit_resource", PLAYER, kind, upgrade_deficit)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	assert_true(hud.is_upgrade_option_visible(), "upgrade tile stays visible after age advance")
	upgrade_button = hud.get_upgrade_button()
	assert_false(upgrade_button.disabled, "unlocked affordable upgrade tile is enabled")
	assert_almost_eq(upgrade_button.modulate.r, 1.0, 0.02, "unlocked upgrade tile returns to full brightness")
	assert_false(menu.get_tile_tooltip("upgrade").contains("Requires"), "unlocked upgrade tooltip drops the block reason")
	var wood_before_upgrade: int = int((world.call("get_player_resources", PLAYER) as Dictionary).get("wood", -1))
	var stone_before_upgrade: int = int((world.call("get_player_resources", PLAYER) as Dictionary).get("stone", -1))
	await _click_control(upgrade_button)
	await wait_physics_frames(3)
	var expected_start_feedback: String = "Upgrading %s to %s." % [tower_display_name, preview_target_name]
	assert_eq(hud.get_feedback_text(), expected_start_feedback, "upgrade feedback shown")
	assert_false(hud.is_feedback_error())
	var resources_upgrading: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	assert_eq(int(resources_upgrading.get("wood", -1)), wood_before_upgrade - upgrade_wood, "upgrade spent its authored wood cost")
	assert_eq(int(resources_upgrading.get("stone", -1)), stone_before_upgrade - upgrade_stone, "upgrade spent its authored stone cost")
	assert_true(hud.get_upgrade_button_text().contains("Upgrading"), "HUD shows upgrading state")
	assert_true(hud.get_upgrade_button_text().contains(preview_target_name), "upgrading text names the target")
	assert_true(hud.get_upgrade_button_text().contains("0%"), "upgrading text starts at 0%")
	assert_true(hud.get_combat_log_entry_texts().has(expected_start_feedback), "upgrade start logged")
	await wait_physics_frames(2)
	upgrade_button = hud.get_upgrade_button()
	assert_true(upgrade_button.disabled, "upgrading tile is not clickable")
	assert_almost_eq(upgrade_button.modulate.r, 1.0, 0.02, "active upgrade tile stays bright")
	var bar: ProgressBar = _tile_mini_bar(menu, "upgrade")
	assert_true(bar != null and bar.visible, "active upgrade tile shows progress bar")
	assert_true(menu.get_status_progress_bar().visible, "status strip shows upgrade progress")
	var upgrade_time: float = float(world.call("get_upgrade_time", int(tower.get("entity_id")), upgrade_target_id))
	assert_greater(upgrade_time, 0.0, "upgrade has an authored duration")
	world.call("advance", upgrade_time * 0.5)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	var expected_upgrade_progress: float = clampf(float(tower.call("get_upgrade_progress")), 0.0, 1.0)
	assert_greater(expected_upgrade_progress, 0.35, "upgrade reached mid-progress")
	var expected_percent: String = "%d%%" % int(round(expected_upgrade_progress * 100.0))
	assert_true(
		hud.get_upgrade_button_text().contains(expected_percent),
		"upgrading progress tracks world ticks (%s expected %s)" % [hud.get_upgrade_button_text(), expected_percent]
	)
	var elapsed: float = _advance_until(
		world,
		func() -> bool:
			var def: Variant = tower.get("definition")
			return def != null and StringName(str(def.get("building_id"))) == upgrade_target_id,
		upgrade_time + 2.0
	)
	assert_true(elapsed > 0.0, "upgrade completes through world.advance")
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	var expected_completion_feedback: String = "%s completed." % preview_target_name
	assert_true(hud.get_feedback_text().contains(expected_completion_feedback), "upgrade completion feedback shown (%s)" % hud.get_feedback_text())
	var next_tier_id: StringName = StringName(str(preview_target_def.get("upgrades_to")))
	var next_tier_def: Variant = world.call("get_building_definition", next_tier_id) if next_tier_id != &"" else null
	var next_tier_name: String = str(next_tier_def.get("display_name")) if next_tier_def != null else ""
	assert_false(next_tier_name.is_empty(), "completed tower has a next upgrade tier")
	assert_true(
		menu.get_tile_tooltip("upgrade").contains(next_tier_name) or hud.get_upgrade_button_text().contains(next_tier_name),
		"next upgrade tier appears after completion (%s)" % menu.get_tile_tooltip("upgrade")
	)
	assert_true(hud.get_combat_log_entry_texts().has(expected_completion_feedback), "upgrade completion logged")
