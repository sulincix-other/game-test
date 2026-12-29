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
	var base_pos: Vector3
	var base_rot: Vector3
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
var _phase_offset: float = 0.0
var _sync_hook: Callable = Callable()
var _root_pos_offset: Vector3 = Vector3.ZERO
var _root_rot_offset: Vector3 = Vector3.ZERO
var _limb_offsets: Dictionary = {}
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
func _init() -> void:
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
	_limbs.clear()
	_limb_list.clear()
	_ship_pose.clear()
	_gait = UnitGaitRules.Tracker.new() if _displacement_gait_enabled else null
	if _visual_root != null:
		_root_base_pos = _visual_root.position
		_root_base_rot = _visual_root.rotation
		_root_base_scale = _visual_root.scale
		if base_scale_override.x > 0.0 and base_scale_override.y > 0.0 and base_scale_override.z > 0.0:
			_root_base_scale = base_scale_override
		_discover_limbs(_visual_root)
		_refresh_wrist_rest_axes()
		for raw_limb: Variant in _limbs.values():
			_limb_list.append(raw_limb as Limb)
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
	# Rigged models (HandAttachmentRig applied) carry their equipment inside the
	# arm anchors, so no separate `tool` slot exists: weapons follow arm pivots.
	var rigged_root: bool = _has_rig_root(parent)
	for child: Node in parent.get_children():
		if child.has_meta(HandAttachmentRig.META_EQUIPMENT_ATTACHED):
			continue
		if child is Node3D and is_instance_valid(child):
			if child.has_meta(HandAttachmentRig.META_RIG_INFO):
				_discover_limbs(child)
				continue
			var slot: StringName = slot_for_node_name(String(child.name))
			if slot == &"":
				slot = UnitGaitRules.extra_slot_for_node_name(String(child.name))
			if slot == &"tool" and rigged_root:
				continue
			if not slot.is_empty() and not _limbs.has(slot):
				var created_limb: Limb = _make_limb(child as Node3D)
				created_limb.slot = slot
				_limbs[slot] = created_limb
		_discover_limbs(child)


static func _has_rig_root(node: Node) -> bool:
	var current: Node = node
	var guard: int = 0
	while current != null and guard < 8:
		if current.has_meta(HandAttachmentRig.META_RIG_INFO):
			return HandAttachmentRig.is_applied(current as Node3D) if current is Node3D else false
		current = current.get_parent()
		guard += 1
	return false


static func _make_limb(node: Node3D) -> Limb:
	var limb: Limb = Limb.new()
	limb.node = node
	limb.base_pos = node.position
	limb.base_rot = node.rotation
	limb.base_scale = node.scale
	return limb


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
	var key: String = node_name.to_lower()
	if key == "handanchorleft" or key == "hand_anchor_left" or key == "handanchorl":
		return &"wrist_l"
	if key == "handanchorright" or key == "hand_anchor_right" or key == "handanchorr":
		return &"wrist_r"
	if key.begins_with("arm"):
		if key.contains("left") or key.ends_with("l") or key.ends_with("_l"):
			return &"arm_l"
		if key.contains("right") or key.ends_with("r") or key.ends_with("_r"):
			return &"arm_r"
		return &"arm_r"
	if key.begins_with("leg"):
		# Only biped names ("LegL/R", "LegLeft/Right", "Leg_L/R") map to stride
		# legs; braced siege legs (LegFrontLeft, LegBrace0) stay legless.
		var leg_side: String = key.trim_prefix("leg").trim_prefix("_")
		if leg_side == "l" or leg_side == "left":
			return &"leg_l"
		if leg_side == "r" or leg_side == "right":
			return &"leg_r"
		return &""
	if key.begins_with("head"):
		return &"head"
	for token: String in TOOL_TOKENS:
		if key.contains(token):
			return &"tool"
	return &""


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
	_mode_time += step
	var worker_mode: bool = _mode == Mode.GATHER or _mode == Mode.BUILD
	var stride_mode: bool = _mode == Mode.MOVE or (worker_mode and WorkerWorkAnimator.state_uses_stride(_worker_state))
	if _gait != null:
		var quad: bool = _limbs.has(&"quad_fl") or _limbs.has(&"quad_fr")
		_gait.tick_host(get_parent(), step, quad, stride_mode)
		if stride_mode:
			_stride_phase = fmod(_stride_phase + _gait.phase_delta, TAU)
	elif stride_mode:
		var speed: float = clampf(_speed_scale, 0.1, 2.5)
		_stride_phase = fmod(_stride_phase + step * MOVE_STRIDE_RATE * speed, TAU)
	if worker_mode and WorkerWorkAnimator.is_work_state(_worker_state):
		var period: float = WorkerWorkAnimator.cycle_period(_worker_state, _tool_kind)
		if period > 0.0:
			_work_phase = fposmod(_work_phase + step / period, 1.0)
	_attack_timer = maxf(_attack_timer - step, 0.0)
	_hit_timer = maxf(_hit_timer - step, 0.0)
	_pop_timer = maxf(_pop_timer - step, 0.0)
	_advance_facing_offset(step)
	_blender.advance(step)
	_wrist_slew_budget = step * WRIST_MAX_RATE
	_apply_pose()
	_wrist_slew_budget = 0.0
func _advance_facing_offset(step: float) -> void:
	if not _has_facing_target and is_zero_approx(_facing_offset_y):
		_facing_offset_y = 0.0
		return
	var host_yaw: float = 0.0
	var parent_node: Node = get_parent()
	if parent_node is Node3D and is_instance_valid(parent_node):
		host_yaw = (parent_node as Node3D).global_rotation.y
	var target: float = 0.0
	if _has_facing_target:
		target = wrapf(_facing_target_yaw - host_yaw, -PI, PI)
	if is_zero_approx(target) and is_zero_approx(_facing_offset_y):
		_facing_offset_y = 0.0
		return
	if step <= 0.0:
		return
	var rate: float = 1.0 - exp(-step * (14.0 if _has_facing_target else 10.0))
	var delta: float = wrapf(target - _facing_offset_y, -PI, PI) * clampf(rate, 0.0, 1.0)
	var max_step: float = FACING_MAX_TURN_RATE * step
	if absf(delta) > max_step:
		delta = signf(delta) * max_step
	_facing_offset_y += delta
	if absf(wrapf(target - _facing_offset_y, -PI, PI)) < 0.0005 and is_zero_approx(target):
		_facing_offset_y = 0.0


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
	_blender.clear()
	_last_wrist_euler_l = Vector3.ZERO
	_last_wrist_euler_r = Vector3.ZERO
	_last_wrist_mode_l = -1
	_last_wrist_mode_r = -1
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
	_blender.clear()
	_last_wrist_euler_l = Vector3.ZERO
	_last_wrist_euler_r = Vector3.ZERO
	_last_wrist_mode_l = -1
	_last_wrist_mode_r = -1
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
	_weapon_kind = normalized
	_apply_pose()

func get_weapon_kind() -> StringName:
	return _weapon_kind
## Sets the offhand kind (&"none" / &"shield" / &"book" / &"banner"). Shield,
## book and banner keep the left arm braced instead of swinging wildly.
func set_offhand_kind(kind: StringName) -> void:
	var normalized: StringName = _normalize_kind(kind, &"none")
	if normalized != _offhand_kind:
		_capture_pose_for_transition()
	_offhand_kind = normalized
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
	_tool_kind = normalized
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
	var text: String = String(kind).strip_edges().to_lower()
	if text.is_empty() or text == "generic":
		return fallback
	return StringName(text)
func _resolve_rig_model() -> Node3D:
	if _visual_root == null or not is_instance_valid(_visual_root):
		return null
	if HandAttachmentRig.is_applied(_visual_root):
		return _visual_root
	for child: Node in _visual_root.get_children():
		if child is Node3D and HandAttachmentRig.is_applied(child as Node3D):
			return child as Node3D
	return null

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
	return _limb_offsets.get(slot, Vector3.ZERO) as Vector3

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
	_limb_offsets.clear()
	_weapon_aim_l = Vector3.ZERO
	_weapon_aim_r = Vector3.ZERO
	_weapon_aim_l_requested = false
	_weapon_aim_r_requested = false
func _capture_pose_for_transition() -> void:
	_blender.capture(_root_pos_offset, _root_rot_offset, _limb_offsets)
func _add_limb_rot(slot: StringName, delta: Vector3) -> void:
	_limb_offsets[slot] = (_limb_offsets.get(slot, Vector3.ZERO) as Vector3) + delta
func _add_root_pos(delta: Vector3) -> void:
	_root_pos_offset += delta
func _add_root_rot(delta: Vector3) -> void:
	_root_rot_offset += delta

func _apply_pose() -> void:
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
			WeaponStancePoses.apply_ready_stance(self, _weapon_kind, _offhand_kind, _tool_kind, 0.0)
			_add_attack_pose(fmod(_mode_time, ATTACK_CYCLE) / ATTACK_CYCLE)
		Mode.DEAD:
			_pose_dead(_mode_time)
	if _attack_timer > 0.0 and _mode != Mode.ATTACK and _mode != Mode.DEAD:
		_add_attack_pose(clampf(1.0 - _attack_timer / ATTACK_ONESHOT_DURATION, 0.0, 1.0))
	if _hit_timer > 0.0 and _mode != Mode.DEAD and _hit_recoil_enabled:
		_add_hit_pose(clampf(1.0 - _hit_timer / HIT_DURATION, 0.0, 1.0))
	_clamp_arm_offsets()
	_apply_weapon_wrist_targets()
	_blender.apply(self)
	_apply_transforms()
func _pose_idle(t: float) -> void:
	# Subtracting the phase baseline keeps t=0 at the exact base pose so
	# reset() restores authored transforms even with a unit variation offset.
	var breathe: float = sin(t * BREATH_RATE + _phase_offset) - sin(_phase_offset)
	_root_pos_offset.y += breathe * BREATH_AMPLITUDE * _idle_bob_scale
	_root_rot_offset.x += breathe * 0.006 * _idle_bob_scale
	WeaponStancePoses.apply_ready_stance(self, _weapon_kind, _offhand_kind, _tool_kind, breathe)
func _effective_speed_scale() -> float:
	return _gait.speed_ratio if _gait != null else _speed_scale
func _pose_move() -> void:
	WeaponStancePoses.apply_ready_stance(self, _weapon_kind, _offhand_kind, _tool_kind, 0.0, 1.0)
	if _gait != null:
		UnitGaitRules.apply_move_pose(self, _stride_phase, _gait.speed_ratio, _move_swing_factors(), _limbs)
		return
	var speed: float = clampf(_speed_scale, 0.15, 2.0)
	var swing: float = sin(_stride_phase)
	_root_pos_offset.y += 0.05 * absf(swing) * speed
	_root_rot_offset.x += 0.06 * speed
	var factors: Vector2 = _move_swing_factors()
	_add_limb_rot(&"arm_l", Vector3(-0.65 * swing * speed * factors.x, 0.0, 0.0))
	_add_limb_rot(&"arm_r", Vector3(0.65 * swing * speed * factors.y, 0.0, 0.0))
	_add_limb_rot(&"leg_l", Vector3(0.55 * swing * speed, 0.0, 0.0))
	_add_limb_rot(&"leg_r", Vector3(-0.55 * swing * speed, 0.0, 0.0))
	_add_limb_rot(&"tool", Vector3(-0.12 * swing * speed, 0.0, 0.0))


## Arm swing multipliers for MOVE. Legacy dummy models (generic kinds, no
## equipment) return (1, 1) so the original stride is bit-identical.
func _move_swing_factors() -> Vector2:
	if _weapon_kind == &"generic" and _offhand_kind == &"none" and _tool_kind == &"generic":
		return Vector2(1.0, 1.0)
	var left: float = 1.0
	var right: float = 1.0
	if _offhand_kind == &"shield" or _offhand_kind == &"book" or _offhand_kind == &"banner":
		left = 0.25
	if _weapon_kind == &"bow":
		left = 0.30
	elif _weapon_kind == &"crossbow":
		left = 0.40
		right = 0.35
	elif _weapon_kind == &"staff" or _weapon_kind == &"lance" or _weapon_kind == &"unarmed":
		right = 0.35
	elif _weapon_kind == &"spear" or _weapon_kind == &"polearm" or _weapon_kind == &"pitchfork":
		right = 0.45
	elif _weapon_kind != &"generic":
		right = 0.55
	if _tool_kind != &"generic" and _weapon_kind == &"generic":
		right = 0.45
	return Vector2(left, right)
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
	_add_limb_rot(&"arm_r", Vector3(-1.05 * raise, 0.0, 0.0))
	_add_limb_rot(&"arm_l", Vector3(-0.30 * raise, 0.0, 0.0))
	_add_limb_rot(&"tool", Vector3(-0.40 * raise + 0.25 * strike, 0.0, 0.0))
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
	_add_limb_rot(&"arm_r", Vector3(-0.85 * hammer + 0.10 * tap, 0.0, -0.10 * hammer))
	_add_limb_rot(&"arm_l", Vector3(-0.45 * hammer, 0.0, 0.12 * hammer))
	_add_limb_rot(&"tool", Vector3(-0.35 * hammer + 0.20 * tap, 0.0, 0.0))
func _add_attack_pose(p: float) -> void:
	ProceduralAttackPoses.apply(self, p, _weapon_kind, _offhand_kind)
func _set_limb_rot(slot: StringName, value: Vector3) -> void:
	_limb_offsets[slot] = value


## Requests that the weapon held on [param side] point along [param target_dir]
## in model space (before root lean). The wrist anchor is solved from the
## current arm pose and the weapon's authored rest axis so the weapon aims
## naturally while the shoulder/arm still provides the hand travel. Unrigged
## models without wrist anchors keep their legacy tool-slot behavior.
func _request_weapon_aim(side: StringName, target_dir: Vector3) -> void:
	if target_dir.length_squared() < 0.000001:
		return
	if side == &"left":
		if not _limbs.has(&"wrist_l"):
			return
		_weapon_aim_l = target_dir.normalized()
		_weapon_aim_l_requested = true
	else:
		if not _limbs.has(&"wrist_r"):
			return
		_weapon_aim_r = target_dir.normalized()
		_weapon_aim_r_requested = true


## Authored model-space aim axis of the weapon held on [param side].
func _get_weapon_rest_dir(side: StringName) -> Vector3:
	if not _wrist_axes_ready:
		_refresh_wrist_rest_axes()
	return _wrist_rest_axis_l if side == &"left" else _wrist_rest_axis_r


func _refresh_wrist_rest_axes() -> void:
	_wrist_rest_axis_l = Vector3.UP
	_wrist_rest_axis_r = Vector3.UP
	_two_handed_weapon = false
	var rig_model: Node3D = _resolve_rig_model()
	if rig_model != null:
		_wrist_rest_axis_l = HandAttachmentRig.get_wrist_rest_axis(rig_model, &"left")
		_wrist_rest_axis_r = HandAttachmentRig.get_wrist_rest_axis(rig_model, &"right")
		var info: Dictionary = HandAttachmentRig.get_rig_info(rig_model)
		if bool(info.get("applied", false)):
			var primary: StringName = info.get("primary_hand", &"right") as StringName
			var weapon_count: int = (info.get("profile_weapon_nodes", []) as Array).size()
			_two_handed_weapon = primary == &"both" and weapon_count == 1
			if not _two_handed_weapon and _offhand_kind == &"none":
				_two_handed_weapon = _weapon_kind == &"polearm" or _weapon_kind == &"greatsword" or _weapon_kind == &"hammer"
	_wrist_axes_ready = true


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
	for arm_slot: StringName in [&"arm_l", &"arm_r"]:
		var arm_limb: Limb = _limbs.get(arm_slot) as Limb
		if arm_limb == null:
			continue
		var offset: Vector3 = _limb_offsets.get(arm_slot, Vector3.ZERO) as Vector3
		var total_x: float = arm_limb.base_rot.x + offset.x
		if total_x < -2.72:
			offset.x = -2.72 - arm_limb.base_rot.x
		elif total_x > 1.15:
			offset.x = 1.15 - arm_limb.base_rot.x
		if absf(offset.x) > 0.000001 or _limb_offsets.has(arm_slot):
			_limb_offsets[arm_slot] = offset


func _apply_weapon_wrist_targets() -> void:
	if not _wrist_axes_ready:
		_refresh_wrist_rest_axes()
	if not _weapon_aim_l_requested and _offhand_kind != &"none" and _limbs.has(&"wrist_l"):
		# Braced offhand items (shield/book/banner) keep their authored upright
		# attitude while the arm moves instead of tipping with the shoulder.
		_weapon_aim_l = _wrist_rest_axis_l
		_weapon_aim_l_requested = true
	if _weapon_aim_l_requested and _limbs.has(&"wrist_l"):
		_solve_wrist_aim(&"wrist_l", &"arm_l", _weapon_aim_l, _wrist_rest_axis_l)
	if _weapon_aim_r_requested and _limbs.has(&"wrist_r"):
		_solve_wrist_aim(&"wrist_r", &"arm_r", _weapon_aim_r, _wrist_rest_axis_r)


func _solve_wrist_aim(wrist_slot: StringName, arm_slot: StringName, target_dir: Vector3, rest_axis: Vector3) -> void:
	var wrist_limb: Limb = _limbs.get(wrist_slot) as Limb
	var arm_limb: Limb = _limbs.get(arm_slot) as Limb
	if wrist_limb == null or arm_limb == null:
		return
	var rest: Vector3 = rest_axis.normalized() if rest_axis.length_squared() > 0.000001 else Vector3.UP
	var extra: Basis = Basis(Quaternion(rest, target_dir.normalized()))
	var arm_base: Basis = Basis.from_euler(arm_limb.base_rot)
	var arm_offset: Vector3 = _limb_offsets.get(arm_slot, Vector3.ZERO) as Vector3
	var arm_full: Basis = Basis.from_euler(arm_limb.base_rot + arm_offset)
	var wrist_basis: Basis = arm_full.inverse() * extra * arm_base
	var wrist_q: Quaternion = wrist_basis.get_rotation_quaternion()
	if wrist_q.w < 0.0:
		wrist_q = Quaternion(-wrist_q.x, -wrist_q.y, -wrist_q.z, -wrist_q.w)
	var angle: float = 2.0 * acos(clampf(wrist_q.w, -1.0, 1.0))
	if angle > MAX_WRIST_ANGLE:
		wrist_q = Quaternion.IDENTITY.slerp(wrist_q, MAX_WRIST_ANGLE / maxf(angle, 0.0001))
	var left_side: bool = wrist_slot == &"wrist_l"
	var prev: Vector3 = _last_wrist_euler_l if left_side else _last_wrist_euler_r
	var prev_mode: int = _last_wrist_mode_l if left_side else _last_wrist_mode_r
	var solved: Vector3 = _nearest_euler_equivalent(Basis(wrist_q), prev)
	if _wrist_slew_budget > 0.0 and prev_mode == _mode:
		var delta: Vector3 = solved - prev
		if delta.length() > _wrist_slew_budget:
			solved = prev + delta.normalized() * _wrist_slew_budget
	if left_side:
		_last_wrist_euler_l = solved
		_last_wrist_mode_l = _mode
	else:
		_last_wrist_euler_r = solved
		_last_wrist_mode_r = _mode
	_limb_offsets[wrist_slot] = solved


## Returns the YXZ Euler equivalent of [param basis] closest to [param ref] so
## solved wrist offsets never jump between ±PI branches.
static func _nearest_euler_equivalent(basis: Basis, ref: Vector3) -> Vector3:
	var base: Vector3 = basis.get_euler()
	var candidates: Array[Vector3] = [
		base,
		Vector3(PI - base.x, base.y + PI, PI - base.z),
		Vector3(PI - base.x, base.y - PI, PI - base.z),
	]
	var best: Vector3 = base
	var best_dist: float = INF
	for candidate: Vector3 in candidates:
		var shifted := Vector3(
			candidate.x + roundf((ref.x - candidate.x) / TAU) * TAU,
			candidate.y + roundf((ref.y - candidate.y) / TAU) * TAU,
			candidate.z + roundf((ref.z - candidate.z) / TAU) * TAU,
		)
		var dist: float = shifted.distance_squared_to(ref)
		if dist < best_dist:
			best_dist = dist
			best = shifted
	return best


func _add_hit_pose(p: float) -> void:
	var amp: float = sin(clampf(p, 0.0, 1.0) * PI)
	_root_pos_offset.z += -0.11 * amp
	_root_pos_offset.y += 0.02 * amp
	_root_rot_offset.x += -0.18 * amp
	_add_limb_rot(&"head", Vector3(-0.30 * amp, 0.0, 0.0))
	_add_limb_rot(&"arm_l", Vector3(0.25 * amp, 0.0, 0.30 * amp))
	_add_limb_rot(&"arm_r", Vector3(0.20 * amp, 0.0, -0.30 * amp))
func _pose_dead(t: float) -> void:
	var fall: float = clampf(t / DEATH_FALL_DURATION, 0.0, 1.0)
	var eased: float = fall * fall
	var settle_in: float = clampf((t - DEATH_FALL_DURATION) / DEATH_SETTLE_DURATION, 0.0, 1.0)
	var wobble: float = 0.0
	if settle_in > 0.0 and settle_in < 1.0:
		wobble = sin(settle_in * PI * 2.0) * (1.0 - settle_in) * 0.06
	_root_rot_offset.x += FALL_ANGLE * eased + wobble
	_root_pos_offset.y += 0.05 * eased
	_add_limb_rot(&"arm_l", Vector3(0.0, 0.0, 0.45 * eased))
	_add_limb_rot(&"arm_r", Vector3(0.0, 0.0, -0.45 * eased))
	_add_limb_rot(&"head", Vector3(0.25 * eased, 0.0, 0.0))

func _apply_transforms() -> void:
	var pop: float = 1.0
	if _pop_timer > 0.0:
		var pp: float = 1.0 - _pop_timer / POP_DURATION
		pop = 1.0 + POP_AMPLITUDE * sin(pp * PI) * (1.0 - 0.35 * pp)
	_applied_facing_offset_y = ProceduralPoseWriter.apply_root(
		_visual_root, _root_base_pos, _root_base_rot, _root_base_scale,
		_root_pos_offset, _root_rot_offset, _facing_offset_y,
		_applied_facing_offset_y, _scale_factor, pop
	)
	var attack_pose: bool = _mode == Mode.ATTACK or _attack_timer > 0.0
	ProceduralPoseWriter.apply_limbs(_limb_list, _limb_offsets, attack_pose)
