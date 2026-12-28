extends "res://tests/framework/test_case.gd"
## Headless integration tests for depleted-node auto-retarget and idle-worker
## feedback in the real SkirmishWorld / SkirmishWorkerService.

const PLAYER: int = 1


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestWorkerRetargetWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _worker(world: SkirmishWorld) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			return unit
	return null


func _find_free_spot(world: SkirmishWorld, origin: Vector3, radius: float) -> Vector3:
	for step: int in range(24):
		var angle: float = TAU * float(step) / 24.0
		for ring: float in [radius, radius + 1.0, radius + 2.0]:
			var x: float = origin.x + cos(angle) * ring
			var z: float = origin.z + sin(angle) * ring
			if not world.get_bounds().has_point(Vector2(x, z)):
				continue
			if world.is_water_position(x, z):
				continue
			if world.is_position_blocked_for_unit(x, z, 0.4, &"land"):
				continue
			return Vector3(x, 0.0, z)
	return origin


func test_depleted_wood_stack_retargets_to_nearest_same_kind_node() -> void:
	var world: SkirmishWorld = await _create_world()
	var worker: SkirmishUnitEntity = _worker(world)
	assert_not_null(worker, "starter worker exists")
	if worker == null:
		return
	var notices: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			notices.append(message))
	var center: Vector3 = worker.global_position
	var spot_a: Vector3 = _find_free_spot(world, center, 3.0)
	var stack_a: ResourceNodeEntity = world._spawn_resource_node(&"wood", 3, Vector2(spot_a.x, spot_a.z))
	assert_not_null(stack_a)
	var worker_spot: Vector3 = _find_free_spot(world, spot_a, 2.0)
	worker.global_position = worker_spot
	world.snap_unit_to_ground(worker)
	var stack_b: ResourceNodeEntity = world._spawn_resource_node(&"wood", 80, Vector2(spot_a.x + 2.4, spot_a.z))
	if world.is_position_blocked_for_unit(spot_a.x + 2.4, spot_a.z, 0.4, &"land"):
		# Fallback: place B on a guaranteed free ring spot away from the worker.
		var fallback: Vector3 = _find_free_spot(world, spot_a, 4.0)
		stack_b.position = Vector3(fallback.x, stack_b.position.y, fallback.z)
	assert_not_null(stack_b)
	var expected: ResourceNodeEntity = _expected_nearest_wood(world, worker, stack_a.entity_id)
	assert_not_null(expected, "a valid replacement wood node exists")
	assert_true(world.request_gather(PLAYER, [worker.entity_id], stack_a.entity_id), "gather order accepted")
	world.advance(0.1)
	var stack_a_id: int = stack_a.entity_id
	# Leave a single unit in the node so the next harvest tick depletes it.
	var remaining_now: int = stack_a.get_remaining()
	if remaining_now > 1:
		stack_a.take(remaining_now - 1)
	var guard: int = 0
	while guard < 150 and not notices.has("Wood node depleted — workers retargeted."):
		world.advance(0.1)
		guard += 1
	assert_true(notices.has("Wood node depleted — workers retargeted."),
		"retarget toast emitted: %s" % str(notices))
	var target_id: int = worker.get_task_target_id()
	assert_true(target_id != stack_a_id and target_id > 0, "worker switched off the depleted node")
	var target_node: ResourceNodeEntity = world.get_resource_node_by_id(target_id)
	assert_true(target_node != null and target_node.is_alive(), "worker targets a living replacement node")
	assert_eq(WorkerRetargetRules.node_deposit_kind(target_node), &"wood", "replacement yields the same resource kind")
	var live_nearest: ResourceNodeEntity = WorkerRetargetRules.find_nearest(
		world, worker, &"wood", [stack_a_id]
	)
	assert_true(live_nearest != null and target_id == live_nearest.entity_id,
		"nearest reachable same-kind wood node is chosen deterministically (expected %d, got %d)" % [
			live_nearest.entity_id if live_nearest != null else -1, target_id
		])
	assert_true(expected != null, "fixture had at least one replacement node")
	assert_true(worker.get_worker_task() == SkirmishUnitEntity.TASK_GATHER
		or worker.get_worker_task() == SkirmishUnitEntity.TASK_DELIVER,
		"worker remains in the gather/deliver loop")
	# The worker keeps producing wood from the replacement node.
	var wood_before: int = int(world.get_player_resources(PLAYER)["wood"])
	guard = 0
	while guard < 900 and int(world.get_player_resources(PLAYER)["wood"]) == wood_before:
		world.advance(0.1)
		guard += 1
	assert_true(int(world.get_player_resources(PLAYER)["wood"]) > wood_before,
		"replacement node delivers wood without a new player order")


func _expected_nearest_wood(
	world: SkirmishWorld, worker: SkirmishUnitEntity, exclude_id: int
) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.entity_id == exclude_id:
			continue
		if not node.is_alive() or node.get_remaining() <= 0 or node.is_carried():
			continue
		if node.is_naval_kind():
			continue
		if HarvestState.get_deposit_kind(node.get_gathered_kind()) != &"wood":
			continue
		var dx: float = node.global_position.x - worker.global_position.x
		var dz: float = node.global_position.z - worker.global_position.z
		var distance: float = dx * dx + dz * dz
		if best == null or distance < best_distance - 0.000001 or (
			absf(distance - best_distance) <= 0.000001 and node.entity_id < best.entity_id
		):
			best = node
			best_distance = distance
	return best


func test_depleted_last_node_goes_idle_with_notice_and_no_retry_loop() -> void:
	var world: SkirmishWorld = await _create_world()
	var worker: SkirmishUnitEntity = _worker(world)
	assert_not_null(worker, "starter worker exists")
	if worker == null:
		return
	var notices: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			notices.append(message))
	# Remove every existing gold node so the spawned vein is the only one of its
	# kind left in the world (gold is accepted by the Town Center drop-off).
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"gold":
			world.handle_resource_node_depleted(node, 0)
	for node: ResourceNodeEntity in world.get_resource_nodes():
		assert_true(node.resource_kind != &"gold", "fixture has no other gold nodes")
	notices.clear()
	var spot: Vector3 = _find_free_spot(world, worker.global_position, 3.0)
	var gold: ResourceNodeEntity = world._spawn_resource_node(&"gold", 2, Vector2(spot.x, spot.z))
	assert_not_null(gold)
	var worker_spot: Vector3 = _find_free_spot(world, spot, 2.0)
	worker.global_position = worker_spot
	world.snap_unit_to_ground(worker)
	assert_true(world.request_gather(PLAYER, [worker.entity_id], gold.entity_id), "gold gather accepted")
	world.advance(0.1)
	if gold.get_remaining() > 1:
		gold.take(gold.get_remaining() - 1)
	var guard: int = 0
	while guard < 400 and not notices.has("Workers idle: Gold node depleted."):
		world.advance(0.1)
		guard += 1
	assert_true(notices.has("Workers idle: Gold node depleted."),
		"idle depletion toast emitted: %s" % str(notices))
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker idles when no replacement exists")
	# Continued simulation must not re-fire the idle notice or resume the dead node.
	for step: int in range(30):
		world.advance(0.1)
	var idle_notices: int = 0
	for message: String in notices:
		if message == "Workers idle: Gold node depleted.":
			idle_notices += 1
	assert_eq(idle_notices, 1, "idle depletion notice is throttled, never spammed")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker stays idle without valid nodes")
