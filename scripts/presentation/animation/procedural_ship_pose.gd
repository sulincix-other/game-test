class_name ProceduralShipPose
extends RefCounted
## Ship-only procedural presentation for [ProceduralAnimator].
##
## Keeps the hull steady/level (no fore-aft rocking or lunge) while sails trim
## and billow, pennants flutter, oars row and crew sway/brace in sync with
## movement and combat. Caches every discovered pivot once to avoid lookups in
## the per-frame pose path and restores authored transforms on reset.

const ATTACK_CYCLE: float = 0.75
const ATTACK_ONESHOT_DURATION: float = 0.45
const HIT_DURATION: float = 0.25


class Part:
	extends RefCounted
	var node: Node3D = null
	var base_pos: Vector3 = Vector3.ZERO
	var base_rot: Vector3 = Vector3.ZERO
	var base_scale: Vector3 = Vector3.ONE


var _sails: Array[Part] = []
var _flags: Array[Part] = []
var _oars: Array[Part] = []
var _crew: Array[Part] = []


func clear() -> void:
	_sails.clear()
	_flags.clear()
	_oars.clear()
	_crew.clear()


## Recursively caches sail, pennant/banner, oar-bank and crew pivots under a
## ship visual root.
func discover(parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	for child: Node in parent.get_children():
		if child is Node3D and is_instance_valid(child):
			var node: Node3D = child as Node3D
			var key: String = String(node.name).to_lower()
			if key.contains("sail"):
				_sails.append(_make_part(node))
			elif key == "banner" or key.contains("pennant"):
				_flags.append(_make_part(node))
			elif key == "oars" or key == "oarrows" or key == "oarports":
				_oars.append(_make_part(node))
			elif key == "crew":
				_crew.append(_make_part(node))
		discover(child)


func get_part_counts() -> Dictionary:
	return {
		"sails": _sails.size(),
		"flags": _flags.size(),
		"oars": _oars.size(),
		"crew": _crew.size(),
	}


func restore() -> void:
	for part: Part in _all_parts():
		if part == null or part.node == null or not is_instance_valid(part.node):
			continue
		part.node.position = part.base_pos
		part.node.rotation = part.base_rot
		part.node.scale = part.base_scale


## Applies one ship frame. Hull root offsets stay zero by design; only cached
## sails, flags, oars and crew pivots animate.
func apply_pose(
	t: float,
	is_attack: bool,
	is_move: bool,
	mode_time: float,
	stride_phase: float,
	moving_ratio: float,
	attack_timer: float,
	hit_timer: float,
	hit_recoil_enabled: bool
) -> void:
	var moving: float = clampf(moving_ratio, 0.0, 1.0)
	var strike: float = 0.0
	if is_attack:
		var attack_phase: float = fmod(maxf(mode_time, 0.0), ATTACK_CYCLE) / ATTACK_CYCLE
		strike = _pulse(attack_phase, 0.05, 0.28, 0.74)
	elif attack_timer > 0.0:
		var one_shot_p: float = clampf(1.0 - attack_timer / ATTACK_ONESHOT_DURATION, 0.0, 1.0)
		strike = _pulse(one_shot_p, 0.0, 0.35, 0.85)
	var hit: float = 0.0
	if hit_timer > 0.0 and hit_recoil_enabled:
		var hit_p: float = clampf(1.0 - hit_timer / HIT_DURATION, 0.0, 1.0)
		hit = sin(hit_p * PI)
	var row_phase: float = stride_phase if (is_move or moving > 0.15) else t * 1.9
	_apply_sails(t, moving, strike, hit)
	_apply_flags(t, moving, strike)
	_apply_oars(row_phase, moving, strike, hit)
	_apply_crew(t, strike, hit)


func _apply_sails(t: float, moving: float, strike: float, hit: float) -> void:
	for index: int in range(_sails.size()):
		var part: Part = _sails[index]
		if part == null or part.node == null or not is_instance_valid(part.node):
			continue
		var phase: float = t * 1.55 + float(index) * 0.93
		var trim: float = 0.55 + 0.45 * moving
		part.node.rotation = part.base_rot + Vector3(
			sin(phase) * 0.032 * trim - strike * 0.11 + hit * 0.055,
			sin(phase * 0.7 + 1.3) * 0.042 * trim + strike * 0.055,
			sin(phase * 0.9 + 0.4) * 0.018
		)
		var billow: float = sin(phase * 1.1 + 0.4) * 0.022 * trim + strike * 0.055
		part.node.scale = part.base_scale * Vector3(
			1.0 + billow,
			1.0 + sin(phase * 1.3 + 0.7) * 0.014 * trim - strike * 0.028,
			1.0
		)


func _apply_flags(t: float, moving: float, strike: float) -> void:
	for index: int in range(_flags.size()):
		var part: Part = _flags[index]
		if part == null or part.node == null or not is_instance_valid(part.node):
			continue
		var flutter: float = 1.0 + strike * 1.35 + moving * 0.35
		part.node.rotation = part.base_rot + Vector3(
			sin(t * 6.1 + float(index) * 1.1) * 0.03 * flutter,
			sin(t * 7.4 + float(index) * 1.7) * 0.16 * flutter + sin(t * 11.3 + float(index) * 0.7) * 0.045,
			sin(t * 5.3 + float(index) * 0.9) * 0.05 * flutter
		)


func _apply_oars(row_phase: float, moving: float, strike: float, hit: float) -> void:
	var row_amp: float = 0.045 * (0.22 + 0.78 * moving) + 0.11 * strike + 0.025 * hit
	for index: int in range(_oars.size()):
		var part: Part = _oars[index]
		if part == null or part.node == null or not is_instance_valid(part.node):
			continue
		var stroke: float = sin(row_phase + float(index) * 0.35)
		var lift: float = cos(row_phase + float(index) * 0.35)
		part.node.rotation = part.base_rot + Vector3(
			lift * row_amp * 0.35,
			stroke * row_amp,
			0.0
		)


func _apply_crew(t: float, strike: float, hit: float) -> void:
	for index: int in range(_crew.size()):
		var part: Part = _crew[index]
		if part == null or part.node == null or not is_instance_valid(part.node):
			continue
		part.node.position = part.base_pos + Vector3(
			0.0,
			sin(t * 2.0 + float(index) * 0.8) * 0.008 + strike * 0.015,
			strike * 0.035 - hit * 0.025
		)
		part.node.rotation = part.base_rot + Vector3(
			-sin(t * 1.4) * 0.012 - strike * 0.07 + hit * 0.05,
			sin(t * 0.9 + float(index)) * 0.035,
			0.0
		)


static func _make_part(node: Node3D) -> Part:
	var part: Part = Part.new()
	part.node = node
	part.base_pos = node.position
	part.base_rot = node.rotation
	part.base_scale = node.scale
	return part


static func _pulse(p: float, start: float, peak: float, end: float) -> float:
	if p <= start or p >= end:
		return 0.0
	if p <= peak:
		var rise: float = (p - start) / maxf(peak - start, 0.0001)
		return sin(rise * PI * 0.5)
	var fall: float = 1.0 - (p - peak) / maxf(end - peak, 0.0001)
	return sin(clampf(fall, 0.0, 1.0) * PI * 0.5)


func _all_parts() -> Array[Part]:
	var out: Array[Part] = []
	out.append_array(_sails)
	out.append_array(_flags)
	out.append_array(_oars)
	out.append_array(_crew)
	return out
