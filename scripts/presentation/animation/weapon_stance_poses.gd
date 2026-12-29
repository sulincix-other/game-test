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


## Resolves canonical guard arm targets + weapon aim directions for a kind set.
static func ready_pose(weapon_kind: StringName, offhand_kind: StringName, tool_kind: StringName) -> Dictionary:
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
## arms in guard, and model-space weapon aim requests.
static func apply_ready_stance(
	animator: ProceduralAnimator,
	weapon_kind: StringName,
	offhand_kind: StringName,
	tool_kind: StringName,
	breathe: float = 0.0,
	running: float = 0.0,
) -> void:
	if not has_equipment(weapon_kind, offhand_kind, tool_kind):
		return
	var pose: Dictionary = ready_pose(weapon_kind, offhand_kind, tool_kind)
	animator._add_root_pos(Vector3(0.0, -0.022 + 0.006 * breathe - 0.012 * running, 0.0))
	animator._add_root_rot(Vector3(0.035 + 0.03 * running, 0.0, 0.008 * breathe))
	animator._add_limb_rot(&"leg_l", Vector3(-0.10, 0.0, -0.04))
	animator._add_limb_rot(&"leg_r", Vector3(0.08, 0.0, 0.04))
	animator._add_limb_rot(&"head", Vector3(-0.035, 0.0, 0.0))
	var two_handed: bool = animator.is_two_handed_weapon()
	if not two_handed:
		set_arm_target(animator, &"arm_r", pose["right"] as Vector3)
		set_arm_target(animator, &"arm_l", pose["left"] as Vector3)
	var kind: StringName = pose["kind"] as StringName
	var aim_r: Vector3 = pose["aim_r"] as Vector3
	var aim_l: Vector3 = pose["aim_l"] as Vector3
	# Right-hand items (melee, polearms, staves, slings, tools). The bow is held
	# in the left hand and an offhand-only kit leaves the right hand unarmed.
	if not two_handed and kind != &"bow" and kind != &"unarmed" and offhand_kind != &"banner":
		if aim_r.length_squared() > 0.0001:
			animator._request_weapon_aim(&"right", aim_r)
	elif kind == &"unarmed" and offhand_kind != &"banner":
		pass
	# Left-hand items: bow limbs and offhand weapons; shield/book/banner are
	# auto-braced by the animator's offhand aim handling.
	if not two_handed and (kind == &"bow" or kind == &"dual_axe" or (kind == &"dagger" and offhand_kind == &"none")):
		if aim_l.length_squared() > 0.0001:
			animator._request_weapon_aim(&"left", aim_l)
	elif offhand_kind == &"shield":
		animator._request_weapon_aim(&"left", Vector3(0.0, 1.0, 0.0))
