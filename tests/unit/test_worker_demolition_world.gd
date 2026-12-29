extends "res://tests/framework/test_case.gd"
## Server-authoritative worker demolition of completed neutral bridges/ditches:
## validation, walking/edge reach, deterministic multi-worker progress,
## completion cleanup, interruption/death/target-loss resets, codec/executor
## and network interest/intent wiring.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_world(start_match: bool = true) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map, "test valley instantiates")
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "DemolishTestWorld"
	add_root_node(world)
	world.configure(map, {}, {"auto_attack_enabled": false, "fog_of_war_enabled": false})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	if start_match:
		world.start_match()
	return world


func _find_open_spot(world: SkirmishWorld, clearance: float = 3.0) -> Vector3:
	for ring: int in range(0, 36):
		var radius: float = float(ring) * 1.0
		for step: int in range(0, 32):
			var angle: float = TAU * float(step) / 32.0
			var x: float = cos(angle) * radius
			var z: float = sin(angle) * radius
			if world.is_position_blocked_for_unit(x, z, clearance, &"land"):
				continue
			var bounds: Rect2 = world.get_bounds().grow(-clearance)
			if bounds.size.x <= 0.0 or not bounds.has_point(Vector2(x, z)):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func _find_worker_spot(
	world: SkirmishWorld, target: BuildingEntity, min_radius: float, max_radius: float,
	require_reach: bool
) -> Vector3:
	var obb: Dictionary = world.get_building_obb(target)
	var center: Vector2 = Vector2(target.global_position.x, target.global_position.z)
	for ring: int in range(0, 24):
		var radius: float = min_radius + float(ring) * 0.35
		if radius > max_radius:
			break
		for step: int in range(0, 24):
			var angle: float = TAU * float(step) / 24.0
			var point := center + Vector2(cos(angle), sin(angle)) * radius
			var gap: float = FootprintCollision.distance_to_point(obb, point)
			if gap < 0.05 or (require_reach and gap > 1.15):
				continue
			var bounds: Rect2 = world.get_bounds().grow(-0.6)
			if bounds.size.x > 0.0 and not bounds.has_point(point):
				continue
			if world.is_position_blocked_for_unit(point.x, point.y, 0.5, &"land"):
				continue
			return Vector3(point.x, world.get_land_ground_y(point.x, point.y), point.y)
	return Vector3.INF


func _spawn_worker_near(world: SkirmishWorld, target: BuildingEntity, player_id: int = 1) -> SkirmishUnitEntity:
	var spot: Vector3 = _find_worker_spot(world, target, 2.8, 6.0, false)
	if not spot.is_finite():
		spot = _find_worker_spot(world, target, 0.55, 1.1, true)
	assert_true(spot.is_finite(), "found worker spawn point near target")
	var worker: SkirmishUnitEntity = world._spawn_unit(player_id, &"unit.worker", spot)
	assert_not_null(worker, "worker spawned")
	return worker


func _advance_until_removed(world: SkirmishWorld, building_id: int, max_ticks: int = 240) -> void:
	for _index: int in range(max_ticks):
		if world.get_building_by_id(building_id) == null:
			return
		world.advance(0.1)


func test_validation_rejects_non_targets_bad_workers_and_match_over() -> void:
	var inactive: SkirmishWorld = await _make_world(false)
	if inactive == null:
		return
	var spot0: Vector3 = _find_open_spot(inactive, 3.0)
	var ditch0: BuildingEntity = inactive._spawn_building(1, &"building.ditch", spot0, true, 0.0)
	var worker0: SkirmishUnitEntity = inactive._spawn_unit(1, &"unit.worker", spot0 + Vector3(4.0, 0.0, 0.0))
	var over: Dictionary = inactive.request_demolish(1, [worker0.entity_id] as Array[int], ditch0.entity_id)
	assert_false(bool(over.get("ok", true)), "match-not-live request rejected")
	assert_eq(over.get("reason"), &"match_over", "match_over reason")

	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.5)
	if not spot.is_finite():
		fail("no open spot")
		return
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, 0.0)
	var worker: SkirmishUnitEntity = _spawn_worker_near(world, ditch, 1)
	var enemy_worker: SkirmishUnitEntity = world._spawn_unit(2, &"unit.worker", spot + Vector3(5.5, 0.0, 0.0))
	var militia: SkirmishUnitEntity = world._spawn_unit(1, &"unit.militia", spot + Vector3(-5.5, 0.0, 0.0))
	var boat_def: UnitDefinition = load("res://data/units/fishing_boat.tres") as UnitDefinition
	var boat: SkirmishUnitEntity = world._spawn_unit_with_definition(1, boat_def, spot + Vector3(0.0, 0.0, 5.5))
	if ditch == null or worker == null or enemy_worker == null or militia == null or boat == null:
		fail("setup entities failed")
		return
	assert_true(bool(world.can_demolish_building(1, ditch.entity_id).get("ok", false)), "ditch valid target")
	for item: Array in [
		[[], &"no_worker"],
		[[enemy_worker.entity_id], &"invalid_worker"],
		[[militia.entity_id], &"invalid_worker"],
		[[boat.entity_id], &"no_land_worker"],
		[[worker.entity_id, enemy_worker.entity_id], &"invalid_worker"],
	]:
		var ids: Array[int] = []
		for raw_id: Variant in item[0] as Array:
			ids.append(int(raw_id))
		var result: Dictionary = world.request_demolish(1, ids, ditch.entity_id)
		assert_false(bool(result.get("ok", true)), "rejected workers %s" % str(ids))
		assert_eq(result.get("reason"), item[1] as StringName, "worker rejection reason")

	var house_spot: Vector3 = _find_open_spot(world, 3.5)
	var house: BuildingEntity = world._spawn_building(1, &"building.house", house_spot, true, 0.0)
	var site_spot: Vector3 = _find_open_spot(world, 3.5)
	var site: BuildingEntity = world._spawn_building(1, &"building.ditch", site_spot, false, 0.0)
	var owned_bridge_spot: Vector3 = _find_open_spot(world, 3.5)
	var owned_bridge: BuildingEntity = world._spawn_building(1, &"building.wooden_bridge", owned_bridge_spot, true, 0.0)
	owned_bridge.owner_player_id = 2
	for target_case: Array in [
		[house, &"not_demolishable"],
		[site, &"not_constructed"],
		[owned_bridge, &"not_demolishable"],
	]:
		var target: BuildingEntity = target_case[0] as BuildingEntity
		var rejected: Dictionary = world.request_demolish(1, [worker.entity_id] as Array[int], target.entity_id)
		assert_false(bool(rejected.get("ok", true)), "rejects non-ditch/bridge target")
		assert_eq(rejected.get("reason"), target_case[1] as StringName, "target rejection reason")
	var missing: Dictionary = world.request_demolish(1, [worker.entity_id] as Array[int], 987654)
	assert_eq(missing.get("reason"), &"target_lost", "missing target rejected")
	assert_true(ditch.is_alive(), "rejected requests never damage target")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "rejected requests keep worker idle")
	assert_false(bool(world.request_demolish(99, [worker.entity_id] as Array[int], ditch.entity_id).get("ok", true)), "unknown player rejected")


func test_worker_walks_to_edge_applies_progress_and_removes_ditch() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.5)
	if not spot.is_finite():
		fail("no open spot")
		return
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, 0.0)
	if ditch == null:
		fail("ditch spawn failed")
		return
	var target_id: int = ditch.entity_id
	assert_true(ditch.owner_player_id == 0 and ditch.is_natural_feature(), "ditch is neutral natural feature")
	assert_true(world.has_demolishable_buildings(), "world reports demolishable target")
	assert_true(world.get_demolishable_building_ids().has(target_id), "target listed")
	var req: Dictionary = world.request_demolish(1, [] as Array[int], target_id)
	assert_eq(req.get("reason"), &"no_worker", "empty worker list rejected")
	var worker: SkirmishUnitEntity = _spawn_worker_near(world, ditch, 1)
	if worker == null:
		return
	var start_pos: Vector3 = worker.global_position
	var started_ids: Array[int] = []
	var progress_values: Array[float] = []
	var completed_ids: Array[int] = []
	var feedback_lines: Array[String] = []
	world.building_demolish_started.connect(func(id: int, _ids: Array[int]) -> void: started_ids.append(id))
	world.building_demolish_progress.connect(func(_id: int, p: float) -> void: progress_values.append(p))
	world.building_demolish_completed.connect(func(id: int) -> void: completed_ids.append(id))
	world.feedback.connect(func(pid: int, message: String, _err: bool) -> void:
		if pid == 1:
			feedback_lines.append(message)
	)
	var result: Dictionary = world.request_demolish(1, [worker.entity_id] as Array[int], target_id)
	assert_true(bool(result.get("ok", false)), "valid demolition request accepted")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_DEMOLISH, "worker assigned TASK_DEMOLISH")
	assert_eq(worker.get_task_target_id(), target_id, "worker task targets ditch")
	assert_eq(world.get_demolish_workers(target_id), [worker.entity_id] as Array[int], "crew lists worker")
	assert_true(world.is_building_being_demolished(target_id), "target marked being demolished")
	assert_true(started_ids.has(target_id), "started signal emitted")
	assert_true(world.get_demolish_summary(1).get("active", false), "summary active for player")
	var summary_name: String = str(world.get_demolish_summary(1).get("name", ""))
	assert_eq(summary_name, ditch.get_display_name(), "summary names target")
	var obb: Dictionary = world.get_building_obb(ditch)
	var max_progress: float = 0.0
	for _index: int in range(240):
		if world.get_building_by_id(target_id) == null:
			break
		world.advance(0.1)
		if world.get_building_by_id(target_id) != null:
			max_progress = maxf(max_progress, world.get_demolish_progress(target_id))
	assert_null(world.get_building_by_id(target_id), "ditch removed on completion")
	assert_greater(max_progress, 0.1, "progress accrued over time")
	assert_true(progress_values.size() > 0, "progress signal emitted")
	assert_eq(completed_ids, [target_id] as Array[int], "completed signal emitted once")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker stops after completion")
	assert_true(worker.global_position.distance_to(start_pos) > 0.2, "worker walked toward target")
	var worker_xz := Vector2(worker.global_position.x, worker.global_position.z)
	assert_false(FootprintCollision.point_in_obb(obb, worker_xz, 0.02), "worker stopped outside target footprint")
	assert_true(FootprintCollision.distance_to_point(obb, worker_xz) <= SkirmishWorld.DEMOLISH_REACH_MARGIN + 0.05, "worker at edge reach")
	assert_false(world.is_building_being_demolished(target_id), "state cleared")
	assert_false(world.has_demolishable_buildings(), "no demolishable targets left")
	var saw_finished: bool = false
	for line: String in feedback_lines:
		if line.contains("dismantled"):
			saw_finished = true
	assert_true(saw_finished, "completion feedback emitted")


func test_multiple_workers_are_deterministic_and_duplicate_request_preserves_progress() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 4.0)
	if not spot.is_finite():
		fail("no open spot")
		return
	var bridge: BuildingEntity = world._spawn_building(1, &"building.wooden_bridge", spot, true, 0.0)
	if bridge == null:
		fail("bridge spawn failed")
		return
	var target_id: int = bridge.entity_id
	var worker_a: SkirmishUnitEntity = _spawn_worker_near(world, bridge, 1)
	var worker_b: SkirmishUnitEntity = _spawn_worker_near(world, bridge, 1)
	if worker_a == null or worker_b == null:
		return
	var expected_ids: Array[int] = [worker_a.entity_id, worker_b.entity_id]
	expected_ids.sort()
	var first: Dictionary = world.request_demolish(1, [worker_b.entity_id, worker_a.entity_id] as Array[int], target_id)
	assert_true(bool(first.get("ok", false)), "multi-worker demolition accepted")
	assert_eq(int(first.get("added_workers", 0)), 2, "both workers added")
	assert_eq(world.get_demolish_workers(target_id), expected_ids, "crew deterministic sorted ids")
	# Advance until at least one worker arrived/applied work.
	var progress_before: float = 0.0
	for _index: int in range(80):
		world.advance(0.1)
		progress_before = world.get_demolish_progress(target_id)
		if progress_before > 0.05:
			break
	assert_greater(progress_before, 0.0, "work started")
	var duplicate: Dictionary = world.request_demolish(1, [worker_a.entity_id, worker_b.entity_id] as Array[int], target_id)
	assert_true(bool(duplicate.get("ok", false)), "duplicate request idempotent")
	assert_eq(int(duplicate.get("added_workers", -1)), 0, "no duplicate crew entries")
	assert_almost_eq(world.get_demolish_progress(target_id), progress_before, 0.0001, "duplicate request does not reset progress")
	# Join a third worker mid-progress: progress is preserved.
	var worker_c: SkirmishUnitEntity = _spawn_worker_near(world, bridge, 1)
	if worker_c == null:
		return
	var join_result: Dictionary = world.request_demolish(1, [worker_c.entity_id] as Array[int], target_id)
	assert_true(bool(join_result.get("ok", false)), "reinforcement request accepted")
	assert_eq(int(join_result.get("added_workers", 0)), 1, "one reinforcement added")
	assert_true(world.get_demolish_progress(target_id) + 0.0001 >= progress_before, "reinforcement preserves progress")
	_advance_until_removed(world, target_id, 240)
	assert_null(world.get_building_by_id(target_id), "bridge removed")
	for worker: SkirmishUnitEntity in [worker_a, worker_b, worker_c]:
		if worker != null and is_instance_valid(worker):
			assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "all workers stop after completion")


func test_bridge_completion_and_reach_enforcement() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.5)
	if not spot.is_finite():
		fail("no open spot")
		return
	var bridge: BuildingEntity = world._spawn_building(1, &"building.wooden_bridge", spot, true, 0.0)
	if bridge == null:
		fail("bridge spawn failed")
		return
	var target_id: int = bridge.entity_id
	var worker: SkirmishUnitEntity = _spawn_worker_near(world, bridge, 1)
	if worker == null:
		return
	var result: Dictionary = world.request_demolish(1, [worker.entity_id] as Array[int], target_id)
	assert_true(bool(result.get("ok", false)), "bridge demolition accepted")
	assert_true(bool(world.get_demolish_info(target_id, 1).get("is_bridge", false)), "info identifies bridge")
	# Too-far worker must not apply work (server reach validation).
	var far_spot: Vector3 = _find_worker_spot(world, bridge, 3.0, 4.0, false)
	if far_spot.is_finite():
		worker.global_position = far_spot
		world.apply_demolish_work(worker, bridge, 1.0)
		assert_almost_eq(world.get_demolish_progress(target_id), 0.0, 0.0001, "far worker contributes no work")
	# Move worker to edge reach and finish with a single authoritative chunk.
	var edge_spot: Vector3 = _find_worker_spot(world, bridge, 0.55, 1.1, true)
	if edge_spot.is_finite():
		worker.global_position = edge_spot
	assert_true(world.can_continue_demolish(worker, bridge), "edge worker in reach")
	var removed_ids: Array[int] = []
	world.entity_removed.connect(func(id: int) -> void: removed_ids.append(id))
	world.apply_demolish_work(worker, bridge, 100.0)
	assert_null(world.get_building_by_id(target_id), "bridge removed via death cleanup")
	assert_true(removed_ids.has(target_id), "entity_removed emitted")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker stops")


func test_interruption_death_and_target_loss_reset_state_cleanly() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.5)
	if not spot.is_finite():
		fail("no open spot")
		return
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, 0.0)
	if ditch == null:
		fail("ditch spawn failed")
		return
	var target_id: int = ditch.entity_id
	var worker: SkirmishUnitEntity = _spawn_worker_near(world, ditch, 1)
	if worker == null:
		return
	var stopped: Array[Dictionary] = []
	world.building_demolish_stopped.connect(func(id: int, reason: StringName) -> void:
		stopped.append({"id": id, "reason": reason})
	)
	assert_true(bool(world.request_demolish(1, [worker.entity_id] as Array[int], target_id).get("ok", false)), "started")
	worker.order_move(worker.global_position + Vector3(2.0, 0.0, 0.0))
	world.advance(0.1)
	assert_false(world.is_building_being_demolished(target_id), "interruption pruned state")
	assert_eq(worker.get_worker_task() != SkirmishUnitEntity.TASK_DEMOLISH, true, "worker no longer demolishes")
	assert_true(stopped.size() >= 1 and stopped[stopped.size() - 1]["reason"] == &"interrupted", "interrupted signal")
	assert_true(ditch.is_alive(), "target survives interruption")
	# Reassign and kill the Worker: crew detaches cleanly.
	worker.order_stop()
	assert_true(bool(world.request_demolish(1, [worker.entity_id] as Array[int], target_id).get("ok", false)), "restarted")
	worker.get_state().apply_damage(worker.get_health() + 50.0)
	assert_false(world.is_building_being_demolished(target_id), "worker death clears crew")
	assert_true(stopped.size() >= 1 and stopped[stopped.size() - 1]["reason"] == &"worker_died", "worker_died signal")
	assert_true(ditch.is_alive(), "target survives worker death")
	# New worker; destroy target externally -> crew stops with building_removed.
	var worker_two: SkirmishUnitEntity = _spawn_worker_near(world, ditch, 1)
	if worker_two == null:
		return
	assert_true(bool(world.request_demolish(1, [worker_two.entity_id] as Array[int], target_id).get("ok", false)), "restarted two")
	ditch.get_state().apply_damage(ditch.get_health() + 50.0)
	assert_false(world.is_building_being_demolished(target_id), "target loss clears crew")
	assert_eq(worker_two.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker stops on target loss")
	assert_true(stopped.size() >= 1 and stopped[stopped.size() - 1]["reason"] == &"building_removed", "building_removed signal")


func test_executor_codec_and_interest_include_neutral_feature() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.5)
	if not spot.is_finite():
		fail("no open spot")
		return
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, 0.0)
	if ditch == null:
		fail("ditch spawn failed")
		return
	var target_id: int = ditch.entity_id
	var worker: SkirmishUnitEntity = _spawn_worker_near(world, ditch, 1)
	if worker == null:
		return
	var codec_req: Dictionary = SkirmishCommandCodec.sanitize({
		"request_id": 5, "action": "demolish", "worker_ids": [worker.entity_id],
		"building_entity_id": target_id,
	})
	assert_false(codec_req.is_empty(), "demolish codec request valid")
	assert_true(
		SkirmishCommandCodec.sanitize({
			"request_id": 5, "action": "demolish", "worker_ids": [worker.entity_id],
			"building_entity_id": target_id, "player_id": 1,
		}).is_empty(),
		"demolish codec rejects forged identity"
	)
	var executed: bool = SkirmishCommandExecutor.execute(
		world, 1, &"demolish",
		{"worker_ids": [worker.entity_id] as Array[int], "building_entity_id": target_id}
	)
	assert_true(executed, "executor runs server-authoritative request_demolish")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_DEMOLISH, "executor assigned worker")
	# Network interest extraction includes completed neutral natural features.
	var roster: MatchRoster = MatchRoster.create_default(2, &"duel", 1, MatchRoster.TEAM_MODE_FFA)
	var shared: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	var found_neutral: bool = false
	for record: Dictionary in shared.get("entities", []) as Array:
		if int(record.get("id", 0)) == target_id:
			var entry: Dictionary = record.get("entry", {}) as Dictionary
			found_neutral = (
				int(record.get("owner", -1)) == 0
				and int(entry.get("owner", -1)) == 0
				and StringName(String(entry.get("def_id", &""))) == &"building.ditch"
			)
			break
	assert_true(found_neutral, "shared network context includes neutral natural ditch")
	var legacy_state: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)
	assert_true((legacy_state.get("entities", {}) as Dictionary).has(target_id), "viewer state carries neutral ditch")
