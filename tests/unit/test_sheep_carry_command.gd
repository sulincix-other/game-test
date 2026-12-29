extends "res://tests/framework/test_case.gd"
## Explicit "Carry Sheep" worker command (C key / HUD tile target mode) and the
## no-manual-livestock-movement policy: server carry flow end-to-end, sheep
## move/stop rejection (world + network codec), input target mode routing,
## cursor rules and mirrored network intents.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_world() -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "SheepCarryTestWorld"
	add_root_node(world)
	world.configure(map, {}, {"auto_attack_enabled": false, "fog_of_war_enabled": false})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _find_open_spot(world: SkirmishWorld, clearance: float = 4.0) -> Vector3:
	for ring: int in range(0, 40):
		var radius: float = float(ring) * 1.5
		for step: int in range(0, 32):
			var angle: float = TAU * float(step) / 32.0
			var x: float = cos(angle) * radius
			var z: float = sin(angle) * radius
			var clear: bool = true
			for probe: Vector2 in [Vector2.ZERO, Vector2(6.0, 0.0), Vector2(14.0, 0.0), Vector2(0.0, 4.0)]:
				if world.is_position_blocked_for_unit(x + probe.x, z + probe.y, clearance, &"land"):
					clear = false
					break
				if not world._is_resource_position_dry(x + probe.x, z + probe.y):
					clear = false
					break
			if not clear:
				continue
			var bounds: Rect2 = world.get_bounds().grow(-20.0)
			if not bounds.has_point(Vector2(x, z)):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func _setup_worker_and_sheep(world: SkirmishWorld) -> Dictionary:
	var spot: Vector3 = _find_open_spot(world)
	assert_true(spot.is_finite(), "found open dry spot")
	var sheep: ResourceNodeEntity = world._spawn_resource_node(&"sheep", 110, Vector2(spot.x + 6.0, spot.z))
	var worker: SkirmishUnitEntity = world._spawn_unit(1, &"unit.worker", spot)
	assert_not_null(sheep, "sheep spawned")
	assert_not_null(worker, "worker spawned")
	return {"sheep": sheep, "worker": worker, "spot": spot}


func _advance(world: SkirmishWorld, ticks: int, until: Callable = Callable()) -> void:
	for _index: int in range(ticks):
		world.advance(0.1)
		if until.is_valid() and bool(until.call()):
			return


func test_worker_carries_sheep_and_drops_it_at_move_destination() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var setup: Dictionary = _setup_worker_and_sheep(world)
	var sheep: ResourceNodeEntity = setup["sheep"] as ResourceNodeEntity
	var worker: SkirmishUnitEntity = setup["worker"] as SkirmishUnitEntity
	var spot: Vector3 = setup["spot"] as Vector3
	var worker_ids: Array[int] = [worker.entity_id]
	assert_false(world.request_carry_sheep(2, worker_ids, sheep.entity_id), "foreign player cannot use my worker")
	assert_true(world.request_carry_sheep(1, worker_ids, sheep.entity_id), "carry order accepted")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_CARRY, "worker enters carry task")
	assert_false(world.request_carry_sheep(1, worker_ids, sheep.entity_id), "duplicate carry order on same sheep rejected")
	_advance(world, 120, func() -> bool: return world.is_sheep_carried(sheep.entity_id))
	assert_true(world.is_sheep_carried(sheep.entity_id), "worker picked the sheep up")
	assert_eq(world.get_carrying_worker_id(sheep.entity_id), worker.entity_id, "carrier recorded")
	assert_eq(world.get_livestock_owner(sheep.entity_id), 1, "carried neutral sheep is claimed by the carrier")
	assert_true(worker.is_carrying_sheep(), "worker reports a carried sheep")
	var destination := Vector3(spot.x + 14.0, 0.0, spot.z)
	destination.y = world.get_land_ground_y(destination.x, destination.z)
	var move_ids: Array[int] = [worker.entity_id]
	assert_true(world.request_move(1, move_ids, destination), "carrier accepts a move order")
	world.advance(0.1)
	assert_true(world.is_sheep_carried(sheep.entity_id), "sheep stays on the shoulder while walking")
	assert_true(
		Vector2(sheep.global_position.x, sheep.global_position.z).distance_to(
			Vector2(worker.global_position.x, worker.global_position.z)
		) < 0.05,
		"carried sheep follows the worker"
	)
	_advance(world, 200, func() -> bool: return not world.is_sheep_carried(sheep.entity_id))
	assert_false(world.is_sheep_carried(sheep.entity_id), "sheep set down on arrival")
	assert_false(worker.is_carrying_sheep(), "worker hands are free again")
	assert_true(sheep.is_live_animal(), "sheep is still alive (carried, not slaughtered)")
	assert_true(
		Vector2(sheep.global_position.x, sheep.global_position.z).distance_to(Vector2(destination.x, destination.z)) < 3.0,
		"sheep dropped near the move destination"
	)
	assert_eq(world.get_livestock_owner(sheep.entity_id), 1, "dropped sheep stays owned")


func test_players_cannot_move_or_stop_sheep_directly() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var setup: Dictionary = _setup_worker_and_sheep(world)
	var sheep: ResourceNodeEntity = setup["sheep"] as ResourceNodeEntity
	var spot: Vector3 = setup["spot"] as Vector3
	world._wildlife._apply_livestock_owner(sheep, 1)
	assert_eq(world.get_livestock_owner(sheep.entity_id), 1, "sheep owned by player 1")
	var before: Vector3 = sheep.global_position
	var sheep_ids: Array[int] = [sheep.entity_id]
	assert_false(world.request_move_livestock(1, sheep_ids, spot + Vector3(10.0, 0.0, 0.0)), "owned sheep move rejected")
	assert_false(world.request_stop_livestock(1, sheep_ids), "owned sheep stop rejected")
	assert_false(world.is_livestock_moving(sheep.entity_id), "no drive order created")
	assert_false(world.request_move(1, sheep_ids, spot + Vector3(10.0, 0.0, 0.0)), "unit move API ignores sheep ids")
	_advance(world, 10)
	assert_true(
		Vector2(sheep.global_position.x, sheep.global_position.z).distance_to(Vector2(before.x, before.z)) < 2.5,
		"sheep only grazes in place"
	)


func test_network_codec_rejects_livestock_move_and_accepts_carry() -> void:
	var move_request: Dictionary = {
		"request_id": 3, "action": &"move_livestock", "sheep_ids": [5], "destination": Vector3(1.0, 0.0, 1.0),
	}
	assert_true(SkirmishCommandCodec.sanitize(move_request).is_empty(), "move_livestock is not a network action")
	var stop_request: Dictionary = {"request_id": 4, "action": &"stop_livestock", "sheep_ids": [5]}
	assert_true(SkirmishCommandCodec.sanitize(stop_request).is_empty(), "stop_livestock is not a network action")
	var carry: Dictionary = SkirmishCommandCodec.sanitize({
		"request_id": 5, "action": &"carry_sheep", "worker_ids": [10], "sheep_entity_id": 30,
	})
	assert_eq(carry.get("action"), &"carry_sheep", "carry_sheep stays allowlisted")
	assert_true(SkirmishCommandCodec.sanitize({
		"request_id": 6, "action": &"carry_sheep", "worker_ids": [], "sheep_entity_id": 30,
	}).is_empty(), "carry without workers rejected")


func test_network_intents_right_click_sheep_slaughters_and_sheep_selection_has_no_orders() -> void:
	var mirror := NetworkMatchMirror.new()
	mirror.configure({"room_id": "r1"}, 1, 1)
	var players: Dictionary = {
		1: SkirmishSnapshot.make_player_entry(0, 0, 0, 0, &"age.outpost", 0, false),
	}
	var entities: Array = [{
		"id": 10, "kind": &"unit", "owner": 1, "def_id": &"unit.worker",
		"x": 0.0, "y": 0.0, "z": 0.0, "health": 45.0, "max_health": 45.0,
		"state": &"idle", "construction": 1.0,
	}]
	mirror.apply_snapshot(SkirmishSnapshot.build(1, 1, 1.0, players, entities, 0, 0))
	var sheep_target: Dictionary = {
		"type": NetworkMatchIntents.TARGET_RESOURCE, "id": 30, "resource_kind": &"sheep",
		"position": Vector3(2.0, 0.0, 0.0),
	}
	var intent: Dictionary = NetworkMatchIntents.context_right_click(mirror, [10], [], sheep_target, false)
	assert_eq(intent.get("action"), &"gather", "plain right-click on a sheep slaughters (gather)")
	var carry: Dictionary = NetworkMatchIntents.build_carry_sheep([10], 30)
	assert_false(NetworkMatchIntents.to_request(carry, 7).is_empty(), "explicit carry intent passes codec")
	var ground: Dictionary = NetworkMatchIntents.describe_ground_target(Vector3(4.0, 0.0, 4.0))
	assert_true(
		NetworkMatchIntents.context_right_click(mirror, [], [30], ground, false).is_empty(),
		"sheep-only selection produces no movement intent"
	)


func test_carry_command_mode_hint_cursor_and_key_binding() -> void:
	assert_true(SkirmishCommandInput.MODES.has(SkirmishCommandInput.MODE_CARRY_SHEEP), "carry mode registered")
	var hint: String = SkirmishCommandInput.hint_for(SkirmishCommandInput.MODE_CARRY_SHEEP)
	assert_true(hint.contains("sheep"), "hint names sheep")
	assert_true(hint.contains("Esc"), "hint explains cancel")
	var context := SkirmishCursorRules.CursorContext.new()
	context.commands_enabled = true
	context.own_unit_count = 1
	context.own_worker_count = 1
	context.hover_kind = SkirmishCursorRules.KIND_RESOURCE_NODE
	context.hover_visible = true
	context.hover_resource_kind = &"sheep"
	context.hover_resource_gatherable = true
	context.hover_resource_live_sheep = true
	assert_eq(SkirmishCursorRules.resolve(context), SkirmishCursorRules.CURSOR_GATHER_FOOD, "plain hover over sheep = slaughter cursor")
	context.command_mode = SkirmishCommandInput.MODE_CARRY_SHEEP
	assert_eq(SkirmishCursorRules.resolve(context), SkirmishCursorRules.CURSOR_CARRY, "carry mode over sheep = carry cursor")
	context.hover_resource_live_sheep = false
	context.hover_kind = &""
	assert_eq(SkirmishCursorRules.resolve(context), SkirmishCursorRules.CURSOR_INVALID, "carry mode over ground = invalid")
	assert_true(InputMap.has_action(&"carry_sheep"), "carry_sheep input action exists")
	var has_c: bool = false
	for event: InputEvent in InputMap.action_get_events(&"carry_sheep"):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_C:
			has_c = true
	assert_true(has_c, "carry_sheep defaults to C")
	assert_true(KeyBindingService.has_action(&"carry_sheep"), "carry_sheep is rebindable")
	for action: StringName in KeyBindingService.get_actions():
		if action == &"carry_sheep" or not InputMap.has_action(action):
			continue
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventKey:
				assert_false((event as InputEventKey).physical_keycode == KEY_C, "no other managed action uses C (%s)" % action)
