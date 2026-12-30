extends "res://tests/framework/test_case.gd"
## AI decision cost bounds: route-planning order budget per AI tick (FIFO
## deferral, latest-order-wins, same-order skip), pipelined decision phases on
## live 30 Hz ticks, and unchanged determinism (same seed => same state).

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const OrderGateScript = preload("res://scripts/ai/ai_order_gate.gd")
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
	assert_true(steps >= 6, "work is spread over several ticks (%d)" % steps)
	assert_true(int(expected["hotspot_count"]) > 0, "scenario has a real threat")
