class_name ProceduralAnimatorPoses
extends RefCounted
## Cold-path pose helpers extracted from [ProceduralAnimator] to keep the hot
## animator script inside the 1000-line budget: worker facing assist, hit
## recoil overlay, death topple and wrist rest-axis discovery.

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
	for token: String in ProceduralAnimator.TOOL_TOKENS:
		if key.contains(token):
			return &"tool"
	return &""


## Recursively discovers animation limb pivots (rigged anchors skip the legacy
## separate tool slot). Populates [param limbs] keyed by slot StringName.
static func discover_limbs(parent: Node, limbs: Dictionary) -> void:
	var rigged_root: bool = _has_rig_root(parent)
	for child: Node in parent.get_children():
		if child.has_meta(HandAttachmentRig.META_EQUIPMENT_ATTACHED):
			continue
		if child is Node3D and is_instance_valid(child):
			if child.has_meta(HandAttachmentRig.META_RIG_INFO):
				discover_limbs(child, limbs)
				continue
			var slot: StringName = slot_for_node_name(String(child.name))
			if slot == &"":
				slot = UnitGaitRules.extra_slot_for_node_name(String(child.name))
			if slot == &"tool" and rigged_root:
				continue
			if not slot.is_empty() and not limbs.has(slot):
				var created_limb: ProceduralAnimator.Limb = make_limb(child as Node3D)
				created_limb.slot = slot
				created_limb.slot_index = int(ProceduralAnimator.SLOT_INDEX[slot])
				limbs[slot] = created_limb
		discover_limbs(child, limbs)


static func _has_rig_root(node: Node) -> bool:
	var current: Node = node
	var guard: int = 0
	while current != null and guard < 8:
		if current.has_meta(HandAttachmentRig.META_RIG_INFO):
			return HandAttachmentRig.is_applied(current as Node3D) if current is Node3D else false
		current = current.get_parent()
		guard += 1
	return false


static func make_limb(node: Node3D) -> ProceduralAnimator.Limb:
	var limb: ProceduralAnimator.Limb = ProceduralAnimator.Limb.new()
	limb.node = node
	limb.base_pos = node.position
	limb.base_rot = node.rotation
	limb.base_basis = Basis.from_euler(limb.base_rot)
	limb.applied_rot = limb.base_rot
	limb.base_scale = node.scale
	return limb


static func normalize_kind(kind: StringName, fallback: StringName) -> StringName:
	var text: String = String(kind).strip_edges().to_lower()
	if text.is_empty() or text == "generic":
		return fallback
	return StringName(text)


static func resolve_rig_model(visual_root: Node3D) -> Node3D:
	if visual_root == null or not is_instance_valid(visual_root):
		return null
	if HandAttachmentRig.is_applied(visual_root):
		return visual_root
	for child: Node in visual_root.get_children():
		if child is Node3D and HandAttachmentRig.is_applied(child as Node3D):
			return child as Node3D
	return null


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


## Shared per-(model, equipment, cycle phase) attack pose cache: synchronized
## formations replay identical pose math; wrists still solve per animator.
static var _attack_pose_cache: Dictionary = {}
static var _attack_pose_cache_count: int = 0


static func apply_attack_pose_cached(a: ProceduralAnimator) -> void:
	if a._attack_pose_model_key.is_empty():
		a._attack_pose_model_key = String(a.get_meta(&"procedural_animation_model_key", &""))
	var model_key: String = a._attack_pose_model_key
	var p: float = fmod(a._mode_time, ProceduralAnimator.ATTACK_CYCLE) / ProceduralAnimator.ATTACK_CYCLE
	# Quantize phase to 64 steps/cycle (11.7 ms): keeps swing motion smooth while
	# letting desynced formations share cached entries (raw float keys missed).
	var phase_step: int = int(p * 64.0)
	if phase_step > 63:
		phase_step = 63
	elif phase_step < 0:
		phase_step = 0
	p = float(phase_step) / 64.0
	if model_key.is_empty():
		WeaponStancePoses.apply_ready_stance(a, a._weapon_kind, a._offhand_kind, a._tool_kind, 0.0)
		a._add_attack_pose(p)
		return
	if a._attack_pose_equip_key.is_empty():
		a._attack_pose_equip_key = "%s|%s|%s" % [
			String(a._weapon_kind), String(a._offhand_kind), String(a._tool_kind)
		]
	var equip_key: String = a._attack_pose_equip_key
	var by_equip: Dictionary = _attack_pose_cache.get(model_key, {}) as Dictionary
	if by_equip.is_empty():
		_attack_pose_cache[model_key] = by_equip
	var entries: Dictionary = by_equip.get(equip_key, {}) as Dictionary
	if entries.is_empty():
		by_equip[equip_key] = entries
	var cached: Variant = entries.get(p)
	if cached != null:
		var entry: Array = cached as Array
		a._root_pos_offset = entry[0] as Vector3
		a._root_rot_offset = entry[1] as Vector3
		var cached_off: Array = entry[2] as Array
		var off: Array[Vector3] = a._off
		for slot_index: int in range(ProceduralAnimator.SLOT_COUNT):
			off[slot_index] = cached_off[slot_index] as Vector3
		a._weapon_aim_l = entry[3] as Vector3
		a._weapon_aim_l_requested = bool(entry[4])
		a._weapon_aim_r = entry[5] as Vector3
		a._weapon_aim_r_requested = bool(entry[6])
		a._attack_pose_entry = entry
		return
	WeaponStancePoses.apply_ready_stance(a, a._weapon_kind, a._offhand_kind, a._tool_kind, 0.0)
	a._add_attack_pose(p)
	var off_copy: Array = []
	off_copy.resize(ProceduralAnimator.SLOT_COUNT)
	for slot_index: int in range(ProceduralAnimator.SLOT_COUNT):
		off_copy[slot_index] = a._off[slot_index]
	var entry: Array = [
		a._root_pos_offset, a._root_rot_offset, off_copy,
		a._weapon_aim_l, a._weapon_aim_l_requested, a._weapon_aim_r, a._weapon_aim_r_requested,
		null, null,
	]
	entries[p] = entry
	a._attack_pose_entry = entry
	_attack_pose_cache_count += 1
	if _attack_pose_cache_count > 8192:
		_attack_pose_cache.clear()
		_attack_pose_cache_count = 0


## Verified steady-idle/blend advance called from the controller fast path after
## it already checked mode IDLE, idle_off_valid, timers zero and non-ship.
static func try_advance_idle_controller(a: ProceduralAnimator, step: float) -> bool:
	if a._sync_hook.is_valid() or a._blender._pending:
		return false
	var vroot: Node3D = a._visual_root
	if vroot == null or vroot.scale != a._root_base_scale:
		return false
	if a._has_facing_target or a._facing_offset_y != 0.0 or a._applied_facing_offset_y != 0.0:
		return false
	if a._scale_factor != 1.0:
		return false
	if a._gait != null and (a._gait.speed != 0.0 or a._gait._window_time != 0.0):
		return false
	if not a._blender._active and not a._idle_cache_valid:
		return false
	a._mode_time += step
	var breathe: float = sin(a._mode_time * ProceduralAnimator.BREATH_RATE + a._phase_offset) - a._phase_sin
	a._root_pos_offset = a._idle_pos_base + a._idle_pos_amp * breathe
	a._root_rot_offset = a._idle_rot_base + a._idle_rot_amp * breathe
	if a._blender._active:
		var off: Array[Vector3] = a._off
		for slot_index: int in range(ProceduralAnimator.SLOT_COUNT):
			off[slot_index] = a._idle_off_cache[slot_index]
		a._blender.advance(step)
		a._blender.apply(a)
		a._idle_cache_valid = not a._blender._active and not a._blender._pending
		a._apply_transforms()
		return true
	ProceduralPoseWriter.apply_idle_root(
		vroot, a._root_base_pos, a._root_base_rot, a._root_pos_offset, a._root_rot_offset
	)
	return true
