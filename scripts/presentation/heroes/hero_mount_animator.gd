class_name HeroMountAnimator
extends RefCounted
## Procedural gait + idle animation for the hero's Warhorse mount (client only).
##
## [HeroMountPresenter] builds the horse with named joint pivots (`Body`,
## `NeckHead`, `TailPivot`, `EarL/R`, `QuadLegFL/FR/RL/RR`, `RiderLegLeft/Right`)
## and binds one animator per mounted hero. [method advance] samples the hero's
## real horizontal displacement and yaw through [UnitGaitRules.Tracker] and
## poses the pivots: idle breathing/nod/tail sway/ear twitches, diagonal-pair
## quadruped gait (FL+RR vs FR+RL) with walk/trot/canter/gallop tiers scaled by
## the hero's mounted speed, turn lean, and a short mount rear/hop/land settle.
## Every pose is a pure function of elapsed time, host position and host yaw, so
## identical delta sequences yield identical transforms. It never reads or
## writes gameplay state and never crashes when pivots are missing.

const MOUNT_TRANSITION_DURATION: float = 0.25
const DISMOUNT_TRANSITION_DURATION: float = 0.20
const STRIDE_CYCLE_METERS: float = UnitGaitRules.QUAD_STRIDE_CYCLE_METERS
## Speed-ratio tier boundaries (ratio = speed / hero.get_move_speed() mounted).
const WALK_RATIO: float = 0.45
const TROT_RATIO: float = 0.85
const CANTER_RATIO: float = 1.18
const GALLOP_ANCHOR_RATIO: float = 1.35
const IDLE_SPEED_EPSILON: float = 0.12
## Rear legs drift slightly behind the front pair only at gallop (4-beat feel).
const REAR_PHASE_GALLOP: float = 0.42
const MAX_DELTA: float = 0.25

## Gait tuning anchors sampled at speed ratio [0, 0.28 walk, 0.65 trot, 1.0 canter, 1.35 gallop].
const RATIO_ANCHORS: Array[float] = [0.0, 0.28, 0.65, 1.0, 1.35]
const LEG_SWING_ANCHORS: Array[float] = [0.0, 0.30, 0.48, 0.64, 0.84]
const BODY_BOB_ANCHORS: Array[float] = [0.0, 0.018, 0.032, 0.048, 0.064]
const BODY_PITCH_ANCHORS: Array[float] = [0.0, 0.010, 0.018, 0.026, 0.038]
const BODY_ROLL_ANCHORS: Array[float] = [0.0, 0.012, 0.020, 0.026, 0.034]
const NECK_BOB_ANCHORS: Array[float] = [0.0, 0.045, 0.075, 0.10, 0.135]
const NECK_STRETCH_ANCHORS: Array[float] = [0.0, 0.02, 0.045, 0.075, 0.12]
const TAIL_STREAM_ANCHORS: Array[float] = [0.0, 0.10, 0.22, 0.34, 0.48]
const RIDER_GRIP_ANCHORS: Array[float] = [0.0, 0.02, 0.04, 0.06, 0.08]
const EAR_PIN_ANCHORS: Array[float] = [0.0, 0.0, 0.04, 0.10, 0.20]

## Idle tuning (breathing, graze-like nod, tail sway, ear twitch, shoulder shift).
const BREATH_PERIOD: float = 3.4
const BREATH_SCALE: float = 0.014
const BREATH_BOB: float = 0.008
const IDLE_NOD_PERIOD: float = 4.4
const IDLE_NOD_AMP: float = 0.075
const IDLE_HEAD_SWAY: float = 0.10
const TAIL_SWAY_AMP: float = 0.30
const TAIL_SWAY_SPEED: float = 2.4
const TAIL_RIDE_SWAY: float = 0.22
const EAR_TWITCH_PERIOD: float = 5.3
const EAR_TWITCH_LENGTH: float = 0.22
const EAR_TWITCH_ANGLE: float = 0.26
const SHOULDER_SHIFT_PERIOD: float = 7.1
const SHOULDER_SHIFT_LENGTH: float = 0.55
const SHOULDER_SHIFT_ANGLE: float = 0.014

## Turn lean: banks into yaw changes while moving.
const TURN_LEAN_PER_RATE: float = 0.035
const TURN_LEAN_MAX: float = 0.16
const TURN_RATE_MAX: float = 8.0
const TURN_SMOOTH_RATE: float = 9.0
const TURN_SNAP_RAD: float = 1.8

## Mount rear/hop/land settle and dismount gather amounts.
const MOUNT_HOP_HEIGHT: float = 0.12
const MOUNT_REAR_PITCH: float = 0.32
const MOUNT_FRONT_TUCK: float = 0.62
const MOUNT_REAR_GATHER: float = 0.26
const MOUNT_LAND_DIP: float = 0.035
const MOUNT_HOP_SPLIT: float = 0.45
const DISMOUNT_DIP: float = 0.045
const DISMOUNT_GATHER: float = 0.14

## Rig keys -> node names created by [HeroMountPresenter.build_horse_model].
const PIVOT_NAMES: Dictionary = {
	&"body": "Body",
	&"neck": "NeckHead",
	&"tail": "TailPivot",
	&"ear_l": "EarL",
	&"ear_r": "EarR",
	&"leg_fl": "QuadLegFL",
	&"leg_fr": "QuadLegFR",
	&"leg_rl": "QuadLegRL",
	&"leg_rr": "QuadLegRR",
	&"rider_leg_l": "RiderLegLeft",
	&"rider_leg_r": "RiderLegRight",
}

var _bound: bool = false
var _nodes: Dictionary = {}
var _rests: Dictionary = {}
var _tracker: UnitGaitRules.Tracker = UnitGaitRules.Tracker.new()
var _reference_speed: float = UnitGaitRules.REFERENCE_SPEED
var _phase: float = 0.0
var _idle_time: float = 0.0
var _turn_lean: float = 0.0
var _last_yaw: float = 0.0
var _has_yaw: bool = false
var _transition_kind: StringName = &""
var _transition_t: float = 0.0
var _transition_duration: float = MOUNT_TRANSITION_DURATION
var _gait_name: StringName = &"idle"
var _energy: float = 0.0
var _speed_ratio: float = 0.0


## Binds the animator to a horse model built by [HeroMountPresenter] (or any
## Node3D with matching pivot names). Missing pivots are skipped safely.
func bind(horse_root: Node3D, reference_speed: float = 0.0) -> bool:
	_nodes.clear()
	_rests.clear()
	_bound = false
	_transition_kind = &""
	_transition_t = 0.0
	if horse_root == null or not is_instance_valid(horse_root):
		return false
	_record(&"root", horse_root)
	for key: StringName in PIVOT_NAMES.keys():
		var pivot: Node3D = horse_root.find_child(String(PIVOT_NAMES[key]), true, false) as Node3D
		if pivot != null and is_instance_valid(pivot):
			_record(key, pivot)
	_reference_speed = UnitGaitRules.REFERENCE_SPEED
	if is_finite(reference_speed) and reference_speed >= UnitGaitRules.MIN_REFERENCE_SPEED:
		_reference_speed = reference_speed
	reset_to_rest()
	_bound = true
	return true


func _record(key: StringName, node: Node3D) -> void:
	_nodes[key] = node
	_rests[key] = {"pos": node.position, "rot": node.rotation, "scale": node.scale}


## True once [method bind] succeeded with a valid horse root.
func is_bound() -> bool:
	return _bound


## Pivot node for [param key] (`&"body"`, `&"neck"`, `&"tail"`, `&"leg_fl"`,
## `&"ear_l"`, `&"rider_leg_l"`, ...) or null when missing.
func get_pivot(key: StringName) -> Node3D:
	var raw: Variant = _nodes.get(key)
	if raw is Node3D and is_instance_valid(raw):
		return raw as Node3D
	return null


func has_pivot(key: StringName) -> bool:
	return get_pivot(key) != null


## Restores every pivot transform and clears phase, lean and transition state.
func reset_to_rest() -> void:
	_tracker.reset()
	_phase = 0.0
	_idle_time = 0.0
	_turn_lean = 0.0
	_last_yaw = 0.0
	_has_yaw = false
	_gait_name = &"idle"
	_energy = 0.0
	_speed_ratio = 0.0
	_transition_kind = &""
	_transition_t = 0.0
	for key: Variant in _rests.keys():
		var node: Node3D = get_pivot(key as StringName)
		var rest: Dictionary = _rests[key] as Dictionary
		if node == null:
			continue
		node.position = rest.get("pos", Vector3.ZERO) as Vector3
		node.rotation = rest.get("rot", Vector3.ZERO) as Vector3
		node.scale = rest.get("scale", Vector3.ONE) as Vector3


## Starts the short mount rear/hop/land settle (~0.25 s); pose ends at rest.
func play_mount_transition() -> void:
	_transition_kind = &"mount"
	_transition_t = 0.0
	_transition_duration = MOUNT_TRANSITION_DURATION


## Starts a quick dismount gather/plant settle (~0.20 s) back to rest transforms.
func play_dismount_transition() -> void:
	_transition_kind = &"dismount"
	_transition_t = 0.0
	_transition_duration = DISMOUNT_TRANSITION_DURATION


func cancel_transition() -> void:
	_transition_kind = &""
	_transition_t = 0.0


func is_transition_active() -> bool:
	return not _transition_kind.is_empty()


func get_transition_kind() -> StringName:
	return _transition_kind


func get_transition_progress() -> float:
	if _transition_kind.is_empty():
		return 0.0
	return clampf(_transition_t / maxf(_transition_duration, 0.01), 0.0, 1.0)


## Advances the mount pose by [param delta] seconds using the hero's real
## displacement and facing. [param allow_motion] false (dead/paused/disabled)
## decays gait energy cleanly to idle. [param reference_speed] overrides the
## mounted hero speed used for gait ratios (<= 0 keeps the bound value).
func advance(delta: float, host_position: Vector3, host_yaw: float, allow_motion: bool, reference_speed: float = 0.0) -> void:
	if not _bound or not is_finite(delta) or delta <= 0.0:
		return
	var step: float = minf(delta, MAX_DELTA)
	if not host_position.is_finite():
		host_position = _tracker.last_position if _tracker.has_last else Vector3.ZERO
	if not is_finite(host_yaw):
		host_yaw = _last_yaw if _has_yaw else 0.0
	var ref_speed: float = _reference_speed
	if is_finite(reference_speed) and reference_speed >= UnitGaitRules.MIN_REFERENCE_SPEED:
		ref_speed = reference_speed
	_tracker.tick(host_position, step, ref_speed, STRIDE_CYCLE_METERS, allow_motion)
	var ratio: float = clampf(_tracker.speed_ratio, 0.0, UnitGaitRules.MAX_SPEED_RATIO)
	_speed_ratio = ratio
	_energy = 0.0 if not allow_motion else ratio
	_phase = fposmod(_phase + _tracker.phase_delta, TAU)
	_idle_time += step
	_gait_name = _resolve_gait_name(ratio, _tracker.speed, allow_motion)
	_update_turn_lean(host_yaw, ratio, step)
	var w: Dictionary = _gait_pose(ratio)
	var transition_env: float = 0.0
	if not _transition_kind.is_empty():
		_transition_t += step
		var t: float = clampf(_transition_t / maxf(_transition_duration, 0.01), 0.0, 1.0)
		transition_env = sin(t * PI)
		var tp: Dictionary = _transition_pose(_transition_kind, t)
		_blend_pose(w, tp, transition_env)
		if t >= 1.0:
			_transition_kind = &""
			_transition_t = 0.0
	_apply_pose(w)
	_enforce_finite_transforms()


func _resolve_gait_name(ratio: float, speed: float, allow_motion: bool) -> StringName:
	if not allow_motion or speed < IDLE_SPEED_EPSILON or ratio < 0.03:
		return &"idle"
	if ratio < WALK_RATIO:
		return &"walk"
	if ratio < TROT_RATIO:
		return &"trot"
	if ratio < CANTER_RATIO:
		return &"canter"
	return &"gallop"


func _update_turn_lean(host_yaw: float, ratio: float, step: float) -> void:
	var target: float = 0.0
	if _has_yaw:
		var yaw_delta: float = wrapf(host_yaw - _last_yaw, -PI, PI)
		if absf(yaw_delta) > TURN_SNAP_RAD and ratio < 0.08:
			yaw_delta = 0.0
		var rate: float = clampf(yaw_delta / step, -TURN_RATE_MAX, TURN_RATE_MAX)
		var move_weight: float = clampf(ratio * 2.2, 0.0, 1.0)
		target = clampf(rate * TURN_LEAN_PER_RATE, -TURN_LEAN_MAX, TURN_LEAN_MAX) * move_weight
	_last_yaw = host_yaw
	_has_yaw = true
	var alpha: float = 1.0 - exp(-step * TURN_SMOOTH_RATE)
	_turn_lean = lerpf(_turn_lean, target, clampf(alpha, 0.0, 1.0))
	if absf(_turn_lean) < 0.0005:
		_turn_lean = 0.0


## Piecewise-linear sample of the gait tuning anchors at [param ratio].
static func sample_anchors(ratio: float, anchors: Array[float]) -> float:
	if anchors.is_empty():
		return 0.0
	var r: float = clampf(ratio, 0.0, GALLOP_ANCHOR_RATIO)
	for index: int in range(RATIO_ANCHORS.size() - 1):
		var r0: float = RATIO_ANCHORS[index]
		var r1: float = RATIO_ANCHORS[index + 1]
		if r <= r1:
			var t: float = clampf((r - r0) / maxf(r1 - r0, 0.0001), 0.0, 1.0)
			return lerpf(anchors[mini(index, anchors.size() - 1)], anchors[mini(index + 1, anchors.size() - 1)], t)
	return anchors[mini(anchors.size() - 1, anchors.size() - 1)]


func _gait_pose(ratio: float) -> Dictionary:
	var pose: Dictionary = {}
	var track: float = clampf(ratio, 0.0, GALLOP_ANCHOR_RATIO)
	var idle_w: float = 1.0 - smoothstep(0.03, 0.32, ratio)
	var breath_w: float = 1.0 - 0.6 * clampf(ratio, 0.0, 1.0)
	var breath: float = sin(_idle_time * TAU / BREATH_PERIOD)
	var leg_amp: float = sample_anchors(ratio, LEG_SWING_ANCHORS)
	var bob_amp: float = sample_anchors(ratio, BODY_BOB_ANCHORS)
	var pitch_amp: float = sample_anchors(ratio, BODY_PITCH_ANCHORS)
	var roll_amp: float = sample_anchors(ratio, BODY_ROLL_ANCHORS)
	var neck_amp: float = sample_anchors(ratio, NECK_BOB_ANCHORS)
	var stretch: float = sample_anchors(ratio, NECK_STRETCH_ANCHORS)
	var tail_stream: float = sample_anchors(ratio, TAIL_STREAM_ANCHORS)
	var grip: float = sample_anchors(ratio, RIDER_GRIP_ANCHORS)
	var ear_pin: float = sample_anchors(ratio, EAR_PIN_ANCHORS)
	var leg_s: float = sin(_phase)
	var rear_offset: float = REAR_PHASE_GALLOP * smoothstep(1.02, 1.30, ratio)
	var front_swing: float = leg_amp * leg_s
	var rear_swing: float = leg_amp * sin(_phase + rear_offset)
	# Diagonal pairs: front-left + rear-right share a phase, FR + RL oppose it.
	pose["leg_fl"] = front_swing
	pose["leg_fr"] = -front_swing
	pose["leg_rl"] = -rear_swing
	pose["leg_rr"] = rear_swing
	# Body: double-beat bob, stride pitch sway, roll + turn lean, idle breathing.
	var bob: float = bob_amp * (0.5 - 0.5 * cos(_phase * 2.0))
	var shift_u: float = fposmod(_idle_time + 1.7, SHOULDER_SHIFT_PERIOD)
	var shoulder_shift: float = 0.0
	if shift_u < SHOULDER_SHIFT_LENGTH:
		shoulder_shift = sin(shift_u / SHOULDER_SHIFT_LENGTH * PI) * SHOULDER_SHIFT_ANGLE * idle_w
	var gallop_nose_up: float = -0.025 * smoothstep(1.0, 1.3, ratio)
	pose["body_y"] = bob + breath * BREATH_BOB * breath_w
	pose["body_rx"] = pitch_amp * sin(_phase * 2.0 + 0.5) + gallop_nose_up
	pose["body_rz"] = roll_amp * leg_s + _turn_lean + shoulder_shift
	pose["body_sx"] = 1.0 + BREATH_SCALE * breath * breath_w
	# Neck/head counter-bobs against the body; graze-like idle nod + look sway.
	var idle_nod: float = IDLE_NOD_AMP * (0.5 - 0.5 * cos(_idle_time * TAU / IDLE_NOD_PERIOD)) * idle_w
	pose["neck_rx"] = -neck_amp * sin(_phase * 2.0 + 0.5) * 0.9 + stretch + idle_nod
	pose["neck_ry"] = IDLE_HEAD_SWAY * sin(_idle_time * 0.7) * idle_w + 0.06 * leg_s * clampf(ratio, 0.0, 1.0)
	pose["neck_rz"] = 0.03 * leg_s * clampf(ratio, 0.0, 1.0)
	# Tail: slow idle sway, streams back with speed and sways with the stride.
	pose["tail_rx"] = tail_stream + 0.10 * sin(_phase * 2.0 + 0.8) * clampf(ratio, 0.0, 1.2)
	pose["tail_rz"] = TAIL_SWAY_AMP * sin(_idle_time * TAIL_SWAY_SPEED) * idle_w + TAIL_RIDE_SWAY * 0.35 * leg_s * clampf(ratio, 0.0, 1.2)
	# Ears: pin back at speed; alternate single-ear twitch while idle.
	var twitch: float = 0.0
	var twitch_left: bool = true
	var twitch_u: float = fposmod(_idle_time, EAR_TWITCH_PERIOD)
	if twitch_u < EAR_TWITCH_LENGTH and idle_w > 0.05:
		twitch = sin(twitch_u / EAR_TWITCH_LENGTH * PI) * EAR_TWITCH_ANGLE * idle_w
		twitch_left = int(floor(_idle_time / EAR_TWITCH_PERIOD)) % 2 == 0
	pose["ear_rx"] = ear_pin
	pose["ear_l_rz"] = twitch if twitch_left else 0.0
	pose["ear_r_rz"] = 0.0 if twitch_left else -twitch
	# Gripping rider legs flex slightly with the stride.
	pose["rleg_l_rx"] = -grip * 0.35 * sin(_phase + 0.3)
	pose["rleg_r_rx"] = grip * 0.35 * sin(_phase + 0.3)
	pose["rleg_l_rz"] = -(grip * 0.55 + 0.02 * leg_s * clampf(ratio, 0.0, 1.0))
	pose["rleg_r_rz"] = grip * 0.55 + 0.02 * leg_s * clampf(ratio, 0.0, 1.0)
	return pose


func _transition_pose(kind: StringName, t: float) -> Dictionary:
	var pose: Dictionary = {}
	var clamped_t: float = clampf(t, 0.0, 1.0)
	if kind == &"mount":
		var lift: float = 0.0
		var rear: float = 0.0
		var dip: float = 0.0
		if clamped_t < MOUNT_HOP_SPLIT:
			var a: float = clamped_t / MOUNT_HOP_SPLIT
			lift = sin(a * PI * 0.5)
			rear = lift
		else:
			var b: float = (clamped_t - MOUNT_HOP_SPLIT) / (1.0 - MOUNT_HOP_SPLIT)
			var leave: float = 1.0 - b * b * (3.0 - 2.0 * b)
			lift = leave
			rear = leave
			dip = sin(b * PI) * (1.0 - b * 0.35)
		pose["body_y"] = MOUNT_HOP_HEIGHT * lift - MOUNT_LAND_DIP * dip
		pose["body_rx"] = -MOUNT_REAR_PITCH * rear + 0.05 * dip
		pose["leg_fl"] = -MOUNT_FRONT_TUCK * lift + 0.06 * dip
		pose["leg_fr"] = -MOUNT_FRONT_TUCK * lift - 0.04 * dip
		pose["leg_rl"] = MOUNT_REAR_GATHER * lift
		pose["leg_rr"] = MOUNT_REAR_GATHER * lift
		pose["neck_rx"] = 0.12 * rear - 0.05 * dip
		pose["tail_rx"] = 0.16 * rear
		pose["body_sx"] = 1.0
		for key: StringName in [&"ear_l_rz", &"ear_r_rz", &"ear_rx", &"rleg_l_rx", &"rleg_r_rx", &"rleg_l_rz", &"rleg_r_rz", &"tail_rz", &"neck_ry", &"neck_rz", &"body_rz"]:
			pose[key] = 0.0
	else:
		var env: float = sin(clamped_t * PI)
		pose["body_y"] = -DISMOUNT_DIP * env
		pose["body_rx"] = 0.05 * env
		pose["leg_fl"] = DISMOUNT_GATHER * env
		pose["leg_fr"] = DISMOUNT_GATHER * env
		pose["leg_rl"] = -DISMOUNT_GATHER * 0.5 * env
		pose["leg_rr"] = -DISMOUNT_GATHER * 0.5 * env
		pose["neck_rx"] = -0.06 * env
		pose["body_sx"] = 1.0
	return pose


func _blend_pose(gait: Dictionary, trans: Dictionary, env: float) -> void:
	for raw_key: Variant in trans.keys():
		var key: String = String(raw_key)
		var gait_value: float = float(gait.get(key, 1.0 if key == "body_sx" else 0.0))
		var trans_value: float = float(trans[raw_key])
		gait[key] = lerpf(gait_value, trans_value, env)


func _apply_pose(pose: Dictionary) -> void:
	var body: Node3D = get_pivot(&"body")
	if body != null:
		var rest: Dictionary = _rests.get(&"body", {}) as Dictionary
		var rest_pos: Vector3 = rest.get("pos", Vector3.ZERO) as Vector3
		var rest_rot: Vector3 = rest.get("rot", Vector3.ZERO) as Vector3
		var rest_scale: Vector3 = rest.get("scale", Vector3.ONE) as Vector3
		var sx: float = float(pose.get("body_sx", 1.0))
		body.position = rest_pos + Vector3(0.0, float(pose.get("body_y", 0.0)), 0.0)
		body.rotation = rest_rot + Vector3(float(pose.get("body_rx", 0.0)), 0.0, float(pose.get("body_rz", 0.0)))
		body.scale = Vector3(rest_scale.x * sx, rest_scale.y, rest_scale.z)
	var neck: Node3D = get_pivot(&"neck")
	if neck != null:
		var nrest: Dictionary = _rests.get(&"neck", {}) as Dictionary
		neck.rotation = (nrest.get("rot", Vector3.ZERO) as Vector3) + Vector3(
			float(pose.get("neck_rx", 0.0)), float(pose.get("neck_ry", 0.0)), float(pose.get("neck_rz", 0.0)))
	var tail: Node3D = get_pivot(&"tail")
	if tail != null:
		var trest: Dictionary = _rests.get(&"tail", {}) as Dictionary
		tail.rotation = (trest.get("rot", Vector3.ZERO) as Vector3) + Vector3(
			float(pose.get("tail_rx", 0.0)), 0.0, float(pose.get("tail_rz", 0.0)))
	_apply_rotation_offset(&"ear_l", Vector3(float(pose.get("ear_rx", 0.0)), 0.0, float(pose.get("ear_l_rz", 0.0))))
	_apply_rotation_offset(&"ear_r", Vector3(float(pose.get("ear_rx", 0.0)), 0.0, float(pose.get("ear_r_rz", 0.0))))
	_apply_rotation_offset(&"rider_leg_l", Vector3(float(pose.get("rleg_l_rx", 0.0)), 0.0, float(pose.get("rleg_l_rz", 0.0))))
	_apply_rotation_offset(&"rider_leg_r", Vector3(float(pose.get("rleg_r_rx", 0.0)), 0.0, float(pose.get("rleg_r_rz", 0.0))))
	for key: StringName in [&"leg_fl", &"leg_fr", &"leg_rl", &"leg_rr"]:
		_apply_rotation_offset(key, Vector3(float(pose.get(String(key), 0.0)), 0.0, 0.0))


func _apply_rotation_offset(key: StringName, offset: Vector3) -> void:
	var node: Node3D = get_pivot(key)
	if node == null:
		return
	var rest: Dictionary = _rests.get(key, {}) as Dictionary
	node.rotation = (rest.get("rot", Vector3.ZERO) as Vector3) + offset


func _enforce_finite_transforms() -> void:
	for raw_key: Variant in _nodes.keys():
		var node: Node3D = get_pivot(raw_key as StringName)
		if node == null:
			continue
		var rest: Dictionary = _rests.get(raw_key, {}) as Dictionary
		if not node.position.is_finite():
			node.position = rest.get("pos", Vector3.ZERO) as Vector3
		if not node.rotation.is_finite():
			node.rotation = rest.get("rot", Vector3.ZERO) as Vector3
		if not node.scale.is_finite() or node.scale.x == 0.0:
			node.scale = rest.get("scale", Vector3.ONE) as Vector3


## Current gait tier: `&"idle"`, `&"walk"`, `&"trot"`, `&"canter"` or `&"gallop"`.
func get_gait_name() -> StringName:
	return _gait_name


## Current gait ratio (smoothed speed / mounted hero speed), capped to 0..2.2.
func get_energy() -> float:
	return _energy


## Smoothed horizontal speed in metres per second from [UnitGaitRules.Tracker].
func get_speed() -> float:
	return _tracker.speed


func get_speed_ratio() -> float:
	return _speed_ratio


## Current stride phase in radians (advances TAU per [constant STRIDE_CYCLE_METERS]).
func get_phase() -> float:
	return _phase


func get_stride_phase_delta() -> float:
	return _tracker.phase_delta


func get_idle_time() -> float:
	return _idle_time


## Smoothed turn lean in radians (positive = banking toward +X yaw turn).
func get_turn_lean() -> float:
	return _turn_lean


## Leg swing amplitude (radians) for the current speed ratio.
func get_leg_amplitude() -> float:
	return sample_anchors(_speed_ratio, LEG_SWING_ANCHORS)
