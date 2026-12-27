extends "res://tests/framework/test_case.gd"
## Unit tests for displacement-driven walk animations:
## [UnitGaitRules] tracker + pose math and [ProceduralAnimator] integration
## (speed-proportional stride, zero stride at idle/blocked, quadruped diagonal
## pairs, rider leg grip, legless exclusion and legacy gait default).


class GaitStubHost:
	extends Node3D
	var visual_root: Node3D = null
	var move_speed: float = 4.6

	func _init(limb_names: Array[String]) -> void:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
		for limb_name: String in limb_names:
			var limb: Node3D = Node3D.new()
			limb.name = limb_name
			visual_root.add_child(limb)

	func get_visual_root() -> Node3D:
		return visual_root

	func get_move_speed() -> float:
		return move_speed


func _make_animator(limb_names: Array[String], enable_gait: bool = true) -> Dictionary:
	var host: GaitStubHost = GaitStubHost.new(limb_names)
	add_root_node(host)
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	animator.name = "ProceduralAnimator"
	host.add_child(animator)
	animator.configure(host)
	animator.set_auto_process(false)
	if enable_gait:
		animator.set_displacement_gait_enabled(true)
	return {"host": host, "animator": animator}


func _humanoid_limbs() -> Array[String]:
	return ["ArmLeft", "ArmRight", "LegLeft", "LegRight", "Head", "ToolProp"]


func _quad_limbs() -> Array[String]:
	return [
		"QuadLegFL", "QuadLegFR", "QuadLegRL", "QuadLegRR",
		"RiderLegLeft", "RiderLegRight", "ArmLeft", "ArmRight", "Head", "ToolProp",
	]


func test_displacement_tracker_phase_teleport_and_stop() -> void:
	var tracker: UnitGaitRules.Tracker = UnitGaitRules.Tracker.new()
	tracker.tick(Vector3.ZERO, 0.1, 4.6, UnitGaitRules.QUAD_STRIDE_CYCLE_METERS, true)
	assert_almost_eq(tracker.phase_delta, 0.0, 0.0001, "first sample only seeds position")
	tracker.tick(Vector3(0.46, 0.0, 0.0), 0.1, 4.6, UnitGaitRules.QUAD_STRIDE_CYCLE_METERS, true)
	assert_almost_eq(tracker.phase_delta, 0.46 * TAU / 4.6, 0.0001, "phase advances per metre travelled")
	assert_greater(tracker.speed_ratio, 0.5, "sustained movement builds speed ratio")
	# Teleport / respawn spikes are discarded instead of kicking the stride.
	tracker.tick(Vector3(40.0, 0.0, 0.0), 0.1, 4.6, UnitGaitRules.QUAD_STRIDE_CYCLE_METERS, true)
	assert_almost_eq(tracker.phase_delta, 0.0, 0.0001, "teleport spike adds no phase")
	# Movement while motion is disallowed (idle/blocked/attack) adds no phase.
	tracker.tick(Vector3(40.46, 0.0, 0.0), 0.1, 4.6, UnitGaitRules.QUAD_STRIDE_CYCLE_METERS, false)
	assert_almost_eq(tracker.phase_delta, 0.0, 0.0001, "disallowed motion adds no phase")
	tracker.tick(Vector3(40.46, 0.0, 0.0), 0.6, 4.6, UnitGaitRules.QUAD_STRIDE_CYCLE_METERS, false)
	assert_almost_eq(tracker.speed_ratio, 0.0, 0.0001, "stopping decays speed ratio to zero")


func test_humanoid_walk_pose_speed_proportional_and_stops_at_idle() -> void:
	var slow: Dictionary = _make_animator(_humanoid_limbs())
	var fast: Dictionary = _make_animator(_humanoid_limbs())
	for entry: Dictionary in [slow, fast]:
		(entry["animator"] as ProceduralAnimator).set_mode(ProceduralAnimator.Mode.MOVE)
	var slow_anim: ProceduralAnimator = slow["animator"] as ProceduralAnimator
	var fast_anim: ProceduralAnimator = fast["animator"] as ProceduralAnimator
	var slow_host: GaitStubHost = slow["host"] as GaitStubHost
	var fast_host: GaitStubHost = fast["host"] as GaitStubHost
	for _step: int in range(6):
		slow_host.position.z += 0.20
		fast_host.position.z += 0.42
		slow_anim.advance(0.1)
		fast_anim.advance(0.1)
	assert_true(slow_anim.is_displacement_gait_enabled(), "gait enabled on animator")
	assert_greater(fast_anim.get_gait_speed_ratio(), slow_anim.get_gait_speed_ratio() * 1.4, "faster travel gives higher walk speed ratio")
	assert_greater(absf(fast_anim.get_limb_rotation_offset(&"leg_l").x), absf(slow_anim.get_limb_rotation_offset(&"leg_l").x), "faster walk swings legs further")
	for animator: ProceduralAnimator in [slow_anim, fast_anim]:
		var leg_l: Vector3 = animator.get_limb_rotation_offset(&"leg_l")
		var leg_r: Vector3 = animator.get_limb_rotation_offset(&"leg_r")
		var arm_l: Vector3 = animator.get_limb_rotation_offset(&"arm_l")
		var arm_r: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
		assert_greater(absf(leg_l.x), 0.05, "legs visibly stride")
		assert_almost_eq(leg_l.x, -leg_r.x, 0.0001, "legs alternate in opposite phase")
		assert_true(signf(arm_l.x) == -signf(leg_l.x), "left arm counter-swings the left leg")
		assert_true(signf(arm_r.x) == -signf(arm_l.x), "arms alternate")
		assert_true(animator.get_root_position_offset().y >= 0.0, "step bob lifts, never sinks")
		assert_greater(animator.get_root_rotation_offset().x, 0.0, "walking leans slightly forward")
	# Blocked MOVE (no displacement) freezes stride phase and fades the pose out.
	var frozen_phase: float = fast_anim.get_stride_phase()
	fast_anim.advance(0.6)
	assert_almost_eq(fast_anim.get_stride_phase(), frozen_phase, 0.0001, "blocked MOVE adds no stride phase")
	assert_almost_eq(fast_anim.get_gait_speed_ratio(), 0.0, 0.0001, "blocked MOVE has zero speed ratio")
	assert_true(absf(fast_anim.get_limb_rotation_offset(&"leg_l").x) < 0.0001, "blocked MOVE stops leg stride")
	assert_true(absf(fast_anim.get_limb_rotation_offset(&"arm_r").x) < 0.0001, "blocked MOVE does not swing limbs")
	# Entering IDLE clears the stride phase and payload for the idle pose.
	fast_anim.set_mode(ProceduralAnimator.Mode.IDLE)
	fast_anim.advance(0.6)
	assert_almost_eq(fast_anim.get_stride_phase(), 0.0, 0.0001, "idle holds stride phase at zero")
	assert_almost_eq(fast_anim.get_gait_speed_ratio(), 0.0, 0.0001, "idle gait speed ratio settles to zero")
	assert_eq(fast_anim.get_limb_rotation_offset(&"leg_l"), Vector3.ZERO, "idle clears leg stride")
	# Re-enter MOVE while still physically blocked: never walks in place.
	fast_anim.set_mode(ProceduralAnimator.Mode.MOVE)
	fast_anim.advance(0.6)
	assert_almost_eq(fast_anim.get_stride_phase(), 0.0, 0.0001, "blocked MOVE after re-entry adds no stride phase")
	assert_almost_eq(fast_anim.get_gait_speed_ratio(), 0.0, 0.0001, "blocked MOVE after re-entry has zero ratio")


func test_quad_diagonal_pairs_rider_grip_and_tool_sway() -> void:
	var rig: Dictionary = _make_animator(_quad_limbs())
	var host: GaitStubHost = rig["host"] as GaitStubHost
	var animator: ProceduralAnimator = rig["animator"] as ProceduralAnimator
	animator.set_mode(ProceduralAnimator.Mode.MOVE)
	for _step: int in range(5):
		host.position.z += 0.15
		animator.advance(0.1)
	var fl: Vector3 = animator.get_limb_rotation_offset(&"quad_fl")
	var fr: Vector3 = animator.get_limb_rotation_offset(&"quad_fr")
	var rl: Vector3 = animator.get_limb_rotation_offset(&"quad_rl")
	var rr: Vector3 = animator.get_limb_rotation_offset(&"quad_rr")
	assert_greater(absf(fl.x), 0.05, "quad legs visibly swing")
	assert_almost_eq(fl.x, rr.x, 0.0001, "front-left pairs with rear-right (diagonal trot)")
	assert_almost_eq(fr.x, rl.x, 0.0001, "front-right pairs with rear-left (diagonal trot)")
	assert_almost_eq(fl.x, -fr.x, 0.0001, "diagonal pairs alternate in opposite phase")
	var rider_l: Vector3 = animator.get_limb_rotation_offset(&"rider_l")
	var rider_r: Vector3 = animator.get_limb_rotation_offset(&"rider_r")
	assert_true(absf(rider_l.x) > 0.001 and absf(rider_l.x) < 0.12, "rider leg keeps a subtle saddle grip swing")
	assert_almost_eq(rider_l.x, -rider_r.x, 0.0001, "rider legs counter-swing")
	assert_greater(rider_l.z, 0.0, "left rider leg grips inward")
	assert_true(rider_r.z < 0.0, "right rider leg grips inward")
	assert_true(animator.get_root_position_offset().y >= 0.0, "quad bob lifts, never sinks")
	assert_greater(animator.get_root_rotation_offset().x, 0.0, "quad keeps a forward pitch")
	var arm_r: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	assert_true(absf(arm_r.x) < absf(fl.x), "mounted rider arms stay calmer than the horse stride")


func test_legless_models_never_walk_bob_and_legacy_gait_stays_opt_in() -> void:
	var ship: Dictionary = _make_animator(["ArmLeft", "ArmRight", "ToolProp"])
	var ship_host: GaitStubHost = ship["host"] as GaitStubHost
	var ship_anim: ProceduralAnimator = ship["animator"] as ProceduralAnimator
	ship_anim.set_mode(ProceduralAnimator.Mode.MOVE)
	for _step: int in range(5):
		ship_host.position.x += 0.2
		ship_anim.advance(0.1)
	assert_greater(ship_anim.get_gait_speed_ratio(), 0.1, "ship still tracks travel speed")
	assert_eq(ship_anim.get_root_position_offset(), Vector3.ZERO, "legless model never bobs while moving")
	assert_eq(ship_anim.get_root_rotation_offset(), Vector3.ZERO, "legless model never pitches or rolls")
	assert_eq(ship_anim.get_limb_rotation_offset(&"arm_l"), Vector3.ZERO, "legless model never gets a walk swing")
	# Default (no displacement gait): legacy constant-speed stride still works.
	var legacy: Dictionary = _make_animator(_humanoid_limbs(), false)
	var legacy_host: GaitStubHost = legacy["host"] as GaitStubHost
	var legacy_anim: ProceduralAnimator = legacy["animator"] as ProceduralAnimator
	assert_false(legacy_anim.is_displacement_gait_enabled(), "gait is opt-in for raw animators")
	legacy_anim.set_mode(ProceduralAnimator.Mode.MOVE)
	legacy_anim.advance(0.12)
	assert_true(absf(legacy_anim.get_limb_rotation_offset(&"leg_l").x) > 0.1, "legacy stride survives when gait disabled")
	legacy_host.position.z += 2.0
	legacy_anim.advance(0.12)
	assert_almost_eq(legacy_anim.get_gait_speed_ratio(), 0.0, 0.0001, "legacy animator reports zero tracked ratio")
