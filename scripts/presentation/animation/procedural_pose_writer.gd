class_name ProceduralPoseWriter
extends RefCounted
## Hot-loop pose writer extracted from [ProceduralAnimator].
##
## Writes the same VisualRoot and limb transforms as the original inline
## implementation but skips redundant Node3D property assignments when a value
## is already identical (idle limbs keep their authored position/scale) and
## iterates the cached limb list instead of allocating `_limbs.keys()` every
## tick. Pose math stays in [ProceduralAnimator]; this helper only writes it.
## Limb offsets are stored in a dense slot-indexed [Array] on the animator, so
## writers and this loop avoid per-limb Dictionary hashing.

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
	if scale_factor == 1.0 and pop == 1.0:
		if base_scale != Vector3.ONE and visual_root.scale != base_scale:
			visual_root.scale = base_scale
	else:
		var target_scale: Vector3 = base_scale * maxf(scale_factor, 0.01) * pop
		if visual_root.scale != target_scale:
			visual_root.scale = target_scale
	return facing_offset


## Steady-IDLE root writer: no facing offset, pop, or scale change. Keeps the
## VisualRoot yaw authored by gameplay and only updates breathing offsets.
static func apply_idle_root(
	visual_root: Node3D,
	base_pos: Vector3,
	base_rot: Vector3,
	pos_offset: Vector3,
	rot_offset: Vector3
) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	var target_pos: Vector3 = base_pos + pos_offset
	if visual_root.position != target_pos:
		visual_root.position = target_pos
	var current_rot: Vector3 = visual_root.rotation
	var target_x: float = base_rot.x + rot_offset.x
	var target_z: float = base_rot.z + rot_offset.z
	if current_rot.x != target_x or current_rot.z != target_z:
		visual_root.rotation = Vector3(target_x, current_rot.y, target_z)


static func apply_limbs(
	limbs: Array,
	offsets: Array[Vector3],
	_attack_pose: bool = false
) -> void:
	for limb: ProceduralAnimator.Limb in limbs:
		var node: Node3D = limb.node
		if node == null or not is_instance_valid(node):
			continue
		var target_rot: Vector3 = limb.base_rot + offsets[limb.slot_index]
		if limb.applied_rot != target_rot:
			limb.applied_rot = target_rot
			node.rotation = target_rot


## Returns the YXZ Euler equivalent of [param basis] closest to [param ref] so
## solved wrist offsets never jump between ±PI branches (allocation-free scalar
## implementation of the original three-candidate shift search).
static func nearest_euler_equivalent(basis: Basis, ref: Vector3) -> Vector3:
	return nearest_euler_equivalent_from_euler(basis.get_euler(), ref)


## Same as [method nearest_euler_equivalent] when the basis Euler angles are
## already available (cached attack pose wrist templates skip Basis.get_euler).
static func nearest_euler_equivalent_from_euler(e: Vector3, ref: Vector3) -> Vector3:
	var rx: float = ref.x
	var ry: float = ref.y
	var rz: float = ref.z
	var ex: float = e.x
	var ey: float = e.y
	var ez: float = e.z
	if absf(ex) < 1.3 and absf(rx) < 1.3:
		return Vector3(
			ex + roundf((rx - ex) / TAU) * TAU,
			ey + roundf((ry - ey) / TAU) * TAU,
			ez + roundf((rz - ez) / TAU) * TAU
		)
	var bx: float = ex + roundf((rx - ex) / TAU) * TAU
	var by: float = ey + roundf((ry - ey) / TAU) * TAU
	var bz: float = ez + roundf((rz - ez) / TAU) * TAU
	var dx: float = bx - rx
	var dy: float = by - ry
	var dz: float = bz - rz
	var best_dist: float = dx * dx + dy * dy + dz * dz
	var best_x: float = bx
	var best_y: float = by
	var best_z: float = bz
	# Alternate branch (PI - x, y ± PI, PI - z); x/z shifts are shared.
	var ax: float = PI - ex
	var az: float = PI - ez
	var sx: float = ax + roundf((rx - ax) / TAU) * TAU
	var sz: float = az + roundf((rz - az) / TAU) * TAU
	dx = sx - rx
	dz = sz - rz
	var base_xz: float = dx * dx + dz * dz
	var ay: float = ey + PI
	by = ay + roundf((ry - ay) / TAU) * TAU
	dy = by - ry
	var dist: float = base_xz + dy * dy
	if dist < best_dist:
		best_dist = dist
		best_x = sx
		best_y = by
		best_z = sz
	ay = ey - PI
	by = ay + roundf((ry - ay) / TAU) * TAU
	dy = by - ry
	dist = base_xz + dy * dy
	if dist < best_dist:
		best_x = sx
		best_y = by
		best_z = sz
	return Vector3(best_x, best_y, best_z)


## Clamps additive arm shoulder offsets to each model's authored range in place.
static func clamp_arm_offsets(offsets: Array, limb_mask: int, base_l: Vector3, base_r: Vector3) -> void:
	if (limb_mask & 1) != 0:
		var off_l: Vector3 = offsets[ProceduralAnimator.SLOT_ARM_L] as Vector3
		var total_l: float = base_l.x + off_l.x
		if total_l < -2.72:
			off_l.x = -2.72 - base_l.x
			offsets[ProceduralAnimator.SLOT_ARM_L] = off_l
		elif total_l > 1.15:
			off_l.x = 1.15 - base_l.x
			offsets[ProceduralAnimator.SLOT_ARM_L] = off_l
	if (limb_mask & 2) != 0:
		var off_r: Vector3 = offsets[ProceduralAnimator.SLOT_ARM_R] as Vector3
		var total_r: float = base_r.x + off_r.x
		if total_r < -2.72:
			off_r.x = -2.72 - base_r.x
			offsets[ProceduralAnimator.SLOT_ARM_R] = off_r
		elif total_r > 1.15:
			off_r.x = 1.15 - base_r.x
			offsets[ProceduralAnimator.SLOT_ARM_R] = off_r


## Solves the wrist anchor counter-rotation for any requested weapon aims on
## [param animator].
static func apply_weapon_wrist_targets(animator: ProceduralAnimator) -> void:
	if animator == null or not is_instance_valid(animator):
		return
	if not animator._wrist_axes_ready:
		animator._refresh_wrist_rest_axes()
	var mask: int = animator._limb_mask
	var has_l: bool = (mask & 4096) != 0
	var req_l: bool = animator._weapon_aim_l_requested
	if not req_l and animator._offhand_kind != &"none" and has_l:
		animator._weapon_aim_l = animator._wrist_rest_axis_l
		animator._weapon_aim_l_requested = true
		req_l = true
	var offsets: Array[Vector3] = animator._off
	if req_l and has_l:
		var arm_l_total: Vector3 = animator._arm_l_base + offsets[0]
		if animator._wc_valid_l and animator._wc_arm_l == arm_l_total \
				and animator._wc_dir_l == animator._weapon_aim_l \
				and animator._wc_rest_l == animator._wrist_rest_axis_l:
			offsets[12] = animator._wc_out_l
			animator._last_wrist_mode_l = animator._mode
		elif not _try_cached_wrist_aim(
			animator, true, arm_l_total, animator._weapon_aim_l, animator._wrist_rest_axis_l
		):
			_solve_wrist_aim(animator, true, animator._weapon_aim_l, animator._wrist_rest_axis_l)
	if animator._weapon_aim_r_requested and (mask & 8192) != 0:
		var arm_r_total: Vector3 = animator._arm_r_base + offsets[1]
		if animator._wc_valid_r and animator._wc_arm_r == arm_r_total \
				and animator._wc_dir_r == animator._weapon_aim_r \
				and animator._wc_rest_r == animator._wrist_rest_axis_r:
			offsets[13] = animator._wc_out_r
			animator._last_wrist_mode_r = animator._mode
		elif not _try_cached_wrist_aim(
			animator, false, arm_r_total, animator._weapon_aim_r, animator._wrist_rest_axis_r
		):
			_solve_wrist_aim(animator, false, animator._weapon_aim_r, animator._wrist_rest_axis_r)


## Reuses the shared attack pose cache's precomputed wrist Euler template for
## synchronized formations. The template is validated against the arm pose,
## aim direction and rest axis so mismatched rigs fall back to a full solve.
static func _try_cached_wrist_aim(
	animator: ProceduralAnimator, left_side: bool,
	arm_total: Vector3, target_dir: Vector3, rest_axis: Vector3
) -> bool:
	var entry_variant: Variant = animator._attack_pose_entry
	if not (entry_variant is Array):
		return false
	var entry: Array = entry_variant as Array
	var index: int = 7 if left_side else 8
	if index >= entry.size():
		return false
	var template_variant: Variant = entry[index]
	if not (template_variant is Array):
		return false
	var template: Array = template_variant as Array
	if template.size() < 4:
		return false
	var rest: Vector3 = rest_axis if rest_axis.length_squared() > 0.000001 else Vector3.UP
	if (template[0] as Vector3) != arm_total or (template[1] as Vector3) != target_dir \
			or (template[2] as Vector3) != rest:
		return false
	_finalize_wrist_aim(animator, left_side, arm_total, target_dir, rest, template[3] as Vector3)
	return true


static func _store_wrist_template(
	animator: ProceduralAnimator, left_side: bool, arm_total: Vector3,
	target_dir: Vector3, rest: Vector3, basis_euler: Vector3
) -> void:
	var entry_variant: Variant = animator._attack_pose_entry
	if not (entry_variant is Array):
		return
	var entry: Array = entry_variant as Array
	var index: int = 7 if left_side else 8
	if index >= entry.size() or entry[index] != null:
		return
	entry[index] = [arm_total, target_dir, rest, basis_euler]


static func _solve_wrist_aim(
	animator: ProceduralAnimator, left_side: bool, target_dir: Vector3, rest_axis: Vector3
) -> void:
	var arm_bit: int = 1 if left_side else 2
	if (animator._limb_mask & arm_bit) == 0:
		return
	var arm_idx: int = 0 if left_side else 1
	var wrist_idx: int = 12 if left_side else 13
	var arm_base: Vector3 = animator._arm_l_base if left_side else animator._arm_r_base
	var arm_total: Vector3 = arm_base + (animator._off[arm_idx] as Vector3)
	var rest: Vector3 = rest_axis if rest_axis.length_squared() > 0.000001 else Vector3.UP
	# Exact cached solve: arm pose + aim direction + rest axis unchanged since a
	# previous non-slew-clamped solve. Covers steady guard/offhand/walk frames.
	if left_side:
		if animator._wc_valid_l and animator._wc_arm_l == arm_total:
			if animator._wc_dir_l == target_dir and animator._wc_rest_l == rest:
				animator._off[12] = animator._wc_out_l
				animator._last_wrist_mode_l = animator._mode
				return
	else:
		if animator._wc_valid_r and animator._wc_arm_r == arm_total:
			if animator._wc_dir_r == target_dir and animator._wc_rest_r == rest:
				animator._off[13] = animator._wc_out_r
				animator._last_wrist_mode_r = animator._mode
				return
	# Cache the aim rotation premultiplied by the arm rest basis: the arm rest
	# basis is fixed per rig, so repeated walking swings with steady aim reuse
	# one basis multiply per solve.
	var arm_basis: Basis = animator._arm_l_basis if left_side else animator._arm_r_basis
	var extra: Basis
	if left_side:
		if animator._wrist_extra_valid_l and animator._wrist_extra_dir_l == target_dir \
				and animator._wrist_extra_rest_l == rest:
			extra = animator._wrist_extra_basis_l
		else:
			extra = Basis(Quaternion(rest, target_dir)) * arm_basis
			animator._wrist_extra_valid_l = true
			animator._wrist_extra_dir_l = target_dir
			animator._wrist_extra_rest_l = rest
			animator._wrist_extra_basis_l = extra
	else:
		if animator._wrist_extra_valid_r and animator._wrist_extra_dir_r == target_dir \
				and animator._wrist_extra_rest_r == rest:
			extra = animator._wrist_extra_basis_r
		else:
			extra = Basis(Quaternion(rest, target_dir)) * arm_basis
			animator._wrist_extra_valid_r = true
			animator._wrist_extra_dir_r = target_dir
			animator._wrist_extra_rest_r = rest
			animator._wrist_extra_basis_r = extra
	var arm_full: Basis = Basis.from_euler(arm_total)
	var wrist_basis: Basis = arm_full.transposed() * extra
	# trace = 1 + 2 cos(angle): skip quaternion/acos work when under the clamp.
	if wrist_basis.x.x + wrist_basis.y.y + wrist_basis.z.z < 1.0416:
		var wrist_q: Quaternion = wrist_basis.get_rotation_quaternion()
		if wrist_q.w < 0.0:
			wrist_q = Quaternion(-wrist_q.x, -wrist_q.y, -wrist_q.z, -wrist_q.w)
		if wrist_q.w < 0.7139:
			var angle: float = 2.0 * acos(clampf(wrist_q.w, -1.0, 1.0))
			if angle > ProceduralAnimator.MAX_WRIST_ANGLE:
				wrist_q = Quaternion.IDENTITY.slerp(
					wrist_q, ProceduralAnimator.MAX_WRIST_ANGLE / maxf(angle, 0.0001)
				)
				wrist_basis = Basis(wrist_q)
	var basis_euler: Vector3 = wrist_basis.get_euler()
	_store_wrist_template(animator, left_side, arm_total, target_dir, rest, basis_euler)
	_finalize_wrist_aim(animator, left_side, arm_total, target_dir, rest, basis_euler)


static func _finalize_wrist_aim(
	animator: ProceduralAnimator, left_side: bool, arm_total: Vector3,
	target_dir: Vector3, rest: Vector3, basis_euler: Vector3
) -> void:
	var prev: Vector3 = animator._last_wrist_euler_l if left_side else animator._last_wrist_euler_r
	var prev_mode: int = animator._last_wrist_mode_l if left_side else animator._last_wrist_mode_r
	var solved: Vector3 = nearest_euler_equivalent_from_euler(basis_euler, prev)
	var clamped: bool = false
	var budget: float = animator._wrist_slew_budget
	if budget > 0.0 and prev_mode == animator._mode:
		var ddx: float = solved.x - prev.x
		var ddy: float = solved.y - prev.y
		var ddz: float = solved.z - prev.z
		var d2: float = ddx * ddx + ddy * ddy + ddz * ddz
		if d2 > budget * budget:
			var inv: float = budget / sqrt(d2)
			solved = Vector3(prev.x + ddx * inv, prev.y + ddy * inv, prev.z + ddz * inv)
			clamped = true
	if left_side:
		animator._last_wrist_euler_l = solved
		animator._last_wrist_mode_l = animator._mode
		animator._off[12] = solved
		animator._wc_valid_l = not clamped
		animator._wc_arm_l = arm_total
		animator._wc_dir_l = target_dir
		animator._wc_rest_l = rest
		animator._wc_out_l = solved if not clamped else Vector3.INF
	else:
		animator._last_wrist_euler_r = solved
		animator._last_wrist_mode_r = animator._mode
		animator._off[13] = solved
		animator._wc_valid_r = not clamped
		animator._wc_arm_r = arm_total
		animator._wc_dir_r = target_dir
		animator._wc_rest_r = rest
		animator._wc_out_r = solved if not clamped else Vector3.INF
