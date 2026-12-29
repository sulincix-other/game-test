class_name ProceduralPoseWriter
extends RefCounted
## Hot-loop pose writer extracted from [ProceduralAnimator].
##
## Writes the same VisualRoot and limb transforms as the original inline
## implementation but skips redundant Node3D property assignments when a value
## is already identical (idle limbs keep their authored position/scale) and
## iterates the cached limb list instead of allocating `_limbs.keys()` every
## tick. Pose math stays in [ProceduralAnimator]; this helper only writes it.

static func apply_root(
	visual_root: Node3D,
	base_pos: Vector3,
	base_rot: Vector3,
	base_scale: Vector3,
	pos_offset: Vector3,
	rot_offset: Vector3,
	facing_offset: float,
	applied_facing_offset: float,
	scale_factor: float,
	pop: float
) -> float:
	if visual_root == null or not is_instance_valid(visual_root):
		return applied_facing_offset
	var current_rot: Vector3 = visual_root.rotation
	var current_yaw: float = current_rot.y - applied_facing_offset
	var target_pos: Vector3 = base_pos + pos_offset
	if visual_root.position != target_pos:
		visual_root.position = target_pos
	var target_rot := Vector3(
		base_rot.x + rot_offset.x,
		current_yaw + facing_offset,
		base_rot.z + rot_offset.z
	)
	if current_rot != target_rot:
		visual_root.rotation = target_rot
	var target_scale: Vector3 = base_scale * maxf(scale_factor, 0.01) * pop
	if visual_root.scale != target_scale:
		visual_root.scale = target_scale
	return facing_offset


static func apply_limbs(
	limbs: Array,
	limb_offsets: Dictionary,
	_attack_pose: bool = false
) -> void:
	for raw_limb: Variant in limbs:
		var limb: ProceduralAnimator.Limb = raw_limb as ProceduralAnimator.Limb
		var node: Node3D = limb.node
		if node == null or not is_instance_valid(node):
			continue
		var offset: Vector3 = limb_offsets.get(limb.slot, Vector3.ZERO) as Vector3
		var target_rot: Vector3 = limb.base_rot + offset
		if limb.applied_rot != target_rot:
			limb.applied_rot = target_rot
			node.rotation = target_rot


## Returns the YXZ Euler equivalent of [param basis] closest to [param ref] so
## solved wrist offsets never jump between ±PI branches (allocation-free).
static func nearest_euler_equivalent(basis: Basis, ref: Vector3) -> Vector3:
	var base: Vector3 = basis.get_euler()
	var best: Vector3 = _shift_euler_near(base, ref)
	var best_dist: float = best.distance_squared_to(ref)
	var shifted: Vector3 = _shift_euler_near(Vector3(PI - base.x, base.y + PI, PI - base.z), ref)
	var dist: float = shifted.distance_squared_to(ref)
	if dist < best_dist:
		best_dist = dist
		best = shifted
	shifted = _shift_euler_near(Vector3(PI - base.x, base.y - PI, PI - base.z), ref)
	dist = shifted.distance_squared_to(ref)
	if dist < best_dist:
		best = shifted
	return best


static func _shift_euler_near(candidate: Vector3, ref: Vector3) -> Vector3:
	return Vector3(
		candidate.x + roundf((ref.x - candidate.x) / TAU) * TAU,
		candidate.y + roundf((ref.y - candidate.y) / TAU) * TAU,
		candidate.z + roundf((ref.z - candidate.z) / TAU) * TAU,
	)


## Clamps additive arm shoulder offsets to each model's authored range in place.
static func clamp_arm_offsets(limbs: Dictionary, offsets: Dictionary) -> void:
	var arm_l: ProceduralAnimator.Limb = limbs.get(&"arm_l") as ProceduralAnimator.Limb
	if arm_l != null:
		var offset_l: Vector3 = offsets.get(&"arm_l", Vector3.ZERO) as Vector3
		var total_l: float = arm_l.base_rot.x + offset_l.x
		if total_l < -2.72:
			offset_l.x = -2.72 - arm_l.base_rot.x
		elif total_l > 1.15:
			offset_l.x = 1.15 - arm_l.base_rot.x
		if absf(offset_l.x) > 0.000001 or offsets.has(&"arm_l"):
			offsets[&"arm_l"] = offset_l
	var arm_r: ProceduralAnimator.Limb = limbs.get(&"arm_r") as ProceduralAnimator.Limb
	if arm_r != null:
		var offset_r: Vector3 = offsets.get(&"arm_r", Vector3.ZERO) as Vector3
		var total_r: float = arm_r.base_rot.x + offset_r.x
		if total_r < -2.72:
			offset_r.x = -2.72 - arm_r.base_rot.x
		elif total_r > 1.15:
			offset_r.x = 1.15 - arm_r.base_rot.x
		if absf(offset_r.x) > 0.000001 or offsets.has(&"arm_r"):
			offsets[&"arm_r"] = offset_r


## Solves the wrist anchor counter-rotation for any requested weapon aims on
## [param animator].
static func apply_weapon_wrist_targets(animator: ProceduralAnimator) -> void:
	if animator == null or not is_instance_valid(animator):
		return
	if not animator._wrist_axes_ready:
		animator._refresh_wrist_rest_axes()
	if not animator._weapon_aim_l_requested and animator._offhand_kind != &"none" \
			and animator._limbs.has(&"wrist_l"):
		animator._weapon_aim_l = animator._wrist_rest_axis_l
		animator._weapon_aim_l_requested = true
	if animator._weapon_aim_l_requested and animator._limbs.has(&"wrist_l"):
		_solve_wrist_aim(animator, &"wrist_l", &"arm_l", animator._weapon_aim_l, animator._wrist_rest_axis_l)
	if animator._weapon_aim_r_requested and animator._limbs.has(&"wrist_r"):
		_solve_wrist_aim(animator, &"wrist_r", &"arm_r", animator._weapon_aim_r, animator._wrist_rest_axis_r)


static func _solve_wrist_aim(
	animator: ProceduralAnimator, wrist_slot: StringName, arm_slot: StringName,
	target_dir: Vector3, rest_axis: Vector3
) -> void:
	if not animator._limbs.has(wrist_slot):
		return
	var arm_limb: ProceduralAnimator.Limb = animator._limbs.get(arm_slot) as ProceduralAnimator.Limb
	if arm_limb == null:
		return
	var left_side: bool = wrist_slot == &"wrist_l"
	var rest: Vector3 = rest_axis if rest_axis.length_squared() > 0.000001 else Vector3.UP
	var dir: Vector3 = target_dir
	var extra: Basis
	if left_side:
		if animator._wrist_extra_valid_l and animator._wrist_extra_dir_l == dir \
				and animator._wrist_extra_rest_l == rest:
			extra = animator._wrist_extra_basis_l
		else:
			extra = Basis(Quaternion(rest, dir))
			animator._wrist_extra_valid_l = true
			animator._wrist_extra_dir_l = dir
			animator._wrist_extra_rest_l = rest
			animator._wrist_extra_basis_l = extra
	else:
		if animator._wrist_extra_valid_r and animator._wrist_extra_dir_r == dir \
				and animator._wrist_extra_rest_r == rest:
			extra = animator._wrist_extra_basis_r
		else:
			extra = Basis(Quaternion(rest, dir))
			animator._wrist_extra_valid_r = true
			animator._wrist_extra_dir_r = dir
			animator._wrist_extra_rest_r = rest
			animator._wrist_extra_basis_r = extra
	var arm_offset: Vector3 = animator._limb_offsets.get(arm_slot, Vector3.ZERO) as Vector3
	var arm_full: Basis = Basis.from_euler(arm_limb.base_rot + arm_offset)
	var wrist_basis: Basis = arm_full.inverse() * extra * arm_limb.base_basis
	var wrist_q: Quaternion = wrist_basis.get_rotation_quaternion()
	if wrist_q.w < 0.0:
		wrist_q = Quaternion(-wrist_q.x, -wrist_q.y, -wrist_q.z, -wrist_q.w)
	if wrist_q.w < 0.7139:
		var angle: float = 2.0 * acos(clampf(wrist_q.w, -1.0, 1.0))
		if angle > ProceduralAnimator.MAX_WRIST_ANGLE:
			wrist_q = Quaternion.IDENTITY.slerp(
				wrist_q, ProceduralAnimator.MAX_WRIST_ANGLE / maxf(angle, 0.0001)
			)
	var prev: Vector3 = animator._last_wrist_euler_l if left_side else animator._last_wrist_euler_r
	var prev_mode: int = animator._last_wrist_mode_l if left_side else animator._last_wrist_mode_r
	var solved: Vector3 = nearest_euler_equivalent(Basis(wrist_q), prev)
	if animator._wrist_slew_budget > 0.0 and prev_mode == animator._mode:
		var delta: Vector3 = solved - prev
		if delta.length() > animator._wrist_slew_budget:
			solved = prev + delta.normalized() * animator._wrist_slew_budget
	if left_side:
		animator._last_wrist_euler_l = solved
		animator._last_wrist_mode_l = animator._mode
	else:
		animator._last_wrist_euler_r = solved
		animator._last_wrist_mode_r = animator._mode
	animator._limb_offsets[wrist_slot] = solved
