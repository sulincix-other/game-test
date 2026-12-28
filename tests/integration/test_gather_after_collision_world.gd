extends "res://tests/framework/test_case.gd"
## Regression: solid building footprints must not stall gather/deliver loops.
## Generated-map Town Centers sit at an angle where workers returning cargo
## approach a footprint corner; collision stops them ~0.38 m from the OBB edge
## (3.5 m from centre) while the old radial delivery reach was only 3.1 m.
## Workers now measure arrival against the building OBB edge and keep the full
## gather -> deliver -> resume cycle on generated maps while buildings stay
## solid.

const PLAYER: int = 1
const STEP: float = 0.1
const BODY: float = SkirmishWorld.UNIT_BODY_RADIUS
const FOG_ON: Dictionary = {
	"fog_of_war_enabled": true,
	"fog_start_explored": false,
	"auto_attack_enabled": false,
	"heroes_enabled": false,
}


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _generated_definition(seed_value: int) -> MapDefinition:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var base_map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	var definition: MapDefinition = MapGenerator.create_definition(seed_value, base_map.definition)
	base_map.free()
	return definition


func _create_world(seed_value: int, options: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	map.rebuild_for_definition(_generated_definition(seed_value))
	var world := SkirmishWorld.new()
	world.name = "GatherAfterCollisionWorld"
	add_root_node(world)
	if options.is_empty():
		world.configure(map)
	else:
		world.configure(map, {}, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _town_center(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker() and unit.is_alive():
			result.append(unit)
	return result


func _ids(unit: SkirmishUnitEntity) -> Array[int]:
	return [unit.entity_id] as Array[int]


func _nearest_node(world: SkirmishWorld, kind: StringName, from: Vector3) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind != kind or not node.is_alive():
			continue
		var distance: float = _planar(node.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func test_generated_map_workers_complete_gather_deliver_cycles_for_every_kind() -> void:
	var world: SkirmishWorld = await _create_world(1)
	var tc: BuildingEntity = _town_center(world)
	assert_not_null(tc, "generated map Town Center exists")
	if tc == null:
		return
	var tc_obb: Dictionary = world.get_building_obb(tc)
	var kinds: Array[StringName] = [&"tree", &"wood", &"berry", &"gold", &"stone", &"sheep"]
	var workers: Array[SkirmishUnitEntity] = []
	var targets: Array[ResourceNodeEntity] = []
	var base_workers: Array[SkirmishUnitEntity] = _workers(world)
	assert_greater(float(base_workers.size()), 0.0, "starting workers spawned")
	for index: int in range(kinds.size()):
		var angle: float = TAU * float(index) / float(kinds.size())
		var spawn: Vector3 = tc.global_position + Vector3(cos(angle), 0.0, sin(angle)) * 3.9
		var worker: SkirmishUnitEntity = null
		if index < base_workers.size():
			worker = base_workers[index]
		else:
			worker = world._spawn_unit(PLAYER, &"unit.worker", spawn) as SkirmishUnitEntity
			if worker != null:
				world.snap_unit_to_ground(worker)
		assert_not_null(worker, "worker %d exists" % index)
		var node: ResourceNodeEntity = _nearest_node(world, kinds[index], tc.global_position)
		assert_not_null(node, "nearest %s exists" % String(kinds[index]))
		if worker == null or node == null:
			continue
		workers.append(worker)
		targets.append(node)
		assert_true(world.request_gather(PLAYER, _ids(worker), node.entity_id), "gather order accepted for %s" % String(kinds[index]))
	var start_resources: Dictionary = world.get_player_resources(PLAYER).duplicate()
	var start_remaining: Array[int] = []
	for node: ResourceNodeEntity in targets:
		start_remaining.append(node.get_remaining())
	var saw_cargo: Array[bool] = []
	var delivered: Array[bool] = []
	var deliver_stall: Array[int] = []
	var max_deliver_stall: Array[int] = []
	var last_pos: Array[Vector3] = []
	for index: int in range(workers.size()):
		saw_cargo.append(false)
		delivered.append(false)
		deliver_stall.append(0)
		max_deliver_stall.append(0)
		last_pos.append(workers[index].global_position)
	var entered_tc: bool = false
	var steps: int = 0
	while steps < 1500:
		var all_delivered: bool = true
		for index: int in range(workers.size()):
			var worker: SkirmishUnitEntity = workers[index]
			if worker.get_carried_amount() > 0:
				saw_cargo[index] = true
			elif saw_cargo[index]:
				delivered[index] = true
			if not delivered[index]:
				all_delivered = false
			if worker.get_worker_task() == &"deliver":
				if _planar(worker.global_position, last_pos[index]) < 0.0005:
					deliver_stall[index] += 1
				else:
					deliver_stall[index] = 0
				max_deliver_stall[index] = maxi(max_deliver_stall[index], deliver_stall[index])
			else:
				deliver_stall[index] = 0
			if FootprintCollision.circle_overlap(
				tc_obb, Vector2(worker.global_position.x, worker.global_position.z), BODY - 0.03
			):
				entered_tc = true
		if all_delivered:
			break
		world.advance(STEP)
		steps += 1
	for index: int in range(kinds.size()):
		assert_true(saw_cargo[index], "worker carried %s cargo" % String(kinds[index]))
		assert_true(delivered[index], "worker delivered %s cargo to the Town Center" % String(kinds[index]))
		assert_less_equal(float(max_deliver_stall[index]), 40.0, "worker delivering %s never stalled on the Town Center corner" % String(kinds[index]))
	assert_false(entered_tc, "gatherers never enter the solid Town Center footprint")
	var end_resources: Dictionary = world.get_player_resources(PLAYER)
	var expected_kind: Dictionary = {
		0: &"wood", 1: &"wood", 2: &"food", 3: &"gold", 4: &"stone", 5: &"food",
	}
	for index: int in range(kinds.size()):
		var res_kind: StringName = expected_kind[index] as StringName
		assert_greater(
			float(int(end_resources.get(res_kind, 0)) - int(start_resources.get(res_kind, 0))),
			0.0, "%s workers banked %s" % [String(kinds[index]), String(res_kind)]
		)
		assert_less_equal(float(targets[index].get_remaining()), float(start_remaining[index]), "%s node was depleted" % String(kinds[index]))


func test_starting_worker_gathers_and_deposits_with_fog_on_generated_map() -> void:
	var world: SkirmishWorld = await _create_world(7, FOG_ON)
	var tc: BuildingEntity = _town_center(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_not_null(tc)
	assert_not_null(worker)
	if tc == null or worker == null:
		return
	var wood_node: ResourceNodeEntity = _nearest_node(world, &"wood", tc.global_position)
	assert_not_null(wood_node)
	if wood_node == null:
		return
	var start_wood: int = int(world.get_player_resources(PLAYER).get("wood", 0))
	assert_true(world.request_gather(PLAYER, _ids(worker), wood_node.entity_id))
	var stalled_delivery: int = 0
	var last_pos: Vector3 = worker.global_position
	var steps: int = 0
	while steps < 900 and int(world.get_player_resources(PLAYER).get("wood", 0)) == start_wood:
		world.advance(STEP)
		steps += 1
		if worker.get_worker_task() == &"deliver":
			if _planar(worker.global_position, last_pos) < 0.0005:
				stalled_delivery += 1
			else:
				stalled_delivery = 0
		else:
			stalled_delivery = 0
		last_pos = worker.global_position
		assert_less_equal(float(stalled_delivery), 60.0, "fog-on worker does not stall while delivering")
	assert_less_equal(float(start_wood), float(int(world.get_player_resources(PLAYER).get("wood", 0)) - 1), "fog-on worker deposits wood")


func test_worker_builds_house_near_town_center_and_resumes_gather_delivery() -> void:
	var world: SkirmishWorld = await _create_world(1)
	var tc: BuildingEntity = _town_center(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_not_null(tc)
	assert_not_null(worker)
	if tc == null or worker == null:
		return
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 500)
	inventory.add(&"stone", 200)
	inventory.add(&"gold", 200)
	var site: Vector3 = tc.global_position + Vector3(4.6, 0.0, 4.6)
	var placement: Dictionary = world.request_build(PLAYER, _ids(worker), &"building.house", site)
	if not bool(placement.get("ok", false)):
		# Try a few deterministic rings for terrain/resource clearance.
		for distance: float in [5.2, 5.8, 6.4]:
			for angle_index: int in range(8):
				var angle: float = TAU * float(angle_index) / 8.0
				site = tc.global_position + Vector3(cos(angle), 0.0, sin(angle)) * distance
				placement = world.request_build(PLAYER, _ids(worker), &"building.house", site)
				if bool(placement.get("ok", false)):
					break
			if bool(placement.get("ok", false)):
				break
	assert_true(bool(placement.get("ok", false)), "house placement near Town Center accepted: %s" % str(placement))
	var house: BuildingEntity = placement.get("building") as BuildingEntity
	assert_not_null(house)
	if house == null:
		return
	var house_obb: Dictionary = world.get_building_obb(house)
	var inside_house: bool = false
	var completed: bool = false
	for _step: int in range(900):
		world.advance(STEP)
		if FootprintCollision.circle_overlap(
			house_obb, Vector2(worker.global_position.x, worker.global_position.z), BODY - 0.03
		):
			inside_house = true
		if house.is_constructed():
			completed = true
			break
	assert_true(completed, "worker completed the house near the Town Center")
	assert_false(inside_house, "builder stayed outside the house footprint")
	assert_true(world.is_position_blocked_by_building(house.global_position.x, house.global_position.z, BODY), "completed house blocks movement")
	# Worker resumes gathering and delivers past the new solid buildings.
	var wood_node: ResourceNodeEntity = _nearest_node(world, &"wood", tc.global_position)
	assert_not_null(wood_node)
	if wood_node == null:
		return
	var start_wood: int = int(world.get_player_resources(PLAYER).get("wood", 0))
	assert_true(world.request_gather(PLAYER, _ids(worker), wood_node.entity_id))
	var steps: int = 0
	while steps < 900 and int(world.get_player_resources(PLAYER).get("wood", 0)) == start_wood:
		world.advance(STEP)
		steps += 1
	assert_greater(float(int(world.get_player_resources(PLAYER).get("wood", 0)) - start_wood), 0.0, "worker gathers and delivers after building")


func test_field_worker_tends_field_and_deposits_food_at_town_center() -> void:
	var world: SkirmishWorld = await _create_world(7)
	var tc: BuildingEntity = _town_center(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_not_null(tc)
	assert_not_null(worker)
	if tc == null or worker == null:
		return
	var field_spot := Vector3.INF
	for distance: float in [6.0, 7.0, 8.0]:
		for angle_index: int in range(12):
			var angle: float = TAU * float(angle_index) / 12.0
			var candidate: Vector3 = tc.global_position + Vector3(cos(angle), 0.0, sin(angle)) * distance
			if not world.is_position_blocked_for_unit(candidate.x, candidate.z, 1.6, &"land") and world._is_resource_position_dry(candidate.x, candidate.z):
				field_spot = candidate
				break
		if is_finite(field_spot.x):
			break
	assert_true(is_finite(field_spot.x), "field spot near Town Center found")
	if not is_finite(field_spot.x):
		return
	var field: BuildingEntity = world._spawn_building(PLAYER, &"building.field", field_spot, true)
	assert_not_null(field)
	if field == null:
		return
	var start_food: int = int(world.get_player_resources(PLAYER).get("food", 0))
	assert_true(world.request_work_field(PLAYER, _ids(worker), field.entity_id), "work field order accepted")
	var steps: int = 0
	while steps < 900 and int(world.get_player_resources(PLAYER).get("food", 0)) == start_food:
		world.advance(STEP)
		steps += 1
	assert_greater(float(int(world.get_player_resources(PLAYER).get("food", 0)) - start_food), 0.0, "field worker deposits food at the Town Center")
