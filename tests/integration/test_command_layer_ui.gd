extends "res://tests/framework/test_case.gd"
## Integration tests for the RTS command layer on the real SkirmishMatch:
## Orders tab + formation tiles, queue strip wiring, R/P cursor mode hotkeys,
## Shift right-click queueing, under-attack toast + minimap ping.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	match_scene.get_hud().onboarding_hints_enabled = false
	match_scene.get_hud().dismiss_onboarding_hints()
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _settle() -> void:
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _push_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = true
	get_scene_tree().root.push_input(event)


func _own_soldiers(world: Variant) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.call("get_units", PLAYER):
		if unit.is_alive() and not unit.is_worker():
			result.append(unit)
	if result.size() < 2:
		var anchor: SkirmishUnitEntity = result[0]
		var spot: Vector3 = anchor.global_position + Vector3(1.2, 0.0, 0.4)
		var extra: SkirmishUnitEntity = world.call("_spawn_unit", PLAYER, &"unit.militia", spot)
		if extra != null:
			result.append(extra)
	return result


func _select_units(match_scene: SkirmishMatch, units: Array) -> SkirmishCommandMenu:
	match_scene.get_selection().select_many(units, false)
	match_scene.refresh_hud()
	await _settle()
	return match_scene.get_hud().get_command_menu()


func test_orders_tab_formation_tiles_and_queue_strip_wiring() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var strip: OrderQueueStrip = hud.get_order_queue_strip()
	assert_not_null(strip, "HUD creates the queue strip")
	assert_false(strip.visible, "strip hidden with no selection/queue")
	var soldiers: Array[SkirmishUnitEntity] = _own_soldiers(world)
	assert_true(soldiers.size() >= 2, "at least two own combat units")
	menu = await _select_units(match_scene, soldiers)
	assert_eq(menu.get_context(), &"multi", "multi own-unit selection opens the multi context")
	assert_eq(menu.get_tab_ids(), [&"units", &"orders"] as Array[StringName], "multi selection exposes Units + Orders tabs")
	assert_eq(menu.get_active_tab(), &"units", "Units tab default keeps selection chips")
	menu.tab_selected.emit(&"orders")
	await _settle()
	assert_eq(menu.get_active_tab(), &"orders")
	var tile_ids: Array[String] = menu.get_all_tile_ids()
	for expected: String in [
		"order:attack_move", "order:patrol", "order:stop",
		"formation:line", "formation:column", "formation:wedge", "formation:loose",
	]:
		assert_true(tile_ids.has(expected), "Orders tab exposes %s" % expected)
	# Formation tile press → world preference + HUD highlight.
	menu.tile_pressed.emit(&"formation", "formation:wedge")
	await _settle()
	var soldier_ids: Array[int] = []
	for unit: SkirmishUnitEntity in soldiers:
		soldier_ids.append(unit.entity_id)
	assert_eq(world.call("get_formation_for_units", soldier_ids), &"wedge", "formation tile sets world preference")
	assert_eq(hud.get_current_formation(), &"wedge", "HUD highlights active formation")
	assert_eq(String(menu.get_tile_data("formation:wedge").get("state", "")), "selected", "wedge tile marked selected")
	assert_true(hud.get_feedback_text().contains("Formation: Wedge"), "formation feedback toast")
	# Queue orders behind an active move, then verify the strip contents.
	var anchor: Vector3 = soldiers[0].global_position
	var dest_a: Vector3 = NetworkMatchIntents.clamp_to_bounds(world.call("get_bounds") as Rect2, anchor + Vector3(3.0, 0.0, 2.0))
	var dest_b: Vector3 = NetworkMatchIntents.clamp_to_bounds(world.call("get_bounds") as Rect2, anchor + Vector3(-3.0, 0.0, 2.0))
	var dest_c: Vector3 = NetworkMatchIntents.clamp_to_bounds(world.call("get_bounds") as Rect2, anchor + Vector3(2.0, 0.0, -3.0))
	assert_true(world.call("request_move", PLAYER, soldier_ids, dest_a), "active move accepted")
	assert_true(world.call("request_move", PLAYER, soldier_ids, dest_b, &"", true), "shift move queued")
	assert_true(world.call("request_attack_move", PLAYER, soldier_ids, dest_c, &"wedge", true), "shift attack-move queued")
	match_scene.refresh_hud()
	await _settle()
	assert_true(strip.is_showing(), "queue strip visible with pending orders")
	assert_true(strip.visible, "strip visible node")
	assert_eq(strip.get_chip_texts(), ["1 Move", "2 Attack-move · Wedge"] as Array[String], "numbered chips name order type/formation")
	assert_true(strip.get_title_text().begins_with("Queue · "), "strip title names the unit")
	# Cancel last button → removes newest pending order only.
	strip.get_cancel_button().pressed.emit()
	match_scene.refresh_hud()
	await _settle()
	assert_eq((world.call("get_order_queue", soldier_ids[0]) as Array).size(), 1, "cancel last removes newest queued order")
	assert_eq(strip.get_chip_texts(), ["1 Move"] as Array[String])
	# Chip click cancels that index.
	strip.get_chip_button(0).pressed.emit()
	match_scene.refresh_hud()
	await _settle()
	assert_true((world.call("get_order_queue", soldier_ids[0]) as Array).is_empty(), "chip click cancels queued order")
	assert_false(strip.visible, "strip hides when queue drains")
	# Clear button clears all pending orders.
	assert_true(world.call("request_move", PLAYER, soldier_ids, dest_b, &"", true))
	assert_true(world.call("request_move", PLAYER, soldier_ids, dest_c, &"", true))
	match_scene.refresh_hud()
	await _settle()
	assert_true(strip.is_showing())
	strip.get_clear_button().pressed.emit()
	match_scene.refresh_hud()
	await _settle()
	assert_true((world.call("get_order_queue", soldier_ids[0]) as Array).is_empty(), "clear empties queue")
	assert_false(strip.visible, "strip hidden after clear")
	# Hidden strip with empty selection stays hidden.
	match_scene.get_selection().clear()
	match_scene.refresh_hud()
	await _settle()
	assert_false(strip.visible, "no selection keeps strip hidden")


func test_attack_move_and_patrol_hotkeys_shift_queue_and_cancel() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var soldiers: Array[SkirmishUnitEntity] = _own_soldiers(world)
	await _select_units(match_scene, soldiers)
	assert_false(controller.is_command_mode(), "no command mode by default")
	# R enters attack-move cursor mode with hint feedback.
	_push_key(KEY_R)
	await _settle()
	assert_true(controller.is_command_mode(), "R enters command mode")
	assert_eq(controller.get_command_mode(), &"attack_move")
	assert_true(hud.get_feedback_text().contains("Attack-move"), "HUD hint names attack-move")
	assert_true(controller.get_command_mode_hint().contains("Shift queues"), "hint documents Shift queue")
	# Escape cancels the mode cleanly.
	_push_key(KEY_ESCAPE)
	await _settle()
	assert_false(controller.is_command_mode(), "Esc cancels command mode")
	# P enters patrol mode, left click ground issues patrol.
	_push_key(KEY_P)
	await _settle()
	assert_eq(controller.get_command_mode(), &"patrol", "P enters patrol mode")
	assert_true(hud.get_feedback_text().contains("Patrol"), "HUD hint names patrol")
	var unit_pos: Vector3 = soldiers[0].global_position
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var target: Vector3 = NetworkMatchIntents.clamp_to_bounds(bounds, unit_pos + Vector3(2.5, 0.0, 2.5))
	var screen: Vector2 = controller.get_entity_screen_point(soldiers[0])
	controller.handle_command_mode_click(screen, false)
	await _settle()
	assert_false(controller.is_command_mode(), "left click consumes one-shot mode")
	var active: Dictionary = world.call("get_active_command_order", soldiers[0].entity_id) as Dictionary
	assert_eq(active.get("type"), &"patrol", "left-click ground issues patrol")
	# R + Shift left click queues attack-move instead of replacing the patrol.
	_push_key(KEY_R)
	await _settle()
	assert_eq(controller.get_command_mode(), &"attack_move")
	controller.handle_command_mode_click(screen, true)
	await _settle()
	var queued: Array = world.call("get_order_queue", soldiers[0].entity_id) as Array
	assert_eq(queued.size(), 1, "Shift attack-move queued behind active patrol")
	assert_eq((queued[0] as Dictionary).get("type"), &"attack_move")
	assert_eq((world.call("get_active_command_order", soldiers[0].entity_id) as Dictionary).get("type"), &"patrol", "active patrol preserved")
	# Shift right-click queues a move through the contextual handler.
	controller.handle_command(screen, true)
	await _settle()
	assert_eq((world.call("get_order_queue", soldiers[0].entity_id) as Array).size(), 2, "Shift right-click appends queued move")
	# Stop clears active order + whole queue.
	_push_key(KEY_X)
	await _settle()
	assert_true((world.call("get_active_command_order", soldiers[0].entity_id) as Dictionary).is_empty(), "stop clears active command")
	assert_true((world.call("get_order_queue", soldiers[0].entity_id) as Array).is_empty(), "stop clears queue")
	# Mode hotkey without own selection gives feedback, not a mode.
	match_scene.get_selection().clear()
	match_scene.refresh_hud()
	await _settle()
	_push_key(KEY_P)
	await _settle()
	assert_false(controller.is_command_mode(), "no command mode without own units")
	assert_true(hud.get_feedback_text().contains("Select your own units"), "select-units feedback")


func test_under_attack_toast_minimap_ping_and_rate_limit() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var minimap: SkirmishMinimap = hud.get_minimap()
	var soldiers: Array[SkirmishUnitEntity] = _own_soldiers(world)
	var own: SkirmishUnitEntity = soldiers[0]
	var enemy_spot: Vector3 = own.global_position + Vector3(1.5, 0.0, 0.0)
	var enemy: SkirmishUnitEntity = world.call("_spawn_unit", ENEMY, &"unit.militia", enemy_spot)
	assert_not_null(enemy, "enemy attacker spawned")
	minimap.clear_pings()
	assert_false(hud.is_under_attack_alert_visible(), "alert toast hidden initially")
	assert_eq(minimap.get_ping_count(), 0, "no minimap ping initially")
	# Friendly damage never raises an alert.
	world.call("_apply_damage_to_entity", own, 5.0, soldiers[1])
	await _settle()
	assert_false(hud.is_under_attack_alert_visible(), "friendly fire does not alert")
	assert_eq(minimap.get_ping_count(), 0)
	# Hostile hit raises toast + ping once; immediate repeat is rate-limited.
	world.call("_apply_damage_to_entity", own, 5.0, enemy)
	await _settle()
	assert_true(hud.is_under_attack_alert_visible(), "under-attack toast visible")
	assert_true(hud.get_under_attack_alert_text().contains("Under attack"), "toast names under attack")
	assert_true(hud.get_under_attack_alert_text().contains(own.get_display_name()), "unit toast names the unit")
	assert_eq(hud.get_under_attack_alert_severity(), &"unit")
	assert_true(hud.get_under_attack_alert_remaining() > 2.0, "toast lifetime runs ~3s")
	assert_eq(minimap.get_ping_count(), 1, "minimap ping added")
	var ping: Dictionary = minimap.get_pings()[0]
	assert_eq(ping.get("severity"), &"unit")
	assert_true((ping.get("world_position") as Vector3).distance_to(own.global_position) < 1.0, "ping marks hit position")
	world.call("_apply_damage_to_entity", own, 5.0, enemy)
	await _settle()
	assert_eq(minimap.get_ping_count(), 1, "repeat hit in same area does not spam pings")
	# Toast fades out; ping ring expires.
	hud.advance_under_attack_alert(3.2)
	assert_false(hud.is_under_attack_alert_visible(), "toast hides after ~3s")
	minimap.advance_pings(2.6)
	assert_eq(minimap.get_ping_count(), 0, "ping ring fades out")
	# Pings merge in the same minimap area instead of stacking.
	var near: Vector3 = own.global_position + Vector3(0.5, 0.0, 0.5)
	assert_true(minimap.add_ping(own.global_position, SkirmishMinimap.COLOR_PING_UNIT, 2.5, &"unit"), "first ping created")
	assert_false(minimap.add_ping(near, SkirmishMinimap.COLOR_PING_BUILDING, 2.5, &"building"), "nearby ping merged")
	assert_eq(minimap.get_ping_count(), 1, "merged ping keeps a single marker")
	assert_eq(minimap.get_pings()[0].get("severity"), &"building", "merged ping keeps higher severity")
	var far_point: Vector3 = NetworkMatchIntents.clamp_to_bounds(
		world.call("get_bounds") as Rect2, own.global_position + Vector3(30.0, 0.0, 30.0)
	)
	if minimap.get_map_rect().has_point(minimap.world_to_minimap(far_point)):
		assert_true(minimap.add_ping(far_point, SkirmishMinimap.COLOR_PING_BUILDING, 2.5, &"building"), "separate area stacks a second ping")
		assert_eq(minimap.get_ping_count(), 2)
