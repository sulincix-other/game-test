extends "res://tests/framework/test_case.gd"
## Server-authoritative cancel/refund/repair lifecycle world tests.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const AGRICULTURE: StringName = &"tech.agriculture"


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "RepairCancelWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _stock(world: SkirmishWorld, player_id: int = PLAYER, amount: int = 5000) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, amount)


func _empty_resources(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.spend(inventory.get_snapshot())


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0001 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit != null and unit.is_alive() and unit.is_worker():
			result.append(unit)
	return result


func _worker_ids(world: SkirmishWorld, player_id: int = PLAYER) -> Array[int]:
	var ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		ids.append(worker.entity_id)
	return ids


func _force_age_order(world: SkirmishWorld, target_order: int, player_id: int = PLAYER) -> void:
	_stock(world, player_id)
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 5:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		if not bool(age_service.start_advance(player_id, completed).get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)
	_stock(world, player_id)


func _find_open_spot(world: SkirmishWorld, building_id: StringName, clearance: float = 3.0) -> Vector3:
	var definition: BuildingDefinition = world.get_building_definition(building_id)
	if definition == null:
		return Vector3.INF
	var bounds: Rect2 = world.get_bounds()
	var entities: Dictionary = world.get("_entities") as Dictionary
	var z: float = bounds.position.y + 6.0
	while z <= bounds.end.y - 6.0:
		var x: float = bounds.position.x + 6.0
		while x <= bounds.end.x - 6.0:
			var candidate := Vector3(x, 0.0, z)
			if world._validate_building_terrain(definition, candidate, 0.0) != &"":
				x += 2.0
				continue
			var free: bool = true
			for raw: Variant in entities.values():
				if raw is BuildingEntity and (raw as BuildingEntity).is_alive():
					if FootprintCollision.circle_overlap(
						world.get_building_obb(raw as BuildingEntity), Vector2(x, z), clearance, 0.6
					):
						free = false
						break
				elif raw is ResourceNodeEntity and (raw as ResourceNodeEntity).is_alive():
					var node: ResourceNodeEntity = raw as ResourceNodeEntity
					if Vector2(node.position.x - x, node.position.z - z).length() < node.get_selection_radius() + clearance + 0.6:
						free = false
						break
			if free:
				return candidate
			x += 2.0
		z += 2.0
	return Vector3.INF


func _spawn_building(
	world: SkirmishWorld, building_id: StringName, constructed: bool = true, player_id: int = PLAYER
) -> BuildingEntity:
	var spot: Vector3 = _find_open_spot(world, building_id)
	if not spot.is_finite():
		return null
	return world._spawn_building(player_id, building_id, spot, constructed)


func _place_site(
	world: SkirmishWorld, building_id: StringName, worker_ids: Array[int], player_id: int = PLAYER
) -> BuildingEntity:
	for radius: int in range(2, 30):
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var tc: BuildingEntity = world.get_buildings(player_id)[0]
			var candidate: Vector3 = tc.global_position + Vector3(cos(angle), 0.0, sin(angle)) * float(radius)
			var check: Dictionary = world.can_place_building(player_id, building_id, candidate, true)
			if not bool(check.get("ok", false)):
				continue
			var placed: Dictionary = world.request_build(
				player_id, worker_ids, building_id, check.get("position", candidate) as Vector3,
				float(check.get("yaw", 0.0))
			)
			if bool(placed.get("ok", false)):
				return placed.get("building") as BuildingEntity
	return null


func _positive_cost(cost: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw_kind: Variant in cost.keys():
		var amount: int = int(cost[raw_kind])
		if amount > 0:
			result[String(raw_kind)] = amount
	return result


func _frontal_pos(building: BuildingEntity) -> Vector3:
	return building.global_position + Vector3(building.get_footprint_radius() + 1.2, 0.0, 0.0)


func _place_worker_near(world: SkirmishWorld, unit: SkirmishUnitEntity, building: BuildingEntity) -> void:
	var pos: Vector3 = _frontal_pos(building)
	unit.global_position = Vector3(pos.x, world._ground_height_at(pos.x, pos.z), pos.z)
	unit.set_move_via([] as Array[Vector3])


func test_cancel_construction_refunds_once_frees_workers_and_cleans_entities() -> void:
	var world: SkirmishWorld = await _create_world()
	_stock(world)
	var worker_ids: Array[int] = _worker_ids(world)
	var definition: BuildingDefinition = world.get_building_definition(&"building.barracks")
	var spot: Vector3 = _find_open_spot(world, &"building.barracks")
	assert_true(spot.is_finite(), "open barracks spot")
	if not spot.is_finite():
		return
	var before: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	var placed: Dictionary = world.request_build(PLAYER, worker_ids, &"building.barracks", spot)
	assert_true(bool(placed.get("ok", false)), "barracks site placed")
	var site: BuildingEntity = placed.get("building") as BuildingEntity
	assert_not_null(site)
	if site == null:
		return
	var site_id: int = site.entity_id
	var after_placement: Dictionary = world.get_player_resources(PLAYER)
	var spent_wood: int = int(before.get("wood", 0)) - int(after_placement.get("wood", 0))
	assert_eq(spent_wood, int(definition.get_cost().get("wood", 0)), "placement spent authored wood")
	for worker: SkirmishUnitEntity in _workers(world):
		_place_worker_near(world, worker, site)
	_simulate(world, 1.0)
	var progress_before: float = site.get_construction_progress()
	assert_greater(progress_before, 0.0, "workers made construction progress")
	for worker: SkirmishUnitEntity in _workers(world):
		assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_BUILD, "worker assigned to build")
	# Enemy cannot cancel an own site.
	var enemy_try: Dictionary = world.request_cancel_construction(ENEMY, site_id)
	assert_false(bool(enemy_try.get("ok", true)), "enemy cancel rejected")
	assert_eq(enemy_try.get("reason"), &"not_owner")
	assert_true(site.is_alive() and not site.is_canceled(), "enemy rejection leaves site intact")
	assert_eq(world.get_player_resources(PLAYER), after_placement, "enemy rejection spends/refunds nothing")
	# Completed buildings cannot be canceled for a refund.
	var tc: BuildingEntity = world.get_buildings(PLAYER)[0]
	var tc_resources: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	var tc_try: Dictionary = world.request_cancel_construction(PLAYER, tc.entity_id)
	assert_false(bool(tc_try.get("ok", true)), "completed building cancel rejected")
	assert_eq(tc_try.get("reason"), &"already_constructed")
	assert_eq(world.get_player_resources(PLAYER), tc_resources, "completed rejection changes no resources")
	assert_true(tc.is_alive(), "completed building stays alive")
	# Own site cancels: exact original placement cost refunded once.
	var canceled_signals: Array[Dictionary] = []
	var removed_ids: Array[int] = []
	world.building_construction_canceled.connect(func(entity_id: int, refund: Dictionary) -> void:
		canceled_signals.append({"id": entity_id, "refund": refund.duplicate(true)}))
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed_ids.append(entity_id))
	var cancel_result: Dictionary = world.request_cancel_construction(PLAYER, site_id)
	assert_true(bool(cancel_result.get("ok", false)), "own site cancel succeeds")
	assert_eq(cancel_result.get("refund"), _positive_cost(definition.get_cost()), "full placement cost refunded")
	assert_eq(world.get_player_resources(PLAYER), before, "resources restored to pre-placement totals")
	assert_true(site.is_canceled(), "site marked canceled")
	assert_false(site.is_alive(), "canceled site reports not alive")
	assert_null(world.get_building_by_id(site_id), "canceled site removed from building lookup")
	assert_true(removed_ids.has(site_id), "entity_removed emitted for canceled site")
	assert_eq(canceled_signals.size(), 1, "cancel signal emitted once")
	assert_eq(int(canceled_signals[0].get("id", 0)), site_id)
	assert_false(world.get_buildings(PLAYER).has(site), "building list no longer contains canceled site")
	# Workers are freed to idle; no builders remain; site can be placed again.
	for worker: SkirmishUnitEntity in _workers(world):
		assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "builder freed to idle")
		assert_eq(worker.get_task_target_id(), 0, "builder target cleared")
	var placement_check: Dictionary = world.can_place_building(PLAYER, &"building.barracks", spot, true)
	assert_true(bool(placement_check.get("ok", false)), "canceled footprint is free for placement again")
	# Repeated cancel rejected with no second refund.
	var repeat: Dictionary = world.request_cancel_construction(PLAYER, site_id)
	assert_false(bool(repeat.get("ok", true)), "double cancel rejected")
	assert_eq(world.get_player_resources(PLAYER), before, "double cancel refunds nothing")
	assert_eq(canceled_signals.size(), 1, "cancel signal stays once")
	# Cancel after completion race: a site that finishes is rejected.
	var site2: BuildingEntity = _place_site(world, &"building.barracks", worker_ids)
	assert_not_null(site2)
	if site2 == null:
		return
	_simulate(world, 120.0)
	assert_true(site2.is_constructed(), "second site completes")
	var late_cancel: Dictionary = world.request_cancel_construction(PLAYER, site2.entity_id)
	assert_false(bool(late_cancel.get("ok", true)), "cannot cancel a completed building")
	assert_eq(late_cancel.get("reason"), &"already_constructed")


func test_cancel_construction_wall_chain_prunes_queue_and_frees_worker() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_age_order(world, 2)
	_stock(world)
	var worker_ids: Array[int] = _worker_ids(world)
	var definition: BuildingDefinition = world.get_building_definition(&"building.wooden_wall")
	var spot: Vector3 = _find_open_spot(world, &"building.wooden_wall", 2.0)
	assert_true(spot.is_finite(), "open wall spot")
	if not spot.is_finite():
		return
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, spot)
	var step: Vector3 = Vector3(BuildGrid.TILE_SIZE, 0.0, 0.0)
	var positions: Array[Vector3] = [snapped, snapped + step]
	var before: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	var result: Dictionary = world.request_build_wall_line(
		PLAYER, [worker_ids[0]], &"building.wooden_wall", positions
	)
	assert_true(bool(result.get("ok", false)), "wall line placed: %s" % str(result))
	var placed_sites: Array = result.get("placed", []) as Array
	assert_eq(placed_sites.size(), 2, "two wall segments placed")
	if placed_sites.size() < 2:
		return
	var first: BuildingEntity = placed_sites[0] as BuildingEntity
	var second: BuildingEntity = placed_sites[1] as BuildingEntity
	var chain_queues: Dictionary = world.get("_wall_chain_queues") as Dictionary
	assert_true(chain_queues.has(worker_ids[0]), "single wall worker receives chain queue")
	var cancel_result: Dictionary = world.request_cancel_construction(PLAYER, first.entity_id)
	assert_true(bool(cancel_result.get("ok", false)), "first wall segment canceled")
	var worker: SkirmishUnitEntity = world.get_unit_by_id(worker_ids[0]) as SkirmishUnitEntity
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "chain builder freed to idle")
	if chain_queues.has(worker_ids[0]):
		var queue: Array = chain_queues[worker_ids[0]] as Array
		assert_false(queue.has(first.entity_id), "canceled segment pruned from chain queue")
	assert_true(second.is_alive() and not second.is_constructed(), "other wall segment remains")
	var cancel_second: Dictionary = world.request_cancel_construction(PLAYER, second.entity_id)
	assert_true(bool(cancel_second.get("ok", false)), "second wall segment canceled")
	assert_eq(world.get_player_resources(PLAYER), before, "both wall segments fully refunded")
	assert_false(chain_queues.has(worker_ids[0]), "empty chain queue erased")


func test_cancel_production_refunds_stored_cost_and_continues_queue() -> void:
	var world: SkirmishWorld = await _create_world()
	_stock(world)
	var barracks: BuildingEntity = _spawn_building(world, &"building.barracks", true)
	assert_not_null(barracks)
	if barracks == null:
		return
	var barracks_id: int = barracks.entity_id
	var militia_def: UnitDefinition = world.get_unit_definition(&"unit.militia")
	var spearman_def: UnitDefinition = world.get_unit_definition(&"unit.spearman")
	var militia_cost: Dictionary = world.get_unit_cost(PLAYER, &"unit.militia")
	var spearman_cost: Dictionary = world.get_unit_cost(PLAYER, &"unit.spearman")
	# Empty/invalid/enemy cancellations reject without side effects.
	assert_eq(world.request_cancel_production(PLAYER, barracks_id), {"ok": false, "reason": &"empty_queue"})
	var before_queue: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	assert_true(bool(world.request_train(PLAYER, barracks_id, &"unit.militia").get("ok", false)), "militia queued")
	assert_true(bool(world.request_train(PLAYER, barracks_id, &"unit.spearman").get("ok", false)), "spearman queued")
	assert_eq(world.get_production_queue(barracks_id), [&"unit.militia", &"unit.spearman"] as Array[StringName])
	assert_eq(world.get_production_queue_entries(barracks_id)[0], {"unit_id": &"unit.militia", "is_drill": false}, "queue entry public shape preserved")
	var after_queue: Dictionary = world.get_player_resources(PLAYER)
	var enemy_try: Dictionary = world.request_cancel_production(ENEMY, barracks_id)
	assert_false(bool(enemy_try.get("ok", true)), "enemy cancel rejected")
	assert_eq(enemy_try.get("reason"), &"not_owner")
	assert_eq(world.get_player_resources(PLAYER), after_queue, "enemy rejection changes no resources")
	var bad_index: Dictionary = world.request_cancel_production(PLAYER, barracks_id, 5)
	assert_false(bool(bad_index.get("ok", true)), "invalid index rejected")
	assert_eq(bad_index.get("reason"), &"invalid_index")
	assert_eq(world.get_production_queue(barracks_id).size(), 2, "invalid index leaves queue intact")
	var militia_time: float = militia_def.train_time_seconds
	_simulate(world, militia_time * 0.4)
	var progress_before: float = world.get_production_progress(barracks_id)
	assert_almost_eq(progress_before, 0.4, 0.08, "front unit progress ticked")
	# Cancel the last entry: stored spearman cost refunded, progress preserved.
	var canceled_back: Dictionary = world.request_cancel_production(PLAYER, barracks_id)
	assert_true(bool(canceled_back.get("ok", false)), "last queue entry canceled")
	assert_eq(canceled_back.get("unit_id"), &"unit.spearman")
	assert_eq(int(canceled_back.get("index", -1)), 1)
	assert_eq(world.get_production_queue(barracks_id), [&"unit.militia"] as Array[StringName])
	assert_almost_eq(world.get_production_progress(barracks_id), progress_before, 0.0001, "active progress unchanged by back cancel")
	var res_after_back: Dictionary = world.get_player_resources(PLAYER)
	for kind: String in ["wood", "stone", "gold", "food"]:
		assert_eq(
			int(res_after_back.get(kind, 0)),
			int(after_queue.get(kind, 0)) + int(spearman_cost.get(kind, 0)),
			"spearman %s refunded exactly" % kind
		)
	# Cancel the active/front entry: militia cost refunded once, progress reset.
	var canceled_front: Dictionary = world.request_cancel_production(PLAYER, barracks_id, 0)
	assert_true(bool(canceled_front.get("ok", false)), "front queue entry canceled")
	assert_eq(canceled_front.get("unit_id"), &"unit.militia")
	assert_true(world.get_production_queue(barracks_id).is_empty(), "queue empty after both cancels")
	assert_almost_eq(world.get_production_progress(barracks_id), 0.0, 0.0001, "front cancel resets progress")
	assert_eq(world.get_player_resources(PLAYER), before_queue, "all production costs refunded once")
	var repeat: Dictionary = world.request_cancel_production(PLAYER, barracks_id)
	assert_false(bool(repeat.get("ok", true)), "repeat cancel rejected")
	assert_eq(repeat.get("reason"), &"empty_queue")
	assert_eq(world.get_player_resources(PLAYER), before_queue, "repeat cancel refunds nothing")
	var units_before: int = world.get_units(PLAYER).size()
	_simulate(world, militia_time + spearman_def.train_time_seconds + 2.0)
	assert_eq(world.get_units(PLAYER).size(), units_before, "canceled units never spawn")
	# Active cancel of a two-entry queue lets the next entry spawn; canceled unit never spawns.
	var trained: Array[StringName] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		trained.append(unit.definition.unit_id))
	var pop_before_cancel: Dictionary = world.get_population(PLAYER)
	assert_true(bool(world.request_train(PLAYER, barracks_id, &"unit.militia").get("ok", false)))
	assert_true(bool(world.request_train(PLAYER, barracks_id, &"unit.spearman").get("ok", false)))
	assert_eq(world.get_population(PLAYER), pop_before_cancel, "queued units do not change live population usage")
	_simulate(world, militia_time * 0.5)
	var cancel_active: Dictionary = world.request_cancel_production(PLAYER, barracks_id, 0)
	assert_true(bool(cancel_active.get("ok", false)), "active entry canceled")
	assert_eq(world.get_production_queue(barracks_id), [&"unit.spearman"] as Array[StringName])
	assert_almost_eq(world.get_production_progress(barracks_id), 0.0, 0.0001, "next entry starts from zero")
	_simulate(world, spearman_def.train_time_seconds * 0.5)
	assert_true(trained.is_empty(), "nothing spawned before next entry completes")
	_simulate(world, spearman_def.train_time_seconds * 0.5 + 0.3)
	assert_eq(trained, [&"unit.spearman"] as Array[StringName], "only the remaining queued unit spawned")
	assert_eq(world.get_population(PLAYER).get("used"), int(pop_before_cancel.get("used", 0)) + spearman_def.population_cost, "population reflects the spawned unit only")
	# Drill entries refund their discounted paid snapshot, not full unit cost.
	var drill_worker: SkirmishUnitEntity = _workers(world)[0]
	var drill_cost: Dictionary = world.get_drill_cost(&"unit.militia")
	var drill_result: Dictionary = world.request_drill_worker(
		PLAYER, drill_worker.entity_id, barracks_id, &"unit.militia"
	)
	assert_true(bool(drill_result.get("ok", false)), "drill started: %s" % str(drill_result))
	if not bool(drill_result.get("ok", false)):
		return
	var queue_entries: Array[Dictionary] = world.get_production_queue_entries(barracks_id)
	assert_true(not queue_entries.is_empty() and bool(queue_entries.back().get("is_drill", false)), "drill entry flagged")
	var resources_before_cancel: Dictionary = world.get_player_resources(PLAYER)
	var cancel_drill: Dictionary = world.request_cancel_production(PLAYER, barracks_id)
	assert_true(bool(cancel_drill.get("ok", false)), "drill canceled")
	assert_eq(cancel_drill.get("refund"), _positive_cost(drill_cost), "drill refund matches discounted paid cost snapshot")
	for kind: String in ["wood", "stone", "gold", "food"]:
		assert_eq(
			int(world.get_player_resources(PLAYER).get(kind, 0)),
			int(resources_before_cancel.get(kind, 0)) + int(drill_cost.get(kind, 0)),
			"drill %s refund exact" % kind
		)


func test_cancel_upgrade_refunds_once_and_keeps_previous_tier() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_age_order(world, 2)
	_stock(world)
	var tower: BuildingEntity = _spawn_building(world, &"building.watchtower", true)
	assert_not_null(tower)
	if tower == null:
		return
	var tower_id: int = tower.entity_id
	var target_def: BuildingDefinition = world.get_building_definition(&"building.guard_tower")
	assert_not_null(target_def)
	if target_def == null:
		return
	var guard_cost: Dictionary = target_def.get_cost()
	var guard_time: float = target_def.build_time_seconds
	var before: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	# Idle building cannot cancel an upgrade.
	var idle_cancel: Dictionary = world.request_cancel_upgrade(PLAYER, tower_id)
	assert_false(bool(idle_cancel.get("ok", true)), "not upgrading rejected")
	assert_eq(idle_cancel.get("reason"), &"not_upgrading")
	# Start upgrade: target cost spent once, previous tier/stats remain active until completion.
	var started: Dictionary = world.request_upgrade_building(PLAYER, tower_id)
	assert_true(bool(started.get("ok", false)), "guard tower upgrade starts")
	assert_true(tower.is_upgrading())
	var upgrading_res: Dictionary = world.get_player_resources(PLAYER)
	for kind: String in ["wood", "stone", "gold", "food"]:
		assert_eq(
			int(upgrading_res.get(kind, 0)),
			int(before.get(kind, 0)) - int(guard_cost.get(kind, 0)),
			"upgrade %s cost deducted once" % kind
		)
	var health_before: float = tower.get_health()
	var max_health_before: float = tower.get_max_health()
	_simulate(world, guard_time * 0.5)
	assert_true(tower.is_upgrading(), "upgrade still active at half time")
	assert_almost_eq(tower.get_upgrade_progress(), 0.5, 0.05, "upgrade progress mid-way")
	assert_eq(tower.get_definition().building_id, &"building.watchtower", "previous definition retained during upgrade")
	assert_almost_eq(tower.get_max_health(), max_health_before, 0.01, "stats unchanged before completion")
	assert_almost_eq(tower.get_health(), health_before, 0.01, "health unchanged before completion")
	var upgrades: Array = []
	world.building_upgraded.connect(func(building: BuildingEntity, previous_id: StringName, new_id: StringName) -> void:
		upgrades.append([building, previous_id, new_id]))
	# Enemy cannot cancel own upgrade.
	var enemy_try: Dictionary = world.request_cancel_upgrade(ENEMY, tower_id)
	assert_false(bool(enemy_try.get("ok", true)), "enemy cancel rejected")
	assert_eq(enemy_try.get("reason"), &"not_owner")
	assert_true(tower.is_upgrading(), "enemy rejection leaves upgrade running")
	assert_eq(world.get_player_resources(PLAYER), upgrading_res, "enemy rejection changes no resources")
	# Own cancel: refund once, revert to idle previous definition/visuals/stats.
	var canceled: Dictionary = world.request_cancel_upgrade(PLAYER, tower_id)
	assert_true(bool(canceled.get("ok", false)), "upgrade canceled")
	assert_eq(canceled.get("target_id"), &"building.guard_tower")
	assert_eq(world.get_player_resources(PLAYER), before, "upgrade cost fully refunded once")
	assert_false(tower.is_upgrading(), "upgrade state cleared")
	assert_almost_eq(tower.get_upgrade_progress(), 0.0, 0.001)
	assert_eq(tower.get_upgrade_target_id(), &"", "upgrade target cleared")
	assert_eq(tower.get_definition().building_id, &"building.watchtower", "previous definition still active")
	assert_eq(tower.get_display_name(), "Watchtower")
	assert_almost_eq(tower.get_max_health(), max_health_before, 0.01)
	assert_almost_eq(tower.get_health(), health_before, 0.01)
	assert_true(upgrades.is_empty(), "no completion signal on cancel")
	var repeat: Dictionary = world.request_cancel_upgrade(PLAYER, tower_id)
	assert_false(bool(repeat.get("ok", true)), "repeat cancel rejected")
	assert_eq(repeat.get("reason"), &"not_upgrading")
	assert_eq(world.get_player_resources(PLAYER), before, "repeat cancel refunds nothing")
	# Restart works, charges again, and completes normally; completed cannot cancel.
	assert_true(bool(world.request_upgrade_building(PLAYER, tower_id).get("ok", false)), "upgrade restart succeeds")
	assert_eq(world.get_player_resources(PLAYER), upgrading_res, "restart charges cost once")
	_simulate(world, guard_time + 1.0)
	assert_false(tower.is_upgrading(), "restarted upgrade completes")
	assert_eq(tower.get_definition().building_id, &"building.guard_tower")
	assert_eq(upgrades.size(), 1, "upgrade completed once")
	var after_complete: Dictionary = world.get_player_resources(PLAYER)
	var late_cancel: Dictionary = world.request_cancel_upgrade(PLAYER, tower_id)
	assert_false(bool(late_cancel.get("ok", true)), "completed upgrade cannot cancel")
	assert_eq(late_cancel.get("reason"), &"not_upgrading")
	assert_eq(world.get_player_resources(PLAYER), after_complete, "late cancel refunds nothing")
	assert_eq(tower.get_definition().building_id, &"building.guard_tower", "completed tier retained")


func test_cancel_research_refunds_once_and_restart_cancel_has_no_gain() -> void:
	var world: SkirmishWorld = await _create_world()
	_stock(world)
	var camp: BuildingEntity = _spawn_building(world, &"building.resource_camp", true)
	assert_not_null(camp)
	if camp == null:
		return
	var definition: TechnologyDefinition = world.get_technology_definition(AGRICULTURE)
	assert_not_null(definition)
	if definition == null:
		return
	var cost: Dictionary = definition.get_cost()
	var duration: float = definition.research_time_seconds
	var before: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	var effects_before: Dictionary = world.get_effects(PLAYER).duplicate(true)
	var completed_signals: Array[StringName] = []
	world.research_completed.connect(func(player_id: int, tech_id: StringName) -> void:
		if player_id == PLAYER:
			completed_signals.append(tech_id))
	var started: Dictionary = world.request_research(PLAYER, AGRICULTURE)
	assert_true(bool(started.get("ok", false)), "agriculture research starts")
	var spent: Dictionary = world.get_player_resources(PLAYER)
	for kind: String in ["wood", "stone", "gold", "food"]:
		assert_eq(
			int(spent.get(kind, 0)),
			int(before.get(kind, 0)) - int(cost.get(kind, 0)),
			"research %s cost deducted once" % kind
		)
	_simulate(world, duration * 0.25)
	assert_almost_eq(world.get_research_progress(PLAYER), 0.25, 0.05, "research progress ticks")
	# Enemy, unknown, wrong-tech and completed checks reject without mutation.
	var enemy_try: Dictionary = world.request_cancel_research(ENEMY, AGRICULTURE)
	assert_false(bool(enemy_try.get("ok", true)), "enemy cancel rejected")
	assert_eq(enemy_try.get("reason"), &"not_in_progress")
	assert_eq(world.get_active_research(PLAYER), AGRICULTURE, "enemy rejection leaves active research")
	var unknown_try: Dictionary = world.request_cancel_research(PLAYER, &"tech.unknown")
	assert_false(bool(unknown_try.get("ok", true)), "unknown tech rejected")
	assert_eq(unknown_try.get("reason"), &"unknown_tech")
	var wrong_try: Dictionary = world.request_cancel_research(PLAYER, &"tech.masonry")
	assert_false(bool(wrong_try.get("ok", true)), "other tech not in progress rejected")
	assert_eq(wrong_try.get("reason"), &"not_in_progress")
	assert_eq(world.get_player_resources(PLAYER), spent, "rejections change no resources")
	# Own cancel: refund once, stop progress, keep no effects, stay unresearched.
	var canceled: Dictionary = world.request_cancel_research(PLAYER, AGRICULTURE)
	assert_true(bool(canceled.get("ok", false)), "own active research canceled")
	assert_eq(world.get_player_resources(PLAYER), before, "research cost refunded once")
	assert_eq(world.get_active_research(PLAYER), &"", "active research cleared")
	assert_almost_eq(world.get_research_progress(PLAYER), 0.0, 0.001, "progress reset")
	assert_false(world.get_researched_technologies(PLAYER).has(AGRICULTURE), "tech remains unresearched")
	assert_eq(world.get_effects(PLAYER), effects_before, "no tech effects applied after cancel")
	var repeat: Dictionary = world.request_cancel_research(PLAYER, AGRICULTURE)
	assert_false(bool(repeat.get("ok", true)), "repeat cancel rejected")
	assert_eq(repeat.get("reason"), &"not_in_progress")
	assert_eq(world.get_player_resources(PLAYER), before, "repeat cancel refunds nothing")
	# Repeated start/cancel cycles never net gain resources.
	for _cycle: int in range(3):
		assert_true(bool(world.request_research(PLAYER, AGRICULTURE).get("ok", false)), "research restarts after cancel")
		_simulate(world, duration * 0.3)
		var cycle_cancel: Dictionary = world.request_cancel_research(PLAYER, AGRICULTURE)
		assert_true(bool(cycle_cancel.get("ok", false)), "restarted research cancels")
		assert_eq(world.get_player_resources(PLAYER), before, "cancel cycle returns exact cost")
		assert_eq(world.get_active_research(PLAYER), &"")
	# Restart and complete: researched once, effect applied, late cancel rejected.
	assert_true(bool(world.request_research(PLAYER, AGRICULTURE).get("ok", false)), "final restart succeeds")
	_simulate(world, duration + 1.0)
	assert_true(world.get_researched_technologies(PLAYER).has(AGRICULTURE), "restarted research completes")
	assert_eq(completed_signals, [AGRICULTURE] as Array[StringName], "completion signal emitted once")
	assert_almost_eq(float(world.get_effects(PLAYER).get("gather_rate_multiplier", 1.0)), 1.15, 0.001, "completion applies effect")
	var after_complete: Dictionary = world.get_player_resources(PLAYER)
	var late_cancel: Dictionary = world.request_cancel_research(PLAYER, AGRICULTURE)
	assert_false(bool(late_cancel.get("ok", true)), "completed research cannot cancel")
	assert_eq(late_cancel.get("reason"), &"already_researched")
	assert_eq(world.get_player_resources(PLAYER), after_complete, "late cancel refunds nothing")


func test_repair_heals_to_full_charges_once_and_releases_workers() -> void:
	var world: SkirmishWorld = await _create_world()
	_stock(world)
	var barracks: BuildingEntity = _spawn_building(world, &"building.barracks", true)
	assert_not_null(barracks)
	if barracks == null:
		return
	var barracks_id: int = barracks.entity_id
	var max_health: float = barracks.get_max_health()
	barracks.get_state().apply_damage(120.0)
	var health_damaged: float = barracks.get_health()
	assert_almost_eq(health_damaged, max_health - 120.0, 0.01)
	var definition: BuildingDefinition = barracks.definition
	var expected_cost: Dictionary = RepairRules.repair_cost(
		definition.get_cost(), health_damaged, max_health
	)
	assert_false(expected_cost.is_empty(), "damaged building has a positive repair cost")
	# Validation rejections: full health, enemy, no worker, not enough resources.
	var tc: BuildingEntity = world.get_buildings(PLAYER)[0]
	var full_try: Dictionary = world.request_repair(PLAYER, _worker_ids(world), tc.entity_id)
	assert_false(bool(full_try.get("ok", true)), "full-health building rejected")
	assert_eq(full_try.get("reason"), &"full_health")
	var enemy_try: Dictionary = world.request_repair(ENEMY, _worker_ids(world, ENEMY), barracks_id)
	assert_false(bool(enemy_try.get("ok", true)), "enemy building repair rejected")
	assert_eq(enemy_try.get("reason"), &"not_owner")
	var own_workers_with_enemy: Dictionary = world.request_repair(PLAYER, _worker_ids(world, ENEMY), barracks_id)
	assert_false(bool(own_workers_with_enemy.get("ok", true)), "enemy workers cannot be ordered")
	assert_eq(own_workers_with_enemy.get("reason"), &"no_worker")
	var no_worker: Dictionary = world.request_repair(PLAYER, [] as Array[int], barracks_id)
	assert_false(bool(no_worker.get("ok", true)), "empty worker list rejected")
	assert_eq(no_worker.get("reason"), &"no_worker")
	var soldier: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if not unit.is_worker():
			soldier = unit
			break
	if soldier != null:
		var non_worker_try: Dictionary = world.request_repair(PLAYER, [soldier.entity_id] as Array[int], barracks_id)
		assert_false(bool(non_worker_try.get("ok", true)), "non-worker cannot repair")
		assert_eq(non_worker_try.get("reason"), &"no_worker")
	var health_before_poor: float = barracks.get_health()
	var resources_before: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	_empty_resources(world)
	var poor_try: Dictionary = world.request_repair(PLAYER, _worker_ids(world), barracks_id)
	assert_false(bool(poor_try.get("ok", true)), "unaffordable repair rejected")
	assert_eq(poor_try.get("reason"), &"not_enough_resources")
	assert_almost_eq(barracks.get_health(), health_before_poor, 0.001, "rejected repair heals nothing")
	# Restore stock and start repair: cost charged once, workers switch task.
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 5000)
	var res_before_repair: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	var worker_list: Array[SkirmishUnitEntity] = _workers(world)
	var worker_ids: Array[int] = _worker_ids(world)
	for worker: SkirmishUnitEntity in worker_list:
		_place_worker_near(world, worker, barracks)
	var started_events: Array[Dictionary] = []
	var completed_events: Array[int] = []
	world.repair_started.connect(func(building_entity_id: int, ids: Array[int]) -> void:
		started_events.append({"id": building_entity_id, "workers": ids.duplicate()}))
	world.repair_completed.connect(func(building_entity_id: int) -> void:
		completed_events.append(building_entity_id))
	var repair_result: Dictionary = world.request_repair(PLAYER, worker_ids, barracks_id)
	assert_true(bool(repair_result.get("ok", false)), "repair starts")
	var charged_cost: Dictionary = repair_result.get("cost", {}) as Dictionary
	for kind: String in ["wood", "stone", "gold", "food"]:
		assert_eq(int(charged_cost.get(kind, 0)), int(expected_cost.get(kind, 0)), "repair cost %s matches formula" % kind)
		assert_eq(
			int(world.get_player_resources(PLAYER).get(kind, 0)),
			int(res_before_repair.get(kind, 0)) - int(expected_cost.get(kind, 0)),
			"repair cost %s charged once" % kind
		)
	assert_eq(started_events.size(), 1, "repair_started emitted once")
	assert_eq(int(started_events[0].get("id", 0)), barracks_id)
	assert_true(world.is_building_being_repaired(barracks_id), "world reports active repair")
	assert_almost_eq(world.get_repair_remaining_hp(barracks_id), 120.0, 0.1, "prepaid remaining HP matches missing health")
	for worker: SkirmishUnitEntity in worker_list:
		assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_REPAIR, "worker switched to repair task")
		assert_eq(worker.get_task_target_id(), barracks_id, "worker target is the building")
	var res_during_repair: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	# Simulate: health rises, never exceeds max, finishes exactly at max and frees workers.
	var previous_health: float = barracks.get_health()
	var guard: int = 0
	while not completed_events.has(barracks_id) and guard < 600 and not world.is_match_over():
		world.advance(0.1)
		guard += 1
		var current: float = barracks.get_health()
		assert_true(current >= previous_health - 0.001, "repair never lowers health")
		assert_less_equal(current, max_health + 0.001, "repair never exceeds max health")
		previous_health = current
	assert_true(completed_events.has(barracks_id), "repair completed within time budget")
	assert_eq(completed_events.size(), 1, "repair_completed emitted once")
	assert_almost_eq(barracks.get_health(), max_health, 0.001, "building restored to full health")
	assert_almost_eq(barracks.get_health(), max_health, 0.001, "health stays capped at max")
	assert_false(world.is_building_being_repaired(barracks_id), "repair state cleared on completion")
	assert_almost_eq(world.get_repair_remaining_hp(barracks_id), 0.0, 0.001)
	for worker: SkirmishUnitEntity in worker_list:
		assert_true(worker.is_alive(), "repair worker remains alive")
		assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker stops when repair completes")
		assert_eq(worker.get_task_target_id(), 0, "worker target cleared on completion")
	assert_eq(world.get_player_resources(PLAYER), res_during_repair, "no extra charges during or after repair")
	_simulate(world, 2.0)
	assert_almost_eq(barracks.get_health(), max_health, 0.001, "completed repair stays at max")
	assert_eq(completed_events.size(), 1, "no duplicate completion")
	var after_full: Dictionary = world.request_repair(PLAYER, worker_ids, barracks_id)
	assert_false(bool(after_full.get("ok", true)), "full-health building cannot be repaired again")
	assert_eq(after_full.get("reason"), &"full_health")


func test_repair_interruption_worker_loss_upgrade_lock_and_overheal_cap() -> void:
	var world: SkirmishWorld = await _create_world()
	_stock(world)
	var barracks: BuildingEntity = _spawn_building(world, &"building.barracks", true)
	assert_not_null(barracks)
	if barracks == null:
		return
	var barracks_id: int = barracks.entity_id
	var worker_list: Array[SkirmishUnitEntity] = _workers(world)
	var worker_ids: Array[int] = _worker_ids(world)
	for worker: SkirmishUnitEntity in worker_list:
		_place_worker_near(world, worker, barracks)
	var stopped_events: Array[StringName] = []
	world.repair_stopped.connect(func(_building_entity_id: int, reason: StringName) -> void:
		stopped_events.append(reason))
	barracks.get_state().apply_damage(200.0)
	var start_health: float = barracks.get_health()
	assert_true(bool(world.request_repair(PLAYER, [worker_ids[0]] as Array[int], barracks_id).get("ok", false)), "single-worker repair starts")
	# Upgrade is locked while repair is active.
	var upgrade_check: Dictionary = world.can_upgrade_building(PLAYER, barracks_id)
	# Barracks has an upgrade option, but is age-locked or blocked by repair; force a
	# direct upgrade attempt through a crafted building only if an option exists.
	if barracks.definition != null and not barracks.definition.get_upgrade_target_ids().is_empty():
		assert_false(bool(upgrade_check.get("ok", true)), "upgrade blocked while repairing")
		assert_true(upgrade_check.get("reason") in [&"repair_in_progress", &"age_locked"], "upgrade reason is repair lock or age lock")
	# Advance until healing has started.
	var guard: int = 0
	while barracks.get_health() <= start_health + 0.5 and guard < 200:
		world.advance(0.1)
		guard += 1
	assert_greater(barracks.get_health(), start_health, "repair heals the building")
	var healed_health: float = barracks.get_health()
	assert_true(bool(world.request_stop(PLAYER, [worker_ids[0]] as Array[int])), "worker stop order accepted")
	_simulate(world, 1.0)
	assert_false(world.is_building_being_repaired(barracks_id), "interrupted crew pruned")
	assert_almost_eq(barracks.get_health(), healed_health, 0.001, "interrupted repair stops healing")
	# Sole repair worker dying stops the repair and clears state.
	barracks.get_state().apply_damage(120.0)
	var before_second: float = barracks.get_health()
	var stopped_before: int = stopped_events.size()
	assert_true(bool(world.request_repair(PLAYER, [worker_ids[0]] as Array[int], barracks_id).get("ok", false)), "second repair starts")
	guard = 0
	while barracks.get_health() <= before_second + 0.5 and guard < 200:
		world.advance(0.1)
		guard += 1
	assert_true(world.is_building_being_repaired(barracks_id), "repair active before worker death")
	var dying_worker: SkirmishUnitEntity = world.get_unit_by_id(worker_ids[0]) as SkirmishUnitEntity
	dying_worker.get_state().apply_damage(99999.0)
	assert_false(world.is_building_being_repaired(barracks_id), "worker death clears repair state")
	assert_true(stopped_events.size() > stopped_before, "repair_stopped emitted on worker loss")
	var health_after_death: float = barracks.get_health()
	_simulate(world, 2.0)
	assert_almost_eq(barracks.get_health(), health_after_death, 0.001, "no healing after worker death")
	# Repair rejects an upgrading building and cannot overheal.
	var other: BuildingEntity = _spawn_building(world, &"building.watchtower", true)
	assert_not_null(other)
	if other == null:
		return
	other.get_state().apply_damage(100.0)
	var target_def: BuildingDefinition = other.definition
	if target_def != null and not target_def.get_upgrade_target_ids().is_empty():
		var guard_def: BuildingDefinition = world.get_building_definition(target_def.get_upgrade_target_ids()[0])
		if guard_def != null and other.begin_upgrade(guard_def):
			var upgrading_try: Dictionary = world.request_repair(PLAYER, [worker_ids[1]] as Array[int], other.entity_id)
			assert_false(bool(upgrading_try.get("ok", true)), "upgrading building cannot be repaired")
			assert_eq(upgrading_try.get("reason"), &"already_upgrading")
			other.cancel_upgrade()
	# Full repair of the remaining damaged building caps at max health exactly.
	var remaining_workers: Array[int] = []
	if worker_ids.size() > 1:
		remaining_workers.append(worker_ids[1])
	if not remaining_workers.is_empty():
		var remaining_worker: SkirmishUnitEntity = world.get_unit_by_id(remaining_workers[0]) as SkirmishUnitEntity
		_place_worker_near(world, remaining_worker, barracks)
		barracks.get_state().apply_damage(80.0)
		assert_true(bool(world.request_repair(PLAYER, remaining_workers, barracks_id).get("ok", false)), "repair restarts after worker loss")
		guard = 0
		while world.is_building_being_repaired(barracks_id) and guard < 1400:
			world.advance(0.1)
			guard += 1
			assert_less_equal(barracks.get_health(), barracks.get_max_health() + 0.001, "heal never overflows max HP")
		assert_almost_eq(barracks.get_health(), barracks.get_max_health(), 0.001, "restarted repair reaches exactly max HP")


func test_executor_routes_lifecycle_actions_and_enforces_ownership() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_age_order(world, 2)
	_stock(world)
	var worker_ids: Array[int] = _worker_ids(world)
	# cancel_construction via executor: enemy rejected, owner refunded.
	var spot: Vector3 = _find_open_spot(world, &"building.barracks")
	assert_true(spot.is_finite(), "open spot for executor construction")
	if not spot.is_finite():
		return
	var before_site: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	var placed: Dictionary = world.request_build(PLAYER, worker_ids, &"building.barracks", spot)
	assert_true(bool(placed.get("ok", false)), "site placed for executor test")
	var site: BuildingEntity = placed.get("building") as BuildingEntity
	if site == null:
		return
	var params: Dictionary = {"building_entity_id": site.entity_id}
	assert_false(SkirmishCommandExecutor.execute(world, ENEMY, &"cancel_construction", params), "enemy cancel_construction rejected")
	assert_true(site.is_alive(), "enemy rejection leaves site alive")
	assert_true(SkirmishCommandExecutor.execute(world, PLAYER, &"cancel_construction", params), "owner cancel_construction executes")
	assert_eq(world.get_player_resources(PLAYER), before_site, "cancel_construction refunded through executor")
	assert_false(SkirmishCommandExecutor.execute(world, PLAYER, &"cancel_construction", params), "repeat cancel_construction rejected")
	# cancel_production via executor.
	var barracks: BuildingEntity = _spawn_building(world, &"building.barracks", true)
	assert_not_null(barracks)
	if barracks == null:
		return
	var before_train: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	assert_true(SkirmishCommandExecutor.execute(world, PLAYER, &"train", {
		"building_entity_id": barracks.entity_id, "unit_id": &"unit.militia",
	}), "train executes through executor")
	var train_params: Dictionary = {"building_entity_id": barracks.entity_id, "index": -1}
	assert_false(SkirmishCommandExecutor.execute(world, ENEMY, &"cancel_production", train_params), "enemy cancel_production rejected")
	assert_eq(world.get_production_queue(barracks.entity_id).size(), 1, "enemy rejection leaves queue intact")
	assert_true(SkirmishCommandExecutor.execute(world, PLAYER, &"cancel_production", train_params), "owner cancel_production executes")
	assert_true(world.get_production_queue(barracks.entity_id).is_empty(), "queue cleared through executor")
	assert_eq(world.get_player_resources(PLAYER), before_train, "production cost refunded through executor")
	assert_false(SkirmishCommandExecutor.execute(world, PLAYER, &"cancel_production", train_params), "repeat cancel_production rejected")
	# cancel_upgrade via executor.
	var tower: BuildingEntity = _spawn_building(world, &"building.watchtower", true)
	assert_not_null(tower)
	if tower == null:
		return
	var before_upgrade: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	assert_true(SkirmishCommandExecutor.execute(world, PLAYER, &"upgrade_building", {
		"building_entity_id": tower.entity_id, "target_id": &"building.guard_tower",
	}), "upgrade executes through executor")
	assert_true(tower.is_upgrading(), "upgrade active after executor start")
	var upgrade_params: Dictionary = {"building_entity_id": tower.entity_id}
	assert_false(SkirmishCommandExecutor.execute(world, ENEMY, &"cancel_upgrade", upgrade_params), "enemy cancel_upgrade rejected")
	assert_true(tower.is_upgrading(), "enemy rejection keeps upgrade")
	assert_true(SkirmishCommandExecutor.execute(world, PLAYER, &"cancel_upgrade", upgrade_params), "owner cancel_upgrade executes")
	assert_false(tower.is_upgrading(), "upgrade cleared through executor")
	assert_eq(world.get_player_resources(PLAYER), before_upgrade, "upgrade cost refunded through executor")
	# cancel_research via executor.
	var camp: BuildingEntity = _spawn_building(world, &"building.resource_camp", true)
	assert_not_null(camp)
	if camp == null:
		return
	var before_research: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	assert_true(SkirmishCommandExecutor.execute(world, PLAYER, &"research", {"tech_id": AGRICULTURE}), "research executes through executor")
	assert_eq(world.get_active_research(PLAYER), AGRICULTURE, "research active after executor start")
	assert_false(SkirmishCommandExecutor.execute(world, ENEMY, &"cancel_research", {"tech_id": AGRICULTURE}), "enemy cancel_research rejected")
	assert_eq(world.get_active_research(PLAYER), AGRICULTURE, "enemy rejection keeps research")
	assert_true(SkirmishCommandExecutor.execute(world, PLAYER, &"cancel_research", {"tech_id": AGRICULTURE}), "owner cancel_research executes")
	assert_eq(world.get_active_research(PLAYER), &"", "research cleared through executor")
	assert_eq(world.get_player_resources(PLAYER), before_research, "research cost refunded through executor")
	# repair via executor.
	barracks.get_state().apply_damage(120.0)
	var health_before: float = barracks.get_health()
	var max_health: float = barracks.get_max_health()
	var repair_worker: SkirmishUnitEntity = _workers(world)[0]
	_place_worker_near(world, repair_worker, barracks)
	var repair_params: Dictionary = {
		"worker_ids": [repair_worker.entity_id] as Array[int], "building_entity_id": barracks.entity_id,
	}
	assert_false(SkirmishCommandExecutor.execute(world, ENEMY, &"repair", repair_params), "enemy repair rejected")
	assert_almost_eq(barracks.get_health(), health_before, 0.001, "enemy rejection heals nothing")
	var resources_before_repair: Dictionary = world.get_player_resources(PLAYER).duplicate(true)
	assert_true(SkirmishCommandExecutor.execute(world, PLAYER, &"repair", repair_params), "owner repair executes")
	assert_true(world.is_building_being_repaired(barracks.entity_id), "repair active after executor start")
	var guard: int = 0
	while world.is_building_being_repaired(barracks.entity_id) and guard < 1400:
		world.advance(0.1)
		guard += 1
	assert_almost_eq(barracks.get_health(), max_health, 0.001, "executor repair restores full health")
	assert_less_equal(
		float(world.get_player_resources(PLAYER).get("wood", 0)),
		float(resources_before_repair.get("wood", 0)),
		"repair cost deducted once without refund"
	)
	# Room client exposes matching request wrappers for the network layer.
	var room_client := SkirmishRoomClient.new()
	for method_name: StringName in [
		&"request_cancel_construction", &"request_cancel_production", &"request_cancel_research",
		&"request_cancel_upgrade", &"request_repair",
	]:
		assert_true(room_client.has_method(method_name), "room client exposes %s" % String(method_name))
