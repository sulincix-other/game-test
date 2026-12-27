extends "res://tests/framework/test_case.gd"
## Headless unit tests for ProceduralAnimator (presentation-only animation).

const DUMMY_LIMBS: Array[String] = ["ArmL", "ArmR", "LegL", "LegR", "Head", "Sword", "Body"]


class DummyEntity:
	extends Node3D
	signal health_changed(current: float, maximum: float)
	signal died()

	var visual_root: Node3D = null
	var moving: bool = false
	var worker_task: StringName = &"idle"
	var alive: bool = true
	var health: float = 100.0
	var max_health: float = 100.0
	var constructed: bool = true
	var construction_progress: float = 1.0

	func _init() -> void:
		visual_root = _build_visual_root()
		add_child(visual_root)

	static func _build_visual_root() -> Node3D:
		var root := Node3D.new()
		root.name = "VisualRoot"
		root.position = Vector3(0.0, 0.1, 0.0)
		for index: int in range(DUMMY_LIMBS.size()):
			var mesh := MeshInstance3D.new()
			mesh.name = DUMMY_LIMBS[index]
			var box := BoxMesh.new()
			box.size = Vector3(0.1, 0.4, 0.1)
			mesh.mesh = box
			mesh.position = Vector3(0.0, 1.2 - 0.1 * index, 0.0)
			mesh.rotation = Vector3(0.1 + 0.05 * index, 0.0, -0.05 * index)
			root.add_child(mesh)
		return root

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
		health_changed.emit(health, max_health)
		if health <= 0.0:
			alive = false
			died.emit()

	func revive() -> void:
		alive = true
		health = max_health


func _spawn_dummy() -> DummyEntity:
	var entity: DummyEntity = DummyEntity.new()
	add_root_node(entity)
	return entity


func _make_animator(entity: DummyEntity) -> ProceduralAnimator:
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	animator.name = "Animator"
	entity.add_child(animator)
	animator.configure(entity)
	animator.set_auto_process(false)
	return animator


func _limb(entity: DummyEntity, limb_name: String) -> MeshInstance3D:
	return entity.visual_root.get_node(limb_name) as MeshInstance3D


func _assert_base_root(entity: DummyEntity, animator: ProceduralAnimator, label: String) -> void:
	assert_eq(animator.get_root_position_offset(), Vector3.ZERO, label + ": root pos offset")
	assert_eq(animator.get_root_rotation_offset(), Vector3.ZERO, label + ": root rot offset")
	assert_almost_eq(entity.visual_root.position.x, 0.0, 0.0001, label + ": root x")
	assert_almost_eq(entity.visual_root.position.y, 0.1, 0.0001, label + ": root y")
	assert_almost_eq(entity.visual_root.rotation.x, 0.0, 0.0001, label + ": root rot x")
	assert_eq(entity.visual_root.scale, Vector3.ONE, label + ": root scale")


func test_idle_breathing_and_reset_to_base() -> void:
	var entity: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = _make_animator(entity)
	assert_true(animator.has_visual_root())
	assert_eq(animator.get_host(), entity)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE)
	assert_eq(animator.get_mode_name(), &"idle")
	assert_false(animator.is_animating())
	for slot: StringName in [&"arm_l", &"arm_r", &"leg_l", &"leg_r", &"tool", &"head"]:
		assert_true(animator.get_limb_slots().has(slot), "limb slot %s discovered" % slot)
	assert_false(animator.get_limb_slots().has(&"body"), "unrelated meshes are not driven")
	_assert_base_root(entity, animator, "IDLE t=0")
	animator.advance(0.5)
	assert_greater(animator.get_root_position_offset().y, 0.005, "idle breathing bob")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO, "idle leaves limbs at base")
	assert_false(animator.is_animating(), "idle is not counted as animating")

	entity.visual_root.rotation.y = 0.7
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.15)
	assert_greater(absf(animator.get_limb_rotation_offset(&"arm_r").x), 0.1, "move swings arms")
	assert_almost_eq(entity.visual_root.rotation.y, 0.7, 0.0001, "VisualRoot yaw preserved")

	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	assert_false(animator.is_animating())
	_assert_base_root(entity, animator, "IDLE after MOVE")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)
	var arm_r: MeshInstance3D = _limb(entity, "ArmR")
	var base_arm: Vector3 = Vector3(0.1 + 0.05 * 1, 0.0, -0.05 * 1)
	assert_almost_eq(arm_r.rotation.x, base_arm.x, 0.0001, "ArmR base rot restored")
	assert_almost_eq(arm_r.rotation.z, base_arm.z, 0.0001, "ArmR base rot z restored")
	assert_almost_eq(entity.visual_root.rotation.y, 0.7, 0.0001, "yaw still preserved")


func test_move_pose_scales_with_speed_and_stride() -> void:
	var entity: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = _make_animator(entity)
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.12)
	assert_true(animator.is_animating())
	var arm_l: Vector3 = animator.get_limb_rotation_offset(&"arm_l")
	var arm_r: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	var leg_l: Vector3 = animator.get_limb_rotation_offset(&"leg_l")
	var leg_r: Vector3 = animator.get_limb_rotation_offset(&"leg_r")
	assert_greater(absf(arm_r.x), 0.2, "arm swing amplitude")
	assert_almost_eq(arm_l.x, -arm_r.x, 0.0001, "arms counter-swing")
	assert_greater(absf(leg_l.x), 0.15, "leg swing amplitude")
	assert_almost_eq(leg_l.x, -leg_r.x, 0.0001, "legs counter-swing")
	assert_greater(absf(animator.get_limb_rotation_offset(&"tool").x), 0.02, "tool sway")
	assert_greater(animator.get_root_position_offset().y, 0.01, "walk bob")
	assert_greater(animator.get_root_rotation_offset().x, 0.01, "forward lean")
	var arm_r_node: MeshInstance3D = _limb(entity, "ArmR")
	var base_arm_r: Vector3 = Vector3(0.1 + 0.05, 0.0, -0.05)
	assert_almost_eq(arm_r_node.rotation.x, base_arm_r.x + arm_r.x, 0.0001, "limb transform = base + offset")
	assert_almost_eq(arm_r_node.position.y, 1.1, 0.0001, "limb base position kept")
	var full_lean: float = animator.get_root_rotation_offset().x

	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	animator.set_speed_scale(0.5)
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.12)
	assert_almost_eq(animator.get_root_rotation_offset().x, full_lean * 0.5, 0.0001, "move lean scales with speed scale")
	var expected_bob: float = 0.05 * absf(sin(0.12 * ProceduralAnimator.MOVE_STRIDE_RATE * 0.5)) * 0.5
	assert_almost_eq(animator.get_root_position_offset().y, expected_bob, 0.0001, "stride phase and bob scale with speed")
	assert_greater(absf(animator.get_limb_rotation_offset(&"arm_r").x), 0.05, "reduced-speed move still swings arms")

	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	_assert_base_root(entity, animator, "IDLE after speed test")
	assert_eq(animator.get_limb_rotation_offset(&"leg_l"), Vector3.ZERO)
	assert_eq(animator.get_limb_rotation_offset(&"tool"), Vector3.ZERO)


func test_gather_and_build_pose_changes() -> void:
	var gather_entity: DummyEntity = _spawn_dummy()
	var gather: ProceduralAnimator = _make_animator(gather_entity)
	gather.set_mode(ProceduralAnimator.Mode.GATHER)
	gather.advance(0.3)
	assert_true(gather.is_animating())
	var gather_arm: float = gather.get_limb_rotation_offset(&"arm_r").x
	var gather_tool: float = gather.get_limb_rotation_offset(&"tool").x
	var gather_root_y: float = gather.get_root_position_offset().y
	assert_true(gather_arm < -0.3, "gather raises the working arm")
	assert_greater(absf(gather_tool), 0.1, "gather moves the tool")
	assert_true(absf(gather_root_y) > 0.005, "gather chops with root bob")

	var build_entity: DummyEntity = _spawn_dummy()
	var build: ProceduralAnimator = _make_animator(build_entity)
	build.set_mode(ProceduralAnimator.Mode.BUILD)
	build.advance(0.3)
	assert_true(build.is_animating())
	var build_arm: float = build.get_limb_rotation_offset(&"arm_r").x
	assert_true(build_arm < -0.3, "build hammers with the working arm")
	assert_greater(absf(build.get_root_position_offset().y), 0.005, "build hammering bob")
	assert_true(absf(gather_arm - build_arm) > 0.01 or absf(gather_root_y - build.get_root_position_offset().y) > 0.002,
		"gather and build produce distinct poses")

	build.set_mode(ProceduralAnimator.Mode.IDLE)
	assert_false(build.is_animating())
	_assert_base_root(build_entity, build, "IDLE after BUILD")
	assert_eq(build.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)
	assert_eq(build.get_limb_rotation_offset(&"tool"), Vector3.ZERO)


func test_attack_mode_windup_lunge_recover() -> void:
	var entity: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = _make_animator(entity)
	animator.set_mode(ProceduralAnimator.Mode.ATTACK)
	assert_true(animator.is_animating())
	animator.advance(0.10)
	assert_true(animator.get_root_position_offset().z < -0.01, "attack windup shifts VisualRoot back")
	assert_true(animator.get_root_rotation_offset().x < -0.02, "attack windup leans back")
	assert_true(animator.get_limb_rotation_offset(&"arm_r").x < -0.2, "attack windup raises weapon arm")
	assert_true(animator.get_root_position_offset().z > -0.07, "windup stays bounded")
	animator.advance(0.28)
	assert_greater(animator.get_root_position_offset().z, 0.08, "attack lunge shifts VisualRoot forward")
	assert_true(animator.get_root_rotation_offset().x > 0.05, "attack lunge leans forward")
	assert_greater(animator.get_limb_rotation_offset(&"arm_r").x, 0.3, "attack lunge swings arm forward")
	animator.advance(0.30)
	assert_true(absf(animator.get_root_position_offset().z) < 0.05, "attack recovers near base")
	var probe: float = animator.get_root_position_offset().z
	animator.advance(ProceduralAnimator.ATTACK_CYCLE)
	assert_almost_eq(animator.get_root_position_offset().z, probe, 0.0001, "attack cycles deterministically")

	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	_assert_base_root(entity, animator, "IDLE after ATTACK")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)


func test_attack_oneshot_decays_to_idle() -> void:
	var entity: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = _make_animator(entity)
	var pulses: Array[int] = [0]
	animator.attack_triggered.connect(func() -> void: pulses[0] += 1)
	animator.trigger_attack()
	assert_eq(pulses[0], 1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "one-shot keeps base mode")
	assert_almost_eq(animator.get_attack_oneshot_remaining(), ProceduralAnimator.ATTACK_ONESHOT_DURATION, 0.0001)
	assert_true(animator.is_animating())
	animator.advance(0.10)
	assert_true(animator.get_root_position_offset().z < -0.005, "one-shot windup pose")
	assert_true(animator.get_limb_rotation_offset(&"arm_r").x < -0.2)
	animator.advance(0.24)
	assert_greater(animator.get_root_position_offset().z, 0.08, "one-shot lunge pose")
	animator.advance(0.10)
	assert_true(animator.get_attack_oneshot_remaining() > 0.0, "still recovering just before end")
	animator.advance(ProceduralAnimator.ATTACK_ONESHOT_DURATION)
	assert_almost_eq(animator.get_attack_oneshot_remaining(), 0.0, 0.0001)
	assert_almost_eq(animator.get_root_position_offset().z, 0.0, 0.0001, "lunge offset removed")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO, "arm returns to base")
	assert_false(animator.is_animating())

	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.trigger_attack()
	animator.advance(0.12)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.MOVE, "one-shot overlays move mode")
	assert_greater(animator.get_attack_oneshot_remaining(), 0.0)
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	assert_almost_eq(animator.get_attack_oneshot_remaining(), 0.0, 0.0001, "IDLE switch clears one-shots")
	_assert_base_root(entity, animator, "IDLE after one-shot clear")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)


func test_hit_recoil_oneshot_decays() -> void:
	var entity: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = _make_animator(entity)
	var pulses: Array[int] = [0]
	animator.hit_triggered.connect(func() -> void: pulses[0] += 1)
	animator.trigger_hit()
	assert_eq(pulses[0], 1)
	assert_almost_eq(animator.get_hit_oneshot_remaining(), ProceduralAnimator.HIT_DURATION, 0.0001)
	assert_true(animator.is_animating())
	animator.advance(ProceduralAnimator.HIT_DURATION * 0.5)
	assert_true(animator.get_root_rotation_offset().x < -0.08, "hit recoil leans back")
	assert_true(animator.get_root_position_offset().z < -0.05, "hit recoil shifts back")
	assert_true(animator.get_limb_rotation_offset(&"head").x < -0.15, "hit recoil snaps head")
	animator.advance(ProceduralAnimator.HIT_DURATION * 0.5)
	assert_almost_eq(animator.get_hit_oneshot_remaining(), 0.0, 0.0001)
	assert_almost_eq(animator.get_root_position_offset().z, 0.0, 0.0001, "recoil offset decays to zero")
	assert_eq(animator.get_limb_rotation_offset(&"head"), Vector3.ZERO)
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), Vector3.ZERO)
	assert_false(animator.is_animating())


func test_death_topples_settles_stays_and_resets() -> void:
	var entity: DummyEntity = _spawn_dummy()
	var animator: ProceduralAnimator = _make_animator(entity)
	var deaths: Array[int] = [0]
	animator.death_triggered.connect(func() -> void: deaths[0] += 1)
	entity.visual_root.rotation.y = -0.4
	animator.trigger_death()
	assert_eq(deaths[0], 1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.DEAD)
	assert_true(animator.is_animating(), "fall in progress counts as animating")
	animator.advance(0.2)
	var mid_fall: float = animator.get_root_rotation_offset().x
	assert_true(mid_fall > 0.05 and mid_fall < ProceduralAnimator.FALL_ANGLE, "topple progresses")
	animator.advance(ProceduralAnimator.DEATH_FALL_DURATION)
	animator.advance(ProceduralAnimator.DEATH_SETTLE_DURATION + 0.2)
	assert_almost_eq(animator.get_root_rotation_offset().x, ProceduralAnimator.FALL_ANGLE, 0.0001, "settled topple angle")
	assert_almost_eq(entity.visual_root.rotation.x, ProceduralAnimator.FALL_ANGLE, 0.0001, "VisualRoot toppled")
	assert_almost_eq(entity.visual_root.rotation.y, -0.4, 0.0001, "yaw preserved while dead")
	assert_greater(animator.get_limb_rotation_offset(&"arm_l").z, 0.3, "arms splay on death")
	assert_false(animator.is_animating(), "settled corpse is idle-animation-free")

	var settled_root: Transform3D = entity.visual_root.transform
	var settled_arm: Transform3D = _limb(entity, "ArmR").transform
	var settled_mode_time: float = animator.get_mode_time()
	animator.trigger_hit()
	animator.trigger_attack()
	animator.trigger_death()
	animator.advance(1.5)
	assert_eq(deaths[0], 1, "repeated death trigger ignored")
	assert_almost_eq(animator.get_mode_time(), settled_mode_time + 1.5, 0.0001, "dead still evolves time")
	assert_eq(animator.get_hit_oneshot_remaining(), 0.0)
	assert_eq(animator.get_attack_oneshot_remaining(), 0.0)
	assert_true(entity.visual_root.transform.is_equal_approx(settled_root), "dead corpse stays toppled, no bob")
	assert_true(_limb(entity, "ArmR").transform.is_equal_approx(settled_arm), "dead limbs stay settled")
	assert_false(animator.is_animating())

	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE)
	_assert_base_root(entity, animator, "IDLE after DEAD")
	assert_eq(animator.get_limb_rotation_offset(&"arm_l"), Vector3.ZERO)
	assert_almost_eq(_limb(entity, "ArmR").rotation.x, 0.15, 0.0001, "limbs reset after death")
	assert_almost_eq(entity.visual_root.rotation.y, -0.4, 0.0001, "yaw preserved across reset")
	animator.advance(0.6)
	assert_greater(animator.get_root_position_offset().y, 0.005, "idle breathing resumes after reset")
	animator.restore_base_pose()
	_assert_base_root(entity, animator, "restore_base_pose")
	assert_almost_eq(entity.visual_root.rotation.y, -0.4, 0.0001, "yaw preserved by restore")
	assert_false(animator.is_animating())


func test_deterministic_advance_and_auto_process_toggle() -> void:
	var entity_a: DummyEntity = _spawn_dummy()
	var entity_b: DummyEntity = _spawn_dummy()
	var a: ProceduralAnimator = _make_animator(entity_a)
	var b: ProceduralAnimator = _make_animator(entity_b)
	for animator: ProceduralAnimator in [a, b]:
		animator.set_mode(ProceduralAnimator.Mode.MOVE)
		animator.advance(0.07)
		animator.trigger_hit()
		animator.advance(0.05)
		animator.advance(0.13)
		animator.trigger_attack()
		animator.advance(0.21)
		animator.set_mode(ProceduralAnimator.Mode.GATHER)
		animator.advance(0.33)
	assert_true(entity_a.visual_root.transform.is_equal_approx(entity_b.visual_root.transform), "root pose deterministic")
	for limb_name: String in ["ArmL", "ArmR", "LegL", "LegR", "Head", "Sword"]:
		assert_true(_limb(entity_a, limb_name).transform.is_equal_approx(_limb(entity_b, limb_name).transform),
			"limb %s pose deterministic" % limb_name)

	assert_false(a.is_processing(), "auto_process off by default")
	a.set_auto_process(true)
	assert_true(a.is_processing())
	var before: float = a.get_mode_time()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(a.get_mode_time() >= before, "auto-driven mode time advances")
	assert_true(a.is_processing())
	a.set_auto_process(false)
	assert_false(a.is_processing())
	var stopped_at: float = a.get_mode_time()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_almost_eq(a.get_mode_time(), stopped_at, 0.0001, "manual mode does not advance on frames")


func test_host_transform_untouched_in_all_modes() -> void:
	var entity: DummyEntity = _spawn_dummy()
	entity.position = Vector3(3.0, 2.0, 5.0)
	entity.rotation = Vector3(0.0, 1.1, 0.0)
	var animator: ProceduralAnimator = _make_animator(entity)
	var host_transform: Transform3D = entity.transform
	for mode: int in [
		ProceduralAnimator.Mode.MOVE, ProceduralAnimator.Mode.GATHER, ProceduralAnimator.Mode.BUILD,
		ProceduralAnimator.Mode.ATTACK, ProceduralAnimator.Mode.IDLE,
	]:
		animator.set_mode(mode)
		animator.trigger_attack()
		animator.trigger_hit()
		animator.advance(0.2)
		assert_true(entity.transform.is_equal_approx(host_transform), "host transform untouched in mode %d" % mode)
	animator.set_scale_factor(0.5)
	animator.trigger_spawn_pop()
	animator.advance(0.1)
	assert_true(entity.transform.is_equal_approx(host_transform), "host transform untouched by scale changes")
	animator.set_scale_factor(1.0)
	animator.trigger_death()
	animator.advance(1.0)
	assert_true(entity.transform.is_equal_approx(host_transform), "host transform untouched by death")
	assert_eq(animator.get_parent(), entity, "animator stays a passive child of host")
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	_assert_base_root(entity, animator, "host VisualRoot restored after reset idle")


func test_missing_visual_root_limbs_and_freed_root_safety() -> void:
	var bare_host: Node3D = Node3D.new()
	add_root_node(bare_host)
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	bare_host.add_child(animator)
	animator.configure(null)
	assert_null(animator.get_host())
	animator.configure(bare_host)
	assert_false(animator.has_visual_root())
	assert_eq(animator.get_limb_slots().size(), 0)
	for mode: int in [ProceduralAnimator.Mode.MOVE, ProceduralAnimator.Mode.GATHER,
			ProceduralAnimator.Mode.BUILD, ProceduralAnimator.Mode.ATTACK]:
		animator.set_mode(mode)
		animator.advance(0.25)
		assert_true(animator.is_animating())
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	animator.trigger_attack()
	animator.trigger_hit()
	animator.advance(0.1)
	animator.trigger_spawn_pop()
	animator.trigger_death()
	animator.advance(2.0)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.DEAD)
	assert_false(animator.is_animating(), "death settles even without a VisualRoot")
	animator.reset()
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE)
	animator.restore_base_pose()
	assert_true(is_instance_valid(bare_host))

	var root_only_host: Node3D = Node3D.new()
	add_root_node(root_only_host)
	var root_only: Node3D = Node3D.new()
	root_only.name = "VisualRoot"
	root_only_host.add_child(root_only)
	animator.configure(root_only_host)
	assert_true(animator.has_visual_root())
	assert_eq(animator.get_limb_slots().size(), 0)
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.12)
	assert_greater(absf(animator.get_root_position_offset().y), 0.005, "root-only host still animates VisualRoot")
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	assert_almost_eq(root_only.position.y, 0.0, 0.0001, "root-only host resets")
	root_only.free()
	assert_false(animator.has_visual_root())
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.2)
	animator.trigger_death()
	animator.advance(1.2)
	animator.restore_base_pose()
	animator.reset()
	assert_true(is_instance_valid(root_only_host), "freed VisualRoot is handled safely")


func test_free_and_reuse_cleanly() -> void:
	var entity: DummyEntity = _spawn_dummy()
	var first: ProceduralAnimator = ProceduralAnimator.new()
	first.configure(entity)
	entity.add_child(first)
	first.set_auto_process(true)
	first.set_mode(ProceduralAnimator.Mode.MOVE)
	await get_scene_tree().process_frame
	first.restore_base_pose()
	entity.remove_child(first)
	first.queue_free()
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(first), "animator freed cleanly")
	assert_almost_eq(entity.visual_root.position.y, 0.1, 0.0001, "VisualRoot position restored before free")
	assert_almost_eq(entity.visual_root.rotation.x, 0.0, 0.0001, "VisualRoot rotation restored before free")
	assert_almost_eq((_limb(entity, "ArmR") as MeshInstance3D).rotation.x, 0.15, 0.0001, "limbs restored before free")

	var second: ProceduralAnimator = ProceduralAnimator.new()
	second.configure(entity)
	entity.add_child(second)
	second.set_auto_process(false)
	assert_true(second.has_visual_root())
	second.set_mode(ProceduralAnimator.Mode.ATTACK)
	second.advance(0.1)
	assert_true(second.is_animating())
	var other_entity: DummyEntity = _spawn_dummy()
	second.configure(other_entity)
	assert_eq(second.get_host(), other_entity)
	assert_false(second.is_animating())
	_assert_base_root(entity, second, "old VisualRoot restored on reconfigure")
	entity.remove_child(second)
	add_root_node(second)
	entity.queue_free()
	second.queue_free()
	other_entity.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(true, "freed host/animator nodes do not error")


func test_discovers_placeholder_factory_limb_names() -> void:
	var host: Node3D = Node3D.new()
	add_root_node(host)
	var root: Node3D = Node3D.new()
	root.name = "VisualRoot"
	host.add_child(root)
	var model: Node3D = PlaceholderModelFactory.build_character_model(&"hero.knight")
	assert_not_null(model)
	if model == null:
		return
	root.add_child(model)
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	host.add_child(animator)
	animator.configure(host)
	assert_true(animator.get_limb_slots().has(&"arm_l"), "ArmLeft pivot discovered as arm_l")
	assert_true(animator.get_limb_slots().has(&"arm_r"), "ArmRight pivot discovered as arm_r")
	var arm_left: Node3D = model.find_child("ArmLeft", true, false) as Node3D
	assert_not_null(arm_left)
	var base_rot: Vector3 = arm_left.rotation
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	animator.advance(0.12)
	var offset: Vector3 = animator.get_limb_rotation_offset(&"arm_l")
	assert_true(absf(offset.x) > 0.2, "real model arm swings")
	assert_almost_eq(arm_left.rotation.x, base_rot.x + offset.x, 0.0001, "real model limb = base + offset")
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	assert_almost_eq(arm_left.rotation.x, base_rot.x, 0.0001, "real model limb resets to base")
	animator.trigger_death()
	animator.advance(1.2)
	assert_almost_eq(root.rotation.x, ProceduralAnimator.FALL_ANGLE, 0.0001, "real model topples")
	animator.set_mode(ProceduralAnimator.Mode.IDLE)
	assert_almost_eq(root.rotation.x, 0.0, 0.0001, "real model resets after death")


