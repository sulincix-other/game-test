extends "res://tests/framework/test_case.gd"
## Integration tests for player-ordered livestock control: moving owned sheep
## (server-authoritative drive orders), stop, validation/feedback, selection
## and input-controller routing.

const PLAYER: int = 1
const ENEMY: int = 2


class GroundInputController extends SkirmishInputController:
	var next_target: Variant = null
	var ground_hit: bool = true
	var ground_point: Vector3 = Vector3.ZERO

	func pick_entity(_screen_position: Vector2) -> Variant:
		return next_target

	func _pick_ground(_screen_position: Vector2) -> Dictionary:
		return {"hit": ground_hit, "position": ground_point}


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestLivestockControlWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _find_arena(world: SkirmishWorld, half: float = 6.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + half
	while z <= bounds.end.y - half:
		var x: float = bounds.position.x + half
		while x <= bounds.end.x - half:
			if _arena_is_clear(world, x, z, half):
				return Vector3(x, world._ground_height_at(x, z), z)
			x += 1.0
		z += 1.0
	return Vector3(INF, 0.0, 0.0)


func _arena_is_clear(world: SkirmishWorld, cx: float, cz: float, half: float) -> bool:
	var dx: float = -half
	while dx <= half:
		var dz: float = -half
		while dz <= half:
			if world.is_position_blocked_for_unit(cx + dx, cz + dz, 0.45, &"land"):
				return false
			dz += 1.0
		dx += 1.0
	for player_id: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(player_id):
			if Vector2(building.global_position.x - cx, building.global_position.z - cz).length() < half + 4.0:
				return false
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if Vector2(unit.global_position.x - cx, unit.global_position.z - cz).length() < half + 2.0:
				return false
	return true


func _spawn_sheep(world: SkirmishWorld, pos: Vector3, owner_id: int = PLAYER) -> ResourceNodeEntity:
	var sheep: ResourceNodeEntity = world._spawn_resource_node(
		&"sheep", 110, Vector2(pos.x, pos.z)
	)
	sheep.set_owner_player_id(owner_id)
	return sheep


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		world.advance(minf(step, remaining))
		remaining -= step


func _advance_until_sheep_settled(
	world: SkirmishWorld, sheep: ResourceNodeEntity, max_seconds: float
) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds:
		world.advance(0.1)
		elapsed += 0.1
		if not world.is_livestock_moving(sheep.entity_id):
			return true
	return not world.is_livestock_moving(sheep.entity_id)


func test_owned_sheep_moves_to_target_and_settles_without_stalling() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-3.0, 0.0, 0.0))
	var start: Vector3 = sheep.global_position
	var target: Vector3 = arena + Vector3(3.0, 0.0, 0.0)
	assert_true(world.request_move_livestock(PLAYER, _ids([sheep.entity_id]), target))
	assert_true(world.is_livestock_moving(sheep.entity_id), "drive order active after command")
	var travelled: float = 0.0
	var previous: Vector3 = sheep.global_position
	for _step: int in range(80):
		world.advance(0.1)
		travelled += _planar(sheep.global_position, previous)
		previous = sheep.global_position
		if not world.is_livestock_moving(sheep.entity_id):
			break
	assert_false(world.is_livestock_moving(sheep.entity_id), "sheep finishes drive to target")
	assert_less_equal(_planar(sheep.global_position, target), 0.45, "sheep settles near ordered target")
	assert_greater(travelled, 4.0, "sheep visibly walks across the arena")
	assert_true(sheep.get_home_position().distance_to(sheep.global_position) < 0.05,
		"arrival becomes the new grazing home")
	assert_eq(sheep.get_owner_player_id(), PLAYER, "driving never changes owner")
	assert_false(world.is_position_blocked_for_unit(
		sheep.global_position.x, sheep.global_position.z, 0.3, &"land"),
		"sheep settles on walkable ground")
	# After arrival the sheep resumes its normal wander/graze behaviour.
	_advance(world, 2.0)
	assert_less_equal(_planar(sheep.global_position, target), 3.0, "settled sheep stays near new home")
	assert_greater(_planar(sheep.global_position, start), 3.0, "sheep did not return to old spot")


func test_multiple_sheep_keep_spacing_and_reach_formation_slots() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var first: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-3.5, 0.0, -0.4))
	var second: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-3.5, 0.0, 0.4))
	var target: Vector3 = arena + Vector3(2.5, 0.0, 0.0)
	assert_true(world.request_move_livestock(PLAYER, _ids([first.entity_id, second.entity_id]), target))
	var min_spacing: float = INF
	for _step: int in range(90):
		world.advance(0.1)
		min_spacing = minf(min_spacing, _planar(first.global_position, second.global_position))
		if not world.is_livestock_moving(first.entity_id) and not world.is_livestock_moving(second.entity_id):
			break
	assert_false(world.is_livestock_moving(first.entity_id), "first sheep arrived")
	assert_false(world.is_livestock_moving(second.entity_id), "second sheep arrived")
	assert_greater(min_spacing, 0.35, "driven sheep separate instead of stacking")
	assert_less_equal(_planar(first.global_position, target), 1.8, "first sheep near target")
	assert_less_equal(_planar(second.global_position, target), 1.8, "second sheep near target")
	assert_greater(_planar(first.global_position, second.global_position), 0.5,
		"arrived sheep occupy distinct slots")


func test_request_move_livestock_validation_and_feedback() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	var neutral: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-2.0, 0.0, 0.0), 0)
	var enemy: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-2.0, 0.0, 2.0), ENEMY)
	var own: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-2.0, 0.0, 4.0), PLAYER)
	var tree: ResourceNodeEntity = world._spawn_resource_node(&"tree", 100, Vector2(arena.x - 2.0, arena.z + 6.0), &"pine")
	var target: Vector3 = arena + Vector3(2.0, 0.0, 0.0)
	# Neutral and enemy sheep cannot be ordered.
	assert_false(world.request_move_livestock(PLAYER, _ids([neutral.entity_id]), target))
	assert_true(feed.has([PLAYER, "You can only move sheep your nation owns.", true]),
		"neutral sheep rejection feedback")
	feed.clear()
	assert_false(world.request_move_livestock(PLAYER, _ids([enemy.entity_id]), target))
	assert_true(feed.has([PLAYER, "You can only move sheep your nation owns.", true]),
		"enemy sheep rejection feedback")
	# Mixed selection containing any foreign sheep is rejected atomically.
	feed.clear()
	assert_false(world.request_move_livestock(
		PLAYER, _ids([own.entity_id, enemy.entity_id]), target))
	assert_false(world.is_livestock_moving(own.entity_id), "own sheep receives no partial order")
	# Non-sheep, empty list, NaN and out-of-bounds destinations are rejected.
	assert_false(world.request_move_livestock(PLAYER, _ids([tree.entity_id]), target))
	assert_false(world.request_move_livestock(PLAYER, [], target))
	assert_false(world.request_move_livestock(PLAYER, _ids([own.entity_id]), Vector3(NAN, 0.0, 0.0)))
	feed.clear()
	assert_false(world.request_move_livestock(
		PLAYER, _ids([own.entity_id]), Vector3(9999.0, 0.0, 9999.0)))
	assert_true(feed.has([PLAYER, "Move destination is outside the battlefield.", true]),
		"out-of-bounds destination feedback")
	# Carried sheep and carcasses cannot be driven.
	var carrier_worker: SkirmishUnitEntity = _first_worker(world, PLAYER)
	carrier_worker.global_position = own.global_position + Vector3(1.5, 0.0, 0.0)
	world.snap_unit_to_ground(carrier_worker)
	assert_true(world.request_carry_sheep(PLAYER, _ids([carrier_worker.entity_id]), own.entity_id))
	var carried: bool = false
	for _step: int in range(80):
		world.advance(0.1)
		if world.is_sheep_carried(own.entity_id):
			carried = true
			break
	assert_true(carried, "worker picked up the sheep")
	assert_false(world.request_move_livestock(PLAYER, _ids([own.entity_id]), target),
		"carried sheep cannot be driven")
	world.request_stop(PLAYER, _ids([carrier_worker.entity_id]))
	assert_true(own.is_carried() == false or own.get_carrier() != null, "stop drops the carried sheep")
	var carcass: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-2.0, 0.0, -2.0), PLAYER)
	world._apply_damage_to_entity(carcass, 9999.0, null)
	assert_eq(carcass.get_stage(), ResourceNodeEntity.STAGE_CARCASS)
	assert_false(world.request_move_livestock(PLAYER, _ids([carcass.entity_id]), target),
		"carcass cannot be driven")
	# Wrong player cannot move our sheep.
	assert_false(world.request_move_livestock(ENEMY, _ids([own.entity_id]), target))


func test_destination_inside_obstacle_or_water_resolves_to_walkable_edge() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var stone: ResourceNodeEntity = world._spawn_resource_node(
		&"stone", 300, Vector2(arena.x + 2.0, arena.z), &""
	)
	var sheep: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-3.0, 0.0, 0.0))
	assert_true(world.request_move_livestock(
		PLAYER, _ids([sheep.entity_id]), stone.global_position))
	assert_true(_advance_until_sheep_settled(world, sheep, 8.0), "sheep settles outside stone")
	assert_false(world.is_position_blocked_for_unit(
		sheep.global_position.x, sheep.global_position.z, 0.3, &"land"),
		"resolved sheep position is walkable")
	assert_greater(_planar(sheep.global_position, stone.global_position),
		stone.get_blocking_radius() + 0.25, "sheep stops at the stone edge")
	# Lake center resolves to a dry shore point.
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition)
	if definition != null and definition.water_radius > 0.0:
		var lake_center := Vector2(definition.water_center.x, definition.water_center.y)
		sheep.global_position = Vector3(lake_center.x, 0.0, lake_center.y)
		sheep.set_owner_player_id(PLAYER)
		var shore: Vector3 = world.resolve_land_move_destination(
			Vector3(lake_center.x, 0.0, lake_center.y), 0.35
		)
		assert_false(world.is_water_position(shore.x, shore.z, 0.0), "resolved shore is dry")
		sheep.global_position = Vector3(shore.x, world._ground_height_at(shore.x, shore.z), shore.z)
		sheep.set_home_position(sheep.global_position)
		assert_true(world.request_move_livestock(
			PLAYER, _ids([sheep.entity_id]), Vector3(lake_center.x, 0.0, lake_center.y)))
		assert_true(_advance_until_sheep_settled(world, sheep, 8.0), "lake destination settles")
		assert_false(world.is_water_position(sheep.global_position.x, sheep.global_position.z, 0.0),
			"sheep never settles inside water")


func test_request_stop_livestock_stops_only_owned_sheep() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	var own: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-3.0, 0.0, 0.0), PLAYER)
	var enemy: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-3.0, 0.0, 2.0), ENEMY)
	var target: Vector3 = arena + Vector3(4.0, 0.0, 0.0)
	assert_true(world.request_move_livestock(PLAYER, _ids([own.entity_id]), target))
	_advance(world, 0.4)
	var mid: Vector3 = own.global_position
	assert_true(world.is_livestock_moving(own.entity_id))
	assert_false(world.request_stop_livestock(PLAYER, _ids([enemy.entity_id])),
		"foreign sheep stop rejected")
	assert_true(feed.has([PLAYER, "You can only move sheep your nation owns.", true]))
	assert_true(world.request_stop_livestock(PLAYER, _ids([own.entity_id])), "own sheep stops")
	assert_false(world.is_livestock_moving(own.entity_id), "stop clears drive order")
	_advance(world, 1.5)
	assert_less_equal(_planar(own.global_position, mid), 2.5, "stopped sheep grazes near stop point")
	assert_true(own.get_home_position().distance_to(mid) < 1.5, "stop point becomes grazing home")
	assert_false(world.request_stop_livestock(PLAYER, []), "empty stop list rejected")


func test_selection_and_input_routing_move_and_stop_own_sheep() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var own: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-2.0, 0.0, 0.0), PLAYER)
	var enemy: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-2.0, 0.0, 2.0), ENEMY)
	var neutral: ResourceNodeEntity = _spawn_sheep(world, arena + Vector3(-2.0, 0.0, 4.0), 0)
	var selection := SkirmishSelection.new()
	add_root_node(selection)
	selection.set_visibility_context(world, PLAYER)
	selection.select_only(own)
	assert_eq(selection.get_owned_sheep_ids(PLAYER), [own.entity_id], "own sheep selected")
	assert_true(selection.get_owned_sheep_ids(ENEMY).is_empty(), "not owned by enemy")
	selection.select_only(enemy)
	assert_true(selection.get_owned_sheep_ids(PLAYER).is_empty(), "enemy sheep is not own sheep")
	selection.select_only(neutral)
	assert_true(selection.get_owned_sheep_ids(PLAYER).is_empty(), "neutral sheep is not own sheep")
	selection.select_many([own, enemy, neutral])
	assert_eq(selection.get_owned_sheep_ids(PLAYER), [own.entity_id],
		"box selection filters to own sheep only")
	var controller := GroundInputController.new()
	add_root_node(controller)
	controller.configure(world, null, null, null, selection, null, PLAYER)
	var feed: Array = []
	controller.feedback.connect(func(message: String, is_error: bool) -> void:
		feed.append([message, is_error]))
	var destination: Vector3 = arena + Vector3(3.0, 0.0, 0.0)
	controller.ground_point = destination
	controller.handle_command(Vector2.ZERO)
	assert_true(world.is_livestock_moving(own.entity_id), "right-click ground drives selected own sheep")
	assert_false(world.is_livestock_moving(enemy.entity_id), "enemy sheep in selection ignored")
	controller.handle_stop()
	assert_false(world.is_livestock_moving(own.entity_id), "stop hotkey stops selected sheep")
	assert_true(feed.has(["Moving sheep.", false]), "sheep-only move feedback")
	assert_eq(feed[feed.size() - 1], ["Units stopped.", false], "stop feedback")
	# Mixed selection of unit + sheep moves both.
	selection.select_only(own)
	var worker: SkirmishUnitEntity = _first_worker(world, PLAYER)
	selection.toggle(worker)
	controller.ground_point = destination
	controller.handle_command(Vector2.ZERO)
	assert_true(world.is_livestock_moving(own.entity_id), "mixed selection drives sheep")
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_MOVE, "mixed selection moves unit too")
	# Without a ground hit and no entity target the command is rejected with feedback.
	selection.select_only(own)
	feed.clear()
	controller.ground_hit = false
	controller.next_target = null
	controller.handle_command(Vector2.ZERO)
	assert_true(feed.has(["Cannot move there.", true]), "missing ground point feedback")


func _first_worker(world: SkirmishWorld, player_id: int) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			return unit
	return null
