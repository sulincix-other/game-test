class_name UnitGaitRules
extends RefCounted
## Pure, presentation-only walk-gait math shared by [ProceduralAnimator] and the
## animation controllers.
##
## The gait is driven by the host's real horizontal displacement, never by
## gameplay writes: stride phase advances per metre travelled, so blocked or
## idle entities do not walk in place and fast units naturally take quicker
## steps. Amplitude fades smoothly in and out so stopping never snaps a pose.
## Mounted models use a diagonal-pair quadruped gait (front-left with
## rear-right, front-right with rear-left) and keep the rider's legs clamped to
## the saddle. Legless models (ships, siege engines) are left untouched.

const REFERENCE_SPEED: float = 4.6
const MIN_REFERENCE_SPEED: float = 0.5
const MAX_SPEED_RATIO: float = 2.2
const MAX_ENERGY: float = 1.15
## Full stride cycle (two steps) in metres: phase advances TAU per cycle.
const HUMAN_STRIDE_CYCLE_METERS: float = 4.0
const QUAD_STRIDE_CYCLE_METERS: float = 4.6
## Speed sampling window (seconds) keeps amplitude stable when physics and
## render ticks differ in frequency.
const SPEED_WINDOW: float = 0.08
const SPEED_SMOOTH_RATE: float = 14.0
const STOP_SMOOTH_RATE: float = 16.0
const STOP_EPSILON: float = 0.04
const STOP_BLEND_RATIO: float = 0.25
const STOP_RENDER_EPSILON: float = 0.002

const LEG_SWING: float = 0.60
const ARM_SWING: float = 0.52
const TOOL_SWAY: float = 0.10
const HUMAN_BOB: float = 0.045
const HUMAN_LEAN: float = 0.055
const HUMAN_SIDE_SWAY: float = 0.016
const HUMAN_ROLL: float = 0.022

const QUAD_SWING: float = 0.44
const QUAD_BOB: float = 0.032
const QUAD_PITCH: float = 0.028
const QUAD_PITCH_SWAY: float = 0.012
const QUAD_ROLL: float = 0.022

const MOUNT_RIDER_ARM_SCALE: float = 0.38
const RIDER_SWING: float = 0.07
const RIDER_GRIP_Z: float = 0.075


## Displacement tracker owned by a [ProceduralAnimator]. Call [method tick] once
## per advance with the host's current world position.
class Tracker:
	extends RefCounted
	var has_last: bool = false
	var last_position: Vector3 = Vector3.ZERO
	## Smoothed horizontal speed in metres per second.
	var speed: float = 0.0
	## Smoothed speed divided by the host's effective move speed (0 when idle).
	var speed_ratio: float = 0.0
	## Stride phase advance (radians) for the most recent tick.
	var phase_delta: float = 0.0
	var _window_distance: float = 0.0
	var _window_time: float = 0.0
	var _host_3d: Node3D = null
	var _speed_callable: Callable = Callable()

	## Clears history. Pass the host position so teleport-free tracking resumes.
	func reset(host_position: Vector3 = Vector3.ZERO, has_position: bool = false) -> void:
		has_last = has_position
		last_position = host_position
		speed = 0.0
		speed_ratio = 0.0
		phase_delta = 0.0
		_window_distance = 0.0
		_window_time = 0.0

	## Convenience wrapper for animator hosts: samples the host position, its
	## effective speed and the gait cycle (quadruped vs. humanoid).
	func tick_host(host: Node, step: float, quad: bool, allow_motion: bool) -> void:
		var has_pos: bool = host is Node3D and is_instance_valid(host)
		var pos: Vector3 = (host as Node3D).global_position if has_pos else Vector3.ZERO
		var ref_speed: float = UnitGaitRules.resolve_reference_speed(host)
		var cycle: float = UnitGaitRules.QUAD_STRIDE_CYCLE_METERS if quad else UnitGaitRules.HUMAN_STRIDE_CYCLE_METERS
		tick(pos, step, ref_speed, cycle, allow_motion and has_pos)

	## Cached-host tick used by [ProceduralAnimator] in the per-frame hot loop:
	## avoids per-tick get_parent/has_method/call lookups for host speed.
	func tick_cached(step: float, quad: bool, allow_motion: bool) -> void:
		phase_delta = 0.0
		if step <= 0.0:
			return
		if not allow_motion and speed == 0.0 and _window_distance == 0.0 and _window_time == 0.0 and has_last:
			return
		var host_valid: bool = _host_3d != null and is_instance_valid(_host_3d)
		var pos: Vector3 = _host_3d.global_position if host_valid else last_position
		var ref_speed: float = UnitGaitRules.REFERENCE_SPEED
		if _speed_callable.is_valid():
			var value: Variant = _speed_callable.call()
			if value is float or value is int:
				var speed_value: float = float(value)
				if is_finite(speed_value) and speed_value >= MIN_REFERENCE_SPEED:
					ref_speed = speed_value
		var cycle: float = UnitGaitRules.QUAD_STRIDE_CYCLE_METERS if quad else UnitGaitRules.HUMAN_STRIDE_CYCLE_METERS
		tick(pos, step, ref_speed, cycle, allow_motion and host_valid)

	## Re-seeds the last position from [param host] so re-binding or resetting
	## never produces a phantom stride kick.
	func reset_host(host: Node) -> void:
		if host is Node3D and is_instance_valid(host):
			_host_3d = host as Node3D
			var speed_callable: Callable = Callable()
			if host.has_method(&"get_move_speed"):
				speed_callable = Callable(host, &"get_move_speed")
			elif host.has_method(&"get_effective_move_speed"):
				speed_callable = Callable(host, &"get_effective_move_speed")
			_speed_callable = speed_callable
			reset((host as Node3D).global_position, true)
		else:
			_host_3d = null
			_speed_callable = Callable()
			reset()

	## Samples [param host_position] for [param step] seconds. [param allow_motion]
	## is false outside stride-capable modes so residual speed decays cleanly.
	func tick(host_position: Vector3, step: float, reference_speed: float, stride_cycle_meters: float, allow_motion: bool) -> void:
		phase_delta = 0.0
		if step <= 0.0:
			return
		var ref_speed: float = maxf(reference_speed, MIN_REFERENCE_SPEED)
		var moved: float = 0.0
		if has_last:
			var dx: float = host_position.x - last_position.x
			var dz: float = host_position.z - last_position.z
			moved = sqrt(dx * dx + dz * dz)
			var max_step: float = ref_speed * MAX_SPEED_RATIO * step
			if moved > max_step:
				# Teleport / respawn snap: discard the jump instead of kicking the gait.
				moved = 0.0
		last_position = host_position
		has_last = true
		if not allow_motion:
			_window_distance = 0.0
			_window_time = 0.0
			var stop_alpha: float = 1.0 - exp(-step * STOP_SMOOTH_RATE)
			speed = lerpf(speed, 0.0, clampf(stop_alpha, 0.0, 1.0))
			if speed < STOP_EPSILON:
				speed = 0.0
			speed_ratio = clampf(speed / ref_speed, 0.0, MAX_SPEED_RATIO)
			return
		if stride_cycle_meters > 0.0:
			phase_delta = moved * TAU / stride_cycle_meters
		_window_distance += moved
		_window_time += step
		if _window_time >= SPEED_WINDOW or step >= SPEED_WINDOW:
			var window_speed: float = _window_distance / maxf(_window_time, 0.0001)
			var alpha: float = 1.0 - exp(-_window_time * SPEED_SMOOTH_RATE)
			speed = lerpf(speed, window_speed, clampf(alpha, 0.0, 1.0))
			_window_distance = 0.0
			_window_time = 0.0
		if speed < STOP_EPSILON:
			speed = 0.0
		speed_ratio = clampf(speed / ref_speed, 0.0, MAX_SPEED_RATIO)


## Maps the additive mounted-model pivot names to extra animation slots.
## Returns an empty StringName for unrelated nodes.
static func extra_slot_for_node_name(node_name: String) -> StringName:
	var key: String = node_name.to_lower()
	match key:
		"quadlegfl":
			return &"quad_fl"
		"quadlegfr":
			return &"quad_fr"
		"quadlegrl":
			return &"quad_rl"
		"quadlegrr":
			return &"quad_rr"
		"riderlegleft", "riderlegl":
			return &"rider_l"
		"riderlegright", "riderlegr":
			return &"rider_r"
	return &""


## Effective movement speed advertised by the host, or [constant REFERENCE_SPEED].
static func resolve_reference_speed(host: Node) -> float:
	if host != null and is_instance_valid(host):
		for method: StringName in [&"get_move_speed", &"get_effective_move_speed"]:
			if host.has_method(method):
				var value: Variant = host.call(method)
				if value is float or value is int:
					var speed: float = float(value)
					if is_finite(speed) and speed >= MIN_REFERENCE_SPEED:
						return speed
	return REFERENCE_SPEED


## Applies the displacement-driven walk pose for [param amplitude]. Does nothing
## for legless models so ships and siege engines never walk-bob.
static func apply_move_pose(a: ProceduralAnimator, phase: float, amplitude: float, arm_factors: Vector2, limbs: Dictionary) -> void:
	if a == null or amplitude <= STOP_RENDER_EPSILON:
		return
	var quad: bool = limbs.has(&"quad_fl") or limbs.has(&"quad_fr") \
		or limbs.has(&"quad_rl") or limbs.has(&"quad_rr")
	var has_legs: bool = limbs.has(&"leg_l") or limbs.has(&"leg_r")
	var has_rider: bool = limbs.has(&"rider_l") or limbs.has(&"rider_r")
	if not quad and not has_legs and not has_rider:
		return
	var s: float = sin(phase)
	var blend: float = smoothstep(0.0, STOP_BLEND_RATIO, amplitude)
	var energy: float = clampf(amplitude, 0.0, MAX_ENERGY) * blend
	if quad:
		_apply_quad_pose(a, phase, s, energy, arm_factors)
	elif has_legs:
		_apply_humanoid_pose(a, s, energy, arm_factors)
	if has_rider:
		_apply_rider_grip(a, s, energy)


static func _apply_humanoid_pose(a: ProceduralAnimator, s: float, energy: float, arm_factors: Vector2) -> void:
	_apply_root_move(a, Vector3(HUMAN_SIDE_SWAY * s * energy, HUMAN_BOB * absf(s) * energy, 0.0), Vector3(HUMAN_LEAN * energy, 0.0, HUMAN_ROLL * s * energy))
	var offsets: Dictionary = a._limb_offsets
	var legs: float = LEG_SWING * s * energy
	_add_offset(offsets, &"leg_l", Vector3(legs, 0.0, 0.0))
	_add_offset(offsets, &"leg_r", Vector3(-legs, 0.0, 0.0))
	var arms: float = ARM_SWING * s * energy
	_add_offset(offsets, &"arm_l", Vector3(-arms * arm_factors.x, 0.0, 0.02 * s * energy))
	_add_offset(offsets, &"arm_r", Vector3(arms * arm_factors.y, 0.0, -0.02 * s * energy))
	_add_offset(offsets, &"head", Vector3(-0.02 * absf(s) * energy, 0.0, 0.0))
	_add_offset(offsets, &"tool", Vector3(-TOOL_SWAY * s * energy, 0.0, 0.0))


static func _add_offset(offsets: Dictionary, slot: StringName, delta: Vector3) -> void:
	offsets[slot] = (offsets.get(slot, Vector3.ZERO) as Vector3) + delta


static func _apply_root_move(a: ProceduralAnimator, pos_delta: Vector3, rot_delta: Vector3) -> void:
	a._root_pos_offset += pos_delta
	a._root_rot_offset += rot_delta


static func _apply_quad_pose(a: ProceduralAnimator, phase: float, s: float, energy: float, arm_factors: Vector2) -> void:
	var leg: float = QUAD_SWING * s * energy
	_apply_root_move(a, Vector3(0.0, QUAD_BOB * absf(s) * energy, 0.0), Vector3((QUAD_PITCH + QUAD_PITCH_SWAY * sin(phase * 2.0)) * energy, 0.0, QUAD_ROLL * s * energy))
	var offsets: Dictionary = a._limb_offsets
	_add_offset(offsets, &"quad_fl", Vector3(leg, 0.0, 0.0))
	_add_offset(offsets, &"quad_rr", Vector3(leg, 0.0, 0.0))
	_add_offset(offsets, &"quad_fr", Vector3(-leg, 0.0, 0.0))
	_add_offset(offsets, &"quad_rl", Vector3(-leg, 0.0, 0.0))
	var arm: float = ARM_SWING * s * energy * MOUNT_RIDER_ARM_SCALE
	_add_offset(offsets, &"arm_l", Vector3(-arm * arm_factors.x, 0.0, 0.0))
	_add_offset(offsets, &"arm_r", Vector3(arm * arm_factors.y, 0.0, 0.0))
	_add_offset(offsets, &"tool", Vector3(-TOOL_SWAY * s * energy * MOUNT_RIDER_ARM_SCALE, 0.0, 0.0))


static func _apply_rider_grip(a: ProceduralAnimator, s: float, energy: float) -> void:
	var offsets: Dictionary = a._limb_offsets
	var swing: float = RIDER_SWING * s * energy
	_add_offset(offsets, &"rider_l", Vector3(swing, 0.0, RIDER_GRIP_Z * energy))
	_add_offset(offsets, &"rider_r", Vector3(-swing, 0.0, -RIDER_GRIP_Z * energy))
