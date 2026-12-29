class_name ProceduralAttackPoses
extends RefCounted
## Weapon-kind ATTACK pose library for [ProceduralAnimator].
##
## Pure static offset writers. Offsets are additive on top of the authored arm
## rest poses; weapon orientation is driven through model-space aim requests
## (wrist anchors solved by the animator) so blades, poles, bows and crossbows
## arc forward naturally instead of inheriting the shoulder pitch backward.
## Hot loop: writes the animator's dense slot-indexed offset array directly.

const POSED_WEAPON_KINDS: Dictionary = {
	&"sword": true, &"greatsword": true, &"axe": true, &"mace": true, &"hammer": true,
	&"spear": true, &"polearm": true, &"lance": true, &"pitchfork": true, &"bow": true,
	&"crossbow": true, &"staff": true, &"sling": true, &"dagger": true,
	&"dual_axe": true, &"unarmed": true,
}

const AIM_UP: Vector3 = Vector3(0.0, 1.0, 0.0)
const AIM_STRIKE_FORWARD: Vector3 = Vector3(0.0, -0.12, 0.99)
const AIM_THRUST_FORWARD: Vector3 = Vector3(0.0, 0.07, 0.997)
const AIM_OVERHEAD_BACK: Vector3 = Vector3(0.0, 0.72, -0.69)
const AIM_CAST_FORWARD: Vector3 = Vector3(0.0, 0.55, 0.84)


static func apply(a: ProceduralAnimator, p: float, kind: StringName, offhand: StringName) -> void:
	if kind != &"generic" and POSED_WEAPON_KINDS.has(kind):
		_attack_core_pose(a, p, kind)
		_apply_offhand_hold(a, p, offhand)
		return
	_attack_generic(a, p)


static func _attack_generic(a: ProceduralAnimator, p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	a._root_pos_offset += Vector3(0.0, -0.03 * lunge, 0.24 * lunge - 0.06 * windup)
	a._root_rot_offset += Vector3(-0.10 * windup + 0.20 * lunge, 0.0, 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-1.55 * windup + 1.85 * lunge, 0.0, -0.15 * windup)
	off[0] = off[0] + Vector3(0.35 * windup - 0.55 * lunge, 0.0, 0.0)
	off[4] = off[4] + Vector3(-0.55 * windup + 0.95 * lunge, 0.0, 0.0)
	off[3] = off[3] + Vector3(-0.20 * lunge, 0.0, 0.0)
	off[2] = off[2] + Vector3(0.22 * lunge, 0.0, 0.0)


static func _attack_wave(p: float) -> Vector2:
	var windup: float = 0.0
	var lunge: float = 0.0
	if p < 0.40:
		windup = smoothstep(0.0, 0.40, p)
	elif p < 0.72:
		var s: float = smoothstep(0.0, 1.0, (p - 0.40) / 0.32)
		windup = 1.0 - s
		lunge = s
	else:
		lunge = 1.0 - smoothstep(0.0, 1.0, (p - 0.72) / 0.28)
	return Vector2(windup, lunge)


static func _pulse(p: float, start: float, peak: float, end: float) -> float:
	if p <= start or p >= end:
		return 0.0
	if p < peak:
		return smoothstep(start, peak, p)
	return 1.0 - smoothstep(peak, end, p)


## Convex blend of rest orientation + windup aim + strike aim.
static func _aim_wave_shift(a: ProceduralAnimator, side: StringName, windup: float, lunge: float, aim_wind: Vector3, aim_strike: Vector3) -> void:
	var ready: Vector3 = a._get_weapon_rest_dir(side)
	var rest_weight: float = maxf(0.0, 1.0 - windup - lunge)
	var dir: Vector3 = ready * rest_weight + aim_wind * windup + aim_strike * lunge
	if dir.length_squared() > 0.000001:
		a._request_weapon_aim(side, dir)


static func _apply_offhand_hold(a: ProceduralAnimator, p: float, offhand: StringName) -> void:
	match offhand:
		&"shield":
			a._off[0] = _offhand_hold_offsets(p, Vector3(-0.50, 0.0, -0.10))
		&"book":
			a._off[0] = _offhand_hold_offsets(p, Vector3(-0.46, 0.0, -0.08))
		&"banner":
			a._off[0] = _offhand_hold_offsets(p, Vector3(-0.16, 0.0, -0.05))


static func _offhand_hold_offsets(p: float, brace: Vector3) -> Vector3:
	var hold: float = smoothstep(0.0, 0.25, p) * (1.0 - smoothstep(0.80, 1.0, p))
	var settle: float = sin(p * TAU) * 0.015
	return Vector3(brace.x * hold + settle, 0.0, brace.z * hold)


static func _add_attack_legs(off: Array[Vector3], lunge: float, stride: float = 1.0) -> void:
	off[3] = off[3] + Vector3(-0.13 * lunge * stride, 0.0, 0.0)
	off[2] = off[2] + Vector3(0.15 * lunge * stride, 0.0, 0.0)


static func _attack_core_pose(a: ProceduralAnimator, p: float, kind: StringName) -> void:
	match kind:
		&"sword":
			_attack_sword(a, p)
		&"greatsword":
			_attack_greatsword(a, p)
		&"axe":
			_attack_chop(a, p, false)
		&"hammer":
			_attack_chop(a, p, true)
		&"mace":
			_attack_mace(a, p)
		&"spear":
			_attack_thrust(a, p, 0.34, 0.07, 1.15, 0.55, 0.85, 0.65, 1.4)
		&"polearm":
			_attack_thrust(a, p, 0.32, 0.09, 1.15, 0.62, 1.05, 0.72, 1.3)
		&"lance":
			_attack_thrust(a, p, 0.40, 0.12, 0.65, 0.28, 0.45, 0.25, 1.5)
		&"pitchfork":
			_attack_thrust(a, p, 0.22, 0.05, 1.05, 0.55, 0.95, 0.60, 1.2)
		&"bow":
			_attack_bow(a, p)
		&"crossbow":
			_attack_crossbow(a, p)
		&"staff":
			_attack_staff(a, p)
		&"sling":
			_attack_sling(a, p)
		&"dagger", &"dual_axe":
			_attack_alternating(a, p, kind == &"dual_axe")
		&"unarmed":
			_attack_unarmed(a, p)
		_:
			pass


static func _attack_sword(a: ProceduralAnimator, p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	a._root_pos_offset += Vector3(0.0, -0.025 * lunge, 0.18 * lunge - 0.035 * windup)
	a._root_rot_offset += Vector3(-0.07 * windup + 0.14 * lunge, -0.08 * lunge, 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-0.88 * windup - 0.04 * lunge, 0.06 * lunge, 0.22 * windup - 0.26 * lunge)
	off[0] = off[0] + Vector3(-0.25 * windup - 0.28 * lunge, 0.0, 0.14 * windup + 0.18 * lunge)
	_aim_wave_shift(a, &"right", windup, lunge, Vector3(0.10, 0.78, -0.62), AIM_STRIKE_FORWARD)
	_add_attack_legs(off, lunge, 1.0)


static func _attack_greatsword(a: ProceduralAnimator, p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	a._root_pos_offset += Vector3(0.0, -0.04 * lunge + 0.012 * windup, 0.22 * lunge - 0.05 * windup)
	a._root_rot_offset += Vector3(-0.08 * windup + 0.16 * lunge, -0.07 * lunge, 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-0.92 * windup - 0.08 * lunge, 0.06 * lunge, 0.18 * windup - 0.22 * lunge)
	off[0] = off[0] + Vector3(-0.76 * windup - 0.34 * lunge, 0.0, 0.34 * windup + 0.38 * lunge)
	_aim_wave_shift(a, &"right", windup, lunge, Vector3(0.0, 0.70, -0.71), Vector3(0.0, -0.28, 0.96))
	_add_attack_legs(off, lunge, 1.2)


## Overhead chop for axe and hammer. Heavy (two-handed) adds left support.
static func _attack_chop(a: ProceduralAnimator, p: float, heavy: bool) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	var reach: float = 0.18 if heavy else 0.15
	var drop: float = 0.045 if heavy else 0.035
	a._root_pos_offset += Vector3(0.0, -drop * lunge + 0.015 * windup, reach * lunge - 0.03 * windup)
	a._root_rot_offset += Vector3(-0.08 * windup + 0.18 * lunge, 0.0, 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-0.84 * windup + 0.10 * lunge, 0.0, 0.18 * windup - 0.14 * lunge)
	if heavy:
		off[0] = off[0] + Vector3(-0.60 * windup - 0.06 * lunge, 0.0, 0.26 * windup + 0.22 * lunge)
	else:
		off[0] = off[0] + Vector3(-0.44 * windup - 0.06 * lunge, 0.0, 0.22 * windup + 0.14 * lunge)
	_aim_wave_shift(a, &"right", windup, lunge, Vector3(0.08, 0.68, -0.73), AIM_STRIKE_FORWARD)
	_add_attack_legs(off, lunge, 1.05 if heavy else 0.95)


static func _attack_mace(a: ProceduralAnimator, p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	a._root_pos_offset += Vector3(0.0, -0.035 * lunge, 0.15 * lunge - 0.03 * windup)
	a._root_rot_offset += Vector3(-0.06 * windup + 0.16 * lunge, 0.07 * windup - 0.10 * lunge, 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-0.94 * windup + 0.04 * lunge, 0.10 * lunge, 0.32 * windup - 0.32 * lunge)
	off[0] = off[0] + Vector3(-0.28 * windup - 0.25 * lunge, 0.0, 0.14 * windup + 0.14 * lunge)
	_aim_wave_shift(a, &"right", windup, lunge, Vector3(0.34, 0.74, -0.58), Vector3(-0.24, -0.20, 0.95))
	_add_attack_legs(off, lunge, 0.9)


## Forward thrust shared by spear, polearm, lance and pitchfork.
static func _attack_thrust(a: ProceduralAnimator, p: float, reach: float, back: float, up_r: float, down_r: float, up_l: float, down_l: float, stride: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	a._root_pos_offset += Vector3(0.0, -0.03 * lunge, reach * lunge - back * windup)
	a._root_rot_offset += Vector3(-0.05 * windup + 0.10 * lunge, 0.0, 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-0.44 * down_r * lunge + 0.16 * up_r * windup, 0.0, 0.10 * windup - 0.12 * lunge)
	off[0] = off[0] + Vector3(-0.68 * down_l * lunge - 0.24 * up_l * windup, 0.0, 0.28 * lunge + 0.16 * windup)
	_aim_wave_shift(a, &"right", windup, lunge, Vector3(0.0, 0.86, 0.50), AIM_THRUST_FORWARD)
	_add_attack_legs(off, lunge, stride)


## Bow held extended by the left arm; right arm draws and releases.
static func _attack_bow(a: ProceduralAnimator, p: float) -> void:
	# Left arm raises the bow to aim; right hand draws the string back to the
	# cheek (hold) and releases open past the string at ~60-76% of the cycle.
	var draw_ramp: float = smoothstep(0.02, 0.38, p)
	var draw_hold: float = draw_ramp * (1.0 - smoothstep(0.50, 0.62, p))
	var snap: float = smoothstep(0.60, 0.77, p) * (1.0 - smoothstep(0.80, 1.0, p))
	var hold: float = smoothstep(0.0, 0.24, p) * (1.0 - smoothstep(0.84, 1.0, p))
	a._root_pos_offset += Vector3(0.0, 0.010 * hold - 0.014 * snap, -0.035 * draw_hold + 0.040 * snap)
	a._root_rot_offset += Vector3(-0.035 * draw_hold + 0.055 * snap, 0.05 * draw_hold - 0.03 * snap, 0.0)
	var off: Array[Vector3] = a._off
	off[0] = off[0] + Vector3(-0.46 * hold + 0.06 * snap, 0.0, 0.08 * hold)
	# Right arm: stance guard -> draw hand to cheek -> release arm snaps open.
	off[1] = off[1] + Vector3(-0.95 * draw_hold - 0.16 * hold + 0.26 * snap, -0.16 * draw_hold, -0.72 * draw_hold + 0.42 * snap)
	off[13] = off[13] + Vector3(0.12 * draw_hold - 0.12 * snap, 0.0, 0.0)
	a._request_weapon_aim(&"left", Vector3(0.0, 0.97, 0.24))
	off[2] = off[2] + Vector3(-0.04 * hold, 0.0, 0.0)
	off[3] = off[3] + Vector3(0.04 * hold, 0.0, 0.0)


## Level crossbow aim with a recoil kick just after mid-cycle.
static func _attack_crossbow(a: ProceduralAnimator, p: float) -> void:
	var aim: float = smoothstep(0.0, 0.24, p) * (1.0 - smoothstep(0.84, 1.0, p))
	var fire: float = _pulse(p, 0.42, 0.50, 0.76)
	var sway: float = sin(p * TAU * 2.0) * 0.015 * aim
	a._root_pos_offset += Vector3(0.0, -0.012 * aim + 0.022 * fire, -0.025 * aim - 0.065 * fire)
	a._root_rot_offset += Vector3(-0.03 * aim - 0.13 * fire + sway, 0.0, 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-0.40 * aim + 0.24 * fire, 0.12 * fire, 0.06 * aim + sway)
	off[0] = off[0] + Vector3(-0.50 * aim + 0.16 * fire, 0.0, 0.12 * aim)
	a._request_weapon_aim(&"right", Vector3(0.0, 0.05 + 0.15 * fire, 0.99))
	off[2] = off[2] + Vector3(0.08 * aim, 0.0, 0.0)
	off[3] = off[3] + Vector3(-0.08 * aim, 0.0, 0.0)


## Raise the staff, then pulse it forward to cast.
static func _attack_staff(a: ProceduralAnimator, p: float) -> void:
	var wave: Vector2 = _attack_wave(p)
	var windup: float = wave.x
	var lunge: float = wave.y
	a._root_pos_offset += Vector3(0.0, 0.025 * windup - 0.02 * lunge, 0.12 * lunge - 0.03 * windup)
	a._root_rot_offset += Vector3(-0.06 * windup + 0.10 * lunge, 0.0, 0.0)
	var shiver: float = sin(p * TAU * 3.0) * 0.03 * lunge
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-0.70 * windup - 0.40 * lunge, 0.0, 0.16 * windup - 0.06 * lunge + shiver)
	off[0] = off[0] + Vector3(-0.44 * windup - 0.52 * lunge, 0.0, 0.20 * windup + 0.26 * lunge)
	_aim_wave_shift(a, &"right", windup, lunge, Vector3(0.0, 0.93, -0.36), AIM_CAST_FORWARD)
	_add_attack_legs(off, lunge, 0.9)


## Overhead whirl then a forward release snap.
static func _attack_sling(a: ProceduralAnimator, p: float) -> void:
	var raise: float = smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.80, 1.0, p))
	var whirl: float = sin(p * TAU * 2.5)
	var whirl_fade: float = 1.0 - smoothstep(0.48, 0.56, p)
	var release: float = _pulse(p, 0.54, 0.64, 0.90)
	a._root_pos_offset += Vector3(0.0, 0.025 * raise - 0.018 * release, 0.045 * release - 0.02 * raise)
	a._root_rot_offset += Vector3(-0.05 * raise + 0.14 * release, 0.0, 0.02 * whirl * whirl_fade * raise)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(-1.15 * raise + 0.86 * release, 0.32 * whirl * whirl_fade * raise, 0.20 * raise + 0.26 * whirl * whirl_fade * raise - 0.16 * release)
	off[0] = off[0] + Vector3(-0.34 * raise - 0.18 * release, 0.0, 0.18 * raise + 0.12 * release)
	_add_attack_legs(off, release, 0.8)


## Quick alternating right/left stabs (daggers) or chops (dual axes).
static func _attack_alternating(a: ProceduralAnimator, p: float, heavy: bool) -> void:
	var scale: float = 1.18 if heavy else 1.0
	var stab_r: float = _pulse(p, 0.10, 0.28, 0.46)
	var stab_l: float = _pulse(p, 0.48, 0.66, 0.84)
	var cock_r: float = _pulse(p, 0.0, 0.10, 0.20)
	var cock_l: float = _pulse(p, 0.38, 0.48, 0.58)
	a._root_pos_offset += Vector3(0.0, -0.02 * (stab_r + stab_l) * scale, (0.11 * stab_r + 0.11 * stab_l - 0.03 * (cock_r + cock_l)) * scale)
	a._root_rot_offset += Vector3(0.06 * (stab_r + stab_l) * scale, 0.08 * (stab_r - stab_l), 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(0.16 * cock_r - 0.54 * stab_r * scale - 0.12 * cock_l, 0.12 * stab_r, 0.14 * cock_r - 0.18 * stab_r * scale)
	off[0] = off[0] + Vector3(0.16 * cock_l - 0.54 * stab_l * scale - 0.12 * cock_r, -0.12 * stab_l, -0.14 * cock_l + 0.18 * stab_l * scale)
	var aim_cock: Vector3 = Vector3(0.12, 0.82, -0.55) if heavy else Vector3(0.05, 0.62, 0.78)
	var aim_stab: Vector3 = Vector3(0.0, -0.16, 0.99) if heavy else Vector3(0.0, 0.04, 0.999)
	var ready: Vector3 = a._get_weapon_rest_dir(&"right")
	a._request_weapon_aim(&"right", ready * maxf(0.0, 1.0 - cock_r - stab_r) + aim_cock * cock_r + aim_stab * stab_r)
	ready = a._get_weapon_rest_dir(&"left")
	a._request_weapon_aim(&"left", ready * maxf(0.0, 1.0 - cock_l - stab_l) + Vector3(-aim_cock.x, aim_cock.y, aim_cock.z) * cock_l + aim_stab * stab_l)
	_add_attack_legs(off, stab_r + stab_l, 0.5 * scale)


static func _attack_unarmed(a: ProceduralAnimator, p: float) -> void:
	var jab: float = _pulse(p, 0.14, 0.32, 0.66)
	var cock: float = _pulse(p, 0.0, 0.14, 0.28)
	a._root_pos_offset += Vector3(0.0, -0.018 * jab, 0.08 * jab - 0.025 * cock)
	a._root_rot_offset += Vector3(0.06 * jab - 0.03 * cock, -0.05 * jab, 0.0)
	var off: Array[Vector3] = a._off
	off[1] = off[1] + Vector3(0.20 * cock - 0.80 * jab, 0.0, -0.14 * jab)
	off[0] = off[0] + Vector3(-0.34 * (jab + cock), 0.0, 0.18 * (jab + cock))
	_add_attack_legs(off, jab, 0.8)
