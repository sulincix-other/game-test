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
	var current_yaw: float = visual_root.rotation.y - applied_facing_offset
	var target_pos: Vector3 = base_pos + pos_offset
	if visual_root.position != target_pos:
		visual_root.position = target_pos
	var target_rot := Vector3(
		base_rot.x + rot_offset.x,
		current_yaw + facing_offset,
		base_rot.z + rot_offset.z
	)
	if visual_root.rotation != target_rot:
		visual_root.rotation = target_rot
	var target_scale: Vector3 = base_scale * maxf(scale_factor, 0.01) * pop
	if visual_root.scale != target_scale:
		visual_root.scale = target_scale
	return facing_offset


static func apply_limbs(
	limbs: Array,
	limb_offsets: Dictionary,
	attack_pose: bool
) -> void:
	for raw_limb: Variant in limbs:
		var limb: Variant = raw_limb
		var node: Node3D = limb.node as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var base_pos: Vector3 = limb.base_pos as Vector3
		if node.position != base_pos:
			node.position = base_pos
		var slot: StringName = limb.slot as StringName
		var offset: Vector3 = limb_offsets.get(slot, Vector3.ZERO) as Vector3
		var base_rot: Vector3 = limb.base_rot as Vector3
		if attack_pose and (slot == &"arm_l" or slot == &"arm_r"):
			# Authored arms already raised forward (bowmen, crossbowmen, casters)
			# keep their pose instead of stacking a full overhead swing on top.
			var weight: float = clampf(1.0 - maxf(0.0, -base_rot.x - 0.35) / 1.1, 0.2, 1.0)
			offset.x *= weight
		var target_rot: Vector3 = base_rot + offset
		if node.rotation != target_rot:
			node.rotation = target_rot
		var base_scale: Vector3 = limb.base_scale as Vector3
		if node.scale != base_scale:
			node.scale = base_scale
