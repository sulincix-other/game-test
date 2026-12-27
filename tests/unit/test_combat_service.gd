extends "res://tests/framework/test_case.gd"
## Application-layer tests for the local-host authoritative CombatService.

const KNIGHT_SCENE: String = "res://scenes/entities/heroes/knight.tscn"
const VANGUARD_SCENE: String = "res://scenes/entities/heroes/vanguard.tscn"


func test_registration_returns_copy_and_is_idempotent() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	service.register_hero(null)
	service.register_hero(knight)
	service.register_hero(knight)
	service.register_hero(vanguard)

	var registered: Array[HeroEntity] = service.get_registered_heroes()
	assert_eq(registered.size(), 2)
	assert_true(registered[0] == knight)
	assert_true(registered[1] == vanguard)

	registered.clear()
	assert_eq(service.get_registered_heroes().size(), 2, "get_registered_heroes must return a copy")

	service.unregister_hero(vanguard)
	assert_eq(service.get_registered_heroes().size(), 1)
	assert_true(service.get_registered_heroes()[0] == knight)
	service.unregister_hero(null)
	service.unregister_hero(knight)
	service.unregister_hero(knight)
	assert_eq(service.get_registered_heroes().size(), 0)


func test_rejections_for_invalid_and_unregistered_heroes() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	var rejected: Array[Dictionary] = []
	service.attack_order_rejected.connect(func(attacker: HeroEntity, reason: StringName) -> void:
		rejected.append({"attacker": attacker, "reason": reason})
	)

	assert_false(service.request_attack(null, vanguard))
	assert_eq(rejected.back()["reason"], CombatService.REASON_INVALID_ATTACKER)
	assert_true(rejected.back()["attacker"] == null)

	assert_false(service.request_attack(knight, vanguard), "unregistered attacker must be rejected")
	assert_eq(rejected.back()["reason"], CombatService.REASON_NOT_REGISTERED)
	assert_true(rejected.back()["attacker"] == knight)

	service.register_hero(knight)
	assert_false(service.request_attack(knight, vanguard), "unregistered target must be rejected")
	assert_eq(rejected.back()["reason"], CombatService.REASON_NOT_REGISTERED)
	assert_false(service.request_attack(knight, null))
	assert_eq(rejected.back()["reason"], CombatService.REASON_INVALID_TARGET)
	assert_false(service.is_attacking(knight), "rejected requests must not start an attack")
	assert_null(service.get_attack_target(knight))

	# Registered heroes outside the scene tree are not valid combatants.
	var detached: HeroEntity = (load(KNIGHT_SCENE) as PackedScene).instantiate() as HeroEntity
	service.register_hero(detached)
	assert_false(service.request_attack(detached, vanguard))
	assert_eq(rejected.back()["reason"], CombatService.REASON_INVALID_ATTACKER)
	assert_false(service.request_attack(knight, detached))
	assert_eq(rejected.back()["reason"], CombatService.REASON_INVALID_TARGET)
	service.unregister_hero(detached)
	detached.free()


func test_rejections_for_self_same_team_and_dead_heroes() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var reasons: Array[StringName] = _track_rejections(service)

	assert_false(service.request_attack(knight, knight), "self target must be rejected")
	assert_eq(reasons.back(), CombatService.REASON_SELF_TARGET)

	vanguard.owner_peer_id = knight.owner_peer_id
	assert_false(service.request_attack(knight, vanguard), "attacking the same owner must be rejected")
	assert_eq(reasons.back(), CombatService.REASON_SAME_TEAM)
	vanguard.owner_peer_id = 2

	vanguard.get_hero_state().apply_damage(10000.0)
	assert_false(service.request_attack(knight, vanguard), "dead target must be rejected")
	assert_eq(reasons.back(), CombatService.REASON_TARGET_DEAD)

	var knight_two: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3(0.0, 0.0, 5.0))
	var vanguard_two: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 5.0))
	service.register_hero(knight_two)
	service.register_hero(vanguard_two)
	knight_two.get_hero_state().apply_damage(10000.0)
	assert_false(service.request_attack(knight_two, vanguard_two), "dead attacker must be rejected")
	assert_eq(reasons.back(), CombatService.REASON_ATTACKER_DEAD)
	assert_false(service.is_attacking(knight_two))


func test_accepted_attack_sets_target_and_replaces_it() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	var second: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(0.0, 0.0, 1.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	service.register_hero(second)
	var accepted: Array[Dictionary] = []
	var reasons: Array[StringName] = _track_rejections(service)
	service.attack_order_accepted.connect(func(attacker: HeroEntity, target: HeroEntity) -> void:
		accepted.append({"attacker": attacker, "target": target})
	)

	assert_true(service.request_attack(knight, vanguard))
	assert_eq(accepted.size(), 1)
	assert_true(accepted[0]["attacker"] == knight)
	assert_true(accepted[0]["target"] == vanguard)
	assert_true(service.is_attacking(knight))
	assert_true(service.get_attack_target(knight) == vanguard)
	assert_false(service.is_attacking(vanguard), "targeting is tracked per attacker")
	assert_null(service.get_attack_target(vanguard))

	assert_true(service.request_attack(knight, vanguard), "same active target stays accepted")
	assert_eq(accepted.size(), 1, "duplicate request for the active target must not re-emit accepted")
	assert_eq(reasons.size(), 0)

	assert_true(service.request_attack(knight, second), "a new target replaces the active target")
	assert_eq(accepted.size(), 2)
	assert_true(service.get_attack_target(knight) == second)
	assert_true(accepted[1]["target"] == second)


func test_in_range_ticks_deal_damage_once_per_interval() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var full: float = vanguard.get_hero_state().get_max_health()
	var resolved: Array[Dictionary] = []
	service.attack_resolved.connect(func(attacker: HeroEntity, target: HeroEntity, damage: float) -> void:
		resolved.append({"attacker": attacker, "target": target, "damage": damage})
	)
	assert_true(service.request_attack(knight, vanguard))

	# An in-range tick also cancels the attacker's chase/move order.
	knight.apply_move_order(Vector3(8.0, 0.0, 0.0))
	assert_true(knight.is_moving())
	service.advance(0.0)
	assert_false(knight.is_moving(), "in-range attacker must stop moving")
	assert_eq(resolved.size(), 1, "first in-range tick should swing immediately")
	assert_almost_eq(resolved[0]["damage"], 18.0)
	assert_true(resolved[0]["attacker"] == knight)
	assert_true(resolved[0]["target"] == vanguard)
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), full - 18.0)
	assert_almost_eq(service.get_cooldown_remaining(knight), 0.9)

	# Small ticks inside the interval must not swing again.
	for _step: int in range(8):
		service.advance(0.1)
	assert_eq(resolved.size(), 1, "cooldown must block extra hits before the interval elapses")
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), full - 18.0)
	assert_almost_eq(service.get_cooldown_remaining(knight), 0.1, 0.001)

	service.advance(0.1)
	assert_eq(resolved.size(), 2, "attack should swing again once 0.9s has elapsed")
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), full - 36.0)
	assert_almost_eq(service.get_cooldown_remaining(knight), 0.9)
	assert_true(service.is_attacking(knight), "attack continues while the target lives")


func test_cooldown_blocks_immediate_hits_and_retargeting() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(0.4, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var full: float = knight.get_hero_state().get_max_health()
	var hits: Array[float] = []
	service.attack_resolved.connect(func(_attacker: HeroEntity, _target: HeroEntity, damage: float) -> void:
		hits.append(damage)
	)
	assert_true(service.request_attack(vanguard, knight))

	service.advance(0.0)
	service.advance(0.0)
	assert_eq(hits.size(), 1, "zero-delta ticks must not bypass the cooldown")
	assert_almost_eq(hits[0], 12.0, 0.001, "Vanguard deals 12 damage per hit")
	assert_almost_eq(knight.get_hero_state().get_current_health(), full - 12.0)
	assert_almost_eq(service.get_cooldown_remaining(vanguard), 1.1)

	# Cancelling and re-requesting must not reset the swing cooldown.
	service.cancel_attack(vanguard)
	assert_true(service.request_attack(vanguard, knight))
	service.advance(0.0)
	assert_eq(hits.size(), 1, "re-requesting the attack must not reset the cooldown")

	service.advance(1.09)
	assert_eq(hits.size(), 1, "1.09s is still inside the 1.1s interval")
	assert_almost_eq(service.get_cooldown_remaining(vanguard), 0.01, 0.0005)

	service.advance(0.02)
	assert_eq(hits.size(), 2, "second hit lands once 1.1s has elapsed")
	assert_almost_eq(knight.get_hero_state().get_current_health(), full - 24.0)


func test_target_death_emits_attack_ended_and_clears_target() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	# Normalize to the original 80 HP scenario regardless of hero HP tuning.
	var state: HeroState = vanguard.get_hero_state()
	state.apply_damage(state.get_max_health() - 80.0)
	var resolved: Array[float] = []
	var ended: Array[Dictionary] = []
	service.attack_resolved.connect(func(_attacker: HeroEntity, _target: HeroEntity, damage: float) -> void:
		resolved.append(damage)
	)
	service.attack_ended.connect(func(attacker: HeroEntity, target: HeroEntity, target_died: bool) -> void:
		ended.append({"attacker": attacker, "target": target, "target_died": target_died})
	)
	assert_true(service.request_attack(knight, vanguard))

	# 80 HP / 18 damage -> 5 hits (62, 44, 26, 8, 0).
	service.advance(0.0)
	for _hit: int in range(3):
		service.advance(0.9)
	assert_eq(resolved.size(), 4)
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), 8.0)
	assert_true(vanguard.get_hero_state().is_alive())
	assert_eq(ended.size(), 0, "attack must continue while the target lives")

	knight.apply_move_order(Vector3(6.0, 0.0, 0.0))
	assert_true(knight.is_moving())
	service.advance(0.9)
	assert_eq(resolved.size(), 5)
	assert_false(vanguard.get_hero_state().is_alive())
	assert_eq(ended.size(), 1, "target death emits attack_ended exactly once")
	assert_true(ended[0]["attacker"] == knight)
	assert_true(ended[0]["target"] == vanguard)
	assert_true(ended[0]["target_died"])
	assert_false(service.is_attacking(knight), "attack target must be cleared after a kill")
	assert_null(service.get_attack_target(knight))
	assert_false(knight.is_moving(), "attacker must stop moving when the target dies")

	service.advance(2.0)
	assert_eq(resolved.size(), 5, "cleared attack must not keep hitting")
	assert_eq(ended.size(), 1, "attack_ended must not repeat")

	var reasons: Array[StringName] = _track_rejections(service)
	assert_false(service.request_attack(knight, vanguard), "dead targets stay rejected")
	assert_eq(reasons.back(), CombatService.REASON_TARGET_DEAD)


func test_cancel_attack_emits_ended_only_when_target_active() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var ended: Array[Dictionary] = []
	service.attack_ended.connect(func(attacker: HeroEntity, target: HeroEntity, target_died: bool) -> void:
		ended.append({"attacker": attacker, "target": target, "target_died": target_died})
	)

	service.cancel_attack(knight)
	service.cancel_attack(null)
	assert_eq(ended.size(), 0, "cancelling without a target must not emit")

	assert_true(service.request_attack(knight, vanguard))
	service.cancel_attack(null)
	assert_true(service.is_attacking(knight), "null cancel must not affect other attackers")

	service.cancel_attack(knight)
	assert_eq(ended.size(), 1)
	assert_true(ended[0]["attacker"] == knight)
	assert_true(ended[0]["target"] == vanguard)
	assert_false(ended[0]["target_died"])
	assert_false(service.is_attacking(knight))
	assert_null(service.get_attack_target(knight))
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), 420.0, 0.001, "cancel must not deal damage")

	service.cancel_attack(knight)
	service.advance(1.0)
	assert_eq(ended.size(), 1, "repeated cancel must not emit again")
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), 420.0, 0.001)


func test_attacker_death_ends_attack_without_target_death() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var full: float = vanguard.get_hero_state().get_max_health()
	var ended: Array[Dictionary] = []
	service.attack_ended.connect(func(attacker: HeroEntity, target: HeroEntity, target_died: bool) -> void:
		ended.append({"attacker": attacker, "target": target, "target_died": target_died})
	)
	assert_true(service.request_attack(knight, vanguard))
	service.advance(0.0)
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), full - 18.0)

	knight.get_hero_state().apply_damage(10000.0)
	assert_false(service.is_attacking(knight), "dead attacker is no longer attacking")
	service.advance(0.1)
	assert_eq(ended.size(), 1, "attacker death ends the attack once")
	assert_true(ended[0]["attacker"] == knight)
	assert_true(ended[0]["target"] == vanguard)
	assert_false(ended[0]["target_died"], "attacker death must not report target_died")
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), full - 18.0, 0.001, "dead attacker deals no damage")

	service.advance(5.0)
	assert_eq(ended.size(), 1)
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), full - 18.0)


func test_out_of_range_tick_issues_chase_move_order() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(6.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var full: float = vanguard.get_hero_state().get_max_health()
	var started: Array[Vector3] = []
	knight.move_order_started.connect(func(destination: Vector3) -> void:
		started.append(destination)
	)
	assert_true(service.request_attack(knight, vanguard))
	assert_false(knight.is_moving(), "request_attack alone must not move the hero")

	service.advance(0.05)
	assert_true(knight.is_moving(), "out-of-range tick must issue a chase move order")
	assert_eq(started.size(), 1)
	assert_almost_eq(CombatRules.flat_distance(started[0], Vector3(6.0, 0.0, 0.0)), 0.0, 0.001)
	assert_almost_eq(CombatRules.flat_distance(knight.get_move_destination(), vanguard.global_position), 0.0, 0.001)
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), full, 0.001, "no damage while out of range")

	service.advance(0.05)
	assert_eq(started.size(), 1, "chase must not be re-issued every tick")

	# The target moving more than 0.75m triggers an immediate refresh.
	vanguard.global_position = Vector3(7.0, 0.0, 0.0)
	service.advance(0.05)
	assert_eq(started.size(), 2, "target displacement beyond 0.75m refreshes the chase order")
	assert_almost_eq(CombatRules.flat_distance(started[1], Vector3(7.0, 0.0, 0.0)), 0.0, 0.001)

	# Periodic refresh once CHASE_REPATH_INTERVAL elapsed since the last order.
	service.advance(CombatService.CHASE_REPATH_INTERVAL + 0.01)
	assert_eq(started.size(), 3, "chase order refreshes after the repath interval")
	assert_almost_eq(CombatRules.flat_distance(started[2], Vector3(7.0, 0.0, 0.0)), 0.0, 0.001)

	# A stalled attacker resumes chasing on the next tick.
	knight.stop_movement()
	assert_false(knight.is_moving())
	service.advance(0.01)
	assert_true(knight.is_moving(), "stalled attacker must resume chasing")
	assert_eq(started.size(), 4)

	# Entering range stops the chase and swings on the next ready tick.
	vanguard.global_position = knight.global_position + Vector3(1.0, 0.0, 0.0)
	service.advance(0.0)
	assert_false(knight.is_moving(), "entering range must stop the chase")
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), full - 18.0, 0.001)


func test_cancel_attack_keeps_existing_move_order() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(6.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	assert_true(service.request_attack(knight, vanguard))
	service.advance(0.0)
	assert_true(knight.is_moving(), "out-of-range tick should start chasing")
	service.cancel_attack(knight)
	assert_true(knight.is_moving(), "cancel_attack must not stop hero movement")
	assert_false(service.is_attacking(knight))


func test_target_killed_externally_ends_attack_on_next_tick() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(6.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var ended: Array[Dictionary] = []
	service.attack_ended.connect(func(attacker: HeroEntity, target: HeroEntity, target_died: bool) -> void:
		ended.append({"attacker": attacker, "target": target, "target_died": target_died})
	)
	assert_true(service.request_attack(knight, vanguard))
	service.advance(0.0)
	assert_true(knight.is_moving())
	vanguard.get_hero_state().apply_damage(10000.0)
	service.advance(0.1)
	assert_eq(ended.size(), 1)
	assert_true(ended[0]["target_died"])
	assert_false(service.is_attacking(knight))
	assert_false(knight.is_moving(), "chase stops when the target is already dead")
	service.advance(1.0)
	assert_eq(ended.size(), 1)


func test_freed_target_ends_attack_once_on_next_tick() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(6.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var ended: Array[Dictionary] = []
	service.attack_ended.connect(func(attacker: HeroEntity, target: HeroEntity, target_died: bool) -> void:
		ended.append({"attacker": attacker, "target": target, "target_died": target_died})
	)
	assert_true(service.request_attack(knight, vanguard))
	service.advance(0.0)
	assert_true(knight.is_moving())

	vanguard.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(vanguard))
	service.advance(0.0)
	assert_eq(ended.size(), 1, "freed target ends the attack once")
	assert_true(ended[0]["attacker"] == knight)
	assert_null(ended[0]["target"], "freed target is reported as null")
	assert_true(ended[0]["target_died"])
	assert_false(service.is_attacking(knight))
	assert_false(knight.is_moving(), "chasing attacker stops when the target is freed")
	service.advance(1.0)
	assert_eq(ended.size(), 1)


func test_unregistering_attacker_ends_active_attack() -> void:
	var service: CombatService = _new_service()
	var knight: HeroEntity = await _spawn_hero(KNIGHT_SCENE, Vector3.ZERO)
	var vanguard: HeroEntity = await _spawn_hero(VANGUARD_SCENE, Vector3(1.0, 0.0, 0.0))
	service.register_hero(knight)
	service.register_hero(vanguard)
	var ended: Array[bool] = []
	service.attack_ended.connect(func(_attacker: HeroEntity, _target: HeroEntity, target_died: bool) -> void:
		ended.append(target_died)
	)
	assert_true(service.request_attack(knight, vanguard))
	service.unregister_hero(knight)
	assert_eq(ended, [false])
	service.advance(1.0)
	assert_almost_eq(vanguard.get_hero_state().get_current_health(), 420.0, 0.001, "unregistered attacker must not swing")


func _new_service() -> CombatService:
	var service: CombatService = CombatService.new()
	service.set_physics_process(false)
	add_root_node(service)
	return service


func _spawn_hero(scene_path: String, position: Vector3) -> HeroEntity:
	var scene: PackedScene = load(scene_path) as PackedScene
	assert_not_null(scene, "%s should load" % scene_path)
	if scene == null:
		return null
	var hero: HeroEntity = scene.instantiate() as HeroEntity
	assert_not_null(hero, "%s must have a HeroEntity root" % scene_path)
	if hero == null:
		return null
	add_root_node(hero)
	hero.global_position = position
	await get_scene_tree().process_frame
	return hero


func _track_rejections(service: CombatService) -> Array[StringName]:
	var reasons: Array[StringName] = []
	service.attack_order_rejected.connect(func(_attacker: HeroEntity, reason: StringName) -> void:
		reasons.append(reason)
	)
	return reasons
