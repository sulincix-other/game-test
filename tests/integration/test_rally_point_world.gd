extends "res://tests/framework/test_case.gd"
## Headless integration tests for production-building rally points and
## explicit worker deliveries in the real SkirmishWorld (no match scene/UI).
## Covers validation, land/naval rally resolution, newly trained units walking
## to the rally point, clearing on destruction, and worker delivery requests.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestRallyPointWorld"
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


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _find_open_position(
	world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3
) -> Vector3:
	for ring: int in range(1, 16):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.8 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(player_id, building_id, candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _find_open_ground_near(world: SkirmishWorld, center: Vector3, min_distance: float, max_distance: float) -> Vector3:
	var bounds: Rect2 = world.get_bounds().grow(-1.0)
	for ring: int in range(1, 20):
		var radius: float = lerpf(min_distance, max_distance, float(ring) / 19.0)
		for slot: int in range(16):
			var angle: float = TAU * float(slot) / 16.0
			var x: float = center.x + cos(angle) * radius
			var z: float = center.z + sin(angle) * radius
			if not bounds.has_point(Vector2(x, z)):
				continue
			if world.is_water_position(x, z, 0.3):
				continue
			return Vector3(x, world._ground_height_at(x, z), z)
	return center + Vector3(min_distance, 0.0, 0.0)


func _dock_shore_position(world: SkirmishWorld, angle: float = 0.35) -> Vector3:
	var definition: MapDefinition = world.get_map_definition()
	var shore_radius: float = TerrainShape.water_edge_radius(definition, angle) + 1.9
	return Vector3(
		definition.water_center.x + cos(angle) * shore_radius,
		0.0,
		definition.water_center.y + sin(angle) * shore_radius
	)


func _node_of_kind_near(world: SkirmishWorld, kinds: Array[StringName], from: Vector3) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not kinds.has(node.resource_kind):
			continue
		var distance: float = _planar(node.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _advance_until(world: SkirmishWorld, predicate: Callable, max_steps: int, step: float = 0.1) -> int:
	var steps: int = 0
	while steps < max_steps and not world.is_match_over() and not bool(predicate.call()):
		world.advance(step)
		steps += 1
	return steps


func _force_advance_age(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 4:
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
		_advance_until(world, func() -> bool: return false, int((next_age.advance_time_seconds + 0.2) / 0.1) + 1)


# --- Rally point world API ---------------------------------------------------

func test_rally_point_validation_ground_resolution_and_signals() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	assert_false(world.has_rally_point(camp.entity_id), "no rally point before the first request")
	assert_eq(world.get_rally_point(camp.entity_id), Vector3.INF, "unset rally point reads Vector3.INF")
	var events: Array = []
	world.rally_point_changed.connect(func(building_id: int, point: Vector3) -> void:
		events.append([building_id, point]))
	var first := Vector3(camp.global_position.x + 5.0, 0.0, camp.global_position.z + 3.0)
	var result: Dictionary = world.request_set_rally_point(PLAYER, _ids([camp.entity_id]), first)
	assert_true(bool(result.get("ok", false)), "own constructed Town Center accepts a rally point")
	assert_eq(result.get("reason", &"x"), &"", "success reason is empty")
	assert_eq(result.get("building_ids", []), [camp.entity_id])
	assert_eq(result.get("naval", true), false, "Town Center is a land producer")
	var stored: Vector3 = world.get_rally_point(camp.entity_id)
	assert_true(world.has_rally_point(camp.entity_id))
	assert_almost_eq(stored.x, first.x, 0.001)
	assert_almost_eq(stored.z, first.z, 0.001)
	assert_almost_eq(stored.y, world._ground_height_at(stored.x, stored.z), 0.001, "land rally clamps Y to ground")
	assert_eq(events.size(), 1, "rally_point_changed emitted once")
	assert_eq(events[0], [camp.entity_id, stored])
	assert_true(str(result.get("message", "")).contains("Rally point set"), "success message")

	# Overwrite moves the stored point.
	var second := Vector3(camp.global_position.x - 4.0, 0.0, camp.global_position.z - 2.0)
	result = world.request_set_rally_point(PLAYER, _ids([camp.entity_id]), second)
	assert_true(bool(result.get("ok", false)))
	assert_almost_eq(world.get_rally_point(camp.entity_id).x, second.x, 0.001)
	assert_eq(events.size(), 2)
	stored = world.get_rally_point(camp.entity_id)

	# Failure cases never modify the stored point or emit the signal.
	result = world.request_set_rally_point(PLAYER, [] as Array[int], first)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"no_buildings"])
	result = world.request_set_rally_point(PLAYER, _ids([camp.entity_id]), Vector3(NAN, 0.0, 0.0))
	assert_eq([result.get("ok"), result.get("reason")], [false, &"invalid_position"])
	result = world.request_set_rally_point(PLAYER, _ids([camp.entity_id]), Vector3(999.0, 0.0, 999.0))
	assert_eq([result.get("ok"), result.get("reason")], [false, &"out_of_bounds"])
	assert_true(str(result.get("message", "")).contains("outside"), "out-of-bounds message")
	result = world.request_set_rally_point(PLAYER, _ids([987654]), first)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"invalid_building"])
	result = world.request_set_rally_point(PLAYER, _ids([enemy_camp.entity_id]), first)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_owned"])
	var site: BuildingEntity = world._spawn_building(
		PLAYER, &"building.barracks", _find_open_position(world, PLAYER, &"building.barracks", camp.global_position), false
	)
	assert_not_null(site)
	result = world.request_set_rally_point(PLAYER, _ids([site.entity_id]), first)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_constructed"])
	var tower_pos: Vector3 = _find_open_position(world, PLAYER, &"building.watchtower", camp.global_position)
	var tower: BuildingEntity = world._spawn_building(PLAYER, &"building.watchtower", tower_pos, true)
	assert_not_null(tower)
	result = world.request_set_rally_point(PLAYER, _ids([tower.entity_id]), first)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_production"])
	assert_true(str(result.get("message", "")).contains("does not train units"), "non-production message")
	# Atomic batch: one invalid building rejects the whole selection.
	result = world.request_set_rally_point(PLAYER, _ids([camp.entity_id, tower.entity_id]), first)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_production"])
	assert_eq(world.get_rally_point(camp.entity_id), stored, "failed batch leaves existing rally untouched")
	assert_eq(events.size(), 2, "failed requests emit no signal")

	# Explicit clear.
	world.clear_rally_point(camp.entity_id)
	assert_false(world.has_rally_point(camp.entity_id))
	assert_eq(world.get_rally_point(camp.entity_id), Vector3.INF)
	assert_eq(events.size(), 3)
	assert_eq(events[2], [camp.entity_id, Vector3.INF])
	world.clear_rally_point(camp.entity_id)
	assert_eq(events.size(), 3, "clearing an unset rally point is a silent no-op")


func test_rally_point_sends_newly_trained_land_unit_and_clears_on_destruction() -> void:
	var world: SkirmishWorld = await _create_world()
	world.deposit_resource(PLAYER, &"wood", 600)
	world.deposit_resource(PLAYER, &"stone", 300)
	world.deposit_resource(PLAYER, &"gold", 300)
	world.deposit_resource(PLAYER, &"food", 600)
	var barracks_pos: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", _town_center(world, PLAYER).global_position)
	var barracks: BuildingEntity = world._spawn_building(PLAYER, &"building.barracks", barracks_pos, true)
	assert_not_null(barracks)
	var before_ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		before_ids.append(unit.entity_id)
	# Without a rally point, a trained unit stays idle at its spawn.
	assert_true(bool(world.request_train(PLAYER, barracks.entity_id, &"unit.militia")["ok"]))
	_advance_until(world, func() -> bool: return world.get_units(PLAYER).size() > before_ids.size(), 300)
	var first_unit: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not before_ids.has(unit.entity_id):
			first_unit = unit
	assert_not_null(first_unit, "militia spawned")
	if first_unit == null:
		return
	assert_eq(first_unit.get_task(), &"idle", "no rally point: new unit keeps default idle task")

	# With a rally point, the next trained unit walks to it.
	var rally: Vector3 = _find_open_ground_near(world, barracks.global_position, 6.0, 9.0)
	var set_result: Dictionary = world.request_set_rally_point(PLAYER, _ids([barracks.entity_id]), rally)
	assert_true(bool(set_result.get("ok", false)), "barracks rally accepted")
	var stored: Vector3 = world.get_rally_point(barracks.entity_id)
	assert_true(bool(world.request_train(PLAYER, barracks.entity_id, &"unit.militia")["ok"]))
	_advance_until(world, func() -> bool: return world.get_units(PLAYER).size() > before_ids.size() + 1, 300)
	var rally_unit: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not before_ids.has(unit.entity_id) and unit != first_unit:
			rally_unit = unit
	assert_not_null(rally_unit, "second militia spawned")
	if rally_unit == null:
		return
	assert_eq(rally_unit.get_task(), &"move", "new unit receives a move order to the rally point")
	assert_true(rally_unit.is_moving())
	assert_less_equal(_planar(rally_unit.get_move_target(), stored), 0.01, "move target is the stored rally point")
	assert_almost_eq(rally_unit.get_move_target().y, stored.y, 0.001, "move target keeps ground height")
	var start_gap: float = _planar(rally_unit.global_position, stored)
	assert_greater(start_gap, 1.0, "rally point is away from the spawn spot")
	world.advance(1.0)
	var moved_gap: float = _planar(rally_unit.global_position, stored)
	assert_greater(start_gap - 0.5, moved_gap, "unit walks toward the rally point")
	_advance_until(world, func() -> bool: return rally_unit.get_task() != &"move", 300)
	assert_less_equal(_planar(rally_unit.global_position, stored), 0.5, "unit arrives at the rally point")
	assert_eq(rally_unit.get_task(), &"idle", "unit idles on arrival")

	# Destruction clears the stored rally point and emits the clear signal.
	var events: Array = []
	world.rally_point_changed.connect(func(building_id: int, point: Vector3) -> void:
		events.append([building_id, point]))
	barracks.get_state().apply_damage(barracks.get_max_health())
	assert_false(world.has_rally_point(barracks.entity_id), "destroyed building loses its rally point")
	assert_eq(world.get_rally_point(barracks.entity_id), Vector3.INF)
	assert_eq(events, [[barracks.entity_id, Vector3.INF]], "clear signal emitted on destruction")


func test_naval_rally_point_requires_water_and_sends_new_ship() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	world.deposit_resource(PLAYER, &"wood", 800)
	world.deposit_resource(PLAYER, &"stone", 400)
	world.deposit_resource(PLAYER, &"gold", 800)
	world.deposit_resource(PLAYER, &"food", 800)
	var definition: MapDefinition = world.get_map_definition()
	var dock: BuildingEntity = world._spawn_building(PLAYER, &"building.dock", _dock_shore_position(world), true)
	assert_not_null(dock)
	var land_point: Vector3 = Vector3(definition.spawn_position.x, 0.0, definition.spawn_position.y)
	var result: Dictionary = world.request_set_rally_point(PLAYER, _ids([dock.entity_id]), land_point)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"naval_rally_needs_water"])
	assert_true(str(result.get("message", "")).contains("water"), "naval rejection explains water requirement")
	assert_false(world.has_rally_point(dock.entity_id), "rejected naval rally stores nothing")
	var water_point := Vector3(definition.water_center.x, 0.0, definition.water_center.y)
	result = world.request_set_rally_point(PLAYER, _ids([dock.entity_id]), water_point)
	assert_true(bool(result.get("ok", false)), "dock rally on lake water accepted: %s" % str(result))
	assert_eq(result.get("naval", false), true, "Dock is a naval producer")
	var stored: Vector3 = world.get_rally_point(dock.entity_id)
	assert_almost_eq(stored.x, water_point.x, 0.001)
	assert_almost_eq(stored.z, water_point.z, 0.001)
	assert_almost_eq(stored.y, world.get_water_level(), 0.001, "naval rally clamps Y to the water surface")
	var mixed: Dictionary = world.request_set_rally_point(
		PLAYER, _ids([dock.entity_id, _town_center(world, PLAYER).entity_id]), water_point
	)
	assert_eq([mixed.get("ok"), mixed.get("reason")], [false, &"mixed_producers"])
	var queued: Dictionary = world.request_train(PLAYER, dock.entity_id, &"unit.war_galley")
	assert_true(bool(queued.get("ok", false)), "war galley queued: %s" % str(queued))
	var before_ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		before_ids.append(unit.entity_id)
	_advance_until(world, func() -> bool: return world.get_units(PLAYER).size() > before_ids.size(), 500)
	var galley: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not before_ids.has(unit.entity_id):
			galley = unit
	assert_not_null(galley, "galley spawned")
	if galley == null:
		return
	assert_true(galley.is_naval(), "new unit is a ship")
	assert_eq(galley.get_task(), &"move", "new ship receives a move order to the naval rally point")
	assert_less_equal(_planar(galley.get_move_target(), stored), 0.01, "ship move target is the water rally point")
	assert_almost_eq(galley.get_move_target().y, world.get_water_level(), 0.001)
	var start_gap: float = _planar(galley.global_position, stored)
	world.advance(1.0)
	assert_greater(start_gap - 0.2, _planar(galley.global_position, stored), "ship sails toward the rally point")
	assert_true(
		world.is_naval_water_position(galley.global_position.x, galley.global_position.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.01),
		"ship stays on navigable water while rallying"
	)


# --- Explicit worker delivery world API --------------------------------------

func test_deliver_resources_validation_and_basic_deposit() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var workers: Array[SkirmishUnitEntity] = _workers(world, PLAYER)
	var worker: SkirmishUnitEntity = workers[0]
	var idle_worker: SkirmishUnitEntity = workers[1]
	var anchor: Vector3 = camp.global_position

	# Nothing carried -> sensible error, orders untouched.
	var result: Dictionary = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), camp.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"nothing_carried"])
	assert_eq(result.get("message", ""), "Those Workers are not carrying any resources.")
	assert_eq(worker.get_task(), &"idle", "rejected delivery leaves the worker idle")

	worker.set_carried(&"wood", 7)
	result = world.request_deliver_resources(PLAYER, [] as Array[int], camp.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"no_workers"])
	result = world.request_deliver_resources(PLAYER, _ids([987654]), camp.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"invalid_worker"])
	result = world.request_deliver_resources(PLAYER, _ids([_workers(world, ENEMY)[0].entity_id]), camp.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_owned"])
	var militia: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not unit.is_worker():
			militia = unit
			break
	assert_not_null(militia)
	result = world.request_deliver_resources(PLAYER, _ids([militia.entity_id]), camp.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_worker"])
	result = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), 987654)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"invalid_building"])
	result = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), enemy_camp.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_owned"])
	var site: BuildingEntity = world._spawn_building(
		PLAYER, &"building.barracks", _find_open_position(world, PLAYER, &"building.barracks", anchor), false
	)
	result = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), site.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_constructed"])
	var tower: BuildingEntity = world._spawn_building(
		PLAYER, &"building.watchtower", _find_open_position(world, PLAYER, &"building.watchtower", anchor), true
	)
	result = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), tower.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"not_dropoff"])
	var dock: BuildingEntity = world._spawn_building(
		PLAYER, &"building.dock", _dock_shore_position(world), true
	)
	assert_not_null(dock, "dock fixture spawned")
	result = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), dock.entity_id)
	assert_eq([result.get("ok"), result.get("reason")], [false, &"incompatible_cargo"])
	assert_eq(result.get("message", ""), "Dock does not accept wood.")
	assert_eq(worker.get_task(), &"idle", "rejected delivery does not re-task the worker")
	assert_eq(worker.get_carried_amount(), 7, "rejected delivery keeps the cargo")

	# Valid delivery: only the carrying worker is commanded; the empty one stays.
	var wood_before: int = int(world.get_player_resources(PLAYER)["wood"])
	result = world.request_deliver_resources(PLAYER, _ids([worker.entity_id, idle_worker.entity_id]), camp.entity_id)
	assert_true(bool(result.get("ok", false)), "delivery accepted: %s" % str(result))
	assert_eq(result.get("reason", &"x"), &"")
	assert_eq(result.get("message", ""), "Workers delivering 7 wood to Town Center.")
	assert_eq(result.get("worker_ids", []), [worker.entity_id], "only carrying workers are commanded")
	assert_eq(result.get("cargo", {}), {&"wood": 7})
	assert_eq(result.get("dropoff_id", 0), camp.entity_id)
	assert_eq(result.get("delivered", -1), 0, "deposit happens on arrival, not at request time")
	assert_eq(worker.get_task(), &"deliver", "carrying worker switches to deliver")
	assert_eq(worker.get_dropoff_id(), camp.entity_id, "worker targets the chosen drop-off")
	assert_eq(worker.get_carried_amount(), 7, "cargo stays carried until arrival")
	assert_eq(idle_worker.get_task(), &"idle", "non-carrying worker is left untouched")
	_advance_until(world, func() -> bool: return worker.get_carried_amount() == 0, 400)
	assert_eq(worker.get_carried_amount(), 0, "cargo unloaded on arrival")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), wood_before + 7, "wood banked once")
	assert_eq(worker.get_task(), &"idle", "worker without a previous job idles after unloading")


func test_deliver_resources_resumes_gather_and_build_and_accepts_food_at_dock() -> void:
	var world: SkirmishWorld = await _create_world()
	world.deposit_resource(PLAYER, &"wood", 600)
	world.deposit_resource(PLAYER, &"stone", 600)
	world.deposit_resource(PLAYER, &"gold", 600)
	world.deposit_resource(PLAYER, &"food", 600)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var workers: Array[SkirmishUnitEntity] = _workers(world, PLAYER)
	var worker: SkirmishUnitEntity = workers[0]
	var node: ResourceNodeEntity = _node_of_kind_near(world, [&"wood", &"stone", &"gold"], camp.global_position)
	assert_not_null(node, "a mine/wood node exists near the camp")
	if node == null:
		return
	worker.global_position = node.global_position + Vector3(1.0, 0.0, 0.4)
	world.snap_unit_to_ground(worker)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), node.entity_id))
	_advance_until(world, func() -> bool: return worker.get_carried_amount() >= 4, 400)
	var carried_kind: StringName = worker.get_carried_kind()
	var carried: int = worker.get_carried_amount()
	assert_greater(float(carried), 3.0, "worker gathered cargo before the manual delivery")
	assert_eq(worker.get_task(), &"gather", "worker is still gathering when redirected")
	# Spawn a nearer drop-off so the explicit target cannot be confused with the nearest one.
	var camp_spot: Vector3 = _find_open_position(world, PLAYER, &"building.resource_camp", node.global_position)
	var near_camp: BuildingEntity = world._spawn_building(PLAYER, &"building.resource_camp", camp_spot, true)
	assert_not_null(near_camp)
	assert_not_null(near_camp, "second drop-off fixture spawned near the node")
	var before: int = int(world.get_player_resources(PLAYER)[carried_kind])
	var result: Dictionary = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), camp.entity_id)
	assert_true(bool(result.get("ok", false)), "manual delivery to the far Town Center accepted: %s" % str(result))
	assert_eq(worker.get_dropoff_id(), camp.entity_id, "explicit drop-off overrides the nearest one")
	_advance_until(world, func() -> bool: return worker.get_carried_amount() == 0, 500)
	assert_eq(
		int(world.get_player_resources(PLAYER)[carried_kind]), before + carried,
		"cargo banked at the chosen drop-off on arrival"
	)
	assert_eq(worker.get_task(), &"gather", "worker resumes gathering after unloading")
	assert_eq(worker.get_task_target_id(), node.entity_id, "resumed gather targets the same node")

	# Delivery to a Dock from a worker carrying food is accepted.
	worker.order_stop()
	worker.set_carried(&"food", 5)
	var dock: BuildingEntity = world._spawn_building(
		PLAYER, &"building.dock", _dock_shore_position(world, 1.1), true
	)
	assert_not_null(dock, "dock fixture spawned")
	var food_before: int = int(world.get_player_resources(PLAYER)["food"])
	result = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), dock.entity_id)
	assert_true(bool(result.get("ok", false)), "food cargo accepted by the Dock")
	assert_eq(result.get("message", ""), "Workers delivering 5 food to Dock.")
	_advance_until(world, func() -> bool: return worker.get_carried_amount() == 0, 500)
	assert_eq(int(world.get_player_resources(PLAYER)["food"]), food_before + 5, "food banked at the Dock")

	# A worker interrupted while building resumes construction after unloading.
	worker.set_carried(&"stone", 4)
	var build_site: BuildingEntity = world._spawn_building(
		PLAYER, &"building.barracks", _find_open_position(world, PLAYER, &"building.barracks", camp.global_position), false
	)
	worker.global_position = build_site.global_position + Vector3(2.6, 0.0, 0.0)
	world.snap_unit_to_ground(worker)
	assert_true(world.request_assign_build(PLAYER, _ids([worker.entity_id]), build_site.entity_id))
	assert_eq(worker.get_task(), &"build")
	var stone_before: int = int(world.get_player_resources(PLAYER)["stone"])
	result = world.request_deliver_resources(PLAYER, _ids([worker.entity_id]), camp.entity_id)
	assert_true(bool(result.get("ok", false)), "builder with cargo can be sent to deliver")
	_advance_until(world, func() -> bool: return worker.get_carried_amount() == 0, 500)
	assert_eq(int(world.get_player_resources(PLAYER)["stone"]), stone_before + 4, "stone banked")
	assert_eq(worker.get_task(), &"build", "builder resumes construction after unloading")
	assert_eq(worker.get_task_target_id(), build_site.entity_id, "resumed build targets the same site")
