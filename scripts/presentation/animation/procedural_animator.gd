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


class Limb:
	extends RefCounted
	var node: Node3D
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
	_ship_pose.clear()
	_gait = UnitGaitRules.Tracker.new() if _displacement_gait_enabled else null
	if _visual_root != null:
		_root_base_pos = _visual_root.position
		_root_base_rot = _visual_root.rotation
		_root_base_scale = _visual_root.scale
		if base_scale_override.x > 0.0 and base_scale_override.y > 0.0 and base_scale_override.z > 0.0:
			_root_base_scale = base_scale_override
		_discover_limbs(_visual_root)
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
			var slot: StringName = slot_for_node_name(String(child.name))
			if slot == &"":
				slot = UnitGaitRules.extra_slot_for_node_name(String(child.name))
			if slot == &"tool" and rigged_root:
				continue
			if not slot.is_empty() and not _limbs.has(slot):
				_limbs[slot] = _make_limb(child as Node3D)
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
	_mode = mode
	_mode_time = 0.0
	_stride_phase = 0.0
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
	_apply_pose()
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
	var rate: float = 1.0 - exp(-step * (14.0 if _has_facing_target else 10.0))
	_facing_offset_y = lerp_angle(_facing_offset_y, target, clampf(rate, 0.0, 1.0))
	if absf(_facing_offset_y) < 0.0005 and is_zero_approx(target):
		_facing_offset_y = 0.0


## One-shot attack swing overlay (windup, lunge, recover). Ignored while dead.
func trigger_attack() -> void:
	if _mode == Mode.DEAD:
		return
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
	_apply_pose()
	if changed:
		mode_changed.emit(Mode.IDLE)


## Writes recorded base transforms back to VisualRoot/limbs (preserving yaw).
func restore_base_pose() -> void:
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
	_weapon_kind = _normalize_kind(kind, &"generic")
	_apply_pose()

func get_weapon_kind() -> StringName:
	return _weapon_kind
## Sets the offhand kind (&"none" / &"shield" / &"book" / &"banner"). Shield,
## book and banner keep the left arm braced instead of swinging wildly.
func set_offhand_kind(kind: StringName) -> void:
	_offhand_kind = _normalize_kind(kind, &"none")
	_apply_pose()

func get_offhand_kind() -> StringName:
	return _offhand_kind
## Sets the worker tool kind that selects GATHER / BUILD poses. &"" or
## &"generic" keeps the legacy poses. On tool-bearer models rigged with
## [HandAttachmentRig], the held tool node is switched in sync when it is
## applied.
func set_tool_kind(kind: StringName) -> void:
	_tool_kind = _normalize_kind(kind, &"generic")
	var rig_model: Node3D = _resolve_rig_model()
	if rig_model != null and bool(HandAttachmentRig.get_rig_info(rig_model).get("tool_bearer", false)):
		HandAttachmentRig.set_tool_kind(rig_model, _tool_kind)
	_apply_pose()
func get_tool_kind() -> StringName:
	return _tool_kind


## Selects the live worker work sub-state used by GATHER / BUILD poses while
## the mode enum stays GATHER or BUILD. Entering a work state starts its cycle
## at the ready pose (or a caller-supplied first-strike alignment).
func set_worker_work_state(state: int, first_strike_delay: float = -1.0) -> void:
	if state == _worker_state:
		return
	_worker_state = state
	_work_phase = WorkerWorkAnimator.initial_phase(state, first_strike_delay)
	_apply_pose()

## Restarts the active work cycle from its ready pose (new target / fresh
## assignment) without changing the sub-state.
func restart_worker_work_cycle(first_strike_delay: float = -1.0) -> void:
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
			_add_attack_pose(fmod(_mode_time, ATTACK_CYCLE) / ATTACK_CYCLE)
		Mode.DEAD:
			_pose_dead(_mode_time)
	if _attack_timer > 0.0 and _mode != Mode.ATTACK and _mode != Mode.DEAD:
		_add_attack_pose(clampf(1.0 - _attack_timer / ATTACK_ONESHOT_DURATION, 0.0, 1.0))
	if _hit_timer > 0.0 and _mode != Mode.DEAD and _hit_recoil_enabled:
		_add_hit_pose(clampf(1.0 - _hit_timer / HIT_DURATION, 0.0, 1.0))
	_apply_transforms()
func _pose_idle(t: float) -> void:
	var breathe: float = sin(t * BREATH_RATE + _phase_offset)
	_root_pos_offset.y += breathe * BREATH_AMPLITUDE * _idle_bob_scale
	_root_rot_offset.x += breathe * 0.006 * _idle_bob_scale
func _effective_speed_scale() -> float:
	return _gait.speed_ratio if _gait != null else _speed_scale
func _pose_move() -> void:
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
	if _weapon_kind != &"generic" and POSED_WEAPON_KINDS.has(_weapon_kind):
		_add_attack_weapon_pose(p, _weapon_kind, _offhand_kind)
		return
	var windup: float = 0.0
	var lunge: float = 0.0
	if p < 0.35:
		windup = smoothstep(0.0, 0.35, p)
	elif p < 0.60:
		var s: float = smoothstep(0.0, 1.0, (p - 0.35) / 0.25)
		windup = 1.0 - s
		lunge = s
	else:
		lunge = 1.0 - smoothstep(0.0, 1.0, (p - 0.60) / 0.40)
	_root_pos_offset.z += 0.24 * lunge - 0.06 * windup
	_root_pos_offset.y += -0.03 * lunge
	_root_rot_offset.x += -0.10 * windup + 0.20 * lunge
	_add_limb_rot(&"arm_r", Vector3(-1.55 * windup + 1.85 * lunge, 0.0, -0.15 * windup))
	_add_limb_rot(&"arm_l", Vector3(0.35 * windup - 0.55 * lunge, 0.0, 0.0))
	_add_limb_rot(&"tool", Vector3(-0.55 * windup + 0.95 * lunge, 0.0, 0.0))
	_add_limb_rot(&"leg_r", Vector3(-0.20 * lunge, 0.0, 0.0))
	_add_limb_rot(&"leg_l", Vector3(0.22 * lunge, 0.0, 0.0))


# --- Weapon-kind ATTACK poses -------------------------------------------------

const POSED_WEAPON_KINDS: Array[StringName] = [
	&"sword", &"greatsword", &"axe", &"mace", &"hammer", &"spear", &"polearm",
	&"lance", &"pitchfork", &"bow", &"crossbow", &"staff", &"sling", &"dagger",
	&"dual_axe", &"unarmed",
]
func _set_limb_rot(slot: StringName, value: Vector3) -> void:
	_limb_offsets[slot] = value

## Smooth 0 -> 1 -> 0 pulse peaking at [param peak] between start and end.
static func _pulse(p: float, start: float, peak: float, end: float) -> float:
	if p <= start or p >= end:
		return 0.0
	if p < peak:
		return smoothstep(start, peak, p)
	return 1.0 - smoothstep(peak, end, p)

## Legacy attack timing: windup 0..0.35, strike 0.35..0.60, recover 0.60..1.0.
static func _attack_wave(p: float) -> Vector2:
	var windup: float = 0.0
	var lunge: float = 0.0
	if p < 0.35:
		windup = smoothstep(0.0, 0.35, p)
	elif p < 0.60:
		var s: float = smoothstep(0.0, 1.0, (p - 0.35) / 0.25)
		windup = 1.0 - s
		lunge = s
	else:
		lunge = 1.0 - smoothstep(0.0, 1.0, (p - 0.60) / 0.40)
	return Vector2(windup, lunge)
func _add_attack_legs(lunge: float, stride: float = 1.0) -> void:
	_add_limb_rot(&"leg_r", Vector3(-0.20 * lunge * stride, 0.0, 0.0))
	_add_limb_rot(&"leg_l", Vector3(0.22 * lunge * stride, 0.0, 0.0))
func _offhand_hold_offsets(p: float, brace: Vector3) -> Vector3:
	var hold: float = smoothstep(0.0, 0.25, p) * (1.0 - smoothstep(0.80, 1.0, p))
	var settle: float = sin(p * TAU) * 0.02
	return Vector3(brace.x * hold + settle, 0.0, brace.z * hold)
func _attack_core_pose(p: float, kind: StringName) -> void:
	match kind:
		&"sword":
			_attack_sword(p)
		&"greatsword":
			_attack_greatsword(p)
		&"axe":
			_attack_chop(p, 2.55, 0.95, 0.20, -0.15, 1.25, 0.70, 0.30, 0.25, 0.22, -0.06, 0.03, -0.12, 0.30, 1.0)
		&"mace":
			_attack_mace(p)
		&"hammer":
			_attack_chop(p, 2.70, 1.00, 0.15, -0.05, 1.40, 0.75, 0.28, 0.22, 0.24, -0.09, 0.035, -0.14, 0.36, 1.1)
		&"spear":
			_attack_thrust(p, 0.36, 0.08, 0.45, 1.05, 0.15, -0.12, 0.80, 1.15, 0.22, 0.20, -0.06, 0.14, 1.4)
		&"polearm":
			_attack_thrust(p, 0.32, 0.10, 0.75, 0.95, 0.25, -0.30, 1.15, 1.05, 0.30, 0.18, -0.10, 0.18, 1.3)
		&"lance":
			_attack_thrust(p, 0.42, 0.14, 0.20, 1.25, 0.10, -0.05, 0.55, 0.90, 0.30, 0.28, -0.08, 0.12, 1.5)
		&"pitchfork":
			_attack_thrust(p, 0.20, 0.06, 0.85, 0.80, 0.20, -0.25, 1.05, 0.85, 0.25, 0.22, -0.07, 0.16, 1.2)
		&"bow":
			_attack_bow(p)
		&"crossbow":
			_attack_crossbow(p)
		&"staff":
			_attack_staff(p)
		&"sling":
			_attack_sling(p)
		&"dagger", &"dual_axe":
			_attack_alternating(p, kind == &"dual_axe")
		&"unarmed":
			_attack_unarmed(p)
		_:
			pass
func _attack_sword(p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	_root_pos_offset.z += 0.26 * lunge - 0.05 * windup
	_root_pos_offset.y += -0.035 * lunge
	_root_rot_offset.x += -0.08 * windup + 0.18 * lunge
	_add_limb_rot(&"arm_r", Vector3(-2.10 * windup - 0.80 * lunge, 0.20 * lunge, 0.50 * windup - 0.60 * lunge))
	_add_limb_rot(&"arm_l", Vector3(-0.40 * windup - 0.45 * lunge, 0.0, 0.20 * windup + 0.25 * lunge))
	_add_attack_legs(lunge, 1.0)
func _attack_greatsword(p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	_root_pos_offset.z += 0.30 * lunge - 0.07 * windup
	_root_pos_offset.y += -0.06 * lunge + 0.02 * windup
	_root_rot_offset.x += -0.12 * windup + 0.24 * lunge
	_add_limb_rot(&"arm_r", Vector3(-2.45 * windup - 1.05 * lunge, 0.15 * lunge, 0.40 * windup - 0.70 * lunge))
	_add_limb_rot(&"arm_l", Vector3(-1.55 * windup - 0.85 * lunge, 0.0, 0.35 * windup + 0.30 * lunge))
	_add_attack_legs(lunge, 1.25)

## Shared overhead chop for axe and hammer; mace uses a diagonal variant.
func _attack_chop(p: float, up_r: float, down_r: float, z_wind_r: float, z_down_r: float, up_l: float, down_l: float, z_wind_l: float, z_down_l: float, fwd: float, drop: float, lift: float, lean_back: float, lean_fwd: float, stride: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	_root_pos_offset.z += fwd * lunge - 0.04 * windup
	_root_pos_offset.y += -drop * lunge + lift * windup
	_root_rot_offset.x += lean_back * windup + lean_fwd * lunge
	_add_limb_rot(&"arm_r", Vector3(-up_r * windup - down_r * lunge, 0.0, z_wind_r * windup + z_down_r * lunge))
	_add_limb_rot(&"arm_l", Vector3(-up_l * windup - down_l * lunge, 0.0, z_wind_l * windup + z_down_l * lunge))
	_add_attack_legs(lunge, stride)
func _attack_mace(p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	_root_pos_offset.z += 0.20 * lunge - 0.04 * windup
	_root_pos_offset.y += -0.05 * lunge
	_root_rot_offset.x += -0.08 * windup + 0.22 * lunge
	_root_rot_offset.y += 0.10 * windup - 0.14 * lunge
	_add_limb_rot(&"arm_r", Vector3(-2.25 * windup - 0.75 * lunge, 0.25 * lunge, 0.70 * windup - 0.80 * lunge))
	_add_limb_rot(&"arm_l", Vector3(-0.55 * windup - 0.45 * lunge, 0.0, 0.20 * windup + 0.20 * lunge))
	_add_attack_legs(lunge, 0.9)

## Shared two-handed forward thrust with per-kind reach and arm amplitudes.
func _attack_thrust(p: float, reach: float, back: float, up_r: float, down_r: float, z_wind_r: float, z_down_r: float, up_l: float, down_l: float, z_wind_l: float, z_down_l: float, lean_back: float, lean_fwd: float, stride: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	_root_pos_offset.z += reach * lunge - back * windup
	_root_pos_offset.y += -0.04 * lunge
	_root_rot_offset.x += lean_back * windup + lean_fwd * lunge
	_add_limb_rot(&"arm_r", Vector3(-up_r * windup - down_r * lunge, 0.0, z_wind_r * windup + z_down_r * lunge))
	_add_limb_rot(&"arm_l", Vector3(-up_l * windup - down_l * lunge, 0.0, z_wind_l * windup + z_down_l * lunge))
	_add_attack_legs(lunge, stride)

## Left arm extends holding the bow; right arm draws back and holds, then snaps
## forward past the string at ~58-70% of the cycle.
func _attack_bow(p: float) -> void:
	var draw_ramp: float = smoothstep(0.0, 0.42, p)
	var draw_hold: float = draw_ramp * (1.0 - smoothstep(0.55, 0.60, p))
	var snap: float = smoothstep(0.58, 0.70, p) * (1.0 - smoothstep(0.78, 1.0, p))
	var hold: float = smoothstep(0.0, 0.26, p) * (1.0 - smoothstep(0.84, 1.0, p))
	_root_pos_offset.z += -0.05 * draw_hold + 0.05 * snap
	_root_pos_offset.y += 0.015 * hold - 0.02 * snap
	_root_rot_offset.x += -0.05 * draw_hold + 0.06 * snap
	_root_rot_offset.y += 0.06 * draw_hold - 0.04 * snap
	_add_limb_rot(&"arm_l", Vector3(-0.78 * hold + 0.10 * snap, 0.0, 0.16 * hold))
	_add_limb_rot(&"arm_r", Vector3(-0.85 * hold - 1.35 * draw_hold - 0.55 * snap, 0.35 * draw_hold, -0.55 * draw_hold + 0.20 * snap))
	_add_limb_rot(&"leg_l", Vector3(0.08 * hold, 0.0, 0.0))
	_add_limb_rot(&"leg_r", Vector3(-0.08 * hold, 0.0, 0.0))

## Level two-handed aim with a recoil kick just after mid-cycle.
func _attack_crossbow(p: float) -> void:
	var aim: float = smoothstep(0.0, 0.24, p) * (1.0 - smoothstep(0.84, 1.0, p))
	var fire: float = _pulse(p, 0.42, 0.50, 0.76)
	var sway: float = sin(p * TAU * 2.0) * 0.02 * aim
	_root_pos_offset.z += -0.03 * aim - 0.05 * fire
	_root_pos_offset.y += -0.015 * aim + 0.02 * fire
	_root_rot_offset.x += -0.04 * aim - 0.10 * fire + sway
	_add_limb_rot(&"arm_r", Vector3(-0.95 * aim + 0.24 * fire, 0.16 * fire, 0.10 * aim + sway))
	_add_limb_rot(&"arm_l", Vector3(-1.08 * aim + 0.12 * fire, 0.0, 0.24 * aim))
	_add_limb_rot(&"leg_l", Vector3(0.10 * aim, 0.0, 0.0))
	_add_limb_rot(&"leg_r", Vector3(-0.10 * aim, 0.0, 0.0))

## Raise the staff overhead, then pulse it forward to cast.
func _attack_staff(p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	_root_pos_offset.z += 0.16 * lunge - 0.05 * windup
	_root_pos_offset.y += 0.04 * windup - 0.03 * lunge
	_root_rot_offset.x += -0.10 * windup + 0.14 * lunge
	var shiver: float = sin(p * TAU * 3.0) * 0.06 * lunge
	_add_limb_rot(&"arm_r", Vector3(-1.75 * windup - 1.20 * lunge, 0.0, 0.30 * windup - 0.10 * lunge + shiver))
	_add_limb_rot(&"arm_l", Vector3(-0.85 * windup - 1.05 * lunge, 0.0, 0.25 * windup + 0.22 * lunge))
	_add_attack_legs(lunge, 0.9)

## Overhead whirl then a forward release snap.
func _attack_sling(p: float) -> void:
	var raise: float = smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.80, 1.0, p))
	var whirl: float = sin(p * TAU * 2.5)
	var whirl_fade: float = 1.0 - smoothstep(0.48, 0.56, p)
	var release: float = _pulse(p, 0.54, 0.64, 0.90)
	_root_pos_offset.y += 0.03 * raise - 0.02 * release
	_root_pos_offset.z += 0.05 * release - 0.02 * raise
	_root_rot_offset.x += -0.06 * raise + 0.16 * release
	_root_rot_offset.z += 0.025 * whirl * whirl_fade * raise
	_add_limb_rot(&"arm_r", Vector3(-2.35 * raise + 1.45 * release, 0.55 * whirl * whirl_fade * raise, 0.35 * raise + 0.45 * whirl * whirl_fade * raise - 0.25 * release))
	_add_limb_rot(&"arm_l", Vector3(-0.50 * raise - 0.25 * release, 0.0, 0.30 * raise + 0.15 * release))
	_add_attack_legs(release, 0.8)

## Quick alternating right/left stabs (daggers and dual axes).
func _attack_alternating(p: float, heavy: bool) -> void:
	var scale: float = 1.32 if heavy else 1.0
	var stab_r: float = _pulse(p, 0.10, 0.28, 0.46)
	var stab_l: float = _pulse(p, 0.48, 0.66, 0.84)
	var cock_r: float = _pulse(p, 0.0, 0.10, 0.20)
	var cock_l: float = _pulse(p, 0.38, 0.48, 0.58)
	var bias: float = 0.55 if heavy else 0.0
	_root_pos_offset.z += (0.13 * stab_r + 0.13 * stab_l - 0.035 * (cock_r + cock_l)) * scale
	_root_pos_offset.y += -0.03 * (stab_r + stab_l) * scale
	_root_rot_offset.x += 0.08 * (stab_r + stab_l) * scale
	_root_rot_offset.y += 0.10 * (stab_r - stab_l)
	_add_limb_rot(&"arm_r", Vector3(0.28 * cock_r - 1.25 * stab_r * scale - 0.25 * cock_l - bias * (cock_r + cock_l), 0.25 * stab_r, -0.35 * stab_r * scale))
	_add_limb_rot(&"arm_l", Vector3(0.28 * cock_l - 1.25 * stab_l * scale - 0.25 * cock_r - bias * (cock_r + cock_l), -0.25 * stab_l, 0.35 * stab_l * scale))
	_add_attack_legs(stab_r + stab_l, 0.5 * scale)
func _attack_unarmed(p: float) -> void:
	var jab: float = _pulse(p, 0.14, 0.32, 0.66)
	var cock: float = _pulse(p, 0.0, 0.14, 0.28)
	_root_pos_offset.z += 0.11 * jab - 0.03 * cock
	_root_pos_offset.y += -0.02 * jab
	_root_rot_offset.x += 0.10 * jab - 0.04 * cock
	_root_rot_offset.y += -0.08 * jab
	_add_limb_rot(&"arm_r", Vector3(0.30 * cock - 1.55 * jab, 0.0, -0.22 * jab))
	_add_limb_rot(&"arm_l", Vector3(-0.55 * (jab + cock), 0.0, 0.30 * (jab + cock)))
	_add_attack_legs(jab, 0.8)
func _add_attack_weapon_pose(p: float, kind: StringName, offhand: StringName) -> void:
	_attack_core_pose(p, kind)
	# Offhand items stay braced and steady instead of swinging with the weapon.
	match offhand:
		&"shield":
			_set_limb_rot(&"arm_l", _offhand_hold_offsets(p, Vector3(-0.55, 0.0, -0.12)))
		&"book":
			_set_limb_rot(&"arm_l", _offhand_hold_offsets(p, Vector3(-0.50, 0.0, -0.10)))
		&"banner":
			_set_limb_rot(&"arm_l", _offhand_hold_offsets(p, Vector3(-0.18, 0.0, -0.06)))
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
	if _visual_root != null and is_instance_valid(_visual_root):
		# Yaw stays owned by the host's facing/presentation code; only our own
		# temporary work-facing offset is layered on top and tracked.
		var current_yaw: float = _visual_root.rotation.y - _applied_facing_offset_y
		_visual_root.position = _root_base_pos + _root_pos_offset
		_visual_root.rotation = Vector3(
			_root_base_rot.x + _root_rot_offset.x,
			current_yaw + _facing_offset_y,
			_root_base_rot.z + _root_rot_offset.z
		)
		_applied_facing_offset_y = _facing_offset_y
		var pop: float = 1.0
		if _pop_timer > 0.0:
			var pp: float = 1.0 - _pop_timer / POP_DURATION
			pop = 1.0 + POP_AMPLITUDE * sin(pp * PI) * (1.0 - 0.35 * pp)
		_visual_root.scale = _root_base_scale * maxf(_scale_factor, 0.01) * pop
	for slot: StringName in _limbs.keys():
		var limb: Limb = _limbs.get(slot) as Limb
		if limb == null or limb.node == null or not is_instance_valid(limb.node):
			continue
		limb.node.position = limb.base_pos
		var offset: Vector3 = _limb_offsets.get(slot, Vector3.ZERO) as Vector3
		if (slot == &"arm_l" or slot == &"arm_r") and (_mode == Mode.ATTACK or _attack_timer > 0.0):
			# Authored arms already raised forward (bowmen, crossbowmen, casters)
			# keep their pose instead of stacking a full overhead swing on top.
			var weight: float = clampf(1.0 - maxf(0.0, -limb.base_rot.x - 0.35) / 1.1, 0.2, 1.0)
			offset.x *= weight
		limb.node.rotation = limb.base_rot + offset
		limb.node.scale = limb.base_scale
