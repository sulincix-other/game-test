extends "res://tests/framework/test_case.gd"
## Headless unit tests for the "buildings never shake when damaged" contract:
## hit recoil is opt-out per animator, disabled for buildings by the binder,
## ignored by notify_hit / health_changed / CombatAnimationFeedback, while
## units and heroes keep their hit reaction.

class DummyEntity:
	extends Node3D
	signal health_changed(current: float, maximum: float)
	signal died()

	var visual_root: Node3D = null
	var health: float = 100.0
	var alive: bool = true
	var constructed: bool = true
	var construction_progress: float = 1.0

	func _init() -> void:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		visual_root.position = Vector3(0.0, 0.2, 0.0)
		add_child(visual_root)
		for limb_name: String in ["ArmL", "ArmR", "LegL", "LegR", "Head"]:
			var mesh := MeshInstance3D.new()
			mesh.name = limb_name
			mesh.position = Vector3(0.0, 1.0, 0.0)
			mesh.rotation = Vector3(0.1, 0.0, 0.0)
			visual_root.add_child(mesh)

	func get_visual_root() -> Node3D:
		return visual_root

	func get_state() -> Object:
		return self

	func get_hero_state() -> Object:
		return self

	func is_constructed() -> bool:
		return constructed

	func get_construction_progress() -> float:
		return construction_progress

	func is_alive() -> bool:
		return alive

	func get_current_health() -> float:
		return health

	func get_health() -> float:
		return health

	func apply_damage(amount: float) -> void:
		if not alive or amount <= 0.0:
			return
		health = maxf(health - amount, 0.0)
		health_changed.emit(health, 100.0)
		if health <= 0.0:
			alive = false
			died.emit()


class FakeCombatEmitter:
	extends Node
	signal attack_order_accepted(attacker: Variant, target: Variant)
	signal attack_resolved(attacker: Variant, target: Variant, damage: float)


func _spawn_dummy() -> DummyEntity:
	var entity: DummyEntity = DummyEntity.new()
	add_root_node(entity)
	return entity


func _assert_rest(entity: DummyEntity, label: String) -> void:
	assert_true(entity.visual_root.position.is_equal_approx(Vector3(0.0, 0.2, 0.0)), label + ": VisualRoot position at rest")
	assert_true(entity.visual_root.rotation.is_equal_approx(Vector3.ZERO), label + ": VisualRoot rotation at rest")
	assert_true(entity.visual_root.scale.is_equal_approx(Vector3.ONE), label + ": VisualRoot scale at rest")
	for limb_name: String in ["ArmL", "ArmR", "LegL", "LegR", "Head"]:
		var limb: Node3D = entity.visual_root.get_node(limb_name) as Node3D
		assert_true(limb.position.is_equal_approx(Vector3(0.0, 1.0, 0.0)), label + ": %s position at rest" % limb_name)
		assert_true(limb.rotation.is_equal_approx(Vector3(0.1, 0.0, 0.0)), label + ": %s rotation at rest" % limb_name)


func test_building_animator_disables_hit_recoil_and_ignores_damage() -> void:
	var building: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_building(building, false)
	assert_not_null(animator)
	if animator == null:
		return
	assert_false(animator.is_hit_recoil_enabled(), "attach_to_building disables hit recoil")
	var hits: Array[int] = [0]
	animator.hit_triggered.connect(func() -> void: hits[0] += 1)

	# Direct trigger is a full no-op while disabled.
	animator.trigger_hit()
	assert_eq(hits[0], 0, "disabled trigger_hit emits no hit_triggered")
	assert_eq(animator.get_hit_oneshot_remaining(), 0.0, "disabled trigger_hit starts no timer")
	assert_eq(animator.get_hit_pulse_count(), 0, "disabled trigger_hit does not increment pulse count")
	assert_false(ProceduralAnimationBinder.notify_hit(building), "notify_hit returns false for buildings")
	_assert_rest(building, "after rejected direct triggers")
	animator.advance(0.1)
	assert_false(animator.is_animating(), "building does not animate from rejected hits")

	# Repeated health drops through the state listener stay silent and still.
	for _hit: int in range(6):
		building.apply_damage(5.0)
		animator.advance(0.02)
		assert_eq(hits[0], 0, "health_changed never emits hit_triggered on a building")
		assert_eq(animator.get_hit_oneshot_remaining(), 0.0, "building hit timer remains zero")
		assert_eq(animator.get_hit_pulse_count(), 0, "building hit pulse count remains zero")
		assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "damaged building stays IDLE")
		_assert_rest(building, "during repeated building damage")
	assert_almost_eq(building.get_health(), 70.0, 0.001, "damage actually reduced building health")
	assert_false(animator.is_animating(), "damaged idle building is not animating")
	# Binder bookkeeping still tracks the latest health even though recoil is off.
	assert_almost_eq(float(animator.get_meta(ProceduralAnimationBinder.META_LAST_HEALTH)), 70.0, 0.001, "last health meta stays current")

	# Death topple is unaffected by disabled hit recoil.
	building.apply_damage(500.0)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.DEAD, "building death still triggers death animation")
	animator.advance(1.2)
	assert_almost_eq(animator.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.0001, "dead building settles toppled")
	assert_false(animator.is_animating())
	ProceduralAnimationBinder.detach(building)
	_assert_rest(building, "after detach")


func test_unit_and_hero_animators_keep_hit_recoil() -> void:
	var unit: DummyEntity = _spawn_dummy()
	var hero: DummyEntity = _spawn_dummy()
	var unit_anim: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(unit, false)
	var hero_anim: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(hero, false)
	assert_not_null(unit_anim)
	assert_not_null(hero_anim)
	if unit_anim == null or hero_anim == null:
		return
	assert_true(unit_anim.is_hit_recoil_enabled(), "unit keeps hit recoil")
	assert_true(hero_anim.is_hit_recoil_enabled(), "hero keeps hit recoil")

	unit.apply_damage(10.0)
	assert_eq(unit_anim.get_hit_pulse_count(), 1, "unit health drop pulses hit recoil")
	assert_almost_eq(unit_anim.get_hit_oneshot_remaining(), ProceduralAnimator.HIT_DURATION, 0.0001, "unit hit timer active")
	unit_anim.advance(ProceduralAnimator.HIT_DURATION * 0.5)
	assert_true(unit_anim.get_root_rotation_offset().x < -0.08, "unit hit recoil leans back")
	assert_true(unit_anim.get_root_position_offset().z < -0.05, "unit hit recoil shifts back")
	assert_true(unit_anim.get_limb_rotation_offset(&"head").x < -0.15, "unit hit recoil snaps head")
	unit_anim.advance(ProceduralAnimator.HIT_DURATION * 0.5)
	assert_almost_eq(unit_anim.get_hit_oneshot_remaining(), 0.0, 0.0001, "unit recoil decays")
	assert_true(unit_anim.get_root_position_offset().z < 0.001, "unit recoil offset returns to rest")

	assert_true(ProceduralAnimationBinder.notify_hit(hero), "notify_hit accepts heroes")
	assert_almost_eq(hero_anim.get_hit_oneshot_remaining(), ProceduralAnimator.HIT_DURATION, 0.0001, "hero notify_hit starts recoil")
	hero_anim.advance(ProceduralAnimator.HIT_DURATION * 0.5)
	assert_true(hero_anim.get_root_rotation_offset().x < -0.08, "hero hit recoil leans back")
	hero_anim.advance(ProceduralAnimator.HIT_DURATION * 0.5)
	assert_almost_eq(hero_anim.get_hit_oneshot_remaining(), 0.0, 0.0001, "hero recoil decays")
	ProceduralAnimationBinder.detach(unit)
	ProceduralAnimationBinder.detach(hero)


func test_set_hit_recoil_enabled_toggle_cancels_inflight_and_persists() -> void:
	var entity: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	entity.add_child(animator)
	animator.configure(entity)
	animator.set_idle_bob_enabled(false)
	assert_true(animator.is_hit_recoil_enabled(), "hit recoil defaults to enabled")
	var hits: Array[int] = [0]
	animator.hit_triggered.connect(func() -> void: hits[0] += 1)

	animator.trigger_hit()
	assert_eq(hits[0], 1)
	assert_eq(animator.get_hit_pulse_count(), 1)
	animator.advance(ProceduralAnimator.HIT_DURATION * 0.5)
	assert_true(animator.get_root_rotation_offset().x < -0.08, "recoil in flight before disabling")

	# Disabling mid-recoil cancels the timer and restores the rest pose immediately.
	animator.set_hit_recoil_enabled(false)
	assert_false(animator.is_hit_recoil_enabled())
	assert_eq(animator.get_hit_oneshot_remaining(), 0.0, "disabling clears in-flight hit timer")
	assert_eq(animator.get_root_position_offset(), Vector3.ZERO, "disabling clears root position offset")
	assert_eq(animator.get_root_rotation_offset(), Vector3.ZERO, "disabling clears root rotation offset")
	assert_false(animator.is_animating())
	_assert_rest(entity, "after disabling mid-recoil")

	animator.trigger_hit()
	animator.advance(0.1)
	assert_eq(hits[0], 1, "disabled trigger_hit emits nothing")
	assert_eq(animator.get_hit_pulse_count(), 1, "disabled trigger_hit keeps pulse count")
	assert_eq(animator.get_hit_oneshot_remaining(), 0.0)
	_assert_rest(entity, "after disabled trigger + advance")

	animator.reset()
	assert_false(animator.is_hit_recoil_enabled(), "reset preserves the disabled flag")
	animator.set_hit_recoil_enabled(true)
	assert_true(animator.is_hit_recoil_enabled())
	animator.trigger_hit()
	assert_eq(hits[0], 2, "re-enabled trigger_hit emits again")
	assert_eq(animator.get_hit_pulse_count(), 2)
	assert_almost_eq(animator.get_hit_oneshot_remaining(), ProceduralAnimator.HIT_DURATION, 0.0001)
	animator.advance(ProceduralAnimator.HIT_DURATION * 0.5)
	assert_true(animator.get_root_rotation_offset().x < -0.08, "re-enabled animator recoils again")
	animator.reset()
	_assert_rest(entity, "after reset")


func test_combat_feedback_never_shakes_building_target() -> void:
	var service: FakeCombatEmitter = FakeCombatEmitter.new()
	add_root_node(service)
	var hero: DummyEntity = _spawn_dummy()
	var building: DummyEntity = _spawn_dummy()
	var unit: DummyEntity = _spawn_dummy()
	ProceduralAnimationBinder.attach_to_hero(hero, false)
	var building_anim: ProceduralAnimator = ProceduralAnimationBinder.attach_to_building(building, false)
	var unit_anim: ProceduralAnimator = ProceduralAnimationBinder.attach_to_unit(unit, false)
	assert_not_null(building_anim)
	assert_not_null(unit_anim)
	if building_anim == null or unit_anim == null:
		return
	var feedback: CombatAnimationFeedback = CombatAnimationFeedback.new()
	add_root_node(feedback)
	var attack_pulses: Array[int] = [0]
	var hit_pulses: Array[int] = [0]
	feedback.attack_pulsed.connect(func(_entity: Node) -> void: attack_pulses[0] += 1)
	feedback.hit_pulsed.connect(func(_entity: Node) -> void: hit_pulses[0] += 1)
	assert_true(feedback.bind_combat_service(service))

	service.attack_resolved.emit(hero, building, 12.0)
	assert_eq(attack_pulses[0], 1, "attacker swing still pulses")
	assert_eq(hit_pulses[0], 0, "building target never emits hit_pulsed")
	assert_eq(building_anim.get_hit_pulse_count(), 0, "building hit pulse count unchanged")
	assert_almost_eq(building_anim.get_hit_oneshot_remaining(), 0.0, 0.0001, "building hit timer stays zero")
	assert_eq(building_anim.get_mode(), ProceduralAnimator.Mode.IDLE)
	_assert_rest(building, "after combat feedback hits building")
	building_anim.advance(0.05)
	_assert_rest(building, "after feedback tick on building")
	assert_eq(building.get_health(), 100.0, "feedback never changes health")

	service.attack_resolved.emit(hero, unit, 12.0)
	assert_eq(hit_pulses[0], 1, "unit target still emits hit_pulsed")
	assert_eq(unit_anim.get_hit_pulse_count(), 1, "unit hit pulse count increments")
	assert_almost_eq(unit_anim.get_hit_oneshot_remaining(), ProceduralAnimator.HIT_DURATION, 0.0001, "unit target recoils")
	feedback.unbind_combat_service()
	ProceduralAnimationBinder.detach(hero)
	ProceduralAnimationBinder.detach(building)
	ProceduralAnimationBinder.detach(unit)


func test_building_completion_has_no_pop_and_stays_full_scale_with_recoil_disabled() -> void:
	var site: DummyEntity = _spawn_dummy()
	site.constructed = false
	site.construction_progress = 0.0
	var pops: Array[int] = [0]
	var animator: ProceduralAnimator = ProceduralAnimationBinder.attach_to_building(site, false)
	assert_not_null(animator)
	if animator == null:
		return
	animator.spawn_pop_triggered.connect(func() -> void: pops[0] += 1)
	assert_false(animator.is_hit_recoil_enabled(), "site animator disables hit recoil")
	assert_false(animator.is_spawn_pop_enabled(), "site animator disables spawn pop")
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.BUILD, "unfinished site builds")
	animator.advance(0.2)
	assert_eq(animator.get_root_position_offset(), Vector3.ZERO, "site does not bob")
	assert_eq(animator.get_root_rotation_offset(), Vector3.ZERO, "site does not rock")
	assert_eq(site.visual_root.scale, Vector3.ONE, "site stays full scale at 0%")
	site.construction_progress = 0.5
	animator.advance(0.05)
	assert_eq(site.visual_root.scale, Vector3.ONE, "construction never scales VisualRoot at 50%")
	site.constructed = true
	site.construction_progress = 1.0
	animator.advance(0.001)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "completion returns to IDLE")
	assert_eq(pops[0], 0, "completion triggers no spawn pop")
	assert_eq(animator.get_pop_remaining(), 0.0, "no pop timer on completion")
	assert_eq(site.visual_root.scale, Vector3.ONE, "completion keeps exact full scale (no pop overshoot)")
	# A hit landing right after completion must not add recoil.
	site.apply_damage(10.0)
	animator.advance(0.02)
	assert_eq(animator.get_hit_oneshot_remaining(), 0.0, "damage after completion starts no recoil")
	assert_eq(animator.get_root_position_offset(), Vector3.ZERO, "damage adds no root shift")
	assert_eq(animator.get_root_rotation_offset(), Vector3.ZERO, "damage adds no root tilt")
	animator.advance(0.6)
	assert_eq(pops[0], 0, "no delayed pop either")
	assert_eq(site.visual_root.scale, Vector3.ONE, "completed building stays exactly full scale")
	assert_false(animator.is_animating(), "settled building is static")
	ProceduralAnimationBinder.detach(site)
