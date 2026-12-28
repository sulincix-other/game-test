extends "res://tests/framework/test_case.gd"
## Headless integration tests for tree planting: cost in food (meat), Workers
## walking to the target before planting, neutral saplings, 3 minute growth
## into harvestable trees, world placement validation, command executor, and
## HUD Plant tab / command mode.

const PLAYER: int = 1
const ENEMY: int = 2


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestTreePlantingWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _find_plant_spot(world: SkirmishWorld, from: Vector3) -> Vector3:
	for ring: int in range(8, 70, 2):
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var candidate: Vector3 = from + Vector3(cos(angle) * float(ring), 0.0, sin(angle) * float(ring))
			var verdict: Dictionary = world.can_plant_sapling(PLAYER, candidate)
			if bool(verdict.get("ok", false)):
				return verdict.get("position", candidate) as Vector3
	return Vector3.INF


func _count_kind(world: SkirmishWorld, kind: StringName) -> int:
	var count: int = 0
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == kind:
			count += 1
	return count


func _first_land_worker(world: SkirmishWorld, player_id: int = PLAYER) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_alive() and unit.is_worker() and not unit.is_naval():
			return unit
	return null


func _first_non_worker(world: SkirmishWorld, player_id: int = PLAYER) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_alive() and not unit.is_worker():
			return unit
	return null


func _find_new_sapling(world: SkirmishWorld, exclude_id: int = 0) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_sapling() and node.entity_id != exclude_id:
			return node
	return null


func _advance_until_sapling_count(world: SkirmishWorld, target: int, max_seconds: float = 30.0) -> bool:
	var elapsed: float = 0.0
	while _count_kind(world, &"sapling") < target and elapsed < max_seconds:
		world.advance(0.1)
		elapsed += 0.1
	return _count_kind(world, &"sapling") >= target


func _inventory(world: SkirmishWorld, player_id: int = PLAYER) -> ResourceInventory:
	var economies: Variant = world.get("_economies")
	if economies is Dictionary:
		return (economies as Dictionary).get(player_id) as ResourceInventory
	return null


func test_worker_walks_to_plant_neutral_sapling_grows_and_blocks_when_mature() -> void:
	var world: SkirmishWorld = await _create_world()
	var worker: SkirmishUnitEntity = _first_land_worker(world)
	assert_not_null(worker, "own land worker exists")
	if worker == null:
		return
	var spot: Vector3 = _find_plant_spot(world, worker.global_position)
	assert_true(spot.is_finite(), "found a valid landing spot for a sapling")
	if not spot.is_finite():
		return
	var obstacles_before: int = world.get_natural_obstacle_count()
	var food_before: int = int(world.get_player_resources(PLAYER).get("food", 0))
	# Planting requires a selected Worker; non-workers/missing selection reject.
	var no_worker: Dictionary = world.request_plant_sapling(PLAYER, spot)
	assert_false(bool(no_worker.get("ok", true)), "planting requires worker_ids")
	assert_eq(no_worker.get("reason", &""), TreePlantingRules.REASON_NO_WORKER)
	assert_eq(int(world.get_player_resources(PLAYER).get("food", 0)), food_before, "rejected plant spends nothing")
	var non_worker: SkirmishUnitEntity = _first_non_worker(world)
	if non_worker != null:
		var wrong_unit: Dictionary = world.request_plant_sapling(PLAYER, spot, [non_worker.entity_id])
		assert_false(bool(wrong_unit.get("ok", true)), "non-worker cannot be sent to plant")
		assert_eq(wrong_unit.get("reason", &""), TreePlantingRules.REASON_NO_WORKER)
	assert_eq(_count_kind(world, &"sapling"), 0, "nothing spawns on rejected orders")
	# Order sends the Worker walking: no food spent and no sapling until arrival.
	var result: Dictionary = world.request_plant_sapling(PLAYER, spot, [worker.entity_id])
	assert_true(bool(result.get("ok", false)), "plant order accepted: %s" % str(result))
	assert_eq(int(result.get("worker_id", 0)), worker.entity_id, "nearest selected worker is sent")
	assert_true(bool(result.get("pending", true)), "plant result is pending worker arrival")
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_PLANT, "worker walks to the planting spot")
	assert_true(worker.get_plant_target().is_finite(), "worker stores its planting target")
	assert_eq(_count_kind(world, &"sapling"), 0, "sapling spawns only after the worker arrives")
	assert_eq(int(world.get_player_resources(PLAYER).get("food", 0)), food_before, "food is spent on arrival")
	# Interrupting the walk cancels the task without cost or spawn.
	assert_true(world.request_stop(PLAYER, [worker.entity_id]), "stop cancels the pending plant order")
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_eq(worker.get_plant_target(), Vector3.INF, "stop clears the planting target")
	world.advance(0.5)
	assert_eq(_count_kind(world, &"sapling"), 0, "cancelled planting spawns nothing")
	assert_eq(int(world.get_player_resources(PLAYER).get("food", 0)), food_before, "cancelled planting spends nothing")
	# Re-issue and let the Worker walk to the target.
	result = world.request_plant_sapling(PLAYER, spot, [worker.entity_id])
	assert_true(bool(result.get("ok", false)), "plant order accepted after cancel: %s" % str(result))
	assert_true(_advance_until_sapling_count(world, 1), "worker walks to the spot and plants the sapling")
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_IDLE, "worker idles after planting")
	assert_eq(str(result.get("variant", &"")), String(TreePlantingRules.species_for_position(Vector3(spot.x, 0.0, spot.z))), "deterministic species")
	var food_after: int = int(world.get_player_resources(PLAYER).get("food", 0))
	assert_eq(food_before - food_after, TreePlantingRules.FOOD_COST, "planting costs food (meat) on arrival")
	var sapling: ResourceNodeEntity = _find_new_sapling(world)
	assert_not_null(sapling, "sapling entity spawned")
	if sapling == null:
		return
	assert_eq(sapling.get_stage(), HarvestState.STAGE_SAPLING)
	assert_true(sapling.is_sapling(), "spawned node is a growing sapling")
	assert_eq(sapling.get_owner_player_id(), 0, "planted sapling is neutral/unowned")
	assert_false(sapling.blocks_land_movement(), "sapling is walk-through")
	assert_false(world.is_position_blocked_by_natural_obstacle(spot.x, spot.z, 0.3), "land pathing ignores sapling")
	assert_false(world.is_position_blocked_for_unit(spot.x, spot.z, 0.3), "units can enter sapling footprint")
	assert_eq(world.get_natural_obstacle_count(), obstacles_before, "sapling adds no obstacle entry")
	assert_almost_eq(sapling.get_growth_remaining_seconds(), TreePlantingRules.GROW_SECONDS, 0.001)
	# Too-close rejection leaves resources/entities alone.
	var too_close: Dictionary = world.request_plant_sapling(PLAYER, spot + Vector3(0.1, 0.0, 0.0), [worker.entity_id])
	assert_false(bool(too_close.get("ok", true)))
	assert_eq(too_close.get("reason", &""), TreePlantingRules.REASON_TOO_CLOSE)
	assert_eq(int(world.get_player_resources(PLAYER).get("food", 0)), food_after, "rejected plant spends nothing")
	# Keep one unit standing inside the walk-through sapling to verify expulsion
	# at maturity.
	var mover: SkirmishUnitEntity = _first_non_worker(world)
	if mover == null:
		mover = worker
	mover.global_position = sapling.global_position
	world.advance(179.9)
	assert_true(sapling.is_sapling(), "still a sapling just before 3:00")
	assert_almost_eq(sapling.get_growth_remaining_seconds(), 0.1, 0.01)
	world.advance(0.2)
	assert_false(sapling.is_sapling(), "matured after 3:00")
	assert_eq(sapling.get_stage(), HarvestState.STAGE_STANDING)
	assert_eq(sapling.get_resource_kind(), &"tree")
	assert_eq(sapling.get_owner_player_id(), 0, "mature planted tree stays neutral")
	assert_eq(sapling.get_remaining(), TreePlantingRules.get_mature_wood_amount(sapling.get_variant()))
	assert_true(sapling.blocks_land_movement(), "mature planted tree blocks movement")
	assert_true(world.is_position_blocked_for_unit(spot.x, spot.z, 0.3), "route/placement sees mature tree")
	assert_eq(world.get_natural_obstacle_count(), obstacles_before + 1, "mature tree registered as natural obstacle")
	var pushed: Vector2 = Vector2(mover.global_position.x - spot.x, mover.global_position.z - spot.z)
	assert_greater(pushed.length(), 0.85, "unit standing inside the sapling is pushed out when it matures")
	# Planted tree is choppable/fellable into a normal neutral log pile.
	var next_spot: Vector3 = _find_plant_spot(world, worker.global_position)
	assert_true(next_spot.is_finite(), "second valid spot exists")
	if next_spot.is_finite():
		var inv: ResourceInventory = _inventory(world)
		assert_not_null(inv, "inventory accessible")
		if inv != null:
			inv.spend_cost({"food": inv.get_amount(&"food")})
			var broke: Dictionary = world.can_plant_sapling(PLAYER, next_spot)
			assert_false(bool(broke.get("ok", true)))
			assert_eq(broke.get("reason", &""), TreePlantingRules.REASON_NOT_ENOUGH_RESOURCES, "food cost enforced")
			world.deposit_resource(PLAYER, &"food", TreePlantingRules.FOOD_COST)
			var second: Dictionary = world.request_plant_sapling(PLAYER, next_spot, [worker.entity_id])
			assert_true(bool(second.get("ok", false)), "planting works after food restored: %s" % str(second))
			assert_true(_advance_until_sapling_count(world, 1), "second sapling planted on worker arrival")
			var second_sapling: ResourceNodeEntity = _find_new_sapling(world, sapling.entity_id)
			assert_not_null(second_sapling, "second sapling exists")
			if second_sapling != null:
				assert_eq(second_sapling.get_owner_player_id(), 0, "second sapling is neutral too")
	# Fell the mature planted tree through the normal harvest work path.
	var felled: Dictionary = sapling.apply_harvest_work(HarvestState.TREE_CHOP_STRIKE_INTERVAL * float(HarvestState.get_tree_chop_hits(sapling.get_variant())))
	assert_true(bool(felled.get("felled", false)), "mature planted tree fells with normal chop hits")
	world.advance(0.1)
	assert_eq(_count_kind(world, &"logs"), 1, "felled planted tree spawns a log pile")
	# Executor path (network command executor) also sends a Worker to plant.
	var exec_spot: Vector3 = _find_plant_spot(world, worker.global_position)
	if exec_spot.is_finite():
		if int(world.get_player_resources(PLAYER).get("food", 0)) < TreePlantingRules.FOOD_COST:
			world.deposit_resource(PLAYER, &"food", TreePlantingRules.FOOD_COST)
		var before_exec: int = _count_kind(world, &"sapling")
		assert_true(
			SkirmishCommandExecutor.execute(
				world, PLAYER, &"plant_sapling",
				{"worker_ids": [worker.entity_id] as Array[int], "position": exec_spot}
			),
			"executor accepts worker plant_sapling order"
		)
		assert_true(_advance_until_sapling_count(world, before_exec + 1), "executor order plants after worker arrival")


func test_network_wire_kind_and_presenter_support_sapling_resource() -> void:
	assert_true(SkirmishWire.RESOURCE_KIND_CODES.has(&"sapling"), "wire carries sapling resource kind")
	assert_true(SkirmishWire.RESOURCE_KIND_CODES.has(&"tree"), "wire still carries mature tree kind")
	var view: NetworkEntityView = NetworkEntityView.create_for_resource(
		{"id": 77, "kind": &"sapling", "x": 1.0, "y": 0.0, "z": 2.0, "remaining": 0, "owner": 0, "carried": false},
		Color.WHITE, true
	)
	add_root_node(view)
	assert_eq(view.resource_kind, &"sapling")
	assert_not_null(view.get_model(), "sapling network view builds a procedural model")
	var hud_entity := NetworkHudEntity.new()
	add_root_node(hud_entity)
	hud_entity.setup_resource({"id": 78, "kind": &"sapling", "remaining": 137, "owner": 0}, 0)
	assert_eq(hud_entity.resource_kind, &"sapling")
	assert_almost_eq(hud_entity.get_growth_remaining_seconds(), 137.0, 0.001, "network sapling record carries remaining growth seconds")
	hud_entity.update_resource({"id": 78, "kind": &"tree", "remaining": 160, "owner": 0}, 160)
	assert_eq(hud_entity.resource_kind, &"tree", "kind updates when sapling matures on the server")
	assert_eq(hud_entity.get_remaining(), 160)


func test_hud_plant_tab_enters_plant_cursor_mode_and_shows_sapling_status() -> void:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load("res://scenes/match/skirmish_match.tscn") as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	var hud: SkirmishHud = match_scene.get_hud()
	var worker: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.call("get_units", PLAYER) as Array:
		if unit.is_worker():
			worker = unit
			break
	assert_not_null(worker, "own worker exists")
	if worker == null:
		return
	match_scene.get_selection().select_only(worker)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(menu.get_tab_ids().has(&"plant"), "worker exposes Plant tab")
	hud.select_command_tab(&"plant")
	await get_scene_tree().process_frame
	assert_true(hud.get_command_menu().get_all_tile_ids().has("order:plant_sapling"), "Plant Sapling tile visible")
	var tile: Dictionary = hud.get_tile_data("order:plant_sapling")
	assert_eq(tile.get("cost", {}), TreePlantingRules.get_cost(), "tile shows food cost")
	assert_true(str(tile.get("tooltip", "")).contains("3:00"), "tooltip explains 3 minute growth")
	assert_true(str(tile.get("tooltip", "")).contains("Worker"), "tooltip explains the Worker walks to plant")
	assert_true(hud.press_plant_sapling_button(), "Plant Sapling tile press accepted")
	var input_controller: SkirmishInputController = match_scene.get_input_controller()
	assert_true(input_controller.is_command_mode(), "plant tile enters cursor mode")
	assert_eq(input_controller.get_command_mode(), &"plant_sapling")
	assert_true(input_controller.get_command_mode_hint().contains("Plant sapling"))
	assert_true(input_controller.get_command_mode_hint().contains("food"))
	# Direct command-input issue sends the Worker to plant at a valid spot.
	var plant_spot: Vector3 = _find_plant_spot(world as SkirmishWorld, (worker.global_position as Vector3))
	var issued: Dictionary = SkirmishCommandInput.new().issue(world as Object, PLAYER, [worker.entity_id], plant_spot)
	assert_false(bool(issued.get("ok", false)), "inactive mode issues nothing")
	var input := SkirmishCommandInput.new()
	input.begin(SkirmishCommandInput.MODE_PLANT_SAPLING)
	assert_true(input.get_hint_text().contains("Plant sapling"))
	var issued_ok: Dictionary = input.issue(world as Object, PLAYER, [worker.entity_id], plant_spot)
	assert_true(bool(issued_ok.get("ok", false)), "plant command mode issues request_plant_sapling: %s" % str(issued_ok))
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_PLANT, "command mode sends the Worker walking")
	assert_true(
		_advance_until_sapling_count(world as SkirmishWorld, 1),
		"worker arrives and plants after command-mode order"
	)
	# Selection card reports sapling growth status.
	var sapling: ResourceNodeEntity = null
	for node: ResourceNodeEntity in (world as SkirmishWorld).get_resource_nodes():
		if node.is_sapling():
			sapling = node
			break
	assert_not_null(sapling, "sapling planted through command input")
	if sapling != null:
		assert_eq(sapling.get_owner_player_id(), 0, "command-mode sapling is neutral")
		match_scene.get_selection().select_only(sapling)
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		var status: String = hud.get_selection_status_text()
		assert_true(status.contains("grows into a tree in"), "selection card shows growth countdown: %s" % status)
		assert_eq(hud.get_selection_title(), sapling.get_display_name())
