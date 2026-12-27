class_name WildAnimalAnimator
extends RefCounted
## Deterministic procedural pose driver for wild deer and boar models.
##
## Pure presentation: mutates only the cached pivots (`body`, `head`, four
## `leg_*` groups and optional `tail`) under the visual root it was bound to.
## It never touches entity transforms, health, orders or world state.
##
## Modes (kind-aware):
## - Deer: `graze` (head lowered peck + look-around, gentle sway, ear/tail
##   flick), `walk` (diagonal FL+RR / FR+RL gait), `alert` (head high, tense),
##   `flee` (fast bounding run, head forward), `return`, `attack`, `carcass`.
## - Boar: `graze`/`idle`/`snuffle` (rooting head, small sway), `walk` (stocky
##   gait), `alert` (tusks forward, tense shake), `charge` (fast heavy gait,
##   lowered head, forward lean), `attack` (short lunge/tusk swing pulse),
##   `return` (calmer walk), `carcass`.
## - `carried`, `carcass`, `dead` and unknown modes settle to the authored rest
##   pose with no leg gait.
##
## Locomotion phase advances only while the node actually moves (`moving` and
## a positive speed ratio), scaled by the speed ratio. Every channel is blended
## exponentially so mode changes never snap. Seed value offsets phase/time.

const KIND_DEER: StringName = &"deer"
const KIND_BOAR: StringName = &"boar"

const MODE_GRAZE: StringName = &"graze"
const MODE_WALK: StringName = &"walk"
const MODE_ALERT: StringName = &"alert"
const MODE_FLEE: StringName = &"flee"
const MODE_CHARGE: StringName = &"charge"
const MODE_ATTACK: StringName = &"attack"
const MODE_RETURN: StringName = &"return"
const MODE_CARRIED: StringName = &"carried"
const MODE_CARCASS: StringName = &"carcass"

## Blend rate (1/s) applied to every pose channel each advance.
const POSE_RATE: float = 13.0
const ATTACK_DURATION: float = 0.42
const ATTACK_CYCLE: float = 1.4
const HIT_DURATION: float = 0.24
const GRAZE_CYCLE: float = 9.0
const MIN_EFFECTIVE_RATIO: float = 0.25
const MAX_SPEED_RATIO: float = 2.5
const TURN_BLEND_RATE: float = 8.0

# Cadence (cycles/s at speed ratio 1) and leg amplitudes per kind/mode.
const DEER_WALK_HZ: float = 1.45
const DEER_FAST_HZ: float = 1.9
const DEER_WALK_SWING: float = 0.48
const DEER_FLEE_SWING: float = 0.95
const BOAR_WALK_HZ: float = 1.15
const BOAR_FAST_HZ: float = 1.55
const BOAR_WALK_SWING: float = 0.34
const BOAR_CHARGE_SWING: float = 0.62

const META_BASE_POSITION: StringName = &"wild_animal_base_position"
const META_BASE_ROTATION: StringName = &"wild_animal_base_rotation"

# Pivot alias names (lower-case) accepted by bind().
const ALIASES_LEG_FL: Array[String] = ["leg_fl", "legfl", "quadlegfl"]
const ALIASES_LEG_FR: Array[String] = ["leg_fr", "legfr", "quadlegfr"]
const ALIASES_LEG_RL: Array[String] = ["leg_rl", "legbl", "leg_bl", "quadlegrl"]
const ALIASES_LEG_RR: Array[String] = ["leg_rr", "legbr", "leg_br", "quadlegrr"]
const ALIASES_HEAD: Array[String] = ["head", "headpivot", "neckpivot"]
const ALIASES_BODY: Array[String] = ["body", "bodypivot"]
const ALIASES_TAIL: Array[String] = ["tail", "tailpivot"]

# Pose channel indices into the current/target PackedFloat32Array buffers.
const C_BODY_Y: int = 0
const C_BODY_Z: int = 1
const C_BODY_PITCH: int = 2
const C_BODY_ROLL: int = 3
const C_BODY_YAW: int = 4
const C_HEAD_PITCH: int = 5
const C_HEAD_YAW: int = 6
const C_HEAD_ROLL: int = 7
const C_HEAD_Y: int = 8
const C_TAIL_X: int = 9
const C_TAIL_Y: int = 10
const C_LEG_FL: int = 11
const C_LEG_FR: int = 12
const C_LEG_RL: int = 13
const C_LEG_RR: int = 14
const CHANNEL_COUNT: int = 15

var _bound: bool = false
var _kind: StringName = KIND_DEER
var _mode: StringName = MODE_GRAZE
var _seed: int = 0
var _time: float = 0.0
var _cycle_offset: float = 0.0
var _flick_phase: float = 0.0
var _stride_offset: float = 0.0
var _stride_phase: float = 0.0
var _attack_timer: float = 0.0
var _attack_mode_clock: float = 0.0
var _hit_timer: float = 0.0
var _last_moving: bool = false
var _last_speed_ratio: float = 0.0
var _attack_env: float = 0.0
var _hit_env: float = 0.0
var _turn_lean: float = 0.0
var _last_yaw_delta: float = 0.0

# Cached pivot references (set once in bind; tail is optional).
var _body: Node3D = null
var _head: Node3D = null
var _tail: Node3D = null
var _leg_fl: Node3D = null
var _leg_fr: Node3D = null
var _leg_rl: Node3D = null
var _leg_rr: Node3D = null

var _body_base_pos: Vector3 = Vector3.ZERO
var _body_base_rot: Vector3 = Vector3.ZERO
var _head_base_pos: Vector3 = Vector3.ZERO
var _head_base_rot: Vector3 = Vector3.ZERO
var _tail_base_pos: Vector3 = Vector3.ZERO
var _tail_base_rot: Vector3 = Vector3.ZERO
var _leg_base_pos: Array[Vector3] = []
var _leg_base_rot: Array[Vector3] = []

var _ch: PackedFloat32Array = PackedFloat32Array()
var _tg: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	_ch.resize(CHANNEL_COUNT)
	_tg.resize(CHANNEL_COUNT)
	_restore_channels()


## Caches the `body`, `head`, four `leg_*` pivots (and optional `tail`) under
## [param visual_root], resets them to the authored pose and chooses deer/boar
## behaviour from [param kind] (inferred from the model name when empty).
func bind(visual_root: Node3D, seed_value: int, kind: StringName = &"") -> bool:
	if visual_root == null or not is_instance_valid(visual_root):
		return false
	var resolved_kind: StringName = _resolve_kind(kind, visual_root)
	if resolved_kind == &"":
		unbind()
		return false
	var body: Node3D = _find_pivot(visual_root, ALIASES_BODY)
	var head: Node3D = _find_pivot(visual_root, ALIASES_HEAD)
	var leg_fl: Node3D = _find_pivot(visual_root, ALIASES_LEG_FL)
	var leg_fr: Node3D = _find_pivot(visual_root, ALIASES_LEG_FR)
	var leg_rl: Node3D = _find_pivot(visual_root, ALIASES_LEG_RL)
	var leg_rr: Node3D = _find_pivot(visual_root, ALIASES_LEG_RR)
	if body == null or head == null or leg_fl == null or leg_fr == null or leg_rl == null or leg_rr == null:
		unbind()
		return false
	_body = body
	_head = head
	_tail = _find_pivot(visual_root, ALIASES_TAIL)
	_leg_fl = leg_fl
	_leg_fr = leg_fr
	_leg_rl = leg_rl
	_leg_rr = leg_rr
	_kind = resolved_kind
	_body_base_pos = _authored_position(_body)
	_body_base_rot = _authored_rotation(_body)
	_head_base_pos = _authored_position(_head)
	_head_base_rot = _authored_rotation(_head)
	_leg_base_pos = []
	_leg_base_rot = []
	for leg: Node3D in [_leg_fl, _leg_fr, _leg_rl, _leg_rr]:
		_leg_base_pos.append(_authored_position(leg))
		_leg_base_rot.append(_authored_rotation(leg))
	_tail_base_pos = _authored_position(_tail) if _tail != null else Vector3.ZERO
	_tail_base_rot = _authored_rotation(_tail) if _tail != null else Vector3.ZERO
	_bound = true
	_seed = seed_value
	var seed_unit: float = fposmod(float(abs(seed_value)) * 0.6180339887, 1.0)
	_cycle_offset = seed_unit * GRAZE_CYCLE * 0.35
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


func get_kind() -> StringName:
	return _kind


func get_mode() -> StringName:
	return _mode


## Snaps every cached pivot back to its authored transform and clears all pose
## channels and timers (mode returns to the default graze).
func reset_pose() -> void:
	_restore_channels()
	_time = 0.0
	_stride_phase = _stride_offset
	_attack_timer = 0.0
	_attack_mode_clock = 0.0
	_hit_timer = 0.0
	_attack_env = 0.0
	_hit_env = 0.0
	_turn_lean = 0.0
	_last_yaw_delta = 0.0
	_last_moving = false
	_last_speed_ratio = 0.0
	_mode = MODE_GRAZE
	if not _bound or not _refs_valid():
		return
	_apply_pose()


## Restarts the short lunge / tusk-swing pulse (called from an attack counter
## jump or directly by tests/controllers).
func trigger_attack() -> void:
	_attack_timer = ATTACK_DURATION


## Restarts the brief flinch reaction (optional; boar/deer damage feedback).
func trigger_hit() -> void:
	_hit_timer = HIT_DURATION


## Test/diagnostics helper: current smoothed pose channels and pivot state.
func get_pivot_snapshot() -> Dictionary:
	return {
		"mode": _mode,
		"kind": _kind,
		"stride_phase": _stride_phase,
		"stride_phase_offset": _stride_offset,
		"speed_ratio": _last_speed_ratio,
		"moving": _last_moving,
		"attack": _attack_env,
		"hit": _hit_env,
		"turn_lean": _turn_lean,
		"yaw_delta": _last_yaw_delta,
		"body_y": _ch[C_BODY_Y],
		"body_z": _ch[C_BODY_Z],
		"body_pitch": _ch[C_BODY_PITCH],
		"body_roll": _ch[C_BODY_ROLL],
		"body_yaw": _ch[C_BODY_YAW],
		"head_pitch": _ch[C_HEAD_PITCH],
		"head_yaw": _ch[C_HEAD_YAW],
		"head_roll": _ch[C_HEAD_ROLL],
		"head_y": _ch[C_HEAD_Y],
		"tail_x": _ch[C_TAIL_X],
		"tail_y": _ch[C_TAIL_Y],
		"leg_fl": _ch[C_LEG_FL],
		"leg_fr": _ch[C_LEG_FR],
		"leg_rl": _ch[C_LEG_RL],
		"leg_rr": _ch[C_LEG_RR],
	}


## Advances the bound pivots by [param delta] toward [param mode]. [param moving]
## and [param speed_ratio] drive only the locomotion stride: when not moving (or
## ratio 0) phase stops and legs settle to the standing pose. [param yaw_delta]
## (wrapped heading change this tick) adds a bounded lean into turns while
## moving, so the model follows gameplay yaw without fighting it. Invalid/
## negative deltas and non-finite speeds are ignored safely.
func advance(
	delta: float,
	mode: StringName,
	moving: bool = false,
	speed_ratio: float = 0.0,
	yaw_delta: float = 0.0
) -> void:
	var next_mode: StringName = mode if mode != &"" else MODE_GRAZE
	var previous_mode: StringName = _mode
	_mode = next_mode
	if not _bound or not _refs_valid():
		return
	var step: float = delta if is_finite(delta) and delta > 0.0 else 0.0
	if step <= 0.0:
		return
	var ratio: float = clampf(speed_ratio, 0.0, MAX_SPEED_RATIO) if is_finite(speed_ratio) else 0.0
	var turn: float = clampf(yaw_delta, -0.5, 0.5) if is_finite(yaw_delta) else 0.0
	_last_moving = moving
	_last_speed_ratio = ratio
	_last_yaw_delta = turn
	_turn_lean += (turn - _turn_lean) * (1.0 - exp(-TURN_BLEND_RATE * step))
	_time += step
	_advance_timers(step, previous_mode)
	_attack_env = _current_attack_envelope()
	_hit_env = _current_hit_envelope()
	_write_targets(next_mode, moving, ratio, step)
	var alpha: float = 1.0 - exp(-POSE_RATE * step)
	for index: int in range(CHANNEL_COUNT):
		_ch[index] = _ch[index] + (_tg[index] - _ch[index]) * alpha
	_apply_pose()


func _advance_timers(step: float, previous_mode: StringName) -> void:
	_attack_timer = maxf(_attack_timer - step, 0.0)
	_hit_timer = maxf(_hit_timer - step, 0.0)
	if _mode == MODE_ATTACK:
		if previous_mode != MODE_ATTACK:
			_attack_mode_clock = 0.0
			if _attack_timer <= 0.0:
				trigger_attack()
		_attack_mode_clock += step
		if _attack_mode_clock >= ATTACK_CYCLE:
			_attack_mode_clock = fposmod(_attack_mode_clock, ATTACK_CYCLE)
			if _attack_timer <= 0.0:
				trigger_attack()
	else:
		_attack_mode_clock = 0.0


func _attack_phase() -> float:
	if _attack_timer <= 0.0:
		return 0.0
	return clampf(1.0 - _attack_timer / ATTACK_DURATION, 0.0, 1.0)


func _current_attack_envelope() -> float:
	var phase: float = _attack_phase()
	if phase <= 0.0:
		return 0.0
	return sin(PI * phase)


func _current_hit_envelope() -> float:
	if _hit_timer <= 0.0:
		return 0.0
	var phase: float = clampf(1.0 - _hit_timer / HIT_DURATION, 0.0, 1.0)
	return sin(PI * phase)


func _write_targets(mode: StringName, moving: bool, ratio: float, step: float) -> void:
	_restore_targets()
	if not _is_dynamic_mode(mode):
		# Carried, carcass, dead and unknown modes rest at authored transforms.
		return
	if _kind == KIND_BOAR:
		_write_boar_targets(mode, moving, ratio, step)
	else:
		_write_deer_targets(mode, moving, ratio, step)
	if moving and absf(_turn_lean) > 0.0001:
		_tg[C_BODY_ROLL] += clampf(_turn_lean * 3.0, -0.35, 0.35)
		_tg[C_BODY_YAW] += clampf(_turn_lean * 1.5, -0.2, 0.2)
	_add_attack_and_hit_offsets()


static func _is_dynamic_mode(mode: StringName) -> bool:
	return (
		mode == MODE_GRAZE or mode == &"idle" or mode == &"snuffle" or mode == &"root"
		or mode == MODE_WALK or mode == MODE_ALERT or mode == MODE_FLEE
		or mode == MODE_CHARGE or mode == MODE_ATTACK or mode == MODE_RETURN
	)


func _write_deer_targets(
	mode: StringName, moving: bool, ratio: float, step: float
) -> void:
	var t: float = _time
	match mode:
		MODE_GRAZE, &"idle", &"snuffle", &"root":
			_write_deer_graze(t)
		MODE_WALK:
			_tg[C_HEAD_PITCH] = 0.04 + 0.04 * sin(TAU * 0.8 * t)
			_tg[C_HEAD_Y] = 0.02
			_tg[C_BODY_PITCH] = 0.02
			_tg[C_TAIL_X] = -0.06
			_add_gait_targets(false, moving, ratio, step)
		MODE_RETURN:
			_tg[C_HEAD_PITCH] = 0.10 + 0.03 * sin(TAU * 0.7 * t)
			_tg[C_HEAD_Y] = 0.015
			_tg[C_BODY_PITCH] = 0.03
			_tg[C_TAIL_X] = -0.04
			_add_gait_targets(false, moving, ratio * 0.85, step)
			_tg[C_LEG_FL] *= 0.88
			_tg[C_LEG_FR] *= 0.88
			_tg[C_LEG_RL] *= 0.88
			_tg[C_LEG_RR] *= 0.88
		MODE_ALERT:
			_write_deer_alert(t)
		MODE_FLEE:
			_write_deer_flee(t, moving, ratio, step)
		MODE_ATTACK:
			_tg[C_HEAD_PITCH] = 0.28 + 0.04 * sin(TAU * 3.0 * t)
			_tg[C_BODY_PITCH] = 0.06
			_tg[C_BODY_ROLL] = 0.02 * sin(TAU * 12.0 * t)
			_tg[C_LEG_FL] = -0.08
			_tg[C_LEG_FR] = -0.08
			_tg[C_LEG_RL] = 0.07
			_tg[C_LEG_RR] = 0.07
			_tg[C_TAIL_X] = -0.18
		_:
			pass


func _write_deer_graze(t: float) -> void:
	var c: float = fposmod(t + _cycle_offset, GRAZE_CYCLE)
	var look_blend: float = smoothstep(4.0, 4.8, c) * (1.0 - smoothstep(6.0, 6.9, c))
	var graze_w: float = 1.0 - look_blend
	var nibble: float = (sin(TAU * 2.1 * t) + 0.35 * sin(TAU * 4.2 * t + 0.8)) / 1.35
	var look_t: float = clampf((c - 4.8) / 1.8, 0.0, 1.0)
	var ear_flick: float = pow(maxf(0.0, sin(TAU * 0.43 * t + _flick_phase)), 16.0)
	var tail_flick: float = pow(maxf(0.0, sin(TAU * 0.37 * t + _flick_phase * 1.3)), 18.0)
	_tg[C_HEAD_PITCH] = lerpf(-0.24 + 0.035 * sin(TAU * 0.42 * t), 0.86 + 0.075 * nibble, graze_w)
	_tg[C_HEAD_YAW] = 0.34 * sin(TAU * look_t) * look_blend + 0.05 * sin(TAU * 0.23 * t) * graze_w
	_tg[C_HEAD_ROLL] = 0.06 * sin(TAU * 0.55 * t) + 0.10 * ear_flick * graze_w
	_tg[C_HEAD_Y] = lerpf(0.035, -0.10, graze_w) + 0.012 * nibble * graze_w
	_tg[C_BODY_Y] = -0.018 * graze_w + 0.006 * nibble * graze_w + 0.004 * sin(TAU * 0.16 * t)
	_tg[C_BODY_PITCH] = 0.045 * graze_w + 0.015 * sin(TAU * 0.19 * t + 0.8)
	_tg[C_BODY_ROLL] = 0.024 * sin(TAU * 0.22 * t) + 0.018 * sin(TAU * 0.5 * t) * look_blend
	_tg[C_BODY_YAW] = 0.012 * sin(TAU * 0.18 * t)
	_tg[C_TAIL_X] = -0.10 * graze_w + 0.05 * sin(TAU * 0.5 * t) - 0.25 * tail_flick
	_tg[C_TAIL_Y] = 0.28 * sin(TAU * 0.48 * t + 0.6) + 0.70 * tail_flick


func _write_deer_alert(t: float) -> void:
	var shiver: float = sin(TAU * 16.0 * t)
	_tg[C_HEAD_PITCH] = -0.28 + 0.03 * sin(TAU * 4.5 * t)
	_tg[C_HEAD_YAW] = 0.09 * sin(TAU * 1.4 * t)
	_tg[C_HEAD_ROLL] = 0.02 * sin(TAU * 15.0 * t)
	_tg[C_HEAD_Y] = 0.04
	_tg[C_BODY_Y] = 0.018 + 0.006 * shiver
	_tg[C_BODY_PITCH] = -0.055
	_tg[C_BODY_ROLL] = 0.014 * shiver
	_tg[C_BODY_YAW] = 0.022 * sin(TAU * 2.8 * t)
	_tg[C_TAIL_X] = 0.22 + 0.04 * sin(TAU * 8.0 * t)
	_tg[C_TAIL_Y] = 0.10 * sin(TAU * 7.0 * t)
	_tg[C_LEG_FL] = -0.04 + 0.012 * shiver
	_tg[C_LEG_FR] = -0.04 - 0.012 * shiver
	_tg[C_LEG_RL] = 0.05 - 0.012 * shiver
	_tg[C_LEG_RR] = 0.05 + 0.012 * shiver


func _write_deer_flee(t: float, moving: bool, ratio: float, step: float) -> void:
	_tg[C_HEAD_PITCH] = 0.16 + 0.05 * sin(_stride_phase * 2.0 + 0.3)
	_tg[C_HEAD_Y] = 0.03
	_tg[C_BODY_PITCH] = 0.13
	_tg[C_TAIL_X] = 0.18
	_add_gait_targets(true, moving, ratio, step)
	_tg[C_HEAD_PITCH] += 0.05 * absf(sin(_stride_phase))
	_tg[C_BODY_PITCH] += 0.04 * absf(sin(_stride_phase + 0.4))
	_tg[C_TAIL_X] += 0.10 * sin(_stride_phase * 2.0)


func _write_boar_targets(
	mode: StringName, moving: bool, ratio: float, step: float
) -> void:
	var t: float = _time
	match mode:
		MODE_GRAZE, &"idle", &"snuffle", &"root":
			_write_boar_idle(t)
		MODE_WALK:
			_tg[C_HEAD_PITCH] = 0.14 + 0.04 * sin(TAU * 0.8 * t)
			_tg[C_BODY_PITCH] = 0.025
			_add_gait_targets(false, moving, ratio, step)
		MODE_RETURN:
			_tg[C_HEAD_PITCH] = 0.16 + 0.03 * sin(TAU * 0.7 * t)
			_tg[C_BODY_PITCH] = 0.03
			_add_gait_targets(false, moving, ratio * 0.85, step)
			_tg[C_LEG_FL] *= 0.88
			_tg[C_LEG_FR] *= 0.88
			_tg[C_LEG_RL] *= 0.88
			_tg[C_LEG_RR] *= 0.88
		MODE_ALERT:
			_write_boar_alert(t)
		MODE_CHARGE, MODE_FLEE:
			_write_boar_charge(t, moving, ratio, step)
		MODE_ATTACK:
			_write_boar_attack(t)
		_:
			pass


func _write_boar_idle(t: float) -> void:
	var root_bob: float = (sin(TAU * 1.25 * t) + 0.35 * sin(TAU * 2.9 * t + 0.7)) / 1.35
	var tail_flick: float = pow(maxf(0.0, sin(TAU * 0.41 * t + _flick_phase)), 18.0)
	_tg[C_HEAD_PITCH] = 0.34 + 0.10 * root_bob
	_tg[C_HEAD_YAW] = 0.10 * sin(TAU * 0.48 * t + _flick_phase)
	_tg[C_HEAD_ROLL] = 0.05 * sin(TAU * 0.55 * t) + 0.06 * pow(maxf(0.0, sin(TAU * 0.6 * t + _flick_phase)), 14.0)
	_tg[C_HEAD_Y] = -0.02 + 0.012 * root_bob
	_tg[C_BODY_Y] = -0.012 + 0.006 * root_bob + 0.004 * sin(TAU * 0.17 * t)
	_tg[C_BODY_PITCH] = 0.025 + 0.012 * sin(TAU * 0.21 * t)
	_tg[C_BODY_ROLL] = 0.028 * sin(TAU * 0.24 * t)
	_tg[C_BODY_YAW] = 0.012 * sin(TAU * 0.19 * t)
	_tg[C_TAIL_X] = 0.05 * sin(TAU * 0.6 * t) - 0.25 * tail_flick
	_tg[C_TAIL_Y] = 0.25 * sin(TAU * 0.5 * t + 0.4) + 0.70 * tail_flick


func _write_boar_alert(t: float) -> void:
	var shake: float = sin(TAU * 17.0 * t)
	_tg[C_HEAD_PITCH] = 0.30 + 0.035 * sin(TAU * 4.0 * t)
	_tg[C_HEAD_YAW] = 0.05 * sin(TAU * 1.5 * t)
	_tg[C_HEAD_ROLL] = 0.018 * sin(TAU * 16.0 * t)
	_tg[C_HEAD_Y] = -0.02
	_tg[C_BODY_Y] = 0.008 * shake
	_tg[C_BODY_PITCH] = 0.07
	_tg[C_BODY_ROLL] = 0.024 * shake
	_tg[C_BODY_YAW] = 0.02 * sin(TAU * 3.2 * t)
	_tg[C_TAIL_X] = -0.20 + 0.04 * sin(TAU * 9.0 * t)
	_tg[C_TAIL_Y] = 0.12 * sin(TAU * 8.0 * t)
	_tg[C_LEG_FR] = 0.06 + 0.10 * maxf(0.0, sin(TAU * 3.5 * t))
	_tg[C_LEG_FL] = -0.06
	_tg[C_LEG_RL] = 0.05
	_tg[C_LEG_RR] = -0.05


func _write_boar_charge(
	t: float, moving: bool, ratio: float, step: float
) -> void:
	var shake: float = sin(TAU * 17.0 * t)
	_tg[C_HEAD_PITCH] = 0.44 + 0.04 * sin(TAU * 1.2 * t)
	_tg[C_HEAD_Y] = -0.03
	_tg[C_HEAD_ROLL] = 0.015 * shake
	_tg[C_BODY_PITCH] = 0.17
	_tg[C_BODY_ROLL] = 0.022 * shake
	_tg[C_TAIL_X] = -0.24
	_add_gait_targets(true, moving, ratio, step)
	_tg[C_HEAD_PITCH] += 0.06 * absf(sin(_stride_phase))
	_tg[C_BODY_PITCH] += 0.05 * absf(sin(_stride_phase + 0.35))
	_tg[C_BODY_Y] += 0.010 * shake


func _write_boar_attack(t: float) -> void:
	var shake: float = sin(TAU * 15.0 * t)
	_tg[C_HEAD_PITCH] = 0.34 + 0.03 * sin(TAU * 2.4 * t)
	_tg[C_HEAD_Y] = -0.015
	_tg[C_BODY_PITCH] = 0.10
	_tg[C_BODY_ROLL] = 0.020 * shake
	_tg[C_BODY_Y] = 0.010 * shake
	_tg[C_TAIL_X] = -0.16
	_tg[C_LEG_FL] = -0.08
	_tg[C_LEG_FR] = -0.08
	_tg[C_LEG_RL] = 0.07
	_tg[C_LEG_RR] = 0.07


func _add_gait_targets(fast: bool, moving: bool, ratio: float, step: float) -> void:
	if not moving or ratio <= 0.0:
		return
	var effective: float = clampf(maxf(ratio, MIN_EFFECTIVE_RATIO), MIN_EFFECTIVE_RATIO, MAX_SPEED_RATIO)
	var walk_hz: float = BOAR_WALK_HZ if _kind == KIND_BOAR else DEER_WALK_HZ
	var fast_hz: float = BOAR_FAST_HZ if _kind == KIND_BOAR else DEER_FAST_HZ
	var walk_swing: float = BOAR_WALK_SWING if _kind == KIND_BOAR else DEER_WALK_SWING
	var fast_swing: float = BOAR_CHARGE_SWING if _kind == KIND_BOAR else DEER_FLEE_SWING
	var cadence: float = fast_hz if fast else walk_hz
	_stride_phase = fposmod(_stride_phase + step * TAU * cadence * effective, TAU)
	var swing: float = sin(_stride_phase)
	var bounce: float = absf(cos(_stride_phase))
	var amp_scale: float = clampf(0.72 + 0.28 * effective, 0.72, 1.12)
	var swing_amp: float = (fast_swing if fast else walk_swing) * amp_scale
	# Diagonal pairs: FL+RR move together, FR+RL in exact opposition.
	_tg[C_LEG_FL] += swing_amp * swing
	_tg[C_LEG_RR] += swing_amp * swing
	_tg[C_LEG_FR] -= swing_amp * swing
	_tg[C_LEG_RL] -= swing_amp * swing
	var bob_amp: float = 0.062 if fast else 0.030
	var bob_base: float = 0.030 if fast else 0.014
	_tg[C_BODY_Y] += bob_amp * bounce - bob_base
	_tg[C_BODY_PITCH] += (0.045 if fast else 0.020) * sin(_stride_phase * 2.0)
	_tg[C_BODY_ROLL] += (0.085 if fast else 0.048) * sin(_stride_phase + 0.6)
	_tg[C_BODY_YAW] += 0.020 * sin(_stride_phase)
	_tg[C_HEAD_Y] += 0.010 * bounce
	_tg[C_HEAD_ROLL] += 0.025 * sin(_stride_phase + 0.3)
	_tg[C_TAIL_Y] += 0.12 * sin(_stride_phase + 0.3)


func _add_attack_and_hit_offsets() -> void:
	if _kind == KIND_BOAR:
		_add_boar_attack_offsets()
	else:
		_add_deer_attack_offsets()
	if _hit_env <= 0.0001:
		return
	var h: float = _hit_env
	if _kind == KIND_BOAR:
		_tg[C_BODY_PITCH] -= 0.09 * h
		_tg[C_BODY_ROLL] += 0.08 * h
		_tg[C_BODY_Y] += 0.015 * h
		_tg[C_HEAD_PITCH] -= 0.18 * h
		_tg[C_HEAD_ROLL] -= 0.10 * h
		_tg[C_LEG_FL] += 0.05 * h
		_tg[C_LEG_RL] -= 0.04 * h
	else:
		_tg[C_BODY_PITCH] -= 0.08 * h
		_tg[C_BODY_ROLL] += 0.05 * h
		_tg[C_BODY_Y] += 0.020 * h
		_tg[C_HEAD_PITCH] -= 0.24 * h
		_tg[C_HEAD_ROLL] += 0.10 * h
		_tg[C_LEG_FL] += 0.04 * h
		_tg[C_LEG_RL] -= 0.03 * h


func _add_boar_attack_offsets() -> void:
	if _attack_env <= 0.0001:
		return
	var e: float = _attack_env
	var phase: float = _attack_phase()
	_tg[C_BODY_Z] += 0.18 * e
	_tg[C_BODY_PITCH] += 0.22 * e
	_tg[C_BODY_Y] += 0.020 * e
	_tg[C_HEAD_PITCH] += 0.38 * e
	_tg[C_HEAD_YAW] += 0.24 * sin(TAU * phase) * e
	_tg[C_HEAD_ROLL] += 0.16 * sin(TAU * phase + 0.5) * e
	_tg[C_LEG_FL] -= 0.22 * e
	_tg[C_LEG_FR] -= 0.22 * e
	_tg[C_LEG_RL] += 0.06 * e
	_tg[C_LEG_RR] += 0.06 * e
	_tg[C_TAIL_X] -= 0.18 * e


func _add_deer_attack_offsets() -> void:
	if _attack_env <= 0.0001:
		return
	var e: float = _attack_env
	var phase: float = _attack_phase()
	_tg[C_BODY_Z] += 0.12 * e
	_tg[C_BODY_PITCH] += 0.14 * e
	_tg[C_HEAD_PITCH] += (0.25 + 0.25 * e) * e
	_tg[C_HEAD_YAW] += 0.10 * sin(TAU * phase) * e
	_tg[C_HEAD_ROLL] += 0.06 * sin(TAU * phase + 0.4) * e
	_tg[C_LEG_FL] -= 0.18 * e
	_tg[C_LEG_FR] -= 0.18 * e
	_tg[C_TAIL_X] -= 0.12 * e


func _restore_channels() -> void:
	for index: int in range(CHANNEL_COUNT):
		_ch[index] = 0.0


func _restore_targets() -> void:
	for index: int in range(CHANNEL_COUNT):
		_tg[index] = 0.0


func _apply_pose() -> void:
	_body.position = _body_base_pos + Vector3(0.0, _ch[C_BODY_Y], _ch[C_BODY_Z])
	_body.rotation = _body_base_rot + Vector3(_ch[C_BODY_PITCH], _ch[C_BODY_YAW], _ch[C_BODY_ROLL])
	_head.position = _head_base_pos + Vector3(0.0, _ch[C_HEAD_Y], 0.0)
	_head.rotation = _head_base_rot + Vector3(_ch[C_HEAD_PITCH], _ch[C_HEAD_YAW], _ch[C_HEAD_ROLL])
	if _tail != null:
		_tail.position = _tail_base_pos
		_tail.rotation = _tail_base_rot + Vector3(_ch[C_TAIL_X], _ch[C_TAIL_Y], 0.0)
	var legs: Array[Node3D] = [_leg_fl, _leg_fr, _leg_rl, _leg_rr]
	var leg_channels: Array[int] = [C_LEG_FL, C_LEG_FR, C_LEG_RL, C_LEG_RR]
	for index: int in range(4):
		var leg: Node3D = legs[index]
		leg.position = _leg_base_pos[index]
		leg.rotation = _leg_base_rot[index] + Vector3(_ch[leg_channels[index]], 0.0, 0.0)


func _refs_valid() -> bool:
	return (
		_body != null and is_instance_valid(_body)
		and _head != null and is_instance_valid(_head)
		and _leg_fl != null and is_instance_valid(_leg_fl)
		and _leg_fr != null and is_instance_valid(_leg_fr)
		and _leg_rl != null and is_instance_valid(_leg_rl)
		and _leg_rr != null and is_instance_valid(_leg_rr)
		and (_tail == null or is_instance_valid(_tail))
	)


func _unbind_refs() -> void:
	_body = null
	_head = null
	_tail = null
	_leg_fl = null
	_leg_fr = null
	_leg_rl = null
	_leg_rr = null


static func _resolve_kind(kind: StringName, visual_root: Node3D) -> StringName:
	if kind == KIND_DEER or kind == KIND_BOAR:
		return kind
	var label: String = String(visual_root.name).to_lower()
	var parent: Node = visual_root.get_parent()
	if parent is Node3D:
		label += " " + String(parent.name).to_lower()
	if parent != null and parent.has_method("get_resource_kind"):
		var raw: Variant = parent.call("get_resource_kind")
		var kind_text: String = String(raw).to_lower()
		if kind_text == "deer" or kind_text == "boar":
			return StringName(kind_text)
	if label.contains("boar"):
		return KIND_BOAR
	if label.contains("deer"):
		return KIND_DEER
	return &""


static func _find_pivot(visual_root: Node3D, aliases: Array[String]) -> Node3D:
	var stack: Array[Node] = []
	for child: Node in visual_root.get_children():
		stack.append(child)
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Node3D and aliases.has(String(node.name).to_lower()):
			return node as Node3D
		for child: Node in node.get_children():
			stack.append(child)
	return null


static func _authored_position(pivot: Node3D) -> Vector3:
	if pivot.has_meta(META_BASE_POSITION):
		var stored: Variant = pivot.get_meta(META_BASE_POSITION)
		if stored is Vector3:
			return stored as Vector3
	pivot.set_meta(META_BASE_POSITION, pivot.position)
	return pivot.position


static func _authored_rotation(pivot: Node3D) -> Vector3:
	if pivot.has_meta(META_BASE_ROTATION):
		var stored: Variant = pivot.get_meta(META_BASE_ROTATION)
		if stored is Vector3:
			return stored as Vector3
	pivot.set_meta(META_BASE_ROTATION, pivot.rotation)
	return pivot.rotation
