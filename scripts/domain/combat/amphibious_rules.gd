class_name AmphibiousRules
extends RefCounted
## Pure, renderer-free amphibious rules: ship-to-shore/dock/ford landing
## validation, landing point selection and river-ford crossing checks.
##
## Landing targets must be finite, dry, unblocked and within
## [constant DEFAULT_MAX_LANDING_DISTANCE] planar metres of the ship unless a
## context `max_distance` override is supplied. Ford crossings slow land units
## by [constant FORD_CROSSING_SPEED_MULTIPLIER].

const DEFAULT_MAX_LANDING_DISTANCE: float = 2.6
const DEFAULT_DOCK_INTERACTION_RADIUS: float = 3.2
const FORD_CROSSING_SPEED_MULTIPLIER: float = 0.65

const KIND_SHORE: StringName = &"shore"
const KIND_DOCK: StringName = &"dock"
const KIND_FORD: StringName = &"ford"
const KIND_NONE: StringName = &"none"

const REASON_OK: StringName = &"ok"
const REASON_INVALID_POSITION: StringName = &"invalid_position"
const REASON_TOO_FAR: StringName = &"too_far"
const REASON_TARGET_IN_WATER: StringName = &"target_in_water"
const REASON_BLOCKED: StringName = &"blocked"
const REASON_NO_DOCK: StringName = &"no_dock"
const REASON_DOCK_INVALID: StringName = &"dock_invalid"
const REASON_INVALID_FORD: StringName = &"invalid_ford"
const REASON_NO_FORD: StringName = &"no_ford"


static func flat_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


## Resolves the landing kind for a candidate target. Docks win over fords, and
## fords win over plain shore.
static func resolve_landing_kind(context: Dictionary = {}) -> StringName:
	var typed_context: Dictionary = context if context != null else {}
	if bool(typed_context.get("near_dock", false)) or bool(typed_context.get("has_dock", false)):
		if not bool(typed_context.get("dock_alive", true)) or not bool(typed_context.get("dock_constructed", true)):
			return KIND_NONE
		if not bool(typed_context.get("dock_owned", true)):
			return KIND_NONE
		return KIND_DOCK
	if bool(typed_context.get("is_ford", false)):
		return KIND_FORD
	return KIND_SHORE


## Validates a ship → shore/dock/ford landing. Context keys: `near_dock`,
## `dock_alive`, `dock_constructed`, `dock_owned`, `is_ford`, `target_is_water`,
## `landing_blocked`, `max_distance`. Returns `{ok, reason, kind, distance,
## max_distance}`.
static func validate_landing(ship_position: Vector3, target_position: Vector3, context: Dictionary = {}) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	var max_distance: float = _resolve_max_distance(typed_context)
	var result: Dictionary = {
		"ok": false,
		"reason": REASON_INVALID_POSITION,
		"kind": KIND_NONE,
		"distance": 0.0,
		"max_distance": max_distance,
	}
	if not ship_position.is_finite() or not target_position.is_finite():
		return result
	var distance: float = flat_distance(ship_position, target_position)
	result["distance"] = distance
	var wants_dock: bool = bool(typed_context.get("near_dock", false)) or bool(typed_context.get("has_dock", false))
	if wants_dock and resolve_landing_kind(typed_context) == KIND_NONE:
		result["reason"] = REASON_DOCK_INVALID
		return result
	if bool(typed_context.get("target_is_water", false)):
		result["reason"] = REASON_TARGET_IN_WATER
		return result
	if bool(typed_context.get("landing_blocked", false)):
		result["reason"] = REASON_BLOCKED
		return result
	if distance > max_distance + 0.000001:
		result["reason"] = REASON_TOO_FAR
		return result
	result["ok"] = true
	result["reason"] = REASON_OK
	result["kind"] = resolve_landing_kind(typed_context)
	return result


## Convenience boolean wrapper around [method validate_landing].
static func can_land(ship_position: Vector3, target_position: Vector3, context: Dictionary = {}) -> bool:
	return bool(validate_landing(ship_position, target_position, context).get("ok", false))


## Validates landing at a specific dock: ship must be within the dock's
## interaction radius (default 3.2 m) and the dock must be alive, constructed
## and owned (context flags default true).
static func validate_dock_landing(ship_position: Vector3, dock_position: Vector3, context: Dictionary = {}) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	var radius: float = DEFAULT_DOCK_INTERACTION_RADIUS
	var raw_radius: Variant = typed_context.get("dock_radius", radius)
	if raw_radius is float or raw_radius is int:
		if is_finite(float(raw_radius)) and float(raw_radius) > 0.0:
			radius = float(raw_radius)
	var landing_context: Dictionary = typed_context.duplicate()
	landing_context["near_dock"] = true
	landing_context["max_distance"] = radius
	var result: Dictionary = validate_landing(ship_position, dock_position, landing_context)
	if not bool(result.get("ok", false)) and result.get("reason", &"") == REASON_TOO_FAR:
		result["kind"] = KIND_NONE
	return result


## Nearest valid landing point from candidate shore/dock/ford positions. Each
## candidate is a Vector3 or a Dictionary `{position, kind?, is_water?, blocked?}`.
## Returns `{ok, reason, kind, position, distance}`.
static func get_landing_target(ship_position: Vector3, candidates: Array, context: Dictionary = {}) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	var max_distance: float = _resolve_max_distance(typed_context)
	var best: Dictionary = {
		"ok": false,
		"reason": REASON_INVALID_POSITION,
		"kind": KIND_NONE,
		"position": Vector3.ZERO,
		"distance": 0.0,
	}
	var best_distance: float = INF
	for raw_candidate: Variant in candidates:
		var candidate: Dictionary = _normalize_candidate(raw_candidate, typed_context)
		if candidate.is_empty():
			continue
		var position: Vector3 = candidate.get("position", Vector3.ZERO) as Vector3
		var candidate_context: Dictionary = typed_context.duplicate()
		if candidate.has("kind"):
			var kind: StringName = candidate.get("kind", KIND_SHORE) as StringName
			if kind == KIND_DOCK:
				candidate_context["near_dock"] = true
			elif kind == KIND_FORD:
				candidate_context["is_ford"] = true
		if candidate.has("is_water"):
			candidate_context["target_is_water"] = bool(candidate.get("is_water", false))
		if candidate.has("blocked"):
			candidate_context["landing_blocked"] = bool(candidate.get("blocked", false))
		candidate_context["max_distance"] = max_distance
		var verdict: Dictionary = validate_landing(ship_position, position, candidate_context)
		if not bool(verdict.get("ok", false)):
			continue
		var distance: float = float(verdict.get("distance", 0.0))
		if distance < best_distance:
			best_distance = distance
			best = {
				"ok": true,
				"reason": REASON_OK,
				"kind": StringName(verdict.get("kind", KIND_SHORE)),
				"position": position,
				"distance": distance,
			}
	if not bool(best.get("ok", false)) and best_distance == INF:
		best["reason"] = REASON_TOO_FAR
	return best


## True when (x, z) lies within a ford radius of any authored ford point.
static func is_ford_position(map_definition: Variant, x: float, z: float) -> bool:
	if map_definition == null:
		return false
	var points: Variant = null
	var radius: float = 1.8
	if map_definition is Dictionary:
		points = (map_definition as Dictionary).get("ford_points", null)
		radius = float((map_definition as Dictionary).get("ford_radius", radius))
	elif map_definition is Object:
		points = (map_definition as Object).get("ford_points")
		var raw_radius: Variant = (map_definition as Object).get("ford_radius")
		if raw_radius is float or raw_radius is int:
			radius = float(raw_radius)
	if not (points is PackedVector2Array) or radius <= 0.0:
		return false
	if not is_finite(x) or not is_finite(z):
		return false
	for point: Vector2 in (points as PackedVector2Array):
		var dx: float = x - point.x
		var dz: float = z - point.y
		if dx * dx + dz * dz <= radius * radius:
			return true
	return false


static func is_in_ford(position: Vector3, ford_center: Vector3, ford_radius: float) -> bool:
	if not position.is_finite() or not ford_center.is_finite():
		return false
	if not is_finite(ford_radius) or ford_radius <= 0.0:
		return false
	return flat_distance(position, ford_center) <= ford_radius + 0.000001


## Road speed multiplier for a land unit currently standing at a ford.
static func get_ford_speed_multiplier(in_ford: bool) -> float:
	return FORD_CROSSING_SPEED_MULTIPLIER if in_ford else 1.0


## Validates a land-unit ford crossing from [param from] to [param to] via the
## ford disc at [param ford_center]. The straight path must enter the ford
## disc (or start inside it). Returns `{ok, reason, speed_multiplier,
## in_ford, distance_in_ford}`; speed multiplier applies only while inside.
static func validate_ford_crossing(
	from: Vector3,
	to: Vector3,
	ford_center: Vector3,
	ford_radius: float
) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"reason": REASON_INVALID_POSITION,
		"speed_multiplier": 1.0,
		"in_ford": false,
		"distance_in_ford": 0.0,
	}
	if not from.is_finite() or not to.is_finite() or not ford_center.is_finite():
		return result
	if not is_finite(ford_radius) or ford_radius <= 0.0:
		result["reason"] = REASON_INVALID_FORD
		return result
	var start_a := Vector2(from.x, from.z)
	var start_b := Vector2(to.x, to.z)
	var center := Vector2(ford_center.x, ford_center.z)
	var closest: Vector2 = Geometry2D.get_closest_point_to_segment(center, start_a, start_b)
	var gap: float = closest.distance_to(center)
	if gap > ford_radius + 0.000001:
		result["reason"] = REASON_NO_FORD
		return result
	var in_ford: bool = is_in_ford(from, ford_center, ford_radius)
	result["ok"] = true
	result["reason"] = REASON_OK
	result["in_ford"] = in_ford
	result["speed_multiplier"] = get_ford_speed_multiplier(in_ford)
	result["distance_in_ford"] = ford_radius - gap
	return result


static func _resolve_max_distance(context: Dictionary) -> float:
	var raw: Variant = context.get("max_distance", DEFAULT_MAX_LANDING_DISTANCE)
	if (raw is float or raw is int) and is_finite(float(raw)) and float(raw) > 0.0:
		return float(raw)
	return DEFAULT_MAX_LANDING_DISTANCE


static func _normalize_candidate(raw: Variant, base_context: Dictionary) -> Dictionary:
	if raw is Vector3:
		var position: Vector3 = raw as Vector3
		if not position.is_finite():
			return {}
		var entry: Dictionary = {"position": position}
		var raw_kind: Variant = base_context.get("kind", null)
		if raw_kind is StringName or raw_kind is String:
			entry["kind"] = StringName(raw_kind)
		if base_context.has("target_is_water"):
			entry["is_water"] = bool(base_context.get("target_is_water", false))
		if base_context.has("landing_blocked"):
			entry["blocked"] = bool(base_context.get("landing_blocked", false))
		return entry
	if raw is Dictionary:
		var dict: Dictionary = raw as Dictionary
		var raw_position: Variant = dict.get("position", null)
		if not (raw_position is Vector3) or not (raw_position as Vector3).is_finite():
			return {}
		var normalized: Dictionary = dict.duplicate()
		normalized["position"] = raw_position as Vector3
		if normalized.has("kind"):
			var kind_value: Variant = normalized["kind"]
			if kind_value is StringName:
				normalized["kind"] = kind_value as StringName
			elif kind_value is String:
				normalized["kind"] = StringName((kind_value as String).strip_edges().to_lower())
			else:
				normalized.erase("kind")
		return normalized
	return {}
