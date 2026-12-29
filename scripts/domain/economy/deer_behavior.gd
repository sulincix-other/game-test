class_name DeerBehavior
extends RefCounted
## Pure, deterministic AoE2-style herd-deer behavior for one wild deer node.
##
## Driven by [ResourceNodeEntity] from the world's resource-node tick. Owns no
## scene nodes: the caller supplies the current position/yaw, a walkability
## predicate `Callable(x, z) -> bool`, an optional ground-height sampler and an
## optional route planner `Callable(from: Vector2, to: Vector2) -> Array` (used
## to route a bolt around walls/forests). Every tuning value lives here.
##
## Cycle: graze rest -> slow short wander inside [constant WANDER_RADIUS] of
## home -> rest. When a living land unit enters [constant ALERT_RADIUS] or the
## world reports damage via [method alert_threat], the deer snaps alert for
## [constant ALERT_SECONDS], then bolts away from the threat at
## [constant FLEE_SPEED] for up to [constant FLEE_SECONDS] (ending sooner once
## the threat is farther than [constant FLEE_STOP_RANGE]). A completed bolt
## settles a new home at the landing spot so the deer grazes there instead of
## snapping back. The flee burst stays inside [constant LEASH_RADIUS] of the
## home it started from so a single bolt cannot teleport the herd across the map;
## repeated bolts walk the herd gradually.

const STATE_GRAZE: StringName = &"graze"
const STATE_WALK: StringName = &"walk"
const STATE_ALERT: StringName = &"alert"
const STATE_FLEE: StringName = &"flee"

const WANDER_RADIUS: float = 3.8
const WALK_SPEED: float = 0.85
const MIN_TARGET_DISTANCE: float = 1.2
const ARRIVAL_DISTANCE: float = 0.15
const TURN_RATE: float = 5.0
const GRAZE_REST_MIN: float = 3.0
const GRAZE_REST_MAX: float = 7.0
const INITIAL_REST_MIN: float = 0.5
const INITIAL_REST_MAX: float = 1.8
const BLOCKED_REST_MIN: float = 1.0
const BLOCKED_REST_MAX: float = 2.2
const ALERT_RADIUS: float = 4.5
const ALERT_SECONDS: float = 0.35
const FLEE_SPEED: float = 4.5
const FLEE_SECONDS: float = 2.6
const FLEE_STOP_RANGE: float = 7.0
const FLEE_TURN_MULTIPLIER: float = 2.0
const LEASH_RADIUS: float = 9.0
const HERD_RADIUS: float = 4.5
const CALM_REST_MIN: float = 1.5
const CALM_REST_MAX: float = 3.0
const MAX_SUBSTEP_SECONDS: float = 0.05
const MAX_SUBSTEPS: int = 40
const TARGET_ATTEMPTS: int = 16

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _home: Vector3 = Vector3.ZERO
var _target: Vector3 = Vector3.ZERO
var _state: StringName = STATE_GRAZE
var _timer: float = 0.0
var _threat: Vector3 = Vector3.ZERO
var _has_threat: bool = false
var _threat_source_id: int = 0
var _flee_started: bool = false
var _speed_ratio: float = 0.0
var _speed: float = 0.0
var _moved: bool = false
var _stopped: bool = false
var _step_pos: Vector3 = Vector3.ZERO


func _init(seed_value: int = 0) -> void:
	_rng.seed = hash("bannerfall.deer.%d" % seed_value)


func reset_home(home_position: Vector3, initial: bool = false) -> void:
	_home = home_position
	_state = STATE_GRAZE
	_stopped = false
	_has_threat = false
	_threat_source_id = 0
	_flatten_flee()
	_moved = false
	_speed_ratio = 0.0
	_speed = 0.0
	if initial:
		_timer = _rng.randf_range(INITIAL_REST_MIN, INITIAL_REST_MAX)
	else:
		_timer = _rng.randf_range(CALM_REST_MIN, CALM_REST_MAX)


## World hook for damage/startle from [param source_position]: snaps to alert,
## or refreshes a bolting deer's flee timer when hit again.
func alert_threat(source_position: Vector3, source_id: int = 0) -> void:
	if _stopped or not is_finite(source_position.x) or not is_finite(source_position.z):
		return
	_threat = source_position
	_has_threat = true
	_threat_source_id = source_id
	if _state == STATE_FLEE:
		_timer = FLEE_SECONDS
		return
	if _state == STATE_ALERT:
		return
	_state = STATE_ALERT
	_timer = ALERT_SECONDS
	_moved = false


## Idempotent proximity/herd startle: records the threat and begins alerting
## once, never resetting an alert or flee burst that is already running.
func sense_threat(source_position: Vector3, source_id: int = 0) -> void:
	if _stopped or not is_finite(source_position.x) or not is_finite(source_position.z):
		return
	_threat = source_position
	_has_threat = true
	_threat_source_id = source_id
	if _state == STATE_GRAZE or _state == STATE_WALK:
		_state = STATE_ALERT
		_timer = ALERT_SECONDS
		_moved = false


## Fallback when a deer took damage without a reported attacker position.
func startle_unknown() -> void:
	if _stopped or _has_threat:
		return
	var away := Vector2(_home.x - _step_pos.x, _home.z - _step_pos.z)
	if away.length_squared() <= 0.0001:
		var angle: float = _rng.randf_range(0.0, TAU)
		away = Vector2(cos(angle), sin(angle))
	_threat = Vector3(_step_pos.x - away.x, _step_pos.y, _step_pos.z - away.y)
	_has_threat = true
	_threat_source_id = 0
	_state = STATE_ALERT
	_timer = ALERT_SECONDS


func stop() -> void:
	_state = STATE_GRAZE
	_stopped = true
	_has_threat = false
	_threat_source_id = 0
	_flatten_flee()
	_moved = false
	_speed_ratio = 0.0
	_speed = 0.0
	_timer = 0.0


func is_stopped() -> bool:
	return _stopped


func has_threat() -> bool:
	return _has_threat


func get_threat_position() -> Vector3:
	return _threat


func get_threat_source_id() -> int:
	return _threat_source_id


func get_home_position() -> Vector3:
	return _home


func get_target_position() -> Vector3:
	return _target


func get_state() -> StringName:
	return _state


func get_mode() -> StringName:
	match _state:
		STATE_WALK:
			return &"walk"
		STATE_ALERT:
			return &"alert"
		STATE_FLEE:
			return &"flee"
		_:
			return &"graze"


func get_speed() -> float:
	return _speed if _moved else 0.0


## Gait speed relative to normal walk speed (0 idle, 1 walk, >1 flee).
func get_speed_ratio() -> float:
	return _speed_ratio if _moved else 0.0


func is_fleeing() -> bool:
	return _state == STATE_FLEE


## Advances by [param delta] seconds and returns
## `{position, yaw, moved, mode, speed, speed_ratio, home_changed}`.
func advance(
	delta: float,
	position: Vector3,
	yaw: float,
	units: Array,
	is_walkable: Callable,
	ground_height: Callable = Callable(),
	plan_route: Callable = Callable(),
	check_proximity: bool = true
) -> Dictionary:
	_moved = false
	_speed_ratio = 0.0
	_speed = 0.0
	if _stopped or not is_finite(delta) or delta <= 0.0:
		return _result(position, yaw, false)
	var pos: Vector3 = position
	_step_pos = pos
	var current_yaw: float = yaw if is_finite(yaw) else 0.0
	var home_before: Vector3 = _home
	var remaining: float = minf(delta, MAX_SUBSTEP_SECONDS * float(MAX_SUBSTEPS))
	while remaining > 0.000001:
		var step: float = minf(remaining, MAX_SUBSTEP_SECONDS)
		remaining -= step
		if check_proximity:
			_check_proximity_threat(units, pos)
		match _state:
			STATE_GRAZE:
				_step_graze(step, pos, is_walkable)
			STATE_WALK:
				current_yaw = _step_walk(step, pos, current_yaw, is_walkable, ground_height)
			STATE_ALERT:
				_step_alert(step, pos)
			STATE_FLEE:
				current_yaw = _step_flee(
					step, pos, current_yaw, is_walkable, ground_height, plan_route
				)
		pos = _step_pos
	return _result(pos, current_yaw, not _home.is_equal_approx(home_before))


func _check_proximity_threat(units: Array, pos: Vector3) -> void:
	if _state == STATE_FLEE:
		return
	var nearest: Variant = null
	var nearest_distance: float = ALERT_RADIUS
	for unit: Variant in units:
		if not _is_land_unit(unit):
			continue
		var unit_pos: Vector3 = _unit_position(unit)
		var distance: float = Vector2(unit_pos.x - pos.x, unit_pos.z - pos.z).length()
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest = unit
	if nearest != null:
		sense_threat(_unit_position(nearest), _unit_id(nearest))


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
	var speed: float = WALK_SPEED * lerpf(0.3, 1.0, align)
	var forward := Vector2(sin(next_yaw), cos(next_yaw)) * (speed * step)
	var stepped: Dictionary = _try_move(
		pos, forward, WANDER_RADIUS + 0.4, _home, is_walkable, ground_height
	)
	_step_pos = stepped["position"] as Vector3
	if bool(stepped["moved"]):
		_moved = true
		_speed = speed
		_speed_ratio = clampf(speed / WALK_SPEED, 0.0, 1.0)
	elif bool(stepped["blocked"]) and align > 0.5:
		_enter_rest(BLOCKED_REST_MIN, BLOCKED_REST_MAX)
	return next_yaw


func _step_alert(step: float, pos: Vector3) -> void:
	_step_pos = pos
	_timer -= step
	if _timer <= 0.0:
		_state = STATE_FLEE
		_timer = FLEE_SECONDS
		_flee_started = true


func _step_flee(
	step: float,
	pos: Vector3,
	yaw: float,
	is_walkable: Callable,
	ground_height: Callable,
	_plan_route: Callable
) -> float:
	_timer -= step
	if _timer <= 0.0:
		_settle_at(pos)
		_step_pos = pos
		return yaw
	var away := Vector2(pos.x - _threat.x, pos.z - _threat.z)
	if away.length_squared() <= 0.0001:
		away = Vector2(pos.x - _home.x, pos.z - _home.z)
	if away.length_squared() <= 0.0001:
		away = Vector2(0.0, 1.0)
	var desired_yaw: float = atan2(away.x, away.y)
	var next_yaw: float = rotate_toward(
		yaw, desired_yaw, TURN_RATE * FLEE_TURN_MULTIPLIER * step
	)
	var align: float = maxf(cos(angle_difference(next_yaw, desired_yaw)), 0.0)
	var speed: float = FLEE_SPEED * lerpf(0.45, 1.0, align)
	var forward := Vector2(sin(next_yaw), cos(next_yaw)) * (speed * step)
	var stepped: Dictionary = _try_flee_step(pos, forward, is_walkable, ground_height)
	_step_pos = stepped["position"] as Vector3
	if bool(stepped["moved"]):
		_moved = true
		_speed = speed
		_speed_ratio = clampf(speed / WALK_SPEED, 0.0, 2.5)
	if not _has_threat:
		return next_yaw
	var threat_distance: float = Vector2(pos.x - _threat.x, pos.z - _threat.z).length()
	if _flee_started and _timer <= FLEE_SECONDS - 0.6 and threat_distance > FLEE_STOP_RANGE:
		_settle_at(_step_pos)
	return next_yaw


func _try_flee_step(
	pos: Vector3,
	forward: Vector2,
	is_walkable: Callable,
	ground_height: Callable
) -> Dictionary:
	var length: float = forward.length()
	if length <= 0.0000001:
		return {"position": pos, "moved": false}
	var direction: Vector2 = forward / length
	var candidates: Array[Vector2] = [
		forward,
		forward.rotated(0.6),
		forward.rotated(-0.6),
		Vector2(direction.x * length, 0.0),
		Vector2(0.0, direction.y * length),
		forward.rotated(1.15),
		forward.rotated(-1.15),
	]
	# A deer never bolts further than its flee leash from the home it started at.
	for move: Vector2 in candidates:
		if move.length_squared() <= 0.0000001:
			continue
		var candidate := Vector3(pos.x + move.x, pos.y, pos.z + move.y)
		if _planar_distance(candidate, _home) > LEASH_RADIUS:
			continue
		if not _is_walkable(is_walkable, candidate.x, candidate.z):
			continue
		if ground_height.is_valid():
			var height_value: Variant = ground_height.call(candidate.x, candidate.z)
			if (height_value is float or height_value is int) and is_finite(float(height_value)):
				candidate.y = float(height_value)
		return {"position": candidate, "moved": true}
	# Cornered or at a bounds/water edge: stop in place instead of jittering.
	return {"position": pos, "moved": false}


func _settle_at(pos: Vector3) -> void:
	_home = pos
	_has_threat = false
	_threat_source_id = 0
	_flatten_flee()
	_enter_rest(CALM_REST_MIN, CALM_REST_MAX)


func _enter_rest(min_seconds: float, max_seconds: float) -> void:
	_state = STATE_GRAZE
	_has_threat = false
	_flatten_flee()
	_timer = _rng.randf_range(min_seconds, max_seconds)


func _flatten_flee() -> void:
	_flee_started = false


func _pick_wander_target(pos: Vector3, is_walkable: Callable) -> bool:
	var max_squared: float = WANDER_RADIUS * WANDER_RADIUS
	for _attempt: int in range(TARGET_ATTEMPTS):
		var angle: float = _rng.randf_range(0.0, TAU)
		var radius: float = sqrt(_rng.randf_range(0.0, max_squared))
		var candidate := Vector3(
			_home.x + cos(angle) * radius, _home.y, _home.z + sin(angle) * radius
		)
		if _planar_distance(candidate, pos) < MIN_TARGET_DISTANCE:
			continue
		if _is_walkable(is_walkable, candidate.x, candidate.z):
			_target = candidate
			return true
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
	leash_center: Vector3,
	is_walkable: Callable,
	ground_height: Callable
) -> Dictionary:
	var candidates: Array[Vector2] = [
		forward,
		Vector2(forward.x, 0.0),
		Vector2(0.0, forward.y),
	]
	for move: Vector2 in candidates:
		if move.length_squared() <= 0.0000001:
			continue
		var candidate := Vector3(pos.x + move.x, pos.y, pos.z + move.y)
		var home_distance: float = _planar_distance(candidate, leash_center)
		if home_distance > leash_radius and home_distance >= _planar_distance(pos, leash_center):
			continue
		if not _is_walkable(is_walkable, candidate.x, candidate.z):
			continue
		if ground_height.is_valid():
			var height_value: Variant = ground_height.call(candidate.x, candidate.z)
			if (height_value is float or height_value is int) and is_finite(float(height_value)):
				candidate.y = float(height_value)
		return {"position": candidate, "moved": true, "blocked": false}
	return {"position": pos, "moved": false, "blocked": true}


func _result(pos: Vector3, yaw: float, home_changed: bool) -> Dictionary:
	return {
		"position": pos,
		"yaw": wrapf(yaw, -PI, PI),
		"moved": _moved,
		"mode": get_mode(),
		"speed": get_speed(),
		"speed_ratio": get_speed_ratio(),
		"home_changed": home_changed,
	}


static func _is_land_unit(unit: Variant) -> bool:
	if not (unit is Object):
		return false
	var node: Object = unit as Object
	if not node.has_method("is_alive") or not bool(node.call("is_alive")):
		return false
	if node.has_method("is_naval") and bool(node.call("is_naval")):
		return false
	return true


static func _unit_id(unit: Variant) -> int:
	if not (unit is Object):
		return 0
	var node: Object = unit as Object
	if node.has_method("get_entity_id"):
		return int(node.call("get_entity_id"))
	var value: Variant = node.get("entity_id")
	return int(value) if value is int or value is float else 0


static func _unit_position(unit: Variant) -> Vector3:
	if unit is Node3D:
		return (unit as Node3D).global_position
	return Vector3.ZERO


static func _is_walkable(is_walkable: Callable, x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if not is_walkable.is_valid():
		return true
	return bool(is_walkable.call(x, z))


static func _planar_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
