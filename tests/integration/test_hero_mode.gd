extends "res://tests/framework/test_case.gd"
## Headless integration tests for hero mode in the real Skirmish match scene:
## nation hero spawn, T toggle + camera switch + RTS input lockdown, WASD
## movement relative to the hero camera, mouse look, LMB strike, hero death
## auto-exit with respawn countdown, pause-menu interaction and overlay text.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	Input.action_release("camera_pan_up")
	Input.action_release("camera_pan_down")
	Input.action_release("camera_pan_left")
	Input.action_release("camera_pan_right")
	Input.action_release("hero_sprint")
	EventBus.reset()


func _spawn_match(player_nation: StringName = &"nation.aurelith", enemy_nation: StringName = &"nation.ironvale") -> SkirmishMatch:
	MatchSetupState.reset()
	if player_nation != &"" and enemy_nation != &"":
		MatchSetupState.configure(player_nation, enemy_nation)
		MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Node3D = match_scene.get_world()
	if world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _advance(world: Node, seconds: float, step: float = 0.05) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not bool(world.call("is_match_over")):
		var slice: float = minf(step, remaining)
		world.call("advance", slice)
		remaining -= slice


func _find_empty_spot(world: Node, hero: SkirmishUnitEntity) -> Vector3:
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var obstacles: Array[Vector3] = []
	for node: Variant in world.call("get_resource_nodes"):
		var node_entity: Node3D = node as Node3D
		if node_entity != null:
			obstacles.append(node_entity.global_position)
	for building: Variant in world.call("get_buildings", PLAYER):
		obstacles.append((building as Node3D).global_position)
	for building: Variant in world.call("get_buildings", ENEMY):
		obstacles.append((building as Node3D).global_position)
	for unit: Variant in world.call("get_units", PLAYER):
		if not is_same(unit, hero):
			obstacles.append((unit as Node3D).global_position)
	for unit: Variant in world.call("get_units", ENEMY):
		obstacles.append((unit as Node3D).global_position)
	var best := hero.global_position
	var best_clearance: float = -1.0
	var x: float = bounds.position.x + 2.5
	while x <= bounds.end.x - 2.5:
		var z: float = bounds.position.y + 2.5
		while z <= bounds.end.y - 2.5:
			var nearest: float = INF
			for obstacle: Vector3 in obstacles:
				nearest = minf(nearest, Vector2(x - obstacle.x, z - obstacle.z).length())
			if nearest > best_clearance:
				best_clearance = nearest
				best = Vector3(x, hero.global_position.y, z)
			z += 2.5
		x += 2.5
	return best


func _action_event(action: StringName, pressed: bool = true) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func test_match_spawns_nation_heroes_and_shows_rts_hint() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	assert_true(bool(world.call("is_heroes_enabled")), "skirmish match requests nation heroes")
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero, "player hero spawned at start")
	if hero == null:
		return
	assert_eq(hero.get_display_name(), "Aurelith Dawnmarshal")
	var enemy_hero: SkirmishUnitEntity = world.call("get_hero_unit", ENEMY) as SkirmishUnitEntity
	assert_not_null(enemy_hero, "enemy nation hero also spawned")
	if enemy_hero != null:
		assert_eq(enemy_hero.get_display_name(), "Ironvale Warden")
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	assert_not_null(controller)
	assert_not_null(overlay)
	if controller == null or overlay == null:
		return
	await get_scene_tree().process_frame
	assert_false(controller.is_hero_mode_active(), "hero mode starts off; RTS view is active")
	assert_true(match_scene.get_camera_rig().get_camera().current, "RTS camera is current by default")
	assert_true(overlay.is_hero_hint_visible(), "RTS hint chip is visible")
	assert_eq(overlay.get_hint_text(), "T — Hero Mode · Aurelith Dawnmarshal")
	assert_false(overlay.is_hero_hud_visible(), "third-person HUD hidden in RTS mode")


func test_toggle_switches_camera_and_locks_rts_commands() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var input_controller: SkirmishInputController = match_scene.get_input_controller()
	assert_not_null(controller)
	if controller == null or overlay == null:
		return
	assert_true(controller.toggle_hero_mode(), "T enters hero mode")
	assert_true(controller.is_hero_mode_active())
	assert_true(controller.get_camera().current, "hero camera becomes current")
	assert_false(rig.get_camera().current, "RTS camera deactivated")
	assert_false(rig.is_processing(), "RTS rig paused while hero mode is active")
	assert_false(input_controller.are_commands_enabled(), "RTS click/order input locked in hero mode")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(overlay.is_hero_hud_visible(), "hero HUD visible in third person")
	assert_false(overlay.is_hero_hint_visible(), "RTS hint hidden in hero mode")
	assert_eq(overlay.get_hero_name_text(), "Aurelith Dawnmarshal")
	assert_eq(overlay.get_health_text(), "240 / 240")
	assert_true(overlay.get_controls_text().contains("WASD"), "controls line lists movement")
	assert_true(overlay.get_controls_text().contains("LMB Attack"))
	assert_true(overlay.get_controls_text().contains("T Back to RTS"))

	assert_false(controller.toggle_hero_mode(), "T again returns to RTS")
	assert_false(controller.is_hero_mode_active())
	assert_true(rig.get_camera().current, "RTS camera restored")
	assert_true(controller.get_camera() == null or not controller.get_camera().current)
	assert_true(rig.is_processing(), "RTS rig processing restored")
	assert_true(input_controller.are_commands_enabled(), "RTS commands re-enabled")
	await get_scene_tree().process_frame
	assert_true(overlay.is_hero_hint_visible())
	assert_false(overlay.is_hero_hud_visible())

	# Toggle event through _unhandled_input, Esc cancels hero mode without pausing.
	controller._unhandled_input(_action_event(&"toggle_hero_mode", true))
	assert_true(controller.is_hero_mode_active(), "toggle action event enters hero mode")
	match_scene._unhandled_input(_action_event(&"cancel_action", true))
	assert_false(controller.is_hero_mode_active(), "Esc exits hero mode")
	assert_false(match_scene.is_pause_menu_open(), "Esc in hero mode does not open the pause menu")
	assert_true(rig.get_camera().current)


func test_wasd_moves_hero_relative_to_camera_and_look_turns_camera() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	assert_not_null(controller)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero)
	if controller == null or hero == null:
		return
	assert_true(controller.enter_hero_mode())
	var start: Vector3 = hero.global_position
	Input.action_press("camera_pan_up")
	await wait_physics_frames(10)
	Input.action_release("camera_pan_up")
	await wait_physics_frames(2)
	var moved: Vector3 = hero.global_position - start
	moved.y = 0.0
	assert_greater(moved.length(), 0.25, "holding W moves the hero")
	var forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(controller.get_yaw_radians())
	assert_greater(moved.normalized().dot(forward), 0.95, "W moves along the hero camera's forward direction")
	assert_false(hero.is_moving(), "releasing W stops the walk")

	# Mouse look turns the camera; W then follows the new forward direction.
	var yaw_before: float = controller.get_yaw_radians()
	controller.apply_look_delta(Vector2(-300.0, -40.0))
	assert_true(absf(wrapf(controller.get_yaw_radians() - yaw_before, -PI, PI)) > 0.3, "mouse X turns camera yaw")
	await get_scene_tree().process_frame
	var turned_forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(controller.get_yaw_radians())
	var second_start: Vector3 = hero.global_position
	Input.action_press("camera_pan_up")
	Input.action_press("hero_sprint")
	await wait_physics_frames(10)
	Input.action_release("hero_sprint")
	Input.action_release("camera_pan_up")
	await wait_physics_frames(2)
	var turned_move: Vector3 = hero.global_position - second_start
	turned_move.y = 0.0
	assert_greater(turned_move.length(), 0.3, "W moves after turning the camera")
	assert_greater(turned_move.normalized().dot(turned_forward), 0.9, "movement follows the turned camera")
	# Sprint covers more distance than a normal walk over the same frame count.
	assert_greater(turned_move.length(), moved.length() * 1.2, "sprint step is longer than walk")
	assert_true(controller.toggle_hero_mode() == false, "back to RTS")


func test_perform_attack_strikes_target_in_aim_cone_and_toasts_on_miss() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	assert_not_null(controller)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero)
	if controller == null or hero == null or overlay == null:
		return
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	assert_true(controller.enter_hero_mode())
	await get_scene_tree().process_frame
	assert_eq(controller.perform_attack(), 0, "no target in reach returns 0")
	await get_scene_tree().process_frame
	assert_true(overlay.is_toast_visible(), "miss shows a transient toast")
	assert_eq(overlay.get_toast_text(), "No enemy in reach.")
	var forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(controller.get_yaw_radians())
	var enemy: SkirmishUnitEntity = world.call("_spawn_unit", ENEMY, &"unit.worker", hero.global_position + forward * 1.6) as SkirmishUnitEntity
	assert_not_null(enemy)
	if enemy == null:
		return
	var enemy_id: int = enemy.entity_id
	var health_before: float = enemy.get_health()
	assert_eq(controller.perform_attack(), enemy_id, "LMB strike picks the enemy ahead")
	_advance(world, 1.4)
	assert_true(world.call("get_unit_by_id", enemy_id) == null or enemy.get_health() < health_before, "hero strike damages through the world attack tick")
	controller.exit_hero_mode(&"toggle")


func test_hero_death_exits_hero_mode_and_overlay_counts_down_respawn() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	assert_not_null(controller)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero)
	if controller == null or hero == null or overlay == null:
		return
	assert_true(controller.enter_hero_mode())
	world.call("_apply_damage_to_entity", hero, 100000.0)
	await wait_physics_frames(3)
	assert_false(controller.is_hero_mode_active(), "hero death drops back to RTS view")
	assert_true(rig.get_camera().current, "RTS camera restored after hero death")
	await get_scene_tree().process_frame
	assert_false(overlay.is_hero_hud_visible())
	assert_true(overlay.is_hero_hint_visible(), "respawn countdown chip visible")
	assert_true(overlay.get_hint_text().contains("Aurelith Dawnmarshal has fallen"), "chip names the fallen hero")
	assert_true(overlay.get_hint_text().contains("returning in"), "chip counts down respawn")
	assert_false(controller.enter_hero_mode(), "cannot enter hero mode while hero is dead")

	_advance(world, SkirmishHeroRules.HERO_RESPAWN_SECONDS + 0.5, 0.2)
	await get_scene_tree().process_frame
	var returned: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(returned, "hero respawned through the world timer")
	assert_eq(overlay.get_hint_text(), "T — Hero Mode · Aurelith Dawnmarshal")
	assert_true(controller.enter_hero_mode(), "hero mode works again after respawn")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(overlay.is_hero_hud_visible())
	assert_eq(overlay.get_health_text(), "240 / 240")
	controller.exit_hero_mode(&"toggle")


func test_pause_menu_exits_hero_mode_and_restores_rts() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	assert_not_null(controller)
	if controller == null:
		return
	assert_true(controller.enter_hero_mode())
	match_scene.open_pause_menu()
	assert_true(match_scene.is_pause_menu_open())
	assert_false(controller.is_hero_mode_active(), "opening the pause menu leaves hero mode")
	assert_true(rig.get_camera().current)
	assert_false(controller.toggle_hero_mode(), "hero mode cannot start while paused")
	match_scene.close_pause_menu()
	assert_false(match_scene.is_pause_menu_open())
	assert_true(controller.toggle_hero_mode(), "controls re-enable after closing the pause menu")
	controller.exit_hero_mode(&"toggle")
