extends "res://tests/framework/test_case.gd"
## Headless world tests for the RTS command layer: attack-move, Shift order
## queue, patrol, group formations and aggregated under-attack alerts.

const PLAYER: int = 1
const ENEMY: int = 2
const OPTIONS: Dictionary = {
	"auto_attack_enabled": false,
	"fog_of_war_enabled": false,
	"heroes_enabled": false,
}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestCommandLayerWorld"
	add_root_node(world)
	world.configure(map, {}, OPTIONS)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _spawn(world: SkirmishWorld, player_id: int, unit_id: StringName, position: Vector3) -> SkirmishUnitEntity:
	var unit: SkirmishUnitEntity = world._spawn_unit(player_id, unit_id, position) as SkirmishUnitEntity
	assert_not_null(unit, "spawn %s" % String(unit_id))
	return unit


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _advance_until(world: SkirmishWorld, predicate: Callable, max_seconds: float, step: float = 0.1) -> float:
	var elapsed: float = 0.0
	while elapsed < max_seconds and not world.is_match_over():
		if bool(predicate.call()):
			return elapsed
		world.advance(step)
		elapsed += step
	return elapsed


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Finds an open 14 m land corridor at least 16 m away from both Town Centers.
func _find_corridor(world: SkirmishWorld) -> Dictionary:
	var bounds: Rect2 = world.get_bounds()
	var tc_positions: Array[Vector3] = []
	for player_id: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(player_id):
			tc_positions.append(building.global_position)
	var directions: Array[Vector3] = [
		Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
		Vector3(1, 0, 1).normalized(), Vector3(-1, 0, 1).normalized(),
	]
	var length: float = 14.0
	var x: float = bounds.position.x + 8.0
	while x <= bounds.end.x - 18.0:
		var z: float = bounds.position.y + 8.0
		while z <= bounds.end.y - 18.0:
			for dir: Vector3 in directions:
				var start := Vector3(x, 0.0, z)
				var end: Vector3 = start + dir * length
				if not bounds.has_point(Vector2(end.x, end.z)):
					continue
				var ok: bool = true
				for step: int in range(9):
					var point: Vector3 = start + dir * (length * float(step) / 8.0)
					if world.is_position_blocked_for_unit(point.x, point.z, 1.1, &"land"):
						ok = false
						break
					for tc_pos: Vector3 in tc_positions:
						if _planar(point, tc_pos) < 17.0:
							ok = false
							break
					if not ok:
						break
				if not ok:
					continue
				var resolved: Vector3 = world.resolve_reachable_destination(
					Vector2(start.x, start.z), Vector2(end.x, end.z), 0.38, &"land"
				)
				if _planar(resolved, end) < 0.5:
					return {"start": start, "end": end, "dir": dir}
			z += 2.0
		x += 2.0
	return {}


func test_attack_move_engages_enemy_then_resumes_and_stops() -> void:
	var world: SkirmishWorld = await _create_world()
	var corridor: Dictionary = _find_corridor(world)
	assert_false(corridor.is_empty(), "open corridor found on test valley")
	var start: Vector3 = corridor["start"] as Vector3
	var end: Vector3 = corridor["end"] as Vector3
	var dir: Vector3 = corridor["dir"] as Vector3
	var own: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.militia", start)
	var enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.militia", start + dir * 3.0)
	enemy.get_state().apply_damage(enemy.get_health() - 1.0)
	assert_true(world.request_attack_move(PLAYER, [own.entity_id] as Array[int], end), "attack-move accepted")
	assert_eq(world.get_active_command_order(own.entity_id).get("type"), &"attack_move")
	var saw_attack: bool = false
	for step_index: int in range(20):
		if own.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			saw_attack = true
			break
		world.advance(0.1)
	assert_true(saw_attack, "attack-move acquires visible hostile")
	assert_true(enemy.is_alive() or enemy.get_health() <= 0.0, "acquired enemy engaged")
	_advance_until(world, func() -> bool: return not enemy.is_alive(), 4.0)
	assert_false(enemy.is_alive(), "acquired enemy killed")
	assert_false(world.get_active_command_order(own.entity_id).is_empty(), "resumed attack-move after kill")
	_advance_until(world, func() -> bool: return world.get_active_command_order(own.entity_id).is_empty(), 12.0)
	assert_true(_planar(own.global_position, end) < 0.6, "unit arrives at attack-move destination")
	assert_true(world.get_active_command_order(own.entity_id).is_empty(), "arrival clears active command")
	assert_eq(own.get_task(), SkirmishUnitEntity.TASK_IDLE, "unit stops at destination")


func test_attack_move_without_enemy_uses_group_formation_and_rejects_invalid() -> void:
	var world: SkirmishWorld = await _create_world()
	var corridor: Dictionary = _find_corridor(world)
	var start: Vector3 = corridor["start"] as Vector3
	var end: Vector3 = corridor["end"] as Vector3
	var units: Array[SkirmishUnitEntity] = []
	for index: int in range(4):
		units.append(_spawn(world, PLAYER, &"unit.militia", start + Vector3(float(index) * 0.7, 0.0, 0.0)))
	var ids: Array[int] = []
	for unit: SkirmishUnitEntity in units:
		ids.append(unit.entity_id)
	assert_true(world.set_formation_preference(PLAYER, ids, &"wedge"), "formation preference set")
	assert_eq(world.get_unit_formation(units[0].entity_id), &"wedge")
	assert_eq(world.get_formation_for_units(ids), &"wedge")
	assert_true(world.request_attack_move(PLAYER, ids, end), "group attack-move accepted")
	for unit: SkirmishUnitEntity in units:
		var order: Dictionary = world.get_active_command_order(unit.entity_id)
		assert_eq(order.get("type"), &"attack_move")
		assert_eq(order.get("formation"), &"wedge", "preference drives order formation")
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_MOVE, "no enemy -> moves immediately")
	_advance_until(world, func() -> bool:
		for unit: SkirmishUnitEntity in units:
			if not world.get_active_command_order(unit.entity_id).is_empty():
				return false
			if unit.get_task() != SkirmishUnitEntity.TASK_IDLE:
				return false
		return true
	, 12.0)
	var seen_positions: Array[Vector2] = []
	var nearest: float = INF
	for unit: SkirmishUnitEntity in units:
		var distance: float = _planar(unit.global_position, end)
		nearest = minf(nearest, distance)
		assert_true(distance < 5.5, "formation member near destination")
		assert_true(world.get_active_command_order(unit.entity_id).is_empty(), "order cleared on arrival")
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_IDLE, "formation member stops after arrival")
		seen_positions.append(Vector2(roundi(unit.global_position.x * 10.0), roundi(unit.global_position.z * 10.0)))
	assert_true(nearest < 0.8, "formation leader reaches destination centre")
	for i: int in range(seen_positions.size()):
		for j: int in range(i + 1, seen_positions.size()):
			assert_false(seen_positions[i] == seen_positions[j], "formation slots are distinct")
	# Invalid inputs are rejected without mutating state.
	assert_false(world.request_attack_move(PLAYER, ids, Vector3(999.0, 0.0, 999.0)), "out-of-bounds rejected")
	assert_false(world.request_attack_move(PLAYER, [] as Array[int], end), "empty ids rejected")
	assert_false(world.request_attack_move(ENEMY, ids, end), "foreign ids rejected")
	assert_false(world.request_attack_move(PLAYER, ids, end, &"bogus"), "unknown formation rejected")
	assert_false(world.set_formation_preference(PLAYER, ids, &"bogus"), "unknown formation preference rejected")


func test_shift_queue_sequence_cancel_clear_limit_and_invalid() -> void:
	var world: SkirmishWorld = await _create_world()
	var corridor: Dictionary = _find_corridor(world)
	var start: Vector3 = corridor["start"] as Vector3
	var end: Vector3 = corridor["end"] as Vector3
	var dir: Vector3 = corridor["dir"] as Vector3
	var unit: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.militia", start)
	var id: int = unit.entity_id
	var midpoint: Vector3 = start + dir * 4.0
	assert_true(world.request_move(PLAYER, [id] as Array[int], midpoint), "initial move accepted")
	assert_true(world.request_move(PLAYER, [id] as Array[int], end, &"", true), "shift move queued")
	assert_true(world.request_attack_move(PLAYER, [id] as Array[int], start, &"line", true), "shift attack-move queued")
	var pending: Array[Dictionary] = world.get_order_queue(id)
	assert_eq(pending.size(), 2, "two pending orders")
	assert_eq(pending[0].get("type"), &"move")
	assert_eq(pending[1].get("type"), &"attack_move")
	assert_eq(world.get_order_queues(PLAYER).size(), 1)
	# While the first move is active, a new Shift order appends instead of replacing.
	assert_true(world.request_patrol(PLAYER, [id] as Array[int], end + dir * 2.0, &"", true), "shift patrol queued")
	assert_eq(world.get_order_queue(id).size(), 3, "shift appends behind existing queue")
	assert_true(world.cancel_queued_order(PLAYER, [id] as Array[int], -1), "cancel last")
	assert_eq(world.get_order_queue(id).size(), 2, "last queued order removed")
	assert_true(world.clear_order_queue(PLAYER, [id] as Array[int]), "clear queue")
	assert_true(world.get_order_queue(id).is_empty(), "queue cleared")
	assert_false(world.clear_order_queue(PLAYER, [id] as Array[int]), "clearing empty queue reports false")
	assert_false(world.cancel_queued_order(PLAYER, [id] as Array[int], -1), "cancelling empty queue reports false")
	# Queue cap: 8 pending entries, 9th rejected and never evicts.
	for index: int in range(OrderQueue.new(8).get_max_length()):
		assert_true(
			world.request_move(PLAYER, [id] as Array[int], end, &"", true),
			"queue slot %d accepted" % index
		)
	assert_eq(world.get_order_queue(id).size(), 8, "queue holds eight pending orders")
	assert_false(world.request_move(PLAYER, [id] as Array[int], end, &"", true), "ninth order rejected (full)")
	assert_eq(world.get_order_queue(id).size(), 8, "full queue keeps existing orders")
	assert_false(
		world.request_queue_order(PLAYER, [id] as Array[int], {"type": &"bogus"}),
		"invalid queued order rejected"
	)
	assert_false(
		world.request_move(PLAYER, [id] as Array[int], Vector3(999.0, 0.0, 999.0), &"", true),
		"out-of-bounds queued move rejected"
	)
	# Replace queue and verify sequential execution: move to midpoint then end.
	assert_true(world.request_queue_order(PLAYER, [id] as Array[int], {
		"type": &"move", "position": midpoint,
	}, false), "replace queue starts immediately")
	assert_true(world.request_move(PLAYER, [id] as Array[int], end, &"", true), "second move queued")
	assert_eq(world.get_order_queue(id).size(), 1, "only the pending order remains in the queue")
	_advance(world, 6.0)
	assert_true(_planar(unit.global_position, end) < 0.6, "queued second move executes after first arrival")
	assert_true(world.get_order_queue(id).is_empty(), "queue drained")
	assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_IDLE, "unit idle after final queued order")


func test_patrol_alternates_engages_and_stop_cancels() -> void:
	var world: SkirmishWorld = await _create_world()
	var corridor: Dictionary = _find_corridor(world)
	var start: Vector3 = corridor["start"] as Vector3
	var end: Vector3 = corridor["end"] as Vector3
	var dir: Vector3 = corridor["dir"] as Vector3
	var unit: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.militia", start)
	var id: int = unit.entity_id
	var enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.militia", start + dir * 3.5)
	enemy.get_state().apply_damage(enemy.get_health() - 1.0)
	assert_false(world.request_patrol(PLAYER, [id] as Array[int], Vector3(999.0, 0.0, 0.0)), "out-of-bounds patrol rejected")
	assert_false(world.request_patrol(ENEMY, [id] as Array[int], end), "foreign unit patrol rejected")
	assert_true(world.request_patrol(PLAYER, [id] as Array[int], end), "patrol accepted")
	assert_eq(world.get_active_command_order(id).get("type"), &"patrol")
	_advance_until(world, func() -> bool: return not enemy.is_alive(), 6.0)
	assert_false(enemy.is_alive(), "patrol engages hostile on the way")
	_advance_until(world, func() -> bool: return not bool(world.get_active_command_order(id).get("heading_to_b", true)), 12.0)
	assert_true(_planar(unit.global_position, end) < 0.8, "patrol reaches far endpoint")
	var state: Dictionary = world.get_active_command_order(id)
	assert_eq(state.get("type"), &"patrol", "patrol stays active at endpoint")
	assert_false(bool(state.get("heading_to_b", true)), "patrol toggled back toward origin")
	_advance_until(world, func() -> bool: return bool(world.get_active_command_order(id).get("heading_to_b", false)), 12.0)
	assert_true(_planar(unit.global_position, start) < 0.8, "patrol returns to origin")
	assert_true(bool(world.get_active_command_order(id).get("heading_to_b", false)), "patrol toggled toward target again")
	_advance(world, 0.5)
	assert_true(world.request_stop(PLAYER, [id] as Array[int]), "stop accepted")
	assert_true(world.get_active_command_order(id).is_empty(), "stop clears patrol state")
	var stopped_at: Vector3 = unit.global_position
	_advance(world, 2.0)
	assert_true(_planar(unit.global_position, stopped_at) < 0.05, "stopped patrol unit stays put")


func test_under_attack_alerts_rate_limited_per_player_and_area() -> void:
	var world: SkirmishWorld = await _create_world()
	var corridor: Dictionary = _find_corridor(world)
	var start: Vector3 = corridor["start"] as Vector3
	var own: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.militia", start)
	var friend: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.militia", start + Vector3(0.6, 0.0, 0.0))
	var enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.militia", start + Vector3(1.2, 0.0, 0.0))
	var alerts: Array[Dictionary] = []
	world.under_attack_alert.connect(func(player_id: int, entity_id: int, position: Vector3, severity: StringName) -> void:
		alerts.append({"player_id": player_id, "entity_id": entity_id, "position": position, "severity": severity})
	)
	assert_almost_eq(world.get_under_attack_alert_cooldown_seconds(), 6.0)
	# Own damage (friendly source) never alerts.
	world._apply_damage_to_entity(own, 5.0, friend)
	assert_eq(alerts.size(), 0, "friendly fire does not alert")
	# First hostile hit on an own unit alerts once; repeat hits in same cell are suppressed.
	world._apply_damage_to_entity(own, 5.0, enemy)
	world._apply_damage_to_entity(own, 5.0, enemy)
	world._apply_damage_to_entity(friend, 5.0, enemy)
	assert_eq(alerts.size(), 1, "one alert for repeat hits in the same cell")
	assert_eq(int(alerts[0].get("player_id", 0)), PLAYER)
	assert_eq(alerts[0].get("severity"), &"unit")
	assert_eq(int(alerts[0].get("entity_id", 0)), own.entity_id)
	# Damaging an enemy alerts the enemy owner, never the local player.
	world._apply_damage_to_entity(enemy, 5.0, own)
	assert_eq(alerts.size(), 2, "enemy owner gets its own alert")
	assert_eq(int(alerts[1].get("player_id", 0)), ENEMY)
	# Building hits use severity "building"; different area cell alerts separately.
	var tc: BuildingEntity = null
	for building: BuildingEntity in world.get_buildings(ENEMY):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			tc = building
			break
	assert_not_null(tc, "enemy Town Center exists")
	world._apply_damage_to_entity(tc, 5.0, own)
	assert_eq(alerts.size(), 3, "building hit in a fresh cell alerts")
	assert_eq(int(alerts[2].get("player_id", 0)), ENEMY)
	assert_eq(alerts[2].get("severity"), &"building")
	# After the cooldown elapses, the original cell can alert again.
	_advance(world, 6.1)
	world._apply_damage_to_entity(own, 5.0, enemy)
	assert_eq(alerts.size(), 4, "cooldown expiry allows a fresh alert")
	assert_eq(int(alerts[3].get("player_id", 0)), PLAYER)
