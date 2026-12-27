class_name SkirmishHeroRangedRules
extends RefCounted
## Pure, renderer-free rules for the aimed hero ranged attack (hero mode).
##
## Every helper is static and deterministic so the authoritative
## [HeroRangedAttackService], the presentation FX and unit tests share the same
## aim sanitizing, aim-cone target scoring, projectile travel math and cooldown
## helpers. Projectiles travel on the horizontal XZ plane; aim direction is
## flattened to XZ and ignores camera pitch.

const REASON_MATCH_INACTIVE: StringName = &"match_inactive"
const REASON_INVALID_HERO: StringName = &"invalid_hero"
const REASON_RANGED_DISABLED: StringName = &"ranged_disabled"
const REASON_COOLDOWN: StringName = &"cooldown"
const REASON_INVALID_AIM: StringName = &"invalid_aim"

const VALID_PROJECTILE_KINDS: Array[StringName] = [&"arrow", &"bolt", &"dagger", &"javelin"]
const DEFAULT_PROJECTILE_KIND: StringName = &"arrow"

const MIN_AIM_LENGTH: float = 0.0001
## Shorter requested aim distances clamp up to this (unless the weapon range is shorter).
const MIN_AIM_DISTANCE: float = 0.5
const MAX_AIM_CONE_DEGREES: float = 180.0
const COOLDOWN_EPSILON: float = 0.0001
## Muzzle offset in front of the hero origin and height above the hero origin.
const MUZZLE_FORWARD_OFFSET: float = 0.6
const MUZZLE_HEIGHT: float = 1.25
## Chest-height impact points used for units and buildings.
const IMPACT_HEIGHT_UNIT: float = 1.0
const IMPACT_HEIGHT_BUILDING: float = 1.6
## Fallback body radius when a hostile exposes neither footprint nor selection radius.
const DEFAULT_TARGET_RADIUS: float = 0.4
## Arc lift (metres) for thrown/lofted projectile kinds in presentation math.
const THROWN_KINDS: Array[StringName] = [&"dagger", &"javelin"]
## Gravity (m/s^2) for the shared arrow/bolt/dagger/javelin parabola.
const ARROW_GRAVITY: float = 14.0
## Elevation above horizontal (degrees) at which the high-arc solution is picked.
const HIGH_ARC_ELEVATION_DEGREES: float = 38.0
## Muzzle height while mounted (rider lifted by the Warhorse saddle).
const MOUNTED_MUZZLE_HEIGHT: float = 2.1
## Exact-intent detection tolerance between |aim_direction.xz| and aim_distance.
const EXACT_INTENT_ABS_TOLERANCE: float = 0.05
const EXACT_INTENT_REL_TOLERANCE: float = 0.01
## Shared hit-volume dimensions for exact-crosshair ray tests.
const UNIT_HIT_HEIGHT: float = 2.0
const BUILDING_HIT_HEIGHT: float = 4.5
const RESOURCE_HIT_HEIGHT: float = 3.0
const HIT_VOLUME_TOLERANCE: float = 0.05
const DEFAULT_HIT_RADIUS: float = 0.4
const BALLISTIC_EPSILON: float = 0.000001


## True when [param definition] enables the aimed ranged attack.
static func is_ranged_enabled(definition: HeroDefinition) -> bool:
	return definition != null and definition.has_ranged_attack()


## Projectile kind for [param definition], falling back to [constant DEFAULT_PROJECTILE_KIND].
static func resolve_projectile_kind(definition: HeroDefinition) -> StringName:
	if definition == null:
		return DEFAULT_PROJECTILE_KIND
	if VALID_PROJECTILE_KINDS.has(definition.ranged_projectile_kind):
		return definition.ranged_projectile_kind
	return DEFAULT_PROJECTILE_KIND


## Flattens [param direction] onto XZ and returns a unit vector, or Vector3.ZERO
## when the input is non-finite or has no usable horizontal component.
static func sanitize_aim_direction(direction: Vector3) -> Vector3:
	if not (is_finite(direction.x) and is_finite(direction.z)):
		return Vector3.ZERO
	var flat := Vector3(direction.x, 0.0, direction.z)
	var length: float = flat.length()
	if length <= MIN_AIM_LENGTH:
		return Vector3.ZERO
	return flat / length


## Resolves the requested shot travel distance: non-positive/non-finite requests
## use the full weapon range, everything else clamps into [MIN_AIM_DISTANCE, range].
static func sanitize_aim_distance(requested: float, max_range: float) -> float:
	if not is_finite(max_range) or max_range <= 0.0:
		return 0.0
	if not is_finite(requested) or requested <= 0.0:
		return max_range
	return clampf(requested, minf(MIN_AIM_DISTANCE, max_range), max_range)


## Horizontal XZ distance between two world positions.
static func planar_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


## True when a target at [param target_position] with [param target_radius] lies
## inside the aim cone of total width [param cone_degrees] and within
## [param max_range] (+ its radius). The target's angular radius is folded into
## the cone so wide buildings still register when their edge crosses the aim.
static func is_in_aim_cone(
	origin: Vector3,
	aim_direction: Vector3,
	target_position: Vector3,
	target_radius: float,
	cone_degrees: float,
	max_range: float
) -> bool:
	var aim: Vector3 = sanitize_aim_direction(aim_direction)
	if aim == Vector3.ZERO:
		return false
	if not is_finite(cone_degrees) or cone_degrees <= 0.0 or cone_degrees > MAX_AIM_CONE_DEGREES:
		return false
	if not is_finite(max_range) or max_range <= 0.0:
		return false
	if not (is_finite(target_position.x) and is_finite(target_position.z)):
		return false
	var radius: float = maxf(target_radius, 0.0) if is_finite(target_radius) else 0.0
	var offset := Vector3(target_position.x - origin.x, 0.0, target_position.z - origin.z)
	var distance: float = offset.length()
	if distance > max_range + radius:
		return false
	if distance <= radius + MIN_AIM_LENGTH:
		return true
	var cos_angle: float = clampf((offset / distance).dot(aim), -1.0, 1.0)
	var angle: float = acos(cos_angle)
	var half_cone: float = deg_to_rad(cone_degrees) * 0.5
	if angle <= half_cone:
		return true
	var angular_radius: float = asin(clampf(radius / distance, 0.0, 1.0))
	return angle <= half_cone + angular_radius


## Picks the hostile candidate closest to the aim line (smallest angular
## deviation), breaking ties by planar distance and then entity id. Candidates
## are dictionaries with `entity_id`, `position`, `radius`; [param origin] and
## the aim are treated as horizontal. Returns 0 when nothing qualifies.
static func select_target(
	candidates: Array[Dictionary],
	origin: Vector3,
	aim_direction: Vector3,
	max_range: float,
	cone_degrees: float
) -> int:
	var aim: Vector3 = sanitize_aim_direction(aim_direction)
	if aim == Vector3.ZERO:
		return 0
	var best_id: int = 0
	var best_angle: float = INF
	var best_distance: float = INF
	for candidate: Dictionary in candidates:
		var entity_id: int = int(candidate.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var position: Vector3 = candidate.get("position", origin) as Vector3
		var radius: float = float(candidate.get("radius", 0.0))
		if not is_in_aim_cone(origin, aim, position, radius, cone_degrees, max_range):
			continue
		var offset := Vector3(position.x - origin.x, 0.0, position.z - origin.z)
		var distance: float = offset.length()
		var angle: float = 0.0
		if distance > MIN_AIM_LENGTH:
			angle = acos(clampf((offset / distance).dot(aim), -1.0, 1.0))
		if _is_better_candidate(angle, distance, entity_id, best_angle, best_distance, best_id):
			best_angle = angle
			best_distance = distance
			best_id = entity_id
	return best_id


## True when the horizontal ray from [param origin] along [param aim_direction]
## passes through a disc of [param target_radius] at [param target_position]
## within [param max_range] (+ radius).
static func is_on_aim_line(
	origin: Vector3, aim_direction: Vector3, target_position: Vector3, target_radius: float, max_range: float
) -> bool:
	var aim: Vector3 = sanitize_aim_direction(aim_direction)
	if aim == Vector3.ZERO or not is_finite(max_range) or max_range <= 0.0:
		return false
	if not (is_finite(target_position.x) and is_finite(target_position.z)):
		return false
	var radius: float = maxf(target_radius, 0.0) if is_finite(target_radius) else 0.0
	var offset := Vector3(target_position.x - origin.x, 0.0, target_position.z - origin.z)
	var forward: float = offset.dot(aim)
	if forward < -radius or forward > max_range + radius:
		return false
	var lateral: Vector3 = offset - aim * forward
	return lateral.length() <= radius + MIN_AIM_LENGTH

## Picks the hostile whose body disc intersects the aim ray (smallest lateral
## offset, then nearest forward distance, then entity id). Compatibility helper
## for the world siege pre-check and legacy flat-direction requests.
static func select_line_target(
	candidates: Array[Dictionary], origin: Vector3, aim_direction: Vector3, max_range: float
) -> int:
	var aim: Vector3 = sanitize_aim_direction(aim_direction)
	if aim == Vector3.ZERO:
		return 0
	var best_id: int = 0
	var best_lateral: float = INF
	var best_forward: float = INF
	for candidate: Dictionary in candidates:
		var entity_id: int = int(candidate.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var position: Vector3 = candidate.get("position", origin) as Vector3
		var radius: float = float(candidate.get("radius", 0.0))
		if not is_on_aim_line(origin, aim, position, radius, max_range):
			continue
		var offset := Vector3(position.x - origin.x, 0.0, position.z - origin.z)
		var forward: float = offset.dot(aim)
		var lateral: float = (offset - aim * forward).length()
		if best_id == 0 or lateral < best_lateral - 0.0001 or (absf(lateral - best_lateral) <= 0.0001 and forward < best_forward - 0.0001) or (absf(lateral - best_lateral) <= 0.0001 and absf(forward - best_forward) <= 0.0001 and entity_id < best_id):
			best_id = entity_id
			best_lateral = lateral
			best_forward = forward
	return best_id


static func _is_better_candidate(
	angle: float, distance: float, entity_id: int, best_angle: float, best_distance: float, best_id: int
) -> bool:
	if best_id == 0:
		return true
	if not is_equal_approx(angle, best_angle):
		return angle < best_angle
	if not is_equal_approx(distance, best_distance):
		return distance < best_distance
	return entity_id < best_id


## World-space muzzle point: [constant MUZZLE_FORWARD_OFFSET] ahead of the hero
## origin along the flattened aim, raised to [constant MUZZLE_HEIGHT].
static func get_shot_origin(
	hero_position: Vector3, aim_direction: Vector3, mounted: bool = false
) -> Vector3:
	var aim: Vector3 = sanitize_aim_direction(aim_direction)
	var height: float = MOUNTED_MUZZLE_HEIGHT if mounted else MUZZLE_HEIGHT
	return Vector3(
		hero_position.x + aim.x * MUZZLE_FORWARD_OFFSET,
		hero_position.y + height,
		hero_position.z + aim.z * MUZZLE_FORWARD_OFFSET
	)


## Impact point for a miss: straight down-range on the muzzle plane.
static func compute_miss_impact(shot_origin: Vector3, aim_direction: Vector3, distance: float) -> Vector3:
	var aim: Vector3 = sanitize_aim_direction(aim_direction)
	var safe_distance: float = maxf(distance, 0.0) if is_finite(distance) else 0.0
	return shot_origin + aim * safe_distance


## Chest-height impact point on a target entity.
static func compute_target_impact(target_position: Vector3, height: float) -> Vector3:
	var safe_height: float = height if is_finite(height) else 0.0
	return Vector3(target_position.x, target_position.y + safe_height, target_position.z)


## Seconds a projectile needs to cover [param distance] at [param speed].
## Non-positive/non-finite inputs yield 0 (instant resolution).
static func compute_travel_time(distance: float, speed: float) -> float:
	if not is_finite(distance) or not is_finite(speed) or distance <= 0.0 or speed <= 0.0:
		return 0.0
	return distance / speed


## Deterministic flight interpolation over [param travel_time] seconds.
## [param arc_height] lifts thrown kinds along a parabola (0 = straight line).
static func compute_flight_position(
	from: Vector3, to: Vector3, elapsed: float, travel_time: float, arc_height: float = 0.0
) -> Vector3:
	var progress: float = 1.0
	if is_finite(travel_time) and travel_time > 0.0 and is_finite(elapsed):
		progress = clampf(elapsed / travel_time, 0.0, 1.0)
	var point: Vector3 = from.lerp(to, progress)
	if is_finite(arc_height) and arc_height > 0.0:
		point.y += 4.0 * arc_height * progress * (1.0 - progress)
	return point


## Presentation arc lift for [param kind] between [param from] and [param to].
static func get_arc_height(kind: StringName, from: Vector3, to: Vector3) -> float:
	if not THROWN_KINDS.has(kind):
		return 0.0
	return clampf(planar_distance(from, to) * 0.08, 0.0, 1.2)


## Yaw (radians) facing [param aim_direction]; delegates so hero facing stays
## consistent with [SkirmishHeroRules.get_facing_yaw].
static func get_facing_yaw(aim_direction: Vector3) -> float:
	return SkirmishHeroRules.get_facing_yaw(aim_direction)


## Clamps a cooldown value into [0, +inf); non-finite input becomes 0.
static func clamp_cooldown(value: float) -> float:
	if not is_finite(value) or value <= 0.0:
		return 0.0
	return value


## Deterministic cooldown roll: subtracts [param delta] and clamps at zero.
static func roll_cooldown(remaining: float, delta: float) -> float:
	var safe_remaining: float = clamp_cooldown(remaining)
	if not is_finite(delta) or delta <= 0.0:
		return safe_remaining
	return maxf(safe_remaining - delta, 0.0)


## True when a hero with [param cooldown_remaining] may fire again.
static func is_ready(cooldown_remaining: float) -> bool:
	return clamp_cooldown(cooldown_remaining) <= 0.0


## True when a shot with [param travel_time] has arrived after [param elapsed].
static func has_shot_arrived(elapsed: float, travel_time: float) -> bool:
	if not is_finite(travel_time) or travel_time <= 0.0:
		return true
	if not is_finite(elapsed):
		return false
	return elapsed >= travel_time - COOLDOWN_EPSILON


# --- Exact crosshair intent --------------------------------------------------

## True when [param aim_direction] / [param aim_distance] encode an exact
## crosshair point: the raw vector is the hero->point displacement and its XZ
## length matches the horizontal distance. Legacy flat unit directions with a
## different distance stay on the old target/miss fallback path.
static func is_exact_aim_intent(aim_direction: Vector3, aim_distance: float) -> bool:
	if not (is_finite(aim_direction.x) and is_finite(aim_direction.y) and is_finite(aim_direction.z)):
		return false
	if not is_finite(aim_distance) or aim_distance <= 0.0:
		return false
	var planar: float = sqrt(aim_direction.x * aim_direction.x + aim_direction.z * aim_direction.z)
	if planar <= MIN_AIM_LENGTH:
		return false
	var tolerance: float = maxf(EXACT_INTENT_ABS_TOLERANCE, aim_distance * EXACT_INTENT_REL_TOLERANCE)
	return absf(planar - aim_distance) <= tolerance


## Reconstructs the exact world aim point from hero [param origin], displacement
## [param aim_direction] and horizontal [param aim_distance], clamped to range.
static func reconstruct_aim_point(
	origin: Vector3, aim_direction: Vector3, aim_distance: float, max_range: float
) -> Vector3:
	var planar: float = sqrt(aim_direction.x * aim_direction.x + aim_direction.z * aim_direction.z)
	if planar <= MIN_AIM_LENGTH or not is_finite(planar):
		return origin
	var distance: float = sanitize_aim_distance(aim_distance, max_range)
	var scale: float = distance / planar
	return origin + Vector3(aim_direction.x * scale, aim_direction.y * scale, aim_direction.z * scale)


# --- Ballistic launch solver -------------------------------------------------

## Solves the gravity-driven parabola from [param from] to [param to] at fixed
## [param speed] and [param gravity]. Default is the flat/low arc; pass
## [param prefer_high_arc] for the lofted solution. Returns a full-shaped
## dictionary with valid, launch_velocity, launch_angle_degrees, travel_time,
## arc_height (max lift over the chord), apex_height, gravity, reason, to.
static func solve_ballistic_launch(
	from: Vector3, to: Vector3, speed: float, gravity: float = ARROW_GRAVITY,
	prefer_high_arc: bool = false
) -> Dictionary:
	var result: Dictionary = {
		"valid": false, "reason": &"invalid", "launch_velocity": Vector3.ZERO,
		"launch_angle_degrees": 0.0, "travel_time": 0.0, "arc_height": 0.0,
		"apex_height": 0.0, "gravity": gravity if is_finite(gravity) else 0.0,
		"from": from, "to": to, "horizontal_distance": 0.0,
	}
	if not (_is_finite_vec3(from) and _is_finite_vec3(to)):
		return result
	if not is_finite(speed) or speed <= 0.0 or not is_finite(gravity) or gravity <= 0.0:
		return result
	var dx: float = to.x - from.x
	var dz: float = to.z - from.z
	var horizontal: float = sqrt(dx * dx + dz * dz)
	var h: float = to.y - from.y
	result["horizontal_distance"] = horizontal
	if horizontal <= BALLISTIC_EPSILON and absf(h) <= BALLISTIC_EPSILON:
		result["valid"] = true
		result["reason"] = &""
		return result
	var s2: float = speed * speed
	var disc: float = s2 * (s2 - 2.0 * gravity * h) - gravity * gravity * horizontal * horizontal
	if disc < -1e-4 * s2 * s2:
		result["reason"] = &"unreachable"
		return result
	var root: float = sqrt(maxf(disc, 0.0))
	var denominator: float = 0.5 * gravity * gravity
	var low_z: float = maxf((s2 - gravity * h - root) / denominator, 0.0)
	var high_z: float = maxf((s2 - gravity * h + root) / denominator, 0.0)
	var time_sq: float = high_z if prefer_high_arc else low_z
	var travel: float = sqrt(maxf(time_sq, 0.0))
	if travel <= BALLISTIC_EPSILON:
		result["valid"] = true
		result["reason"] = &""
		return result
	var vx: float = dx / travel
	var vz: float = dz / travel
	var vy: float = (h + 0.5 * gravity * travel * travel) / travel
	var v_h: float = horizontal / travel
	result["valid"] = true
	result["reason"] = &""
	result["launch_velocity"] = Vector3(vx, vy, vz)
	result["launch_angle_degrees"] = rad_to_deg(atan2(vy, v_h))
	result["travel_time"] = travel
	result["arc_height"] = gravity * travel * travel / 8.0
	result["apex_height"] = (vy * vy) / (2.0 * gravity) if vy > 0.0 else 0.0
	return result


## World position on the ballistic parabola after [param elapsed] seconds.
static func compute_ballistic_position(
	from: Vector3, launch_velocity: Vector3, gravity: float, elapsed: float
) -> Vector3:
	var t: float = elapsed if is_finite(elapsed) and elapsed > 0.0 else 0.0
	var g: float = gravity if is_finite(gravity) else ARROW_GRAVITY
	return from + launch_velocity * t + Vector3(0.0, -0.5 * g * t * t, 0.0)


## Velocity (flight tangent) on the parabola after [param elapsed] seconds.
static func compute_ballistic_velocity(
	launch_velocity: Vector3, gravity: float, elapsed: float
) -> Vector3:
	var t: float = elapsed if is_finite(elapsed) and elapsed > 0.0 else 0.0
	var g: float = gravity if is_finite(gravity) else ARROW_GRAVITY
	return launch_velocity + Vector3(0.0, -g * t, 0.0)


static func _is_finite_vec3(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)


# --- Shared hit volumes (exact crosshair ray + service re-validation) --------

static func make_unit_volume(entity_id: int, base: Vector3, radius: float) -> Dictionary:
	return {
		"entity_id": entity_id, "shape": &"cylinder", "center": base,
		"radius": maxf(radius, DEFAULT_HIT_RADIUS) if is_finite(radius) else DEFAULT_HIT_RADIUS,
		"height": UNIT_HIT_HEIGHT,
	}

static func make_building_volume(entity_id: int, base: Vector3, half_extents: Vector2, yaw: float) -> Dictionary:
	return {
		"entity_id": entity_id, "shape": &"box", "center": base,
		"half_extents": Vector2(maxf(absf(half_extents.x), 0.1), maxf(absf(half_extents.y), 0.1)),
		"yaw": yaw if is_finite(yaw) else 0.0, "height": BUILDING_HIT_HEIGHT,
	}

static func make_resource_volume(entity_id: int, base: Vector3, radius: float, height: float = RESOURCE_HIT_HEIGHT) -> Dictionary:
	return {
		"entity_id": entity_id, "shape": &"cylinder", "center": base,
		"radius": maxf(radius, 0.25) if is_finite(radius) else 0.5,
		"height": maxf(height, 0.5) if is_finite(height) else RESOURCE_HIT_HEIGHT,
	}

## Entry distance t >= 0 of ray origin + dir*t into volume, or -1 on miss.
static func ray_volume_distance(origin: Vector3, direction: Vector3, volume: Dictionary, max_t: float) -> float:
	if volume.is_empty() or not _is_finite_vec3(origin) or not _is_finite_vec3(direction):
		return -1.0
	var base: Vector3 = volume.get("center", origin) as Vector3
	if StringName(volume.get("shape", &"cylinder")) == &"box":
		var half: Vector2 = volume.get("half_extents", Vector2(0.5, 0.5)) as Vector2
		return _ray_box(origin, direction, base, half, float(volume.get("yaw", 0.0)), float(volume.get("height", 1.0)), max_t)
	return _ray_cylinder(origin, direction, base, float(volume.get("radius", 0.5)), float(volume.get("height", 1.0)), max_t)

## True when [param point] lies inside volume (+ tolerance).
static func point_in_volume(point: Vector3, volume: Dictionary, tolerance: float = HIT_VOLUME_TOLERANCE) -> bool:
	if volume.is_empty() or not _is_finite_vec3(point):
		return false
	var base: Vector3 = volume.get("center", Vector3.ZERO) as Vector3
	var tol: float = maxf(tolerance, 0.0) if is_finite(tolerance) else 0.0
	var height: float = float(volume.get("height", 1.0))
	if point.y < base.y - tol or point.y > base.y + height + tol:
		return false
	var dx: float = point.x - base.x
	var dz: float = point.z - base.z
	if StringName(volume.get("shape", &"cylinder")) == &"box":
		var half: Vector2 = volume.get("half_extents", Vector2(0.5, 0.5)) as Vector2
		var yaw: float = float(volume.get("yaw", 0.0))
		var lx: float = dx * cos(yaw) - dz * sin(yaw)
		var lz: float = dx * sin(yaw) + dz * cos(yaw)
		return absf(lx) <= half.x + tol and absf(lz) <= half.y + tol
	var radius: float = float(volume.get("radius", 0.5)) + tol
	return dx * dx + dz * dz <= radius * radius

## Exact crosshair target: the hostile volume containing [param point].
static func select_crosshair_target(candidates: Array[Dictionary], point: Vector3) -> int:
	var best_id: int = 0
	var best_distance: float = INF
	for candidate: Dictionary in candidates:
		var entity_id: int = int(candidate.get("entity_id", 0))
		if entity_id <= 0 or not point_in_volume(point, candidate):
			continue
		var base: Vector3 = candidate.get("center", point) as Vector3
		var distance: float = Vector2(point.x - base.x, point.z - base.z).length_squared()
		if best_id == 0 or distance < best_distance - 0.000001 or (is_equal_approx(distance, best_distance) and entity_id < best_id):
			best_id = entity_id
			best_distance = distance
	return best_id

static func _ray_cylinder(origin: Vector3, direction: Vector3, base: Vector3, radius: float, height: float, max_t: float) -> float:
	var ox: float = origin.x - base.x
	var oz: float = origin.z - base.z
	var radial_sq: float = ox * ox + oz * oz
	if origin.y >= base.y and origin.y <= base.y + height and radial_sq <= radius * radius:
		return 0.0
	var best: float = -1.0
	var a: float = direction.x * direction.x + direction.z * direction.z
	if a > 0.0000001:
		var b: float = 2.0 * (ox * direction.x + oz * direction.z)
		var disc: float = b * b - 4.0 * a * (radial_sq - radius * radius)
		if disc >= 0.0:
			var root: float = sqrt(disc)
			for t_side: float in [(-b - root) / (2.0 * a), (-b + root) / (2.0 * a)]:
				if t_side < 0.0 or t_side > max_t:
					continue
				var y_side: float = origin.y + direction.y * t_side
				if y_side >= base.y and y_side <= base.y + height:
					best = t_side
					break
	if absf(direction.y) > 0.0000001:
		for cap_y: float in [base.y, base.y + height]:
			var t_cap: float = (cap_y - origin.y) / direction.y
			if t_cap < 0.0 or t_cap > max_t or (best >= 0.0 and t_cap >= best):
				continue
			var cx: float = origin.x + direction.x * t_cap - base.x
			var cz: float = origin.z + direction.z * t_cap - base.z
			if cx * cx + cz * cz <= radius * radius:
				best = t_cap
	return best

static func _ray_box(origin: Vector3, direction: Vector3, base: Vector3, half: Vector2, yaw: float, height: float, max_t: float) -> float:
	var dx: float = origin.x - base.x
	var dz: float = origin.z - base.z
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	var lo := Vector3(dx * c - dz * s, origin.y - base.y, dx * s + dz * c)
	var ld := Vector3(direction.x * c - direction.z * s, direction.y, direction.x * s + direction.z * c)
	var mins := Vector3(-half.x, 0.0, -half.y)
	var maxs := Vector3(half.x, height, half.y)
	var t_min: float = 0.0
	var t_max: float = max_t
	for axis: int in range(3):
		var o: float = lo[axis]
		var d: float = ld[axis]
		var mn: float = mins[axis]
		var mx: float = maxs[axis]
		if absf(d) <= 0.0000001:
			if o < mn or o > mx:
				return -1.0
			continue
		var ta: float = (mn - o) / d
		var tb: float = (mx - o) / d
		if ta > tb:
			var swap: float = ta
			ta = tb
			tb = swap
		t_min = maxf(t_min, ta)
		t_max = minf(t_max, tb)
		if t_min > t_max:
			return -1.0
	return t_min
