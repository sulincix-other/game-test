extends "res://tests/framework/test_case.gd"
## Headless integration tests for Priest training and the authoritative
## conversion state machine wired into SkirmishWorld.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestPriestConversionWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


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
		assert_true(bool(result.get("ok", false)), "force age advance start: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _origin(world: SkirmishWorld, player_id: int = PLAYER) -> Vector3:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building.global_position
	return Vector3.ZERO


func _spawn(world: SkirmishWorld, player_id: int, unit_id: StringName, offset: Vector3) -> SkirmishUnitEntity:
	var base: Vector3 = _origin(world, PLAYER)
	var unit: SkirmishUnitEntity = world._spawn_unit(
		player_id, unit_id, Vector3(base.x + offset.x, base.y, base.z + offset.z)
	) as SkirmishUnitEntity
	assert_not_null(unit, "spawn %s" % String(unit_id))
	return unit


func _kill(unit: SkirmishUnitEntity) -> void:
	if unit != null and is_instance_valid(unit):
		unit.get_state().apply_damage(9999.0)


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


func _track_feedback(world: SkirmishWorld, sink: Array[Dictionary]) -> void:
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		sink.append({"player_id": player_id, "message": message, "is_error": is_error})
	)


func _last_feedback(sink: Array[Dictionary]) -> Dictionary:
	return sink[sink.size() - 1] if not sink.is_empty() else {}


func test_registry_age_and_monastery_include_priest() -> void:
	assert_true(SkirmishContentRegistry.UNIT_FILES.has(&"unit.priest"), "UNIT_FILES key")
	assert_eq(
		String(SkirmishContentRegistry.UNIT_FILES.get(&"unit.priest", "")),
		"res://data/units/priest.tres"
	)
	var units: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	assert_not_null(units.get(&"unit.priest") as UnitDefinition, "priest definition registered")
	var unique_units: Array[StringName] = NationRegistry.get_all_unique_unit_ids()
	var shared_count: int = 0
	for raw_id: Variant in units.keys():
		if not unique_units.has(StringName(raw_id)):
			shared_count += 1
	assert_true(shared_count >= 55, "shared unit count grows with roster waves")
	assert_eq(
		shared_count + unique_units.size(),
		units.size(),
		"every registered unit is either shared or nation-unique"
	)
	assert_eq(
		SkirmishContentRegistry.UNIT_FILES.size(),
		units.size(),
		"registry file map and loaded definitions agree"
	)
	assert_false(NationRegistry.is_nation_unique_item(&"unit.priest"), "priest is shared content")
	for raw_nation: Variant in NationRegistry.get_nation_definitions().values():
		var nation: NationDefinition = raw_nation as NationDefinition
		assert_false(
			nation.unique_units.has(&"unit.priest"),
			"priest not unique to %s" % String(nation.nation_id)
		)
	var castle: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.castle")
	assert_true(castle.unlocked_units.has(&"unit.priest"), "castle unlocks priest")
	var monastery: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.monastery")
	var expected_trains: Array[StringName] = [&"unit.monk", &"unit.war_priest", &"unit.priest"]
	assert_eq(monastery.trains, expected_trains, "monastery trains priest")
	var world: SkirmishWorld = await _create_world(false)
	assert_false(world.is_unit_unlocked(PLAYER, &"unit.priest"), "locked before castle age")
	var starter_can_train: bool = false
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			starter_can_train = world.get_units_for_building(building.entity_id).has(&"unit.priest")
	assert_false(starter_can_train, "town center cannot train priest")
	_force_advance_age(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	assert_true(world.is_unit_unlocked(PLAYER, &"unit.priest"), "unlocked in castle age")
	var enemy_castle: bool = world.is_unit_unlocked(ENEMY, &"unit.priest")
	assert_false(enemy_castle, "enemy still outpost")


func test_validation_matrix_reasons() -> void:
	var world: SkirmishWorld = await _create_world(false)
	var service: ConversionService = world.get_conversion_service()
	assert_not_null(service)
	var failures: Array[Dictionary] = []
	service.conversion_failed.connect(
		func(player_id: int, priest_id: int, target_id: int, reason: StringName) -> void:
			failures.append({
				"player_id": player_id, "priest_id": priest_id,
				"target_id": target_id, "reason": reason,
			})
	)
	var feedbacks: Array[Dictionary] = []
	_track_feedback(world, feedbacks)
	var priest: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 6.0))
	var priest_b: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 8.0))
	var enemy_priest: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.priest", Vector3(-5.0, 0.0, 7.5))
	var archer: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 6.0))
	var worker: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-6.0, 0.0, 5.0))
	var far_militia: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.militia", Vector3(8.0, 0.0, 6.0))
	var own_militia: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.militia", Vector3(-6.5, 0.0, 7.5))
	var cases: Array[Dictionary] = [
		{"player": PLAYER, "priest": 999999, "target": archer.entity_id, "reason": &"invalid_priest"},
		{"player": ENEMY, "priest": priest.entity_id, "target": archer.entity_id, "reason": &"not_owner"},
		{"player": 0, "priest": priest.entity_id, "target": archer.entity_id, "reason": &"not_owner"},
		{"player": PLAYER, "priest": own_militia.entity_id, "target": archer.entity_id, "reason": &"not_a_priest"},
		{"player": PLAYER, "priest": priest.entity_id, "target": 999998, "reason": &"invalid_target"},
		{"player": PLAYER, "priest": priest.entity_id, "target": own_militia.entity_id, "reason": &"target_not_enemy"},
		{"player": PLAYER, "priest": priest.entity_id, "target": priest.entity_id, "reason": &"target_not_enemy"},
		{"player": PLAYER, "priest": priest.entity_id, "target": worker.entity_id, "reason": &"target_not_convertible"},
		{"player": PLAYER, "priest": priest.entity_id, "target": enemy_priest.entity_id, "reason": &"target_not_convertible"},
		{"player": PLAYER, "priest": priest.entity_id, "target": far_militia.entity_id, "reason": &"out_of_range"},
	]
	for entry: Dictionary in cases:
		var failures_before: int = failures.size()
		var feedback_before: int = feedbacks.size()
		var reason_name: String = String(entry["reason"])
		var ok: bool = world.request_convert_unit(
			int(entry["player"]), int(entry["priest"]), int(entry["target"])
		)
		assert_false(ok, "reject %s" % reason_name)
		assert_eq(failures.size(), failures_before + 1, "failure signal for %s" % reason_name)
		if failures.size() > failures_before:
			var failure: Dictionary = failures[failures.size() - 1]
			assert_eq(failure["reason"], entry["reason"] as StringName, "reason %s" % reason_name)
			assert_eq(int(failure["player_id"]), int(entry["player"]))
			assert_eq(int(failure["priest_id"]), int(entry["priest"]))
			assert_eq(int(failure["target_id"]), int(entry["target"]))
		assert_eq(feedbacks.size(), feedback_before + 1, "error feedback for %s" % reason_name)
		if feedbacks.size() > feedback_before:
			assert_true(bool(feedbacks[feedbacks.size() - 1]["is_error"]), "is_error %s" % reason_name)
	assert_eq(_last_feedback(feedbacks)["message"], "Target out of range.")
	assert_eq(service.get_state_snapshot()["channels"].size(), 0, "no channel on rejects")
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id), "start ok")
	assert_true(world.is_priest_channeling(priest.entity_id))
	assert_eq(service.get_channel_target(priest.entity_id), archer.entity_id)
	assert_eq(world.get_priest_conversion_progress(priest.entity_id), 0.0)
	assert_false(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	assert_eq(failures[failures.size() - 1]["reason"], &"priest_channeling")
	assert_false(world.request_convert_unit(PLAYER, priest_b.entity_id, archer.entity_id))
	assert_eq(failures[failures.size() - 1]["reason"], &"target_reserved")
	assert_eq(_last_feedback(feedbacks)["message"], "That unit is already being converted.")
	# Enemy Priest cannot convert its own (enemy-owned from PLAYER's view) archer.
	assert_false(world.request_convert_unit(ENEMY, enemy_priest.entity_id, archer.entity_id))
	assert_eq(failures[failures.size() - 1]["reason"], &"target_not_enemy")
	assert_eq(_last_feedback(feedbacks)["message"], "Priest cannot convert that unit.")
	assert_true(world.request_stop(PLAYER, _ids([priest.entity_id])))
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 3.0)
	assert_false(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	assert_eq(failures[failures.size() - 1]["reason"], &"cooldown")
	assert_eq(_last_feedback(feedbacks)["message"], "Priest ability is on cooldown.")
	world.advance(3.1)
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 0.0)
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	world.advance(2.6)
	assert_eq(archer.owner_player_id, PLAYER, "archer converted after cancel + recast")
	assert_false(world.request_convert_unit(ENEMY, enemy_priest.entity_id, archer.entity_id))
	assert_eq(failures[failures.size() - 1]["reason"], &"target_converted")
	assert_false(world.request_convert_unit(PLAYER, priest_b.entity_id, archer.entity_id))
	assert_eq(failures[failures.size() - 1]["reason"], &"target_not_enemy")
	var snapshot: Dictionary = service.get_state_snapshot()
	assert_eq((snapshot["cooldowns"] as Dictionary).size(), 1)
	assert_almost_eq(float((snapshot["cooldowns"] as Dictionary)[priest.entity_id]), 16.0)


func test_dead_state_checks_and_advance_defensive_branches() -> void:
	var world: SkirmishWorld = await _create_world(false)
	var service: ConversionService = world.get_conversion_service()
	var feedbacks: Array[Dictionary] = []
	_track_feedback(world, feedbacks)
	var priest: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 6.0))
	var archer: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 6.0))
	# Flag the target dead without firing died() to cover the defensive
	# target_dead validation branch (normal deaths remove the unit registry entry).
	archer.get_state().set("_is_alive", false)
	assert_false(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	assert_eq(_last_feedback(feedbacks)["message"], "Target is already dead.")
	archer.get_state().set("_is_alive", true)
	priest.get_state().set("_is_alive", false)
	assert_false(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	assert_eq(_last_feedback(feedbacks)["message"], "That Priest is dead.")
	priest.get_state().set("_is_alive", true)
	# Channel started normally, then the target is flagged dead: advance cancels
	# it with the interrupt cooldown and publishes the cancelled event.
	var cancelled: Array[Dictionary] = []
	service.conversion_cancelled.connect(
		func(priest_id: int, target_id: int, owner_id: int, reason: StringName) -> void:
			cancelled.append({
				"priest": priest_id, "target": target_id, "owner": owner_id, "reason": reason,
			})
	)
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	archer.get_state().set("_is_alive", false)
	world.advance(0.1)
	assert_eq(cancelled.size(), 1, "target_died cancel emitted")
	assert_eq(cancelled[0]["reason"], &"target_died")
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 3.0)
	assert_false(world.is_priest_channeling(priest.entity_id))
	# Priest flagged dead mid-channel: advance cancels without adding cooldown.
	archer.get_state().set("_is_alive", true)
	world.advance(3.1)
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	priest.get_state().set("_is_alive", false)
	world.advance(0.1)
	assert_eq(cancelled.size(), 2, "priest_died cancel emitted")
	assert_eq(cancelled[1]["reason"], &"priest_died")
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 0.0)


func test_channel_complete_ownership_orders_pop_signals_and_feedback() -> void:
	var world: SkirmishWorld = await _create_world(false)
	var service: ConversionService = world.get_conversion_service()
	var feedbacks: Array[Dictionary] = []
	_track_feedback(world, feedbacks)
	var started: Array[Dictionary] = []
	var converted: Array[Dictionary] = []
	var events: Dictionary = {"started": [], "converted": [], "reverted": [], "cancelled": []}
	world.unit_conversion_started.connect(func(priest: SkirmishUnitEntity, target: SkirmishUnitEntity) -> void:
		started.append({"priest": priest, "target": target})
	)
	world.unit_converted.connect(func(unit: SkirmishUnitEntity, from_id: int, to_id: int, duration: float) -> void:
		converted.append({"unit": unit, "from": from_id, "to": to_id, "duration": duration})
	)
	EventBus.subscribe(&"unit_conversion_started", func(payload: Dictionary) -> void:
		(events["started"] as Array).append(payload)
	)
	EventBus.subscribe(&"unit_converted", func(payload: Dictionary) -> void:
		(events["converted"] as Array).append(payload)
	)
	var pop_events: Array[Dictionary] = []
	world.population_changed.connect(func(player_id: int, used: int, cap: int) -> void:
		pop_events.append({"player": player_id, "used": used, "cap": cap})
	)
	var priest: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 6.0))
	var archer: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 6.0))
	var own_militia: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.militia", Vector3(-6.5, 0.0, 7.5))
	var enemy_militia: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.militia", Vector3(-6.0, 0.0, 5.0))
	# Old owner gives the archer an attack order and selects it before conversion.
	assert_true(world.request_attack(ENEMY, _ids([archer.entity_id]), own_militia.entity_id))
	assert_eq(archer.get_worker_task(), SkirmishUnitEntity.TASK_ATTACK)
	archer.set_selected(true)
	var player_pop_before: Dictionary = world.get_population(PLAYER)
	var enemy_pop_before: Dictionary = world.get_population(ENEMY)
	var pop_archer_cost: int = archer.definition.population_cost
	pop_events.clear()
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id), "accepted")
	assert_eq(started.size(), 1, "world started signal")
	if started.size() == 1:
		assert_eq(started[0]["priest"], priest)
		assert_eq(started[0]["target"], archer)
	assert_eq((events["started"] as Array).size(), 1, "event bus started")
	if (events["started"] as Array).size() == 1:
		var started_payload: Dictionary = (events["started"] as Array)[0] as Dictionary
		assert_eq(int(started_payload["priest_entity_id"]), priest.entity_id)
		assert_eq(int(started_payload["target_entity_id"]), archer.entity_id)
		assert_eq(int(started_payload["owner_player_id"]), PLAYER)
	assert_eq(_last_feedback(feedbacks)["message"], "Priest is converting Archer.")
	assert_false(bool(_last_feedback(feedbacks)["is_error"]))
	assert_eq(archer.get_worker_task(), SkirmishUnitEntity.TASK_ATTACK, "target keeps orders during channel")
	# Channel duration 2.5 s; progress rises while channeling.
	world.advance(1.0)
	assert_true(world.is_priest_channeling(priest.entity_id))
	assert_almost_eq(world.get_priest_conversion_progress(priest.entity_id), 1.0 / 2.5, 0.001)
	assert_eq(archer.owner_player_id, ENEMY)
	world.advance(1.4)
	assert_true(world.is_priest_channeling(priest.entity_id), "2.4 s still channeling")
	world.advance(0.11)
	assert_false(world.is_priest_channeling(priest.entity_id), "complete after 2.5 s")
	assert_eq(archer.owner_player_id, PLAYER, "ownership transferred")
	assert_eq(archer.get_state().owner_player_id, PLAYER, "state owner transferred")
	assert_eq(archer.get_worker_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_eq(archer.get_task_target_id(), 0)
	assert_eq(archer.get_carried_amount(), 0)
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 16.0)
	assert_eq(converted.size(), 1, "world converted signal")
	if converted.size() == 1:
		assert_eq(converted[0]["unit"], archer)
		assert_eq(int(converted[0]["from"]), ENEMY)
		assert_eq(int(converted[0]["to"]), PLAYER)
		assert_almost_eq(float(converted[0]["duration"]), 30.0)
	assert_eq((events["converted"] as Array).size(), 1, "event bus converted")
	if (events["converted"] as Array).size() == 1:
		var payload: Dictionary = (events["converted"] as Array)[0] as Dictionary
		assert_eq(int(payload["entity_id"]), archer.entity_id)
		assert_eq(int(payload["from_player_id"]), ENEMY)
		assert_eq(int(payload["to_player_id"]), PLAYER)
		assert_almost_eq(float(payload["duration_seconds"]), 30.0)
		assert_true(payload.has("world_position"), "payload has world_position")
	var player_pop_after: Dictionary = world.get_population(PLAYER)
	var enemy_pop_after: Dictionary = world.get_population(ENEMY)
	assert_eq(int(player_pop_after["used"]), int(player_pop_before["used"]) + pop_archer_cost)
	assert_eq(int(enemy_pop_after["used"]), int(enemy_pop_before["used"]) - pop_archer_cost)
	var pop_players: Array[int] = []
	for entry: Dictionary in pop_events:
		pop_players.append(int(entry["player"]))
	assert_true(pop_players.has(PLAYER) and pop_players.has(ENEMY), "population_changed for both")
	var status: Dictionary = world.get_unit_conversion_status(archer.entity_id)
	assert_eq(status.size(), 4, "status keys")
	assert_almost_eq(float(status["remaining_seconds"]), 30.0)
	assert_almost_eq(float(status["total_seconds"]), 30.0)
	assert_eq(int(status["converted_player_id"]), PLAYER)
	assert_eq(int(status["original_player_id"]), ENEMY)
	assert_eq(world.get_converted_unit_ids(PLAYER), _ids([archer.entity_id]))
	assert_eq(world.get_converted_unit_ids(ENEMY).size(), 0)
	assert_eq(service.get_conversion_remaining(archer.entity_id), 30.0)
	assert_true(service.is_converted(archer.entity_id))
	# Feedback to both sides.
	var converter_feedback: Dictionary = {}
	var victim_feedback: Dictionary = {}
	for entry: Dictionary in feedbacks:
		if String(entry["message"]).contains("converted to your side"):
			converter_feedback = entry
		if String(entry["message"]).contains("was converted by an enemy Priest"):
			victim_feedback = entry
	assert_eq(converter_feedback.get("message", ""), "Archer converted to your side for 30s!")
	assert_eq(int(converter_feedback.get("player_id", 0)), PLAYER)
	assert_false(bool(converter_feedback.get("is_error", true)))
	assert_eq(victim_feedback.get("message", ""), "Your Archer was converted by an enemy Priest!")
	assert_eq(int(victim_feedback.get("player_id", 0)), ENEMY)
	assert_true(bool(victim_feedback.get("is_error", false)))
	# Old owner orders are rejected; new owner controls the unit.
	assert_false(world.request_move(ENEMY, _ids([archer.entity_id]), _origin(world, ENEMY)))
	assert_false(world.request_attack(ENEMY, _ids([archer.entity_id]), own_militia.entity_id))
	assert_eq(archer.get_worker_task(), SkirmishUnitEntity.TASK_IDLE)
	var destination: Vector3 = _origin(world, PLAYER) + Vector3(-4.0, 0.0, 4.0)
	assert_true(world.request_move(PLAYER, _ids([archer.entity_id]), destination))
	assert_eq(archer.get_worker_task(), SkirmishUnitEntity.TASK_MOVE)
	assert_true(world.request_attack(PLAYER, _ids([archer.entity_id]), enemy_militia.entity_id))
	assert_eq(archer.get_worker_task(), SkirmishUnitEntity.TASK_ATTACK)
	# Cooldown blocks an immediate recast.
	var feedback_count: int = feedbacks.size()
	assert_false(world.request_convert_unit(PLAYER, priest.entity_id, enemy_militia.entity_id))
	assert_eq(_last_feedback(feedbacks)["message"], "Priest ability is on cooldown.")
	assert_eq(feedbacks.size(), feedback_count + 1, "cooldown feedback emitted once")
	# Snapshot is plain and serializable; returned copies are detached.
	var snapshot: Dictionary = service.get_state_snapshot()
	assert_true(snapshot.has("channels") and snapshot.has("cooldowns") and snapshot.has("conversions"))
	var encoded: String = JSON.stringify(snapshot)
	assert_true(encoded.length() > 2, "snapshot json serializable")
	var active_copy: Dictionary = service.get_active_conversion(archer.entity_id)
	active_copy["remaining_seconds"] = -99.0
	assert_almost_eq(service.get_conversion_remaining(archer.entity_id), 30.0, 0.001, "copy detached")
	assert_eq(service.get_active_conversion(999999).size(), 0)


func test_revert_after_duration_no_revert_when_dead_and_reconversion() -> void:
	var world: SkirmishWorld = await _create_world(false)
	var service: ConversionService = world.get_conversion_service()
	var feedbacks: Array[Dictionary] = []
	_track_feedback(world, feedbacks)
	var reverted: Array[Dictionary] = []
	var reverted_events: Array[Dictionary] = []
	world.unit_conversion_reverted.connect(func(unit: SkirmishUnitEntity, to_id: int) -> void:
		reverted.append({"unit": unit, "to": to_id})
	)
	EventBus.subscribe(&"unit_conversion_reverted", func(payload: Dictionary) -> void:
		reverted_events.append(payload)
	)
	var pop_events: Array[Dictionary] = []
	world.population_changed.connect(func(player_id: int, used: int, cap: int) -> void:
		pop_events.append({"player": player_id, "used": used, "cap": cap})
	)
	var priest: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 6.0))
	var archer: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 6.0))
	# Convert, then advance 15 s: the 16 s cooldown expires before the 30 s revert.
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	world.advance(2.6)
	assert_eq(archer.owner_player_id, PLAYER)
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 16.0, 0.001)
	world.advance(15.0)
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 1.0, 0.001)
	world.advance(1.0)
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 0.0, 0.001)
	assert_almost_eq(service.get_conversion_remaining(archer.entity_id), 14.0, 0.001)
	# New owner order is active and must be cleared on revert.
	var destination: Vector3 = _origin(world, PLAYER) + Vector3(-12.0, 0.0, 6.0)
	assert_true(world.request_move(PLAYER, _ids([archer.entity_id]), destination))
	assert_eq(archer.get_worker_task(), SkirmishUnitEntity.TASK_MOVE)
	world.advance(13.9)
	assert_true(service.is_converted(archer.entity_id), "still converted before 30 s")
	assert_eq(archer.owner_player_id, PLAYER)
	assert_eq(reverted.size(), 0)
	pop_events.clear()
	world.advance(0.11)
	assert_false(service.is_converted(archer.entity_id), "conversion expired")
	assert_eq(archer.owner_player_id, ENEMY, "reverted to original owner")
	assert_eq(archer.get_state().owner_player_id, ENEMY)
	assert_eq(archer.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "revert clears orders")
	assert_eq(reverted.size(), 1, "world reverted signal")
	if reverted.size() == 1:
		assert_eq(reverted[0]["unit"], archer)
		assert_eq(int(reverted[0]["to"]), ENEMY)
	assert_eq(reverted_events.size(), 1, "event bus reverted")
	if reverted_events.size() == 1:
		assert_eq(int(reverted_events[0]["entity_id"]), archer.entity_id)
		assert_eq(int(reverted_events[0]["to_player_id"]), ENEMY)
		assert_eq(int(reverted_events[0]["from_player_id"]), PLAYER)
		assert_true(reverted_events[0].has("world_position"))
	assert_eq(world.get_converted_unit_ids(PLAYER).size(), 0)
	assert_eq(world.get_unit_conversion_status(archer.entity_id).size(), 0)
	assert_almost_eq(service.get_conversion_remaining(archer.entity_id), 0.0)
	var revert_feedback: Dictionary = _last_feedback(feedbacks)
	assert_eq(revert_feedback["message"], "Archer broke free and returned to the enemy.")
	assert_eq(int(revert_feedback["player_id"]), PLAYER)
	assert_true(bool(revert_feedback["is_error"]))
	var return_feedback: Dictionary = feedbacks[feedbacks.size() - 2]
	assert_eq(return_feedback["message"], "Archer returned to your command.")
	assert_eq(int(return_feedback["player_id"]), ENEMY)
	assert_false(bool(return_feedback["is_error"]))
	var pop_players: Array[int] = []
	for entry: Dictionary in pop_events:
		pop_players.append(int(entry["player"]))
	assert_true(pop_players.has(PLAYER) and pop_players.has(ENEMY), "revert refreshes both populations")
	assert_false(world.request_move(PLAYER, _ids([archer.entity_id]), destination), "converter lost control")
	assert_true(world.request_move(ENEMY, _ids([archer.entity_id]), _origin(world, ENEMY)), "original owner controls")
	# Hold the archer in place so the second channel is not broken by movement.
	assert_true(world.request_stop(ENEMY, _ids([archer.entity_id])))
	# Re-conversion after revert works once the priest cooldown is ready.
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 0.0, 0.001)
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id), "reconvert ok")
	world.advance(2.6)
	assert_eq(archer.owner_player_id, PLAYER, "re-converted")
	assert_eq(reverted.size(), 1, "no revert yet for second conversion")
	# A converted unit that dies never reverts (record dropped silently).
	var priest_b: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 8.0))
	var archer_b: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 8.0))
	assert_true(world.request_convert_unit(PLAYER, priest_b.entity_id, archer_b.entity_id))
	world.advance(2.6)
	assert_eq(archer_b.owner_player_id, PLAYER)
	var archer_b_id: int = archer_b.entity_id
	_kill(archer_b)
	assert_false(service.is_converted(archer_b_id), "dead converted unit record dropped")
	world.advance(31.0)
	assert_eq(reverted.size(), 2, "only the living converted archer reverted")
	assert_eq(int(reverted[1]["to"]), ENEMY)
	for payload: Dictionary in reverted_events:
		assert_true(int(payload["entity_id"]) != archer_b_id, "no revert event for dead unit")
	# Converted units revert even when their priest dies (no channel needed).
	var priest_c: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 12.0))
	var archer_c: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 12.0))
	assert_true(world.request_convert_unit(PLAYER, priest_c.entity_id, archer_c.entity_id))
	world.advance(2.6)
	assert_eq(archer_c.owner_player_id, PLAYER)
	_kill(priest_c)
	world.advance(30.2)
	assert_eq(archer_c.owner_player_id, ENEMY, "reverts after priest death")
	assert_eq(reverted.size(), 3)


func test_cancel_reasons_and_interrupt_cooldown() -> void:
	var world: SkirmishWorld = await _create_world(false)
	var service: ConversionService = world.get_conversion_service()
	var feedbacks: Array[Dictionary] = []
	_track_feedback(world, feedbacks)
	var cancelled: Array[Dictionary] = []
	var cancelled_events: Array[Dictionary] = []
	service.conversion_cancelled.connect(
		func(priest_id: int, target_id: int, owner_id: int, reason: StringName) -> void:
			cancelled.append({
				"priest": priest_id, "target": target_id, "owner": owner_id, "reason": reason,
			})
	)
	EventBus.subscribe(&"unit_conversion_cancelled", func(payload: Dictionary) -> void:
		cancelled_events.append(payload)
	)
	var priest: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 6.0))
	var archer: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 6.0))
	var enemy_militia: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.militia", Vector3(-6.0, 0.0, 5.0))
	var home: Vector3 = archer.global_position
	var origin: Vector3 = _origin(world, PLAYER)
	# (a) Target leaves range + 0.5 grace -> target_out_of_range, interrupt cooldown.
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	world.advance(1.0)
	archer.global_position = Vector3(home.x + 14.0, home.y, home.z)
	world.advance(0.1)
	assert_eq(cancelled.size(), 1)
	assert_eq(cancelled[0]["reason"], &"target_out_of_range")
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 3.0)
	assert_eq(_last_feedback(feedbacks)["message"], "Conversion cancelled: target left range.")
	assert_true(bool(_last_feedback(feedbacks)["is_error"]))
	if cancelled_events.size() == 1:
		assert_eq(cancelled_events[0]["reason"], &"target_out_of_range")
		assert_eq(int(cancelled_events[0]["priest_entity_id"]), priest.entity_id)
		assert_eq(int(cancelled_events[0]["target_entity_id"]), archer.entity_id)
		assert_eq(int(cancelled_events[0]["owner_player_id"]), PLAYER)
	else:
		fail("expected one unit_conversion_cancelled event")
	# Grace zone (within range + 0.5) does not cancel: tested implicitly by range 2.5.
	world.advance(2.9)
	assert_greater(world.get_priest_cooldown_remaining(priest.entity_id), 0.0, "interrupt cooldown still running")
	assert_false(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	assert_eq(_last_feedback(feedbacks)["message"], "Priest ability is on cooldown.")
	world.advance(0.2)
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 0.0, 0.001)
	archer.global_position = home
	# (b) Explicit move order cancels with order_changed and interrupt cooldown.
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	world.advance(0.5)
	assert_true(world.request_move(PLAYER, _ids([priest.entity_id]), origin + Vector3(-3.0, 0.0, 6.0)))
	assert_eq(cancelled.size(), 2)
	assert_eq(cancelled[1]["reason"], &"order_changed")
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 3.0)
	assert_eq(priest.get_worker_task(), SkirmishUnitEntity.TASK_MOVE)
	assert_eq(_last_feedback(feedbacks)["message"], "Conversion cancelled.")
	assert_false(bool(_last_feedback(feedbacks)["is_error"]))
	world.advance(3.1)
	# (b2) Stop order cancels a channel too.
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	world.advance(0.2)
	assert_true(world.request_stop(PLAYER, _ids([priest.entity_id])))
	assert_eq(cancelled.size(), 3)
	assert_eq(cancelled[2]["reason"], &"order_changed")
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 3.0)
	world.advance(3.1)
	# (b3) Attack order cancels a channel too.
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	world.advance(0.2)
	assert_true(world.request_attack(PLAYER, _ids([priest.entity_id]), enemy_militia.entity_id))
	assert_eq(cancelled.size(), 4)
	assert_eq(cancelled[3]["reason"], &"order_changed")
	assert_eq(priest.get_worker_task(), SkirmishUnitEntity.TASK_ATTACK)
	world.advance(3.1)
	# (c) Target dies during channel -> target_died + interrupt cooldown.
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	world.advance(0.5)
	_kill(archer)
	assert_eq(cancelled.size(), 5)
	assert_eq(cancelled[4]["reason"], &"target_died")
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 3.0)
	assert_eq(_last_feedback(feedbacks)["message"], "Conversion cancelled: target died.")
	assert_true(bool(_last_feedback(feedbacks)["is_error"]))
	world.advance(3.1)
	# (d) Priest dies during channel -> priest_died, no cooldown kept on the dead priest.
	var priest_b: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 8.0))
	var archer_b: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 8.0))
	assert_true(world.request_convert_unit(PLAYER, priest_b.entity_id, archer_b.entity_id))
	world.advance(0.5)
	_kill(priest_b)
	assert_eq(cancelled.size(), 6)
	assert_eq(cancelled[5]["reason"], &"priest_died")
	assert_almost_eq(world.get_priest_cooldown_remaining(priest_b.entity_id), 0.0, 0.001)
	assert_eq(_last_feedback(feedbacks)["message"], "Conversion cancelled: priest died.")
	assert_true(bool(_last_feedback(feedbacks)["is_error"]))
	assert_false(service.is_channeling(priest_b.entity_id))
	# (e) Target owner changes externally -> target_owner_changed.
	var priest_c: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 12.0))
	var archer_c: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 12.0))
	assert_true(world.request_convert_unit(PLAYER, priest_c.entity_id, archer_c.entity_id))
	world.advance(0.5)
	archer_c.set_owner_player_id(PLAYER)
	world.advance(0.1)
	assert_eq(cancelled.size(), 7)
	assert_eq(cancelled[6]["reason"], &"target_owner_changed")
	assert_almost_eq(world.get_priest_cooldown_remaining(priest_c.entity_id), 3.0)
	assert_eq(_last_feedback(feedbacks)["message"], "Conversion cancelled: target changed sides.")
	assert_true(bool(_last_feedback(feedbacks)["is_error"]))
	assert_false(service.cancel_for_priest(999999), "unknown priest not channeling")
	assert_almost_eq(service.get_channel_progress(999999), 0.0)
	assert_eq(service.get_channel_target(999999), 0)


func test_reservation_and_deterministic_completion_order() -> void:
	var world: SkirmishWorld = await _create_world(false)
	var service: ConversionService = world.get_conversion_service()
	var order: Array[int] = []
	world.unit_converted.connect(func(unit: SkirmishUnitEntity, _from_id: int, _to_id: int, _duration: float) -> void:
		order.append(unit.entity_id)
	)
	var priest_a: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 6.0))
	var priest_b: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 8.0))
	var archer_a: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 6.0))
	var archer_b: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 8.0))
	assert_true(world.request_convert_unit(PLAYER, priest_a.entity_id, archer_a.entity_id))
	assert_false(world.request_convert_unit(PLAYER, priest_b.entity_id, archer_a.entity_id))
	assert_eq(service.get_state_snapshot()["channels"].size(), 1, "reserved target keeps one channel")
	assert_true(world.request_convert_unit(PLAYER, priest_b.entity_id, archer_b.entity_id))
	assert_eq(service.get_state_snapshot()["channels"].size(), 2)
	world.advance(2.6)
	assert_eq(order, _ids([archer_a.entity_id, archer_b.entity_id]), "insertion order completion")
	assert_eq(world.get_converted_unit_ids(PLAYER), _ids([archer_a.entity_id, archer_b.entity_id]))
	# Reverse insertion on a second world completes in the new insertion order
	# while id queries stay sorted ascending.
	var world_b: SkirmishWorld = await _create_world(false)
	var order_b: Array[int] = []
	world_b.unit_converted.connect(func(unit: SkirmishUnitEntity, _from_id: int, _to_id: int, _duration: float) -> void:
		order_b.append(unit.entity_id)
	)
	var first: SkirmishUnitEntity = _spawn(world_b, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 6.0))
	var second: SkirmishUnitEntity = _spawn(world_b, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 8.0))
	var target_one: SkirmishUnitEntity = _spawn(world_b, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 6.0))
	var target_two: SkirmishUnitEntity = _spawn(world_b, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 8.0))
	assert_true(world_b.request_convert_unit(PLAYER, second.entity_id, target_two.entity_id))
	assert_true(world_b.request_convert_unit(PLAYER, first.entity_id, target_one.entity_id))
	world_b.advance(2.6)
	assert_eq(order_b, _ids([target_two.entity_id, target_one.entity_id]), "second world insertion order")
	assert_eq(
		world_b.get_converted_unit_ids(PLAYER),
		_ids([target_one.entity_id, target_two.entity_id]),
		"id query sorted ascending"
	)
	assert_eq(world_b.get_converted_unit_ids(ENEMY).size(), 0)


func test_invalid_ids_reset_and_blocked_when_match_live() -> void:
	var world: SkirmishWorld = await _create_world(false)
	var service: ConversionService = world.get_conversion_service()
	var feedbacks: Array[Dictionary] = []
	_track_feedback(world, feedbacks)
	assert_false(world.request_convert_unit(PLAYER, -5, 0))
	assert_eq(_last_feedback(feedbacks)["message"], "No Priest selected for conversion.")
	assert_false(world.request_convert_unit(PLAYER, 999999, 999998))
	assert_eq(_last_feedback(feedbacks)["message"], "No Priest selected for conversion.")
	assert_false(world.is_priest_channeling(999999))
	assert_almost_eq(world.get_priest_conversion_progress(999999), 0.0)
	assert_almost_eq(world.get_priest_cooldown_remaining(999999), 0.0)
	assert_eq(world.get_unit_conversion_status(999999).size(), 0)
	assert_eq(world.get_converted_unit_ids(999999).size(), 0)
	assert_false(service.cancel_for_priest(999999))
	service.notify_unit_removed(999999)
	service.advance(0.0)
	service.advance(-1.0)
	service.advance(NAN)
	world.advance(0.0)
	world.advance(-0.5)
	var priest: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-8.0, 0.0, 6.0))
	var archer: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.archer", Vector3(-5.5, 0.0, 6.0))
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id))
	world.advance(2.6)
	assert_eq(archer.owner_player_id, PLAYER)
	assert_true(service.is_converted(archer.entity_id))
	service.reset()
	assert_false(world.is_priest_channeling(priest.entity_id))
	assert_almost_eq(world.get_priest_cooldown_remaining(priest.entity_id), 0.0)
	assert_false(service.is_converted(archer.entity_id))
	assert_eq(service.get_converted_unit_ids(PLAYER).size(), 0)
	var snapshot: Dictionary = service.get_state_snapshot()
	assert_eq((snapshot["channels"] as Dictionary).size(), 0)
	assert_eq((snapshot["cooldowns"] as Dictionary).size(), 0)
	assert_eq((snapshot["conversions"] as Dictionary).size(), 0)
	# A second start_match call is a no-op and leaves the world usable.
	world.start_match()
	assert_true(service.get_state_snapshot().has("channels"))
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, archer.entity_id) == false, "already converted target still tracked after reset")
	service.reset()


func test_ai_trains_capped_priests_and_converts_enemy_unit() -> void:
	var world: SkirmishWorld = await _create_world(false)
	_force_advance_age(world, ENEMY, 3)
	assert_eq(world.get_current_age(ENEMY), &"age.castle")
	var enemy_base: Vector3 = _origin(world, ENEMY)
	PrerequisiteFixture.ensure_prerequisites(world, ENEMY, &"building.monastery", enemy_base)
	var monastery_pos: Vector3 = _find_open_position(
		world, ENEMY, &"building.monastery", enemy_base
	)
	assert_true(is_finite(monastery_pos.x), "open monastery position found")
	if not is_finite(monastery_pos.x):
		return
	var monastery: BuildingEntity = world._spawn_building(
		ENEMY, &"building.monastery", monastery_pos, true
	) as BuildingEntity
	assert_not_null(monastery)
	assert_true(monastery.is_constructed())
	var inventory: ResourceInventory = world.get_economy()[ENEMY] as ResourceInventory
	inventory.add(&"wood", 400)
	inventory.add(&"gold", 400)
	# Put a player unit right beside the AI monastery so the trained priest can reach it.
	var bait: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.archer", monastery_pos + Vector3(2.8, 0.0, 0.0)
	) as SkirmishUnitEntity
	assert_not_null(bait)
	# Keep the bait alive through the AI's slow first priest (economy/TC pacing)
	# so it is still an eligible conversion target when the priest arrives.
	bait.get_state().upgrade_max_health(100000.0)
	# GDScript lambdas capture primitives by value, so collect into an array.
	var trained_priests: Array[int] = []
	var conversions: Array[Dictionary] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if (
			unit.owner_player_id == ENEMY and unit.definition != null
			and unit.definition.unit_id == &"unit.priest"
		):
			trained_priests.append(unit.entity_id)
	)
	world.unit_converted.connect(
		func(unit: SkirmishUnitEntity, from_id: int, to_id: int, duration: float) -> void:
			conversions.append({
				"unit": unit, "from": from_id, "to": to_id, "duration": duration,
			})
	)
	world.set_ai_enabled(true)
	var guard: int = 0
	while guard < 900 and conversions.is_empty() and not world.is_match_over():
		guard += 1
		world.advance(0.1)
	assert_false(world.is_match_over(), "match still live while AI converts")
	assert_true(trained_priests.size() >= 1, "AI trained a priest")
	assert_true(conversions.size() >= 1, "AI converted a player unit")
	if not conversions.is_empty():
		assert_eq(int(conversions[0]["to"]), ENEMY)
		assert_eq(int(conversions[0]["from"]), PLAYER)
		assert_true(conversions[0]["unit"] == bait, "nearest eligible unit converted")
		assert_almost_eq(float(conversions[0]["duration"]), 30.0)
		assert_eq(bait.owner_player_id, ENEMY, "converted unit owned by AI")
		assert_eq(bait.get_state().owner_player_id, ENEMY)
		assert_true(world.get_unit_conversion_status(bait.entity_id).size() == 4)
	# Simulate further: the AI never exceeds two priests and keeps fighting/acting.
	var extra: int = 0
	while extra < 400 and not world.is_match_over():
		extra += 1
		world.advance(0.1)
	assert_less_equal(float(trained_priests.size()), 2.0, "AI priest cap of 2 respected")
	var living_ai_priests: int = 0
	for unit: SkirmishUnitEntity in world.get_units(ENEMY):
		if unit.is_alive() and unit.definition != null and unit.definition.unit_id == &"unit.priest":
			living_ai_priests += 1
	assert_less_equal(float(living_ai_priests), 2.0, "AI never fields more than 2 priests")

