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
	## Host lives under an identity ancestor chain (standard skirmish world),
	## so local position equals world position without a global_transform read.
	var _host_local_fast: bool = false
	var _speed_callable: Callable = Callable()
	var _ref_speed: float = UnitGaitRules.REFERENCE_SPEED
	var _speed_ticks: int = 0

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
	## avoids per-tick get_parent/has_method/call lookups for host speed and
	## inlines the speed/stride integration. Reference speed is re-queried every
	## 30 ticks (~0.5 s) so slow/haste modifiers stay responsive.
	func tick_cached(step: float, quad: bool, allow_motion: bool) -> void:
		phase_delta = 0.0
		if step <= 0.0:
			return
		if not allow_motion and speed == 0.0 and _window_distance == 0.0 and _window_time == 0.0 and has_last:
			return
		var host_valid: bool = _host_3d != null and is_instance_valid(_host_3d)
		var pos: Vector3 = (
			(_host_3d.position if _host_local_fast else _host_3d.global_position)
			if host_valid else last_position
		)
		_speed_ticks += 1
		if _speed_ticks >= 30:
			_speed_ticks = 0
			if _speed_callable.is_valid():
				var value: Variant = _speed_callable.call()
				if value is float or value is int:
					var speed_value: float = float(value)
					if is_finite(speed_value) and speed_value >= MIN_REFERENCE_SPEED:
						_ref_speed = speed_value
		var ref_speed: float = maxf(_ref_speed, MIN_REFERENCE_SPEED)
		var cycle: float = UnitGaitRules.QUAD_STRIDE_CYCLE_METERS if quad else UnitGaitRules.HUMAN_STRIDE_CYCLE_METERS
		var moved: float = 0.0
		if has_last:
			var dx: float = pos.x - last_position.x
			var dz: float = pos.z - last_position.z
			moved = sqrt(dx * dx + dz * dz)
			var max_step: float = ref_speed * MAX_SPEED_RATIO * step
			if moved > max_step:
				moved = 0.0
		last_position = pos
		has_last = true
		var motion_ok: bool = allow_motion and host_valid
		if not motion_ok:
			_window_distance = 0.0
			_window_time = 0.0
			var stop_alpha: float = 1.0 - exp(-step * STOP_SMOOTH_RATE)
			speed = lerpf(speed, 0.0, clampf(stop_alpha, 0.0, 1.0))
			if speed < STOP_EPSILON:
				speed = 0.0
			speed_ratio = clampf(speed / maxf(ref_speed, MIN_REFERENCE_SPEED), 0.0, MAX_SPEED_RATIO)
			return
		phase_delta = moved * TAU / cycle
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
		speed_ratio = clampf(speed / maxf(ref_speed, MIN_REFERENCE_SPEED), 0.0, MAX_SPEED_RATIO)

	static func _identity_ancestors(node: Node) -> bool:
		var current: Node = node
		var guard: int = 0
		while current != null and guard < 10:
			if current is Node3D:
				if (current as Node3D).transform != Transform3D.IDENTITY:
					return false
			current = current.get_parent()
			guard += 1
		return true

	## Re-seeds the last position from [param host] so re-binding or resetting
	## never produces a phantom stride kick.
	func reset_host(host: Node) -> void:
		_speed_ticks = 0
		_ref_speed = UnitGaitRules.REFERENCE_SPEED
		if host is Node3D and is_instance_valid(host):
			_host_3d = host as Node3D
			_host_local_fast = _identity_ancestors(_host_3d.get_parent())
			var speed_callable: Callable = Callable()
			if host.has_method(&"get_move_speed"):
				speed_callable = Callable(host, &"get_move_speed")
			elif host.has_method(&"get_effective_move_speed"):
				speed_callable = Callable(host, &"get_effective_move_speed")
			_speed_callable = speed_callable
			if speed_callable.is_valid():
				var value: Variant = speed_callable.call()
				if value is float or value is int:
					var speed_value: float = float(value)
					if is_finite(speed_value) and speed_value >= MIN_REFERENCE_SPEED:
						_ref_speed = speed_value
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
static func apply_move_pose(a: ProceduralAnimator, phase: float, amplitude: float, arm_factors: Vector2) -> void:
	if a == null or amplitude <= STOP_RENDER_EPSILON:
		return
	var mask: int = a._limb_mask
	var quad: bool = (mask & 960) != 0
	var has_legs: bool = (mask & 12) != 0
	var has_rider: bool = (mask & 3072) != 0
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
	var offsets: Array[Vector3] = a._off
	var legs: float = LEG_SWING * s * energy
	offsets[2] = offsets[2] + Vector3(legs, 0.0, 0.0)
	offsets[3] = offsets[3] + Vector3(-legs, 0.0, 0.0)
	var arms: float = ARM_SWING * s * energy
	offsets[0] = offsets[0] + Vector3(-arms * arm_factors.x, 0.0, 0.02 * s * energy)
	offsets[1] = offsets[1] + Vector3(arms * arm_factors.y, 0.0, -0.02 * s * energy)
	offsets[5] = offsets[5] + Vector3(-0.02 * absf(s) * energy, 0.0, 0.0)
	offsets[4] = offsets[4] + Vector3(-TOOL_SWAY * s * energy, 0.0, 0.0)


static func _apply_root_move(a: ProceduralAnimator, pos_delta: Vector3, rot_delta: Vector3) -> void:
	a._root_pos_offset += pos_delta
	a._root_rot_offset += rot_delta


static func _apply_quad_pose(a: ProceduralAnimator, phase: float, s: float, energy: float, arm_factors: Vector2) -> void:
	var leg: float = QUAD_SWING * s * energy
	_apply_root_move(a, Vector3(0.0, QUAD_BOB * absf(s) * energy, 0.0), Vector3((QUAD_PITCH + QUAD_PITCH_SWAY * sin(phase * 2.0)) * energy, 0.0, QUAD_ROLL * s * energy))
	var offsets: Array[Vector3] = a._off
	offsets[6] = offsets[6] + Vector3(leg, 0.0, 0.0)
	offsets[9] = offsets[9] + Vector3(leg, 0.0, 0.0)
	offsets[7] = offsets[7] + Vector3(-leg, 0.0, 0.0)
	offsets[8] = offsets[8] + Vector3(-leg, 0.0, 0.0)
	var arm: float = ARM_SWING * s * energy * MOUNT_RIDER_ARM_SCALE
	offsets[0] = offsets[0] + Vector3(-arm * arm_factors.x, 0.0, 0.0)
	offsets[1] = offsets[1] + Vector3(arm * arm_factors.y, 0.0, 0.0)
	offsets[4] = offsets[4] + Vector3(-TOOL_SWAY * s * energy * MOUNT_RIDER_ARM_SCALE, 0.0, 0.0)


static func _apply_rider_grip(a: ProceduralAnimator, s: float, energy: float) -> void:
	var offsets: Array[Vector3] = a._off
	var swing: float = RIDER_SWING * s * energy
	offsets[10] = offsets[10] + Vector3(swing, 0.0, RIDER_GRIP_Z * energy)
	offsets[11] = offsets[11] + Vector3(-swing, 0.0, -RIDER_GRIP_Z * energy)
