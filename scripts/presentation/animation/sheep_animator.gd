class_name SheepAnimator
extends RefCounted
## Deterministic procedural pose driver for the animated single-sheep model
## produced by [SheepModelBuilder] (optional legacy lamb pivots are supported
## when present, but the shipped sheep model is one ewe with no lamb).
##
## Pure presentation: mutates only the cached model pivots of the visual root it
## was bound to (never entity transforms, health, orders or world state). All
## pivot references are looked up once in [method bind] and cached in typed
## fields, so [method advance] performs no node lookups and allocates nothing.
##
## Modes:
## - &"graze" (default idle): head lowered to the grass with a nibble bob,
##   periodic lift + look left/right, ear flicks, tail swish, breathing.
## - &"walk": diagonal leg swings (FL+BR vs FR+BL, +-28 deg), body bounce/roll,
##   head raised forward, tail bounce.
## - &"alert" (struck / hurt): head high, tense stance, slight shiver, no graze.
## - &"flee" (bolting from a threat): fast diagonal leg swings, body pitched
##   forward with head high and tail up.
## - &"carried": sheep tilted across the carrier's shoulders, legs tucked and
##   dangling, gentle sway/bounce.
## - &"carcass" and any unknown mode: rest pose (all pivots at authored base).
##
## Poses are smoothed per channel with a bounded exponential blend so mode
## changes never snap. Animation phase is derived from the bind seed.

const MODE_GRAZE: StringName = &"graze"
const MODE_WALK: StringName = &"walk"
const MODE_ALERT: StringName = &"alert"
const MODE_FLEE: StringName = &"flee"
const MODE_CARRIED: StringName = &"carried"
const MODE_CARCASS: StringName = &"carcass"

## Blend rate (1/s) applied to every pose channel each advance.
const POSE_RATE: float = 13.0
const GRAZE_CYCLE: float = 10.0
const GRAZE_START_WINDOW: float = 3.6
const LAMB_CYCLE: float = 7.5
const NIBBLE_HZ: float = 2.4
const BREATH_HZ: float = 0.28
const WALK_HZ: float = 1.7
const WALK_LEG_SWING: float = 0.49
const FLEE_HZ: float = 3.1
const FLEE_LEG_SWING: float = 0.95
const GRAZE_NECK_PITCH: float = 1.04
const LOOK_NECK_PITCH: float = -0.18
const ALERT_NECK_PITCH: float = -0.42
const LAMB_HOP_HEIGHT: float = 0.085
const LAMB_HIDE_VISIBLE_EPSILON: float = 0.02

const META_BASE_POSITION: StringName = &"sheep_base_position"
const META_BASE_SCALE: StringName = &"sheep_base_scale"

const REQUIRED_PIVOTS: Array[String] = [
	"Ewe", "EweBody", "NeckPivot", "TailPivot",
	"LegFL", "LegFR", "LegBL", "LegBR",
]
const OPTIONAL_LAMB_PIVOTS: Array[String] = [
	"Lamb", "LambBody", "LambNeckPivot",
	"LambLegFL", "LambLegFR", "LambLegBL", "LambLegBR",
]

# Pose channel indices into the current/target PackedFloat32Array buffers.
const C_NECK_PITCH: int = 0
const C_NECK_YAW: int = 1
const C_NECK_ROLL: int = 2
const C_NECK_Y: int = 3
const C_NECK_Z: int = 4
const C_TAIL_X: int = 5
const C_TAIL_Y: int = 6
const C_BODY_Y: int = 7
const C_BODY_ROLL: int = 8
const C_BODY_PITCH: int = 9
const C_BREATH: int = 10
const C_EAR_L: int = 11
const C_EAR_R: int = 12
const C_LEG_FL: int = 13
const C_LEG_FR: int = 14
const C_LEG_BL: int = 15
const C_LEG_BR: int = 16
const C_EWE_ROLL: int = 17
const C_EWE_PITCH: int = 18
const C_EWE_YAW: int = 19
const C_EWE_Y: int = 20
const C_LAMB_HOP: int = 21
const C_LAMB_ROLL: int = 22
const C_LAMB_BOB: int = 23
const C_LAMB_BREATH: int = 24
const C_LAMB_NECK_PITCH: int = 25
const C_LAMB_NECK_YAW: int = 26
const C_LAMB_LEG_FL: int = 27
const C_LAMB_LEG_FR: int = 28
const C_LAMB_LEG_BL: int = 29
const C_LAMB_LEG_BR: int = 30
const C_LAMB_EAR_L: int = 31
const C_LAMB_EAR_R: int = 32
const C_LAMB_PRESENCE: int = 33
const CHANNEL_COUNT: int = 34

var _bound: bool = false
var _mode: StringName = MODE_GRAZE
var _seed: int = 0
var _time: float = 0.0
var _cycle_offset: float = 0.0
var _lamb_cycle_offset: float = 0.0
var _flick_phase: float = 0.0
var _stride_offset: float = 0.0
var _stride_phase: float = 0.0

# Cached pivot references (set once in bind; optional ears may stay null).
var _ewe: Node3D = null
var _ewe_body: Node3D = null
var _neck: Node3D = null
var _tail: Node3D = null
var _leg_fl: Node3D = null
var _leg_fr: Node3D = null
var _leg_bl: Node3D = null
var _leg_br: Node3D = null
var _lamb: Node3D = null
var _lamb_body: Node3D = null
var _lamb_neck: Node3D = null
var _lamb_leg_fl: Node3D = null
var _lamb_leg_fr: Node3D = null
var _lamb_leg_bl: Node3D = null
var _lamb_leg_br: Node3D = null
var _ear_l: Node3D = null
var _ear_r: Node3D = null
var _lamb_ear_l: Node3D = null
var _lamb_ear_r: Node3D = null

# Authored base transforms captured once at bind.
var _ewe_base_pos: Vector3 = Vector3.ZERO
var _ewe_body_base_pos: Vector3 = Vector3.ZERO
var _ewe_body_base_scale: Vector3 = Vector3.ONE
var _neck_base_pos: Vector3 = Vector3.ZERO
var _lamb_base_pos: Vector3 = Vector3.ZERO
var _lamb_base_scale: Vector3 = Vector3.ONE
var _lamb_body_base_pos: Vector3 = Vector3.ZERO
var _lamb_body_base_scale: Vector3 = Vector3.ONE
var _lamb_neck_base_pos: Vector3 = Vector3.ZERO

# Current smoothed pose channels (index constants above).
var _ch: PackedFloat32Array = PackedFloat32Array()
# Reused target scratch filled by _write_targets every advance.
var _tg: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	_ch.resize(CHANNEL_COUNT)
	_tg.resize(CHANNEL_COUNT)
	_restore_channels()


## Caches the sheep pivots under [param visual_root] and resets them to their
## authored pose. Returns false (leaving the animator unbound) when the root is
## null or any required pivot is missing.
func bind(visual_root: Node3D, seed_value: int) -> bool:
	if visual_root == null or not is_instance_valid(visual_root):
		return false
	var pivots: Array[Node3D] = []
	for pivot_name: String in REQUIRED_PIVOTS:
		var found: Node3D = visual_root.find_child(pivot_name, true, false) as Node3D
		if found == null or not is_instance_valid(found):
			unbind()
			return false
		pivots.append(found)
	_ewe = pivots[0]
	_ewe_body = pivots[1]
	_neck = pivots[2]
	_tail = pivots[3]
	_leg_fl = pivots[4]
	_leg_fr = pivots[5]
	_leg_bl = pivots[6]
	_leg_br = pivots[7]
	_ear_l = visual_root.find_child("EarL", true, false) as Node3D
	_ear_r = visual_root.find_child("EarR", true, false) as Node3D
	# The shipped model is a single sheep with no lamb. Bind optional lamb
	# pivots only when a legacy model provides the complete lamb rig.
	var optional_pivots: Array[Node3D] = []
	for pivot_name: String in OPTIONAL_LAMB_PIVOTS:
		var found: Node3D = visual_root.find_child(pivot_name, true, false) as Node3D
		if found == null or not is_instance_valid(found):
			optional_pivots.clear()
			break
		optional_pivots.append(found)
	if optional_pivots.size() == OPTIONAL_LAMB_PIVOTS.size():
		_lamb = optional_pivots[0]
		_lamb_body = optional_pivots[1]
		_lamb_neck = optional_pivots[2]
		_lamb_leg_fl = optional_pivots[3]
		_lamb_leg_fr = optional_pivots[4]
		_lamb_leg_bl = optional_pivots[5]
		_lamb_leg_br = optional_pivots[6]
		_lamb_ear_l = visual_root.find_child("LambEarL", true, false) as Node3D
		_lamb_ear_r = visual_root.find_child("LambEarR", true, false) as Node3D
		_lamb_base_pos = _authored_position(_lamb)
		_lamb_base_scale = _authored_scale(_lamb)
		_lamb_body_base_pos = _authored_position(_lamb_body)
		_lamb_body_base_scale = _authored_scale(_lamb_body)
		_lamb_neck_base_pos = _authored_position(_lamb_neck)
	else:
		_lamb = null
		_lamb_body = null
		_lamb_neck = null
		_lamb_leg_fl = null
		_lamb_leg_fr = null
		_lamb_leg_bl = null
		_lamb_leg_br = null
		_lamb_ear_l = null
		_lamb_ear_r = null
	_ewe_base_pos = _authored_position(_ewe)
	_ewe_body_base_pos = _authored_position(_ewe_body)
	_ewe_body_base_scale = _authored_scale(_ewe_body)
	_neck_base_pos = _authored_position(_neck)
	_bound = true
	_seed = seed_value
	var seed_unit: float = fposmod(float(abs(seed_value)) * 0.6180339887, 1.0)
	_cycle_offset = seed_unit * GRAZE_START_WINDOW
	_lamb_cycle_offset = fposmod(float(abs(seed_value)) * 0.377 + 0.17, 1.0) * LAMB_CYCLE
	_flick_phase = float(abs(seed_value) % 628) * 0.01
	_stride_offset = fposmod(float(abs(seed_value)) * 0.271, 1.0) * TAU
	reset_pose()
	return true


## Drops the pivot cache without touching the nodes (safe after they are freed).
func unbind() -> void:
	_unbind_refs()
	_bound = false


func is_bound() -> bool:
	return _bound


func get_mode() -> StringName:
	return _mode


## Snaps every cached pivot back to its authored transform and clears all pose
## channels and blend time (mode returns to the default graze).
func reset_pose() -> void:
	_restore_channels()
	_time = 0.0
	_stride_phase = _stride_offset
	_mode = MODE_GRAZE
	if not _bound or not _refs_valid():
		return
	_apply_pose()
	if _lamb_valid():
		_lamb.visible = true


## Test/diagnostics helper: current smoothed pose channels and pivot angles.
func get_pivot_snapshot() -> Dictionary:
	return {
		"neck_pitch": _ch[C_NECK_PITCH],
		"neck_yaw": _ch[C_NECK_YAW],
		"neck_roll": _ch[C_NECK_ROLL],
		"neck_y": _ch[C_NECK_Y],
		"neck_z": _ch[C_NECK_Z],
		"tail_angle": _ch[C_TAIL_Y],
		"tail_pitch": _ch[C_TAIL_X],
		"leg_fl_angle": _ch[C_LEG_FL],
		"leg_fr_angle": _ch[C_LEG_FR],
		"leg_bl_angle": _ch[C_LEG_BL],
		"leg_br_angle": _ch[C_LEG_BR],
		"body_bob": _ch[C_BODY_Y],
		"body_roll": _ch[C_BODY_ROLL],
		"body_pitch": _ch[C_BODY_PITCH],
		"body_breath": _ch[C_BREATH],
		"ear_l": _ch[C_EAR_L],
		"ear_r": _ch[C_EAR_R],
		"ewe_roll": _ch[C_EWE_ROLL],
		"ewe_pitch": _ch[C_EWE_PITCH],
		"ewe_yaw": _ch[C_EWE_YAW],
		"ewe_bob": _ch[C_EWE_Y],
		"lamb_hop": _ch[C_LAMB_HOP],
		"lamb_roll": _ch[C_LAMB_ROLL],
		"lamb_bob": _ch[C_LAMB_BOB],
		"lamb_neck_pitch": _ch[C_LAMB_NECK_PITCH],
		"lamb_leg_fl_angle": _ch[C_LAMB_LEG_FL],
		"lamb_ear_l": _ch[C_LAMB_EAR_L],
		"lamb_presence": _ch[C_LAMB_PRESENCE],
		"lamb_visible": _bound and _lamb != null and is_instance_valid(_lamb) and _lamb.visible,
	}


## Advances the bound pivots by [param delta] seconds toward the pose for
## [param mode]. [param moving] and [param speed_ratio] (0..1) only modulate
## the walk stride; every mode blends smoothly from the current pose.
func advance(delta: float, mode: StringName, moving: bool = false, speed_ratio: float = 0.0) -> void:
	_mode = mode if mode != &"" else MODE_GRAZE
	if not _bound or not _refs_valid():
		return
	var step: float = delta if is_finite(delta) and delta > 0.0 else 0.0
	var ratio: float = speed_ratio if is_finite(speed_ratio) else 0.0
	if step > 0.0:
		_time += step
	_write_targets(_mode, moving, clampf(ratio, 0.0, 1.0), step)
	if step <= 0.0:
		return
	var alpha: float = 1.0 - exp(-POSE_RATE * step)
	for index: int in range(CHANNEL_COUNT):
		_ch[index] = _ch[index] + (_tg[index] - _ch[index]) * alpha
	_apply_pose()


func _write_targets(mode: StringName, moving: bool, speed_ratio: float, step: float) -> void:
	_restore_targets()
	match mode:
		MODE_GRAZE:
			_write_graze_targets()
		MODE_WALK:
			_write_walk_targets(moving, speed_ratio, step)
		MODE_ALERT:
			_write_alert_targets()
		MODE_FLEE:
			_write_flee_targets(step)
		MODE_CARRIED:
			_write_carried_targets()
		_:
			# Carcass and unknown modes rest at the authored base pose.
			pass
	if not _lamb_valid():
		_tg[C_LAMB_HOP] = 0.0
		_tg[C_LAMB_ROLL] = 0.0
		_tg[C_LAMB_BOB] = 0.0
		_tg[C_LAMB_NECK_PITCH] = 0.0
		_tg[C_LAMB_NECK_YAW] = 0.0
		_tg[C_LAMB_LEG_FL] = 0.0
		_tg[C_LAMB_LEG_FR] = 0.0
		_tg[C_LAMB_LEG_BL] = 0.0
		_tg[C_LAMB_LEG_BR] = 0.0
		_tg[C_LAMB_EAR_L] = 0.0
		_tg[C_LAMB_EAR_R] = 0.0
		_tg[C_LAMB_PRESENCE] = 0.0


func _write_graze_targets() -> void:
	var t: float = _time
	var c: float = fposmod(t + _cycle_offset, GRAZE_CYCLE)
	var look_blend: float = smoothstep(4.1, 4.9, c) * (1.0 - smoothstep(6.7, 7.6, c))
	var graze_w: float = 1.0 - look_blend
	var nibble: float = (sin(TAU * NIBBLE_HZ * t) + 0.35 * sin(TAU * NIBBLE_HZ * 2.0 * t + 0.8)) / 1.35
	var look_t: float = clampf((c - 4.8) / 2.1, 0.0, 1.0)
	var look_pitch: float = LOOK_NECK_PITCH + 0.04 * sin(TAU * 0.45 * t)
	var graze_pitch: float = GRAZE_NECK_PITCH + 0.09 * nibble
	_tg[C_NECK_PITCH] = lerpf(look_pitch, graze_pitch, graze_w)
	_tg[C_NECK_YAW] = sin(TAU * look_t) * 0.62 * look_blend + 0.04 * sin(TAU * 0.21 * t) * graze_w
	_tg[C_NECK_ROLL] = 0.11 * sin(TAU * look_t + 0.5) * look_blend + 0.03 * sin(TAU * 0.33 * t)
	_tg[C_NECK_Y] = lerpf(0.04, -0.15, graze_w) + 0.014 * nibble * graze_w
	_tg[C_NECK_Z] = lerpf(-0.01, 0.065, graze_w)
	_tg[C_TAIL_X] = lerpf(0.16, 0.34, graze_w) + 0.08 * sin(TAU * 0.5 * t)
	_tg[C_TAIL_Y] = 0.42 * sin(TAU * 0.5 * t + 0.6) + 0.18 * sin(TAU * 1.25 * t)
	_tg[C_BODY_Y] = -0.06 * graze_w + 0.010 * nibble * graze_w + 0.006 * sin(TAU * 0.17 * t)
	_tg[C_BODY_ROLL] = 0.03 * sin(TAU * 0.21 * t) + 0.02 * sin(TAU * look_t) * look_blend
	_tg[C_BODY_PITCH] = 0.02 * sin(TAU * 0.19 * t + 1.0)
	_tg[C_BREATH] = 1.0 + 0.015 * sin(TAU * BREATH_HZ * t)
	var flick_l: float = pow(maxf(0.0, sin(TAU * 0.31 * t + _flick_phase)), 18.0)
	var flick_r: float = pow(maxf(0.0, sin(TAU * 0.37 * t + _flick_phase * 1.7)), 18.0)
	_tg[C_EAR_L] = -0.42 * flick_l - 0.14 * look_blend
	_tg[C_EAR_R] = 0.42 * flick_r + 0.14 * look_blend
	_tg[C_LEG_FL] = -0.07 * graze_w
	_tg[C_LEG_FR] = -0.07 * graze_w
	_tg[C_LEG_BL] = 0.08 * graze_w
	_tg[C_LEG_BR] = 0.08 * graze_w
	_write_lamb_idle_targets(t, nibble, graze_w)


func _write_lamb_idle_targets(t: float, nibble: float, graze_w: float) -> void:
	var lc: float = fposmod(t + _lamb_cycle_offset, LAMB_CYCLE)
	var peck: float = smoothstep(0.5, 1.1, lc) * (1.0 - smoothstep(2.3, 2.9, lc))
	var hop: float = 0.0
	if lc >= 4.5 and lc <= 5.6:
		hop = sin(PI * (lc - 4.5) / 1.1)
	_tg[C_LAMB_HOP] = LAMB_HOP_HEIGHT * hop
	_tg[C_LAMB_ROLL] = 0.04 * sin(TAU * 0.5 * t + 0.9) + 0.09 * hop
	_tg[C_LAMB_BOB] = 0.008 * sin(TAU * 0.6 * t) + 0.006 * nibble * peck * graze_w
	_tg[C_LAMB_BREATH] = 1.0 + 0.02 * sin(TAU * 0.42 * t)
	_tg[C_LAMB_NECK_PITCH] = -0.10 + 0.62 * peck + 0.05 * sin(TAU * 1.9 * t)
	_tg[C_LAMB_NECK_YAW] = 0.34 * sin(TAU * lc / LAMB_CYCLE * 2.0)
	_tg[C_LAMB_LEG_FL] = -0.30 * hop
	_tg[C_LAMB_LEG_FR] = -0.30 * hop
	_tg[C_LAMB_LEG_BL] = 0.26 * hop
	_tg[C_LAMB_LEG_BR] = 0.26 * hop
	var twitch_l: float = pow(maxf(0.0, sin(TAU * 0.83 * t + _flick_phase)), 14.0)
	var twitch_r: float = pow(maxf(0.0, sin(TAU * 0.97 * t + _flick_phase * 0.6)), 14.0)
	_tg[C_LAMB_EAR_L] = -0.38 * twitch_l
	_tg[C_LAMB_EAR_R] = 0.38 * twitch_r
	_tg[C_LAMB_PRESENCE] = 1.0


func _write_alert_targets() -> void:
	var t: float = _time
	_tg[C_NECK_PITCH] = ALERT_NECK_PITCH
	_tg[C_NECK_YAW] = 0.07 * sin(TAU * 1.7 * t)
	_tg[C_NECK_ROLL] = 0.02 * sin(TAU * 16.0 * t)
	_tg[C_NECK_Y] = 0.05
	_tg[C_NECK_Z] = 0.0
	_tg[C_TAIL_X] = 0.56 + 0.03 * sin(TAU * 14.0 * t)
	_tg[C_TAIL_Y] = 0.08 * sin(TAU * 9.0 * t)
	_tg[C_BODY_Y] = -0.012 + 0.008 * sin(TAU * 15.0 * t)
	_tg[C_BODY_ROLL] = 0.016 * sin(TAU * 18.0 * t)
	_tg[C_BODY_PITCH] = 0.012 * sin(TAU * 17.0 * t + 0.4)
	_tg[C_BREATH] = 1.0 + 0.012 * sin(TAU * 0.8 * t)
	_tg[C_EAR_L] = -0.28 + 0.10 * sin(TAU * 5.0 * t)
	_tg[C_EAR_R] = 0.28 - 0.10 * sin(TAU * 5.0 * t + 0.9)
	var shiver: float = 0.015 * sin(TAU * 17.0 * t)
	_tg[C_LEG_FL] = shiver
	_tg[C_LEG_FR] = -shiver
	_tg[C_LEG_BL] = -shiver
	_tg[C_LEG_BR] = shiver
	_tg[C_LAMB_HOP] = 0.0
	_tg[C_LAMB_ROLL] = 0.012 * sin(TAU * 19.0 * t)
	_tg[C_LAMB_BOB] = 0.0
	_tg[C_LAMB_BREATH] = 1.0 + 0.015 * sin(TAU * 0.9 * t)
	_tg[C_LAMB_NECK_PITCH] = -0.26
	_tg[C_LAMB_NECK_YAW] = 0.05 * sin(TAU * 1.3 * t)
	_tg[C_LAMB_LEG_FL] = 0.0
	_tg[C_LAMB_LEG_FR] = 0.0
	_tg[C_LAMB_LEG_BL] = 0.0
	_tg[C_LAMB_LEG_BR] = 0.0
	_tg[C_LAMB_EAR_L] = -0.24
	_tg[C_LAMB_EAR_R] = 0.24
	_tg[C_LAMB_PRESENCE] = 1.0


func _write_walk_targets(moving: bool, speed_ratio: float, step: float) -> void:
	var t: float = _time
	var stride_scale: float = lerpf(0.9, 1.25, speed_ratio) if moving else 0.75
	_stride_phase = fposmod(_stride_phase + step * TAU * WALK_HZ * stride_scale, TAU)
	var swing: float = sin(_stride_phase)
	var bounce: float = absf(cos(_stride_phase))
	_tg[C_LEG_FL] = WALK_LEG_SWING * swing
	_tg[C_LEG_BR] = WALK_LEG_SWING * swing
	_tg[C_LEG_FR] = -WALK_LEG_SWING * swing
	_tg[C_LEG_BL] = -WALK_LEG_SWING * swing
	_tg[C_BODY_Y] = 0.032 * bounce - 0.016
	_tg[C_BODY_ROLL] = 0.055 * sin(_stride_phase + 0.6)
	_tg[C_BODY_PITCH] = 0.03 * sin(_stride_phase * 2.0)
	_tg[C_BREATH] = 1.0 + 0.010 * sin(TAU * 0.5 * t)
	_tg[C_NECK_PITCH] = -0.10 + 0.05 * sin(_stride_phase * 2.0 + 0.4)
	_tg[C_NECK_YAW] = 0.05 * sin(TAU * 0.25 * t)
	_tg[C_NECK_ROLL] = 0.03 * sin(_stride_phase + 0.2)
	_tg[C_NECK_Y] = 0.035 + 0.012 * bounce
	_tg[C_NECK_Z] = -0.01
	_tg[C_TAIL_X] = 0.30 + 0.13 * sin(_stride_phase * 2.0 + 0.7)
	_tg[C_TAIL_Y] = 0.22 * sin(_stride_phase + 0.3)
	_tg[C_EAR_L] = -0.10 + 0.06 * sin(_stride_phase * 2.0)
	_tg[C_EAR_R] = 0.10 - 0.06 * sin(_stride_phase * 2.0 + 0.5)
	var lamb_phase: float = _stride_phase + PI * 0.9
	var lamb_swing: float = sin(lamb_phase)
	_tg[C_LAMB_HOP] = 0.0
	_tg[C_LAMB_ROLL] = 0.05 * sin(_stride_phase + 0.4)
	_tg[C_LAMB_BOB] = 0.030 * bounce - 0.010
	_tg[C_LAMB_BREATH] = 1.0 + 0.012 * sin(TAU * 0.7 * t)
	_tg[C_LAMB_NECK_PITCH] = -0.06 + 0.06 * sin(_stride_phase * 2.0 + 0.3)
	_tg[C_LAMB_NECK_YAW] = 0.06 * sin(lamb_phase)
	_tg[C_LAMB_LEG_FL] = 0.42 * lamb_swing
	_tg[C_LAMB_LEG_BR] = 0.42 * lamb_swing
	_tg[C_LAMB_LEG_FR] = -0.42 * lamb_swing
	_tg[C_LAMB_LEG_BL] = -0.42 * lamb_swing
	_tg[C_LAMB_EAR_L] = -0.12 + 0.08 * bounce
	_tg[C_LAMB_EAR_R] = 0.12 - 0.08 * bounce
	_tg[C_LAMB_PRESENCE] = 1.0


func _write_flee_targets(step: float) -> void:
	var t: float = _time
	_stride_phase = fposmod(_stride_phase + step * TAU * FLEE_HZ, TAU)
	var swing: float = sin(_stride_phase)
	var bounce: float = absf(cos(_stride_phase))
	_tg[C_LEG_FL] = FLEE_LEG_SWING * swing
	_tg[C_LEG_BR] = FLEE_LEG_SWING * swing
	_tg[C_LEG_FR] = -FLEE_LEG_SWING * swing
	_tg[C_LEG_BL] = -FLEE_LEG_SWING * swing
	_tg[C_BODY_Y] = 0.055 * bounce - 0.020
	_tg[C_BODY_ROLL] = 0.06 * sin(_stride_phase + 0.5)
	_tg[C_BODY_PITCH] = 0.13 + 0.04 * sin(_stride_phase * 2.0)
	_tg[C_BREATH] = 1.0 + 0.02 * sin(TAU * 1.2 * t)
	_tg[C_NECK_PITCH] = -0.36 + 0.06 * sin(_stride_phase * 2.0 + 0.3)
	_tg[C_NECK_YAW] = 0.05 * sin(TAU * 1.4 * t)
	_tg[C_NECK_ROLL] = 0.04 * sin(_stride_phase + 0.2)
	_tg[C_NECK_Y] = 0.06 + 0.015 * bounce
	_tg[C_NECK_Z] = -0.02
	_tg[C_TAIL_X] = 0.62 + 0.12 * sin(_stride_phase * 2.0 + 0.7)
	_tg[C_TAIL_Y] = 0.16 * sin(_stride_phase + 0.3)
	_tg[C_EAR_L] = -0.34 - 0.06 * sin(_stride_phase * 2.0)
	_tg[C_EAR_R] = 0.34 + 0.06 * sin(_stride_phase * 2.0 + 0.5)
	var lamb_phase: float = _stride_phase + PI * 0.85
	var lamb_swing: float = sin(lamb_phase)
	_tg[C_LAMB_HOP] = 0.07 * bounce
	_tg[C_LAMB_ROLL] = 0.06 * sin(_stride_phase + 0.4)
	_tg[C_LAMB_BOB] = 0.040 * bounce - 0.010
	_tg[C_LAMB_BREATH] = 1.0 + 0.02 * sin(TAU * 1.2 * t)
	_tg[C_LAMB_NECK_PITCH] = -0.24 + 0.06 * sin(_stride_phase * 2.0 + 0.3)
	_tg[C_LAMB_NECK_YAW] = 0.06 * sin(lamb_phase)
	_tg[C_LAMB_LEG_FL] = 0.70 * lamb_swing
	_tg[C_LAMB_LEG_BR] = 0.70 * lamb_swing
	_tg[C_LAMB_LEG_FR] = -0.70 * lamb_swing
	_tg[C_LAMB_LEG_BL] = -0.70 * lamb_swing
	_tg[C_LAMB_EAR_L] = -0.28
	_tg[C_LAMB_EAR_R] = 0.28
	_tg[C_LAMB_PRESENCE] = 1.0


func _write_carried_targets() -> void:
	var t: float = _time
	var sway: float = sin(TAU * 1.5 * t)
	_tg[C_EWE_ROLL] = -0.95 + 0.055 * sway
	_tg[C_EWE_PITCH] = 0.16 + 0.045 * sin(TAU * 1.5 * t + 1.1)
	_tg[C_EWE_YAW] = 0.06 * sin(TAU * 0.75 * t)
	_tg[C_EWE_Y] = 0.06 + 0.022 * sin(TAU * 3.0 * t)
	_tg[C_NECK_PITCH] = 0.55 + 0.08 * sin(TAU * 1.5 * t + 0.5)
	_tg[C_NECK_YAW] = 0.28 + 0.06 * sin(TAU * 1.0 * t)
	_tg[C_NECK_ROLL] = 0.15
	_tg[C_NECK_Y] = 0.0
	_tg[C_NECK_Z] = 0.0
	_tg[C_LEG_FL] = 0.75 + 0.20 * sin(TAU * 1.5 * t + 0.2)
	_tg[C_LEG_FR] = 0.55 + 0.20 * sin(TAU * 1.5 * t + 0.6)
	_tg[C_LEG_BL] = -0.70 + 0.20 * sin(TAU * 1.5 * t + 0.9)
	_tg[C_LEG_BR] = -0.50 + 0.20 * sin(TAU * 1.5 * t + 1.3)
	_tg[C_TAIL_X] = -0.35 + 0.15 * sin(TAU * 1.5 * t)
	_tg[C_TAIL_Y] = 0.20 * sin(TAU * 0.9 * t)
	_tg[C_BODY_Y] = 0.0
	_tg[C_BODY_ROLL] = 0.0
	_tg[C_BODY_PITCH] = 0.0
	_tg[C_BREATH] = 1.0 + 0.012 * sin(TAU * 0.5 * t)
	_tg[C_EAR_L] = 0.32 + 0.06 * sin(TAU * 1.5 * t)
	_tg[C_EAR_R] = -0.32 - 0.06 * sin(TAU * 1.5 * t + 0.5)
	# The lamb tucks away out of sight while the ewe is carried.
	_tg[C_LAMB_PRESENCE] = 0.0


func _restore_channels() -> void:
	for index: int in range(CHANNEL_COUNT):
		_ch[index] = 0.0
	_ch[C_BREATH] = 1.0
	_ch[C_LAMB_BREATH] = 1.0
	_ch[C_LAMB_PRESENCE] = 0.0


func _restore_targets() -> void:
	for index: int in range(CHANNEL_COUNT):
		_tg[index] = 0.0
	_tg[C_BREATH] = 1.0
	_tg[C_LAMB_BREATH] = 1.0
	_tg[C_LAMB_PRESENCE] = 0.0


func _apply_pose() -> void:
	_ewe.position = Vector3(_ewe_base_pos.x, _ewe_base_pos.y + _ch[C_EWE_Y], _ewe_base_pos.z)
	_ewe.rotation = Vector3(_ch[C_EWE_PITCH], _ch[C_EWE_YAW], _ch[C_EWE_ROLL])
	_ewe_body.position = Vector3(_ewe_body_base_pos.x, _ewe_body_base_pos.y + _ch[C_BODY_Y], _ewe_body_base_pos.z)
	_ewe_body.rotation = Vector3(_ch[C_BODY_PITCH], 0.0, _ch[C_BODY_ROLL])
	var breath: float = _ch[C_BREATH]
	_ewe_body.scale = _ewe_body_base_scale * Vector3(breath, 1.0 + (breath - 1.0) * 0.8, breath)
	_neck.position = Vector3(_neck_base_pos.x, _neck_base_pos.y + _ch[C_NECK_Y], _neck_base_pos.z + _ch[C_NECK_Z])
	_neck.rotation = Vector3(_ch[C_NECK_PITCH], _ch[C_NECK_YAW], _ch[C_NECK_ROLL])
	_tail.rotation = Vector3(_ch[C_TAIL_X], _ch[C_TAIL_Y], 0.0)
	_leg_fl.rotation = Vector3(_ch[C_LEG_FL], 0.0, 0.0)
	_leg_fr.rotation = Vector3(_ch[C_LEG_FR], 0.0, 0.0)
	_leg_bl.rotation = Vector3(_ch[C_LEG_BL], 0.0, 0.0)
	_leg_br.rotation = Vector3(_ch[C_LEG_BR], 0.0, 0.0)
	if _ear_l != null:
		_ear_l.rotation = Vector3(0.0, 0.0, _ch[C_EAR_L])
	if _ear_r != null:
		_ear_r.rotation = Vector3(0.0, 0.0, _ch[C_EAR_R])
	if _lamb_valid():
		var presence: float = maxf(_ch[C_LAMB_PRESENCE], 0.0)
		_lamb.visible = presence > LAMB_HIDE_VISIBLE_EPSILON
		_lamb.scale = _lamb_base_scale * maxf(presence, 0.001)
		_lamb.position = Vector3(_lamb_base_pos.x, _lamb_base_pos.y + _ch[C_LAMB_HOP], _lamb_base_pos.z)
		_lamb.rotation = Vector3(0.0, 0.0, _ch[C_LAMB_ROLL])
		_lamb_body.position = Vector3(_lamb_body_base_pos.x, _lamb_body_base_pos.y + _ch[C_LAMB_BOB], _lamb_body_base_pos.z)
		var lamb_breath: float = _ch[C_LAMB_BREATH]
		_lamb_body.scale = _lamb_body_base_scale * Vector3(lamb_breath, 1.0 + (lamb_breath - 1.0) * 0.8, lamb_breath)
		_lamb_neck.position = _lamb_neck_base_pos
		_lamb_neck.rotation = Vector3(_ch[C_LAMB_NECK_PITCH], _ch[C_LAMB_NECK_YAW], 0.0)
		_lamb_leg_fl.rotation = Vector3(_ch[C_LAMB_LEG_FL], 0.0, 0.0)
		_lamb_leg_fr.rotation = Vector3(_ch[C_LAMB_LEG_FR], 0.0, 0.0)
		_lamb_leg_bl.rotation = Vector3(_ch[C_LAMB_LEG_BL], 0.0, 0.0)
		_lamb_leg_br.rotation = Vector3(_ch[C_LAMB_LEG_BR], 0.0, 0.0)
		if _lamb_ear_l != null:
			_lamb_ear_l.rotation = Vector3(0.0, 0.0, _ch[C_LAMB_EAR_L])
		if _lamb_ear_r != null:
			_lamb_ear_r.rotation = Vector3(0.0, 0.0, _ch[C_LAMB_EAR_R])


func _lamb_valid() -> bool:
	return (
		_lamb != null and is_instance_valid(_lamb)
		and _lamb_body != null and is_instance_valid(_lamb_body)
		and _lamb_neck != null and is_instance_valid(_lamb_neck)
		and _lamb_leg_fl != null and is_instance_valid(_lamb_leg_fl)
		and _lamb_leg_fr != null and is_instance_valid(_lamb_leg_fr)
		and _lamb_leg_bl != null and is_instance_valid(_lamb_leg_bl)
		and _lamb_leg_br != null and is_instance_valid(_lamb_leg_br)
	)


func _refs_valid() -> bool:
	return (
		_ewe != null and is_instance_valid(_ewe)
		and _ewe_body != null and is_instance_valid(_ewe_body)
		and _neck != null and is_instance_valid(_neck)
		and _tail != null and is_instance_valid(_tail)
		and _leg_fl != null and is_instance_valid(_leg_fl)
		and _leg_fr != null and is_instance_valid(_leg_fr)
		and _leg_bl != null and is_instance_valid(_leg_bl)
		and _leg_br != null and is_instance_valid(_leg_br)
	)


func _unbind_refs() -> void:
	_ewe = null
	_ewe_body = null
	_neck = null
	_tail = null
	_leg_fl = null
	_leg_fr = null
	_leg_bl = null
	_leg_br = null
	_lamb = null
	_lamb_body = null
	_lamb_neck = null
	_lamb_leg_fl = null
	_lamb_leg_fr = null
	_lamb_leg_bl = null
	_lamb_leg_br = null
	_ear_l = null
	_ear_r = null
	_lamb_ear_l = null
	_lamb_ear_r = null


## Authored pivot transforms are recorded once in node metadata so re-binding
## the same model with a fresh animator never captures a posed transform.
static func _authored_position(pivot: Node3D) -> Vector3:
	if pivot.has_meta(META_BASE_POSITION):
		var stored: Variant = pivot.get_meta(META_BASE_POSITION)
		if stored is Vector3:
			return stored as Vector3
	pivot.set_meta(META_BASE_POSITION, pivot.position)
	return pivot.position


static func _authored_scale(pivot: Node3D) -> Vector3:
	if pivot.has_meta(META_BASE_SCALE):
		var stored: Variant = pivot.get_meta(META_BASE_SCALE)
		if stored is Vector3:
			return stored as Vector3
	pivot.set_meta(META_BASE_SCALE, pivot.scale)
	return pivot.scale
