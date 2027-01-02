extends "res://tests/framework/test_case.gd"
## AI decision cost bounds: route-planning order budget per AI tick (FIFO
## deferral, latest-order-wins, same-order skip), pipelined decision phases on
## live 30 Hz ticks, and unchanged determinism (same seed => same state).

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const OrderGateScript = preload("res://scripts/ai/ai_order_gate.gd")
const DecisionSchedulerScript = preload("res://scripts/ai/ai2_decision_scheduler.gd")
const StrategyDirectorScript = preload("res://scripts/ai/ai2_strategy_director.gd")
const TICK: float = 1.0 / 30.0


func _make_world(ai_enabled: bool) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiDecisionBudgetWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": true, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	return world


func _spawn_fighters(world: SkirmishWorld, count: int) -> Array[int]:
	var home: Vector3 = world.get_ai_controller(2)._get_own_town_center_position()
	var ids: Array[int] = []
	for ring: int in range(6, 20):
		for step: int in range(16):
			if ids.size() >= count:
				return ids
			var angle: float = TAU * float(step) / 16.0
			var x: float = home.x + cos(angle) * float(ring)
			var z: float = home.z + sin(angle) * float(ring)
			if world.is_position_blocked_for_unit(x, z, 0.8, &"land"):
				continue
			var unit: SkirmishUnitEntity = world._spawn_unit(2, &"unit.militia", Vector3(x, 0.0, z))
			if unit != null:
				ids.append(unit.entity_id)
	return ids


func test_order_gate_caps_routes_per_tick_and_drains_fifo() -> void:
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var ids: Array[int] = _spawn_fighters(world, 12)
	assert_eq(ids.size(), 12, "spawned 12 AI fighters")
	var gate: OrderGateScript = controller._order_gate()
	gate.reset()
	var bounds: Rect2 = world.get_bounds()
	var destination := Vector3(bounds.get_center().x, 0.0, bounds.get_center().y)
	gate.begin_tick()
	for entity_id: int in ids:
		assert_true(gate.request_move([entity_id] as Array[int], destination), "move issued or queued")
	var cap: int = maxi(OrderGateScript.ROUTE_BUDGET_PER_TICK, OrderGateScript.MAX_GROUP_CHUNK)
	assert_true(gate.routes_this_tick <= cap, "routes this tick bounded (%d)" % gate.routes_this_tick)
	assert_eq(gate.pending_unit_count(), 12 - gate.routes_this_tick, "overflow deferred")
	# Re-requesting the same destination keeps queue slots (no duplicates).
	for entity_id: int in ids:
		gate.request_move([entity_id] as Array[int], destination)
	assert_eq(gate.pending_unit_count(), 12 - gate.routes_this_tick, "no duplicate queue entries")
	# An attack order supersedes the queued move of the last unit.
	var last_id: int = ids[ids.size() - 1]
	gate.request_attack([last_id] as Array[int], 0)
	var ticks: int = 0
	while gate.pending_unit_count() > 0 and ticks < 20:
		gate.end_tick()
		gate.begin_tick()
		assert_true(gate.routes_this_tick <= cap, "drain bounded per tick")
		ticks += 1
	assert_eq(gate.pending_unit_count(), 0, "queue drained")
	assert_true(ticks >= 4, "drain spread across ticks (%d)" % ticks)
	assert_true(gate.max_routes_per_tick <= cap, "max routes/tick bounded")
	var moving: int = 0
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
		if unit != null and unit.get_task() == SkirmishUnitEntity.TASK_MOVE:
			moving += 1
	assert_eq(moving, 11, "every unit except the superseded one received its move")
	# Units already executing the identical order are not re-planned.
	gate.end_tick()
	gate.begin_tick()
	for entity_id: int in ids:
		if entity_id != last_id:
			gate.request_move([entity_id] as Array[int], destination)
	assert_eq(gate.routes_this_tick, 0, "same order is a no-op while executing")


func test_order_gate_drains_priority_queue_defend_attack_site_regroup() -> void:
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var ids: Array[int] = _spawn_fighters(world, 4)
	assert_eq(ids.size(), 4, "spawned 4 AI fighters")
	var gate: OrderGateScript = controller._order_gate()
	gate.reset()
	var home: Vector3 = controller._get_own_town_center_position()
	var tags: Array[String] = ["regroup", "site", "attack", "defend"]
	var destinations: Dictionary = {}
	for index: int in range(tags.size()):
		destinations[tags[index]] = Vector3(home.x + float(index + 1) * 3.0, 0.0, home.z + 4.0)
	# Budget 0 so every request is queued with its tag priority.
	gate.begin_tick(false)
	for index: int in range(tags.size()):
		assert_true(
			gate.request_move([ids[index]] as Array[int], destinations[tags[index]] as Vector3, tags[index]),
			"queued move %s" % tags[index]
		)
	assert_eq(gate.pending_unit_count(), 4, "all four queued")
	gate.end_tick()
	var expected_order: Array[String] = ["defend", "attack", "site", "regroup"]
	for expected_tag: String in expected_order:
		gate.begin_tick()
		assert_eq(gate.routes_this_tick, 1, "one route drained per tick")
		var expected_dest: Vector3 = destinations[expected_tag] as Vector3
		var matched_id: int = 0
		for entity_id: int in ids:
			var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
			if unit == null or unit.get_task() != SkirmishUnitEntity.TASK_MOVE:
				continue
			var target: Vector3 = unit.get_move_target()
			if Vector2(target.x - expected_dest.x, target.z - expected_dest.z).length() <= 2.5:
				matched_id = entity_id
				break
		assert_true(matched_id > 0, "%s drained first among remaining" % expected_tag)
		gate.end_tick()
	assert_eq(gate.pending_unit_count(), 0, "priority queue drained")
	assert_eq(gate.deferred_total, 4, "deferred counters track queued orders")
	gate.reset()
	gate.begin_tick()
	assert_eq(gate.pending_unit_count(), 0, "reset clears queue")


func test_order_gate_batches_groups_and_expires_stale_moves() -> void:
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var ids: Array[int] = _spawn_fighters(world, 8)
	assert_eq(ids.size(), 8, "spawned 8 fighters")
	var gate: OrderGateScript = controller._order_gate()
	gate.reset()
	var bounds: Rect2 = world.get_bounds()
	var destination := Vector3(bounds.get_center().x, 0.0, bounds.get_center().y)
	gate.begin_tick()
	assert_true(gate.request_move(ids, destination, "attack"), "group move accepted")
	assert_eq(gate.route_batches_this_tick, 1, "one group batch issued")
	assert_eq(gate.routes_this_tick, OrderGateScript.MAX_GROUP_CHUNK, "chunk size bounded")
	assert_eq(gate.pending_unit_count(), 4, "remaining units queued in one chunk")
	gate.end_tick()
	gate.begin_tick()
	assert_eq(gate.route_batches_this_tick, 1, "queued batch drained next tick")
	assert_eq(gate.pending_unit_count(), 0, "group queue drained")
	gate.end_tick()
	# Stale pending moves expire after MAX_PENDING_AGE_SECONDS of simulation time.
	controller._elapsed = 10.0
	gate.reset()
	gate.begin_tick(false)
	assert_true(gate.request_move(ids, destination, "regroup"), "queued with zero budget")
	assert_eq(gate.pending_unit_count(), 8, "all units pending")
	gate.end_tick()
	controller._elapsed = 10.0 + OrderGateScript.MAX_PENDING_AGE_SECONDS + 0.5
	gate.begin_tick()
	assert_eq(gate.pending_unit_count(), 0, "stale pending moves dropped")
	assert_eq(gate.stale_dropped_total, 8, "stale drop counter tracks units")
	assert_eq(gate.route_batches_this_tick, 0, "no stale routes planned")
	gate.end_tick()


func test_priority_ttl_keeps_attack_orders_longer_than_regroup() -> void:
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var ids: Array[int] = _spawn_fighters(world, 2)
	var gate: OrderGateScript = controller._order_gate()
	gate.reset()
	var bounds: Rect2 = world.get_bounds()
	var destination := Vector3(bounds.get_center().x, 0.0, bounds.get_center().y)
	controller._elapsed = 10.0
	gate.begin_tick(false)
	gate.request_move([ids[0]] as Array[int], destination, "regroup")
	gate.request_move([ids[1]] as Array[int], destination, "attack")
	gate.end_tick()
	assert_eq(gate.pending_unit_count(), 2, "both moves queued")
	controller._elapsed = 14.0
	gate.begin_tick(false)
	gate.end_tick()
	assert_eq(gate.pending_unit_count(), 1, "3 s regroup expired, 6 s attack retained")
	assert_eq(gate.stale_dropped_total, 1, "one stale regroup dropped")
	controller._elapsed = 16.1
	gate.begin_tick(false)
	gate.end_tick()
	assert_eq(gate.pending_unit_count(), 0, "attack expired after 6 s priority TTL")
	assert_eq(gate.stale_dropped_total, 2, "stale counter includes expired attack")


func test_weighted_stage_budget_defers_heavy_stage() -> void:
	assert_eq(DecisionSchedulerScript.stage_cost(&"plan_state"), 3, "plan_state is heavy")
	assert_eq(DecisionSchedulerScript.stage_cost(&"workers"), 3, "workers is heavy")
	assert_eq(DecisionSchedulerScript.stage_cost(&"train"), 3, "train is heavy")
	assert_eq(DecisionSchedulerScript.stage_cost(&"place"), 3, "place is heavy")
	assert_eq(DecisionSchedulerScript.stage_cost(&"plan"), 2, "plan is medium")
	assert_eq(DecisionSchedulerScript.stage_cost(&"attack"), 2, "attack is medium")
	assert_eq(DecisionSchedulerScript.stage_cost(&"build"), 3, "build is heavy")
	assert_eq(DecisionSchedulerScript.stage_cost(&"threat"), 1, "threat is light")
	assert_eq(DecisionSchedulerScript.stage_cost(&"hero"), 1, "hero is light")
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	controller.set_enabled(true)
	controller._elapsed = 10.0
	controller._decision_timer = 100.0
	controller._conversion_timer = 100.0
	var scheduler: RefCounted = controller._decision_scheduler
	scheduler._stages.append(&"plan_state")
	var used_too_cheap: int = scheduler.advance_budgeted(TICK, 2, 0)
	assert_eq(used_too_cheap, 0, "heavy stage cannot run on 2 cost units")
	assert_true(scheduler.has_pending_stages(), "deferred stage stays queued")
	var used: int = scheduler.advance_budgeted(TICK, 3, 0)
	assert_eq(used, 3, "heavy stage charges 3 cost units")
	assert_false(scheduler.has_pending_stages(), "deferred stage now executed")


func test_route_budget_drains_without_stage_budget() -> void:
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	controller.set_enabled(true)
	var ids: Array[int] = _spawn_fighters(world, 3)
	var gate: OrderGateScript = controller._order_gate()
	gate.reset()
	controller._elapsed = 10.0
	var bounds: Rect2 = world.get_bounds()
	var destination := Vector3(bounds.get_center().x, 0.0, bounds.get_center().y)
	gate.begin_tick(false)
	for entity_id: int in ids:
		gate.request_move([entity_id] as Array[int], destination, "defend")
	gate.end_tick()
	assert_eq(gate.pending_unit_count(), 3, "three routes queued")
	controller._decision_timer = 100.0
	var used_stages: int = controller._decision_scheduler.advance_budgeted(TICK, 0, 1)
	assert_eq(used_stages, 0, "zero stage budget consumed no stages")
	assert_eq(controller._decision_scheduler.get_last_route_batches(), 1, "route lane still drained")
	assert_eq(gate.pending_unit_count(), 2, "one queued route drained without stage budget")


func test_live_ticks_pipeline_decision_phases() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var scheduler: RefCounted = controller._decision_scheduler
	var seen: Array[StringName] = []
	var longest_drop: int = 0
	for _tick: int in range(30 * 12):
		var before: Array[StringName] = scheduler.pending_stages()
		world.advance(TICK)
		if world.is_match_over():
			break
		if before.is_empty():
			continue
		var after: Array[StringName] = scheduler.pending_stages()
		# A stage may append follow-ups, but only the head may be consumed.
		var consumed: int = 0
		for stage: StringName in before:
			if not after.has(stage):
				consumed += 1
				seen.append(stage)
		longest_drop = maxi(longest_drop, consumed)
	assert_eq(longest_drop, 1, "each live tick runs exactly one decision stage")
	for stage: StringName in [&"plan", &"workers", &"upkeep", &"hero"]:
		assert_true(seen.has(stage), "stage %s runs" % stage)
	var gate: OrderGateScript = controller._order_gate()
	assert_true(
		gate.max_routes_per_tick <= maxi(OrderGateScript.ROUTE_BUDGET_PER_TICK, OrderGateScript.MAX_GROUP_CHUNK),
		"AI move routes per tick bounded in live play"
	)


func test_live_planner_state_slices_match_full_snapshot() -> void:
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var center: Vector2 = world.get_bounds().get_center()
	for index: int in range(140):
		var row: int = int(index / 14)
		var col: int = index % 14
		world._spawn_unit(
			2, &"unit.militia",
			Vector3(center.x + float(col - 7) * 0.95, 0.0, center.y + float(row - 5) * 0.95)
		)
	controller._invalidate_world_cache()
	var director: StrategyDirectorScript = controller._strategy_director
	assert_true(
		director._planner_state_builder.should_slice_live(),
		"large roster uses sliced planner state"
	)
	controller._elapsed = 10.0
	controller._scan_gate().reset()
	assert_false(director.stage_plan_state(), "own slice leaves snapshot pending")
	assert_true(director._planner_state_builder.is_live_active(), "snapshot build stays active")
	controller._invalidate_world_cache()
	assert_false(director.stage_plan_state(), "enemy slice leaves finalize pending")
	controller._invalidate_world_cache()
	assert_true(director.stage_plan_state(), "finalize slice completes snapshot")
	var sliced: Dictionary = director._pending_planner_state
	director._planner_state_builder.reset_live()
	var direct: Dictionary = director._build_planner_state(false)
	assert_eq(int(sliced["own_army_count"]), int(direct["own_army_count"]), "own count matches")
	var sliced_metrics: Dictionary = sliced["own_metrics"] as Dictionary
	var direct_metrics: Dictionary = direct["own_metrics"] as Dictionary
	for key: String in ["value", "health_sum", "morale_sum", "siege_units"]:
		assert_almost_eq(
			float(sliced_metrics.get(key, -1.0)), float(direct_metrics.get(key, -2.0)),
			0.0001, "own metric %s matches" % key
		)
	var sliced_enemies: Array = sliced["enemy_units"] as Array
	var direct_enemies: Array = direct["enemy_units"] as Array
	assert_eq(sliced_enemies.size(), direct_enemies.size(), "enemy count matches")
	assert_eq(bool(sliced["in_battle"]), bool(direct["in_battle"]), "contact flag matches")
	assert_almost_eq(
		float(sliced["enemy_near_value"]), float(direct["enemy_near_value"]),
		0.0001, "near enemy value matches"
	)
	assert_eq(int(sliced["worker_count"]), int(direct["worker_count"]), "worker count matches")
	assert_eq(
		int((sliced["enemy_buildings"] as Array).size()),
		int((direct["enemy_buildings"] as Array).size()), "enemy buildings match"
	)
	assert_eq(DecisionSchedulerScript.stage_cost(&"plan_state_cont"), 1, "continuation is light")


func _fingerprint(world: SkirmishWorld) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for player_id: int in world.get_active_player_ids():
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			parts.append("%d:%.3f:%.3f:%.1f:%s" % [
				unit.entity_id, unit.position.x, unit.position.z, unit.get_health(), unit.get_task(),
			])
		for building: BuildingEntity in world.get_buildings(player_id):
			parts.append("b%d:%s" % [building.entity_id, building.definition.building_id])
		parts.append(str(world.get_player_resources(player_id)))
	return str(hash("|".join(parts)))


func test_same_seed_same_ai_actions() -> void:
	var prints: Array[String] = []
	for _run: int in range(2):
		var world: SkirmishWorld = await _make_world(true)
		if world == null:
			return
		world.set_ai_enabled(true)
		for controller: SkirmishAiController in world.get_ai_controllers().values():
			controller.set_enabled(true)
		for _tick: int in range(30 * 40):
			world.advance(TICK)
			if world.is_match_over():
				break
		prints.append(_fingerprint(world))
		world.queue_free()
		await get_scene_tree().process_frame
	assert_eq(prints[0], prints[1], "same seed => identical AI-driven state")


func test_sliced_threat_scan_equals_full_scan() -> void:
	var world: SkirmishWorld = await _make_world(false)
	if world == null:
		return
	var center: Vector3 = world.get_ai_controller(2)._get_own_town_center_position()
	for index: int in range(500):
		var offset := Vector3(float(index % 25) * 0.9 - 11.0, 0.0, float(index / 25) * 0.9 - 9.0)
		world._spawn_unit(1 + index % 2, &"unit.militia", center + offset)
	var full := ThreatAssessor.new()
	full.configure(2, {"publish_enabled": false})
	var expected: Dictionary = full.evaluate_world(world, [1] as Array[int])
	var sliced := ThreatAssessor.new()
	sliced.configure(2, {"publish_enabled": false})
	var scan: RefCounted = sliced.begin_world_scan(world, [1] as Array[int])
	var steps: int = 1
	while not scan.step():
		steps += 1
	assert_eq(scan.result, expected, "slices give the full result")
	assert_true(steps >= 10, "work is spread over several ticks (%d)" % steps)
	assert_true(int(expected["hotspot_count"]) > 0, "scenario has a real threat")


func test_threat_nearest_grid_matches_brute_force() -> void:
	var assessor: ThreatAssessor = ThreatAssessor.new()
	assessor.configure(2, {"publish_enabled": false})
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 90210
	var points: Array[Dictionary] = []
	for index: int in range(90):
		var cluster: Vector2 = Vector2.ZERO
		if index >= 60:
			cluster = Vector2(14.0, -9.0)
		var px: float = cluster.x + rng.randf_range(-8.0, 8.0)
		var pz: float = cluster.y + rng.randf_range(-8.0, 8.0)
		points.append({
			"id": index + 1, "position": Vector3(px, 0.0, pz),
			"kind": &"unit", "value": 30.0,
		})
	var index_data: Dictionary = assessor._build_own_index(points)
	var positions: PackedVector3Array = index_data["positions"] as PackedVector3Array
	var grid: Dictionary = index_data["grid"] as Dictionary
	var inv_cell: float = float(index_data["inv_cell"])
	var cell: float = float(index_data["cell"])
	var bounds: PackedInt32Array = index_data["bounds"] as PackedInt32Array
	for query_index: int in range(160):
		var qx: float = rng.randf_range(-18.0, 28.0)
		var qz: float = rng.randf_range(-22.0, 12.0)
		var expected_sq: float = INF
		var expected_idx: int = -1
		for idx: int in range(positions.size()):
			var p: Vector3 = positions[idx]
			var dx: float = qx - p.x
			var dz: float = qz - p.z
			var dsq: float = dx * dx + dz * dz
			if dsq < expected_sq or (dsq == expected_sq and (expected_idx < 0 or idx < expected_idx)):
				expected_sq = dsq
				expected_idx = idx
		var got_sq: float = assessor._query_nearest_sq(
			qx, qz, positions, grid, inv_cell, cell, bounds
		)
		var got_idx: int = assessor._query_nearest_index(
			qx, qz, positions, grid, inv_cell, cell, bounds
		)
		assert_almost_eq(got_sq, expected_sq, 0.0001, "nearest squared distance at %d" % query_index)
		assert_eq(got_idx, expected_idx, "nearest index at %d" % query_index)
