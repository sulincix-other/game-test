extends "res://tests/framework/test_case.gd"
## Headless integration tests for the rally-point and worker-delivery slice in
## the real SkirmishMatch scene: right-click routing, the 3D rally marker,
## carried-resource status lines, world-space inventory badges and delivery to
## an own drop-off with resume-gather behaviour.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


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


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _workers(world: Variant, player_id: int = PLAYER) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", player_id):
		if bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _town_center(world: Variant, player_id: int) -> Variant:
	for building: Variant in world.call("get_buildings", player_id):
		var definition: Variant = building.get("definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			return building
	return null


func _focus_and_pick(match_scene: SkirmishMatch, entity: Variant) -> Vector2:
	match_scene.get_camera_rig().set_focus_immediate(entity.global_position)
	await get_scene_tree().process_frame
	return match_scene.get_input_controller().get_entity_screen_point(entity)


func _ground_world_at(match_scene: SkirmishMatch, screen: Vector2) -> Vector3:
	var ground: WorldPicker.GroundPickResult = match_scene.get_world_picker().pick_ground(screen)
	var position: Vector3 = ground.world_position
	position.y = match_scene.get_map().get_ground_height(position)
	return position


## First on-screen point over dry, entity-free ground that keeps at least
## [param min_distance] from every world position in [param avoid].
func _find_empty_ground_screen(
	match_scene: SkirmishMatch, avoid: Array[Vector3] = [], min_distance: float = 0.0
) -> Vector2:
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var camera: Camera3D = match_scene.get_camera_rig().get_camera()
	var map: TestValleyMap = match_scene.get_map()
	var origin: Vector3 = map.get_spawn_position()
	for gx: int in range(520, 1080, 20):
		for gy: int in range(280, 640, 20):
			var point := Vector2(float(gx), float(gy))
			if camera.is_position_behind(origin) or controller.pick_entity(point) != null:
				continue
			var ground: WorldPicker.GroundPickResult = match_scene.get_world_picker().pick_ground(point)
			if ground == null or not ground.has_hit:
				continue
			var world_pos := Vector3(
				ground.world_position.x,
				map.get_ground_height(ground.world_position),
				ground.world_position.z
			)
			if bool(match_scene.get_world().call("is_water_position", world_pos.x, world_pos.z, 0.2)):
				continue
			var far_enough: bool = true
			for other: Vector3 in avoid:
				if _planar(world_pos, other) < min_distance:
					far_enough = false
					break
			if far_enough:
				return point
	return Vector2(-1.0, -1.0)


## Spawns a completed own [param building_id] at the first placement-valid spot
## around [param center] (fixture-style, bypassing cost/build time).
func _spawn_completed_near(match_scene: SkirmishMatch, building_id: StringName, center: Vector3) -> Variant:
	var world: Variant = match_scene.get_world()
	PrerequisiteFixture.ensure_prerequisites(world as SkirmishWorld, PLAYER, building_id, center)
	for ring: int in range(1, 18):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.8 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			var check: Variant = world.call("can_place_building", PLAYER, building_id, candidate, false)
			if check is Dictionary and bool((check as Dictionary).get("ok", false)):
				return world.call("_spawn_building", PLAYER, building_id, candidate, true)
	return null


func test_right_click_rally_marker_routing_and_priority() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var marker: SkirmishRallyMarker = match_scene.get_rally_marker()
	var camp: Variant = _town_center(world, PLAYER)
	var enemy_camp: Variant = _town_center(world, ENEMY)
	var camp_id: int = int(camp.get("entity_id"))
	assert_not_null(marker, "match creates a rally marker node")
	assert_false(marker.is_showing(), "rally marker starts hidden")

	# Select own constructed Town Center (trains Workers -> production building).
	var camp_screen: Vector2 = await _focus_and_pick(match_scene, camp)
	controller.handle_select(camp_screen)
	assert_true(selection.get_primary() == camp, "Town Center selected")
	# Right-click ground sets its rally point (no longer "Select your own units first").
	var ground_screen: Vector2 = _find_empty_ground_screen(match_scene, [camp.global_position], 3.0)
	assert_true(ground_screen.x >= 0.0, "test needs an empty ground point")
	controller.handle_command(ground_screen)
	assert_true(bool(world.call("has_rally_point", camp_id)), "Town Center got a rally point")
	var expected: Vector3 = _ground_world_at(match_scene, ground_screen)
	var stored: Vector3 = world.call("get_rally_point", camp_id) as Vector3
	assert_almost_eq(stored.x, expected.x, 0.05, "rally X matches clicked ground")
	assert_almost_eq(stored.z, expected.z, 0.05, "rally Z matches clicked ground")
	assert_almost_eq(stored.y, expected.y, 0.05, "rally Y is clamped to terrain height")
	assert_eq(hud.get_feedback_text(), "Rally point set.")
	assert_false(hud.is_feedback_error(), "rally confirmation is not an error toast")
	match_scene.refresh_hud()
	var team_color: Color = TeamColors.get_team_color(PLAYER)
	assert_true(marker.is_showing(), "rally marker visible while the building stays selected")
	assert_eq(marker.get_building_id(), camp_id, "marker tracks the selected building")
	assert_almost_eq(marker.get_marker_position().x, stored.x, 0.001)
	assert_almost_eq(marker.get_marker_position().y, stored.y, 0.001)
	assert_almost_eq(marker.get_marker_position().z, stored.z, 0.001)
	assert_eq(marker.get_flag_color(), team_color, "marker uses the team color")
	assert_true(
		hud.get_selection_status_text().contains("Rally point set"),
		"selected building card mentions the rally point"
	)

	# Moving the rally point updates the marker.
	var second_screen: Vector2 = _find_empty_ground_screen(match_scene, [stored], 3.0)
	assert_true(second_screen.x >= 0.0, "test needs a second ground point")
	controller.handle_command(second_screen)
	var moved: Vector3 = world.call("get_rally_point", camp_id) as Vector3
	assert_greater(_planar(moved, stored), 2.0, "second right-click moved the rally point")
	match_scene.refresh_hud()
	assert_almost_eq(marker.get_marker_position().x, moved.x, 0.001, "marker follows the new rally point")
	assert_almost_eq(marker.get_marker_position().z, moved.z, 0.001)

	# Mixed unit + building selection keeps unit command priority.
	var worker: Variant = _workers(world)[0]
	selection.select_many([worker, camp])
	assert_eq(selection.get_count(), 2, "worker and Town Center selected together")
	var third_screen: Vector2 = _find_empty_ground_screen(match_scene, [moved], 1.0)
	assert_true(third_screen.x >= 0.0)
	controller.handle_command(third_screen)
	assert_eq(worker.call("get_worker_task"), &"move", "own unit still receives the move order")
	assert_eq(world.call("get_rally_point", camp_id), moved, "mixed selection does not move the building rally")
	world.call("request_stop", PLAYER, _ids([worker.get("entity_id")]))

	# Deselect hides the marker; reselecting the building shows it again.
	selection.clear()
	assert_false(marker.is_showing(), "marker hidden when nothing is selected")
	camp_screen = await _focus_and_pick(match_scene, camp)
	controller.handle_select(camp_screen)
	assert_true(marker.is_showing(), "marker visible again after reselecting the building")

	# Own non-production building -> clear error, no rally point, marker hidden.
	var tower: Variant = _spawn_completed_near(match_scene, &"building.watchtower", camp.global_position)
	assert_not_null(tower, "watchtower fixture spawned")
	if tower != null:
		var tower_screen: Vector2 = await _focus_and_pick(match_scene, tower)
		controller.handle_select(tower_screen)
		assert_true(selection.get_primary() == tower, "watchtower selected")
		assert_false(marker.is_showing(), "non-production selection hides the marker")
		var tower_ground: Vector2 = _find_empty_ground_screen(match_scene, [(tower as Node3D).global_position], 3.0)
		controller.handle_command(tower_ground)
		assert_true(hud.is_feedback_error(), "rally on a non-production building is an error")
		assert_true(hud.get_feedback_text().contains("does not train units"), "error explains missing production")
		assert_false(bool(world.call("has_rally_point", int(tower.get("entity_id")))))

	# Inspect-only selection still keeps the original rejection message.
	var enemy_screen: Vector2 = await _focus_and_pick(match_scene, enemy_camp)
	controller.handle_select(enemy_screen)
	controller.handle_command(Vector2(800.0, 450.0))
	assert_true(hud.is_feedback_error())
	assert_true(hud.get_feedback_text().contains("own units"), "no own units/buildings keeps old rejection")

	# Destroying a selected production building with a rally point hides the marker.
	var barracks: Variant = _spawn_completed_near(match_scene, &"building.barracks", camp.global_position)
	assert_not_null(barracks, "barracks fixture spawned")
	if barracks != null:
		var barracks_screen: Vector2 = await _focus_and_pick(match_scene, barracks)
		controller.handle_select(barracks_screen)
		assert_true(selection.get_primary() == barracks, "barracks selected")
		var barracks_ground: Vector2 = _find_empty_ground_screen(match_scene, [(barracks as Node3D).global_position], 3.0)
		controller.handle_command(barracks_ground)
		assert_true(marker.is_showing(), "barracks rally marker visible")
		assert_eq(marker.get_building_id(), int(barracks.get("entity_id")))
		barracks.get_state().apply_damage(barracks.call("get_max_health"))
		selection.prune_invalid()
		match_scene.refresh_hud()
		assert_false(bool(world.call("has_rally_point", int(barracks.get("entity_id")))), "rally cleared with the building")
		assert_false(marker.is_showing(), "marker hidden once the building is destroyed")


func test_rally_point_orders_newly_trained_worker_in_match() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var marker: SkirmishRallyMarker = match_scene.get_rally_marker()
	var camp: Variant = _town_center(world, PLAYER)
	world.call("deposit_resource", PLAYER, &"wood", 600)
	world.call("deposit_resource", PLAYER, &"food", 600)
	world.call("deposit_resource", PLAYER, &"gold", 300)
	var camp_screen: Vector2 = await _focus_and_pick(match_scene, camp)
	controller.handle_select(camp_screen)
	assert_true(selection.get_primary() == camp)
	var ground_screen: Vector2 = _find_empty_ground_screen(match_scene, [camp.global_position], 4.0)
	assert_true(ground_screen.x >= 0.0, "empty rally ground found")
	controller.handle_command(ground_screen)
	assert_false(hud.is_feedback_error(), "rally accepted from the controller")
	var stored: Vector3 = world.call("get_rally_point", int(camp.get("entity_id"))) as Vector3
	var before_ids: Array[int] = []
	for unit: Variant in world.call("get_units", PLAYER):
		before_ids.append(int(unit.get("entity_id")))
	var queued: Dictionary = world.call("request_train", PLAYER, int(camp.get("entity_id")), &"unit.worker") as Dictionary
	assert_true(bool(queued.get("ok", false)), "worker queued: %s" % str(queued))
	var guard: int = 0
	while guard < 600 and (world.call("get_units", PLAYER) as Array).size() <= before_ids.size():
		world.call("advance", 0.1)
		guard += 1
	var trainee: Variant = null
	for unit: Variant in world.call("get_units", PLAYER):
		if not before_ids.has(int(unit.get("entity_id"))):
			trainee = unit
	assert_not_null(trainee, "trained worker spawned")
	if trainee == null:
		return
	assert_eq(trainee.call("get_task"), &"move", "new worker walks to the rally point")
	assert_true(bool(trainee.call("is_moving")))
	assert_less_equal(_planar(trainee.call("get_move_target") as Vector3, stored), 0.01, "rally target matches the stored point")
	var start_gap: float = _planar(trainee.global_position, stored)
	world.call("advance", 1.0)
	assert_greater(start_gap - 0.5, _planar(trainee.global_position, stored), "trained worker closes on the rally point")
	match_scene.refresh_hud()
	assert_true(marker.is_showing(), "marker still visible for the selected production building")
	assert_almost_eq(marker.get_marker_position().x, stored.x, 0.001)


func test_worker_inventory_status_line_and_world_indicator() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var indicators: SkirmishCarryIndicators = match_scene.get_carry_indicators()
	assert_not_null(indicators, "match creates a carry indicator node")
	var workers: Array = _workers(world)
	var worker: Variant = workers[0]
	var other_worker: Variant = workers[1]
	var enemy_worker: Variant = _workers(world, ENEMY)[0]
	var worker_id: int = int(worker.get("entity_id"))
	match_scene.refresh_hud()
	assert_eq(indicators.get_indicator_count(), 0, "no badges while nobody carries resources")

	worker.call("set_carried", &"wood", 7)
	match_scene.refresh_hud()
	assert_eq(indicators.get_indicator_count(), 1, "one badge for the carrying worker")
	assert_true(indicators.has_indicator(worker_id), "badge keyed by the worker entity id")
	assert_eq(indicators.get_indicator_text(worker_id), "7 wood", "badge shows amount and resource")
	var indicator_pos: Vector3 = indicators.get_indicator_position(worker_id)
	assert_almost_eq(indicator_pos.x, worker.global_position.x, 0.05)
	assert_almost_eq(indicator_pos.z, worker.global_position.z, 0.05)
	assert_almost_eq(
		indicator_pos.y, worker.global_position.y + SkirmishCarryIndicators.HEIGHT_OFFSET, 0.2,
		"badge floats above the worker"
	)

	# Single-worker selection card shows the explicit carrying line.
	var worker_screen: Vector2 = await _focus_and_pick(match_scene, worker)
	controller.handle_select(worker_screen)
	assert_true(selection.get_primary() == worker, "worker selected")
	match_scene.refresh_hud()
	var status: String = hud.get_selection_status_text()
	assert_true(status.contains("Carrying: 7 wood"), "worker status lists carried resources: %s" % status)
	assert_true(status.contains("Idle (carrying 7 wood)"), "existing worker task line is preserved")
	assert_true(hud.get_selection_text().contains("Carrying: 7 wood"), "selection strip exposes the carried line")

	# Multi-worker selection summarizes pooled cargo.
	selection.select_many([worker, other_worker])
	match_scene.refresh_hud()
	var multi_status: String = hud.get_selection_status_text()
	assert_true(multi_status.contains("Carrying: 7 wood"), "multi-selection card lists pooled cargo: %s" % multi_status)

	# Amount/kind changes update the badge without duplicating it.
	worker.call("set_carried", &"stone", 3)
	match_scene.refresh_hud()
	assert_eq(indicators.get_indicator_count(), 1)
	assert_eq(indicators.get_indicator_text(worker_id), "3 stone")
	selection.select_only(worker)
	match_scene.refresh_hud()
	assert_true(hud.get_selection_status_text().contains("Carrying: 3 stone"))

	# Enemy workers never get own badges; own badgeless workers are not listed.
	enemy_worker.call("set_carried", &"gold", 4)
	match_scene.refresh_hud()
	assert_false(indicators.has_indicator(int(enemy_worker.get("entity_id"))), "enemy cargo is not shown")
	assert_eq(indicators.get_indicator_count(), 1)
	assert_false(indicators.has_indicator(int(other_worker.get("entity_id"))), "empty worker has no badge")

	# Emptying the inventory hides the badge and drops the carrying line.
	worker.call("set_carried", &"wood", 0)
	match_scene.refresh_hud()
	assert_eq(indicators.get_indicator_count(), 0, "badge hidden once cargo is empty")
	assert_false(indicators.has_indicator(worker_id))
	assert_false(hud.get_selection_status_text().contains("Carrying:"), "status line gone when empty")
	assert_true(hud.get_selection_status_text().contains("Idle"), "plain idle status remains")


func _gather_node_near(world: Variant, from: Vector3) -> Variant:
	var best: Variant = null
	var best_distance: float = INF
	for node: Variant in world.call("get_resource_nodes"):
		var kind: StringName = StringName(str(node.call("get_resource_kind")))
		if kind != &"wood" and kind != &"stone" and kind != &"gold":
			continue
		var distance: float = _planar(node.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func test_worker_right_click_dropoff_delivers_real_cargo_and_resumes() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var indicators: SkirmishCarryIndicators = match_scene.get_carry_indicators()
	var camp: Variant = _town_center(world, PLAYER)
	var camp_id: int = int(camp.get("entity_id"))
	var workers: Array = _workers(world)
	var worker: Variant = workers[0]
	var other_worker: Variant = workers[1]
	var worker_id: int = int(worker.get("entity_id"))

	# Real gather: park the worker next to a mine/wood node and let it fill up.
	var node: Variant = _gather_node_near(world, camp.global_position)
	assert_not_null(node, "a gatherable wood/stone/gold node exists")
	if node == null:
		return
	var node_id: int = int(node.get("entity_id"))
	worker.global_position = node.global_position + Vector3(1.0, 0.0, 0.4)
	world.call("snap_unit_to_ground", worker)
	assert_true(bool(world.call("request_gather", PLAYER, _ids([worker_id]), node_id)))
	var guard: int = 0
	while guard < 600 and int(worker.call("get_carried_amount")) < 4 and not bool(world.call("is_match_over")):
		world.call("advance", 0.1)
		guard += 1
	var carried_kind: StringName = StringName(str(worker.call("get_carried_kind")))
	var carried: int = int(worker.call("get_carried_amount"))
	assert_greater(float(carried), 3.0, "worker gathered real cargo before the right-click")
	assert_eq(worker.call("get_worker_task"), &"gather")

	# Select the worker by click, then add the Town Center to the selection (mixed).
	var worker_screen: Vector2 = await _focus_and_pick(match_scene, worker)
	controller.handle_select(worker_screen)
	assert_true(selection.get_primary() == worker, "worker selected by click")
	match_scene.refresh_hud()
	assert_true(indicators.has_indicator(worker_id), "carrying worker shows a world badge")
	assert_true(
		hud.get_selection_status_text().contains("Carrying: %d %s" % [carried, String(carried_kind)]),
		"selected worker status shows carried cargo"
	)
	selection.select_many([worker, camp], true)
	assert_eq(selection.get_count(), 2, "worker and Town Center selected together")

	# Right-click the own completed Town Center (valid drop-off) -> deliver there.
	var camp_screen: Vector2 = await _focus_and_pick(match_scene, camp)
	assert_true(controller.pick_entity(camp_screen) == camp, "Town Center pickable for the deliver command")
	var before: int = int((world.call("get_player_resources", PLAYER) as Dictionary)[carried_kind])
	controller.handle_command(camp_screen)
	assert_false(hud.is_feedback_error(), "delivery command accepted: %s" % hud.get_feedback_text())
	assert_true(hud.get_feedback_text().contains("to"), "delivery feedback names the drop-off: %s" % hud.get_feedback_text())
	assert_eq(worker.call("get_worker_task"), &"deliver", "right-click drop-off switches worker to deliver")
	assert_eq(int(worker.call("get_dropoff_id")), camp_id, "worker targets the clicked drop-off")
	assert_false(bool(world.call("has_rally_point", camp_id)), "unit command priority: no rally point was set")
	assert_eq(worker.call("get_task_target_id"), node_id, "previous gather node remembered for resume")
	guard = 0
	while guard < 800 and int(worker.call("get_carried_amount")) > 0 and not bool(world.call("is_match_over")):
		world.call("advance", 0.1)
		guard += 1
	assert_eq(int(worker.call("get_carried_amount")), 0, "cargo unloaded at the drop-off")
	assert_eq(
		int((world.call("get_player_resources", PLAYER) as Dictionary)[carried_kind]), before + carried,
		"deposited cargo reached the player's stockpile"
	)
	assert_eq(worker.call("get_worker_task"), &"gather", "worker resumed gathering after unloading")
	assert_eq(worker.call("get_task_target_id"), node_id, "resumed gather targets the original node")
	match_scene.refresh_hud()
	assert_false(indicators.has_indicator(worker_id), "badge disappears once the worker is empty")
	selection.select_only(worker)
	match_scene.refresh_hud()
	assert_false(hud.get_selection_status_text().contains("Carrying:"), "status line cleared after delivery")

	# Empty workers right-clicking a drop-off get a clear error and stay put.
	world.call("request_stop", PLAYER, _ids([worker_id]))
	var other_id: int = int(other_worker.get("entity_id"))
	var other_screen: Vector2 = await _focus_and_pick(match_scene, other_worker)
	controller.handle_select(other_screen)
	assert_true(selection.get_primary() == other_worker, "idle worker selected")
	var other_before: Vector3 = other_worker.global_position
	var other_task_before: StringName = StringName(str(other_worker.call("get_worker_task")))
	camp_screen = await _focus_and_pick(match_scene, camp)
	assert_true(controller.pick_entity(camp_screen) == camp)
	controller.handle_command(camp_screen)
	assert_true(hud.is_feedback_error(), "delivering with nothing carried is an error")
	assert_true(hud.get_feedback_text().contains("not carrying"), "error explains empty inventory: %s" % hud.get_feedback_text())
	assert_eq(StringName(str(other_worker.call("get_worker_task"))), other_task_before, "empty worker keeps its task")
	assert_less_equal(_planar(other_worker.global_position, other_before), 0.001, "empty worker does not move")
	assert_eq(int(other_worker.call("get_carried_amount")), 0, "other worker still carries nothing")
	assert_false(indicators.has_indicator(other_id), "no badge for the empty worker")
