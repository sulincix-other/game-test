extends "res://tests/framework/test_case.gd"
## Headless integration tests for the GTA-style elevated rear hero camera:
## raised boom + downward default pitch, hero in the lower-third, horizon
## readable, velocity look-ahead, pitch/zoom limits, sprint FOV, ground /
## collision / map-edge safety, aim-crosshair signals and the hero culling
## profile switched through the real Skirmish match.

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


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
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


func _wait_real(seconds: float) -> void:
	var start: int = Time.get_ticks_usec()
	var guard: int = 0
	while float(Time.get_ticks_usec() - start) / 1000000.0 < seconds and guard < 20000:
		await get_scene_tree().process_frame
		guard += 1


func _action_event(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _forward(cam: Camera3D) -> Vector3:
	return -cam.global_transform.basis.z


func _screen_point(cam: Camera3D, world_point: Vector3) -> Vector2:
	return cam.unproject_position(world_point)


func _find_empty_spot(world: Node, hero: SkirmishUnitEntity) -> Vector3:
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var obstacles: Array[Vector3] = []
	for node: Variant in world.call("get_resource_nodes"):
		if node is Node3D:
			obstacles.append((node as Node3D).global_position)
	for building: Variant in world.call("get_buildings", PLAYER):
		obstacles.append((building as Node3D).global_position)
	for building: Variant in world.call("get_buildings", ENEMY):
		obstacles.append((building as Node3D).global_position)
	for unit: Variant in world.call("get_units", PLAYER):
		if not is_same(unit, hero):
			obstacles.append((unit as Node3D).global_position)
	for unit: Variant in world.call("get_units", ENEMY):
		obstacles.append((unit as Node3D).global_position)
	var best: Vector3 = hero.global_position
	var best_clearance: float = -1.0
	# Stay well inside the rim: the default boom is ~7.4 m and the camera is
	# clamped to the playable bounds, so an edge spot would shorten the test boom.
	var inset: float = minf(12.0, minf(bounds.size.x, bounds.size.y) * 0.25)
	var x: float = bounds.position.x + inset
	while x <= bounds.end.x - inset:
		var z: float = bounds.position.y + inset
		while z <= bounds.end.y - inset:
			var nearest: float = INF
			for obstacle: Vector3 in obstacles:
				nearest = minf(nearest, Vector2(x - obstacle.x, z - obstacle.z).length())
			if nearest > best_clearance:
				best_clearance = nearest
				best = Vector3(x, hero.global_position.y, z)
			z += 2.5
		x += 2.5
	return best


func test_default_framing_is_elevated_gta_style_rear_view() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(controller)
	assert_not_null(hero)
	if controller == null or hero == null:
		return
	# Open ground so the framing assertions describe the unobstructed default
	# boom (trees right behind the spawn point legitimately pull the camera in).
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	assert_true(controller.enter_hero_mode())
	await _wait_real(HeroThirdPersonController.ENTER_BLEND_SECONDS + 0.15)
	await get_scene_tree().process_frame
	var cam: Camera3D = controller.get_camera()
	var hero_pos: Vector3 = hero.global_position
	# Default look pitch sits in the requested downward band (-22..-32 deg).
	var pitch_deg: float = rad_to_deg(controller.get_pitch_radians())
	assert_less_equal(pitch_deg, -22.0, "default pitch looks down at least 22 deg")
	assert_greater(pitch_deg, -32.0, "default pitch is not a top-down angle")
	# Boom is raised above the hero and pulled back.
	assert_greater(cam.global_position.y, hero_pos.y + 3.2, "camera boom is raised above the hero")
	var cam_offset: Vector3 = cam.global_position - hero_pos
	var planar_back: float = Vector2(cam_offset.x, cam_offset.z).length()
	assert_greater(planar_back, 5.5, "camera sits well behind the hero")
	var forward: Vector3 = _forward(cam)
	var view_pitch_deg: float = rad_to_deg(asin(clampf(forward.y, -1.0, 1.0)))
	assert_less_equal(view_pitch_deg, -12.0, "camera looks down onto the battlefield ahead")
	assert_greater(view_pitch_deg, -35.0, "view axis is not top-down")
	# Hero is in the lower-center / lower-third of the frame, slightly off-centre.
	var viewport_size: Vector2 = cam.get_viewport().get_visible_rect().size
	var chest: Vector3 = hero_pos + Vector3(0.0, 1.2, 0.0)
	assert_false(cam.is_position_behind(chest), "hero is in front of the camera")
	var chest_screen: Vector2 = _screen_point(cam, chest)
	var feet_screen: Vector2 = _screen_point(cam, hero_pos)
	assert_greater(chest_screen.y, viewport_size.y * 0.5, "hero sits in the lower half")
	assert_less_equal(chest_screen.y, viewport_size.y * 0.86, "hero chest stays comfortably in frame")
	assert_greater(feet_screen.y, viewport_size.y * 0.62, "hero feet anchor the lower third")
	assert_less_equal(feet_screen.y, viewport_size.y * 0.95, "hero feet are not cut off")
	var x_fraction: float = chest_screen.x / maxf(viewport_size.x, 1.0)
	assert_greater(x_fraction, 0.3, "hero stays near the horizontal centre")
	assert_less_equal(x_fraction, 0.6, "slight shoulder offset, not pushed to the edge")
	# Horizon stays visible in the upper part of the frame.
	var horizon_point: Vector3 = Vector3(cam.global_position.x, cam.global_position.y, cam.global_position.z) + Vector3(forward.x, 0.0, forward.z).normalized() * 250.0
	var horizon_screen: Vector2 = _screen_point(cam, horizon_point)
	assert_greater(horizon_screen.y, 0.0, "horizon is below the top edge")
	assert_less_equal(horizon_screen.y, viewport_size.y * 0.45, "horizon is readable in the upper frame")
	assert_greater(cam.fov, 64.0, "FOV is in the 65-75 band")
	assert_less_equal(cam.fov, 76.0)
	controller.exit_hero_mode(&"toggle")


func test_look_ahead_leads_pivot_and_follows_smoothly() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	if controller == null or hero == null:
		return
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	assert_true(controller.enter_hero_mode())
	await _wait_real(HeroThirdPersonController.ENTER_BLEND_SECONDS + 0.15)
	await get_scene_tree().process_frame
	var cam: Camera3D = controller.get_camera()
	var viewport_size: Vector2 = cam.get_viewport().get_visible_rect().size
	var idle_screen_y: float = _screen_point(cam, hero.global_position + Vector3(0.0, 1.2, 0.0)).y
	Input.action_press("camera_pan_up")
	await wait_physics_frames(14)
	await get_scene_tree().process_frame
	var moving_screen_y: float = _screen_point(cam, hero.global_position + Vector3(0.0, 1.2, 0.0)).y
	assert_greater(moving_screen_y, idle_screen_y + 2.0, "look-ahead pushes the hero lower in the frame while moving")
	# Camera follows smoothly: no single rendered frame teleports the hero on screen.
	var previous_y: float = moving_screen_y
	var max_step: float = 0.0
	for _i: int in range(10):
		await wait_physics_frames(1)
		await get_scene_tree().process_frame
		var y_now: float = _screen_point(cam, hero.global_position + Vector3(0.0, 1.2, 0.0)).y
		max_step = maxf(max_step, absf(y_now - previous_y))
		previous_y = y_now
	assert_less_equal(max_step, viewport_size.y * 0.08, "camera follow stays smooth between ticks")
	Input.action_release("camera_pan_up")
	await wait_physics_frames(2)
	await _wait_real(0.7)
	await get_scene_tree().process_frame
	var settled_y: float = _screen_point(cam, hero.global_position + Vector3(0.0, 1.2, 0.0)).y
	assert_almost_eq(settled_y, idle_screen_y, viewport_size.y * 0.05, "look-ahead settles back after stopping")
	controller.exit_hero_mode(&"toggle")


func test_pitch_limits_allow_sky_and_zoom_keeps_elevated_angle() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	if controller == null or hero == null:
		return
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	assert_true(controller.enter_hero_mode())
	await _wait_real(HeroThirdPersonController.ENTER_BLEND_SECONDS + 0.15)
	await get_scene_tree().process_frame
	var cam: Camera3D = controller.get_camera()
	var map: Node3D = match_scene.get_map()
	# Look up to the sky: camera stays above ground and the view points upward.
	controller.apply_look_delta(Vector2(0.0, -100000.0))
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_almost_eq(controller.get_pitch_radians(), HeroThirdPersonController.MAX_PITCH, 0.0001, "pitch clamps looking up")
	assert_greater(_forward(cam).y, 0.15, "camera can look up toward the sky")
	var ground_y: float = float(map.call("get_ground_height", Vector3(cam.global_position.x, 0.0, cam.global_position.z)))
	assert_greater(cam.global_position.y, ground_y + HeroThirdPersonController.GROUND_CLEARANCE - 0.05, "camera never sinks below ground when looking up")
	# Look down to the limit.
	controller.apply_look_delta(Vector2(0.0, 100000.0))
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_almost_eq(controller.get_pitch_radians(), HeroThirdPersonController.MIN_PITCH, 0.0001, "pitch clamps looking down")
	assert_less_equal(_forward(cam).y, -0.55, "camera can pitch steeply down")
	assert_greater(cam.global_position.y, hero.global_position.y + 2.5, "steep down view stays elevated above the hero")
	# Reset pitch through the public look-delta API.
	var reset_delta: float = HeroThirdPersonController.STARTING_PITCH - controller.get_pitch_radians()
	controller.apply_look_delta(Vector2(0.0, -reset_delta / (HeroThirdPersonController.MOUSE_SENSITIVITY * HeroThirdPersonController.LOOK_SENSITIVITY_Y_SCALE)))
	await get_scene_tree().process_frame
	assert_almost_eq(controller.get_pitch_radians(), HeroThirdPersonController.STARTING_PITCH, 0.001, "look delta restores default pitch")
	# Wheel zoom keeps the elevated rear angle at both limits.
	var pitch_before_zoom: float = controller.get_pitch_radians()
	for _i: int in range(30):
		controller._unhandled_input(_action_event(&"camera_zoom_in"))
	await _wait_real(0.5)
	await get_scene_tree().process_frame
	assert_almost_eq(controller.get_zoom_distance(), HeroThirdPersonController.CAMERA_MIN_DISTANCE, 0.001, "zoom in clamps to the minimum boom")
	assert_almost_eq(controller.get_pitch_radians(), pitch_before_zoom, 0.0001, "zoom does not change pitch")
	assert_greater(cam.global_position.y, hero.global_position.y + 2.2, "zoomed-in camera stays elevated above the hero")
	for _i: int in range(40):
		controller._unhandled_input(_action_event(&"camera_zoom_out"))
	await _wait_real(0.6)
	await get_scene_tree().process_frame
	assert_almost_eq(controller.get_zoom_distance(), HeroThirdPersonController.CAMERA_MAX_DISTANCE, 0.001, "zoom out clamps to the maximum boom")
	assert_almost_eq(controller.get_pitch_radians(), pitch_before_zoom, 0.0001, "zoom out keeps the same downward pitch")
	assert_greater(cam.global_position.y, hero.global_position.y + 2.0, "zoomed-out camera stays elevated above the hero")
	# Rotate until the long boom is unobstructed (trees legitimately pull it in).
	var clear_boom: bool = false
	for _step: int in range(8):
		var planar: float = Vector2(cam.global_position.x - hero.global_position.x, cam.global_position.z - hero.global_position.z).length()
		if planar >= HeroThirdPersonController.CAMERA_MAX_DISTANCE * 0.82:
			clear_boom = true
			break
		controller.apply_look_delta(Vector2(-(PI * 0.5) / HeroThirdPersonController.MOUSE_SENSITIVITY, 0.0))
		await _wait_real(0.35)
		await get_scene_tree().process_frame
	var viewport_size: Vector2 = cam.get_viewport().get_visible_rect().size
	var feet_y: float = _screen_point(cam, hero.global_position).y
	assert_greater(feet_y, viewport_size.y * 0.55, "hero stays in the lower part of the frame at max zoom")
	assert_less_equal(feet_y, viewport_size.y * 0.98, "hero stays on screen at max zoom")
	if clear_boom:
		assert_greater(cam.global_position.y, hero.global_position.y + 4.0, "unobstructed max-zoom camera sits higher above the hero")
	controller.exit_hero_mode(&"toggle")


func test_collision_pulls_boom_in_and_map_edge_stays_in_bounds() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var map: Node3D = match_scene.get_map()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	if controller == null or hero == null:
		return
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	assert_true(controller.enter_hero_mode())
	await _wait_real(HeroThirdPersonController.ENTER_BLEND_SECONDS + 0.15)
	await get_scene_tree().process_frame
	var cam: Camera3D = controller.get_camera()
	var hero_pos: Vector3 = hero.global_position
	var default_planar: float = Vector2(cam.global_position.x - hero_pos.x, cam.global_position.z - hero_pos.z).length()
	# A solid blocker placed right behind the hero shortens the boom.
	var forward: Vector3 = _forward(cam)
	var back: Vector3 = Vector3(-forward.x, 0.0, -forward.z).normalized()
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 6.0, 0.4)
	shape.shape = box
	body.add_child(shape)
	add_root_node(body)
	body.global_position = hero_pos + back * 2.6 + Vector3(0.0, 1.4, 0.0)
	await wait_physics_frames(4)
	await _wait_real(0.3)
	await get_scene_tree().process_frame
	var blocked_planar: float = Vector2(cam.global_position.x - hero_pos.x, cam.global_position.z - hero_pos.z).length()
	assert_less_equal(blocked_planar, default_planar - 1.5, "collision pulls the camera boom toward the hero")
	var to_body: Vector3 = cam.global_position - body.global_position
	assert_greater(Vector2(to_body.x, to_body.z).length(), 0.35, "camera stays out of the blocking collider")
	body.queue_free()
	# Map edge: rear boom pushed past the corner is clamped inside the playable rim.
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var edge_spot := Vector3(bounds.end.x - 0.4, hero.global_position.y, bounds.position.y + 0.4)
	hero.global_position = edge_spot
	world.call("snap_unit_to_ground", hero)
	var to_center := Vector3(bounds.get_center().x - hero.global_position.x, 0.0, bounds.get_center().y - hero.global_position.z)
	var target_yaw: float = atan2(-to_center.x, -to_center.z)
	var yaw_diff: float = wrapf(target_yaw - controller.get_yaw_radians(), -PI, PI)
	controller.apply_look_delta(Vector2(-yaw_diff / HeroThirdPersonController.MOUSE_SENSITIVITY, 0.0))
	await _wait_real(0.6)
	await wait_physics_frames(3)
	await get_scene_tree().process_frame
	var margin: float = HeroThirdPersonController.MAP_EDGE_MARGIN + 0.05
	assert_less_equal(cam.global_position.x, bounds.end.x + margin, "camera stays inside the east rim")
	assert_greater(cam.global_position.x, bounds.position.x - margin, "camera stays inside the west rim")
	assert_less_equal(cam.global_position.z, bounds.end.y + margin, "camera stays inside the south rim")
	assert_greater(cam.global_position.z, bounds.position.y - margin, "camera stays inside the north rim")
	var cam_ground: float = float(map.call("get_ground_height", Vector3(cam.global_position.x, 0.0, cam.global_position.z)))
	assert_greater(cam.global_position.y, cam_ground + HeroThirdPersonController.GROUND_CLEARANCE - 0.05, "map-edge camera stays above the terrain")
	controller.exit_hero_mode(&"toggle")


func _find_isolated_tree(world: Node, hero: SkirmishUnitEntity) -> Dictionary:
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var obstacles: Array[Vector3] = []
	for node: Variant in world.call("get_resource_nodes"):
		if node is Node3D:
			obstacles.append((node as Node3D).global_position)
	for building: Variant in world.call("get_buildings", PLAYER):
		obstacles.append((building as Node3D).global_position)
	for building: Variant in world.call("get_buildings", ENEMY):
		obstacles.append((building as Node3D).global_position)
	var best := {}
	var best_clearance: float = 0.0
	for node: Variant in world.call("get_resource_nodes"):
		if not (node is ResourceNodeEntity):
			continue
		var tree: ResourceNodeEntity = node as ResourceNodeEntity
		if tree.resource_kind != &"tree" or not tree.is_alive():
			continue
		var tree_pos: Vector3 = tree.global_position
		if not bounds.grow(-10.0).has_point(Vector2(tree_pos.x, tree_pos.z)):
			continue
		var visual: Node3D = tree.call("get_visual_root") as Node3D if tree.has_method("get_visual_root") else null
		if visual == null:
			continue
		for side_i: int in range(12):
			var angle: float = TAU * float(side_i) / 12.0
			var spot := Vector2(tree_pos.x + cos(angle) * 2.6, tree_pos.z + sin(angle) * 2.6)
			if not bounds.grow(-9.0).has_point(spot):
				continue
			var nearest_other: float = INF
			for obstacle: Vector3 in obstacles:
				if Vector2(obstacle.x - tree_pos.x, obstacle.z - tree_pos.z).length() < 0.05:
					continue
				nearest_other = minf(nearest_other, Vector2(spot.x - obstacle.x, spot.y - obstacle.z).length())
			if nearest_other > best_clearance:
				best_clearance = nearest_other
				best = {
					"tree": tree_pos,
					"visual": visual,
					"spot": Vector3(spot.x, hero.global_position.y, spot.y),
				}
	if best_clearance < 3.0:
		return {}
	return best


func test_foliage_behind_hero_is_cut_out_not_jammed_and_restored() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	if controller == null or hero == null:
		return
	var pick: Dictionary = _find_isolated_tree(world, hero)
	assert_false(pick.is_empty(), "an isolated resource tree exists for the cutout check")
	if pick.is_empty():
		return
	var tree_pos: Vector3 = pick["tree"] as Vector3
	var tree_visual: Node3D = pick["visual"] as Node3D
	hero.global_position = pick["spot"] as Vector3
	world.call("snap_unit_to_ground", hero)
	assert_true(controller.enter_hero_mode())
	await _wait_real(HeroThirdPersonController.ENTER_BLEND_SECONDS + 0.15)
	# Face directly away from the tree: it stands between lens and hero.
	var away: Vector3 = hero.global_position - tree_pos
	away.y = 0.0
	away = away.normalized()
	var yaw_away: float = atan2(-away.x, -away.z)
	var diff: float = wrapf(yaw_away - controller.get_yaw_radians(), -PI, PI)
	controller.apply_look_delta(Vector2(-diff / HeroThirdPersonController.MOUSE_SENSITIVITY, 0.0))
	await _wait_real(0.7)
	await wait_physics_frames(3)
	await get_scene_tree().process_frame
	var cam: Camera3D = controller.get_camera()
	var planar_boom: float = Vector2(
		cam.global_position.x - hero.global_position.x,
		cam.global_position.z - hero.global_position.z).length()
	assert_greater(planar_boom, HeroThirdPersonController.CAMERA_DISTANCE * 0.78, "tree behind the hero does not jam the boom")
	var tree_meshes: Array[Node] = tree_visual.find_children("*", "MeshInstance3D", true, false)
	assert_greater(tree_meshes.size(), 0, "tree visual has mesh parts")
	var sample_part: GeometryInstance3D = tree_meshes[0] as GeometryInstance3D
	assert_greater(controller.get_cutout_count(), 0, "a foliage group is cut out for the sightline")
	assert_false(sample_part.visible, "blocking foliage parts are cut out of the hero view")
	# Turn around: the tree is now in front, the sightline clears and it returns.
	var half_turn: float = -PI / HeroThirdPersonController.MOUSE_SENSITIVITY
	controller.apply_look_delta(Vector2(half_turn, 0.0))
	await _wait_real(0.8)
	await wait_physics_frames(3)
	await get_scene_tree().process_frame
	assert_eq(controller.get_cutout_count(), 0, "no foliage stays cut out once the sightline is clear")
	assert_true(sample_part.visible, "foliage reappears once it no longer blocks the hero")
	# Turn back so it is hidden again, then leave hero mode: must restore.
	controller.apply_look_delta(Vector2(-half_turn, 0.0))
	await _wait_real(0.7)
	await wait_physics_frames(3)
	assert_greater(controller.get_cutout_count(), 0, "foliage hides again behind the hero")
	assert_false(sample_part.visible, "blocking part hidden again")
	controller.exit_hero_mode(&"toggle")
	await get_scene_tree().process_frame
	assert_eq(controller.get_cutout_count(), 0, "leaving hero mode clears the cutout bookkeeping")
	assert_true(sample_part.visible, "exiting hero mode restores every cut-out foliage part")


func test_enter_blend_and_sprint_fov_kick() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	if controller == null or hero == null:
		return
	var cam: Camera3D = controller.get_camera()
	assert_true(controller.enter_hero_mode())
	assert_true(cam.fov < HeroThirdPersonController.CAMERA_FOV_DEGREES, "entering eases in from a tighter FOV")
	assert_false(controller.is_sprinting_moving())
	await _wait_real(HeroThirdPersonController.ENTER_BLEND_SECONDS + 0.2)
	await get_scene_tree().process_frame
	assert_almost_eq(cam.fov, HeroThirdPersonController.CAMERA_FOV_DEGREES, 0.5, "enter blend settles at the default FOV")
	Input.action_press("camera_pan_up")
	Input.action_press("hero_sprint")
	await wait_physics_frames(4)
	await _wait_real(0.35)
	await get_scene_tree().process_frame
	assert_true(controller.is_sprinting_moving(), "W + Shift reports sprinting movement")
	assert_greater(cam.fov, HeroThirdPersonController.CAMERA_FOV_DEGREES + 1.5, "sprint adds an FOV kick")
	Input.action_release("hero_sprint")
	Input.action_release("camera_pan_up")
	await wait_physics_frames(3)
	await _wait_real(0.6)
	await get_scene_tree().process_frame
	assert_false(controller.is_sprinting_moving())
	assert_almost_eq(cam.fov, HeroThirdPersonController.CAMERA_FOV_DEGREES, 0.5, "sprint FOV kick relaxes after stopping")
	controller.exit_hero_mode(&"toggle")


func test_aim_scan_locks_crosshair_and_attack_flashes() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	if controller == null or hero == null or overlay == null:
		return
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	assert_true(controller.enter_hero_mode())
	await wait_physics_frames(5)
	await get_scene_tree().process_frame
	assert_eq(controller.get_aim_target(), 0, "no target in reach at start")
	assert_false(overlay.is_crosshair_target_locked(), "crosshair starts idle")
	var forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(controller.get_yaw_radians())
	# 2.9 m: inside the aim cone reach (3.4 m) but outside the close fallback
	# reach (0.6 * 3.4 m + radius), so turning away must drop the lock.
	var enemy: SkirmishUnitEntity = world.call("_spawn_unit", ENEMY, &"unit.worker", hero.global_position + forward * 2.9) as SkirmishUnitEntity
	assert_not_null(enemy)
	if enemy == null:
		return
	var enemy_id: int = enemy.entity_id
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	await wait_physics_frames(6)
	await get_scene_tree().process_frame
	assert_eq(controller.get_aim_target(), enemy_id, "aim scan finds the hostile ahead")
	assert_true(overlay.is_crosshair_target_locked(), "crosshair highlights a target in reach")
	# Turn around: target leaves the aim cone and the crosshair unlocks.
	var half_turn: float = -PI / HeroThirdPersonController.MOUSE_SENSITIVITY
	controller.apply_look_delta(Vector2(half_turn, 0.0))
	await wait_physics_frames(6)
	await get_scene_tree().process_frame
	assert_eq(controller.get_aim_target(), 0, "turning away clears the aim target")
	assert_false(overlay.is_crosshair_target_locked(), "crosshair unlocks when facing away")
	controller.apply_look_delta(Vector2(-half_turn, 0.0))
	await wait_physics_frames(6)
	await get_scene_tree().process_frame
	assert_eq(controller.get_aim_target(), enemy_id, "turning back re-locks the target")
	assert_eq(controller.perform_attack(), enemy_id, "strike hits the locked target")
	assert_true(overlay.is_attack_flash_active(), "attack triggers the crosshair pulse")
	await _wait_real(HeroModeOverlay.ATTACK_FLASH_SECONDS + 0.1)
	assert_false(overlay.is_attack_flash_active(), "crosshair pulse fades quickly")
	controller.exit_hero_mode(&"toggle")


func test_hero_mode_switches_culling_profile_and_restores_sun() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var culler: VisibilityCullingController = match_scene.get_visibility_culler()
	var sun: DirectionalLight3D = match_scene.get_node_or_null("Sun") as DirectionalLight3D
	if controller == null or culler == null:
		return
	assert_not_null(culler)
	if culler == null:
		return
	assert_eq(culler.get_view_mode(), VisibilityCullingController.VIEW_MODE_RTS, "culling starts in the RTS profile")
	assert_false(culler.is_hero_profile_active())
	assert_greater(culler.get_detail_lod_part_count(), 0, "forest tree detail parts receive size-based ranges")
	var original_shadow: float = sun.directional_shadow_max_distance if sun != null else 0.0
	assert_true(controller.enter_hero_mode())
	await get_scene_tree().process_frame
	assert_eq(culler.get_view_mode(), VisibilityCullingController.VIEW_MODE_HERO, "entering hero mode selects the hero culling profile")
	assert_true(culler.is_hero_profile_active())
	if sun != null:
		assert_less_equal(sun.directional_shadow_max_distance, VisibilityCullingController.HERO_SHADOW_MAX_DISTANCE, "hero profile shortens the sun shadow reach")
		assert_less_equal(sun.directional_shadow_max_distance, original_shadow, "shadow reach never grows past the authored value")
	# Detail LOD can be toggled for A/B profiling and restores cleanly.
	var lod_parts: int = culler.get_detail_lod_part_count()
	assert_greater(lod_parts, 0, "detail LOD parts counted in hero mode")
	culler.set_detail_lod_enabled(false)
	assert_eq(culler.get_detail_lod_part_count(), 0, "disabling detail LOD clears the stamped count")
	assert_false(culler.is_detail_lod_enabled())
	culler.set_detail_lod_enabled(true)
	assert_true(culler.is_detail_lod_enabled())
	assert_eq(culler.get_detail_lod_part_count(), lod_parts, "re-enabling restores the same detail LOD parts")
	controller.exit_hero_mode(&"toggle")
	await get_scene_tree().process_frame
	assert_eq(culler.get_view_mode(), VisibilityCullingController.VIEW_MODE_RTS, "returning to RTS restores the RTS profile")
	assert_false(culler.is_hero_profile_active())
	if sun != null:
		assert_almost_eq(sun.directional_shadow_max_distance, original_shadow, 0.001, "authored shadow distance is restored after hero mode")


func test_hero_camera_limits_view_distance_with_depth_fog_and_restores() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var culler: VisibilityCullingController = match_scene.get_visibility_culler()
	var env_node: WorldEnvironment = match_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	assert_not_null(controller)
	assert_not_null(culler)
	assert_not_null(env_node)
	if controller == null or culler == null or env_node == null:
		return
	var env: Environment = env_node.environment
	var original_mode: Environment.FogMode = env.fog_mode
	var original_density: float = env.fog_density
	var original_begin: float = env.fog_depth_begin
	var original_end: float = env.fog_depth_end
	var original_sky: Sky = env.sky
	var original_sky_affect: float = env.fog_sky_affect
	var original_aerial: float = env.fog_aerial_perspective
	var original_ambient: float = env.ambient_light_energy
	var original_fog_color: Color = env.fog_light_color
	var edge_void: MapEdgeVoid = match_scene.get_map_edge_void()
	assert_not_null(edge_void, "match has the map edge void node")
	assert_true(edge_void == null or edge_void.visible, "RTS view keeps the map edge void visible")
	assert_eq(culler.get_view_distance(), 0.0, "RTS view is unbounded")
	assert_true(controller.enter_hero_mode())
	await get_scene_tree().process_frame
	var cam: Camera3D = controller.get_camera()
	assert_almost_eq(controller.get_view_distance(), VisibilityCullingController.HERO_VIEW_DISTANCE, 0.001,
		"hero camera exposes its bounded view distance")
	assert_less_equal(cam.far, HeroThirdPersonController.CAMERA_FAR, "hero far plane clips past the view bubble")
	assert_almost_eq(culler.get_view_distance(), VisibilityCullingController.HERO_VIEW_DISTANCE, 0.001,
		"hero culling uses bounded view distance")
	assert_eq(env.fog_mode, Environment.FOG_MODE_DEPTH, "hero mode uses depth fog to fade the far edge")
	assert_almost_eq(env.fog_density, 1.0, 0.001, "hero depth fog fully hides past its end")
	assert_less_equal(env.fog_depth_end, VisibilityCullingController.HERO_VIEW_DISTANCE,
		"fog ends inside the hero view bubble")
	assert_true(env.fog_depth_end < VisibilityCullingController.HERO_VIEW_DISTANCE,
		"hero fog fully veils the area before the hard culling bubble")
	assert_true(env.fog_light_color.is_equal_approx(HeroViewSceneProfile.HERO_FOG_COLOR),
		"hero fog uses the golden-hour mist colour")
	assert_true(env.sky != original_sky, "hero mode installs its own sky resource")
	assert_not_null(env.sky, "hero sky resource present")
	if env.sky != null:
		var sky_mat: ShaderMaterial = env.sky.sky_material as ShaderMaterial
		assert_not_null(sky_mat, "hero sky uses the painterly golden-hour shader material")
		if sky_mat != null:
			var mist_uniform: Variant = sky_mat.get_shader_parameter("mist_color")
			assert_true(mist_uniform is Color and (mist_uniform as Color).is_equal_approx(HeroViewSceneProfile.HERO_FOG_COLOR),
				"hero sky horizon mist matches the fog colour")
	assert_almost_eq(env.fog_sky_affect, 0.0, 0.001, "hero sky shader owns the horizon mist instead of global sky fog")
	assert_almost_eq(env.fog_aerial_perspective, 0.0, 0.001, "hero fog keeps its authored mist colour")
	assert_almost_eq(env.ambient_light_energy, HeroViewSceneProfile.HERO_AMBIENT_ENERGY, 0.001,
		"hero sky brightness is balanced with calmer ambient light")
	assert_true(edge_void == null or not edge_void.visible,
		"hero mode hides the black map-edge void so the horizon dissolves into mist")
	culler.update_now()
	var forward: Vector3 = -cam.global_transform.basis.z
	assert_true(culler.is_position_visible(cam.global_position + forward * 15.0, 0.0),
		"near area inside the hero view bubble stays visible")
	assert_false(culler.is_position_visible(cam.global_position + forward * 90.0, 0.0),
		"far area beyond the hero view bubble is hidden")
	controller.exit_hero_mode(&"toggle")
	await get_scene_tree().process_frame
	assert_eq(culler.get_view_distance(), 0.0, "RTS restores unbounded view distance")
	assert_eq(env.fog_mode, original_mode, "original fog mode restored")
	assert_almost_eq(env.fog_density, original_density, 0.0001, "original fog density restored")
	assert_almost_eq(env.fog_depth_begin, original_begin, 0.0001, "original fog depth begin restored")
	assert_almost_eq(env.fog_depth_end, original_end, 0.0001, "original fog depth end restored")
	assert_eq(env.sky, original_sky, "RTS sky resource restored after hero mode")
	assert_almost_eq(env.fog_sky_affect, original_sky_affect, 0.0001, "original sky fog affect restored")
	assert_almost_eq(env.fog_aerial_perspective, original_aerial, 0.0001, "original aerial perspective restored")
	assert_almost_eq(env.ambient_light_energy, original_ambient, 0.0001, "original ambient energy restored")
	assert_true(env.fog_light_color.is_equal_approx(original_fog_color), "original fog colour restored")
	assert_true(edge_void == null or edge_void.visible, "RTS restores the map edge void after hero mode")
