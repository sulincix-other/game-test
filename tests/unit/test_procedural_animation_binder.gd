extends "res://tests/framework/test_case.gd"
## Headless unit tests for ProceduralAnimationBinder and CombatAnimationFeedback.

class DummyEntity:
	extends Node3D
	signal health_changed(current: float, maximum: float)
	signal died()

	var visual_root: Node3D = null
	var moving: bool = false
	var worker_task: StringName = &"idle"
	var alive: bool = true
	var health: float = 100.0
	var constructed: bool = true
	var construction_progress: float = 1.0

	func _init() -> void:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		visual_root.position = Vector3(0.0, 0.25, 0.0)
		visual_root.scale = Vector3.ONE * 1.2
		add_child(visual_root)
		for index: int in range(5):
			var limb_names: Array[String] = ["ArmL", "ArmR", "LegL", "LegR", "Hammer"]
			var mesh := MeshInstance3D.new()
			mesh.name = limb_names[index]
			mesh.position = Vector3(0.0, 1.0 - 0.1 * index, 0.0)
			mesh.rotation = Vector3(0.2, 0.0, 0.1)
			visual_root.add_child(mesh)

	func get_visual_root() -> Node3D:
		return visual_root

	func is_moving() -> bool:
		return moving

	func get_hero_state() -> Object:
		return self

	func get_state() -> Object:
		return self

	func get_worker_task() -> StringName:
		return worker_task

	func is_constructed() -> bool:
		return constructed

	func get_construction_progress() -> float:
		return construction_progress

	func is_alive() -> bool:
		return alive

	func get_current_health() -> float:
		return health

	func apply_damage(amount: float) -> void:
		if not alive or amount <= 0.0:
			return
		health = maxf(health - amount, 0.0)
		health_changed.emit(health, 100.0)
		if health <= 0.0:
			alive = false
			died.emit()

	func revive() -> void:
		alive = true
		health = 100.0


class FakeCombatService:
	extends Node
	signal attack_order_accepted(attacker: Variant, target: Variant)
	signal attack_resolved(attacker: Variant, target: Variant, damage: float)


func _spawn_dummy() -> DummyEntity:
	var entity: DummyEntity = DummyEntity.new()
	add_root_node(entity)
	return entity


func _limb(entity: DummyEntity, limb_name: String) -> MeshInstance3D:
	return entity.visual_root.get_node(limb_name) as MeshInstance3D


func _assert_visual_base(entity: DummyEntity, label: String) -> void:
	assert_almost_eq(entity.visual_root.position.y, 0.25, 0.0001, label + ": root pos")
	assert_almost_eq(entity.visual_root.rotation.x, 0.0, 0.0001, label + ": root rot")
	assert_almost_eq(entity.visual_root.scale.x, 1.2, 0.0001, label + ": root scale")
	assert_almost_eq(_limb(entity, "ArmR").rotation.x, 0.2, 0.0001, label + ": ArmR rot")


func test_attach_to_hero_idempotent_sync_and_detach() -> void:
	var hero: DummyEntity = _spawn_dummy()
	hero.position = Vector3(2.0, 0.0, -1.0)
	var host_transform: Transform3D = hero.transform
	var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(hero, false)
	assert_not_null(animator)
	assert_eq(animator.get_parent(), hero)
	assert_eq(animator.get_name(), "ProceduralAnimator")
	assert_true(ProceduralAnimationBinder.get_animator(hero) == animator)
	assert_eq(animator.get_meta(ProceduralAnimationBinder.META_ROLE), ProceduralAnimationBinder.ROLE_HERO)
	assert_false(animator.is_processing(), "auto_process false honored")
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE)
	var again: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(hero, true)
	assert_true(again == animator, "attach_to_hero is idempotent")
	assert_eq(hero.get_child_count(), 2, "only VisualRoot + one animator exist")
	assert_false(animator.is_processing(), "existing animator keeps its process mode")

	hero.moving = true
	hero.position += Vector3(0.0, 0.0, 0.6)
	animator.advance(0.12)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.MOVE, "is_moving drives MOVE")
	assert_true(animator.is_displacement_gait_enabled(), "hero gait follows real displacement")
	assert_true(absf(animator.get_limb_rotation_offset(&"arm_r").x) > 0.1)
	# Blocked / no-displacement movement never walks in place.
	animator.advance(0.6)
	assert_true(absf(animator.get_limb_rotation_offset(&"arm_r").x) < 0.0001, "standing still fades stride to zero")
	hero.moving = false
	animator.advance(0.05)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "stopping returns to IDLE")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO, "limbs reset on IDLE")
	host_transform = hero.transform

	hero.apply_damage(15.0)
	assert_almost_eq(animator.get_hit_oneshot_remaining(), ProceduralAnimator.HIT_DURATION, 0.0001, "damage triggers hit recoil")
	animator.advance(ProceduralAnimator.HIT_DURATION)
	assert_almost_eq(animator.get_hit_oneshot_remaining(), 0.0, 0.0001)
	hero.apply_damage(200.0)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.DEAD, "died triggers death")
	animator.advance(1.2)
	assert_almost_eq(animator.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.0001, "dead hero stays toppled")
	assert_false(animator.is_animating())
	assert_false(ProceduralAnimationBinder.notify_attack(hero), "dead hero ignores attack pulses")
	assert_true(animator.get_attack_oneshot_remaining() == 0.0)

	hero.revive()
	animator.advance(0.01)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "revived hero leaves DEAD")
	assert_true(absf(animator.get_root_rotation_offset().x) < 0.001, "revive resets topple")
	assert_eq(animator.get_limb_rotation_offset(&"arm_l"), Vector3.ZERO, "revive resets splayed limbs")

	assert_true(ProceduralAnimationBinder.notify_attack(hero), "notify_attack pulses")
	assert_almost_eq(animator.get_attack_oneshot_remaining(), ProceduralAnimator.ATTACK_ONESHOT_DURATION, 0.0001)
	animator.advance(0.05)
	assert_true(ProceduralAnimationBinder.notify_hit(hero), "notify_hit pulses")
	assert_almost_eq(animator.get_hit_oneshot_remaining(), ProceduralAnimator.HIT_DURATION, 0.0001)
	assert_true(hero.transform.is_equal_approx(host_transform), "host entity transform never written")

	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.1)
	ProceduralAnimationBinder.detach(hero)
	assert_null(ProceduralAnimationBinder.get_animator(hero))
	assert_false(ProceduralAnimationBinder.notify_attack(hero))
	_assert_visual_base(hero, "detach restores base")
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(animator), "detached animator freed")
	assert_eq(hero.get_child_count(), 1, "animator child removed")
	var reattached: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(hero, false)
	assert_not_null(reattached)
	assert_true(reattached != animator, "reattach creates a fresh animator")
	hero.moving = true
	reattached.advance(0.1)
	assert_eq(reattached.get_mode(), ProceduralAnimator.Mode.MOVE)
	ProceduralAnimationBinder.detach(hero)
	ProceduralAnimationBinder.detach(hero)
	ProceduralAnimationBinder.detach(null)
	assert_null(ProceduralAnimationBinder.attach_to_hero(null))


func test_attach_to_unit_task_and_movement_modes() -> void:
	var unit: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(unit, false)
	assert_not_null(animator)
	assert_true(ProceduralAnimationBinder.attach_to_unit(unit, false) == animator, "attach_to_unit is idempotent")
	assert_eq(animator.get_meta(ProceduralAnimationBinder.META_ROLE), ProceduralAnimationBinder.ROLE_UNIT)
	assert_eq(unit.get_child_count(), 2)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE)

	unit.worker_task = &"gather"
	animator.advance(0.2)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.GATHER, "gather task drives GATHER")
	assert_true(animator.get_limb_rotation_offset(&"arm_r").x < -0.1)
	assert_true(animator.is_animating())

	unit.worker_task = &"build"
	animator.advance(0.3)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD, "build task drives BUILD")
	assert_true(animator.get_limb_rotation_offset(&"arm_r").x < -0.2)

	unit.worker_task = &"move"
	unit.moving = true
	unit.position += Vector3(0.0, 0.0, 0.6)
	animator.advance(0.12)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.MOVE, "moving drives MOVE")
	assert_true(absf(animator.get_limb_rotation_offset(&"leg_l").x) > 0.1)

	unit.worker_task = &"idle"
	unit.moving = false
	animator.advance(0.05)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "generic fallback returns to IDLE")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)

	unit.worker_task = &""
	unit.moving = true
	animator.advance(0.1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.MOVE, "missing task falls back to moving flag")

	animator.set_mode(ProceduralAnimator.Mode.ATTACK)
	unit.worker_task = &"gather"
	animator.advance(0.1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.ATTACK, "forced ATTACK mode is respected by sync")

	unit.alive = false
	animator.advance(0.05)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.DEAD, "unit state death drives DEAD")
	animator.advance(1.2)
	assert_almost_eq(animator.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.0001)
	assert_false(animator.is_animating())
	ProceduralAnimationBinder.detach(unit)
	_assert_visual_base(unit, "unit detach base")
	assert_null(ProceduralAnimationBinder.get_animator(unit))


func test_attach_to_building_construction_full_scale_no_pop_and_death() -> void:
	var building: DummyEntity = _spawn_dummy()
	building.constructed = false
	building.construction_progress = 0.0
	var pops: Array[int] = [0]
	var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_building(building, false)
	assert_not_null(animator)
	pops[0] = 0
	animator.spawn_pop_triggered.connect(func() -> void: pops[0] += 1)
	assert_true(ProceduralAnimationBinder.attach_to_building(building, false) == animator, "attach_to_building is idempotent")
	assert_eq(animator.get_meta(ProceduralAnimationBinder.META_ROLE), ProceduralAnimationBinder.ROLE_BUILDING)
	assert_eq(building.get_child_count(), 2)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD, "unfinished building builds immediately")
	assert_almost_eq(animator.get_scale_factor(), 1.0, 0.0001, "construction never shrinks the building")
	assert_almost_eq(building.visual_root.scale.x, 1.2, 0.0001, "VisualRoot stays full scale at 0%")
	assert_false(animator.is_spawn_pop_enabled(), "buildings disable spawn pop")
	assert_almost_eq(animator.get_scale_factor(), ProceduralAnimationBinder.MIN_CONSTRUCTION_SCALE, 0.0001, "legacy constant is neutral 1.0")

	animator.advance(0.2)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD)
	assert_true(animator.get_limb_rotation_offset(&"arm_r").x < -0.1, "hammering limb pose while building")
	assert_eq(animator.get_root_position_offset(), Vector3.ZERO, "construction site does not bob")
	assert_eq(animator.get_root_rotation_offset(), Vector3.ZERO, "construction site does not rock or wobble")
	assert_almost_eq(building.visual_root.position.y, 0.25, 0.0001, "VisualRoot stays level while building")
	assert_almost_eq(building.visual_root.rotation.x, 0.0, 0.0001, "VisualRoot stays unrotated while building")
	assert_almost_eq(building.visual_root.scale.x, 1.2, 0.0001, "VisualRoot stays full scale while building")

	for progress_step: float in [0.1, 0.4, 0.75, 0.99]:
		building.construction_progress = progress_step
		animator.advance(0.05)
		assert_almost_eq(animator.get_scale_factor(), 1.0, 0.0001, "animator scale neutral at %.2f" % progress_step)
		assert_true(building.visual_root.scale.is_equal_approx(Vector3.ONE * 1.2), "VisualRoot never scale-grows at %.2f" % progress_step)
		assert_eq(pops[0], 0, "no pop while unfinished")

	building.constructed = true
	building.construction_progress = 1.0
	animator.advance(0.001)
	assert_eq(pops[0], 0, "completion fires no pop")
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "completed building idles")
	assert_almost_eq(animator.get_scale_factor(), 1.0, 0.0001)
	assert_almost_eq(animator.get_pop_remaining(), 0.0, 0.0001, "no pop timer on completion")
	assert_almost_eq(building.visual_root.scale.x, 1.2, 0.0001, "completion keeps full scale (no overshoot)")
	animator.advance(0.14)
	assert_almost_eq(building.visual_root.scale.x, 1.2, 0.0001, "no pop mid-way after completion")
	animator.advance(0.5)
	assert_eq(pops[0], 0)
	assert_false(animator.is_animating())
	assert_almost_eq(building.visual_root.position.y, 0.25, 0.0001, "completed building is static (no idle bob)")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)
	animator.trigger_spawn_pop()
	animator.advance(0.4)
	assert_eq(pops[0], 0, "manual spawn pop is a no-op while disabled")
	assert_almost_eq(animator.get_pop_remaining(), 0.0, 0.0001)
	assert_almost_eq(building.visual_root.scale.x, 1.2, 0.0001, "no repeated pop after completion")
	assert_almost_eq(building.visual_root.rotation.x, 0.0, 0.0001)

	# Buildings never play hit recoil when damaged.
	assert_false(animator.is_hit_recoil_enabled(), "building animators disable hit recoil")
	var pulses_before: int = animator.get_hit_pulse_count()
	assert_false(ProceduralAnimationBinder.notify_hit(building), "notify_hit rejects buildings")
	building.apply_damage(30.0)
	animator.advance(0.1)
	assert_eq(animator.get_hit_oneshot_remaining(), 0.0, "damage never starts building hit recoil")
	assert_eq(animator.get_hit_pulse_count(), pulses_before, "building hit pulse count unchanged")
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "damaged finished building stays IDLE")
	assert_almost_eq(building.visual_root.position.y, 0.25, 0.0001, "damaged building root stays level")
	assert_almost_eq(building.visual_root.position.z, 0.0, 0.0001, "damaged building root never shifts")
	assert_almost_eq(building.visual_root.rotation.x, 0.0, 0.0001, "damaged building root never rocks")
	assert_almost_eq(building.visual_root.scale.x, 1.2, 0.0001, "damaged building scale unchanged")
	assert_eq(animator.get_limb_rotation_offset(&"head"), Vector3.ZERO, "damaged building limbs stay still")

	building.apply_damage(150.0)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.DEAD, "building died triggers DEAD")
	animator.advance(1.2)
	assert_almost_eq(animator.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.0001)
	assert_almost_eq(building.visual_root.scale.x, 1.2, 0.0001, "death keeps finished scale")
	assert_false(animator.is_animating())
	ProceduralAnimationBinder.detach(building)
	_assert_visual_base(building, "building detach base")
	assert_null(ProceduralAnimationBinder.get_animator(building))


class DummyLegacySquashedSite extends DummyEntity:
	## Mimics a legacy squashed site (root at 0.5 under construction) whose
	## finished/rest scale is always ONE.
	func get_visual_base_scale() -> Vector3:
		return Vector3.ONE

	func get_visual_rest_scale() -> Vector3:
		return Vector3.ONE


func test_attach_to_building_never_scales_root_and_neutralizes_legacy_squash() -> void:
	var site: DummyLegacySquashedSite = DummyLegacySquashedSite.new()
	add_root_node(site)
	site.constructed = false
	site.construction_progress = 0.0
	site.visual_root.scale = Vector3(1.0, 0.5, 1.0)
	var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_building(site, false)
	assert_not_null(animator)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD)
	assert_almost_eq(animator.get_scale_factor(), 1.0, 0.0001, "no construction scale factor")
	assert_true(site.visual_root.scale.is_equal_approx(Vector3.ONE), "legacy squash is neutralized to full base scale")
	site.construction_progress = 0.5
	animator.advance(0.05)
	assert_true(site.visual_root.scale.is_equal_approx(Vector3.ONE), "progress never scales VisualRoot")
	ProceduralAnimationBinder.detach(site)
	assert_true(site.visual_root.scale.is_equal_approx(Vector3.ONE), "detach restores entity rest scale ONE")
	assert_null(ProceduralAnimationBinder.get_animator(site))
	# Re-attach mid-construction: still full scale, completion has no pop.
	animator = ProceduralAnimationBinder.attach_to_building(site, false)
	assert_not_null(animator)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD)
	site.constructed = true
	site.construction_progress = 1.0
	animator.advance(0.001)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE)
	assert_almost_eq(animator.get_pop_remaining(), 0.0, 0.0001, "completion never starts a pop")
	assert_true(site.visual_root.scale.is_equal_approx(Vector3.ONE), "completion keeps full scale with no overshoot")
	animator.advance(0.5)
	assert_true(site.visual_root.scale.is_equal_approx(Vector3.ONE), "scale stays ONE after completion ticks")
	ProceduralAnimationBinder.detach(site)
	assert_true(site.visual_root.scale.is_equal_approx(Vector3.ONE), "detach after completion keeps full scale")


func test_combat_animation_feedback_pulses_attackers_and_targets() -> void:
	var service: FakeCombatService = FakeCombatService.new()
	add_root_node(service)
	var hero: DummyEntity = _spawn_dummy()
	var target: DummyEntity = _spawn_dummy()
	var hero_animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(hero, false)
	var target_animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(target, false)
	var feedback: CombatAnimationFeedback = CombatAnimationFeedback.new()
	add_root_node(feedback)
	var attack_pulses: Array[int] = [0]
	var hit_pulses: Array[int] = [0]
	feedback.attack_pulsed.connect(func(_entity: Node) -> void: attack_pulses[0] += 1)
	feedback.hit_pulsed.connect(func(_entity: Node) -> void: hit_pulses[0] += 1)

	assert_false(feedback.bind_combat_service(null))
	assert_true(feedback.bind_combat_service(service))
	assert_true(feedback.bind_combat_service(service), "bind is idempotent")
	assert_true(feedback.get_bound_service() == service)

	service.attack_order_accepted.emit(hero, target)
	assert_almost_eq(hero_animator.get_attack_oneshot_remaining(), ProceduralAnimator.ATTACK_ONESHOT_DURATION, 0.0001, "order accepted pulses attack")
	assert_eq(attack_pulses[0], 1)
	assert_eq(hit_pulses[0], 0)
	assert_eq(target_animator.get_hit_oneshot_remaining(), 0.0)
	hero_animator.advance(0.1)
	assert_true(hero_animator.get_attack_oneshot_remaining() < ProceduralAnimator.ATTACK_ONESHOT_DURATION)

	service.attack_resolved.emit(hero, target, 12.0)
	assert_almost_eq(hero_animator.get_attack_oneshot_remaining(), ProceduralAnimator.ATTACK_ONESHOT_DURATION, 0.0001, "resolved swing restarts attack pulse")
	assert_almost_eq(target_animator.get_hit_oneshot_remaining(), ProceduralAnimator.HIT_DURATION, 0.0001, "resolved hit pulses target recoil")
	assert_eq(attack_pulses[0], 2)
	assert_eq(hit_pulses[0], 1)
	assert_eq(hero.health, 100.0, "feedback never changes health")
	assert_eq(target.health, 100.0)

	service.attack_resolved.emit(null, null, 0.0)
	assert_eq(attack_pulses[0], 2, "null entities ignored safely")
	assert_eq(hit_pulses[0], 1)

	feedback.unbind_combat_service()
	assert_null(feedback.get_bound_service())
	target_animator.advance(ProceduralAnimator.HIT_DURATION)
	assert_almost_eq(target_animator.get_hit_oneshot_remaining(), 0.0, 0.0001)
	hero_animator.advance(ProceduralAnimator.ATTACK_ONESHOT_DURATION)
	service.attack_resolved.emit(hero, target, 5.0)
	assert_eq(attack_pulses[0], 2, "unbound feedback stays silent")
	assert_eq(hit_pulses[0], 1)
	assert_almost_eq(hero_animator.get_attack_oneshot_remaining(), 0.0, 0.0001)
	assert_almost_eq(target_animator.get_hit_oneshot_remaining(), 0.0, 0.0001)
	assert_true(feedback.bind_combat_service(service), "rebind works")
	service.attack_order_accepted.emit(hero, target)
	assert_eq(attack_pulses[0], 3)
	feedback.unbind_combat_service()
	ProceduralAnimationBinder.detach(hero)
	ProceduralAnimationBinder.detach(target)

