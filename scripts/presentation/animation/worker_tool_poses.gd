class_name WorkerToolPoses
extends RefCounted
## Legacy free-running GATHER / BUILD tool-kind pose loops extracted from
## [ProceduralAnimator]. Used when no live worker work state is supplied
## (dummy rigs, stubs, direct animator tests). Math is identical to the
## original animator branches so every legacy tool-kind contract is preserved.


static func apply_legacy_tool_pose(animator: ProceduralAnimator, mode: int, t: float, kind: StringName) -> void:
	if animator == null:
		return
	if mode == ProceduralAnimator.Mode.BUILD:
		_build_tool(animator, t, kind)
		return
	match kind:
		&"axe":
			_chop(animator, t, 6.0, 2.05, 0.95, 1.55, 0.60, 0.20, 0.25, 0.05, 0.10, -0.10, 0.22)
		&"pickaxe":
			_chop(animator, t, 7.0, 2.45, 0.75, 1.90, 0.50, 0.10, 0.25, 0.04, 0.07, -0.14, 0.30)
		&"knife":
			_saw(animator, t, 5.0, 0.10, 0.26, 0.16, 0.75, 1.05)
		&"sickle":
			_saw(animator, t, 5.2, 0.08, 0.24, 0.32, 0.70, 1.00)
		&"hoe":
			_hoe(animator, t)
		&"hammer":
			_tap(animator, t, 9.5, 1.0)
		&"rod":
			_cast_reel(animator, t, 3.0, -1.15, 0.35, -0.15, 0.25, -1.00, 1.0)
		&"net":
			_cast_reel(animator, t, 2.4, -1.60, 0.50, 0.25, 0.55, -1.25, 1.7)
		&"scroll":
			_study(animator, t, 2.2, -1.35, -0.25, -1.15, 0.30, 0.05, 0.08, 0.12, 0.05)
		&"ledger":
			_study(animator, t, 2.0, -1.10, -0.20, -1.00, 0.26, 0.08, 0.07, 0.16, 0.05)
		_:
			pass


## Mode.BUILD with any specific tool kind taps like a hammer; the amplitude
## varies per tool so each trade reads differently.
static func _build_tool(animator: ProceduralAnimator, t: float, kind: StringName) -> void:
	var scale: float = 0.9
	match kind:
		&"hammer":
			scale = 1.0
		&"axe":
			scale = 0.95
		&"pickaxe":
			scale = 1.08
		&"knife":
			scale = 0.70
		&"sickle":
			scale = 0.70
		&"hoe", &"rod", &"net", &"scroll", &"ledger":
			scale = 0.80
		_:
			scale = 0.9
	_tap(animator, t, 9.5, scale)


## Overhead gather chop: wind = 1 at the top of the backswing, down = 1 at impact.
static func _chop(animator: ProceduralAnimator, t: float, rate: float, up_r: float, down_r: float, up_l: float, down_l: float, z_wind_r: float, z_down_l: float, fwd: float, drop: float, lean_back: float, lean_fwd: float) -> void:
	var s: float = t * rate
	var wind: float = 0.5 + 0.5 * cos(s)
	var down: float = 0.5 - 0.5 * cos(s)
	animator._add_root_pos(Vector3(0.0, -drop * down + 0.02 * wind, fwd * down - 0.03 * wind))
	animator._add_root_rot(Vector3(lean_back * wind + lean_fwd * down, 0.0, 0.0))
	animator._add_limb_rot(&"arm_r", Vector3(-up_r * wind - down_r * down, 0.0, z_wind_r * wind))
	animator._add_limb_rot(&"arm_l", Vector3(-up_l * wind - down_l * down, 0.0, z_down_l * down))
	animator._add_limb_rot(&"leg_r", Vector3(-0.08 * down, 0.0, 0.0))
	animator._add_limb_rot(&"leg_l", Vector3(0.10 * down, 0.0, 0.0))
	animator._add_limb_rot(&"tool", Vector3(-0.45 * wind + 0.35 * sin(s), 0.0, 0.0))


## Low crouch sawing / cutting stroke for knife and sickle.
static func _saw(animator: ProceduralAnimator, t: float, rate: float, crouch: float, lean: float, swing: float, r_low: float, l_low: float) -> void:
	var s: float = t * rate
	var saw: float = sin(s * 2.0)
	var down: float = 0.5 - 0.5 * cos(s)
	animator._add_root_pos(Vector3(0.0, -crouch - 0.03 * down, 0.03 * down))
	animator._add_root_rot(Vector3(lean + 0.05 * down, 0.0, 0.0))
	animator._add_limb_rot(&"arm_r", Vector3(-r_low - 0.30 * down - 0.16 * saw, 0.0, -swing * saw))
	animator._add_limb_rot(&"arm_l", Vector3(-l_low - 0.12 * down + 0.12 * saw, 0.0, 0.10 * saw))
	animator._add_limb_rot(&"leg_l", Vector3(0.28, 0.0, 0.0))
	animator._add_limb_rot(&"leg_r", Vector3(-0.16, 0.0, 0.0))
	animator._add_limb_rot(&"head", Vector3(0.10, 0.0, 0.0))


## Farming hoe: raised windup then a pulling stroke toward the body.
static func _hoe(animator: ProceduralAnimator, t: float) -> void:
	var s: float = t * 4.5
	var wind: float = 0.5 + 0.5 * cos(s)
	var down: float = 0.5 - 0.5 * cos(s)
	animator._add_root_pos(Vector3(0.0, -0.05 * down, -0.04 * wind + 0.05 * down))
	animator._add_root_rot(Vector3(-0.08 * wind + 0.28 * down, 0.0, 0.0))
	animator._add_limb_rot(&"arm_r", Vector3(-1.75 * wind - 0.70 * down, 0.0, 0.30 * wind - 0.45 * down))
	animator._add_limb_rot(&"arm_l", Vector3(-1.40 * wind - 0.55 * down, 0.0, 0.35 * wind + 0.35 * down))
	animator._add_limb_rot(&"leg_r", Vector3(-0.10 * down, 0.0, 0.0))
	animator._add_limb_rot(&"leg_l", Vector3(0.12 * down, 0.0, 0.0))


## Build hammering: quick lift-and-tap loop.
static func _tap(animator: ProceduralAnimator, t: float, rate: float, scale: float) -> void:
	var s: float = t * rate
	var wind: float = 0.5 + 0.5 * cos(s)
	var down: float = 0.5 - 0.5 * cos(s)
	var tap: float = sin(s * 2.0)
	animator._add_root_pos(Vector3(0.0, -0.04 * down * scale, 0.02 * down * scale))
	animator._add_root_rot(Vector3(0.10 * down * scale, 0.0, 0.0))
	animator._add_limb_rot(&"arm_r", Vector3((-1.30 * wind - 0.65 * down + 0.08 * tap) * scale, 0.0, -0.10 * down * scale))
	animator._add_limb_rot(&"arm_l", Vector3((-1.00 * wind - 0.40 * down) * scale, 0.0, 0.22 * down * scale))
	animator._add_limb_rot(&"leg_r", Vector3(-0.06 * down * scale, 0.0, 0.0))
	animator._add_limb_rot(&"leg_l", Vector3(0.08 * down * scale, 0.0, 0.0))


## Cast-and-reel sway for fishing rod and net.
static func _cast_reel(animator: ProceduralAnimator, t: float, rate: float, base_r: float, amp_r: float, z_r: float, twist: float, base_l: float, reach: float) -> void:
	var s: float = t * rate
	var c: float = cos(s)
	var sn: float = sin(s)
	animator._add_root_pos(Vector3(0.0, 0.01 * sn, 0.04 * reach * sn))
	animator._add_root_rot(Vector3(-0.05 + 0.05 * c, 0.03 * sn, 0.0))
	animator._add_limb_rot(&"arm_r", Vector3(base_r - amp_r * c, twist * sn, z_r + 0.22 * sn))
	animator._add_limb_rot(&"arm_l", Vector3(base_l - 0.20 * cos(s + 0.6), 0.0, 0.25 + 0.16 * sn))
	animator._add_limb_rot(&"leg_l", Vector3(0.05, 0.0, 0.0))
	animator._add_limb_rot(&"leg_r", Vector3(-0.05, 0.0, 0.0))


## Studying a scroll or ledger held up in front.
static func _study(animator: ProceduralAnimator, t: float, rate: float, base_r: float, z_r: float, base_l: float, z_l: float, lean: float, amp: float, head_down: float, head_amp: float) -> void:
	var s: float = t * rate
	var sn: float = sin(s)
	animator._add_root_pos(Vector3(0.0, 0.008 * sn, 0.0))
	animator._add_root_rot(Vector3(lean + 0.03 * sn, 0.0, 0.0))
	animator._add_limb_rot(&"arm_r", Vector3(base_r - amp * sn, 0.0, z_r + 0.05 * sn))
	animator._add_limb_rot(&"arm_l", Vector3(base_l - amp * 0.8 * sin(s + 0.8), 0.0, z_l))
	animator._add_limb_rot(&"head", Vector3(head_down + head_amp * sn, 0.0, 0.0))
