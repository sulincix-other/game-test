extends "res://tests/framework/test_case.gd"
## Integration tests for the garrison alarm in SkirmishWorld: effective aura
## chaining (TC + linked/transitive defensive towers), worker eligibility and
## capacity overflow, danger radius / 3 s damage memory / 5 s calm auto-release,
## snapshot restore (health/cargo/specialization/task), manual toggle/force,
## host-destroyed loss policy, invalid/unconstructed/eliminated/match-end resets.

const PLAYER: int = 1
const ENEMY: int = 2
const TC: StringName = &"building.town_center"
const WATCH: StringName = &"building.watchtower"
const GUARD: StringName = &"building.guard_tower"
const BARRACKS: StringName = &"building.barracks"


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "GarrisonAlarmWorld"
	add_root_node(world)
	world.configure(map, {}, {"auto_attack_enabled": false})
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _tc(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == TC:
			return building
	return null


func _spawn_building(
	world: SkirmishWorld, player_id: int, building_id: StringName,
	offset_from: Vector3, constructed: bool = true
) -> BuildingEntity:
	var position := Vector3(offset_from.x, 0.0, offset_from.z)
	var building: BuildingEntity = world.call(
		"_spawn_building", player_id, building_id, position, constructed
	) as BuildingEntity
	assert_not_null(building, "spawn %s" % String(building_id))
	return building


func _spawn_unit(
	world: SkirmishWorld, player_id: int, unit_id: StringName, spot: Vector3
) -> SkirmishUnitEntity:
	return world.call("_spawn_unit", player_id, unit_id, spot) as SkirmishUnitEntity


func _kill(entity: Node3D) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	if entity.has_method("get_state"):
		var state: UnitState = entity.call("get_state") as UnitState
		if state != null:
			state.apply_damage(state.get_max_health() + 1000.0)


func _clear_starting_workers(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			_kill(unit)


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.00001 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _own_workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _ring_spot(center: Vector3, radius: float, index: int, count: int) -> Vector3:
	var angle: float = TAU * float(index) / float(maxi(count, 1))
	return Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)


func _far_point(world: SkirmishWorld, center: Vector3, height: float) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var inset: float = 2.0
	var candidates: Array[Vector3] = [
		Vector3(bounds.position.x + inset, height, bounds.position.y + inset),
		Vector3(bounds.end.x - inset, height, bounds.position.y + inset),
		Vector3(bounds.position.x + inset, height, bounds.end.y - inset),
		Vector3(bounds.end.x - inset, height, bounds.end.y - inset),
	]
	var best: Vector3 = candidates[0]
	var best_dist: float = -1.0
	for candidate: Vector3 in candidates:
		var dist: float = Vector2(candidate.x - center.x, candidate.z - center.z).length()
		if dist > best_dist:
			best_dist = dist
			best = candidate
	return best


func test_call_shelters_only_eligible_workers_inside_aura_and_respects_capacity() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	var spawned_workers: Array[SkirmishUnitEntity] = []
	for index: int in range(12):
		var spot: Vector3 = _ring_spot(center, 5.0, index, 12)
		var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", spot)
		assert_not_null(worker, "worker %d spawned" % index)
		if worker != null:
			spawned_workers.append(worker)
	var soldier: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.militia", center + Vector3(4.0, 0.0, 0.0))
	var outside: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(20.0, 0.0, 0.0))
	var enemy_worker: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.worker", center + Vector3(5.0, 0.0, 2.0))
	var garrisoned_signal: Array = []
	var released_signal: Array = []
	var alarm_changes: Array = []
	world.workers_garrisoned.connect(func(pid: int, host: int, ids: Array[int]) -> void:
		garrisoned_signal.append([pid, host, ids])
	)
	world.workers_released.connect(func(pid: int, host: int, ids: Array[int], reason: StringName) -> void:
		released_signal.append([pid, host, ids, reason])
	)
	world.garrison_alarm_changed.connect(func(pid: int, hosts: Array[int], active: bool) -> void:
		alarm_changes.append([pid, hosts, active])
	)
	assert_true(world.can_call_garrison(PLAYER, []), "empty ids can call with own hosts")
	assert_eq(world.get_garrison_hosts(PLAYER), [tc.entity_id] as Array[int])
	var result: Dictionary = world.request_garrison_alarm(PLAYER, [], -1)
	assert_true(bool(result.get("ok", false)), "call accepted")
	assert_true(bool(result.get("active", false)), "alarm active")
	assert_eq(int(result.get("garrisoned", 0)), 10, "Town Center capacity 10 shelters ten workers")
	assert_eq(result.get("hosts"), [tc.entity_id] as Array[int])
	var state: Dictionary = world.get_garrison_state(tc.entity_id)
	assert_true(bool(state.get("active", false)))
	assert_eq(int(state.get("capacity", 0)), 10)
	assert_eq(int(state.get("worker_count", 0)), 10)
	assert_eq((state.get("workers", []) as Array).size(), 10)
	assert_eq(world.get_garrisoned_worker_ids(tc.entity_id).size(), 10)
	assert_eq(garrisoned_signal.size(), 1, "workers_garrisoned emitted once for the host")
	assert_eq((garrisoned_signal[0][2] as Array).size(), 10)
	assert_greater(float(alarm_changes.size()), 0.0, "alarm changed emitted on activation (and danger evaluation)")
	assert_true(bool(alarm_changes[0][2]), "first alarm change reports active")
	# Exactly 10 workers left the battlefield; 2 overflow + outside worker remain.
	assert_eq(_own_workers(world).size(), 3, "2 overflow + 1 outside worker stay on the battlefield")
	assert_true(world.get_unit_by_id(soldier.entity_id) != null, "soldier is never garrisoned")
	assert_true(world.get_unit_by_id(enemy_worker.entity_id) != null, "enemy worker is never garrisoned")
	assert_true(world.get_unit_by_id(outside.entity_id) != null, "outside-aura worker is unaffected")
	assert_eq(world.get_worker_garrison_host(outside.entity_id), 0)
	assert_eq(world.get_worker_garrison_host(soldier.entity_id), 0)
	assert_eq(world.get_worker_garrison_host(enemy_worker.entity_id), 0)
	# Every sheltered id maps back to the TC and is missing from the battlefield.
	for raw_id: Variant in (state.get("workers", []) as Array):
		var worker_id: int = int(raw_id)
		assert_eq(world.get_worker_garrison_host(worker_id), tc.entity_id)
		assert_null(world.get_unit_by_id(worker_id), "garrisoned worker removed from battlefield")
	# Toggle off with the same host id releases immediately.
	var release: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], -1)
	assert_true(bool(release.get("ok", false)), "dismiss accepted")
	assert_false(bool(release.get("active", true)), "alarm inactive after dismiss")
	assert_eq(int(release.get("released", 0)), 10, "all ten garrisoned workers released")
	assert_eq(world.get_garrisoned_worker_ids(tc.entity_id), [] as Array[int])
	assert_eq(released_signal.size(), 1)
	assert_eq(StringName(released_signal[0][3]), &"manual", "manual release reason")
	assert_eq(_own_workers(world).size(), 13, "10 released + 2 overflow + 1 outside")
	assert_eq(int(world.get_garrison_state(tc.entity_id).get("worker_count", -1)), 0)


func test_linked_tower_aura_expands_effective_aura_and_transitive_chain() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	var watch: BuildingEntity = _spawn_building(world, PLAYER, WATCH, center + Vector3(10.0, 0.0, 0.0))
	var guard: BuildingEntity = _spawn_building(world, PLAYER, GUARD, center + Vector3(16.0, 0.0, 0.0))
	var far_tower: BuildingEntity = _spawn_building(world, PLAYER, WATCH, center + Vector3(30.0, 0.0, 0.0))
	var aura: Dictionary = world.get_garrison_effective_aura(tc.entity_id)
	assert_eq(aura.get("linked_tower_ids"), [watch.entity_id, guard.entity_id] as Array[int], "watchtower and transitive guard tower linked; far tower excluded")
	assert_eq((aura.get("rings", []) as Array).size(), 3, "TC ring + linked tower rings")
	assert_almost_eq(float(aura.get("radius", 0.0)), 24.0, 0.01, "guard tower at 16 m + 8 m aura = 24 m effective reach")
	assert_eq((world.get_garrison_effective_aura(far_tower.entity_id).get("linked_tower_ids", []) as Array).size(), 0, "far tower cluster links nothing")
	# Worker only inside the linked tower aura (15.3 m from TC > TC's own 12 m).
	var linked_spot: Vector3 = center + Vector3(15.0, 0.0, 3.0)
	var linked_worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", linked_spot)
	assert_not_null(linked_worker)
	var dist_tc: float = Vector2(linked_worker.global_position.x - center.x, linked_worker.global_position.z - center.z).length()
	assert_greater(dist_tc, 12.0, "worker outside the TC's own 12 m circle")
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, world.get_buildings(PLAYER), linked_worker.global_position), "worker inside linked tower aura")
	var outside_worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(30.0, 0.0, 8.0))
	assert_not_null(outside_worker)
	var result: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_true(bool(result.get("ok", false)))
	assert_eq(int(result.get("garrisoned", 0)), 1, "worker in linked tower aura sheltered by TC alarm")
	assert_eq(world.get_worker_garrison_host(linked_worker.entity_id), tc.entity_id)
	assert_eq(world.get_worker_garrison_host(outside_worker.entity_id), 0, "worker outside every aura untouched")
	assert_true(world.get_unit_by_id(outside_worker.entity_id) != null)
	var state: Dictionary = world.get_garrison_state(tc.entity_id)
	assert_eq((state.get("linked_tower_ids", []) as Array).size(), 2)
	assert_almost_eq(float(state.get("danger_radius", 0.0)), 26.0, 0.01, "danger radius = effective 24 + 2")
	var release: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 0)
	assert_eq(int(release.get("released", 0)), 1)


func test_tower_only_anchor_calls_workers_in_its_linked_aura_chain() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	var watch: BuildingEntity = _spawn_building(world, PLAYER, WATCH, center + Vector3(20.0, 0.0, 0.0))
	var guard: BuildingEntity = _spawn_building(world, PLAYER, GUARD, center + Vector3(26.0, 0.0, 0.0))
	var watch_aura: Dictionary = world.get_garrison_effective_aura(watch.entity_id)
	assert_eq(watch_aura.get("linked_tower_ids"), [guard.entity_id] as Array[int], "watchtower links guard inside its aura")
	assert_eq((world.get_garrison_effective_aura(tc.entity_id).get("linked_tower_ids", []) as Array).size(), 0, "20 m watchtower is outside TC aura")
	# Worker only inside the guard tower's aura (beyond watchtower's 7 m own circle).
	var spot: Vector3 = center + Vector3(28.5, 0.0, 0.0)
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", spot)
	assert_not_null(worker)
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(watch, world.get_buildings(PLAYER), worker.global_position), "worker inside watch->guard chained aura")
	var result: Dictionary = world.request_garrison_alarm(PLAYER, [watch.entity_id], 1)
	assert_true(bool(result.get("ok", false)))
	assert_eq(result.get("hosts"), [watch.entity_id] as Array[int])
	assert_eq(int(result.get("garrisoned", 0)), 1, "tower-only alarm shelters chained-aura worker")
	assert_eq(world.get_worker_garrison_host(worker.entity_id), watch.entity_id)
	var state: Dictionary = world.get_garrison_state(watch.entity_id)
	assert_eq(int(state.get("capacity", 0)), 4, "Watchtower capacity 4")
	assert_eq(int(state.get("worker_count", 0)), 1)
	assert_almost_eq(float(world.get_garrison_effective_aura(watch.entity_id).get("radius", 0.0)), 14.0, 0.01, "guard at 6 m + 8 m aura = 14 m")


func test_worker_outside_aura_and_capacity_overflow_stay_on_battlefield() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	for index: int in range(10):
		_spawn_unit(world, PLAYER, &"unit.worker", _ring_spot(center, 4.5, index, 10))
	var watch: BuildingEntity = _spawn_building(world, PLAYER, WATCH, center + Vector3(12.0, 0.0, 0.0))
	# Watcher worker lies outside the TC's own 12 m circle but inside the linked
	# watchtower aura (TC at 0, watch at 12 m with 7 m radius reaches 19 m).
	var watcher_worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(17.0, 0.0, 1.0))
	assert_not_null(watcher_worker)
	var far_worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(0.0, 0.0, 22.0))
	assert_not_null(far_worker)
	# TC alarm uses its effective aura (watchtower aura included) but only its
	# own capacity 10: ten nearest workers fill it, linked-aura worker overflows.
	var result: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_true(bool(result.get("ok", false)))
	var tc_state: Dictionary = world.get_garrison_state(tc.entity_id)
	var watch_state: Dictionary = world.get_garrison_state(watch.entity_id)
	assert_eq(int(tc_state.get("worker_count", 0)), 10, "TC capacity 10 fills with nearest workers")
	assert_eq(int(watch_state.get("worker_count", 0)), 0, "linked tower host not active yet")
	assert_true(world.get_unit_by_id(watcher_worker.entity_id) != null, "overflow worker in linked aura stays on battlefield")
	assert_true(world.get_unit_by_id(far_worker.entity_id) != null, "far worker outside effective aura unaffected")
	# Activating the watchtower host shelters the overflow worker in its capacity 4.
	var watch_result: Dictionary = world.request_garrison_alarm(PLAYER, [watch.entity_id], 1)
	assert_true(bool(watch_result.get("ok", false)))
	watch_state = world.get_garrison_state(watch.entity_id)
	assert_eq(int(watch_state.get("worker_count", 0)), 1, "watchtower host shelters linked-aura overflow worker")
	assert_eq(world.get_worker_garrison_host(watcher_worker.entity_id), watch.entity_id)
	assert_true(world.get_unit_by_id(far_worker.entity_id) != null)
	# Five more workers inside the watchtower aura: only three more fit (cap 4).
	for index: int in range(5):
		_spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(13.0 + 0.4 * float(index), 0.0, -2.0))
	var refill: Dictionary = world.request_garrison_alarm(PLAYER, [watch.entity_id], 1)
	assert_true(bool(refill.get("ok", false)))
	assert_eq(int(world.get_garrison_state(watch.entity_id).get("worker_count", 0)), 4, "watchtower capacity 4 respected")
	var remaining_inside: int = 0
	for unit: SkirmishUnitEntity in _own_workers(world):
		if GarrisonAlarmRules.is_point_in_effective_aura(watch, world.get_buildings(PLAYER), unit.global_position):
			remaining_inside += 1
	assert_greater(float(remaining_inside), 0.0, "overflow workers stay on the battlefield inside the aura")
	assert_true(world.get_unit_by_id(far_worker.entity_id) != null, "far worker never pulled in")
	assert_eq(_own_workers(world).size(), 3, "2 overflow + 1 far worker remain on the battlefield")


func test_danger_keeps_alarm_and_calm_auto_releases_after_five_seconds() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(4.5, 0.0, 0.0))
	assert_not_null(worker)
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", center + Vector3(11.5, 0.0, 0.0))
	assert_not_null(enemy)
	var released: Array = []
	world.workers_released.connect(func(_pid: int, _host: int, ids: Array[int], reason: StringName) -> void:
		released.append([ids.size(), reason])
	)
	var result: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_true(bool(result.get("ok", false)))
	assert_eq(int(result.get("garrisoned", 0)), 1)
	var state: Dictionary = world.get_garrison_state(tc.entity_id)
	assert_true(bool(state.get("danger", false)), "hostile at 11.5 m is inside TC danger radius 14 m")
	assert_eq(float(state.get("calm_remaining", 0.0)), 5.0, "threat leaves calm window at 5.0 s")
	_advance(world, 2.0)
	state = world.get_garrison_state(tc.entity_id)
	assert_true(bool(state.get("active", false)), "alarm stays active while threatened")
	assert_true(bool(state.get("danger", false)), "danger flag true during threat")
	assert_eq(float(state.get("calm_remaining", 0.0)), 5.0, "threat ticks keep calm reset to 5.0")
	# Move the hostile far away: calm countdown starts but the host stays active.
	enemy.global_position = _far_point(world, center, enemy.global_position.y)
	assert_greater(Vector2(enemy.global_position.x - center.x, enemy.global_position.z - center.z).length(), 20.0, "hostile far outside danger radius")
	_advance(world, 4.0)
	state = world.get_garrison_state(tc.entity_id)
	assert_true(bool(state.get("active", false)), "still active after 4.0 calm seconds")
	assert_false(bool(state.get("danger", true)), "danger flag clears when threat gone")
	assert_almost_eq(float(state.get("calm_remaining", 0.0)), 1.0, 0.15, "calm countdown reached ~1.0 s")
	_advance(world, 1.2)
	state = world.get_garrison_state(tc.entity_id)
	assert_false(bool(state.get("active", true)), "auto-released after 5.0 calm seconds")
	assert_false(bool(state.get("danger", true)))
	assert_eq(float(state.get("calm_remaining", -1.0)), 0.0)
	assert_eq(state.get("workers", []) as Array, [] as Array)
	assert_eq(int(state.get("worker_count", -1)), 0)
	assert_eq(released.size(), 1, "workers_released emitted once on calm auto-release")
	assert_eq(StringName(released[0][1]), &"calm", "calm auto-release reason")
	assert_eq(int(released[0][0]), 1)
	var returned: Array[SkirmishUnitEntity] = _own_workers(world)
	assert_eq(returned.size(), 1, "worker respawned on release")
	if returned.size() == 1:
		var spot: Vector3 = returned[0].global_position
		assert_false(world.is_position_blocked_for_unit(spot.x, spot.z), "released worker placed on a free passable spot")
		var near: float = Vector2(spot.x - center.x, spot.z - center.z).length()
		assert_less_equal(near, 12.0, "released worker respawns near the host")


func test_hostile_damage_memory_keeps_danger_three_seconds_then_calm_releases() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(4.5, 0.0, 0.0))
	assert_not_null(worker)
	var enemy: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", center + Vector3(8.0, 0.0, 0.0))
	assert_not_null(enemy)
	var tc_health_before: float = tc.get_health()
	world._apply_damage_to_entity(tc, 20.0, enemy)
	assert_true(tc.get_health() < tc_health_before, "hostile damage applied to TC")
	enemy.global_position = _far_point(world, center, enemy.global_position.y)
	assert_greater(Vector2(enemy.global_position.x - center.x, enemy.global_position.z - center.z).length(), 20.0)
	# Activate the alarm at world time 0: damage memory threatens despite no nearby enemy.
	var result: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_true(bool(result.get("ok", false)))
	var state: Dictionary = world.get_garrison_state(tc.entity_id)
	assert_true(bool(state.get("danger", false)), "recent hostile damage keeps danger without visible enemy")
	_advance(world, 2.9)
	state = world.get_garrison_state(tc.entity_id)
	assert_true(bool(state.get("danger", false)), "danger persists at 2.9 s after damage")
	assert_true(bool(state.get("active", false)))
	assert_eq(float(state.get("calm_remaining", 0.0)), 5.0, "damage-threatened ticks keep calm at 5.0")
	_advance(world, 0.2)
	state = world.get_garrison_state(tc.entity_id)
	assert_false(bool(state.get("danger", true)), "damage memory expires after 3.0 s")
	assert_true(bool(state.get("active", false)), "calm grace starts after memory expiry")
	assert_almost_eq(float(state.get("calm_remaining", 0.0)), 4.8, 0.15, "0.2 s of calm consumed")
	_advance(world, 4.7)
	state = world.get_garrison_state(tc.entity_id)
	assert_true(bool(state.get("active", false)), "still active 4.9 calm seconds after memory expiry")
	_advance(world, 0.2)
	state = world.get_garrison_state(tc.entity_id)
	assert_false(bool(state.get("active", true)), "auto-released after full 5.0 s calm")
	assert_eq(_own_workers(world).size(), 1, "worker returned after damage-driven alarm")


func test_manual_toggle_force_and_restore_health_cargo_specialization_task() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(4.5, 0.0, 0.0))
	assert_not_null(worker)
	var old_id: int = worker.entity_id
	var wood_node: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"wood" and node.is_alive() and node.get_remaining() > 0:
			wood_node = node
			break
	assert_not_null(wood_node, "wood resource node exists")
	if wood_node == null:
		return
	var gather_ok: bool = world.request_gather(PLAYER, [old_id], wood_node.entity_id)
	assert_true(gather_ok, "worker ordered to gather")
	var spec_def: WorkerSpecializationDefinition = world.get_worker_specialization_definition(&"worker.lumberjack")
	assert_not_null(spec_def, "lumberjack specialization exists")
	assert_true(worker.apply_specialization(spec_def), "worker specialized as lumberjack")
	worker.set_carried(&"wood", 7)
	worker.get_state().apply_damage(worker.get_max_health() * 0.4)
	var saved_health: float = worker.get_health()
	assert_true(saved_health < worker.get_max_health(), "worker damaged before sheltering")
	var result: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_true(bool(result.get("ok", false)))
	assert_eq(world.get_garrisoned_worker_ids(tc.entity_id), [old_id] as Array[int])
	assert_null(world.get_unit_by_id(old_id), "sheltered worker entity removed from battlefield")
	assert_eq(world.get_worker_garrison_host(old_id), tc.entity_id)
	# force=1 is idempotent: keeps state active and does not duplicate snapshots.
	var again: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_true(bool(again.get("ok", false)))
	assert_true(bool(again.get("active", false)))
	assert_eq(int(again.get("garrisoned", 0)), 0, "already active host shelters nobody twice")
	assert_eq(world.get_garrisoned_worker_ids(tc.entity_id).size(), 1)
	# Toggle off releases and restores health, cargo, specialization and gather task.
	var release: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], -1)
	assert_true(bool(release.get("ok", false)))
	assert_false(bool(release.get("active", true)))
	assert_eq(int(release.get("released", 0)), 1)
	var restored_list: Array[SkirmishUnitEntity] = _own_workers(world)
	assert_eq(restored_list.size(), 1, "worker respawned")
	if restored_list.size() != 1:
		return
	var restored: SkirmishUnitEntity = restored_list[0]
	assert_not_null(restored, "restored worker exists")
	assert_almost_eq(restored.get_health(), saved_health, 0.01, "health restored")
	assert_eq(restored.get_specialization(), &"worker.lumberjack", "specialization restored")
	assert_eq(restored.get_carried_kind(), &"wood", "cargo kind restored")
	assert_eq(restored.get_carried_amount(), 7, "cargo amount restored")
	assert_eq(restored.get_worker_task(), SkirmishUnitEntity.TASK_GATHER, "gather task resumed")
	assert_eq(restored.get_task_target_id(), wood_node.entity_id, "gather target resumed")
	var spot: Vector3 = restored.global_position
	assert_false(world.is_position_blocked_for_unit(spot.x, spot.z), "restored worker on passable spot near host")
	# force=0 releases even when inactive (no-op success), force=1 re-activates.
	var idle_release: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 0)
	assert_true(bool(idle_release.get("ok", false)))
	assert_eq(int(idle_release.get("released", 0)), 0, "force release on inactive host releases nothing")
	# Snapshot with invalid target resumes idle instead of a stale order.
	var activate_again: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_true(bool(activate_again.get("ok", false)))
	assert_eq(int(activate_again.get("garrisoned", 0)), 1)
	var snapshots: Array = world._garrison_workers.get(tc.entity_id, []) as Array
	assert_eq(snapshots.size(), 1)
	if snapshots.size() == 1:
		(snapshots[0] as Dictionary)["task_target_id"] = 999999
		(snapshots[0] as Dictionary)["task"] = SkirmishUnitEntity.TASK_GATHER
	world.request_garrison_alarm(PLAYER, [tc.entity_id], 0)
	var after_invalid: Array[SkirmishUnitEntity] = _own_workers(world)
	assert_eq(after_invalid.size(), 1)
	if after_invalid.size() == 1:
		assert_eq(after_invalid[0].get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "invalid resume target falls back to idle")
		assert_eq(after_invalid[0].get_carried_amount(), 7, "cargo still preserved on idle fallback")


func test_host_destroyed_while_garrisoned_workers_are_lost() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	var watch: BuildingEntity = _spawn_building(world, PLAYER, WATCH, center + Vector3(20.0, 0.0, 0.0))
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(22.0, 0.0, 0.0))
	assert_not_null(worker)
	var old_id: int = worker.entity_id
	var released: Array = []
	world.workers_released.connect(func(_pid: int, host: int, ids: Array[int], reason: StringName) -> void:
		released.append([host, ids, reason])
	)
	var result: Dictionary = world.request_garrison_alarm(PLAYER, [watch.entity_id], 1)
	assert_true(bool(result.get("ok", false)))
	assert_eq(int(result.get("garrisoned", 0)), 1)
	assert_eq(world.get_worker_garrison_host(old_id), watch.entity_id)
	_kill(watch)
	assert_true(world.get_building_by_id(watch.entity_id) == null, "watchtower destroyed")
	assert_eq(world.get_garrisoned_worker_ids(watch.entity_id), [] as Array[int])
	assert_eq(world.get_worker_garrison_host(old_id), 0)
	assert_eq(released.size(), 1, "workers_released emitted for host loss")
	assert_eq(StringName(released[0][2]), &"host_destroyed", "host_destroyed reason")
	assert_eq(released[0][1] as Array[int], [old_id] as Array[int])
	assert_eq(_own_workers(world).size(), 0, "garrisoned worker lost with host; no respawn")
	assert_false(bool(world.get_garrison_state(watch.entity_id).get("active", true)), "destroyed host state cleared")
	assert_true(world.get_building_by_id(tc.entity_id) != null, "TC still stands and match continues")


func test_invalid_non_owner_unconstructed_eliminated_match_end_and_configure_resets() -> void:
	var world: SkirmishWorld = await _create_world()
	_clear_starting_workers(world)
	var tc: BuildingEntity = _tc(world)
	var center: Vector3 = tc.global_position
	var worker: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(4.5, 0.0, 0.0))
	assert_not_null(worker)
	# Invalid/non-owner/non-host/unconstructed targets are rejected without state change.
	var bad_player: Dictionary = world.request_garrison_alarm(99, [], 1)
	assert_false(bool(bad_player.get("ok", true)))
	assert_eq(StringName(bad_player.get("reason", &"")), &"invalid_player")
	var enemy_call: Dictionary = world.request_garrison_alarm(ENEMY, [tc.entity_id], 1)
	assert_false(bool(enemy_call.get("ok", true)), "enemy cannot target player TC")
	assert_eq(StringName(enemy_call.get("reason", &"")), &"no_hosts")
	var barracks: BuildingEntity = _spawn_building(world, PLAYER, BARRACKS, center + Vector3(14.0, 0.0, 0.0))
	var non_host: Dictionary = world.request_garrison_alarm(PLAYER, [barracks.entity_id], 1)
	assert_false(bool(non_host.get("ok", true)), "non-host building rejected")
	assert_eq(StringName(non_host.get("reason", &"")), &"no_hosts")
	assert_false(world.can_call_garrison(PLAYER, [barracks.entity_id]))
	var unbuilt_watch: BuildingEntity = _spawn_building(world, PLAYER, WATCH, center + Vector3(0.0, 0.0, 18.0), false)
	assert_false(world.get_garrison_hosts(PLAYER).has(unbuilt_watch.entity_id), "unbuilt tower not a valid host")
	assert_false(world.can_call_garrison(PLAYER, [unbuilt_watch.entity_id]))
	var unbuilt_call: Dictionary = world.request_garrison_alarm(PLAYER, [unbuilt_watch.entity_id], 1)
	assert_false(bool(unbuilt_call.get("ok", true)))
	assert_eq(StringName(unbuilt_call.get("reason", &"")), &"no_hosts")
	assert_true(world.can_call_garrison(PLAYER, [tc.entity_id]))
	assert_eq(world.get_garrison_effective_aura(barracks.entity_id).get("radius", -1.0), 0.0, "non-host aura is zero")
	assert_eq(int(world.get_garrison_state(barracks.entity_id).get("capacity", -1)), 0, "non-host capacity is zero")
	# Eliminated player cannot call; active alarm cleared via owner-elimination helper.
	assert_true(bool(world.request_garrison_alarm(PLAYER, [tc.entity_id], 1).get("ok", false)))
	assert_eq(world.get_garrisoned_worker_ids(tc.entity_id).size(), 1)
	world._eliminated_players[PLAYER] = true
	var eliminated_call: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_false(bool(eliminated_call.get("ok", true)))
	assert_eq(StringName(eliminated_call.get("reason", &"")), &"invalid_player")
	assert_false(world.can_call_garrison(PLAYER, []))
	world._eliminated_players.erase(PLAYER)
	var released_owner: Array = []
	world.workers_released.connect(func(_pid: int, _host: int, _ids: Array[int], reason: StringName) -> void:
		released_owner.append(reason)
	)
	world._clear_garrisons_for_player(PLAYER, &"owner_eliminated")
	assert_eq(released_owner, [&"owner_eliminated"] as Array, "owner elimination discards garrison with reason")
	assert_eq(world.get_worker_garrison_host(worker.entity_id), 0)
	assert_eq(_own_workers(world).size(), 0, "elimination path does not respawn workers")
	# Re-garrison then end match: all garrisons cleared with match_ended.
	var worker2: SkirmishUnitEntity = _spawn_unit(world, PLAYER, &"unit.worker", center + Vector3(4.5, 0.0, 0.0))
	assert_not_null(worker2)
	assert_true(bool(world.request_garrison_alarm(PLAYER, [tc.entity_id], 1).get("ok", false)))
	released_owner.clear()
	world._end_match(ENEMY)
	assert_eq(released_owner, [&"match_ended"] as Array, "match end discards garrisons with match_ended")
	assert_true(world.is_match_over())
	assert_eq(world.get_worker_garrison_host(worker2.entity_id), 0)
	var over_call: Dictionary = world.request_garrison_alarm(PLAYER, [tc.entity_id], 1)
	assert_false(bool(over_call.get("ok", true)))
	assert_eq(StringName(over_call.get("reason", &"")), &"match_over")
	# configure/start_match reset all garrison dictionaries.
	world._garrison_alarm_states[PLAYER] = {tc.entity_id: GarrisonAlarmRules.create_alarm_state()}
	world._garrison_workers[tc.entity_id] = [{"entity_id": 123}]
	world._garrison_worker_hosts[123] = tc.entity_id
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map2: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map2)
	await get_scene_tree().process_frame
	world.configure(map2, {}, {"auto_attack_enabled": false})
	assert_true(world._garrison_alarm_states.is_empty(), "configure clears alarm states")
	assert_true(world._garrison_workers.is_empty(), "configure clears saved workers")
	assert_true(world._garrison_worker_hosts.is_empty(), "configure clears worker-host map")
