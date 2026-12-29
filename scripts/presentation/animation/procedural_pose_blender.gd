class_name ProceduralPoseBlender
extends RefCounted
## Deterministic pose crossfade helper for [ProceduralAnimator].
##
## Captures the last applied pose snapshot when a discontinuous presentation
## event happens (mode switch, one-shot retrigger, worker phase reset, equipment
## kind swap, death start) and blends it toward the live target pose over a
## gap-scaled smoothstep window. Steady-state poses are untouched, so cyclic
## motion stays exact; only transitions are softened. Advance only through
## [method advance] so identical call sequences remain deterministic.

## Average angular rate budget (rad/s). Smoothstep peaks at 1.5x this rate, so
## the worst per-step limb delta stays bounded (~0.14 rad at 60 Hz, ~0.28 rad
## at 30 Hz for a 1 rad transition) instead of snapping.
const BLEND_RATE: float = 4.2
const MIN_DURATION: float = 0.10
const MAX_DURATION: float = 0.55
const ROOT_POS_SCALE: float = 1.0
const GAP_EPSILON: float = 0.004

var _has_snapshot: bool = false
var _pending: bool = false
var _active: bool = false
var _elapsed: float = 0.0
var _duration: float = 0.0
var _snap_root_pos: Vector3 = Vector3.ZERO
var _snap_root_rot: Vector3 = Vector3.ZERO
var _snap_limbs: Dictionary = {}


## Clears any pending/active transition without touching the live pose.
func clear() -> void:
	_has_snapshot = false
	_pending = false
	_active = false
	_elapsed = 0.0
	_duration = 0.0
	_snap_limbs.clear()


## Captures [param root_pos], [param root_rot] and [param limbs] as the current
## displayed pose and arms a transition toward the next evaluated target pose.
func capture(root_pos: Vector3, root_rot: Vector3, limbs: Dictionary) -> void:
	_snap_root_pos = root_pos
	_snap_root_rot = root_rot
	_snap_limbs = limbs.duplicate()
	_has_snapshot = true
	_pending = true
	_active = false
	_elapsed = 0.0
	_duration = 0.0


func is_transitioning() -> bool:
	return _pending or _active


## Advances the transition clock. Pending transitions become active at t = 0 so
## the synchronous call that triggered the event still displays the old pose.
func advance(step: float) -> void:
	if _pending:
		_pending = false
		_active = true
		_elapsed = 0.0
	if _active:
		_elapsed += maxf(step, 0.0)


## Blends the live pose stored on [param animator] against the captured
## snapshot in place. No-op when no transition is pending/active.
func apply(animator: ProceduralAnimator) -> void:
	if animator == null or not _has_snapshot:
		return
	if _pending:
		_pending = false
		_active = true
		_elapsed = 0.0
		_duration = _compute_duration(animator._root_pos_offset, animator._root_rot_offset, animator._limb_offsets)
		if _duration <= 0.0:
			_active = false
			_has_snapshot = false
			return
	if not _active:
		return
	if _elapsed >= _duration:
		_active = false
		_has_snapshot = false
		return
	var t: float = clampf(_elapsed / maxf(_duration, 0.0001), 0.0, 1.0)
	var weight: float = smoothstep(0.0, 1.0, t)
	animator._root_pos_offset = _snap_root_pos.lerp(animator._root_pos_offset, weight)
	animator._root_rot_offset = _snap_root_rot.lerp(animator._root_rot_offset, weight)
	var live_limbs: Dictionary = animator._limb_offsets
	for slot: Variant in _snap_limbs.keys():
		var snap_value: Vector3 = _snap_limbs[slot] as Vector3
		var live_value: Vector3 = live_limbs.get(slot, Vector3.ZERO) as Vector3
		var blended: Vector3 = snap_value.lerp(live_value, weight)
		if blended.length_squared() > 0.0000000001:
			live_limbs[slot] = blended
		else:
			live_limbs.erase(slot)
	var snap_keys: Dictionary = _snap_limbs
	for slot: Variant in live_limbs.keys():
		if snap_keys.has(slot):
			continue
		var live_value: Vector3 = live_limbs[slot] as Vector3
		var blended: Vector3 = live_value * weight
		if blended.length_squared() > 0.0000000001:
			live_limbs[slot] = blended
		else:
			live_limbs.erase(slot)


func _compute_duration(root_pos: Vector3, root_rot: Vector3, limbs: Dictionary) -> float:
	var gap: float = 0.0
	gap = maxf(gap, (root_rot - _snap_root_rot).length())
	gap = maxf(gap, (root_pos - _snap_root_pos).length() * ROOT_POS_SCALE)
	for slot: Variant in _snap_limbs.keys():
		var snap_value: Vector3 = _snap_limbs[slot] as Vector3
		var live_value: Vector3 = limbs.get(slot, Vector3.ZERO) as Vector3
		gap = maxf(gap, (live_value - snap_value).length())
	for slot: Variant in limbs.keys():
		if _snap_limbs.has(slot):
			continue
		var live_value: Vector3 = limbs[slot] as Vector3
		gap = maxf(gap, live_value.length())
	if gap <= GAP_EPSILON:
		return 0.0
	return clampf(gap / BLEND_RATE, MIN_DURATION, MAX_DURATION)
