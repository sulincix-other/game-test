extends "res://tests/framework/test_case.gd"
## Headless integration tests for fish shoals and fishing boats across every
## still-water archetype: mainland lake, ocean (island + sea) and ponds/oasis.
## Uses generated maps, the public placement API for Dock sites and the public
## world API for training, naval routing, gathering, delivery and depletion.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const PLAYER: int = 1
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")

const MAP_SPECS: Array[Dictionary] = [
	{"type": &"mainland", "seed": 4242, "size": &"four", "count": 4, "water": &"lake"},
	{"type": &"sea", "seed": 29, "size": &"duel", "count": 2, "water": &"ocean"},
	{"type": &"island", "seed": 23, "size": &"duel", "count": 2, "water": &"ocean"},
	{"type": &"ponds", "seed": 11, "size": &"duel", "count": 2, "water": &"pond"},
	{"type": &"oasis", "seed": 11, "size": &"duel", "count": 2, "water": &"pond"},
]


func _create_world_for_definition(definition: MapDefinition) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	map.rebuild_for_definition(definition)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestFishingWorld"
	add_root_node(world)
	world.configure(map, {}, {"starting_age_id": "age.feudal"})
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _deposit(world: SkirmishWorld, wood: int, stone: int, gold: int, food: int) -> void:
	world.deposit_resource(PLAYER, &"wood", wood)
	world.deposit_resource(PLAYER, &"stone", stone)
	world.deposit_resource(PLAYER, &"gold", gold)
	world.deposit_resource(PLAYER, &"food", food)


func _town_center(world: SkirmishWorld) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _land_workers(world: SkirmishWorld) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker() and not unit.is_naval():
			result.append(unit)
	return result


func _first_fishing_boat(world: SkirmishWorld) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.definition != null and unit.definition.unit_id == &"unit.fishing_boat" and unit.is_alive():
			return unit
	return null


func _fishing_boats(world: SkirmishWorld) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.definition != null and unit.definition.unit_id == &"unit.fishing_boat" and unit.is_alive():
			result.append(unit)
	return result


func _fish_nodes(world: SkirmishWorld) -> Array[ResourceNodeEntity]:
	var result: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_alive() and node.resource_kind == &"fish" and node.get_remaining() > 0:
			result.append(node)
	return result


func _unit_ids(units: Array[SkirmishUnitEntity]) -> Array[int]:
	var result: Array[int] = []
	for unit: SkirmishUnitEntity in units:
		result.append(unit.entity_id)
	return result


## World land body index containing [param point] (nearest when borderline).
func _land_index_at(definition: MapDefinition, point: Vector2) -> int:
	var best: int = 0
	var best_distance: float = INF
	for index: int in range(definition.land_centers.size()):
		var offset: float = point.distance_to(definition.land_centers[index]) - definition.land_radii[index]
		if offset < best_distance:
			best_distance = offset
			best = index
	return best


## Deterministic shoreline candidates sorted nearest-first around every still
## water body on the player's land mass. The server placement API remains the
## only validation source.
func _dock_shore_candidates(definition: MapDefinition, around: Vector2) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var offsets: Array[float] = [1.8, 2.1, 2.4, 2.7, 3.0]
	if definition.water_radius > 0.0:
		for step: int in range(48):
			var angle: float = TAU * float(step) / 48.0
			var edge: float = TerrainShape.water_edge_radius(definition, angle)
			var dir := Vector2(cos(angle), sin(angle))
			for offset: float in offsets:
				points.append(definition.water_center + dir * (edge + offset))
	if definition.has_ponds():
		for pond_index: int in range(definition.extra_water_centers.size()):
			for step: int in range(48):
				var angle: float = TAU * float(step) / 48.0
				var edge: float = TerrainShape.pond_edge_radius(definition, pond_index, angle)
				var dir := Vector2(cos(angle), sin(angle))
				for offset: float in offsets:
					points.append(definition.extra_water_centers[pond_index] + dir * (edge + offset))
	if definition.has_ocean():
		var own_land: int = _land_index_at(definition, around)
		for step: int in range(72):
			var angle: float = TAU * float(step) / 72.0
			var coast: float = TerrainShape.land_edge_radius(definition, own_land, angle)
			var dir := Vector2(cos(angle), sin(angle))
			for offset: float in offsets:
				var radius: float = coast - offset
				if radius > 0.0:
					points.append(definition.land_centers[own_land] + dir * radius)
	points.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		var da: float = a.distance_squared_to(around)
		var db: float = b.distance_squared_to(around)
		if not is_equal_approx(da, db):
			return da < db
		return a.x < b.x if not is_equal_approx(a.x, b.x) else a.y < b.y)
	return points


## Finds the first Dock shoreline spot accepted by public can_place_building.
func _find_dock_spot(
	world: SkirmishWorld, definition: MapDefinition, around: Vector2
) -> Dictionary:
	var bounds: Rect2 = world.get_bounds()
	for candidate: Vector2 in _dock_shore_candidates(definition, around):
		if not bounds.has_point(candidate):
			continue
		if _boar_near(world, candidate, 7.0):
			continue
		var check: Dictionary = world.can_place_building(
			PLAYER, &"building.dock", Vector3(candidate.x, 0.0, candidate.y), false
		)
		if bool(check.get("ok", false)):
			check["candidate"] = Vector3(candidate.x, 0.0, candidate.y)
			return check
	return {}


func _boar_near(world: SkirmishWorld, point: Vector2, radius: float) -> bool:
	var radius_sq: float = radius * radius
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not node.is_alive() or node.resource_kind != &"boar":
			continue
		var dx: float = node.global_position.x - point.x
		var dz: float = node.global_position.z - point.y
		if dx * dx + dz * dz < radius_sq:
			return true
	return false


func _nearest_land_node(world: SkirmishWorld) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if (
			node.is_alive() and node.get_remaining() > 0 and not node.is_naval_kind()
			and not node.is_carried() and node.resource_kind != &"sheep"
		):
			return node
	return null


func _wait_until(
	world: SkirmishWorld, predicate: Callable, timeout_seconds: float
) -> bool:
	var elapsed: float = 0.0
	while elapsed < timeout_seconds and not world.is_match_over():
		if bool(predicate.call()):
			return true
		world.advance(0.1)
		elapsed += 0.1
	return bool(predicate.call())


func test_fish_shoals_exist_in_lake_ocean_and_pond_water() -> void:
	for spec: Dictionary in MAP_SPECS:
		var type_id: StringName = spec["type"] as StringName
		var label: String = "%s/%s" % [String(type_id), String(spec["size"])]
		var definition: MapDefinition = MapGenerator.generate_for_match(
			int(spec["seed"]), spec["size"] as StringName, int(spec["count"]), null, type_id
		)
		assert_true(
			MapGenerator.validate_multiplayer_definition(definition).is_empty(),
			"%s generated map valid" % label
		)
		assert_true(definition.has_water(), "%s map has water" % label)
		var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
		var fish_count: int = 0
		for entry: Dictionary in layout:
			if entry["kind"] as StringName != &"fish":
				continue
			fish_count += 1
			var pos: Vector2 = entry["pos"] as Vector2
			assert_true(int(entry["amount"]) > 0, "%s fish amount positive" % label)
			assert_true(
				TerrainShape.is_naval_water(definition, pos.x, pos.y, 0.5),
				"%s fish at %s inside navigable water" % [label, str(pos)]
			)
			assert_false(TerrainShape.is_river(definition, pos.x, pos.y), "%s fish never in river" % label)
			assert_false(TerrainShape.is_land(definition, pos.x, pos.y), "%s fish never on land" % label)
			match spec["water"] as StringName:
				&"lake":
					assert_true(TerrainShape.is_lake(definition, pos.x, pos.y), "%s fish in lake" % label)
				&"ocean":
					assert_true(TerrainShape.is_ocean(definition, pos.x, pos.y), "%s fish in ocean" % label)
				&"pond":
					assert_true(TerrainShape.is_pond(definition, pos.x, pos.y), "%s fish in pond" % label)
		assert_true(fish_count >= 3, "%s has fish shoals (got %d)" % [label, fish_count])


func test_dock_shore_placement_validation_on_all_water_types() -> void:
	for spec: Dictionary in MAP_SPECS:
		var type_id: StringName = spec["type"] as StringName
		var label: String = "%s/%s" % [String(type_id), String(spec["size"])]
		var definition: MapDefinition = MapGenerator.generate_for_match(
			int(spec["seed"]), spec["size"] as StringName, int(spec["count"]), null, type_id
		)
		var world: SkirmishWorld = await _create_world_for_definition(definition)
		_deposit(world, 1200, 400, 800, 600)
		var tc: BuildingEntity = _town_center(world)
		assert_not_null(tc, "%s town center exists" % label)
		if tc == null:
			continue
		var anchor: Vector3 = tc.global_position
		PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.dock", anchor)
		var spot: Dictionary = _find_dock_spot(world, definition, Vector2(anchor.x, anchor.z))
		assert_true(bool(spot.get("ok", false)), "%s public dock placement succeeds" % label)
		if not bool(spot.get("ok", false)):
			continue
		var snapped: Vector3 = spot.get("position", Vector3.INF) as Vector3
		var candidate: Vector3 = spot.get("candidate", snapped) as Vector3
		assert_true(is_finite(snapped.x) and is_finite(snapped.z), "%s dock spot finite" % label)
		var shore_distance: float = TerrainShape.water_distance(definition, snapped.x, snapped.z)
		assert_true(
			shore_distance > 0.1 and shore_distance <= SkirmishWorld.DOCK_MAX_SHORE_DISTANCE + 0.001,
			"%s dock centre within 3.2 m of shore (%.2f)" % [label, shore_distance]
		)
		# Whole 3.3 x 2.2 footprint stays outside still water.
		for sx: float in [-1.65, 0.0, 1.65]:
			for sz: float in [-1.1, 0.0, 1.1]:
				assert_true(
					TerrainShape.water_distance(definition, snapped.x + sx, snapped.z + sz) >= 0.099,
					"%s dock footprint sample (%.1f,%.1f) on dry bank" % [label, sx, sz]
				)
		var near_water: Vector2 = TerrainShape.nearest_water_point(
			definition, Vector2(snapped.x, snapped.z)
		)
		match spec["water"] as StringName:
			&"lake":
				assert_true(TerrainShape.is_lake(definition, near_water.x, near_water.y, -0.6), "%s shore is lake" % label)
			&"ocean":
				assert_true(TerrainShape.is_ocean(definition, near_water.x, near_water.y, -0.6), "%s shore is ocean" % label)
			&"pond":
				assert_true(TerrainShape.is_pond(definition, near_water.x, near_water.y, -0.6), "%s shore is pond" % label)
		# Water point itself is rejected as a Dock site.
		var fish_list: Array[ResourceNodeEntity] = _fish_nodes(world)
		assert_true(not fish_list.is_empty(), "%s world has fish nodes" % label)
		if not fish_list.is_empty():
			var fish_pos: Vector3 = fish_list[0].global_position
			var water_check: Dictionary = world.can_place_building(
				PLAYER, &"building.dock", Vector3(fish_pos.x, 0.0, fish_pos.z), false
			)
			assert_true(
				PrerequisiteFixture.placement_matches(water_check, false, &"needs_shore"),
				"%s dock rejected on water" % label
			)
		# Dry land far from every water body is rejected as a Dock site.
		var far_point: Vector2 = _find_far_inland(definition, world.get_bounds().grow(-3.0))
		assert_true(is_finite(far_point.x), "%s far inland dry spot exists" % label)
		if is_finite(far_point.x):
			var far_check: Dictionary = world.can_place_building(
				PLAYER, &"building.dock", Vector3(far_point.x, 0.0, far_point.y), false
			)
			assert_true(
				PrerequisiteFixture.placement_matches(far_check, false, &"needs_shore"),
				"%s dock rejected far from water" % label
			)
		# Same snapped spot is what request_build would place.
		assert_true(
			candidate.distance_to(snapped) < 1.5,
			"%s candidate near snapped tile position" % label
		)


func _id_array(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func test_fishing_full_loop_on_lake() -> void:
	await _verify_fishing_full_loop(&"mainland", 4242, &"four", 4)


func test_fishing_full_loop_on_ocean_maps() -> void:
	await _verify_fishing_full_loop(&"sea", 29, &"duel", 2)
	await _verify_fishing_full_loop(&"island", 23, &"duel", 2)


func test_fishing_full_loop_on_ponds_and_oasis() -> void:
	await _verify_fishing_full_loop(&"ponds", 11, &"duel", 2)
	await _verify_fishing_full_loop(&"oasis", 11, &"duel", 2)


func _verify_fishing_full_loop(
	type_id: StringName, seed_value: int, size_id: StringName, count: int
) -> void:
	var label: String = "%s/%s" % [String(type_id), String(size_id)]
	var definition: MapDefinition = MapGenerator.generate_for_match(
		seed_value, size_id, count, null, type_id
	)
	assert_true(
		MapGenerator.validate_multiplayer_definition(definition).is_empty(),
		"%s generated map valid" % label
	)
	var world: SkirmishWorld = await _create_world_for_definition(definition)
	if world == null:
		return
	_deposit(world, 1500, 600, 1000, 800)
	var tc: BuildingEntity = _town_center(world)
	assert_not_null(tc, "%s has town center" % label)
	if tc == null:
		return
	var anchor: Vector3 = tc.global_position
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.dock", anchor)
	var spot: Dictionary = _find_dock_spot(world, definition, Vector2(anchor.x, anchor.z))
	assert_true(bool(spot.get("ok", false)), "%s public dock placement succeeds" % label)
	if not bool(spot.get("ok", false)):
		return
	var candidate: Vector3 = spot.get("candidate", Vector3.INF) as Vector3
	var snapped: Vector3 = spot.get("position", Vector3.INF) as Vector3
	var workers: Array[SkirmishUnitEntity] = _land_workers(world)
	assert_true(not workers.is_empty(), "%s has land workers" % label)
	if workers.is_empty():
		return
	var build_result: Dictionary = world.request_build(
		PLAYER, _unit_ids(workers), &"building.dock", candidate
	)
	assert_true(
		bool(build_result.get("ok", false)),
		"%s Dock request_build accepted (%s)" % [label, str(build_result.get("reason", &""))]
	)
	if not bool(build_result.get("ok", false)):
		return
	var dock: BuildingEntity = build_result["building"] as BuildingEntity
	var built: bool = _wait_until(
		world,
		func() -> bool:
			return dock != null and is_instance_valid(dock) and dock.is_constructed(),
		180.0
	)
	assert_true(built, "%s Dock completes" % label)
	if not built:
		return
	assert_almost_eq(dock.global_position.x, snapped.x, 0.05, "%s Dock at snapped grid X" % label)
	assert_almost_eq(dock.global_position.z, snapped.z, 0.05, "%s Dock at snapped grid Z" % label)
	assert_true(dock.definition.accepts_dropoff(&"food"), "%s Dock is a food drop-off" % label)

	var train_result: Dictionary = world.request_train(
		PLAYER, dock.entity_id, &"unit.fishing_boat"
	)
	assert_true(bool(train_result.get("ok", false)), "%s fishing boat queued" % label)
	if not bool(train_result.get("ok", false)):
		return
	var spawned: bool = _wait_until(
		world, func() -> bool: return _first_fishing_boat(world) != null, 30.0
	)
	var boat: SkirmishUnitEntity = _first_fishing_boat(world)
	assert_true(spawned and boat != null, "%s fishing boat spawns" % label)
	if boat == null:
		return
	var spawn_pos: Vector3 = boat.global_position
	assert_true(boat.is_naval() and boat.is_worker(), "%s boat is a naval worker" % label)
	assert_true(
		world.is_naval_water_position(
			spawn_pos.x, spawn_pos.z, SkirmishWorld.NAVAL_SPAWN_WATER_MARGIN - 0.01
		),
		"%s boat spawns inside navigable water" % label
	)
	assert_almost_eq(spawn_pos.y, world.get_water_level(), 0.001, "%s boat at water level" % label)
	assert_less_equal(
		Vector2(spawn_pos.x - dock.global_position.x, spawn_pos.z - dock.global_position.z).length(),
		26.0,
		"%s boat spawns near its Dock" % label
	)

	var fish_nodes: Array[ResourceNodeEntity] = _fish_nodes(world)
	assert_true(not fish_nodes.is_empty(), "%s has fish shoals" % label)
	var boat_spawn_xz := Vector2(spawn_pos.x, spawn_pos.z)
	var chosen: ResourceNodeEntity = null
	var chosen_distance: float = INF
	for node: ResourceNodeEntity in fish_nodes:
		assert_true(
			world.is_naval_water_position(node.global_position.x, node.global_position.z, 0.5),
			"%s fish node in navigable water" % label
		)
		assert_almost_eq(
			node.global_position.y, world.get_water_level(), 0.001, "%s fish at water level" % label
		)
		var fish_point := Vector2(node.global_position.x, node.global_position.z)
		if not world.can_naval_reach(boat_spawn_xz, fish_point):
			continue
		var distance: float = fish_point.distance_to(boat_spawn_xz)
		if distance < chosen_distance:
			chosen_distance = distance
			chosen = node
	assert_not_null(chosen, "%s has a fish shoal reachable from the Dock" % label)
	if chosen == null:
		return

	# Fish shoals never block ships: spawning one at navigable boat water keeps
	# the naval blocker and route clear.
	var blocker_fish: ResourceNodeEntity = world._spawn_resource_node(
		&"fish", 400, Vector2(spawn_pos.x, spawn_pos.z)
	)
	assert_not_null(blocker_fish, "%s blocker-test fish spawned" % label)
	assert_false(
		world.is_position_blocked_for_unit(
			spawn_pos.x, spawn_pos.z, SkirmishWorld.UNIT_BODY_RADIUS, &"naval"
		),
		"%s fish node does not block ships" % label
	)
	assert_true(
		world.can_naval_reach(boat_spawn_xz, Vector2(spawn_pos.x, spawn_pos.z)),
		"%s fish node does not break naval route" % label
	)
	if blocker_fish != null:
		world.handle_resource_node_depleted(blocker_fish, 0)

	var feedback: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedback.append(message))
	var living_workers: Array[SkirmishUnitEntity] = _land_workers(world)
	if living_workers.is_empty():
		var tc_pos: Vector3 = tc.global_position
		var fallback_worker: SkirmishUnitEntity = world._spawn_unit(
			PLAYER, &"unit.worker", Vector3(tc_pos.x + 2.0, 0.0, tc_pos.z)
		) as SkirmishUnitEntity
		if fallback_worker != null:
			living_workers.append(fallback_worker)
	assert_true(not living_workers.is_empty(), "%s has a land worker for rejection check" % label)
	if living_workers.is_empty():
		return
	var land_worker: SkirmishUnitEntity = living_workers[0]
	var land_task_before: StringName = land_worker.get_worker_task()
	assert_false(
		world.request_gather(PLAYER, _id_array([land_worker.entity_id]), chosen.entity_id),
		"%s land worker cannot gather fish" % label
	)
	assert_true(feedback.has("Only fishing boats can gather fish."), "%s land fish rejection feedback" % label)
	assert_eq(land_worker.get_worker_task(), land_task_before, "%s rejected land order leaves task" % label)
	var land_node: ResourceNodeEntity = _nearest_land_node(world)
	if land_node != null:
		assert_false(
			world.request_gather(PLAYER, _id_array([boat.entity_id]), land_node.entity_id),
			"%s fishing boat cannot gather land nodes" % label
		)
		assert_true(feedback.has("Fishing boats can only gather fish."), "%s boat wrong-node feedback" % label)
		assert_eq(boat.get_worker_task(), &"idle", "%s rejected boat order leaves boat idle" % label)

	var food_before: int = int(world.get_player_resources(PLAYER)["food"])
	var fish_before: int = chosen.get_remaining()
	assert_true(
		world.request_gather(PLAYER, _id_array([boat.entity_id]), chosen.entity_id),
		"%s boat ordered to generated fish" % label
	)
	assert_eq(boat.get_worker_task(), &"gather", "%s boat gather task assigned" % label)
	var saw_cargo: bool = false
	var saw_dock_dropoff: bool = false
	var delivered: bool = false
	var water_violations: int = 0
	var y_error: float = 0.0
	for _step: int in range(1800):
		world.advance(0.1)
		var position: Vector3 = boat.global_position
		if not world.is_naval_water_position(
			position.x, position.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.01
		):
			water_violations += 1
		y_error = maxf(y_error, absf(position.y - world.get_water_level()))
		if boat.get_carried_kind() == &"food" and boat.get_carried_amount() > 0:
			saw_cargo = true
		if boat.get_dropoff_id() == dock.entity_id:
			saw_dock_dropoff = true
		if int(world.get_player_resources(PLAYER)["food"]) > food_before:
			delivered = true
			break
		if chosen.get_remaining() <= 0 and boat.get_worker_task() == &"idle":
			break
	assert_eq(water_violations, 0, "%s boat stays on navigable water every tick" % label)
	assert_less_equal(y_error, 0.001, "%s boat y stays at water level" % label)
	assert_true(saw_cargo, "%s boat carries food from fish" % label)
	assert_true(saw_dock_dropoff, "%s boat delivers to Dock" % label)
	assert_true(delivered, "%s food total increases after fishing" % label)
	assert_greater(float(fish_before - chosen.get_remaining()), 0.0, "%s fish shoal depletes" % label)
	assert_eq(boat.get_carried_amount(), 0, "%s boat unloads cargo" % label)
	world.request_stop(PLAYER, _id_array([boat.entity_id]))

	# Depleting the last fish removes the node, banks the final catch and stops.
	var fresh_fish: ResourceNodeEntity = world._spawn_resource_node(
		&"fish", 400, Vector2(spawn_pos.x, spawn_pos.z)
	)
	assert_not_null(fresh_fish, "%s fresh fish spawned" % label)
	if fresh_fish == null:
		return
	fresh_fish.take(fresh_fish.get_remaining() - 1)
	assert_eq(fresh_fish.get_remaining(), 1, "%s fresh fish reduced to 1" % label)
	var removed_ids: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed_ids.append(entity_id))
	var food_mid: int = int(world.get_player_resources(PLAYER)["food"])
	assert_true(
		world.request_gather(PLAYER, _id_array([boat.entity_id]), fresh_fish.entity_id),
		"%s boat ordered to nearly depleted fish" % label
	)
	var depleted_done: bool = _wait_until(
		world,
		func() -> bool:
			return (
				removed_ids.has(fresh_fish.entity_id)
				and int(world.get_player_resources(PLAYER)["food"]) > food_mid
			),
		120.0
	)
	assert_true(depleted_done, "%s depleted fish removed and final catch delivered" % label)
	assert_true(removed_ids.has(fresh_fish.entity_id), "%s depleted fish emits entity_removed" % label)
	assert_null(world.get_resource_node_by_id(fresh_fish.entity_id), "%s depleted fish unregistered" % label)
	# Depleted-node auto-retarget may already have assigned another reachable
	# fish shoal; cancel it explicitly before asserting the idle state.
	world.request_stop(PLAYER, _id_array([boat.entity_id]))
	assert_eq(boat.get_worker_task(), &"idle", "%s boat idle after stop/depletion" % label)
	assert_greater(
		float(int(world.get_player_resources(PLAYER)["food"]) - food_mid), 0.0,
		"%s final fish portion delivered" % label
	)

	# Second fishing boat from the same Dock; both fish the same shoal safely.
	var second_train: Dictionary = world.request_train(
		PLAYER, dock.entity_id, &"unit.fishing_boat"
	)
	assert_true(bool(second_train.get("ok", false)), "%s second fishing boat queued" % label)
	if bool(second_train.get("ok", false)):
		var second_spawned: bool = _wait_until(
			world, func() -> bool: return _fishing_boats(world).size() >= 2, 30.0
		)
		var boats: Array[SkirmishUnitEntity] = _fishing_boats(world)
		assert_true(second_spawned and boats.size() >= 2, "%s second fishing boat spawns" % label)
		if boats.size() >= 2:
			var second_boat: SkirmishUnitEntity = boats[1]
			assert_true(
				world.is_naval_water_position(
					second_boat.global_position.x, second_boat.global_position.z,
					SkirmishWorld.NAVAL_SPAWN_WATER_MARGIN - 0.01
				),
				"%s second boat spawns on navigable water" % label
			)
			var multi_fish: ResourceNodeEntity = world._spawn_resource_node(
				&"fish", 400, Vector2(spawn_pos.x, spawn_pos.z)
			)
			assert_not_null(multi_fish, "%s multi-boat fish spawned" % label)
			if multi_fish != null:
				assert_true(
					world.can_naval_reach(
						Vector2(boat.global_position.x, boat.global_position.z),
						Vector2(spawn_pos.x, spawn_pos.z)
					) and world.can_naval_reach(
						Vector2(second_boat.global_position.x, second_boat.global_position.z),
						Vector2(spawn_pos.x, spawn_pos.z)
					),
					"%s both boats can reach shared fish" % label
				)
				var multi_food_before: int = int(world.get_player_resources(PLAYER)["food"])
				assert_true(
					world.request_gather(
						PLAYER,
						_id_array([boat.entity_id, second_boat.entity_id]),
						multi_fish.entity_id
					),
					"%s both boats ordered to fish" % label
				)
				var cargo_seen: Dictionary = {}
				var multi_violations: int = 0
				for _step: int in range(900):
					world.advance(0.1)
					for active: SkirmishUnitEntity in [boat, second_boat]:
						var p: Vector3 = active.global_position
						if not world.is_naval_water_position(
							p.x, p.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.01
						):
							multi_violations += 1
						if active.get_carried_amount() > 0:
							cargo_seen[active.entity_id] = true
				assert_eq(multi_violations, 0, "%s both boats stay on navigable water" % label)
				assert_true(cargo_seen.has(boat.entity_id), "%s first boat catches fish" % label)
				assert_true(cargo_seen.has(second_boat.entity_id), "%s second boat catches fish" % label)
				assert_greater(float(multi_fish.get_max_amount() - multi_fish.get_remaining()), 0.0, "%s shared fish depletes" % label)
				assert_greater(
					float(int(world.get_player_resources(PLAYER)["food"]) - multi_food_before), 0.0,
					"%s multiple boats deliver food" % label
				)


func test_naval_route_around_island_and_disconnected_pond_guard() -> void:
	# 1) Ocean sea map: a boat crosses around its island; path stays on water.
	var sea_def: MapDefinition = MapGenerator.generate_for_match(29, &"duel", 2, null, &"sea")
	var sea_world: SkirmishWorld = await _create_world_for_definition(sea_def)
	if sea_world == null:
		return
	_deposit(sea_world, 600, 100, 100, 200)
	var spawn_anchor := Vector2(sea_def.spawn_points[0].x, sea_def.spawn_points[0].y)
	var land_index: int = _land_index_at(sea_def, spawn_anchor)
	var bounds: Rect2 = sea_world.get_bounds().grow(-1.0)
	var point_a := Vector2.INF
	var point_b := Vector2.INF
	for step: int in range(32):
		var angle_a: float = TAU * float(step) / 32.0
		var angle_b: float = angle_a + PI
		var radius_a: float = TerrainShape.land_edge_radius(sea_def, land_index, angle_a) + 3.0
		var radius_b: float = TerrainShape.land_edge_radius(sea_def, land_index, angle_b) + 3.0
		var center: Vector2 = sea_def.land_centers[land_index]
		var cand_a: Vector2 = center + Vector2(cos(angle_a), sin(angle_a)) * radius_a
		var cand_b: Vector2 = center + Vector2(cos(angle_b), sin(angle_b)) * radius_b
		if not bounds.has_point(cand_a) or not bounds.has_point(cand_b):
			continue
		if not sea_world.is_naval_water_position(cand_a.x, cand_a.y, 0.9):
			continue
		if not sea_world.is_naval_water_position(cand_b.x, cand_b.y, 0.9):
			continue
		point_a = cand_a
		point_b = cand_b
		break
	assert_true(is_finite(point_a.x) and is_finite(point_b.x), "sea island has opposite water points")
	if is_finite(point_a.x) and is_finite(point_b.x):
		var boat: SkirmishUnitEntity = sea_world._spawn_unit(
			PLAYER, &"unit.fishing_boat", Vector3(point_a.x, 0.0, point_a.y)
		) as SkirmishUnitEntity
		assert_not_null(boat, "sea routing boat spawned")
		if boat != null:
			var via: Array[Vector3] = sea_world.plan_naval_route(point_a, point_b)
			assert_true(not via.is_empty(), "naval route around island has waypoints")
			assert_true(
				sea_world.can_naval_reach(point_a, point_b),
				"naval route around island reports reachable"
			)
			var target := Vector3(point_b.x, 0.0, point_b.y)
			assert_true(
				sea_world.request_move(PLAYER, _id_array([boat.entity_id]), target),
				"boat move around island accepted"
			)
			var violations: int = 0
			var arrived: bool = false
			for _step: int in range(500):
				sea_world.advance(0.1)
				var p: Vector3 = boat.global_position
				if not sea_world.is_naval_water_position(
					p.x, p.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.01
				):
					violations += 1
				if (
					boat.get_task() == &"idle"
					and Vector2(p.x - point_b.x, p.z - point_b.y).length() <= 0.8
				):
					arrived = true
					break
			assert_eq(violations, 0, "boat never leaves navigable water routing around island")
			assert_true(arrived, "boat reaches opposite island shore by water route")

	# 2) Ponds map: a fish shoal in a disconnected pond is rejected cleanly.
	var ponds_def: MapDefinition = MapGenerator.generate_for_match(11, &"duel", 2, null, &"ponds")
	var ponds_world: SkirmishWorld = await _create_world_for_definition(ponds_def)
	if ponds_world == null:
		return
	_deposit(ponds_world, 600, 100, 100, 200)
	assert_true(ponds_def.extra_water_centers.size() >= 2, "ponds map has multiple ponds")
	if ponds_def.extra_water_centers.size() < 2:
		return
	var own_center: Vector2 = ponds_def.extra_water_centers[0]
	var other_center: Vector2 = ponds_def.extra_water_centers[1]
	var own_boat: SkirmishUnitEntity = ponds_world._spawn_unit(
		PLAYER, &"unit.fishing_boat", Vector3(own_center.x, 0.0, own_center.y)
	) as SkirmishUnitEntity
	assert_not_null(own_boat, "pond boat spawned")
	if own_boat == null:
		return
	var boat_xz := Vector2(own_boat.global_position.x, own_boat.global_position.z)
	var other_fish: ResourceNodeEntity = ponds_world._spawn_resource_node(
		&"fish", 400, other_center
	)
	assert_not_null(other_fish, "other-pond fish spawned")
	if other_fish == null:
		return
	assert_true(
		ponds_world.is_naval_water_position(other_center.x, other_center.y, 0.9),
		"other pond centre is navigable water"
	)
	assert_false(
		ponds_world.can_naval_reach(boat_xz, other_center),
		"separate pond is not reachable by water"
	)
	var feedback: Array[String] = []
	ponds_world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedback.append(message))
	assert_false(
		ponds_world.request_gather(PLAYER, _id_array([own_boat.entity_id]), other_fish.entity_id),
		"unreachable pond fish order rejected"
	)
	assert_true(feedback.has("No water route to that fish shoal."), "unreachable fish feedback shown")
	assert_eq(own_boat.get_worker_task(), &"idle", "rejected fish order leaves boat idle")
	var own_fish: ResourceNodeEntity = ponds_world._spawn_resource_node(&"fish", 400, own_center)
	assert_not_null(own_fish, "own-pond fish spawned")
	if own_fish != null:
		assert_true(
			ponds_world.request_gather(PLAYER, _id_array([own_boat.entity_id]), own_fish.entity_id),
			"same-pond fish order accepted"
		)


func _find_far_inland(definition: MapDefinition, bounds: Rect2) -> Vector2:
	var step: float = 3.0
	var y: float = bounds.position.y + 2.0
	while y <= bounds.end.y - 2.0:
		var x: float = bounds.position.x + 2.0
		while x <= bounds.end.x - 2.0:
			var point := Vector2(x, y)
			if (
				TerrainShape.water_distance(definition, x, y) > 6.0
				and not TerrainShape.is_river(definition, x, y, 0.5)
				and TerrainShape.is_land(definition, x, y)
			):
				return point
			x += step
		y += step
	return Vector2(INF, INF)
