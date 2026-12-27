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
static func get_shot_origin(hero_position: Vector3, aim_direction: Vector3) -> Vector3:
	var aim: Vector3 = sanitize_aim_direction(aim_direction)
	return Vector3(
		hero_position.x + aim.x * MUZZLE_FORWARD_OFFSET,
		hero_position.y + MUZZLE_HEIGHT,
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
