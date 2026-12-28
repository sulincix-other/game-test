extends "res://tests/framework/test_case.gd"
## Headless integration tests for the worker-tended Field in the real
## SkirmishWorld on TestValleyMap: build + completion, request validation,
## worker harvest/deliver/resume loop, depletion feedback, wood-funded auto
## renewal (immediate and deferred), EventBus topics, destruction safety, two
## workers on one field and the Farmer specialization bonus.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


func after_each() -> void:
	EventBus.reset()


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestFieldWorld"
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


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _floor_units(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if not unit.is_worker():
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
	for ring: int in range(1, 14):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			var check: Dictionary = world.can_place_building(player_id, building_id, candidate, false)
			if bool(check["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _build_field(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	var camp: BuildingEntity = _town_center(world, player_id)
	PrerequisiteFixture.ensure_prerequisites(world, player_id, &"building.field", camp.global_position)
	var position: Vector3 = _find_open_position(world, player_id, &"building.field", camp.global_position)
	assert_true(is_finite(position.x), "no open position for building.field")
	if not is_finite(position.x):
		return null
	var worker_ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		worker_ids.append(worker.entity_id)
	var result: Dictionary = world.request_build(player_id, worker_ids, &"building.field", position)
	assert_true(bool(result["ok"]), "request_build field: %s" % str(result["reason"]))
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 800:
		world.advance(STEP)
		guard += 1
	return building


func _find_node(root: Node, node_name: String) -> Node3D:
	if root == null:
		return null
	for child: Node in root.get_children():
		if child is Node3D and String(child.name) == node_name:
			return child as Node3D
		var nested: Node3D = _find_node(child, node_name)
		if nested != null:
			return nested
	return null


func _set_wood(world: SkirmishWorld, player_id: int, wood: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	var current: int = inventory.get_amount(ResourceInventory.WOOD)
	if current > wood:
		inventory.spend_cost({"wood": current - wood})
	elif current < wood:
		inventory.add(ResourceInventory.WOOD, wood - current)


func _force_deplete(world: SkirmishWorld, field: BuildingEntity, player_id: int = PLAYER) -> void:
	var field_state: FieldState = field.get_field_state()
	field_state.take(field_state.get_remaining())
	world.handle_field_depleted(field, player_id)


func _advance_until(world: SkirmishWorld, predicate: Callable, max_steps: int) -> int:
	var steps: int = 0
	while steps < max_steps and not world.is_match_over() and not bool(predicate.call()):
		world.advance(STEP)
		steps += 1
	return steps


# --- Build + completion ------------------------------------------------------

func test_build_field_completes_ready_with_full_capacity_and_visual_swap() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_true(world.is_building_unlocked(PLAYER, &"building.field"), "Field unlocks in Outpost age")
	var camp: BuildingEntity = _town_center(world, PLAYER)
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.field", camp.global_position)
	var position: Vector3 = _find_open_position(world, PLAYER, &"building.field", camp.global_position)
	assert_true(is_finite(position.x))
	var wood_before: int = int(world.get_player_resources(PLAYER)["wood"])
	var result: Dictionary = world.request_build(
		PLAYER, _ids([_workers(world)[0].entity_id]), &"building.field", position
	)
	assert_true(bool(result["ok"]), "request_build field: %s" % str(result["reason"]))
	var field: BuildingEntity = result["building"] as BuildingEntity
	assert_not_null(field)
	if field == null:
		return
	var field_wood_cost: int = int(world.get_building_definition(&"building.field").get_cost().get("wood", 0))
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), wood_before - field_wood_cost, "Field costs %d wood" % field_wood_cost)
	assert_false(field.is_constructed())
	assert_true(field.is_field())
	assert_not_null(field.get_field_state())
	var site: Dictionary = world.get_field_state(field.entity_id)
	assert_eq(site["state"], FieldState.STATE_DEPLETED, "construction site starts depleted")
	assert_eq(site["remaining"], 0)
	assert_eq(site["capacity"], 150)
	assert_eq(site["renew_wood_cost"], 20)
	assert_almost_eq(float(site["renew_seconds_total"]), 12.0)
	assert_eq(site["entity_id"], field.entity_id)
	assert_eq(site["player_id"], PLAYER)
	var crops: Node3D = _find_node(field.get_visual_root(), "FieldCrops")
	var stubble: Node3D = _find_node(field.get_visual_root(), "FieldStubble")
	assert_not_null(crops, "FieldCrops group exists in the model")
	assert_not_null(stubble, "FieldStubble group exists in the model")
	if crops != null and stubble != null:
		assert_false(crops.visible, "crops hidden on unfinished field")
		assert_true(stubble.visible, "stubble shown on unfinished field")
	var steps: int = _advance_until(world, func() -> bool: return field.is_constructed(), 400)
	assert_true(field.is_constructed(), "field completed by the worker (steps=%d)" % steps)
	var ready: Dictionary = world.get_field_state(field.entity_id)
	assert_eq(ready["state"], FieldState.STATE_READY)
	assert_eq(ready["remaining"], 150)
	assert_eq(ready["capacity"], 150)
	assert_almost_eq(float(ready["renew_progress"]), 1.0)
	if crops != null and stubble != null:
		assert_true(crops.visible, "crops visible once the field is ready")
		assert_false(stubble.visible, "stubble hidden once the field is ready")
	assert_true(world.get_field_state(camp.entity_id).is_empty(), "non-field returns empty state")
	assert_true(world.get_field_state(999999).is_empty(), "unknown id returns empty state")
	var snapshot_keys: Array = ready.keys()
	for key: String in [
		"state", "remaining", "capacity", "renew_seconds_left", "renew_seconds_total",
		"renew_progress", "renew_wood_cost", "entity_id", "player_id",
	]:
		assert_true(snapshot_keys.has(key), "field snapshot has '%s'" % key)


# --- Request validation ------------------------------------------------------

func test_request_work_field_validation_and_feedback() -> void:
	var world: SkirmishWorld = await _create_world()
	var feedbacks: Array[String] = []
	world.feedback.connect(func(_player_id: int, message: String, _is_error: bool) -> void:
		feedbacks.append(message))
	var field: BuildingEntity = _build_field(world)
	var enemy_field: BuildingEntity = _build_field(world, ENEMY)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var militia: SkirmishUnitEntity = _floor_units(world)[0]
	assert_not_null(field)
	assert_not_null(enemy_field)
	if field == null or enemy_field == null:
		return
	feedbacks.clear()
	assert_false(world.request_work_field(PLAYER, _ids([militia.entity_id]), field.entity_id), "soldiers cannot tend fields")
	assert_true(feedbacks.has("Only workers can tend fields."), "soldier rejection feedback: %s" % str(feedbacks))
	assert_false(world.request_work_field(PLAYER, [] as Array[int], field.entity_id), "needs a worker")
	assert_false(world.request_work_field(PLAYER, _ids([workers[0].entity_id]), 999999), "unknown entity rejected")
	assert_false(world.request_work_field(PLAYER, _ids([workers[0].entity_id]), camp.entity_id), "campfire is not a field")
	assert_false(world.request_work_field(PLAYER, _ids([workers[0].entity_id]), enemy_field.entity_id), "enemy field rejected")
	assert_false(world.request_work_field(ENEMY, _ids([workers[0].entity_id]), field.entity_id), "foreign worker rejected")
	assert_eq(workers[0].get_worker_task(), &"idle", "rejected requests leave the worker idle")
	# Under-construction field rejects tending requests.
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.field", camp.global_position)
	var position: Vector3 = _find_open_position(world, PLAYER, &"building.field", camp.global_position)
	var site_result: Dictionary = world.request_build(PLAYER, _ids([workers[0].entity_id]), &"building.field", position)
	assert_true(bool(site_result["ok"]), "second field placed: %s" % str(site_result["reason"]))
	var site: BuildingEntity = site_result["building"] as BuildingEntity
	assert_not_null(site)
	if site != null:
		assert_false(world.request_work_field(PLAYER, _ids([workers[0].entity_id]), site.entity_id), "unfinished field rejected")
		assert_eq(workers[0].get_worker_task(), &"build", "worker keeps building the site")
	# Valid request assigns every selected worker to the ready field.
	assert_true(world.request_work_field(PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]), field.entity_id))
	for worker: SkirmishUnitEntity in workers:
		assert_eq(worker.get_worker_task(), &"gather")
		assert_eq(worker.get_task_target_id(), field.entity_id, "field id is the gather target")


# --- Worker harvest / deliver / resume --------------------------------------

func test_worker_harvests_field_delivers_food_and_resumes() -> void:
	var world: SkirmishWorld = await _create_world()
	var field: BuildingEntity = _build_field(world)
	if field == null:
		return
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var start_food: int = int(world.get_player_resources(PLAYER)["food"])
	var start_wood: int = int(world.get_player_resources(PLAYER)["wood"])
	assert_true(world.request_work_field(PLAYER, _ids([worker.entity_id]), field.entity_id))
	var saw_food_cargo: bool = false
	var saw_harvest_phase: bool = false
	var steps: int = 0
	while int(world.get_player_resources(PLAYER)["food"]) == start_food and steps < 600:
		world.advance(STEP)
		steps += 1
		if worker.get_carried_amount() > 0 and worker.get_carried_kind() == &"food":
			saw_food_cargo = true
		if worker.get_gather_phase() == SkirmishUnitEntity.PHASE_HARVEST:
			saw_harvest_phase = true
	assert_true(int(world.get_player_resources(PLAYER)["food"]) > start_food, "worker delivered field food (steps=%d)" % steps)
	assert_true(saw_food_cargo, "worker carried food from the field")
	assert_true(saw_harvest_phase, "worker reached the field and harvested")
	var after_first: Dictionary = world.get_field_state(field.entity_id)
	assert_less_equal(float(after_first["remaining"]), 140.0, "field remaining decreased by at least one load")
	assert_true(field.get_field_state().is_ready(), "field still has food after the first delivery")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), start_wood, "harvesting never spends wood")
	# Worker auto-resumes on the field after delivering (carry loop).
	var resumed: bool = false
	steps = 0
	while steps < 700 and int(world.get_player_resources(PLAYER)["food"]) < start_food + 20:
		world.advance(STEP)
		steps += 1
		if (
			int(world.get_player_resources(PLAYER)["food"]) >= start_food + 10
			and worker.get_worker_task() == &"gather"
			and worker.get_task_target_id() == field.entity_id
			and worker.get_gather_phase() == SkirmishUnitEntity.PHASE_TO_NODE
		):
			resumed = true
		if int(world.get_player_resources(PLAYER)["food"]) >= start_food + 20:
			break
	assert_true(int(world.get_player_resources(PLAYER)["food"]) >= start_food + 20, "second load delivered")
	assert_true(resumed, "worker resumed tending the field after delivering")
	assert_less_equal(float(world.get_field_state(field.entity_id)["remaining"]), 130.0, "two loads removed from the field")

# --- Depletion, wood auto-spend, renewal ------------------------------------

func test_field_depletion_spends_wood_and_renews_after_timer() -> void:
	var world: SkirmishWorld = await _create_world()
	var field: BuildingEntity = _build_field(world)
	if field == null:
		return
	_set_wood(world, PLAYER, 100)
	var feedbacks: Array[String] = []
	world.feedback.connect(func(_player_id: int, message: String, _is_error: bool) -> void:
		feedbacks.append(message))
	var depleted: Array[int] = []
	var renew_started: Array = []
	var renewed: Array[int] = []
	world.field_depleted.connect(func(building: BuildingEntity) -> void: depleted.append(building.entity_id))
	world.field_renew_started.connect(func(building: BuildingEntity, wood: int) -> void:
		renew_started.append([building.entity_id, wood]))
	world.field_renewed.connect(func(building: BuildingEntity) -> void: renewed.append(building.entity_id))
	var bus_depleted: Array[Dictionary] = []
	var bus_started: Array[Dictionary] = []
	var bus_renewed: Array[Dictionary] = []
	EventBus.subscribe(&"field_depleted", func(payload: Dictionary) -> void: bus_depleted.append(payload))
	EventBus.subscribe(&"field_renew_started", func(payload: Dictionary) -> void: bus_started.append(payload))
	EventBus.subscribe(&"field_renewed", func(payload: Dictionary) -> void: bus_renewed.append(payload))
	var crops: Node3D = _find_node(field.get_visual_root(), "FieldCrops")
	var stubble: Node3D = _find_node(field.get_visual_root(), "FieldStubble")
	_force_deplete(world, field, PLAYER)
	# Immediate renewal: wood is spent on the same call.
	assert_eq(depleted, [field.entity_id], "field_depleted emitted once")
	assert_eq(renew_started.size(), 1, "field_renew_started emitted once")
	if renew_started.size() == 1:
		assert_eq(renew_started[0], [field.entity_id, 20], "renew_started carries wood spent")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 80, "20 wood auto-spent to replant")
	assert_eq(field.get_field_state().get_state(), FieldState.STATE_RENEWING)
	assert_true(field.get_field_state().is_renewing())
	assert_eq(field.get_field_state().get_remaining(), 0)
	if crops != null and stubble != null:
		assert_false(crops.visible, "crops hidden while renewing")
		assert_true(stubble.visible, "stubble visible while renewing")
	assert_eq(bus_depleted.size(), 1, "field_depleted EventBus topic published")
	if bus_depleted.size() == 1:
		var payload: Dictionary = bus_depleted[0]
		assert_eq(payload["building_id"], &"building.field")
		assert_eq(payload["entity_id"], field.entity_id)
		assert_eq(payload["player_id"], PLAYER)
		assert_eq(payload["capacity"], 150)
		assert_eq(payload["renew_wood_cost"], 20)
		assert_true(payload["position"] is Vector3, "field_depleted payload carries ground position")
	assert_eq(bus_started.size(), 1, "field_renew_started EventBus topic published")
	if bus_started.size() == 1:
		assert_eq(bus_started[0]["building_id"], &"building.field")
		assert_eq(bus_started[0]["entity_id"], field.entity_id)
		assert_eq(bus_started[0]["player_id"], PLAYER)
		assert_eq(bus_started[0]["wood_spent"], 20)
		assert_true(bus_started[0]["position"] is Vector3)
	assert_true(feedbacks.has("Spent 20 wood to replant the Field."), "replant feedback: %s" % str(feedbacks))
	assert_true(feedbacks.has("Field harvested clean. Replanting for 20 wood"), "depleted feedback: %s" % str(feedbacks))
	# Duplicate depletion reports never double-emit or double-spend.
	world.handle_field_depleted(field, PLAYER)
	assert_eq(depleted.size(), 1, "duplicate depletion ignored")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 80, "no double wood spend")
	# While renewing, tending requests are rejected with specific feedback.
	feedbacks.clear()
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_false(world.request_work_field(PLAYER, _ids([worker.entity_id]), field.entity_id))
	assert_true(feedbacks.has("The field is being replanted."), "renewing feedback: %s" % str(feedbacks))
	# Regrow timer: 12 s total.
	for _i: int in range(50):
		world.advance(STEP)
	var mid: Dictionary = world.get_field_state(field.entity_id)
	assert_eq(mid["state"], FieldState.STATE_RENEWING, "still renewing at 5 s")
	assert_almost_eq(float(mid["renew_seconds_left"]), 7.0, 0.05)
	assert_almost_eq(float(mid["renew_progress"]), 5.0 / 12.0, 0.02)
	assert_true(renewed.is_empty(), "not renewed before the timer elapses")
	for _i: int in range(71):
		world.advance(STEP)
	assert_eq(renewed, [field.entity_id], "field_renewed emitted once after 12 s")
	assert_true(field.get_field_state().is_ready())
	assert_eq(field.get_field_state().get_remaining(), 150, "renewal refills the field to full capacity")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 80, "renewal completion spends no extra wood")
	if crops != null and stubble != null:
		assert_true(crops.visible, "crops visible after renewal")
		assert_false(stubble.visible, "stubble hidden after renewal")
	assert_eq(bus_renewed.size(), 1, "field_renewed EventBus topic published")
	if bus_renewed.size() == 1:
		assert_eq(bus_renewed[0]["building_id"], &"building.field")
		assert_eq(bus_renewed[0]["entity_id"], field.entity_id)
		assert_eq(bus_renewed[0]["player_id"], PLAYER)
		assert_eq(bus_renewed[0]["remaining"], 150)
		assert_eq(bus_renewed[0]["capacity"], 150)
		assert_true(bus_renewed[0]["position"] is Vector3)
	assert_true(feedbacks.has("Field renewed: 150 food ready."), "renewed feedback: %s" % str(feedbacks))
	# Worker can be re-ordered onto the renewed field and harvest again.
	var start_food: int = int(world.get_player_resources(PLAYER)["food"])
	assert_true(world.request_work_field(PLAYER, _ids([worker.entity_id]), field.entity_id), "renewed field accepts workers")
	_advance_until(world, func() -> bool:
		return int(world.get_player_resources(PLAYER)["food"]) > start_food, 600)
	assert_true(int(world.get_player_resources(PLAYER)["food"]) > start_food, "worker harvested the renewed field")
	assert_true(field.get_field_state().get_remaining() < 150, "renewed field is being consumed again")


func test_field_without_wood_stays_depleted_then_auto_renews_when_affordable() -> void:
	var world: SkirmishWorld = await _create_world()
	var field: BuildingEntity = _build_field(world)
	if field == null:
		return
	_set_wood(world, PLAYER, 0)
	var feedbacks: Array[String] = []
	world.feedback.connect(func(_player_id: int, message: String, _is_error: bool) -> void:
		feedbacks.append(message))
	var depleted: Array[int] = []
	var renew_started: Array = []
	var renewed: Array[int] = []
	world.field_depleted.connect(func(building: BuildingEntity) -> void: depleted.append(building.entity_id))
	world.field_renew_started.connect(func(building: BuildingEntity, wood: int) -> void:
		renew_started.append([building.entity_id, wood]))
	world.field_renewed.connect(func(building: BuildingEntity) -> void: renewed.append(building.entity_id))
	_force_deplete(world, field, PLAYER)
	assert_eq(depleted.size(), 1, "depletion still announced when broke")
	assert_true(field.get_field_state().is_depleted(), "field stays depleted without wood")
	assert_true(renew_started.is_empty(), "renewal cannot start without wood")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 0)
	assert_true(
		feedbacks.has("Field exhausted. Not enough wood to replant (needs 20 wood)."),
		"broke feedback: %s" % str(feedbacks)
	)
	# 3 seconds (30 ticks) without wood: no renewal and no feedback spam.
	for _i: int in range(30):
		world.advance(STEP)
	assert_true(field.get_field_state().is_depleted(), "still depleted while wood is unaffordable")
	assert_true(renew_started.is_empty())
	assert_eq(depleted.size(), 1, "still a single depletion event while broke")
	var broke_lines: int = 0
	for line: String in feedbacks:
		if line.contains("Not enough wood to replant"):
			broke_lines += 1
	assert_eq(broke_lines, 1, "no repeated feedback while wood is unaffordable")
	feedbacks.clear()
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_false(world.request_work_field(PLAYER, _ids([worker.entity_id]), field.entity_id), "exhausted field rejects tending")
	assert_true(
		feedbacks.has("The field is exhausted: 20 wood is needed to replant it."),
		"exhausted feedback: %s" % str(feedbacks)
	)
	# Wood arrives: the next advance tick automatically starts the replant.
	world.deposit_resource(PLAYER, &"wood", 25)
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 25)
	assert_true(field.get_field_state().is_depleted(), "no renewal before the next world tick")
	world.advance(STEP)
	assert_eq(renew_started.size(), 1, "renewal auto-started on the next tick once affordable")
	if renew_started.size() == 1:
		assert_eq(renew_started[0], [field.entity_id, 20])
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 5, "exactly 20 wood spent")
	assert_true(field.get_field_state().is_renewing())
	_advance_until(world, func() -> bool: return not renewed.is_empty(), 200)
	assert_eq(renewed.size(), 1, "renewal completed")
	assert_true(field.get_field_state().is_ready())
	assert_eq(field.get_field_state().get_remaining(), 150)
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 5, "no additional wood spent during regrow")

# --- Destruction safety + concurrency + Farmer bonus ------------------------

func test_field_destroyed_during_renewing_spends_no_more_wood_and_workers_stop() -> void:
	var world: SkirmishWorld = await _create_world()
	var field: BuildingEntity = _build_field(world)
	if field == null:
		return
	var field_id: int = field.entity_id
	var worker: SkirmishUnitEntity = _workers(world)[0]
	_set_wood(world, PLAYER, 100)
	var start_food: int = int(world.get_player_resources(PLAYER)["food"])
	assert_true(world.request_work_field(PLAYER, _ids([worker.entity_id]), field_id))
	for _i: int in range(200):
		world.advance(STEP)
		if worker.get_carried_amount() >= 3:
			break
	var renewed: Array[int] = []
	world.field_renewed.connect(func(building: BuildingEntity) -> void: renewed.append(building.entity_id))
	_force_deplete(world, field, PLAYER)
	assert_true(field.get_field_state().is_renewing(), "renewal running before the field is destroyed")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 80)
	var cargo_before: int = worker.get_carried_amount()
	if cargo_before > 0:
		assert_eq(worker.get_carried_kind(), &"food")
	field.get_state().apply_damage(9999.0)
	assert_false(field.is_alive(), "field destroyed")
	assert_true(world.get_field_state(field_id).is_empty(), "destroyed field reports no field state")
	assert_null(world.get_building_by_id(field_id))
	for _i: int in range(150):
		world.advance(STEP)
	assert_true(renewed.is_empty(), "destroyed field never completes renewal")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), 80, "no further wood is spent after destruction")
	assert_eq(worker.get_worker_task(), &"idle", "worker stops once its field is gone")
	assert_eq(worker.get_carried_amount(), 0, "worker banks or clears cargo safely")
	assert_eq(
		int(world.get_player_resources(PLAYER)["food"]), start_food + cargo_before,
		"carried field food is still delivered after the field dies"
	)
	assert_true(world.request_work_field(PLAYER, _ids([worker.entity_id]), field_id) == false, "dead field rejects orders")


func test_two_workers_share_one_field_and_farmer_harvests_sixty_percent_faster() -> void:
	var world: SkirmishWorld = await _create_world()
	var field: BuildingEntity = _build_field(world)
	if field == null:
		return
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var farmer: SkirmishUnitEntity = workers[0]
	var generic: SkirmishUnitEntity = workers[1]
	var start_food: int = int(world.get_player_resources(PLAYER)["food"])
	var spec: Dictionary = world.request_specialize_worker(PLAYER, farmer.entity_id, &"worker.farmer")
	assert_true(bool(spec["ok"]), "farmer specialization: %s" % str(spec["reason"]))
	var farmer_rate: float = farmer.get_effective_gather_rate(FieldState.WORK_KIND)
	var generic_rate: float = generic.get_effective_gather_rate(FieldState.WORK_KIND)
	assert_greater(generic_rate, 0.0)
	assert_almost_eq(farmer_rate, generic_rate * 1.6, 0.001, "Farmer gets +60% on field work")
	assert_almost_eq(
		farmer.get_effective_gather_rate(&"stone"), generic.get_effective_gather_rate(&"stone") * 0.8, 0.001,
		"Farmer off-role drawback: stone mines 20% slower"
	)
	assert_almost_eq(
		float(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.farmer", FieldState.WORK_KIND)),
		1.6, 0.001, "farmer spec maps &'farm' to 1.6"
	)
	assert_almost_eq(float(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.farmer", &"farm")), 1.6, 0.001)
	# Park both workers within reach on opposite sides of the field footprint.
	farmer.global_position = field.global_position + Vector3(1.7, 0.0, 0.0)
	generic.global_position = field.global_position + Vector3(-1.7, 0.0, 0.0)
	world.snap_unit_to_ground(farmer)
	world.snap_unit_to_ground(generic)
	var depleted: Array[int] = []
	var renew_started: Array = []
	var renewed: Array[int] = []
	world.field_depleted.connect(func(building: BuildingEntity) -> void: depleted.append(building.entity_id))
	world.field_renew_started.connect(func(building: BuildingEntity, wood: int) -> void:
		renew_started.append([building.entity_id, wood]))
	world.field_renewed.connect(func(building: BuildingEntity) -> void: renewed.append(building.entity_id))
	assert_true(world.request_work_field(PLAYER, _ids([farmer.entity_id, generic.entity_id]), field.entity_id))
	var field_def: BuildingDefinition = world.get_building_definition(&"building.field")
	var field_wood_cost: int = int(field_def.get_cost().get("wood", 0))
	var farmer_fee_wood: int = int(world.get_worker_specialization_definition(&"worker.farmer").get_cost().get("wood", 0))
	var wood_after_fee: int = 200 - field_wood_cost - farmer_fee_wood
	assert_eq(
		int(world.get_player_resources(PLAYER)["wood"]), wood_after_fee,
		"field build spent %d and Farmer fee %d of 200 wood" % [field_wood_cost, farmer_fee_wood]
	)
	for _i: int in range(50):
		world.advance(STEP)
	var farmer_taken: int = farmer.get_carried_amount()
	var generic_taken: int = generic.get_carried_amount()
	assert_true(farmer_taken > 0 and generic_taken > 0, "both workers harvested within 5 s")
	assert_eq(farmer.get_carried_kind(), &"food")
	assert_eq(generic.get_carried_kind(), &"food")
	assert_greater(float(farmer_taken), float(generic_taken), "Farmer harvested more in the same window")
	assert_almost_eq(float(farmer_taken), float(generic_taken) * 1.6, 0.7, "harvest ratio follows the 1.6x bonus")
	assert_eq(
		int(world.get_field_state(field.entity_id)["remaining"]), 150 - farmer_taken - generic_taken,
		"field remaining reflects both harvesters"
	)
	_advance_until(world, func() -> bool: return not depleted.is_empty(), 1600)
	assert_eq(depleted.size(), 1, "two workers deplete the shared field exactly once")
	assert_eq(renew_started.size(), 1, "renewal auto-started once on depletion")
	var replant_wood: int = int(field_def.field_renew_wood_cost)
	assert_eq(renew_started[0], [field.entity_id, replant_wood])
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), wood_after_fee - replant_wood, "%d wood auto-spent for the replant" % replant_wood)
	var empty_state: Dictionary = world.get_field_state(field.entity_id)
	assert_eq(empty_state["remaining"], 0)
	assert_true(empty_state["state"] in [FieldState.STATE_RENEWING, FieldState.STATE_READY])
	# Every unit of the 150 food capacity is harvested and banked by the two workers.
	_advance_until(world, func() -> bool:
		return (
			farmer.get_worker_task() == &"idle" and generic.get_worker_task() == &"idle"
			and int(world.get_player_resources(PLAYER)["food"]) >= start_food + 150
		), 400)
	assert_eq(int(world.get_player_resources(PLAYER)["food"]), start_food + 150, "exactly 150 food harvested and delivered")
	assert_eq(farmer.get_carried_amount(), 0)
	assert_eq(generic.get_carried_amount(), 0)
	_advance_until(world, func() -> bool: return not renewed.is_empty(), 200)
	assert_eq(renewed.size(), 1, "renewal completed after regrow timer")
	var old_state: Dictionary = world.get_field_state(field.entity_id)
	assert_eq(old_state["state"], FieldState.STATE_READY)
	assert_eq(old_state["remaining"], 150, "refilled to full capacity after both workers cleaned it")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), wood_after_fee - replant_wood, "no extra wood spent during regrow")
	assert_eq(farmer.get_worker_task(), &"idle", "workers stay idle until re-ordered to the renewed field")
	assert_eq(generic.get_worker_task(), &"idle")
