extends "res://tests/framework/test_case.gd"
## Headless unit tests for HeroMountAnimator: idle breathing/nod/tail/ear
## motion, displacement-driven stride + diagonal leg pairs, gait tiers and
## amplitude scaling, turn lean, mount/dismount transitions, stop decay,
## determinism and missing-pivot/NaN safety.

const REF: float = 8.0
const STEP: float = 1.0 / 60.0


func _make_animator(ref_speed: float = REF) -> HeroMountAnimator:
	var horse: Node3D = HeroMountPresenter.build_horse_model()
	add_root_node(horse)
	var animator := HeroMountAnimator.new()
	assert_true(animator.bind(horse, ref_speed), "animator binds the built warhorse rig")
	return animator


func _assert_finite(animator: HeroMountAnimator, context: String) -> void:
	for key: StringName in HeroMountAnimator.PIVOT_NAMES.keys():
		var node: Node3D = animator.get_pivot(key)
		if node == null:
			continue
		assert_true(node.position.is_finite(), "%s: %s position finite" % [context, String(key)])
		assert_true(node.rotation.is_finite(), "%s: %s rotation finite" % [context, String(key)])
		assert_true(node.scale.is_finite(), "%s: %s scale finite" % [context, String(key)])
		assert_true(node.scale.x > 0.0, "%s: %s scale not collapsed" % [context, String(key)])


## Moves the host in a circle/line for [param seconds] and returns sampled stats.
func _run_motion(animator: HeroMountAnimator, seconds: float, speed: float, yaw_rate: float = 0.0, start_yaw: float = 0.0, allow_motion: bool = true, step: float = STEP) -> Dictionary:
	var pos := Vector3.ZERO
	var yaw: float = start_yaw
	var elapsed: float = 0.0
	var phase_sum: float = 0.0
	var max_leg: float = 0.0
	var max_bob: float = 0.0
	var max_pitch: float = 0.0
	var sample_fl: float = 0.0
	var sample_fr: float = 0.0
	var sample_rl: float = 0.0
	var sample_rr: float = 0.0
	var body: Node3D = animator.get_pivot(&"body")
	var legs: Array[Node3D] = [animator.get_pivot(&"leg_fl"), animator.get_pivot(&"leg_fr"), animator.get_pivot(&"leg_rl"), animator.get_pivot(&"leg_rr")]
	while elapsed < seconds - 0.00001:
		var dt: float = minf(step, seconds - elapsed)
		elapsed += dt
		yaw += yaw_rate * dt
		pos += Vector3(sin(yaw), 0.0, cos(yaw)) * speed * dt
		animator.advance(dt, pos, yaw, allow_motion, REF)
		phase_sum += animator.get_stride_phase_delta()
		var fl: float = legs[0].rotation.x
		max_leg = maxf(max_leg, maxf(absf(fl), maxf(absf(legs[1].rotation.x), maxf(absf(legs[2].rotation.x), absf(legs[3].rotation.x)))))
		if absf(fl) > absf(sample_fl):
			sample_fl = legs[0].rotation.x
			sample_fr = legs[1].rotation.x
			sample_rl = legs[2].rotation.x
			sample_rr = legs[3].rotation.x
		max_bob = maxf(max_bob, body.position.y)
		max_pitch = maxf(max_pitch, absf(body.rotation.x))
	return {
		"pos": pos, "yaw": yaw, "phase_sum": phase_sum, "max_leg": max_leg,
		"max_bob": max_bob, "max_pitch": max_pitch,
		"fl": sample_fl, "fr": sample_fr, "rl": sample_rl, "rr": sample_rr,
	}


func test_idle_animates_tail_head_breath_and_ears_deterministically() -> void:
	var a: HeroMountAnimator = _make_animator()
	var tail: Node3D = a.get_pivot(&"tail")
	var neck: Node3D = a.get_pivot(&"neck")
	var body: Node3D = a.get_pivot(&"body")
	var ear_l: Node3D = a.get_pivot(&"ear_l")
	var ear_r: Node3D = a.get_pivot(&"ear_r")
	var leg: Node3D = a.get_pivot(&"leg_fl")
	assert_not_null(tail)
	assert_not_null(neck)
	assert_not_null(body)
	assert_not_null(ear_l)
	assert_not_null(ear_r)
	assert_not_null(leg)
	assert_eq(a.get_gait_name(), &"idle")
	assert_eq(leg.rotation.x, 0.0, "legs rest at spawn")
	var tail_min: float = 0.0
	var tail_max: float = 0.0
	var neck_min: float = 0.0
	var neck_max: float = 0.0
	var breath_min: float = 1.0
	var breath_max: float = 1.0
	var bob_min: float = 0.0
	var bob_max: float = 0.0
	var ear_twitch: float = 0.0
	var leg_max: float = 0.0
	for _i: int in range(210):
		a.advance(1.0 / 30.0, Vector3.ZERO, 0.0, true, REF)
		tail_min = minf(tail_min, tail.rotation.z)
		tail_max = maxf(tail_max, tail.rotation.z)
		neck_min = minf(neck_min, neck.rotation.x)
		neck_max = maxf(neck_max, neck.rotation.x)
		breath_min = minf(breath_min, body.scale.x)
		breath_max = maxf(breath_max, body.scale.x)
		bob_min = minf(bob_min, body.position.y)
		bob_max = maxf(bob_max, body.position.y)
		ear_twitch = maxf(ear_twitch, maxf(absf(ear_l.rotation.z), absf(ear_r.rotation.z)))
		leg_max = maxf(leg_max, absf(leg.rotation.x))
	assert_greater(tail_max - tail_min, 0.15, "idle tail sways side to side")
	assert_greater(neck_max - neck_min, 0.04, "idle head does a graze-like nod")
	assert_greater(breath_max - breath_min, 0.012, "idle chest breathes via body width scale")
	assert_greater(bob_max - bob_min, 0.006, "idle body has a subtle breathing bob")
	assert_greater(ear_twitch, 0.05, "an ear twitches during the idle window")
	assert_almost_eq(leg_max, 0.0, 0.00001, "no leg stride while standing still")
	assert_eq(a.get_gait_name(), &"idle")
	_assert_finite(a, "idle")
	# Determinism: a second rig fed the same deltas ends on identical transforms.
	var b: HeroMountAnimator = _make_animator()
	for _i: int in range(210):
		b.advance(1.0 / 30.0, Vector3.ZERO, 0.0, true, REF)
	assert_almost_eq(b.get_pivot(&"tail").rotation.z, tail.rotation.z, 0.000001, "tail pose deterministic")
	assert_almost_eq(b.get_pivot(&"neck").rotation.x, neck.rotation.x, 0.000001, "neck pose deterministic")
	assert_almost_eq(b.get_pivot(&"body").scale.x, body.scale.x, 0.000001, "breath deterministic")
	assert_almost_eq(b.get_pivot(&"ear_l").rotation.z, ear_l.rotation.z, 0.000001, "ear twitch deterministic")
	assert_almost_eq(b.get_pivot(&"ear_r").rotation.z, ear_r.rotation.z, 0.000001, "ear twitch deterministic (right)")


func test_stride_follows_displacement_and_diagonal_leg_pairs_oppose() -> void:
	var a: HeroMountAnimator = _make_animator()
	# Standing still: zero displacement -> zero stride advance, legs at rest.
	for _i: int in range(20):
		a.advance(STEP, Vector3.ZERO, 0.0, true, REF)
		assert_almost_eq(a.get_stride_phase_delta(), 0.0, 0.000001, "no stride delta without displacement")
	assert_almost_eq(a.get_phase(), 0.0, 0.000001)
	assert_almost_eq(a.get_pivot(&"leg_fl").rotation.x, 0.0, 0.000001)
	# Teleport snap (huge single-tick jump) is discarded rather than kicking the gait.
	a.advance(STEP, Vector3(120.0, 0.0, 0.0), 0.0, true, REF)
	assert_almost_eq(a.get_stride_phase_delta(), 0.0, 0.000001, "teleport does not advance stride")
	a.reset_to_rest()
	# Walk 2.4 m/s for 2.0 s = 4.8 m -> phase = distance * TAU / QUAD_STRIDE_CYCLE_METERS.
	var walk: Dictionary = _run_motion(a, 2.0, 0.30 * REF)
	# First tick only seeds the tracker position, so phase uses (steps - 1) moves.
	var expected_phase: float = (0.30 * REF * (2.0 - STEP)) * TAU / UnitGaitRules.QUAD_STRIDE_CYCLE_METERS
	assert_almost_eq(float(walk["phase_sum"]), expected_phase, 0.02, "stride phase advances per metre travelled")
	assert_almost_eq(a.get_phase(), fposmod(float(walk["phase_sum"]), TAU), 0.01, "accumulated phase matches path length")
	assert_eq(a.get_gait_name(), &"walk")
	var fl: float = float(walk["fl"])
	var fr: float = float(walk["fr"])
	var rl: float = float(walk["rl"])
	var rr: float = float(walk["rr"])
	assert_greater(absf(fl), 0.08, "walking reaches visible leg swing")
	assert_almost_eq(fl, rr, 0.0001, "diagonal pair FL + RR share the same phase")
	assert_almost_eq(fr, -fl, 0.0001, "FR opposes FL")
	assert_almost_eq(rl, -fl, 0.0001, "diagonal pair FR + RL oppose FL + RR")
	# Halving the distance halves the stride advance.
	var b: HeroMountAnimator = _make_animator()
	b.reset_to_rest()
	var half: Dictionary = _run_motion(b, 1.0, 0.30 * REF)
	var half_expected: float = (0.30 * REF * (1.0 - STEP)) * TAU / UnitGaitRules.QUAD_STRIDE_CYCLE_METERS
	assert_almost_eq(float(half["phase_sum"]), half_expected, 0.02, "phase proportional to displacement")
	assert_almost_eq(float(half["phase_sum"]), expected_phase * 0.5, 0.03, "half the time covers half the stride")
	_assert_finite(a, "walk")
	# Stopping: host stops moving -> energy decays to idle, legs settle near rest.
	var stopped_pos: Vector3 = walk["pos"] as Vector3
	var tail_leg: float = 0.0
	for _i: int in range(60):
		a.advance(STEP, stopped_pos, 0.0, true, REF)
		tail_leg = maxf(tail_leg, absf(a.get_pivot(&"leg_fl").rotation.x))
	assert_eq(a.get_gait_name(), &"idle", "stopped horse returns to idle")
	assert_true(tail_leg < 0.20, "legs stop swinging quickly after the stop (max %.3f)" % tail_leg)
	assert_almost_eq(a.get_pivot(&"leg_fl").rotation.x, 0.0, 0.02, "legs settle back to rest when stopped")


func test_gait_tiers_scale_amplitude_and_gallop_exceeds_walk() -> void:
	var ratios: Array[float] = [0.30, 0.65, 1.0, 1.35]
	var names: Array[StringName] = [&"walk", &"trot", &"canter", &"gallop"]
	var stats: Array[Dictionary] = []
	for index: int in range(ratios.size()):
		var a: HeroMountAnimator = _make_animator()
		var s: Dictionary = _run_motion(a, 1.2, ratios[index] * REF)
		assert_eq(a.get_gait_name(), names[index], "ratio %.2f maps to %s" % [ratios[index], String(names[index])])
		stats.append(s)
		_assert_finite(a, String(names[index]))
	var walk: Dictionary = stats[0]
	var trot: Dictionary = stats[1]
	var canter: Dictionary = stats[2]
	var gallop: Dictionary = stats[3]
	assert_greater(float(gallop["max_leg"]), float(walk["max_leg"]) * 1.8, "gallop leg swing far exceeds walk")
	assert_greater(float(canter["max_leg"]), float(walk["max_leg"]) * 1.4, "canter leg swing exceeds walk")
	assert_greater(float(trot["max_leg"]), float(walk["max_leg"]) * 1.2, "trot leg swing exceeds walk")
	assert_greater(float(gallop["max_bob"]), float(walk["max_bob"]) * 1.8, "gallop body bob exceeds walk")
	assert_greater(float(gallop["max_pitch"]), float(walk["max_pitch"]) * 1.8, "gallop body pitch exceeds walk")
	assert_greater(float(gallop["max_leg"]), 0.70, "gallop swings legs to ~0.84 rad")
	assert_true(float(walk["max_pitch"]) > 0.0, "walking pitches the body")
	# Trot keeps exact diagonal pairs; gallop lets rear legs trail slightly (4-beat).
	assert_almost_eq(float(trot["fl"]), float(trot["rr"]), 0.0001, "trot diagonal FL/RR remain in phase")
	assert_almost_eq(float(trot["fr"]), -float(trot["fl"]), 0.0001, "trot FR opposes FL")
	assert_greater(absf(float(gallop["fl"]) - float(gallop["rr"])), 0.04, "gallop rear pair drifts behind front pair")
	assert_almost_eq(float(gallop["fr"]), -float(gallop["fl"]), 0.0001, "gallop front pair stays opposed")
	# Anchor curve sanity.
	assert_almost_eq(HeroMountAnimator.sample_anchors(0.0, HeroMountAnimator.LEG_SWING_ANCHORS), 0.0, 0.0001)
	assert_almost_eq(HeroMountAnimator.sample_anchors(1.35, HeroMountAnimator.LEG_SWING_ANCHORS), 0.84, 0.0001)
	assert_greater(HeroMountAnimator.sample_anchors(0.65, HeroMountAnimator.LEG_SWING_ANCHORS), HeroMountAnimator.sample_anchors(0.28, HeroMountAnimator.LEG_SWING_ANCHORS))


func test_turn_lean_banks_into_yaw_changes_only_while_moving() -> void:
	var left: HeroMountAnimator = _make_animator()
	_run_motion(left, 0.6, REF, 2.0, 0.0)
	assert_greater(left.get_turn_lean(), 0.03, "positive yaw rate banks the body while cantering")
	var body_l: Node3D = left.get_pivot(&"body")
	assert_true(body_l.rotation.z > 0.0 or left.get_turn_lean() > 0.03)
	var right: HeroMountAnimator = _make_animator()
	var right_run: Dictionary = _run_motion(right, 0.6, REF, -2.0, 0.0)
	assert_true(right.get_turn_lean() < -0.03, "negative yaw rate banks the other way")
	assert_greater(absf(left.get_turn_lean()), 0.03, "lean signs differ by turn direction")
	# Stationary yaw change (looking around) must not lean the horse.
	var still: HeroMountAnimator = _make_animator()
	var pos: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	for _i: int in range(45):
		yaw += 3.0 * STEP
		still.advance(STEP, pos, yaw, true, REF)
	assert_almost_eq(still.get_turn_lean(), 0.0, 0.001, "no lean when turning on the spot")
	assert_eq(still.get_gait_name(), &"idle")
	# After stopping, lean relaxes back to zero.
	var end_pos: Vector3 = right_run["pos"] as Vector3
	var end_yaw: float = float(right_run["yaw"])
	for _i: int in range(30):
		right.advance(STEP, end_pos, end_yaw, true, REF)
	assert_almost_eq(right.get_turn_lean(), 0.0, 0.01, "lean decays once the horse stops")
	_assert_finite(left, "turn lean")
	_assert_finite(right, "turn lean right")


func test_mount_and_dismount_transitions_complete_and_restore_rest() -> void:
	var a: HeroMountAnimator = _make_animator()
	var rests: Dictionary = {}
	for key: StringName in HeroMountAnimator.PIVOT_NAMES.keys():
		var rest_node: Node3D = a.get_pivot(key)
		if rest_node != null:
			rests[key] = {"pos": rest_node.position, "rot": rest_node.rotation, "scale": rest_node.scale}
	var body: Node3D = a.get_pivot(&"body")
	var fl: Node3D = a.get_pivot(&"leg_fl")
	var fr: Node3D = a.get_pivot(&"leg_fr")
	var rl: Node3D = a.get_pivot(&"leg_rl")
	var neck: Node3D = a.get_pivot(&"neck")
	assert_eq(a.get_transition_kind(), &"")
	assert_false(a.is_transition_active())
	a.play_mount_transition()
	assert_true(a.is_transition_active())
	assert_eq(a.get_transition_kind(), &"mount")
	# Mid-hop (~0.10 s): body lifts, rears up (negative pitch), front legs tuck.
	for _i: int in range(6):
		a.advance(STEP, Vector3.ZERO, 0.0, true, REF)
	assert_greater(a.get_transition_progress(), 0.25)
	assert_true(a.get_transition_progress() < 0.75)
	assert_greater(body.position.y, 0.05, "mount hop lifts the body off rest")
	assert_true(body.rotation.x < -0.10, "mount rears the front up (pitch %.3f)" % body.rotation.x)
	assert_true(fl.rotation.x < -0.20, "front legs tuck during the rear")
	assert_greater(rl.rotation.x, 0.04, "rear legs gather under the body")
	assert_true(neck.rotation.x > -0.05, "neck counter-rotates to keep the head level")
	# Landing settle finishes within ~0.25 s and returns the legs to rest.
	for _i: int in range(12):
		a.advance(STEP, Vector3.ZERO, 0.0, true, REF)
	assert_false(a.is_transition_active(), "mount transition completes within 0.25 s")
	assert_eq(a.get_transition_kind(), &"")
	assert_almost_eq(fl.rotation.x, 0.0, 0.000001, "front leg back at rest after landing")
	assert_almost_eq(fr.rotation.x, 0.0, 0.000001, "second front leg at rest")
	assert_almost_eq(rl.rotation.x, 0.0, 0.000001, "rear leg at rest")
	assert_almost_eq(body.rotation.x, 0.0, 0.000001, "body pitch back to rest")
	assert_true(absf(body.position.y) <= HeroMountAnimator.BREATH_BOB + 0.0005, "body settles onto idle breathing")
	assert_eq(a.get_gait_name(), &"idle", "immediate idle after the settle")
	# Dismount gather/dip then exact rest restore.
	a.play_dismount_transition()
	for _i: int in range(6):
		a.advance(STEP, Vector3.ZERO, 0.0, true, REF)
	assert_eq(a.get_transition_kind(), &"dismount")
	assert_true(body.position.y < -0.01, "dismount dips the body")
	assert_greater(fl.rotation.x, 0.04, "legs gather on dismount")
	for _i: int in range(10):
		a.advance(STEP, Vector3.ZERO, 0.0, true, REF)
	assert_false(a.is_transition_active(), "dismount transition completes within 0.20 s")
	assert_almost_eq(fl.rotation.x, 0.0, 0.000001, "legs planted at rest after dismount")
	a.reset_to_rest()
	for key: StringName in HeroMountAnimator.PIVOT_NAMES.keys():
		var node: Node3D = a.get_pivot(key)
		if node == null:
			continue
		var rest: Dictionary = rests[key] as Dictionary
		assert_true((node.position - (rest["pos"] as Vector3)).length() <= 0.000001, "%s position reset" % String(key))
		assert_true((node.rotation - (rest["rot"] as Vector3)).length() <= 0.000001, "%s rotation reset" % String(key))
		assert_true((node.scale - (rest["scale"] as Vector3)).length() <= 0.000001, "%s scale reset" % String(key))


func test_dead_host_nan_and_missing_pivots_are_safe() -> void:
	# Missing pivots: bare Node3D binds without error and advances harmlessly.
	var bare: Node3D = Node3D.new()
	add_root_node(bare)
	var empty := HeroMountAnimator.new()
	assert_false(empty.bind(null), "null root refuses to bind")
	assert_true(empty.bind(bare), "root without pivots binds safely")
	empty.play_mount_transition()
	for _i: int in range(20):
		empty.advance(STEP, Vector3(1.0, 0.0, 0.0), 0.5, true, REF)
	assert_null(empty.get_pivot(&"body"))
	assert_false(empty.has_pivot(&"leg_fl"))
	assert_false(empty.is_transition_active(), "transition still completes without pivots")
	# Only some pivots present: still no crash, present pivots animate.
	var partial: Node3D = Node3D.new()
	add_root_node(partial)
	var partial_body: Node3D = PlaceholderPalette.group(partial, "Body")
	var partial_anim := HeroMountAnimator.new()
	assert_true(partial_anim.bind(partial))
	partial_anim.advance(0.5, Vector3.ZERO, 0.0, true, REF)
	assert_true(partial_body.scale.x > 0.9 and partial_body.scale.x < 1.1)
	# Dead/paused host: allow_motion false decays an active gait to idle.
	var a: HeroMountAnimator = _make_animator()
	var moving: Dictionary = _run_motion(a, 1.0, 1.35 * REF)
	assert_eq(a.get_gait_name(), &"gallop")
	var dead_pos: Vector3 = moving["pos"] as Vector3
	for _i: int in range(70):
		a.advance(STEP, dead_pos, 0.0, false, REF)
	assert_eq(a.get_gait_name(), &"idle", "dead host stops the gait")
	assert_true(a.get_energy() < 0.02, "gait energy decays to zero")
	assert_almost_eq(a.get_pivot(&"leg_fl").rotation.x, 0.0, 0.01, "legs rest when dead")
	# NaN inputs and invalid deltas are sanitized; no pivot turns non-finite.
	a.advance(STEP, Vector3(NAN, 0.0, 0.0), NAN, true, NAN)
	a.advance(NAN, Vector3.ZERO, 0.0, true, REF)
	a.advance(0.0, Vector3.ZERO, 0.0, true, REF)
	a.advance(-0.5, Vector3.ZERO, 0.0, true, REF)
	_assert_finite(a, "nan safety")
	var idle_before: float = a.get_idle_time()
	a.advance(NAN, Vector3.ZERO, 0.0, true, REF)
	a.advance(-1.0, Vector3.ZERO, 0.0, true, REF)
	assert_almost_eq(a.get_idle_time(), idle_before, 0.000001, "invalid deltas are ignored")
	# Huge single-step delta is capped, never explodes the pose.
	a.advance(10.0, Vector3.ZERO, 0.0, true, REF)
	_assert_finite(a, "large delta")
