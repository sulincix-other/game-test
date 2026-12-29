class_name ProceduralAnimatorPoses
extends RefCounted
## Cold-path pose helpers extracted from [ProceduralAnimator] to keep the hot
## animator script inside the 1000-line budget: worker facing assist, hit
## recoil overlay, death topple and wrist rest-axis discovery.

## Presentation-only facing assist smoothing (workers aiming at their target).
static func advance_facing_offset(a: ProceduralAnimator, step: float) -> void:
	if not a._has_facing_target and is_zero_approx(a._facing_offset_y):
		a._facing_offset_y = 0.0
		return
	var host_yaw: float = 0.0
	var parent_node: Node = a.get_parent()
	if parent_node is Node3D and is_instance_valid(parent_node):
		host_yaw = (parent_node as Node3D).global_rotation.y
	var target: float = 0.0
	if a._has_facing_target:
		target = wrapf(a._facing_target_yaw - host_yaw, -PI, PI)
	if is_zero_approx(target) and is_zero_approx(a._facing_offset_y):
		a._facing_offset_y = 0.0
		return
	if step <= 0.0:
		return
	var rate: float = 1.0 - exp(-step * (14.0 if a._has_facing_target else 10.0))
	var delta: float = wrapf(target - a._facing_offset_y, -PI, PI) * clampf(rate, 0.0, 1.0)
	var max_step: float = ProceduralAnimator.FACING_MAX_TURN_RATE * step
	if absf(delta) > max_step:
		delta = signf(delta) * max_step
	a._facing_offset_y += delta
	if absf(wrapf(target - a._facing_offset_y, -PI, PI)) < 0.0005 and is_zero_approx(target):
		a._facing_offset_y = 0.0


static func add_hit_pose(a: ProceduralAnimator, p: float) -> void:
	var amp: float = sin(clampf(p, 0.0, 1.0) * PI)
	a._root_pos_offset.z += -0.11 * amp
	a._root_pos_offset.y += 0.02 * amp
	a._root_rot_offset.x += -0.18 * amp
	var off: Array[Vector3] = a._off
	off[ProceduralAnimator.SLOT_HEAD] = off[ProceduralAnimator.SLOT_HEAD] + Vector3(-0.30 * amp, 0.0, 0.0)
	off[ProceduralAnimator.SLOT_ARM_L] = off[ProceduralAnimator.SLOT_ARM_L] + Vector3(0.25 * amp, 0.0, 0.30 * amp)
	off[ProceduralAnimator.SLOT_ARM_R] = off[ProceduralAnimator.SLOT_ARM_R] + Vector3(0.20 * amp, 0.0, -0.30 * amp)


static func pose_dead(a: ProceduralAnimator, t: float) -> void:
	var fall: float = clampf(t / ProceduralAnimator.DEATH_FALL_DURATION, 0.0, 1.0)
	var eased: float = fall * fall
	var settle_in: float = clampf(
		(t - ProceduralAnimator.DEATH_FALL_DURATION) / ProceduralAnimator.DEATH_SETTLE_DURATION, 0.0, 1.0
	)
	var wobble: float = 0.0
	if settle_in > 0.0 and settle_in < 1.0:
		wobble = sin(settle_in * PI * 2.0) * (1.0 - settle_in) * 0.06
	a._root_rot_offset.x += ProceduralAnimator.FALL_ANGLE * eased + wobble
	a._root_pos_offset.y += 0.05 * eased
	var off: Array[Vector3] = a._off
	off[ProceduralAnimator.SLOT_ARM_L] = off[ProceduralAnimator.SLOT_ARM_L] + Vector3(0.0, 0.0, 0.45 * eased)
	off[ProceduralAnimator.SLOT_ARM_R] = off[ProceduralAnimator.SLOT_ARM_R] + Vector3(0.0, 0.0, -0.45 * eased)
	off[ProceduralAnimator.SLOT_HEAD] = off[ProceduralAnimator.SLOT_HEAD] + Vector3(0.25 * eased, 0.0, 0.0)


## Re-discovers hand rig wrist rest axes (rare: configure / equipment swap).
static func refresh_wrist_rest_axes(a: ProceduralAnimator) -> void:
	a._stance_valid = false
	a._wrist_extra_valid_l = false
	a._wrist_extra_valid_r = false
	a._wc_valid_l = false
	a._wc_valid_r = false
	a._wrist_rest_axis_l = Vector3.UP
	a._wrist_rest_axis_r = Vector3.UP
	a._two_handed_weapon = false
	var rig_model: Node3D = a._resolve_rig_model()
	if rig_model != null:
		var raw_l: Vector3 = HandAttachmentRig.get_wrist_rest_axis(rig_model, &"left")
		var raw_r: Vector3 = HandAttachmentRig.get_wrist_rest_axis(rig_model, &"right")
		a._wrist_rest_axis_l = raw_l.normalized() if raw_l.length_squared() > 0.000001 else Vector3.UP
		a._wrist_rest_axis_r = raw_r.normalized() if raw_r.length_squared() > 0.000001 else Vector3.UP
		var info: Dictionary = HandAttachmentRig.get_rig_info(rig_model)
		if bool(info.get("applied", false)):
			var primary: StringName = info.get("primary_hand", &"right") as StringName
			var weapon_count: int = (info.get("profile_weapon_nodes", []) as Array).size()
			a._two_handed_weapon = primary == &"both" and weapon_count == 1
			if not a._two_handed_weapon and a._offhand_kind == &"none":
				a._two_handed_weapon = a._weapon_kind == &"polearm" or a._weapon_kind == &"greatsword" or a._weapon_kind == &"hammer"
	a._wrist_axes_ready = true


## Arm swing multipliers for MOVE, cached on the animator per equipment set.
## Legacy dummy models (generic kinds, no equipment) return (1, 1).
static func move_swing_factors(weapon_kind: StringName, offhand_kind: StringName, tool_kind: StringName) -> Vector2:
	if weapon_kind == &"generic" and offhand_kind == &"none" and tool_kind == &"generic":
		return Vector2(1.0, 1.0)
	var left: float = 1.0
	var right: float = 1.0
	if offhand_kind == &"shield" or offhand_kind == &"book" or offhand_kind == &"banner":
		left = 0.25
	if weapon_kind == &"bow":
		left = 0.30
	elif weapon_kind == &"crossbow":
		left = 0.40
		right = 0.35
	elif weapon_kind == &"staff" or weapon_kind == &"lance" or weapon_kind == &"unarmed":
		right = 0.35
	elif weapon_kind == &"spear" or weapon_kind == &"polearm" or weapon_kind == &"pitchfork":
		right = 0.45
	elif weapon_kind != &"generic":
		right = 0.55
	if tool_kind != &"generic" and weapon_kind == &"generic":
		right = 0.45
	return Vector2(left, right)
