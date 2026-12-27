extends "res://tests/framework/test_case.gd"
## Headless integration tests for idle-soldier auto-attack in SkirmishWorld.

const PLAYER: int = 1
const ENEMY: int = 2
const OPTIONS_ON: Dictionary = {
	"auto_attack_enabled": true,
	"fog_of_war_enabled": true,
}
const OPTIONS_NO_FOG: Dictionary = {
	"auto_attack_enabled": true,
	"fog_of_war_enabled": false,
}
const MILITIA_SPOT: Vector3 = Vector3(-2.2386, 0.0, -7.4135)


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _make_map() -> TestValleyMap:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _create_world(options: Dictionary = {}) -> SkirmishWorld:
	var map: TestValleyMap = await _make_map()
	var world := SkirmishWorld.new()
	world.name = "TestAutoAttackWorld"
	add_root_node(world)
	world.configure(map, {}, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _first_unit(world: SkirmishWorld, player_id: int, unit_id: StringName) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.definition != null and unit.definition.unit_id == unit_id:
			return unit
	return null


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


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_idle_soldier_auto_attacks_in_vision_and_returns_after_kill() -> void:
	var world: SkirmishWorld = await _create_world(OPTIONS_ON)
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var anchor: Vector3 = militia.global_position
	var enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -11.4135))
	var enemy_id: int = enemy.entity_id
	assert_true(world.is_entity_visible_to(PLAYER, enemy), "target visible via camp light")
	_advance(world, 0.1)
	assert_true(world.is_unit_auto_attacking(militia.entity_id), "auto state recorded")
	assert_eq(world.get_auto_attack_target_id(militia.entity_id), enemy_id, "nearest enemy unit acquired")
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_ATTACK, "uses normal attack task")
	assert_eq(militia.get_task_target_id(), enemy_id)
	var start_health: float = enemy.get_health()
	_advance(world, 2.5)
	assert_greater(start_health - enemy.get_health(), 0.0, "target damaged without explicit order")
	var guard: float = 0.0
	while world.get_unit_by_id(enemy_id) != null and guard < 20.0:
		_advance(world, 0.1)
		guard += 0.1
	assert_null(world.get_unit_by_id(enemy_id), "target died")
	assert_false(world.is_unit_auto_attacking(militia.entity_id), "auto state cleared on target death")
	assert_eq(world.get_auto_attack_target_id(militia.entity_id), 0)
	_advance(world, 3.0)
	assert_less_equal(_planar(militia.global_position, anchor), 1.5, "unit returned to acquire anchor")
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_IDLE, "back to idle after returning")


func test_out_of_vision_and_worker_and_zero_damage_and_channeling_never_acquire() -> void:
	var world: SkirmishWorld = await _create_world(OPTIONS_ON)
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var far_enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -17.4))
	assert_true(world.is_entity_visible_to(PLAYER, far_enemy), "visible to player via camp")
	_advance(world, 0.3)
	assert_false(world.is_unit_auto_attacking(militia.entity_id), "outside own vision: no acquire")
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_true(world.is_unit_auto_attacking(far_enemy.entity_id) == false, "workers never auto-attack")
	far_enemy.global_position = Vector3(-20.5, 0.0, -16.0)
	# Own worker next to an enemy soldier: the worker still must not auto-attack.
	var worker: SkirmishUnitEntity = world.get_units(PLAYER)[0] as SkirmishUnitEntity
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			worker = unit
			break
	var near_worker: SkirmishUnitEntity = _spawn(
		world, ENEMY, &"unit.militia", Vector3(worker.global_position.x - 4.0, 0.0, worker.global_position.z)
	)
	assert_true(world.is_entity_visible_to(PLAYER, near_worker))
	_advance(world, 0.1)
	assert_false(world.is_unit_auto_attacking(worker.entity_id), "worker never auto-attacks")
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_true(world.is_unit_auto_attacking(near_worker.entity_id), "enemy soldier does auto-attack")
	# Zero-damage fishing boat next to an enemy war galley.
	var boat: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.fishing_boat", Vector3(4.64, 0.0, -8.77))
	var galley: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.war_galley", Vector3(7.64, 0.0, -8.77))
	_advance(world, 0.1)
	assert_false(world.is_unit_auto_attacking(boat.entity_id), "zero-damage boat never auto-attacks")
	assert_eq(boat.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_true(world.is_unit_auto_attacking(galley.entity_id), "enemy war galley acquires nearby boat")
	# Channeling Priest must not auto-acquire even with an enemy in vision.
	var priest: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.priest", Vector3(-12.0, 0.0, -7.0))
	var target: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.militia", Vector3(-17.0, 0.0, -7.0))
	assert_true(world.request_convert_unit(PLAYER, priest.entity_id, target.entity_id), "channel started")
	assert_true(world.is_priest_channeling(priest.entity_id))
	_advance(world, 0.2)
	assert_true(world.is_priest_channeling(priest.entity_id), "still channeling")
	assert_false(world.is_unit_auto_attacking(priest.entity_id), "channeling priest never auto-attacks")
	assert_eq(priest.get_task(), SkirmishUnitEntity.TASK_IDLE)


func test_disabled_option_is_legacy_neutral() -> void:
	var world: SkirmishWorld = await _create_world()
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.militia", Vector3(-2.2386, 0.0, -11.4135))
	var hp: float = enemy.get_health()
	_advance(world, 2.0)
	assert_false(world.is_fog_enabled())
	assert_false(world.is_auto_attack_enabled())
	assert_false(world.is_unit_auto_attacking(militia.entity_id), "auto-attack off by default")
	assert_eq(world.get_auto_attack_target_id(militia.entity_id), 0)
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_almost_eq(enemy.get_health(), hp, 0.001, "enemy untouched")
	assert_true(world.is_entity_visible_to(PLAYER, enemy), "fog off: everything visible")


func test_explicit_orders_clear_and_override_auto_attack() -> void:
	var world: SkirmishWorld = await _create_world(OPTIONS_ON)
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var enemy_a: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -11.4135))
	var enemy_b: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-7.5, 0.0, -10.5))
	_advance(world, 0.1)
	assert_eq(world.get_auto_attack_target_id(militia.entity_id), enemy_a.entity_id, "nearest target acquired")
	assert_true(world.request_attack(PLAYER, [militia.entity_id] as Array[int], enemy_b.entity_id))
	assert_false(world.is_unit_auto_attacking(militia.entity_id), "explicit attack clears auto state")
	assert_eq(militia.get_task_target_id(), enemy_b.entity_id)
	_advance(world, 0.1)
	assert_eq(militia.get_task_target_id(), enemy_b.entity_id, "explicit target not overridden")
	assert_false(world.is_unit_auto_attacking(militia.entity_id))
	assert_true(world.request_stop(PLAYER, [militia.entity_id] as Array[int]))
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_false(world.is_unit_auto_attacking(militia.entity_id))
	_advance(world, 0.1)
	assert_eq(world.get_auto_attack_target_id(militia.entity_id), enemy_a.entity_id, "idle again re-acquires")
	var hp_a: float = enemy_a.get_health()
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], Vector3(-12.0, 0.0, -7.0)))
	assert_false(world.is_unit_auto_attacking(militia.entity_id), "explicit move clears auto state")
	_advance(world, 0.5)
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_MOVE, "move order not overridden")
	assert_false(world.is_unit_auto_attacking(militia.entity_id))
	assert_almost_eq(enemy_a.get_health(), hp_a, 0.001, "no auto damage while moving")


func test_leash_drop_returns_unit_to_anchor() -> void:
	var world: SkirmishWorld = await _create_world(OPTIONS_NO_FOG)
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var anchor: Vector3 = militia.global_position
	var enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -11.4135))
	_advance(world, 1.0)
	assert_true(world.is_unit_auto_attacking(militia.entity_id))
	assert_greater(_planar(militia.global_position, anchor), 1.5, "chased away from anchor")
	enemy.global_position = Vector3(-18.0, 0.0, -7.0)
	var hp: float = enemy.get_health()
	_advance(world, 0.1)
	assert_false(world.is_unit_auto_attacking(militia.entity_id), "out of leash drops auto state")
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_MOVE, "displaced unit walks home")
	_advance(world, 2.0)
	assert_less_equal(_planar(militia.global_position, anchor), 0.5, "returned to anchor")
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_almost_eq(enemy.get_health(), hp, 0.001, "no damage after drop")


func test_target_hidden_by_fog_drops_auto_attack() -> void:
	var world: SkirmishWorld = await _create_world(OPTIONS_ON)
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var anchor: Vector3 = militia.global_position
	var enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -11.4135))
	_advance(world, 1.0)
	assert_true(world.is_unit_auto_attacking(militia.entity_id))
	assert_greater(_planar(militia.global_position, anchor), 1.5)
	enemy.global_position = anchor + Vector3(12.5, 0.0, 0.0)
	assert_true(AutoAttackRules.is_within_leash(anchor, enemy.global_position, militia.get_vision_range()), "inside leash")
	var hp: float = enemy.get_health()
	_advance(world, 0.1)
	assert_false(world.is_position_visible_to(PLAYER, enemy.global_position), "target outside player vision")
	assert_false(world.is_entity_visible_to(PLAYER, enemy))
	assert_false(world.is_unit_auto_attacking(militia.entity_id), "hidden target drops auto state")
	_advance(world, 2.0)
	assert_less_equal(_planar(militia.global_position, anchor), 0.5, "returned after target hidden")
	assert_almost_eq(enemy.get_health(), hp, 0.001, "hidden target untouched")


func test_tie_break_and_naval_auto_attack() -> void:
	var world: SkirmishWorld = await _create_world(OPTIONS_ON)
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var enemy_a: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -12.4135))
	var enemy_b: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -2.4135))
	assert_greater(float(enemy_b.entity_id), float(enemy_a.entity_id))
	_advance(world, 0.1)
	assert_eq(world.get_auto_attack_target_id(militia.entity_id), enemy_a.entity_id, "tie breaks on smaller id")
	var own_ship: SkirmishUnitEntity = _spawn(world, PLAYER, &"unit.war_galley", Vector3(3.14, 0.0, -8.77))
	var enemy_ship: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.war_galley", Vector3(6.14, 0.0, -8.77))
	var hp: float = enemy_ship.get_health()
	_advance(world, 1.3)
	assert_true(world.is_unit_auto_attacking(own_ship.entity_id), "warship auto-attacks")
	assert_eq(world.get_auto_attack_target_id(own_ship.entity_id), enemy_ship.entity_id)
	assert_eq(own_ship.get_task(), SkirmishUnitEntity.TASK_ATTACK)
	assert_less_equal(enemy_ship.get_health(), hp - 1.0, "enemy ship took damage")


func test_ownership_change_and_death_clear_auto_state() -> void:
	var world: SkirmishWorld = await _create_world(OPTIONS_ON)
	var militia: SkirmishUnitEntity = _first_unit(world, PLAYER, &"unit.militia")
	var enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -11.4135))
	_advance(world, 0.1)
	assert_true(world.is_unit_auto_attacking(militia.entity_id))
	world._transfer_converted_owner(enemy, PLAYER)
	_advance(world, 0.1)
	assert_false(world.is_unit_auto_attacking(militia.entity_id), "friendly target drops auto state")
	assert_eq(world.get_auto_attack_target_id(militia.entity_id), 0)
	var second_enemy: SkirmishUnitEntity = _spawn(world, ENEMY, &"unit.worker", Vector3(-2.2386, 0.0, -11.4135))
	_advance(world, 0.1)
	assert_true(world.is_unit_auto_attacking(militia.entity_id))
	var militia_id: int = militia.entity_id
	world._transfer_converted_owner(militia, ENEMY)
	assert_false(world.is_unit_auto_attacking(militia_id), "converted attacker clears auto state")
	militia.get_state().apply_damage(9999.0)
	assert_false(world.is_unit_auto_attacking(militia_id), "dead unit has no auto state")
	assert_null(world.get_unit_by_id(militia_id))
	assert_not_null(second_enemy)