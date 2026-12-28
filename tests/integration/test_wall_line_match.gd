extends "res://tests/framework/test_case.gd"
## Headless integration tests for Age-of-Empires-style wall line placement in
## the real SkirmishMatch scene: wall build tile -> drag preview with chain
## ghosts -> release places the whole line and keeps wall mode active for the
## next run, while a plain click still places a single wall and exits mode.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const WALL_ID: StringName = &"building.wooden_wall"
const WALL_COST_WOOD: int = 2
const SEGMENT: float = BuildGrid.TILE_SIZE
const STEP: float = 0.1


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _simulate(world: Variant, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not bool(world.call("is_match_over")):
		var slice: float = minf(STEP, remaining)
		world.call("advance", slice)
		remaining -= slice


func _force_feudal(world: Variant, player_id: int) -> void:
	var age_service: AgeService = world.call("get_age_service") as AgeService
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < 2 and guard < 4:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		var result: Dictionary = age_service.start_advance(player_id, completed)
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)


func _prepare_match() -> SkirmishMatch:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	_force_feudal(world, PLAYER)
	var inventory: ResourceInventory = (world.call("get_economy") as Dictionary)[PLAYER] as ResourceInventory
	inventory.add(&"wood", 600)
	inventory.add(&"stone", 300)
	inventory.add(&"gold", 200)
	return match_scene


func _wood(world: Variant, player_id: int = PLAYER) -> int:
	return int((world.call("get_player_resources", player_id) as Dictionary).get("wood", -1))


func _first_worker(world: Variant) -> SkirmishUnitEntity:
	for unit: Variant in world.call("get_units", PLAYER):
		var typed: SkirmishUnitEntity = unit as SkirmishUnitEntity
		if typed != null and typed.is_worker():
			return typed
	return null


func _select_worker_and_wall_tool(match_scene: SkirmishMatch) -> bool:
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var worker: SkirmishUnitEntity = _first_worker(world)
	if worker == null:
		return false
	controller.handle_select(controller.get_entity_screen_point(worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	return match_scene.get_hud().press_build_button(WALL_ID)


func _find_line_start(world: Variant, count: int) -> Vector3:
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var first_cell: Vector2i = BuildGrid.get_tile_at(Vector3(bounds.position.x, 0.0, bounds.position.y)) + Vector2i(1, 1)
	var last_cell: Vector2i = BuildGrid.get_tile_at(Vector3(bounds.end.x, 0.0, bounds.end.y)) - Vector2i(1, 1)
	for cell_z: int in range(first_cell.y, last_cell.y + 1):
		for cell_x: int in range(first_cell.x, last_cell.x + 1):
			var all_ok: bool = true
			for index: int in range(count):
				var cell := Vector2i(cell_x + index, cell_z)
				if cell.x > last_cell.x:
					all_ok = false
					break
				var center: Vector3 = WallLinePlanner.get_cell_center(cell, 0.0)
				var check: Dictionary = world.call("can_place_building", PLAYER, WALL_ID, center, false) as Dictionary
				if not bool(check.get("ok", false)):
					all_ok = false
					break
			if all_ok:
				return WallLinePlanner.get_cell_center(Vector2i(cell_x, cell_z), 0.0)
	return Vector3.INF

func _focus_line(match_scene: SkirmishMatch, start: Vector3, length: float) -> Array[Vector2]:
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var mid := Vector3(start.x + length * 0.5, 0.0, start.z)
	rig.set_focus_immediate(mid)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var world: Variant = match_scene.get_world()
	var camera: Camera3D = rig.get_camera()
	var y_start: float = float(world.call("_ground_height_at", start.x, start.z))
	var end_x: float = start.x + length
	var y_end: float = float(world.call("_ground_height_at", end_x, start.z))
	var start_screen: Vector2 = camera.unproject_position(Vector3(start.x, y_start, start.z))
	var end_screen: Vector2 = camera.unproject_position(Vector3(end_x, y_end, start.z))
	return [start_screen, end_screen]


func test_wall_drag_places_chained_line_and_keeps_wall_mode_active() -> void:
	var match_scene: SkirmishMatch = await _prepare_match()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var placer: SkirmishBuildPlacer = match_scene.get_build_placer()
	var hud: SkirmishHud = match_scene.get_hud()
	assert_true(await _select_worker_and_wall_tool(match_scene), "wall build tile enters placement mode")
	assert_true(placer.is_active())
	assert_true(placer.is_wall_placement(), "wall tool supports chained placement")
	assert_true(hud.get_build_hint_text().contains("drag a line"), "build hint teaches drag placement")
	var start: Vector3 = _find_line_start(world, 5)
	assert_true(start.is_finite(), "test map has room for a wall line")
	if not start.is_finite():
		return
	var screens: Array[Vector2] = await _focus_line(match_scene, start, 6.0)
	var start_screen: Vector2 = screens[0]
	var end_screen: Vector2 = screens[1]
	var buildings_before: Array = world.call("get_buildings", PLAYER) as Array
	var sites_before: int = buildings_before.size()
	var before_ids: Dictionary = {}
	for entry: Variant in buildings_before:
		before_ids[int((entry as Node).get("entity_id"))] = true
	var wood_before: int = _wood(world)

	# Press starts wall drag tracking, drag previews the chain with ghosts.
	controller.handle_select_press(start_screen)
	assert_true(placer.is_wall_drag_tracking(), "wall press starts drag tracking instead of instant placement")
	assert_eq((world.call("get_buildings", PLAYER) as Array).size(), sites_before, "press alone spawns nothing")
	controller.handle_select_drag(end_screen)
	assert_true(placer.is_wall_drag_dragging(), "dragging past the threshold previews a wall line")
	var chain: Array[Vector3] = placer.get_chain_positions()
	assert_true(chain.size() >= 3, "6 m drag previews at least 3 segments (got %d)" % chain.size())
	assert_eq(placer.get_chain_ghost_count(), chain.size(), "one ghost model per planned segment")
	assert_not_null(placer.get_chain_root())
	var valid_flags: Array[bool] = placer.get_chain_valid_flags()
	assert_eq(valid_flags.size(), chain.size())
	var expected_valid: int = 0
	for flag: bool in valid_flags:
		if flag:
			expected_valid += 1
	assert_true(expected_valid >= 2, "open ground line has valid segments")
	assert_eq((world.call("get_buildings", PLAYER) as Array).size(), sites_before, "preview never spawns sites or spends")

	# Release confirms the batch, keeps wall mode open for the next run.
	controller.handle_select_release(end_screen)
	assert_false(placer.is_wall_drag_tracking())
	assert_false(placer.is_wall_drag_dragging())
	assert_true(placer.is_active(), "wall placement mode stays active after placing a line")
	assert_true(placer.is_wall_placement())
	assert_eq(hud.get_build_mode_id(), WALL_ID, "HUD keeps the wall tile highlighted")
	assert_true(placer.get_chain_positions().is_empty(), "chain preview cleared after confirm")
	var sites_after: Array = world.call("get_buildings", PLAYER) as Array
	var placed_count: int = sites_after.size() - sites_before
	assert_eq(placed_count, expected_valid, "one site spawned per valid chain segment")
	assert_greater(placed_count, 0)
	assert_eq(_wood(world), wood_before - placed_count * WALL_COST_WOOD, "line charged once per placed segment")
	assert_true(hud.get_feedback_text().begins_with("Wall line placed: %d" % placed_count), "summary feedback shown: %s" % hud.get_feedback_text())
	assert_false(hud.is_feedback_error())
	var placed_sites: Array[BuildingEntity] = []
	for entry: Variant in sites_after:
		var building: BuildingEntity = entry as BuildingEntity
		if building == null or before_ids.has(building.entity_id):
			continue
		placed_sites.append(building)
	assert_eq(placed_sites.size(), placed_count, "new sites are the wall line segments")
	placed_sites.sort_custom(func(a: BuildingEntity, b: BuildingEntity) -> bool:
		return a.global_position.x < b.global_position.x
	)
	for index: int in range(1, placed_sites.size()):
		var a: Vector3 = placed_sites[index - 1].global_position
		var b: Vector3 = placed_sites[index].global_position
		var gap: float = Vector2(b.x - a.x, b.z - a.z).length()
		assert_almost_eq(gap, SEGMENT, 0.05, "line segments sit one 1.1 m tile cell apart")
		var definition: BuildingDefinition = placed_sites[index].definition
		assert_not_null(definition)
		if definition != null:
			assert_eq(definition.building_id, WALL_ID)
	# Second run without re-entering the mode: a plain click on a clear spot
	# offset from the placed chain still places one wall.
	var single_screen := Vector2(-1.0, -1.0)
	for radius: float in [28.0, 48.0, 72.0, 104.0, 144.0, 196.0, 256.0]:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var candidate: Vector2 = end_screen + Vector2(cos(angle), sin(angle)) * radius
			candidate = Vector2(clampf(candidate.x, 40.0, 1560.0), clampf(candidate.y, 40.0, 860.0))
			if controller.pick_entity(candidate) != null:
				continue
			var preview: Dictionary = placer.update_preview(candidate)
			if bool(preview.get("ok", false)):
				single_screen = candidate
				break
		if single_screen.x >= 0.0:
			break
	assert_true(single_screen.x >= 0.0, "found a clear spot offset from the placed chain")
	if single_screen.x < 0.0:
		placer.cancel(false)
		return
	var single: Dictionary = controller.place_active_building(single_screen)
	assert_true(bool(single.get("ok", false)), "single confirm still works from the kept-open mode")
	assert_false(placer.is_active(), "single placement exits build mode as before")
	placer.cancel(false)


func test_wall_single_click_places_one_wall_and_exits_mode() -> void:
	var match_scene: SkirmishMatch = await _prepare_match()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var placer: SkirmishBuildPlacer = match_scene.get_build_placer()
	assert_true(await _select_worker_and_wall_tool(match_scene))
	var valid_screen := Vector2(-1.0, -1.0)
	for gx: int in range(480, 1120, 10):
		for gy: int in range(260, 700, 10):
			var point := Vector2(float(gx), float(gy))
			if controller.pick_entity(point) != null:
				continue
			var preview: Dictionary = placer.update_preview(point)
			if bool(preview.get("ok", false)):
				valid_screen = point
				break
		if valid_screen.x >= 0.0:
			break
	assert_true(valid_screen.x >= 0.0, "found a valid single wall spot")
	if valid_screen.x < 0.0:
		return
	var sites_before: int = (world.call("get_buildings", PLAYER) as Array).size()
	var wood_before: int = _wood(world)
	controller.handle_select_press(valid_screen)
	assert_true(placer.is_wall_drag_tracking(), "wall click arms drag tracking on press")
	controller.handle_select_release(valid_screen)
	assert_false(placer.is_active(), "short wall click places one wall and exits mode")
	assert_false(placer.is_wall_drag_tracking())
	assert_eq((world.call("get_buildings", PLAYER) as Array).size(), sites_before + 1, "exactly one site placed")
	assert_eq(_wood(world), wood_before - WALL_COST_WOOD, "single wall costs one segment")


func test_wall_drag_cancels_cleanly_with_escape_and_right_click() -> void:
	var match_scene: SkirmishMatch = await _prepare_match()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var placer: SkirmishBuildPlacer = match_scene.get_build_placer()
	var hud: SkirmishHud = match_scene.get_hud()
	assert_true(await _select_worker_and_wall_tool(match_scene))
	var start: Vector3 = _find_line_start(world, 4)
	var screens: Array[Vector2] = await _focus_line(match_scene, start, 6.0)
	var sites_before: int = (world.call("get_buildings", PLAYER) as Array).size()
	controller.handle_select_press(screens[0])
	controller.handle_select_drag(screens[1])
	assert_true(placer.is_wall_drag_dragging())
	assert_not_null(placer.get_chain_root(), "chain ghosts exist while dragging")
	# Right click cancels the whole wall tool mid-drag.
	controller.handle_command(Vector2(640.0, 360.0))
	assert_false(placer.is_active(), "right click cancels wall placement mid-drag")
	assert_false(placer.is_wall_drag_tracking())
	assert_true(placer.get_chain_positions().is_empty(), "chain preview freed on cancel")
	assert_null(placer.get_ghost_node())
	assert_eq(hud.get_build_mode_id(), &"")
	assert_eq((world.call("get_buildings", PLAYER) as Array).size(), sites_before, "cancelled wall line spawns nothing")
	# Re-enter, drag, and cancel with Esc through the controller.
	assert_true(hud.press_build_button(WALL_ID))
	controller.handle_select_press(screens[0])
	controller.handle_select_drag(screens[1])
	controller.handle_cancel()
	assert_false(placer.is_active(), "Esc cancels wall placement mid-drag")
	assert_false(placer.is_wall_drag_tracking())
	assert_true(placer.get_chain_positions().is_empty())
	assert_eq((world.call("get_buildings", PLAYER) as Array).size(), sites_before)
