class_name ProceduralAnimator
extends Node
## Presentation-only procedural animation driver for primitive low-poly models.
##
## Drives a [Node3D] `VisualRoot` and optional named limb nodes (ArmL/ArmLeft,
## ArmR/ArmRight, LegL/LegLeft, LegR/LegRight, weapon/tool, head) with
## deterministic time-accumulated offsets. It never writes host entity
## transforms, health, orders or gameplay state. VisualRoot yaw is preserved so
## gameplay-owned facing code keeps working unchanged. `advance(delta)` is
## deterministic; `_process` auto-drive is opt-in via [method set_auto_process].
enum Mode { IDLE, MOVE, GATHER, BUILD, ATTACK, DEAD }
signal mode_changed(mode: int)
signal attack_triggered()
signal hit_triggered()
signal death_triggered()
signal spawn_pop_triggered()
const LIMB_SLOTS: Array[StringName] = [
	&"arm_l", &"arm_r", &"leg_l", &"leg_r", &"tool", &"head",
	&"quad_fl", &"quad_fr", &"quad_rl", &"quad_rr", &"rider_l", &"rider_r",
	&"wrist_l", &"wrist_r",
]
const SLOT_ARM_L: int = 0
const SLOT_ARM_R: int = 1
const SLOT_LEG_L: int = 2
const SLOT_LEG_R: int = 3
const SLOT_TOOL: int = 4
const SLOT_HEAD: int = 5
const SLOT_QUAD_FL: int = 6
const SLOT_QUAD_FR: int = 7
const SLOT_QUAD_RL: int = 8
const SLOT_QUAD_RR: int = 9
const SLOT_RIDER_L: int = 10
const SLOT_RIDER_R: int = 11
const SLOT_WRIST_L: int = 12
const SLOT_WRIST_R: int = 13
const SLOT_COUNT: int = 14
const SLOT_INDEX: Dictionary = {
	&"arm_l": 0, &"arm_r": 1, &"leg_l": 2, &"leg_r": 3, &"tool": 4, &"head": 5,
	&"quad_fl": 6, &"quad_fr": 7, &"quad_rl": 8, &"quad_rr": 9,
	&"rider_l": 10, &"rider_r": 11, &"wrist_l": 12, &"wrist_r": 13,
}
const MODE_NAMES: Dictionary = {
	Mode.IDLE: &"idle", Mode.MOVE: &"move", Mode.GATHER: &"gather",
	Mode.BUILD: &"build", Mode.ATTACK: &"attack", Mode.DEAD: &"dead",
}
const TOOL_TOKENS: Array[String] = [
	"sword", "dagger", "hammer", "axe", "pick", "staff", "tool", "weapon", "bow", "spear", "mace",
]

const BREATH_RATE: float = 2.4
const BREATH_AMPLITUDE: float = 0.012
const MOVE_STRIDE_RATE: float = 7.2
const ATTACK_CYCLE: float = 0.75
const ATTACK_ONESHOT_DURATION: float = 0.45
const HIT_DURATION: float = 0.25
const POP_DURATION: float = 0.30
const POP_AMPLITUDE: float = 0.14
const DEATH_FALL_DURATION: float = 0.55
const DEATH_SETTLE_DURATION: float = 0.35
const FALL_ANGLE: float = 1.40
const FACING_MAX_TURN_RATE: float = 5.0


class Limb:
	extends RefCounted
	var node: Node3D
	var slot: StringName = &""
	var slot_index: int = 0
	var base_pos: Vector3
	var base_rot: Vector3
	var base_basis: Basis
	var applied_rot: Vector3
	var base_scale: Vector3


@export var auto_process: bool = false

var _host_id: int = 0
var _visual_root: Node3D = null
var _root_base_pos: Vector3 = Vector3.ZERO
var _root_base_rot: Vector3 = Vector3.ZERO
var _root_base_scale: Vector3 = Vector3.ONE
var _limbs: Dictionary = {}
var _limb_list: Array[Limb] = []
var _mode: int = Mode.IDLE
var _mode_time: float = 0.0
var _stride_phase: float = 0.0
var _attack_timer: float = 0.0
var _hit_timer: float = 0.0
var _hit_pulse_count: int = 0
var _pop_timer: float = 0.0
var _scale_factor: float = 1.0
var _speed_scale: float = 1.0
var _idle_bob_scale: float = 1.0
var _build_root_motion_enabled: bool = true
var _hit_recoil_enabled: bool = true
var _spawn_pop_enabled: bool = true
var _displacement_gait_enabled: bool = false
var _gait: UnitGaitRules.Tracker = null
var _gait_quad: bool = false
var _phase_offset: float = 0.0
var _phase_sin: float = 0.0
## Idle fast-path cache: steady IDLE pose only depends on breathing for the
## root; limbs/stance/wrist offsets are static until mode/equipment changes.
var _idle_cache_valid: bool = false
var _idle_has_equipment: bool = false
var _idle_pos_base: Vector3 = Vector3.ZERO
var _idle_rot_base: Vector3 = Vector3.ZERO
var _idle_pos_amp: Vector3 = Vector3.ZERO
var _idle_rot_amp: Vector3 = Vector3.ZERO
var _stance_valid: bool = false
var _stance_has_equipment: bool = false
var _stance_two_handed: bool = false
var _stance_arm_l: Vector3 = Vector3.ZERO
var _stance_arm_r: Vector3 = Vector3.ZERO
var _stance_aim_l: Vector3 = Vector3.ZERO
var _stance_aim_r: Vector3 = Vector3.ZERO
var _stance_request_l: bool = false
var _stance_request_r: bool = false
var _sync_hook: Callable = Callable()
var _root_pos_offset: Vector3 = Vector3.ZERO
var _root_rot_offset: Vector3 = Vector3.ZERO
var _idle_off_cache: Array[Vector3] = []
var _idle_off_valid: bool = false
static var _attack_pose_cache: Dictionary = {}
static var _attack_pose_cache_count: int = 0
var _off: Array[Vector3] = []
var _limb_mask: int = 0
var _arm_l_base: Vector3 = Vector3.ZERO
var _arm_r_base: Vector3 = Vector3.ZERO
var _arm_l_basis: Basis = Basis.IDENTITY
var _arm_r_basis: Basis = Basis.IDENTITY
var _wc_valid_l: bool = false
var _wc_valid_r: bool = false
var _wc_arm_l: Vector3 = Vector3.ZERO
var _wc_arm_r: Vector3 = Vector3.ZERO
var _wc_dir_l: Vector3 = Vector3.ZERO
var _wc_dir_r: Vector3 = Vector3.ZERO
var _wc_rest_l: Vector3 = Vector3.ZERO
var _wc_rest_r: Vector3 = Vector3.ZERO
var _wc_out_l: Vector3 = Vector3.ZERO
var _wc_out_r: Vector3 = Vector3.ZERO
var _move_factors: Vector2 = Vector2(1.0, 1.0)
var _weapon_kind: StringName = &"generic"
var _offhand_kind: StringName = &"none"
var _tool_kind: StringName = &"generic"
var _worker_state: int = 0
var _work_phase: float = 0.0
var _facing_offset_y: float = 0.0
var _has_facing_target: bool = false
var _facing_target_yaw: float = 0.0
var _applied_facing_offset_y: float = 0.0
## Naval profile: hull stays level/steady (no fore-aft rocking/lunge) while
## sails, flags, oars and crew carry the motion and combat feedback.
var _ship_mode: bool = false
var _ship_pose: ProceduralShipPose = ProceduralShipPose.new()
var _blender: ProceduralPoseBlender = ProceduralPoseBlender.new()
var _weapon_aim_l: Vector3 = Vector3.ZERO
var _weapon_aim_r: Vector3 = Vector3.ZERO
var _weapon_aim_l_requested: bool = false
var _weapon_aim_r_requested: bool = false
var _wrist_rest_axis_l: Vector3 = Vector3.UP
var _wrist_rest_axis_r: Vector3 = Vector3.UP
var _wrist_axes_ready: bool = false
var _two_handed_weapon: bool = false
## Maximum wrist (hand anchor) counter-rotation angle from neutral. Keeps the
## solved wrist Euler representation away from the YXZ gimbal singularity so
## weapons stay smooth and never spin through an equivalent branch flip.
const MAX_WRIST_ANGLE: float = 1.55
const WRIST_MAX_RATE: float = 14.0
var _last_wrist_euler_l: Vector3 = Vector3.ZERO
var _last_wrist_euler_r: Vector3 = Vector3.ZERO
var _last_wrist_mode_l: int = -1
var _last_wrist_mode_r: int = -1
var _wrist_slew_budget: float = 0.0
var _wrist_extra_valid_l: bool = false
var _wrist_extra_valid_r: bool = false
var _wrist_extra_dir_l: Vector3 = Vector3.ZERO
var _wrist_extra_dir_r: Vector3 = Vector3.ZERO
var _wrist_extra_rest_l: Vector3 = Vector3.ZERO
var _wrist_extra_rest_r: Vector3 = Vector3.ZERO
var _wrist_extra_basis_l: Basis = Basis.IDENTITY
var _wrist_extra_basis_r: Basis = Basis.IDENTITY
func _init() -> void:
	_off.resize(SLOT_COUNT)
	_off.fill(Vector3.ZERO)
	_idle_off_cache.resize(SLOT_COUNT)
	_idle_off_cache.fill(Vector3.ZERO)
	_clear_offsets()
func _ready() -> void: set_process(auto_process)
func _process(delta: float) -> void: advance(delta)

## Enables or disables frame-driven playback. Manual [method advance] calls
## remain available either way.
func set_auto_process(enabled: bool) -> void:
	auto_process = enabled
	set_process(enabled)


## Binds this animator to [param host] and its VisualRoot. [param visual_root]
## may be null to auto-resolve via `host.get_visual_root()` or a child named
## "VisualRoot". Missing nodes are safe: pose state still evolves, nothing is
## written. Re-configuring restores the previously bound nodes first.
## [param base_scale_override] (non-zero) replaces the VisualRoot scale captured
## as the pose base; buildings pass their finished scale so an animator attached
## to a squashed construction site never bakes that squash in.
func configure(host: Node, visual_root: Node3D = null, base_scale_override: Vector3 = Vector3.ZERO) -> void:
	restore_base_pose()
	_host_id = host.get_instance_id() if host != null and is_instance_valid(host) else 0
	var resolved: Node3D = visual_root
	if resolved == null or not is_instance_valid(resolved):
		resolved = _resolve_visual_root(host)
	_visual_root = resolved
	_idle_off_valid = false
	_limbs.clear()
	_limb_list.clear()
	_limb_mask = 0
	_arm_l_base = Vector3.ZERO
	_arm_r_base = Vector3.ZERO
	_arm_l_basis = Basis.IDENTITY
	_arm_r_basis = Basis.IDENTITY
	_ship_pose.clear()
	_gait = UnitGaitRules.Tracker.new() if _displacement_gait_enabled else null
	if _visual_root != null:
		_root_base_pos = _visual_root.position
		_root_base_rot = _visual_root.rotation
		_root_base_scale = _visual_root.scale
		if base_scale_override.x > 0.0 and base_scale_override.y > 0.0 and base_scale_override.z > 0.0:
			_root_base_scale = base_scale_override
		_discover_limbs(_visual_root)
		_gait_quad = _limbs.has(&"quad_fl") or _limbs.has(&"quad_fr") \
			or _limbs.has(&"quad_rl") or _limbs.has(&"quad_rr")
		_stance_valid = false
		_refresh_wrist_rest_axes()
		for raw_limb: Variant in _limbs.values():
			var limb_ref: Limb = raw_limb as Limb
			_limb_list.append(limb_ref)
			_limb_mask |= 1 << limb_ref.slot_index
		var arm_l_limb: Limb = _limbs.get(&"arm_l") as Limb
		if arm_l_limb != null:
			_arm_l_base = arm_l_limb.base_rot
			_arm_l_basis = arm_l_limb.base_basis
		var arm_r_limb: Limb = _limbs.get(&"arm_r") as Limb
		if arm_r_limb != null:
			_arm_r_base = arm_r_limb.base_rot
			_arm_r_basis = arm_r_limb.base_basis
		if _ship_mode:
			_ship_pose.discover(_visual_root)
	reset()


static func _resolve_visual_root(host: Node) -> Node3D:
	if host == null or not is_instance_valid(host):
		return null
	if host.has_method("get_visual_root"):
		var candidate: Variant = host.call("get_visual_root")
		if candidate is Node3D and is_instance_valid(candidate):
			return candidate as Node3D
	var child: Node = host.get_node_or_null("VisualRoot")
	if child is Node3D and is_instance_valid(child):
		return child as Node3D
	return null
func _discover_limbs(parent: Node) -> void:
	ProceduralAnimatorPoses.discover_limbs(parent, _limbs)


## Enables the naval ship presentation profile (hull steady; sails/oars/flags
## and crew animate). Call before [method configure] to discover ship pivots.
func set_ship_mode(enabled: bool) -> void:
	_ship_mode = enabled
	_ship_pose.clear()
	if _ship_mode and _visual_root != null and is_instance_valid(_visual_root):
		_ship_pose.discover(_visual_root)
	_apply_pose()
func is_ship_mode() -> bool:
	return _ship_mode

func get_ship_part_counts() -> Dictionary:
	return _ship_pose.get_part_counts()


## Maps a node name to an animation slot. Case-insensitive and tolerant of the
## naming variants used by hero scenes and PlaceholderModelFactory.
static func slot_for_node_name(node_name: String) -> StringName:
	return ProceduralAnimatorPoses.slot_for_node_name(node_name)


## Switches animation mode. Mode-local time resets so the new pose starts from
## its clean base; entering IDLE/DEAD clears pending one-shot overlays.
func set_mode(mode: int) -> void:
	if mode < Mode.IDLE or mode > Mode.DEAD or mode == _mode:
		return
	_capture_pose_for_transition()
	_mode = mode
	_mode_time = 0.0
	# Stride phase persists across modes so stopping/restarting (or interrupting
	# a walk with an attack/worker action) never snaps the legs to phase zero.
	if mode == Mode.IDLE or mode == Mode.DEAD:
		_attack_timer = 0.0
		_hit_timer = 0.0
	mode_changed.emit(mode)
	_apply_pose()
func get_mode() -> int:
	return _mode
func get_mode_name() -> StringName:
	return MODE_NAMES.get(_mode, &"idle") as StringName


## Advances all animation clocks by [param delta] and writes the resulting pose.
## Deterministic: identical call sequences produce identical transforms.
func advance(delta: float) -> void:
	var step: float = maxf(delta, 0.0)
	if _sync_hook.is_valid():
		_sync_hook.call()
	# Steady-idle fast path: only the breathing oscillator moves. Keeps the
	# exact same pose math as _apply_pose(true) without per-tick state checks.
	if _mode == Mode.IDLE and not _ship_mode and _idle_cache_valid \
			and _attack_timer <= 0.0 and _hit_timer <= 0.0 and _pop_timer <= 0.0 \
			and not _blender._pending and not _blender._active \
			and not _has_facing_target and _facing_offset_y == 0.0 \
			and _applied_facing_offset_y == 0.0 and _scale_factor == 1.0 \
			and (_gait == null or (_gait.speed == 0.0 and _gait._window_time == 0.0)) \
			and _visual_root != null and _visual_root.scale == _root_base_scale:
		_mode_time += step
		var idle_breathe: float = sin(_mode_time * BREATH_RATE + _phase_offset) - _phase_sin
		_root_pos_offset = _idle_pos_base + _idle_pos_amp * idle_breathe
		_root_rot_offset = _idle_rot_base + _idle_rot_amp * idle_breathe
		ProceduralPoseWriter.apply_idle_root(
			_visual_root, _root_base_pos, _root_base_rot, _root_pos_offset, _root_rot_offset
		)
		return
	# Idle blend fast path: the steady idle limb targets are cached by the pure
	# idle pass, so an in-flight blend only breathes the root and blends limbs.
	if _mode == Mode.IDLE and not _ship_mode and _idle_off_valid \
			and _attack_timer <= 0.0 and _hit_timer <= 0.0 and _pop_timer <= 0.0 \
			and not _has_facing_target and _facing_offset_y == 0.0 \
			and _applied_facing_offset_y == 0.0 and _scale_factor == 1.0 \
			and _blender._active and not _blender._pending \
			and (_gait == null or (_gait.speed == 0.0 and _gait._window_time == 0.0)) \
			and _visual_root != null and _visual_root.scale == _root_base_scale:
		_mode_time += step
		var blend_breathe: float = sin(_mode_time * BREATH_RATE + _phase_offset) - _phase_sin
		_root_pos_offset = _idle_pos_base + _idle_pos_amp * blend_breathe
		_root_rot_offset = _idle_rot_base + _idle_rot_amp * blend_breathe
		for slot_index: int in range(SLOT_COUNT):
			_off[slot_index] = _idle_off_cache[slot_index]
		_blender.advance(step)
		_blender.apply(self)
		_idle_cache_valid = not _blender._active and not _blender._pending
		_apply_transforms()
		return
	_mode_time += step
	var worker_mode: bool = _mode == Mode.GATHER or _mode == Mode.BUILD
	var stride_mode: bool = _mode == Mode.MOVE or (worker_mode and WorkerWorkAnimator.state_uses_stride(_worker_state))
	if _gait != null:
		if stride_mode or _gait.speed != 0.0 or _gait._window_time != 0.0 or not _gait.has_last:
			_gait.tick_cached(step, _gait_quad, stride_mode)
		if stride_mode:
			_stride_phase = fmod(_stride_phase + _gait.phase_delta, TAU)
	elif stride_mode:
		var speed: float = clampf(_speed_scale, 0.1, 2.5)
		_stride_phase = fmod(_stride_phase + step * MOVE_STRIDE_RATE * speed, TAU)
	if worker_mode and WorkerWorkAnimator.is_work_state(_worker_state):
		var period: float = WorkerWorkAnimator.cycle_period(_worker_state, _tool_kind)
		if period > 0.0:
			_work_phase = fposmod(_work_phase + step / period, 1.0)
	if _attack_timer > 0.0:
		_attack_timer = maxf(_attack_timer - step, 0.0)
	if _hit_timer > 0.0:
		_hit_timer = maxf(_hit_timer - step, 0.0)
	if _pop_timer > 0.0:
		_pop_timer = maxf(_pop_timer - step, 0.0)
	if _has_facing_target or not is_zero_approx(_facing_offset_y):
		ProceduralAnimatorPoses.advance_facing_offset(self, step)
	if _blender.is_transitioning():
		_blender.advance(step)
	_wrist_slew_budget = step * WRIST_MAX_RATE
	_apply_pose(true)
	_wrist_slew_budget = 0.0
## One-shot attack swing overlay (windup, lunge, recover). Ignored while dead.
func trigger_attack() -> void:
	if _mode == Mode.DEAD:
		return
	if _mode == Mode.ATTACK or _attack_timer > 0.0:
		_capture_pose_for_transition()
	if _mode == Mode.ATTACK:
		_mode_time = 0.0
	else:
		_attack_timer = ATTACK_ONESHOT_DURATION
	attack_triggered.emit()
	_apply_pose()


## Short recoil overlay. Ignored while dead or disabled (buildings): full no-op.
func trigger_hit() -> void:
	if _mode == Mode.DEAD or not _hit_recoil_enabled:
		return
	if _hit_timer > 0.0:
		_capture_pose_for_transition()
	_hit_timer = HIT_DURATION
	_hit_pulse_count += 1
	hit_triggered.emit()
	_apply_pose()


## Starts the topple-and-settle death sequence.
func trigger_death() -> void:
	if _mode == Mode.DEAD:
		return
	set_mode(Mode.DEAD)
	death_triggered.emit()


## One-shot scale pop (units only; no-op while disabled, e.g. for buildings).
func trigger_spawn_pop() -> void:
	if not _spawn_pop_enabled: return
	_pop_timer = POP_DURATION
	spawn_pop_triggered.emit()
	_apply_pose()


## Returns to idle at time zero with base transforms restored.
func reset() -> void:
	_idle_cache_valid = false
	_idle_off_valid = false
	_blender.clear()
	_last_wrist_euler_l = Vector3.ZERO
	_last_wrist_euler_r = Vector3.ZERO
	_last_wrist_mode_l = -1
	_last_wrist_mode_r = -1
	_wc_valid_l = false
	_wc_valid_r = false
	var changed: bool = _mode != Mode.IDLE
	if _gait != null:
		_gait.reset_host(get_parent())
	_mode = Mode.IDLE
	_mode_time = 0.0
	_stride_phase = 0.0
	_attack_timer = 0.0
	_hit_timer = 0.0
	_pop_timer = 0.0
	_scale_factor = 1.0
	_worker_state = WorkerWorkAnimator.State.NONE
	_work_phase = 0.0
	_facing_offset_y = 0.0
	_has_facing_target = false
	_facing_target_yaw = 0.0
	_clear_offsets()
	if _ship_mode:
		_ship_pose.restore()
	_apply_transforms()
	if changed:
		mode_changed.emit(Mode.IDLE)


## Writes recorded base transforms back to VisualRoot/limbs (preserving yaw).
func restore_base_pose() -> void:
	_idle_cache_valid = false
	_idle_off_valid = false
	_blender.clear()
	_last_wrist_euler_l = Vector3.ZERO
	_last_wrist_euler_r = Vector3.ZERO
	_last_wrist_mode_l = -1
	_last_wrist_mode_r = -1
	_wc_valid_l = false
	_wc_valid_r = false
	_clear_offsets()
	if _visual_root != null and is_instance_valid(_visual_root):
		var yaw: float = _visual_root.rotation.y - _applied_facing_offset_y
		_visual_root.position = _root_base_pos
		_visual_root.rotation = Vector3(_root_base_rot.x, yaw, _root_base_rot.z)
		_visual_root.scale = _root_base_scale
	_applied_facing_offset_y = 0.0
	for slot: StringName in _limbs.keys():
		var limb: Limb = _limbs.get(slot) as Limb
		if limb != null and limb.node != null and is_instance_valid(limb.node):
			limb.node.position = limb.base_pos
			limb.node.rotation = limb.base_rot
			limb.node.scale = limb.base_scale
			limb.applied_rot = limb.base_rot
	_ship_pose.restore()
func set_sync_hook(hook: Callable) -> void:
	_sync_hook = hook
func clear_sync_hook() -> void:
	_sync_hook = Callable()
func set_speed_scale(scale: float) -> void:
	_speed_scale = clampf(scale, 0.0, 2.5)

func get_speed_scale() -> float:
	return _speed_scale

func set_scale_factor(factor: float) -> void:
	_scale_factor = maxf(factor, 0.01)
	_apply_pose()

func get_scale_factor() -> float:
	return _scale_factor

## Buildings pass false so their idle pose is perfectly static.
func set_idle_bob_enabled(enabled: bool) -> void:
	_idle_bob_scale = 1.0 if enabled else 0.0
	_idle_off_valid = false
	_apply_pose()

## Buildings pass false so an unfinished construction site never bobs or rocks
## while it is in BUILD mode (workers keep their hammering root motion).
func set_build_root_motion_enabled(enabled: bool) -> void:
	_build_root_motion_enabled = enabled
	_apply_pose()


## Buildings pass false so damage never plays the hit recoil pose (root shift,
## tilt, limb flinch). Disabled: trigger_hit is a no-op, in-flight recoil cancels.
func set_hit_recoil_enabled(enabled: bool) -> void:
	_hit_recoil_enabled = enabled
	if not enabled:
		_hit_timer = 0.0
	_apply_pose()
func is_hit_recoil_enabled() -> bool:
	return _hit_recoil_enabled

## Buildings pass false: completion swaps to the finished model with no pop.
func set_spawn_pop_enabled(enabled: bool) -> void:
	_spawn_pop_enabled = enabled
	if not enabled: _pop_timer = 0.0
	_apply_pose()
func is_spawn_pop_enabled() -> bool:
	return _spawn_pop_enabled


## Opt-in displacement-driven walk gait: stride phase follows real host movement
## and fades out at idle/blocked. Disabled keeps the legacy constant stride.
func set_displacement_gait_enabled(enabled: bool) -> void:
	if _displacement_gait_enabled == enabled:
		return
	_displacement_gait_enabled = enabled
	_gait = UnitGaitRules.Tracker.new() if enabled else null
	if _gait != null:
		_gait.reset_host(get_parent())
	_apply_pose()

func is_displacement_gait_enabled() -> bool:
	return _displacement_gait_enabled

## Smoothed walk speed ratio (0 when idle/blocked); 0 without gait tracking.
func get_gait_speed_ratio() -> float:
	return _gait.speed_ratio if _gait != null else 0.0

func get_stride_phase() -> float:
	return _stride_phase


# --- Equipment kind state (weapon / offhand / worker tool) -------------------
## Sets the weapon kind that selects the ATTACK pose family. &"" or &"generic"
## keeps the legacy single swing used by dummy models without equipment.
func set_weapon_kind(kind: StringName) -> void:
	var normalized: StringName = _normalize_kind(kind, &"generic")
	if normalized != _weapon_kind:
		_capture_pose_for_transition()
		_idle_off_valid = false
	_weapon_kind = normalized
	_stance_valid = false
	_move_factors = ProceduralAnimatorPoses.move_swing_factors(_weapon_kind, _offhand_kind, _tool_kind)
	_apply_pose()

func get_weapon_kind() -> StringName:
	return _weapon_kind
## Sets the offhand kind (&"none" / &"shield" / &"book" / &"banner"). Shield,
## book and banner keep the left arm braced instead of swinging wildly.
func set_offhand_kind(kind: StringName) -> void:
	var normalized: StringName = _normalize_kind(kind, &"none")
	if normalized != _offhand_kind:
		_capture_pose_for_transition()
		_idle_off_valid = false
	_offhand_kind = normalized
	_stance_valid = false
	_move_factors = ProceduralAnimatorPoses.move_swing_factors(_weapon_kind, _offhand_kind, _tool_kind)
	_apply_pose()

func get_offhand_kind() -> StringName:
	return _offhand_kind
## Sets the worker tool kind that selects GATHER / BUILD poses. &"" or
## &"generic" keeps the legacy poses. On tool-bearer models rigged with
## [HandAttachmentRig], the held tool node is switched in sync when it is
## applied.
func set_tool_kind(kind: StringName) -> void:
	var normalized: StringName = _normalize_kind(kind, &"generic")
	if normalized != _tool_kind:
		_capture_pose_for_transition()
		_idle_off_valid = false
	_tool_kind = normalized
	_stance_valid = false
	_move_factors = ProceduralAnimatorPoses.move_swing_factors(_weapon_kind, _offhand_kind, _tool_kind)
	var rig_model: Node3D = _resolve_rig_model()
	if rig_model != null and bool(HandAttachmentRig.get_rig_info(rig_model).get("tool_bearer", false)):
		HandAttachmentRig.set_tool_kind(rig_model, _tool_kind)
		_refresh_wrist_rest_axes()
	_apply_pose()
func get_tool_kind() -> StringName:
	return _tool_kind


## Selects the live worker work sub-state used by GATHER / BUILD poses while
## the mode enum stays GATHER or BUILD. Entering a work state starts its cycle
## at the ready pose (or a caller-supplied first-strike alignment).
func set_worker_work_state(state: int, first_strike_delay: float = -1.0) -> void:
	if state == _worker_state:
		return
	_capture_pose_for_transition()
	_worker_state = state
	_work_phase = WorkerWorkAnimator.initial_phase(state, first_strike_delay)
	_apply_pose()

## Restarts the active work cycle from its ready pose (new target / fresh
## assignment) without changing the sub-state.
func restart_worker_work_cycle(first_strike_delay: float = -1.0) -> void:
	_capture_pose_for_transition()
	_work_phase = WorkerWorkAnimator.initial_phase(_worker_state, first_strike_delay)
	_apply_pose()

func get_worker_work_state() -> int:
	return _worker_state
func get_work_phase() -> float:
	return _work_phase


## Presentation-only facing assist: turns VisualRoot toward a world-space yaw
## while working (leaving the host entity's gameplay yaw untouched). Cleared
## with [method clear_work_facing_target] so the local yaw relaxes to base.
func set_work_facing_target(world_yaw: float) -> void:
	if not is_finite(world_yaw):
		return
	_has_facing_target = true
	_facing_target_yaw = world_yaw

func clear_work_facing_target() -> void:
	_has_facing_target = false
func get_facing_yaw_offset() -> float:
	return _facing_offset_y

func has_work_facing_target() -> bool:
	return _has_facing_target


## Snaps a strike-synced work cycle to its impact pose (called when the world
## reports a harvest strike for this worker's target). Presentation only.
func notify_worker_strike() -> void:
	if not WorkerWorkAnimator.is_strike_synced(_worker_state):
		return
	_capture_pose_for_transition()
	_work_phase = WorkerWorkAnimator.impact_phase(_worker_state)
	_apply_pose()
static func _normalize_kind(kind: StringName, fallback: StringName) -> StringName:
	return ProceduralAnimatorPoses.normalize_kind(kind, fallback)
func _resolve_rig_model() -> Node3D:
	return ProceduralAnimatorPoses.resolve_rig_model(_visual_root)

# --- Public getters (tests, HUD/debug, integration) -------------------------

func get_host() -> Node:
	if _host_id == 0 or not is_instance_id_valid(_host_id):
		return null
	var host: Object = instance_from_id(_host_id)
	return host as Node if host is Node else null
func get_visual_root() -> Node3D:
	return _visual_root if _visual_root != null and is_instance_valid(_visual_root) else null
func has_visual_root() -> bool:
	return get_visual_root() != null

## Authored rest rotation (radians) of [param slot]'s bound pivot, or zero when
## that limb is absent. Used by weapon stance helpers to author absolute targets.
func get_limb_base_rotation(slot: StringName) -> Vector3:
	var limb: Limb = _limbs.get(slot) as Limb
	if limb == null:
		return Vector3.ZERO
	return limb.base_rot


func get_limb_slots() -> Array[StringName]:
	var slots: Array[StringName] = []
	for slot: StringName in _limbs.keys():
		var limb: Limb = _limbs[slot] as Limb
		if limb != null and limb.node != null and is_instance_valid(limb.node):
			slots.append(slot)
	return slots

func get_root_position_offset() -> Vector3:
	return _root_pos_offset
func get_root_rotation_offset() -> Vector3:
	return _root_rot_offset
func get_limb_rotation_offset(slot: StringName) -> Vector3:
	var idx: int = int(SLOT_INDEX.get(slot, -1))
	return _off[idx] if idx >= 0 else Vector3.ZERO

## Convenience: &"root" returns root position offset, other slots limb rotation.
func get_pose_offset(slot: StringName = &"root") -> Vector3:
	if slot == &"root":
		return _root_pos_offset
	return get_limb_rotation_offset(slot)
func get_mode_time() -> float:
	return _mode_time

## Shifts only the idle breathing/sway oscillator phase (radians). Stride,
## attack, hit, death and pop timings are never affected. Persists across reset.
func set_phase_offset(offset: float) -> void:
	_phase_offset = offset if is_finite(offset) else 0.0
	_phase_sin = sin(_phase_offset)
func get_phase_offset() -> float:
	return _phase_offset
func get_attack_oneshot_remaining() -> float:
	return _attack_timer
func get_hit_oneshot_remaining() -> float:
	return _hit_timer

## Monotonic count of accepted trigger_hit calls (dead or recoil-disabled ignored).
func get_hit_pulse_count() -> int:
	return _hit_pulse_count
func get_pop_remaining() -> float:
	return _pop_timer


## True while any non-idle motion, one-shot overlay, death fall or pop plays.
func is_animating() -> bool:
	if _mode == Mode.MOVE or _mode == Mode.GATHER or _mode == Mode.BUILD or _mode == Mode.ATTACK:
		return true
	if _mode == Mode.DEAD:
		return _mode_time < DEATH_FALL_DURATION + DEATH_SETTLE_DURATION
	return _attack_timer > 0.0 or _hit_timer > 0.0 or _pop_timer > 0.0


# --- Pose evaluation ---------------------------------------------------------
func _clear_offsets() -> void:
	_root_pos_offset = Vector3.ZERO
	_root_rot_offset = Vector3.ZERO
	_off.fill(Vector3.ZERO)
	_weapon_aim_l = Vector3.ZERO
	_weapon_aim_r = Vector3.ZERO
	_weapon_aim_l_requested = false
	_weapon_aim_r_requested = false
func _capture_pose_for_transition() -> void:
	_blender.capture(_root_pos_offset, _root_rot_offset, _off)
func _add_root_pos(delta: Vector3) -> void:
	_root_pos_offset += delta
func _add_root_rot(delta: Vector3) -> void:
	_root_rot_offset += delta
func _add_limb_rot(slot: StringName, delta: Vector3) -> void:
	var idx: int = int(SLOT_INDEX.get(slot, -1))
	if idx >= 0:
		_off[idx] = (_off[idx] as Vector3) + delta

func _apply_pose(allow_idle_fast: bool = false) -> void:
	if allow_idle_fast and _mode == Mode.IDLE and not _ship_mode \
			and _attack_timer <= 0.0 and _hit_timer <= 0.0 \
			and _idle_cache_valid and not _blender.is_transitioning():
		var breathe: float = sin(_mode_time * BREATH_RATE + _phase_offset) - _phase_sin
		_root_pos_offset = _idle_pos_base + _idle_pos_amp * breathe
		_root_rot_offset = _idle_rot_base + _idle_rot_amp * breathe
		_apply_root_only()
		return
	_clear_offsets()
	if _ship_mode and _mode != Mode.DEAD:
		_ship_pose.apply_pose(
			_mode_time + _phase_offset, _mode == Mode.ATTACK, _mode == Mode.MOVE,
			_mode_time, _stride_phase,
			(_gait.speed_ratio if _gait != null else _speed_scale),
			_attack_timer, _hit_timer, _hit_recoil_enabled
		)
		_blender.apply(self)
		_apply_transforms()
		return
	match _mode:
		Mode.IDLE:
			_pose_idle(_mode_time)
		Mode.MOVE:
			_pose_move()
		Mode.GATHER:
			_pose_gather(_mode_time)
		Mode.BUILD:
			_pose_build(_mode_time)
		Mode.ATTACK:
			_apply_attack_pose_cached()
		Mode.DEAD:
			ProceduralAnimatorPoses.pose_dead(self, _mode_time)
	if _attack_timer > 0.0 and _mode != Mode.ATTACK and _mode != Mode.DEAD:
		_add_attack_pose(clampf(1.0 - _attack_timer / ATTACK_ONESHOT_DURATION, 0.0, 1.0))
	if _hit_timer > 0.0 and _mode != Mode.DEAD and _hit_recoil_enabled:
		ProceduralAnimatorPoses.add_hit_pose(self, clampf(1.0 - _hit_timer / HIT_DURATION, 0.0, 1.0))
	_clamp_arm_offsets()
	_apply_weapon_wrist_targets()
	if _mode == Mode.IDLE and not _ship_mode and not _idle_off_valid \
			and _attack_timer <= 0.0 and _hit_timer <= 0.0 and _pop_timer <= 0.0 \
			and not _has_facing_target and _facing_offset_y == 0.0 \
			and _scale_factor == 1.0:
		_cache_idle_target()
	if _blender._has_snapshot:
		_blender.apply(self)
	var pure_idle: bool = _mode == Mode.IDLE and not _ship_mode \
		and _attack_timer <= 0.0 and _hit_timer <= 0.0 \
		and not _blender.is_transitioning()
	if pure_idle:
		if not _idle_off_valid:
			_cache_idle_target()
		_idle_cache_valid = true
	else:
		_idle_cache_valid = false
	_apply_transforms()

func _cache_idle_target() -> void:
	_idle_has_equipment = WeaponStancePoses.has_equipment(
		_weapon_kind, _offhand_kind, _tool_kind
	)
	_idle_pos_base = Vector3(0.0, -0.022 if _idle_has_equipment else 0.0, 0.0)
	_idle_rot_base = Vector3(0.035 if _idle_has_equipment else 0.0, 0.0, 0.0)
	_idle_pos_amp = Vector3(
		0.0,
		((0.006 if _idle_has_equipment else 0.0) + BREATH_AMPLITUDE * _idle_bob_scale),
		0.0
	)
	_idle_rot_amp = Vector3(
		0.006 * _idle_bob_scale,
		0.0,
		(0.008 if _idle_has_equipment else 0.0)
	)
	for slot_index: int in range(SLOT_COUNT):
		_idle_off_cache[slot_index] = _off[slot_index]
	_idle_off_valid = true
## Shared per-(model, equipment, cycle phase) attack pose cache: synchronized
## formations replay identical pose math; wrists still solve per animator.
func _apply_attack_pose_cached() -> void:
	var model_key: String = String(get_meta(&"procedural_animation_model_key", &""))
	var p: float = fmod(_mode_time, ATTACK_CYCLE) / ATTACK_CYCLE
	if model_key.is_empty():
		WeaponStancePoses.apply_ready_stance(self, _weapon_kind, _offhand_kind, _tool_kind, 0.0)
		_add_attack_pose(p)
		return
	var equip_key: String = "%s|%s|%s" % [String(_weapon_kind), String(_offhand_kind), String(_tool_kind)]
	var by_equip: Dictionary = _attack_pose_cache.get(model_key, {}) as Dictionary
	if by_equip.is_empty():
		_attack_pose_cache[model_key] = by_equip
	var entries: Dictionary = by_equip.get(equip_key, {}) as Dictionary
	if entries.is_empty():
		by_equip[equip_key] = entries
	var cached: Variant = entries.get(p)
	if cached != null:
		var entry: Array = cached as Array
		_root_pos_offset = entry[0] as Vector3
		_root_rot_offset = entry[1] as Vector3
		var cached_off: Array = entry[2] as Array
		for slot_index: int in range(SLOT_COUNT):
			_off[slot_index] = cached_off[slot_index] as Vector3
		_weapon_aim_l = entry[3] as Vector3
		_weapon_aim_l_requested = bool(entry[4])
		_weapon_aim_r = entry[5] as Vector3
		_weapon_aim_r_requested = bool(entry[6])
		return
	WeaponStancePoses.apply_ready_stance(self, _weapon_kind, _offhand_kind, _tool_kind, 0.0)
	_add_attack_pose(p)
	var off_copy: Array = []
	off_copy.resize(SLOT_COUNT)
	for slot_index: int in range(SLOT_COUNT):
		off_copy[slot_index] = _off[slot_index]
	entries[p] = [
		_root_pos_offset, _root_rot_offset, off_copy,
		_weapon_aim_l, _weapon_aim_l_requested, _weapon_aim_r, _weapon_aim_r_requested,
	]
	_attack_pose_cache_count += 1
	if _attack_pose_cache_count > 8192:
		_attack_pose_cache.clear()
		_attack_pose_cache_count = 0
func _pose_idle(t: float) -> void:
	# Subtracting the phase baseline keeps t=0 at the exact base pose so
	# reset() restores authored transforms even with a unit variation offset.
	var breathe: float = sin(t * BREATH_RATE + _phase_offset) - _phase_sin
	_root_pos_offset.y += breathe * BREATH_AMPLITUDE * _idle_bob_scale
	_root_rot_offset.x += breathe * 0.006 * _idle_bob_scale
	WeaponStancePoses.apply_ready_stance(self, _weapon_kind, _offhand_kind, _tool_kind, breathe)
func _effective_speed_scale() -> float:
	return _gait.speed_ratio if _gait != null else _speed_scale
func _pose_move() -> void:
	WeaponStancePoses.apply_ready_stance(self, _weapon_kind, _offhand_kind, _tool_kind, 0.0, 1.0)
	if _gait != null:
		UnitGaitRules.apply_move_pose(self, _stride_phase, _gait.speed_ratio, _move_factors)
		return
	var speed: float = clampf(_speed_scale, 0.15, 2.0)
	var swing: float = sin(_stride_phase)
	_root_pos_offset.y += 0.05 * absf(swing) * speed
	_root_rot_offset.x += 0.06 * speed
	var factors: Vector2 = _move_factors
	var off: Array[Vector3] = _off
	off[SLOT_ARM_L] = off[SLOT_ARM_L] + Vector3(-0.65 * swing * speed * factors.x, 0.0, 0.0)
	off[SLOT_ARM_R] = off[SLOT_ARM_R] + Vector3(0.65 * swing * speed * factors.y, 0.0, 0.0)
	off[SLOT_LEG_L] = off[SLOT_LEG_L] + Vector3(0.55 * swing * speed, 0.0, 0.0)
	off[SLOT_LEG_R] = off[SLOT_LEG_R] + Vector3(-0.55 * swing * speed, 0.0, 0.0)
	off[SLOT_TOOL] = off[SLOT_TOOL] + Vector3(-0.12 * swing * speed, 0.0, 0.0)


func _pose_gather(t: float) -> void:
	if WorkerWorkAnimator.apply_pose(self, _worker_state, _work_phase, _stride_phase, _tool_kind, _effective_speed_scale()):
		return
	if _tool_kind != &"generic":
		WorkerToolPoses.apply_legacy_tool_pose(self, Mode.GATHER, t, _tool_kind)
		return
	var raise: float = 0.5 - 0.5 * cos(t * 6.0)
	var strike: float = sin(t * 6.0) * 0.5
	_root_pos_offset.y += -0.025 * raise + 0.012 * sin(t * 12.0)
	_root_rot_offset.x += 0.07 * raise
	var off: Array[Vector3] = _off
	off[SLOT_ARM_R] = off[SLOT_ARM_R] + Vector3(-1.05 * raise, 0.0, 0.0)
	off[SLOT_ARM_L] = off[SLOT_ARM_L] + Vector3(-0.30 * raise, 0.0, 0.0)
	off[SLOT_TOOL] = off[SLOT_TOOL] + Vector3(-0.40 * raise + 0.25 * strike, 0.0, 0.0)
func _pose_build(t: float) -> void:
	if WorkerWorkAnimator.apply_pose(self, _worker_state, _work_phase, _stride_phase, _tool_kind, _effective_speed_scale()):
		return
	if _tool_kind != &"generic":
		WorkerToolPoses.apply_legacy_tool_pose(self, Mode.BUILD, t, _tool_kind)
		return
	var hammer: float = 0.5 - 0.5 * cos(t * 9.5)
	var tap: float = sin(t * 9.5)
	if _build_root_motion_enabled:
		_root_pos_offset.y += -0.035 * hammer
		_root_rot_offset.x += 0.10 * hammer
	var off: Array[Vector3] = _off
	off[SLOT_ARM_R] = off[SLOT_ARM_R] + Vector3(-0.85 * hammer + 0.10 * tap, 0.0, -0.10 * hammer)
	off[SLOT_ARM_L] = off[SLOT_ARM_L] + Vector3(-0.45 * hammer, 0.0, 0.12 * hammer)
	off[SLOT_TOOL] = off[SLOT_TOOL] + Vector3(-0.35 * hammer + 0.20 * tap, 0.0, 0.0)
func _add_attack_pose(p: float) -> void:
	ProceduralAttackPoses.apply(self, p, _weapon_kind, _offhand_kind)
func _set_limb_rot(slot: StringName, value: Vector3) -> void:
	var idx: int = int(SLOT_INDEX.get(slot, -1))
	if idx >= 0:
		_off[idx] = value


## Requests that the weapon held on [param side] point along [param target_dir]
## in model space (before root lean). The wrist anchor is solved from the
## current arm pose and the weapon's authored rest axis so the weapon aims
## naturally while the shoulder/arm still provides the hand travel. Unrigged
## models without wrist anchors keep their legacy tool-slot behavior.
func _request_weapon_aim(side: StringName, target_dir: Vector3) -> void:
	if target_dir.length_squared() < 0.000001:
		return
	if side == &"left":
		if (_limb_mask & 4096) == 0:
			return
		_weapon_aim_l = target_dir.normalized()
		_weapon_aim_l_requested = true
	else:
		if (_limb_mask & 8192) == 0:
			return
		_weapon_aim_r = target_dir.normalized()
		_weapon_aim_r_requested = true


## Authored model-space aim axis of the weapon held on [param side].
func _get_weapon_rest_dir(side: StringName) -> Vector3:
	if not _wrist_axes_ready:
		_refresh_wrist_rest_axes()
	return _wrist_rest_axis_l if side == &"left" else _wrist_rest_axis_r


func _refresh_wrist_rest_axes() -> void:
	ProceduralAnimatorPoses.refresh_wrist_rest_axes(self)


## True when the primary weapon is gripped with both hands (polearms, pikes,
## greatswords, two-handed hammers and crossbows). Ready-stance code keeps the
## authored two-hand arm pose instead of overriding it with a one-hand guard.
func is_two_handed_weapon() -> bool:
	if not _wrist_axes_ready:
		_refresh_wrist_rest_axes()
	return _two_handed_weapon


## Keeps additive shoulder offsets within a natural range relative to each
## model's authored arm rest pose so raised-arm models (javelin throwers,
## conjurers, crossbowmen) never hyperextend past the shoulder.
func _clamp_arm_offsets() -> void:
	ProceduralPoseWriter.clamp_arm_offsets(_off, _limb_mask, _arm_l_base, _arm_r_base)


func _apply_weapon_wrist_targets() -> void:
	ProceduralPoseWriter.apply_weapon_wrist_targets(self)


func _apply_root_only() -> void:
	var pop: float = 1.0
	if _pop_timer > 0.0:
		var pp: float = 1.0 - _pop_timer / POP_DURATION
		pop = 1.0 + POP_AMPLITUDE * sin(pp * PI) * (1.0 - 0.35 * pp)
	_applied_facing_offset_y = ProceduralPoseWriter.apply_root(
		_visual_root, _root_base_pos, _root_base_rot, _root_base_scale,
		_root_pos_offset, _root_rot_offset, _facing_offset_y,
		_applied_facing_offset_y, _scale_factor, pop
	)

func _apply_transforms() -> void:
	_apply_root_only()
	var attack_pose: bool = _mode == Mode.ATTACK or _attack_timer > 0.0
	ProceduralPoseWriter.apply_limbs(_limb_list, _off, attack_pose)
