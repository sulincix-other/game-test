class_name WeaponStancePoses
extends RefCounted
## Weapon-aware procedural ready/idle/move stance for [ProceduralAnimator].
##
## Adds natural guard arms, offhand brace, leg stance and weapon aim requests on
## top of the authored primitive rest pose. Arm targets are absolute model-space
## rotations converted to offsets relative to each limb's authored rest
## rotation, so every humanoid model reaches the same readable guard stance.
## Weapon orientation is delegated to the animator's wrist aim solver through
## [method ProceduralAnimator._request_weapon_aim]. Pure static presentation
## math: no scene lookups beyond the bound limbs, no gameplay writes.

const DEG: float = PI / 180.0


## True when any equipment kind selects a weapon-aware stance.
static func has_equipment(weapon_kind: StringName, offhand_kind: StringName, tool_kind: StringName) -> bool:
	return weapon_kind != &"generic" or offhand_kind != &"none" or tool_kind != &"generic"


## Sets an absolute model-space arm target rotation (degrees) as an offset from
## the limb's authored rest rotation.
static func set_arm_target(animator: ProceduralAnimator, slot: StringName, target_deg: Vector3) -> void:
	var base: Vector3 = animator.get_limb_base_rotation(slot)
	animator._set_limb_rot(slot, target_deg * DEG - base)


static var _ready_pose_cache: Dictionary = {}

## Resolves canonical guard arm targets + weapon aim directions for a kind set.
## Results are cached and shared (read-only): the per-frame hot path calls this
## for every equipped unit.
static func ready_pose(weapon_kind: StringName, offhand_kind: StringName, tool_kind: StringName) -> Dictionary:
	var by_weapon: Dictionary = _ready_pose_cache.get(weapon_kind, {}) as Dictionary
	var by_offhand: Dictionary = by_weapon.get(offhand_kind, {}) as Dictionary
	var cached: Variant = by_offhand.get(tool_kind)
	if cached != null:
		return cached as Dictionary
	var computed: Dictionary = _compute_ready_pose(weapon_kind, offhand_kind, tool_kind)
	if not _ready_pose_cache.has(weapon_kind):
		_ready_pose_cache[weapon_kind] = {}
	by_weapon = _ready_pose_cache[weapon_kind] as Dictionary
	if not by_weapon.has(offhand_kind):
		by_weapon[offhand_kind] = {}
	by_offhand = by_weapon[offhand_kind] as Dictionary
	by_offhand[tool_kind] = computed
	return computed


static func _compute_ready_pose(weapon_kind: StringName, offhand_kind: StringName, tool_kind: StringName) -> Dictionary:
	var right: Vector3 = Vector3(-42.0, 0.0, 16.0)
	var left: Vector3 = Vector3(-44.0, 0.0, -18.0)
	var aim_r: Vector3 = Vector3(0.16, 0.85, 0.50)
	var aim_l: Vector3 = Vector3.ZERO
	var kind: StringName = weapon_kind
	if kind == &"generic" and tool_kind != &"generic":
		kind = tool_kind
	match kind:
		&"sword", &"mace", &"hammer", &"axe":
			right = Vector3(-46.0, 0.0, 16.0)
			aim_r = Vector3(0.16, 0.85, 0.50)
		&"greatsword":
			right = Vector3(-40.0, 0.0, 12.0)
			left = Vector3(-66.0, 0.0, 22.0)
			aim_r = Vector3(0.12, 0.82, 0.56)
		&"spear", &"polearm", &"pitchfork":
			right = Vector3(-38.0, 0.0, 12.0)
			left = Vector3(-62.0, 0.0, 26.0)
			aim_r = Vector3(0.08, 0.70, 0.71)
		&"lance":
			right = Vector3(-40.0, 0.0, 10.0)
			left = Vector3(-42.0, 0.0, -16.0)
			aim_r = Vector3(0.06, 0.68, 0.73)
		&"staff":
			right = Vector3(-42.0, 0.0, 14.0)
			left = Vector3(-62.0, 0.0, 20.0)
			aim_r = Vector3(0.05, 0.92, 0.39)
		&"bow":
			right = Vector3(-28.0, 0.0, 18.0)
			left = Vector3(-58.0, 0.0, -14.0)
			aim_l = Vector3(0.0, 0.96, 0.28)
		&"crossbow":
			right = Vector3(-70.0, 0.0, 12.0)
			left = Vector3(-76.0, 0.0, 20.0)
			aim_r = Vector3(0.0, 0.03, 0.999)
		&"sling":
			right = Vector3(-40.0, 0.0, 20.0)
			left = Vector3(-40.0, 0.0, -16.0)
			aim_r = Vector3(0.10, 0.75, 0.65)
		&"dagger":
			right = Vector3(-42.0, 0.0, 22.0)
			left = Vector3(-48.0, 0.0, -22.0)
			aim_r = Vector3(0.06, -0.55, 0.83)
			aim_l = Vector3(-0.06, -0.55, 0.83)
		&"dual_axe":
			right = Vector3(-44.0, 0.0, 20.0)
			left = Vector3(-46.0, 0.0, -16.0)
			aim_r = Vector3(0.15, 0.85, 0.50)
			aim_l = Vector3(-0.15, 0.85, 0.50)
		&"unarmed":
			right = Vector3(-34.0, 0.0, 16.0)
			left = Vector3(-38.0, 0.0, -16.0)
			aim_r = Vector3.ZERO
		&"pickaxe", &"hoe", &"rod", &"net", &"knife", &"sickle", &"scroll", &"ledger":
			right = Vector3(-40.0, 0.0, 16.0)
			left = Vector3(-50.0, 0.0, 20.0)
			aim_r = Vector3(0.10, 0.72, 0.69)
		_:
			pass
	# Offhand items override the left arm and keep the item upright/braced.
	match offhand_kind:
		&"shield":
			left = Vector3(-54.0, 0.0, -26.0)
			aim_l = Vector3.ZERO
		&"book":
			left = Vector3(-64.0, 0.0, -8.0)
			aim_l = Vector3.ZERO
		&"banner":
			left = Vector3(-30.0, 0.0, -12.0)
			aim_l = Vector3.ZERO
		_:
			pass
	return {"right": right, "left": left, "aim_r": aim_r, "aim_l": aim_l, "kind": kind}


## Applies the ready guard stance: slight crouch/lean, staggered leg stance,
## arms in guard, and model-space weapon aim requests. Static guard targets are
## cached on the animator per equipment/rig set so the per-frame hot path is a
## handful of direct field/dictionary writes.
static func apply_ready_stance(
	animator: ProceduralAnimator,
	weapon_kind: StringName,
	offhand_kind: StringName,
	tool_kind: StringName,
	breathe: float = 0.0,
	running: float = 0.0,
) -> void:
	if not animator._stance_valid:
		if weapon_kind != animator._weapon_kind:
			animator._weapon_kind = weapon_kind
		_prepare_stance(animator)
	if not animator._stance_has_equipment:
		return
	animator._root_pos_offset.y += -0.022 + 0.006 * breathe - 0.012 * running
	animator._root_rot_offset.x += 0.035 + 0.03 * running
	animator._root_rot_offset.z += 0.008 * breathe
	var offsets: Array[Vector3] = animator._off
	offsets[ProceduralAnimator.SLOT_LEG_L] = offsets[ProceduralAnimator.SLOT_LEG_L] + Vector3(-0.10, 0.0, -0.04)
	offsets[ProceduralAnimator.SLOT_LEG_R] = offsets[ProceduralAnimator.SLOT_LEG_R] + Vector3(0.08, 0.0, 0.04)
	offsets[ProceduralAnimator.SLOT_HEAD] = offsets[ProceduralAnimator.SLOT_HEAD] + Vector3(-0.035, 0.0, 0.0)
	if not animator._stance_two_handed:
		offsets[ProceduralAnimator.SLOT_ARM_R] = animator._stance_arm_r
		offsets[ProceduralAnimator.SLOT_ARM_L] = animator._stance_arm_l
	if animator._stance_request_r:
		animator._weapon_aim_r = animator._stance_aim_r
		animator._weapon_aim_r_requested = true
	if animator._stance_request_l:
		animator._weapon_aim_l = animator._stance_aim_l
		animator._weapon_aim_l_requested = true


static func _prepare_stance(animator: ProceduralAnimator) -> void:
	animator._stance_valid = true
	var armed: bool = has_equipment(animator._weapon_kind, animator._offhand_kind, animator._tool_kind)
	animator._stance_has_equipment = armed
	animator._stance_request_l = false
	animator._stance_request_r = false
	if not armed:
		return
	var pose: Dictionary = ready_pose(animator._weapon_kind, animator._offhand_kind, animator._tool_kind)
	var two_handed: bool = animator.is_two_handed_weapon()
	animator._stance_two_handed = two_handed
	if not two_handed:
		var arm_r_base: Vector3 = animator.get_limb_base_rotation(&"arm_r")
		var arm_l_base: Vector3 = animator.get_limb_base_rotation(&"arm_l")
		animator._stance_arm_r = (pose["right"] as Vector3) * DEG - arm_r_base
		animator._stance_arm_l = (pose["left"] as Vector3) * DEG - arm_l_base
	var kind: StringName = pose["kind"] as StringName
	var aim_r: Vector3 = pose["aim_r"] as Vector3
	var aim_l: Vector3 = pose["aim_l"] as Vector3
	var offhand: StringName = animator._offhand_kind
	if not two_handed and kind != &"bow" and kind != &"unarmed" and offhand != &"banner":
		if aim_r.length_squared() > 0.0001 and (animator._limb_mask & 8192) != 0:
			animator._stance_aim_r = aim_r.normalized()
			animator._stance_request_r = true
	if not two_handed and (
		kind == &"bow" or kind == &"dual_axe" or (kind == &"dagger" and offhand == &"none")
	):
		if aim_l.length_squared() > 0.0001 and (animator._limb_mask & 4096) != 0:
			animator._stance_aim_l = aim_l.normalized()
			animator._stance_request_l = true
	elif offhand == &"shield" and (animator._limb_mask & 4096) != 0:
		animator._stance_aim_l = Vector3(0.0, 1.0, 0.0)
		animator._stance_request_l = true
