class_name SheepBehavior
extends RefCounted
## Pure, deterministic grazing / wandering / panic state machine for one sheep.
##
## Server-authoritative domain helper driven by [ResourceNodeEntity] from the
## world's behavior tick. It owns no scene nodes: the caller passes the current
## planar position, yaw, a walkability predicate `Callable(x, z) -> bool` and an
## optional ground-height sampler `Callable(x, z) -> float`, and receives the
## updated position/yaw plus the presentation mode to play. Every radius, speed
## and duration lives here as a tuning constant.
##
## Cycle: graze/look-around rest bout -> walk to a fresh target inside
## [constant WANDER_RADIUS] of home (turning smoothly toward the travel
## direction, never sliding sideways) -> rest. A hurt sheep stands alert for
## [constant ALERT_SECONDS] (further hits refresh the alert); when a threat
## position was recorded via [method set_threat] it then bolts away from it at
## [constant PANIC_SPEED] for [constant PANIC_SECONDS]. Without a known threat
## it simply calms down and resumes grazing. A sheep already outside its leash
## (e.g. placed with a mismatched home) walks back inside it.
##
## Time is split into fixed substeps of at most [constant MAX_SUBSTEP_SECONDS]
## (capped at [constant MAX_SUBSTEPS] per call) so large/trickled deltas can
## never teleport the sheep across blocked terrain or outside its leash.

const STATE_GRAZE: StringName = &"graze"
const STATE_WALK: StringName = &"walk"
const STATE_ALERT: StringName = &"alert"
const STATE_PANIC: StringName = &"panic"

const MODE_GRAZE: StringName = &"graze"
const MODE_WALK: StringName = &"walk"
const MODE_ALERT: StringName = &"alert"
const MODE_FLEE: StringName = &"flee"

const WANDER_RADIUS: float = 4.0
const WALK_SPEED: float = 1.05
const MIN_TARGET_DISTANCE: float = 1.8
const MIN_TARGET_RADIUS_FRACTION: float = 0.45
const ARRIVAL_DISTANCE: float = 0.12
const TURN_RATE: float = 5.5
const TURN_MIN_SPEED_FACTOR: float = 0.25
const GRAZE_REST_MIN: float = 4.0
const GRAZE_REST_MAX: float = 8.0
const INITIAL_REST_MIN: float = 0.8
const INITIAL_REST_MAX: float = 2.4
const BLOCKED_REST_MIN: float = 1.2
const BLOCKED_REST_MAX: float = 2.6
const ALERT_SECONDS: float = 0.9
const PANIC_SPEED: float = 2.4
const PANIC_SECONDS: float = 1.3
const PANIC_RADIUS: float = 6.0
const PANIC_TURN_MULTIPLIER: float = 1.6
const CALM_REST_MIN: float = 1.6
const CALM_REST_MAX: float = 3.2
const WALK_LEASH_MARGIN: float = 0.3
const TARGET_ATTEMPTS: int = 16
const MAX_SUBSTEP_SECONDS: float = 0.05
const MAX_SUBSTEPS: int = 40
const THREAT_DETECT_RADIUS: float = 6.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _home: Vector3 = Vector3.ZERO
var _target: Vector3 = Vector3.ZERO
var _state: StringName = STATE_GRAZE
var _timer: float = 0.0
var _threat: Vector3 = Vector3.ZERO
var _has_threat: bool = false
var _flee_dir: Vector2 = Vector2(0.0, 1.0)
var _speed_ratio: float = 0.0
var _moved: bool = false
var _stopped: bool = false
# Transient scratch written by substep helpers (avoids per-substep allocations).
var _step_pos: Vector3 = Vector3.ZERO


func _init(seed_value: int = 0) -> void:
	_rng.seed = hash("bannerfall.resource_node.%d" % seed_value)


## Places the sheep's home (leash centre) and restarts it in a grazing bout.
## [param initial] uses the short spawn rest; false uses the calm-down rest
## after being carried and set down.
func reset_home(home_position: Vector3, initial: bool = false) -> void:
	_home = home_position
	_state = STATE_GRAZE
	_stopped = false
	_has_threat = false
	_moved = false
	_speed_ratio = 0.0
	if initial:
		_timer = _rng.randf_range(INITIAL_REST_MIN, INITIAL_REST_MAX)
	else:
		_timer = _rng.randf_range(CALM_REST_MIN, CALM_REST_MAX)


## Records where the last hit came from so panic runs away from it.
func set_threat(threat_position: Vector3) -> void:
	if not is_finite(threat_position.x) or not is_finite(threat_position.z):
		return
	_threat = threat_position
	_has_threat = true


## True once a threat position was recorded since the last calm-down.
func has_threat() -> bool:
	return _has_threat


## True while standing alert or bolting from a threat.
func is_distressed() -> bool:
	return LivestockRules.is_distressed_mode(get_mode())


## A hit landed: stand alert; repeated hits refresh the alert, an already
## panicking sheep keeps running.
func startle() -> void:
	if _state == STATE_PANIC or _stopped:
		return
	_state = STATE_ALERT
	_timer = ALERT_SECONDS
	_moved = false
	_speed_ratio = 0.0


## Stops any walk/panic (picked up by a carrier) and clears threat memory.
func cancel_walk() -> void:
	_state = STATE_GRAZE
	_has_threat = false
	_moved = false
	_speed_ratio = 0.0
	_timer = _rng.randf_range(CALM_REST_MIN, CALM_REST_MAX)


## Freezes the behavior for a dead/carcass animal until [method reset_home].
func stop() -> void:
	_state = STATE_GRAZE
	_stopped = true
	_has_threat = false
	_moved = false
	_speed_ratio = 0.0
	_timer = 0.0


func get_state() -> StringName:
	return _state


func get_mode() -> StringName:
	match _state:
		STATE_WALK:
			return MODE_WALK
		STATE_ALERT:
			return MODE_ALERT
		STATE_PANIC:
			return MODE_FLEE
		_:
			return MODE_GRAZE


func get_speed_ratio() -> float:
	return _speed_ratio


func get_target_position() -> Vector3:
	return _target


func get_home_position() -> Vector3:
	return _home


## Advances the state machine by [param delta] seconds and returns
## `{position: Vector3, yaw: float, moved: bool, mode: StringName,
## speed_ratio: float}`. [param is_walkable] is `Callable(x, z) -> bool`;
## [param ground_height] optionally snaps the moved position onto terrain.
func advance(
	delta: float,
	position: Vector3,
	yaw: float,
	is_walkable: Callable,
	ground_height: Callable = Callable()
) -> Dictionary:
	_moved = false
	_speed_ratio = 0.0
	if _stopped or not is_finite(delta) or delta <= 0.0:
		return _result(position, yaw)
	var pos: Vector3 = position
	var current_yaw: float = yaw if is_finite(yaw) else 0.0
	var remaining: float = minf(delta, MAX_SUBSTEP_SECONDS * float(MAX_SUBSTEPS))
	while remaining > 0.000001:
		var step: float = minf(remaining, MAX_SUBSTEP_SECONDS)
		remaining -= step
		match _state:
			STATE_GRAZE:
				_step_graze(step, pos, is_walkable)
			STATE_WALK:
				current_yaw = _step_walk(step, pos, current_yaw, is_walkable, ground_height)
			STATE_ALERT:
				_step_pos = pos
				_timer -= step
				if _timer <= 0.0:
					if _has_threat:
						_begin_panic(pos)
					else:
						_enter_rest(CALM_REST_MIN, CALM_REST_MAX)
			STATE_PANIC:
				current_yaw = _step_panic(step, pos, current_yaw, is_walkable, ground_height)
		# Substep helpers return the new yaw and write the new position here.
		pos = _step_pos
	return _result(pos, current_yaw)


func _step_graze(step: float, pos: Vector3, is_walkable: Callable) -> void:
	_step_pos = pos
	_timer -= step
	if _timer > 0.0:
		return
	if _pick_wander_target(pos, is_walkable):
		_state = STATE_WALK
	else:
		_timer = _rng.randf_range(BLOCKED_REST_MIN, BLOCKED_REST_MAX)


func _step_walk(
	step: float,
	pos: Vector3,
	yaw: float,
	is_walkable: Callable,
	ground_height: Callable
) -> float:
	var offset := Vector2(_target.x - pos.x, _target.z - pos.z)
	var distance: float = offset.length()
	if distance <= ARRIVAL_DISTANCE:
		_enter_rest(GRAZE_REST_MIN, GRAZE_REST_MAX)
		_step_pos = pos
		return yaw
	var desired_yaw: float = atan2(offset.x, offset.y)
	var next_yaw: float = rotate_toward(yaw, desired_yaw, TURN_RATE * step)
	var align: float = maxf(cos(angle_difference(next_yaw, desired_yaw)), 0.0)
	var speed: float = WALK_SPEED * lerpf(TURN_MIN_SPEED_FACTOR, 1.0, align)
	var forward := Vector2(sin(next_yaw), cos(next_yaw)) * (speed * step)
	var leash: float = WANDER_RADIUS + WALK_LEASH_MARGIN
	var stepped: Dictionary = _try_move(pos, forward, leash, is_walkable, ground_height)
	_step_pos = stepped["position"] as Vector3
	if bool(stepped["moved"]):
		_moved = true
		_speed_ratio = clampf(speed / WALK_SPEED, 0.0, 1.0)
	elif bool(stepped["blocked"]) and align > 0.5:
		_enter_rest(BLOCKED_REST_MIN, BLOCKED_REST_MAX)
	return next_yaw


func _step_panic(
	step: float,
	pos: Vector3,
	yaw: float,
	is_walkable: Callable,
	ground_height: Callable
) -> float:
	_timer -= step
	if _timer <= 0.0:
		_enter_rest(CALM_REST_MIN, CALM_REST_MAX)
		_step_pos = pos
		return yaw
	var desired_yaw: float = atan2(_flee_dir.x, _flee_dir.y)
	var next_yaw: float = rotate_toward(yaw, desired_yaw, TURN_RATE * PANIC_TURN_MULTIPLIER * step)
	var align: float = maxf(cos(angle_difference(next_yaw, desired_yaw)), 0.0)
	var speed: float = PANIC_SPEED * lerpf(0.35, 1.0, align)
	var forward := Vector2(sin(next_yaw), cos(next_yaw)) * (speed * step)
	var stepped: Dictionary = _try_move(pos, forward, PANIC_RADIUS, is_walkable, ground_height)
	_step_pos = stepped["position"] as Vector3
	if bool(stepped["moved"]):
		_moved = true
		_speed_ratio = clampf(speed / WALK_SPEED, 0.0, 1.5)
	elif bool(stepped["blocked"]) and align > 0.5:
		_enter_rest(CALM_REST_MIN, CALM_REST_MAX)
	return next_yaw


func _enter_rest(min_seconds: float, max_seconds: float) -> void:
	_state = STATE_GRAZE
	_has_threat = false
	_timer = _rng.randf_range(min_seconds, max_seconds)


func _begin_panic(pos: Vector3) -> void:
	_state = STATE_PANIC
	_timer = PANIC_SECONDS
	_step_pos = pos
	var away := Vector2.ZERO
	if _has_threat:
		away = Vector2(pos.x - _threat.x, pos.z - _threat.z)
	if away.length_squared() <= 0.0001:
		away = Vector2(pos.x - _home.x, pos.z - _home.z)
	if away.length_squared() <= 0.0001:
		away = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	if away.length_squared() <= 0.0001:
		away = Vector2(0.0, 1.0)
	_flee_dir = away.normalized()


func _pick_wander_target(pos: Vector3, is_walkable: Callable) -> bool:
	var min_radius: float = WANDER_RADIUS * MIN_TARGET_RADIUS_FRACTION
	var min_squared: float = min_radius * min_radius
	var max_squared: float = WANDER_RADIUS * WANDER_RADIUS
	for _attempt: int in range(TARGET_ATTEMPTS):
		var angle: float = _rng.randf_range(0.0, TAU)
		var radius: float = sqrt(_rng.randf_range(min_squared, max_squared))
		var candidate := Vector3(
			_home.x + cos(angle) * radius, _home.y, _home.z + sin(angle) * radius
		)
		if _planar_distance(candidate, pos) < MIN_TARGET_DISTANCE:
			continue
		if _is_walkable(is_walkable, candidate.x, candidate.z):
			_target = candidate
			return true
	# Fallback: cross to the far side of home so the sheep still visibly moves.
	var across := Vector2(_home.x - pos.x, _home.z - pos.z)
	if across.length() > 0.01:
		var direction: Vector2 = across.normalized()
		for fraction: float in [0.8, 0.5]:
			var candidate := Vector3(
				_home.x + direction.x * WANDER_RADIUS * fraction,
				_home.y,
				_home.z + direction.y * WANDER_RADIUS * fraction
			)
			if _is_walkable(is_walkable, candidate.x, candidate.z):
				_target = candidate
				return true
	return false


func _try_move(
	pos: Vector3,
	forward: Vector2,
	leash_radius: float,
	is_walkable: Callable,
	ground_height: Callable
) -> Dictionary:
	var candidates: Array[Vector2] = [forward, Vector2(forward.x, 0.0), Vector2(0.0, forward.y)]
	for move: Vector2 in candidates:
		if move.length_squared() <= 0.0000001:
			continue
		var candidate := Vector3(pos.x + move.x, pos.y, pos.z + move.y)
		var home_distance: float = _planar_distance(candidate, _home)
		# Outside the leash a sheep may only move back toward home, never further.
		if home_distance > leash_radius and home_distance >= _planar_distance(pos, _home):
			continue
		if not _is_walkable(is_walkable, candidate.x, candidate.z):
			continue
		if ground_height.is_valid():
			var height_value: Variant = ground_height.call(candidate.x, candidate.z)
			if (height_value is float or height_value is int) and is_finite(float(height_value)):
				candidate.y = float(height_value)
		return {"position": candidate, "moved": true, "blocked": false}
	return {"position": pos, "moved": false, "blocked": true}


func _result(pos: Vector3, yaw: float) -> Dictionary:
	return {
		"position": pos,
		"yaw": wrapf(yaw, -PI, PI),
		"moved": _moved,
		"mode": get_mode(),
		"speed_ratio": _speed_ratio if _moved else 0.0,
	}


## Nearest living unit (any owner) to [param position] among [param units],
## or null. Used by the entity fallback when a struck sheep has no recorded
## threat direction.
static func nearest_living_unit(units: Array, position: Vector3) -> Variant:
	var best: Variant = null
	var best_distance: float = INF
	for unit: Variant in units:
		if not (unit is Object):
			continue
		var node: Object = unit as Object
		if not node.has_method("is_alive") or not bool(node.call("is_alive")):
			continue
		if not (unit is Node3D):
			continue
		var unit_pos: Vector3 = (unit as Node3D).global_position
		var distance: float = _planar_distance(unit_pos, position)
		if distance < best_distance:
			best_distance = distance
			best = unit
	return best


static func _is_walkable(is_walkable: Callable, x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if not is_walkable.is_valid():
		return true
	return bool(is_walkable.call(x, z))


static func _planar_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
