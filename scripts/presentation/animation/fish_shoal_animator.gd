class_name FishShoalAnimator
extends RefCounted
## Deterministic procedural pose driver for the [FishShoalModel] shoal.
##
## Pure presentation: mutates only the cached pivots of the bound visual root
## (Fish0..FishN, their Tail children, Ripples/RippleN and SplashN), never
## entity transforms or gameplay state. All pivots are looked up once in
## [method bind] and rest transforms are captured there, so [method advance]
## performs no node lookups. Motion is a pure periodic function of the wrapped
## loop clock with integer harmonics, so playback is frame-rate independent,
## deterministic per seed, loops seamlessly and stays finite over long runs.
##
## Channels: gentle circling school drift (orbit angle + matching yaw), leap
## bob, pitch, bank, breathing scale, fast lateral tail flutter, ripple pulses
## and splash swelling.

const LOOP_SECONDS: float = 6.0
const REQUIRED_FISH: int = 3
const MAX_FISH: int = 8
const MAX_RIPPLES: int = 6
const MAX_SPLASHES: int = 6
const GOLDEN_ANGLE: float = 2.39996323
const ORBIT_ANGLE: float = 0.20
const BOB_AMP: float = 0.045
const BOB_WIGGLE: float = 0.010
const PITCH_AMP: float = 0.12
const BANK_AMP: float = 0.11
const YAW_WIGGLE: float = 0.06
const SCALE_PULSE: float = 0.022
const TAIL_FLUTTER: float = 0.48
const TAIL_LIFT: float = 0.08
const PECTORAL_FLUTTER: float = 0.20
const PECTORAL_SWEEP: float = 0.12
const RIPPLE_PULSE: float = 0.08
const SPLASH_SCALE_PULSE: float = 0.12
const SPLASH_HEIGHT_PULSE: float = 0.24
const SPLASH_BOB: float = 0.03

var _bound: bool = false
var _time: float = 0.0
var _seed_phase: float = 0.0
var _fish: Array[Node3D] = []
var _tails: Array[Node3D] = []
var _pectorals: Array[Node3D] = []
var _pectoral_rest_rot: Array[Vector3] = []
var _pectoral_fish: Array[int] = []
var _pectoral_side: Array[float] = []
var _fish_rest_pos: Array[Vector3] = []
var _fish_rest_rot: Array[Vector3] = []
var _fish_rest_scale: Array[Vector3] = []
var _fish_phase: Array[float] = []
var _tail_rest_rot: Array[Vector3] = []
var _ripples: Array[Node3D] = []
var _ripple_rest_pos: Array[Vector3] = []
var _ripple_rest_scale: Array[Vector3] = []
var _ripple_phase: Array[float] = []
var _splashes: Array[Node3D] = []
var _splash_rest_pos: Array[Vector3] = []
var _splash_rest_scale: Array[Vector3] = []
var _splash_phase: Array[float] = []


## Caches all fish/tail/ripple/splash pivots under [param visual_root] and
## restores their authored rest pose. Fails (leaving the animator unbound) when
## the root is invalid or fewer than three Fish0..Fish2 pivots exist.
func bind(visual_root: Node3D, seed_value: int) -> bool:
	unbind()
	if visual_root == null or not is_instance_valid(visual_root):
		return false
	for index: int in range(MAX_FISH):
		var fish: Node3D = visual_root.find_child("Fish%d" % index, true, false) as Node3D
		if fish == null:
			continue
		var tail: Node3D = fish.find_child("Tail", true, false) as Node3D
		_fish.append(fish)
		_tails.append(tail)
		for side: float in [1.0, -1.0]:
			var fin: Node3D = fish.find_child(
				"PectoralFinR" if side > 0.0 else "PectoralFinL", true, false
			) as Node3D
			if fin != null:
				_pectorals.append(fin)
				_pectoral_rest_rot.append(fin.rotation)
				_pectoral_fish.append(index)
				_pectoral_side.append(side)
		_fish_rest_pos.append(fish.position)
		_fish_rest_rot.append(fish.rotation)
		_fish_rest_scale.append(fish.scale)
		_tail_rest_rot.append(tail.rotation if tail != null else Vector3.ZERO)
	if _fish.size() < REQUIRED_FISH:
		unbind()
		return false
	for index: int in range(MAX_RIPPLES):
		var ripple: Node3D = visual_root.find_child("Ripple%d" % index, true, false) as Node3D
		if ripple == null:
			continue
		_ripples.append(ripple)
		_ripple_rest_pos.append(ripple.position)
		_ripple_rest_scale.append(ripple.scale)
	for index: int in range(MAX_SPLASHES):
		var splash: Node3D = visual_root.find_child("Splash%d" % index, true, false) as Node3D
		if splash == null:
			continue
		_splashes.append(splash)
		_splash_rest_pos.append(splash.position)
		_splash_rest_scale.append(splash.scale)
	_seed_phase = fposmod(float(abs(seed_value)) * 0.6180339887, 1.0) * TAU
	for index: int in range(_fish.size()):
		_fish_phase.append(fposmod(_seed_phase + float(index) * GOLDEN_ANGLE, TAU))
	for index: int in range(_ripples.size()):
		_ripple_phase.append(fposmod(_seed_phase * 0.7 + float(index) * 2.0943951, TAU))
	for index: int in range(_splashes.size()):
		_splash_phase.append(fposmod(_seed_phase * 1.3 + float(index) * 2.0943951, TAU))
	_bound = true
	_time = 0.0
	_apply_rest()
	return true


## Restores authored rest transforms and drops every cached pivot reference.
func unbind() -> void:
	_apply_rest()
	_fish.clear()
	_tails.clear()
	_pectorals.clear()
	_pectoral_rest_rot.clear()
	_pectoral_fish.clear()
	_pectoral_side.clear()
	_fish_rest_pos.clear()
	_fish_rest_rot.clear()
	_fish_rest_scale.clear()
	_fish_phase.clear()
	_tail_rest_rot.clear()
	_ripples.clear()
	_ripple_rest_pos.clear()
	_ripple_rest_scale.clear()
	_ripple_phase.clear()
	_splashes.clear()
	_splash_rest_pos.clear()
	_splash_rest_scale.clear()
	_splash_phase.clear()
	_bound = false
	_time = 0.0


## Resets to the authored rest pose and restarts the loop clock.
func reset_pose() -> void:
	_time = 0.0
	_apply_rest()


func is_bound() -> bool:
	return _bound


func get_time() -> float:
	return _time


func get_fish_count() -> int:
	return _fish.size()


## Advances the wrapped loop clock by [param step] and writes poses. Invalid,
## zero or negative steps are ignored so callers can pass raw frame deltas.
func advance(step: float) -> void:
	if not _bound or not is_finite(step) or step <= 0.0:
		return
	_time = fposmod(_time + step, LOOP_SECONDS)
	if LOOP_SECONDS - _time <= 0.00001:
		_time = 0.0
	_apply_pose()


## Writes every animated pivot to its authored rest transform.
func _apply_rest() -> void:
	for index: int in range(_fish.size()):
		var fish: Node3D = _fish[index]
		if not is_instance_valid(fish):
			continue
		fish.position = _fish_rest_pos[index]
		fish.rotation = _fish_rest_rot[index]
		fish.scale = _fish_rest_scale[index]
		var tail: Node3D = _tails[index]
		if tail != null and is_instance_valid(tail):
			tail.rotation = _tail_rest_rot[index]
	for index: int in range(_pectorals.size()):
		var fin: Node3D = _pectorals[index]
		if is_instance_valid(fin):
			fin.rotation = _pectoral_rest_rot[index]
	for index: int in range(_ripples.size()):
		var ripple: Node3D = _ripples[index]
		if is_instance_valid(ripple):
			ripple.position = _ripple_rest_pos[index]
			ripple.scale = _ripple_rest_scale[index]
	for index: int in range(_splashes.size()):
		var splash: Node3D = _splashes[index]
		if is_instance_valid(splash):
			splash.position = _splash_rest_pos[index]
			splash.scale = _splash_rest_scale[index]


func _apply_pose() -> void:
	var phase: float = TAU * (_time / LOOP_SECONDS)
	for index: int in range(_fish.size()):
		var fish: Node3D = _fish[index]
		if not is_instance_valid(fish):
			continue
		var p: float = phase + _fish_phase[index]
		# Circling school drift: rotate around the shoal centre and match yaw.
		var orbit: float = sin(p * 2.0) * ORBIT_ANGLE
		var rest: Vector3 = _fish_rest_pos[index]
		var cos_o: float = cos(orbit)
		var sin_o: float = sin(orbit)
		var pos := Vector3(rest.x * cos_o + rest.z * sin_o, 0.0, -rest.x * sin_o + rest.z * cos_o)
		pos.y = rest.y + sin(p * 2.0 + 0.6) * BOB_AMP + sin(p * 5.0) * BOB_WIGGLE
		fish.position = pos
		var rest_rot: Vector3 = _fish_rest_rot[index]
		fish.rotation = Vector3(
			rest_rot.x + sin(p * 3.0 + 2.0) * BANK_AMP,
			rest_rot.y + orbit + sin(p * 3.0 + 0.4) * YAW_WIGGLE,
			rest_rot.z + sin(p * 2.0 + 1.1) * PITCH_AMP
		)
		fish.scale = _fish_rest_scale[index] * (1.0 + sin(p * 2.0 + 0.9) * SCALE_PULSE)
		var tail: Node3D = _tails[index]
		if tail != null and is_instance_valid(tail):
			var tail_rest: Vector3 = _tail_rest_rot[index]
			tail.rotation = Vector3(
				tail_rest.x + sin(p * 18.0 + 1.2) * TAIL_LIFT,
				tail_rest.y + sin(p * 18.0) * TAIL_FLUTTER,
				tail_rest.z
			)
	# Slow sculling of the paired pectoral fins keeps the school alive without
	# the surfacing bob of a water-treading fish.
	for index: int in range(_pectorals.size()):
		var fin: Node3D = _pectorals[index]
		if not is_instance_valid(fin):
			continue
		var owner_index: int = _pectoral_fish[index]
		var fin_phase: float = phase + _fish_phase[owner_index] if owner_index < _fish_phase.size() else phase
		var rest_fin: Vector3 = _pectoral_rest_rot[index]
		var side: float = _pectoral_side[index]
		fin.rotation = Vector3(
			rest_fin.x + sin(fin_phase * 8.0 + 0.6) * PECTORAL_FLUTTER * side,
			rest_fin.y + sin(fin_phase * 6.0) * PECTORAL_SWEEP * side,
			rest_fin.z
		)
	for index: int in range(_ripples.size()):
		var ripple: Node3D = _ripples[index]
		if not is_instance_valid(ripple):
			continue
		var rp: float = phase * 3.0 + _ripple_phase[index]
		ripple.scale = _ripple_rest_scale[index] * (1.0 + sin(rp) * RIPPLE_PULSE)
		var ripple_rest: Vector3 = _ripple_rest_pos[index]
		ripple.position = Vector3(ripple_rest.x, ripple_rest.y + cos(rp) * 0.008, ripple_rest.z)
	for index: int in range(_splashes.size()):
		var splash: Node3D = _splashes[index]
		if not is_instance_valid(splash):
			continue
		var pulse: float = 0.5 - 0.5 * cos(phase * 6.0 + _splash_phase[index])
		var splash_base: Vector3 = _splash_rest_scale[index]
		splash.scale = Vector3(
			splash_base.x * (1.0 + SPLASH_SCALE_PULSE * pulse),
			splash_base.y * (1.0 + SPLASH_HEIGHT_PULSE * pulse),
			splash_base.z * (1.0 + SPLASH_SCALE_PULSE * pulse)
		)
		var splash_rest: Vector3 = _splash_rest_pos[index]
		splash.position = Vector3(splash_rest.x, splash_rest.y + SPLASH_BOB * pulse, splash_rest.z)


## Compact snapshot of the primary animated pivots for diagnostics/tests.
func get_pivot_snapshot() -> Dictionary:
	var snap: Dictionary = {"time": _time, "bound": _bound, "fish_count": _fish.size()}
	if _fish.size() > 0 and is_instance_valid(_fish[0]):
		snap["fish0_pos"] = _fish[0].position
		snap["fish0_rot"] = _fish[0].rotation
		snap["fish0_scale"] = _fish[0].scale
		var tail: Node3D = _tails[0]
		if tail != null and is_instance_valid(tail):
			snap["tail0_rot"] = tail.rotation
	if _ripples.size() > 0 and is_instance_valid(_ripples[0]):
		snap["ripple0_scale"] = _ripples[0].scale
	if _splashes.size() > 0 and is_instance_valid(_splashes[0]):
		snap["splash0_scale"] = _splashes[0].scale
		snap["splash0_y"] = _splashes[0].position.y
	return snap
