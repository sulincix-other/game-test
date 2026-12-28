extends "res://tests/framework/test_case.gd"
## Headless integration tests for docks, ships, water movement, naval combat
## and fishing boats driven through the SkirmishWorld public API.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestSkirmishNaval"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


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
		assert_true(bool(result.get("ok", false)), "force age advance: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)


func _deposit(world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int, food: int) -> void:
	world.deposit_resource(player_id, &"wood", wood)
	world.deposit_resource(player_id, &"stone", stone)
	world.deposit_resource(player_id, &"gold", gold)
	world.deposit_resource(player_id, &"food", food)


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _segment_dry(world: SkirmishWorld, from: Vector3, to: Vector3) -> bool:
	var delta := Vector2(to.x - from.x, to.z - from.z)
	var distance: float = delta.length()
	var steps: int = maxi(int(ceil(distance / 0.3)), 1)
	for index: int in range(steps + 1):
		var point: Vector2 = Vector2(from.x, from.z) + delta * (float(index) / float(steps))
		if world.is_water_position(point.x, point.y, -0.25):
			return false
	return true


func _find_dock_position(world: SkirmishWorld, player_id: int, avoid: Array[Vector3] = []) -> Vector3:
	var definition: MapDefinition = world.get_map_definition()
	if definition == null:
		return Vector3(INF, 0.0, 0.0)
	var workers: Array[SkirmishUnitEntity] = _workers(world, player_id)
	var origin: Vector3 = workers[0].global_position if not workers.is_empty() else world.get_building_by_id(0).global_position
	PrerequisiteFixture.ensure_prerequisites(world, player_id, &"building.dock", origin)
	for offset: float in [1.5, 1.9, 2.3, 2.7]:
		for step: int in range(48):
			var angle: float = TAU * float(step) / 48.0
			var radius: float = TerrainShape.water_edge_radius(definition, angle) + offset
			var candidate := Vector3(
				definition.water_center.x + cos(angle) * radius,
				0.0,
				definition.water_center.y + sin(angle) * radius
			)
			var too_close: bool = false
			for other: Vector3 in avoid:
				if _planar(candidate, other) < 4.2:
					too_close = true
					break
			if too_close:
				continue
			if not _segment_dry(world, origin, candidate):
				continue
			var check: Dictionary = world.can_place_building(player_id, &"building.dock", candidate, false)
			if bool(check.get("ok", false)):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _complete_building(
	world: SkirmishWorld,
	player_id: int,
	building_id: StringName,
	position: Vector3
) -> BuildingEntity:
	var worker_ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		worker_ids.append(worker.entity_id)
	var result: Dictionary = world.request_build(player_id, worker_ids, building_id, position)
	assert_true(bool(result.get("ok", false)), "request_build %s: %s" % [String(building_id), str(result.get("reason", &""))])
	if not bool(result.get("ok", false)):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1600:
		world.advance(0.1)
		guard += 1
	assert_true(building != null and building.is_constructed(), "building completes")
	return building


func _build_dock(world: SkirmishWorld, player_id: int, avoid: Array[Vector3] = []) -> BuildingEntity:
	var position: Vector3 = _find_dock_position(world, player_id, avoid)
	assert_true(is_finite(position.x), "dock shoreline position found")
	if not is_finite(position.x):
		return null
	return _complete_building(world, player_id, &"building.dock", position)


func _wait_for_ship(world: SkirmishWorld, player_id: int, unit_id: StringName, timeout: float = 40.0) -> SkirmishUnitEntity:
	var elapsed: float = 0.0
	while elapsed < timeout and not world.is_match_over():
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if unit.definition != null and unit.definition.unit_id == unit_id:
				return unit
		world.advance(0.1)
		elapsed += 0.1
	return null


func _spawn_ship(world: SkirmishWorld, player_id: int, unit_id: StringName, position: Vector3) -> SkirmishUnitEntity:
	var ship: SkirmishUnitEntity = world._spawn_unit(player_id, unit_id, position) as SkirmishUnitEntity
	assert_not_null(ship, "test ship %s spawned" % String(unit_id))
	return ship


func _shore_pair(world: SkirmishWorld) -> Array[Vector3]:
	var definition: MapDefinition = world.get_map_definition()
	if definition == null:
		return []
	for step: int in range(48):
		var angle: float = TAU * float(step) / 48.0
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		var water := Vector3(
			definition.water_center.x + cos(angle) * (edge - 1.5),
			world.get_water_level(),
			definition.water_center.y + sin(angle) * (edge - 1.5)
		)
		var land := Vector3(
			definition.water_center.x + cos(angle) * (edge + 1.7),
			0.0,
			definition.water_center.y + sin(angle) * (edge + 1.7)
		)
		if not world.get_bounds().grow(-1.0).has_point(Vector2(land.x, land.z)):
			continue
		if not world.is_naval_water_position(water.x, water.z, 0.9):
			continue
		if world.is_water_position(land.x, land.z, 0.05):
			continue
		return [water, land]
	return []


func test_dock_placement_validation_build_and_food_dropoff() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition)
	var camp_position: Vector3 = Vector3.ZERO
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition.building_id == &"building.town_center":
			camp_position = building.global_position
	assert_true(TerrainShape.water_distance(definition, camp_position.x, camp_position.z) > 3.2, "camp is far from shore")
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.dock", camp_position)
	var far_check: Dictionary = world.can_place_building(PLAYER, &"building.dock", camp_position, false)
	assert_true(PrerequisiteFixture.placement_matches(far_check, false, &"needs_shore"), "dock rejected far from water")
	var center := Vector3(definition.water_center.x, 0.0, definition.water_center.y)
	var water_check: Dictionary = world.can_place_building(PLAYER, &"building.dock", center, false)
	assert_true(PrerequisiteFixture.placement_matches(water_check, false, &"needs_shore"), "dock rejected in water")
	var barracks_check: Dictionary = world.can_place_building(PLAYER, &"building.barracks", center, false)
	assert_true(PrerequisiteFixture.placement_matches(barracks_check, false, &"invalid_terrain"), "non-dock rejected in water")
	var shore: Vector3 = _find_dock_position(world, PLAYER)
	assert_true(is_finite(shore.x), "valid shoreline dock position exists")
	if not is_finite(shore.x):
		return
	var water_distance: float = TerrainShape.water_distance(definition, shore.x, shore.z)
	assert_true(water_distance > 0.1 and water_distance <= 3.2, "dock center within 3.2 m of shore")
	var cost: Dictionary = world.get_building_definition(&"building.dock").get_cost()
	var before: Dictionary = world.get_player_resources(PLAYER)
	var dock: BuildingEntity = _complete_building(world, PLAYER, &"building.dock", shore)
	if dock == null:
		return
	var after: Dictionary = world.get_player_resources(PLAYER)
	for kind: String in cost.keys():
		assert_eq(int(after.get(kind, 0)), int(before.get(kind, 0)) - int(cost[kind]), "dock cost %s deducted once" % kind)
	assert_true(dock.is_constructed() and dock.is_alive())
	assert_true(dock.definition.accepts_dropoff(&"food"), "dock is a food dropoff")
	var blocked: Dictionary = world.can_place_building(PLAYER, &"building.dock", shore, false)
	assert_false(bool(blocked["ok"]), "dock spot is occupied after building")


func test_dock_trains_ships_on_water_and_domain_movement_rules() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_deposit(world, PLAYER, 600, 200, 600, 400)
	var worker_home: Vector3 = _workers(world, PLAYER)[0].global_position
	var dock: BuildingEntity = _build_dock(world, PLAYER)
	if dock == null:
		return
	var before: Dictionary = world.get_player_resources(PLAYER)
	var result: Dictionary = world.request_train(PLAYER, dock.entity_id, &"unit.war_galley")
	assert_eq(result, {"ok": true, "reason": &"ok"}, "war galley queued")
	var after: Dictionary = world.get_player_resources(PLAYER)
	var galley_definition: UnitDefinition = world.get_unit_definition(&"unit.war_galley")
	assert_not_null(galley_definition, "war galley definition exists")
	if galley_definition != null:
		for cost_kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
			assert_eq(
				int(before[cost_kind]) - int(after[cost_kind]),
				int(galley_definition.get_cost().get(cost_kind, 0)),
				"galley deducts %s cost once" % String(cost_kind)
			)
	var galley: SkirmishUnitEntity = _wait_for_ship(world, PLAYER, &"unit.war_galley", 40.0)
	assert_not_null(galley, "galley spawns from dock")
	if galley == null:
		return
	assert_true(galley.is_naval(), "galley is naval")
	assert_true(world.is_naval_unit(galley))
	assert_true(
		world.is_naval_water_position(galley.global_position.x, galley.global_position.z, 0.85),
		"galley spawns on ship-navigable water"
	)
	assert_almost_eq(galley.global_position.y, world.get_water_level(), 0.001, "ship sits at water level")
	var land_target: Vector3 = Vector3(world.get_map_definition().spawn_position.x, 0.0, world.get_map_definition().spawn_position.z)
	var feedback: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedback.append(message))
	var start_position: Vector3 = galley.global_position
	assert_false(world.request_move(PLAYER, _ids([galley.entity_id]), land_target), "ship cannot move onto land")
	assert_true(feedback.has("Ships can only move on water."), "land move feedback shown")
	assert_less_equal(_planar(galley.global_position, start_position), 0.001, "rejected move leaves ship in place")
	assert_eq(galley.get_task(), &"idle", "rejected move does not assign a move task")
	var water_center: Vector2 = world.get_map_definition().water_center
	var water_target := Vector3(water_center.x, 0.0, water_center.y)
	assert_true(world.request_move(PLAYER, _ids([galley.entity_id]), water_target), "ship move on water accepted")
	assert_eq(galley.get_task(), &"move")
	var moved: float = 0.0
	var previous: Vector3 = galley.global_position
	for _step: int in range(100):
		world.advance(0.1)
		var position: Vector3 = galley.global_position
		assert_true(
			world.is_naval_water_position(position.x, position.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.01),
			"ship stays in navigable water every tick"
		)
		assert_almost_eq(position.y, world.get_water_level(), 0.001, "ship y stays at water level")
		moved += _planar(position, previous)
		previous = position
	assert_greater(moved, 1.0, "ship moved on water")
	# Land unit cannot enter the lake. The dock builder finished at the shoreline,
	# so put it back at its inland start to verify the walk to the shore.
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	worker.global_position = worker_home
	assert_true(world.request_move(PLAYER, _ids([worker.entity_id]), water_target), "land move order accepted")
	var worker_start: Vector3 = worker.global_position
	for _step: int in range(160):
		world.advance(0.1)
		assert_false(
			world.is_water_position(worker.global_position.x, worker.global_position.z, -0.25),
			"land unit never enters deep water"
		)
	assert_greater(_planar(worker.global_position, worker_start), 0.2, "worker walked toward the shore")
	assert_greater(_planar(worker.global_position, water_target), 2.0, "worker stopped before lake center")
	# Mixed group: ships keep position on a land order, land units still move.
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	var ship_before: Vector3 = galley.global_position
	var land_goal: Vector3 = worker.global_position + Vector3(1.5, 0.0, 0.0)
	assert_true(
		world.request_move(PLAYER, _ids([worker.entity_id, galley.entity_id]), land_goal),
		"mixed group move to land accepted"
	)
	_simulate(world, 2.0)
	assert_less_equal(_planar(galley.global_position, ship_before), 0.01, "ship stays put in mixed land order")
	assert_less_equal(_planar(worker.global_position, land_goal), 1.0, "land unit moves in mixed order")
	# Mixed group to water: ship moves, land worker stays out of water.
	assert_true(
		world.request_move(PLAYER, _ids([worker.entity_id, galley.entity_id]), water_target),
		"mixed group move to water accepted"
	)
	_simulate(world, 4.0)
	assert_true(
		world.is_naval_water_position(galley.global_position.x, galley.global_position.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.01),
		"ship still on water after mixed order"
	)
	assert_false(
		world.is_water_position(worker.global_position.x, worker.global_position.z, -0.25),
		"worker stays on dry land after mixed water order"
	)
	# All-naval non-water target rejected with feedback.
	assert_false(world.request_move(PLAYER, _ids([galley.entity_id]), land_target))


func _water_center_vec(world: SkirmishWorld) -> Vector3:
	var center: Vector2 = world.get_map_definition().water_center
	return Vector3(center.x, world.get_water_level(), center.y)


func test_naval_combat_ram_bonus_fire_ship_and_sinking() -> void:
	var world: SkirmishWorld = await _create_world()
	var center: Vector3 = _water_center_vec(world)
	var galley_a: SkirmishUnitEntity = _spawn_ship(world, PLAYER, &"unit.war_galley", center + Vector3(-2.0, 0.0, 0.0))
	var galley_b: SkirmishUnitEntity = _spawn_ship(world, ENEMY, &"unit.war_galley", center + Vector3(2.0, 0.0, 0.0))
	if galley_a == null or galley_b == null:
		return
	var removed: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed.append(entity_id))
	var a_max: float = galley_a.get_health()
	var b_max: float = galley_b.get_health()
	assert_true(world.request_attack(PLAYER, _ids([galley_a.entity_id]), galley_b.entity_id))
	assert_true(world.request_attack(ENEMY, _ids([galley_b.entity_id]), galley_a.entity_id))
	_simulate(world, 1.3)
	assert_greater(a_max, galley_a.get_health(), "galley A takes return fire")
	assert_greater(b_max, galley_b.get_health(), "galley B takes fire")
	world.request_stop(ENEMY, _ids([galley_b.entity_id]))
	var b_before: float = galley_b.get_health()
	assert_true(world.request_attack(PLAYER, _ids([galley_a.entity_id]), galley_b.entity_id))
	_simulate(world, 20.0)
	assert_true(removed.has(galley_b.entity_id), "sunk ship emits entity_removed")
	assert_null(world.get_entity_by_id(galley_b.entity_id), "sunk ship removed from registry")
	assert_true(galley_b.get_health() < b_before or not is_instance_valid(galley_b) or not galley_b.is_alive())
	# Ram ship deals 32 * 1.5 = 48 on its first hit against a naval target.
	var ram: SkirmishUnitEntity = _spawn_ship(world, PLAYER, &"unit.ram_ship", center + Vector3(0.0, 0.0, -1.0))
	var target: SkirmishUnitEntity = _spawn_ship(world, ENEMY, &"unit.war_galley", center + Vector3(0.0, 0.0, 0.0))
	if ram == null or target == null:
		return
	var target_max: float = target.get_max_health()
	assert_true(world.request_attack(PLAYER, _ids([ram.entity_id]), target.entity_id))
	world.advance(0.1)
	assert_almost_eq(target.get_health(), target_max - 48.0, 0.01, "ram first hit is 32 x 1.5 naval bonus")
	# Fire ship burns at short range (14 damage per hit).
	var burner: SkirmishUnitEntity = _spawn_ship(world, PLAYER, &"unit.fire_ship", center + Vector3(1.5, 0.0, 0.0))
	var target_two: SkirmishUnitEntity = _spawn_ship(world, ENEMY, &"unit.war_galley", center + Vector3(3.5, 0.0, 0.0))
	if burner == null or target_two == null:
		return
	var target_two_max: float = target_two.get_max_health()
	assert_true(world.request_attack(PLAYER, _ids([burner.entity_id]), target_two.entity_id))
	world.advance(0.1)
	assert_almost_eq(target_two.get_health(), target_two_max - 14.0, 0.01, "fire ship hits for 14")
	# Fishing boat has zero attack damage and never damages ships.
	var boat: SkirmishUnitEntity = _spawn_ship(world, PLAYER, &"unit.fishing_boat", center + Vector3(-1.5, 0.0, 1.0))
	var target_three: SkirmishUnitEntity = _spawn_ship(world, ENEMY, &"unit.war_galley", center + Vector3(0.0, 0.0, 1.0))
	if boat == null or target_three == null:
		return
	assert_eq(boat.get_attack_damage(), 0.0, "fishing boat cannot attack")
	var target_three_max: float = target_three.get_health()
	world.request_attack(PLAYER, _ids([boat.entity_id]), target_three.entity_id)
	_simulate(world, 2.0)
	assert_almost_eq(target_three.get_health(), target_three_max, 0.001, "fishing boat deals no damage")
	world.request_stop(PLAYER, _ids([boat.entity_id]))


func test_shore_archer_ship_bombardment_and_tower_fire() -> void:
	var world: SkirmishWorld = await _create_world()
	var pair: Array[Vector3] = _shore_pair(world)
	assert_eq(pair.size(), 2, "dry shore and navigable water pair found")
	if pair.size() < 2:
		return
	var water_point: Vector3 = pair[0]
	var land_point: Vector3 = pair[1]
	# Land archer damages a ship in range.
	var archer: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.archer", land_point) as SkirmishUnitEntity
	var galley: SkirmishUnitEntity = _spawn_ship(world, ENEMY, &"unit.war_galley", water_point)
	if archer == null or galley == null:
		return
	var galley_max: float = galley.get_health()
	assert_true(world.request_attack(PLAYER, _ids([archer.entity_id]), galley.entity_id))
	world.advance(0.1)
	assert_almost_eq(galley.get_health(), galley_max - 10.0, 0.01, "archer arrow hits ship in range")
	# Ship bombards a land target in range.
	var prey: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", land_point + Vector3(1.0, 0.0, 0.0)) as SkirmishUnitEntity
	if prey == null:
		return
	var prey_max: float = prey.get_health()
	assert_true(world.request_attack(ENEMY, _ids([galley.entity_id]), prey.entity_id))
	world.advance(0.1)
	assert_almost_eq(prey.get_health(), prey_max - 20.0, 0.01, "galley bombards land unit in range")
	# Watchtower shoots a ship in range.
	var tower: BuildingEntity = world._spawn_building(PLAYER, &"building.watchtower", land_point + Vector3(-1.0, 0.0, 0.0), true) as BuildingEntity
	assert_not_null(tower, "watchtower spawned")
	if tower == null:
		return
	var target: SkirmishUnitEntity = _spawn_ship(world, ENEMY, &"unit.war_galley", water_point + Vector3(0.5, 0.0, 0.5))
	if target == null:
		return
	var target_max: float = target.get_health()
	_simulate(world, 2.0)
	assert_greater(target_max, target.get_health(), "tower damages enemy ship in range")


func _nearest_fish(world: SkirmishWorld, from: Vector3, skip_ids: Array[int] = []) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not node.is_alive() or node.get_resource_kind() != &"fish":
			continue
		if skip_ids.has(node.entity_id):
			continue
		var distance: float = _planar(node.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func test_fishing_boat_gathers_fish_delivers_food_and_respects_gathering_rules() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	_deposit(world, PLAYER, 600, 200, 600, 400)
	var dock: BuildingEntity = _build_dock(world, PLAYER)
	if dock == null:
		return
	var train_result: Dictionary = world.request_train(PLAYER, dock.entity_id, &"unit.fishing_boat")
	assert_eq(train_result, {"ok": true, "reason": &"ok"}, "fishing boat queued")
	var boat: SkirmishUnitEntity = _wait_for_ship(world, PLAYER, &"unit.fishing_boat", 30.0)
	assert_not_null(boat, "fishing boat spawns")
	if boat == null:
		return
	assert_true(boat.is_naval() and boat.is_worker(), "fishing boat is a naval worker")
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var fish: ResourceNodeEntity = _nearest_fish(world, boat.global_position)
	assert_not_null(fish, "fish node exists")
	if fish == null:
		return
	var feedback: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedback.append(message))
	var worker_task_before: StringName = worker.get_worker_task()
	assert_false(
		world.request_gather(PLAYER, _ids([worker.entity_id]), fish.entity_id),
		"land worker cannot gather fish"
	)
	assert_eq(worker.get_worker_task(), worker_task_before, "rejected fish order leaves worker idle")
	assert_true(feedback.has("Only fishing boats can gather fish."), "land-worker fish feedback")
	var wood_node: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_alive() and node.get_resource_kind() == &"wood":
			wood_node = node
			break
	assert_not_null(wood_node, "wood stack exists")
	if wood_node != null:
		assert_false(
			world.request_gather(PLAYER, _ids([boat.entity_id]), wood_node.entity_id),
			"fishing boat cannot gather wood"
		)
		assert_eq(boat.get_worker_task(), &"idle", "rejected wood order leaves boat idle")
		assert_true(feedback.has("Fishing boats can only gather fish."), "boat wrong-node feedback")
	var food_before: int = int(world.get_player_resources(PLAYER)["food"])
	var fish_before: int = fish.get_remaining()
	assert_true(world.request_gather(PLAYER, _ids([boat.entity_id]), fish.entity_id), "boat ordered to fish")
	assert_eq(boat.get_worker_task(), &"gather")
	var saw_fish_cargo: bool = false
	var saw_dock_dropoff: bool = false
	var delivered: bool = false
	for _step: int in range(900):
		world.advance(0.1)
		var position: Vector3 = boat.global_position
		assert_true(
			world.is_naval_water_position(position.x, position.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.01),
			"fishing boat stays in navigable lake water"
		)
		assert_almost_eq(position.y, world.get_water_level(), 0.001)
		if boat.get_carried_kind() == &"food" and boat.get_carried_amount() > 0:
			saw_fish_cargo = true
		if boat.get_dropoff_id() == dock.entity_id:
			saw_dock_dropoff = true
		if int(world.get_player_resources(PLAYER)["food"]) > food_before:
			delivered = true
			break
	assert_true(saw_fish_cargo, "fishing boat carries food from fish")
	assert_true(saw_dock_dropoff, "fishing boat delivers to dock dropoff")
	assert_true(delivered, "food total increases after fishing delivery")
	assert_greater(float(fish_before - fish.get_remaining()), 0.0, "fish node depletes while gathered")
	assert_eq(boat.get_carried_amount(), 0, "cargo unloaded after delivery")
	# Depleting a fish removes the node, delivers the last portion, then the
	# depleted-node retarget policy moves the fishing boat to another fish.
	var second_fish: ResourceNodeEntity = _nearest_fish(world, boat.global_position, [fish.entity_id])
	assert_not_null(second_fish, "second fish node exists")
	if second_fish == null:
		return
	second_fish.take(second_fish.get_remaining() - 1)
	assert_eq(second_fish.get_remaining(), 1)
	var removed: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed.append(entity_id))
	var food_mid: int = int(world.get_player_resources(PLAYER)["food"])
	assert_true(world.request_gather(PLAYER, _ids([boat.entity_id]), second_fish.entity_id))
	var retargeted: ResourceNodeEntity = null
	for _step: int in range(600):
		world.advance(0.1)
		if removed.has(second_fish.entity_id) and boat.get_worker_task() == &"gather":
			var current: ResourceNodeEntity = world.get_resource_node_by_id(boat.get_task_target_id())
			if (
				current != null and current.is_alive() and current.resource_kind == &"fish"
				and current.entity_id != second_fish.entity_id
			):
				retargeted = current
				break
	assert_true(removed.has(second_fish.entity_id), "depleted fish node emits entity_removed")
	assert_null(world.get_resource_node_by_id(second_fish.entity_id), "depleted fish removed")
	assert_not_null(retargeted, "depleted fish worker retargets to another reachable fish")
	assert_eq(boat.get_worker_task(), &"gather", "fishing boat keeps gathering after retarget")
	assert_greater(float(int(world.get_player_resources(PLAYER)["food"]) - food_mid), 0.0, "final fish portion delivered")


func test_ai_builds_dock_on_shore_and_trains_ship_that_stays_in_water() -> void:
	var world: SkirmishWorld = await _create_world(false)
	# The AI defers its Feudal Dock while Barracks/Blacksmith/Workshop (the next
	# age's required structures) are still missing, so jump straight to the
	# final age to exercise its Dock placement + ship training without waiting
	# through a full land-tech opening.
	_force_advance_age(world, ENEMY, 4)
	world.set_ai_enabled(true)
	var dock: BuildingEntity = null
	var ship: SkirmishUnitEntity = null
	for _step: int in range(1900):
		world.advance(0.1)
		if dock == null:
			for building: BuildingEntity in world.get_buildings(ENEMY):
				if (
					building.definition != null
					and building.definition.building_id == &"building.dock"
					and building.is_constructed()
				):
					dock = building
					break
		if dock != null:
			for unit: SkirmishUnitEntity in world.get_units(ENEMY):
				if unit.is_naval():
					ship = unit
					break
		if dock != null and ship != null:
			break
	assert_not_null(dock, "AI completes a Dock within 190 s")
	assert_not_null(ship, "AI trains a ship from its Dock")
	if dock == null or ship == null:
		return
	var definition: MapDefinition = world.get_map_definition()
	assert_true(
		TerrainShape.water_distance(definition, dock.global_position.x, dock.global_position.z) <= 3.2,
		"AI dock sits near shoreline"
	)
	assert_true(
		world.is_naval_water_position(ship.global_position.x, ship.global_position.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.01),
		"AI ship spawned on navigable water"
	)
	assert_almost_eq(ship.global_position.y, world.get_water_level(), 0.001)
	# Disabling and re-enabling the AI does not corrupt naval state.
	world.set_ai_enabled(false)
	_simulate(world, 1.0)
	assert_true(ship.is_alive(), "ship persists while AI disabled")
	assert_false(
		world.is_water_position(ship.global_position.x, ship.global_position.z, 0.0)
		and not world.is_naval_water_position(ship.global_position.x, ship.global_position.z, 0.0),
		"ship remains on lake water"
	)
	world.set_ai_enabled(true)
	_simulate(world, 1.0)
	assert_true(ship.is_alive(), "ship still alive after AI resumes")
