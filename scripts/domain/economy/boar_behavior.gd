class_name BoarBehavior
extends RefCounted
## Pure, deterministic AoE2-style wild boar behavior for one boar node.
##
## Calm: graze rest -> slow snuffle/wander inside [constant WANDER_RADIUS] of
## home; a living land unit inside melee range is struck every
## [constant ATTACK_INTERVAL] seconds without chasing. Attacked/damaged (via
## [method enrage]) the boar becomes enraged: it selects the attacker (or the
## nearest living land unit when unavailable) and charges at
## [constant CHARGE_SPEED], stopping at [constant ATTACK_RANGE] to gore on the
## attack interval. It gives up when the target dies, leaves
## [constant AGGRO_LEASH_RADIUS] of the boar's home, or the aggro timer
## [constant AGGRO_SECONDS] runs out without the target staying near; it then
## walks home (`return` mode) and resumes grazing (health is never restored).
## Steering slides around blockers and uses an optional world route planner
## for longer chases/returns so obstacles, walls, water, mountains and bounds
## are never crossed.

const STATE_CALM: StringName = &"calm"
const STATE_CHARGE: StringName = &"charge"
const STATE_RETURN: StringName = &"return"

const WANDER_RADIUS: float = 2.8
const WALK_SPEED: float = 0.65
const MIN_TARGET_DISTANCE: float = 1.0
const ARRIVAL_DISTANCE: float = 0.15
const TURN_RATE: float = 5.0
const GRAZE_REST_MIN: float = 4.0
const GRAZE_REST_MAX: float = 8.0
const INITIAL_REST_MIN: float = 1.2
const INITIAL_REST_MAX: float = 2.4
const BLOCKED_REST_MIN: float = 1.5
const BLOCKED_REST_MAX: float = 3.0
const CHARGE_SPEED: float = 4.1
const RETURN_SPEED: float = 2.6
const ATTACK_RANGE: float = 1.8
const ATTACK_INTERVAL: float = 1.4
const ATTACK_DAMAGE: float = 6.0
const AGGRO_LEASH_RADIUS: float = 15.0
const AGGRO_SECONDS: float = 7.0
const AGGRO_REFRESH_RADIUS: float = 8.0
const RETARGET_RADIUS: float = 12.0
const RETURN_ARRIVAL: float = 0.3
const REPATH_INTERVAL: float = 0.4
const REPATH_TARGET_MOVE: float = 1.0
const WAYPOINT_DISTANCE: float = 0.45
const MAX_SUBSTEP_SECONDS: float = 0.07
const MAX_SUBSTEPS: int = 40
const TARGET_ATTEMPTS: int = 16

var _entity_id: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _home: Vector3 = Vector3.ZERO
var _target_point: Vector3 = Vector3.ZERO
var _state: StringName = STATE_CALM
var _timer: float = 0.0
var _calm_walking: bool = false
var _threat: Vector3 = Vector3.ZERO
var _has_threat: bool = false
var _enraged: bool = false
var _target_id: int = 0
var _aggro_timer: float = 0.0
var _attack_timer: float = 0.0
var _attack_pulse: int = 0
var _attacking_melee: bool = false
var _moved: bool = false
var _speed: float = 0.0
var _speed_ratio: float = 0.0
var _stopped: bool = false
var _step_pos: Vector3 = Vector3.ZERO
var _pending_attacks: Array = []
var _route: Array[Vector3] = []
var _route_goal: Vector2 = Vector2.INF
var _repath_timer: float = 0.0
var _route_domain: StringName = &""


func _init(seed_value: int = 0) -> void:
	_entity_id = seed_value
	_rng.seed = hash("bannerfall.boar.%d" % seed_value)


func reset_home(home_position: Vector3, initial: bool = false) -> void:
	_home = home_position
	_state = STATE_CALM
	_stopped = false
	_clear_combat()
	_calm_walking = false
	_moved = false
	_speed = 0.0
	_speed_ratio = 0.0
	_attack_timer = 0.0
	_pending_attacks.clear()
	_clear_route()
	if initial:
		_timer = _rng.randf_range(INITIAL_REST_MIN, INITIAL_REST_MAX)
	else:
		_timer = _rng.randf_range(GRAZE_REST_MIN, GRAZE_REST_MAX)


## World hook: the boar was attacked/damaged from [param source_position].
## Enrages immediately, prefers [param source_id] as target and refreshes the
## aggro timer. Repeated hits keep it enraged and switch to the new attacker.
func enrage(source_position: Vector3 = Vector3.ZERO, source_id: int = 0) -> void:
	if _stopped:
		return
	if is_finite(source_position.x) and is_finite(source_position.z):
		_threat = source_position
		_has_threat = true
	if source_id > 0:
		_target_id = source_id
	_enraged = true
	_aggro_timer = AGGRO_SECONDS
	_attacking_melee = false
	if _state != STATE_CHARGE:
		_state = STATE_CHARGE
		_clear_route()
		_repath_timer = 0.0
		_calm_walking = false


## Calm self-defense: hurt or cornered without a source still enrages using
## the nearest living land unit during the next tick.
func enrage_unknown() -> void:
	if _stopped:
		return
	if not _enraged:
		_target_id = 0
	_enraged = true
	_aggro_timer = AGGRO_SECONDS
	_attacking_melee = false
	if _state != STATE_CHARGE:
		_state = STATE_CHARGE
		_clear_route()
		_repath_timer = 0.0


func stop() -> void:
	_state = STATE_CALM
	_stopped = true
	_clear_combat()
	_calm_walking = false
	_clear_route()
	_moved = false
	_speed = 0.0
	_speed_ratio = 0.0
	_attack_timer = 0.0
	_timer = 0.0
	_pending_attacks.clear()


func is_stopped() -> bool:
	return _stopped


func is_enraged() -> bool:
	return _enraged


func has_threat() -> bool:
	return _enraged


func get_threat_position() -> Vector3:
	return _threat


func get_target_id() -> int:
	return _target_id


func get_aggro_remaining() -> float:
	return _aggro_timer if _enraged else 0.0


func get_attack_pulse_count() -> int:
	return _attack_pulse


func get_home_position() -> Vector3:
	return _home


func get_state() -> StringName:
	return _state


func get_mode() -> StringName:
	if _attacking_melee:
		return &"attack"
	match _state:
		STATE_CHARGE:
			return &"charge"
		STATE_RETURN:
			return &"return"
		_:
			return &"walk" if _calm_walking else &"graze"


func get_speed() -> float:
	return _speed if _moved else 0.0


## Gait speed relative to normal walk speed (0 idle, 1 walk, >1 charge).
func get_speed_ratio() -> float:
	return _speed_ratio if _moved else 0.0


## Advances by [param delta] and returns
## `{position, yaw, moved, mode, speed, speed_ratio, home_changed, attacks}`
## where `attacks` lists the living units struck this tick (the caller applies
## the damage through its combat pipeline).
func advance(
	delta: float,
	position: Vector3,
	yaw: float,
	units: Array,
	is_walkable: Callable,
	ground_height: Callable = Callable(),
	plan_route: Callable = Callable()
) -> Dictionary:
	_moved = false
	_speed = 0.0
	_speed_ratio = 0.0
	_attacking_melee = false
	_pending_attacks.clear()
	if _stopped or not is_finite(delta) or delta <= 0.0:
		return _result(position, yaw, false)
	var pos: Vector3 = position
	_step_pos = pos
	var current_yaw: float = yaw if is_finite(yaw) else 0.0
	var home_before: Vector3 = _home
	var remaining: float = minf(delta, MAX_SUBSTEP_SECONDS * float(MAX_SUBSTEPS))
	# Fast path: calm resting boar away from any unit cannot move or attack.
	if (
		_state == STATE_CALM and not _calm_walking and _timer > remaining
		and units.is_empty()
	):
		_timer -= remaining
		_repath_timer = maxf(_repath_timer - remaining, 0.0)
		_attack_timer = 0.0
		_step_pos = pos
		return _result(pos, current_yaw, false)
	_repath_timer = maxf(_repath_timer - remaining, 0.0)
	while remaining > 0.000001:
		var step: float = minf(remaining, MAX_SUBSTEP_SECONDS)
		remaining -= step
		match _state:
			STATE_CALM:
				current_yaw = _step_calm(
					step, pos, current_yaw, units, is_walkable, ground_height
				)
			STATE_CHARGE:
				current_yaw = _step_charge(
					step, pos, current_yaw, units, is_walkable, ground_height, plan_route
				)
			STATE_RETURN:
				current_yaw = _step_return(
					step, pos, current_yaw, is_walkable, ground_height, plan_route
				)
		pos = _step_pos
	return _result(pos, current_yaw, not _home.is_equal_approx(home_before))


func _step_calm(
	step: float,
	pos: Vector3,
	yaw: float,
	units: Array,
	is_walkable: Callable,
	ground_height: Callable
) -> float:
	var melee: Variant = _pick_melee_target(units, pos)
	if melee != null:
		_attacking_melee = true
		_step_pos = pos
		_tick_attack_timer(step, melee)
		return _face_point(pos, yaw, _unit_position(melee), TURN_RATE * 2.0 * step)
	_attack_timer = 0.0
	if _calm_walking:
		return _step_calm_walk(step, pos, yaw, is_walkable, ground_height)
	_step_pos = pos
	_timer -= step
	if _timer > 0.0:
		return yaw
	if _pick_wander_target(pos, is_walkable):
		_calm_walking = true
	else:
		_timer = _rng.randf_range(BLOCKED_REST_MIN, BLOCKED_REST_MAX)
	return yaw


func _step_calm_walk(
	step: float,
	pos: Vector3,
	yaw: float,
	is_walkable: Callable,
	ground_height: Callable
) -> float:
	var offset := Vector2(_target_point.x - pos.x, _target_point.z - pos.z)
	var distance: float = offset.length()
	if distance <= ARRIVAL_DISTANCE:
		_calm_walking = false
		_timer = _rng.randf_range(GRAZE_REST_MIN, GRAZE_REST_MAX)
		_step_pos = pos
		return yaw
	var desired_yaw: float = atan2(offset.x, offset.y)
	var next_yaw: float = rotate_toward(yaw, desired_yaw, TURN_RATE * step)
	var align: float = maxf(cos(angle_difference(next_yaw, desired_yaw)), 0.0)
	var speed: float = WALK_SPEED * lerpf(0.3, 1.0, align)
	var forward := Vector2(sin(next_yaw), cos(next_yaw)) * (speed * step)
	var stepped: Dictionary = _try_move(pos, forward, WANDER_RADIUS + 0.4, true, is_walkable, ground_height)
	_step_pos = stepped["position"] as Vector3
	if bool(stepped["moved"]):
		_moved = true
		_speed = speed
		_speed_ratio = clampf(speed / WALK_SPEED, 0.0, 1.0)
	elif bool(stepped["blocked"]) and align > 0.5:
		_calm_walking = false
		_timer = _rng.randf_range(BLOCKED_REST_MIN, BLOCKED_REST_MAX)
	return next_yaw


func _step_charge(
	step: float,
	pos: Vector3,
	yaw: float,
	units: Array,
	is_walkable: Callable,
	ground_height: Callable,
	plan_route: Callable
) -> float:
	var had_known_target: bool = _target_id > 0
	var target: Variant = _resolve_charge_target(units, pos)
	if target == null:
		if had_known_target:
			# A known target that died or left the world ends the chase at once;
			# a new attacker hit still retargets via enrage(source, source_id).
			_begin_return(pos)
		else:
			_aggro_timer -= step
			if _aggro_timer <= 0.0:
				_begin_return(pos)
		_step_pos = pos
		return yaw
	var target_pos: Vector3 = _unit_position(target)
	var target_id: int = _unit_id(target)
	if _target_id != target_id:
		_target_id = target_id
		_clear_route()
		_repath_timer = 0.0
	var home_distance: float = _planar_distance(target_pos, _home)
	if home_distance > AGGRO_LEASH_RADIUS:
		_begin_return(pos)
		_step_pos = pos
		return yaw
	var distance: float = _planar_distance(target_pos, pos)
	if distance <= AGGRO_REFRESH_RADIUS:
		_aggro_timer = AGGRO_SECONDS
	else:
		_aggro_timer -= step
		if _aggro_timer <= 0.0:
			_begin_return(pos)
			_step_pos = pos
			return yaw
	if distance <= ATTACK_RANGE:
		_attacking_melee = true
		_step_pos = pos
		_tick_attack_timer(step, target)
		return _face_point(pos, yaw, target_pos, TURN_RATE * 2.5 * step)
	# Chase: use the planned route when available, otherwise steer directly.
	yaw = _face_point(pos, yaw, target_pos, TURN_RATE * 2.0 * step)
	_move_actor(step, pos, target_pos, CHARGE_SPEED, is_walkable, ground_height, plan_route)
	return yaw


func _step_return(
	step: float,
	pos: Vector3,
	yaw: float,
	is_walkable: Callable,
	ground_height: Callable,
	plan_route: Callable
) -> float:
	if _planar_distance(pos, _home) <= RETURN_ARRIVAL:
		_state = STATE_CALM
		_calm_walking = false
		_attack_timer = 0.0
		_timer = _rng.randf_range(GRAZE_REST_MIN, GRAZE_REST_MAX)
		_clear_route()
		_step_pos = pos
		return yaw
	yaw = _face_point(pos, yaw, _home, TURN_RATE * 2.0 * step)
	_move_actor(step, pos, _home, RETURN_SPEED, is_walkable, ground_height, plan_route)
	return yaw


## Moves the boar one substep toward [param goal] at [param speed] using the
## planned route when available and validated slide steering as fallback.
## Writes `_step_pos`, `_moved`, `_speed` and `_speed_ratio`.
func _move_actor(
	step: float,
	pos: Vector3,
	goal: Vector3,
	speed: float,
	is_walkable: Callable,
	ground_height: Callable,
	plan_route: Callable
) -> void:
	_step_pos = pos
	_ensure_route(pos, goal, plan_route)
	var max_step: float = speed * step
	var candidates: Array[Vector2] = []
	if not _route.is_empty():
		while not _route.is_empty() and _planar_distance(pos, _route[0]) <= WAYPOINT_DISTANCE:
			_route.remove_at(0)
	if not _route.is_empty():
		var waypoint: Vector3 = _route[0]
		var route_offset := Vector2(waypoint.x - pos.x, waypoint.z - pos.z)
		if route_offset.length_squared() > 0.000001:
			var route_dir: Vector2 = route_offset.normalized()
			candidates.append(route_dir * minf(max_step, route_offset.length()))
	var goal_offset := Vector2(goal.x - pos.x, goal.z - pos.z)
	if goal_offset.length_squared() > 0.000001:
		var goal_dir: Vector2 = goal_offset.normalized()
		candidates.append(goal_dir * minf(max_step, goal_offset.length()))
		candidates.append((goal_dir * minf(max_step, goal_offset.length())).rotated(0.7))
		candidates.append((goal_dir * minf(max_step, goal_offset.length())).rotated(-0.7))
	for forward: Vector2 in candidates:
		var stepped: Dictionary = _try_move(pos, forward, INF, true, is_walkable, ground_height)
		if not bool(stepped["moved"]):
			continue
		_step_pos = stepped["position"] as Vector3
		_moved = true
		_speed = speed
		var base: float = WALK_SPEED if WALK_SPEED > 0.0 else 1.0
		_speed_ratio = clampf(speed / base, 0.0, 2.5)
		return


func _ensure_route(pos: Vector3, goal: Vector3, plan_route: Callable) -> void:
	var goal_2d := Vector2(goal.x, goal.z)
	if (
		_repath_timer > 0.0
		and is_finite(_route_goal.x)
		and _route_goal.distance_to(goal_2d) <= REPATH_TARGET_MOVE
	):
		return
	_repath_timer = REPATH_INTERVAL
	_route_goal = goal_2d
	_route.clear()
	if not plan_route.is_valid():
		return
	var raw: Variant = plan_route.call(Vector2(pos.x, pos.z), goal_2d)
	if not (raw is Array):
		return
	for point: Variant in raw as Array:
		if point is Vector3:
			_route.append(point as Vector3)


func _resolve_charge_target(units: Array, pos: Vector3) -> Variant:
	if _target_id > 0:
		for unit: Variant in units:
			if _is_land_unit(unit) and _unit_id(unit) == _target_id:
				return unit
		return null
	# Unknown attacker (damaged without a source): fall back to the nearest
	# living land unit inside the home leash and retarget radius.
	var best: Variant = null
	var best_distance: float = INF
	for unit: Variant in units:
		if not _is_land_unit(unit):
			continue
		var unit_pos: Vector3 = _unit_position(unit)
		if _planar_distance(unit_pos, _home) > AGGRO_LEASH_RADIUS:
			continue
		var distance: float = _planar_distance(unit_pos, pos)
		if distance <= RETARGET_RADIUS and distance < best_distance:
			best_distance = distance
			best = unit
	if best != null:
		_target_id = _unit_id(best)
	return best


func _pick_melee_target(units: Array, pos: Vector3) -> Variant:
	var best_any: Variant = null
	var best_any_distance: float = ATTACK_RANGE + 0.0001
	var best_harvester: Variant = null
	var best_harvester_distance: float = ATTACK_RANGE + 0.0001
	for unit: Variant in units:
		if not _is_land_unit(unit):
			continue
		var unit_pos: Vector3 = _unit_position(unit)
		var distance: float = _planar_distance(unit_pos, pos)
		if distance > ATTACK_RANGE:
			continue
		if distance < best_any_distance:
			best_any_distance = distance
			best_any = unit
		if _is_harvesting_this(unit) and distance < best_harvester_distance:
			best_harvester_distance = distance
			best_harvester = unit
	if best_harvester != null:
		return best_harvester
	return best_any


func _tick_attack_timer(step: float, target: Variant) -> void:
	_attack_timer = minf(_attack_timer + step, ATTACK_INTERVAL)
	if _attack_timer < ATTACK_INTERVAL:
		return
	_attack_timer = 0.0
	_attack_pulse += 1
	_pending_attacks.append(target)
	_aggro_timer = AGGRO_SECONDS


func _begin_return(pos: Vector3) -> void:
	_state = STATE_RETURN
	_enraged = false
	_has_threat = false
	_target_id = 0
	_aggro_timer = 0.0
	_attacking_melee = false
	_attack_timer = 0.0
	_calm_walking = false
	_clear_route()
	_step_pos = pos


func _clear_combat() -> void:
	_enraged = false
	_has_threat = false
	_target_id = 0
	_aggro_timer = 0.0
	_attacking_melee = false


func _clear_route() -> void:
	_route.clear()
	_route_goal = Vector2.INF
	_route_domain = &""


func _face_point(pos: Vector3, yaw: float, target: Vector3, max_turn: float) -> float:
	var offset := Vector2(target.x - pos.x, target.z - pos.z)
	if offset.length_squared() <= 0.000001:
		return yaw
	return rotate_toward(yaw, atan2(offset.x, offset.y), max_turn)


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
			_target_point = candidate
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
				_target_point = candidate
				return true
	return false


var _move_result: Dictionary = {}


func _try_move(
	pos: Vector3,
	forward: Vector2,
	max_home_radius: float,
	validate_home: bool,
	is_walkable: Callable,
	ground_height: Callable
) -> Dictionary:
	for pass_index: int in range(5):
		var move_x: float = forward.x
		var move_z: float = forward.y
		if pass_index == 1:
			move_x = forward.x * 0.8253356149 - forward.y * 0.5646424734
			move_z = forward.x * 0.5646424734 + forward.y * 0.8253356149
		elif pass_index == 2:
			move_x = forward.x * 0.8253356149 + forward.y * 0.5646424734
			move_z = -forward.x * 0.5646424734 + forward.y * 0.8253356149
		elif pass_index == 3:
			move_z = 0.0
		elif pass_index == 4:
			move_x = 0.0
		if move_x * move_x + move_z * move_z <= 0.0000001:
			continue
		var candidate := Vector3(pos.x + move_x, pos.y, pos.z + move_z)
		if validate_home and is_finite(max_home_radius):
			var home_distance: float = _planar_distance(candidate, _home)
			if (
				home_distance > max_home_radius
				and home_distance >= _planar_distance(pos, _home)
			):
				continue
		if not _is_walkable(is_walkable, candidate.x, candidate.z):
			continue
		if ground_height.is_valid():
			var height_value: Variant = ground_height.call(candidate.x, candidate.z)
			if (height_value is float or height_value is int) and is_finite(float(height_value)):
				candidate.y = float(height_value)
		_move_result["position"] = candidate
		_move_result["moved"] = true
		_move_result["blocked"] = false
		return _move_result
	_move_result["position"] = pos
	_move_result["moved"] = false
	_move_result["blocked"] = true
	return _move_result

func _is_harvesting_this(unit: Variant) -> bool:
	if not (unit is Object):
		return false
	var node: Object = unit as Object
	if not node.has_method("get_task_target_id") or not node.has_method("get_worker_task"):
		return false
	var target_id: int = int(node.call("get_task_target_id"))
	if target_id != _entity_id:
		return false
	var task: StringName = StringName(String(node.call("get_worker_task")))
	return task == &"gather" or task == &"deliver"


var _result_cache: Dictionary = {}
var _no_attacks: Array = []


func _result(pos: Vector3, yaw: float, home_changed: bool) -> Dictionary:
	_result_cache["position"] = pos
	_result_cache["yaw"] = wrapf(yaw, -PI, PI)
	_result_cache["moved"] = _moved
	_result_cache["mode"] = get_mode()
	_result_cache["speed"] = get_speed()
	_result_cache["speed_ratio"] = get_speed_ratio()
	_result_cache["home_changed"] = home_changed
	_result_cache["attacks"] = (
		_pending_attacks.duplicate() if not _pending_attacks.is_empty() else _no_attacks
	)
	return _result_cache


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
