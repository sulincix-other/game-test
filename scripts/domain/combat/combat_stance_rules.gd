class_name CombatStanceRules
extends RefCounted
## Pure, renderer-free target selection and movement rules for combat stances.
##
## Shared by [StanceController] and unit tests. Distances use the horizontal
## (XZ) plane via [method CombatRules.flat_distance] so height differences never
## change acquire, leash or arrival decisions. Every helper is deterministic
## and free of scene-tree or UI dependencies.

const DEFAULT_AGGRO_RADIUS: float = 8.0
const DEFAULT_DEFEND_LEASH_RADIUS: float = 6.0
const DEFAULT_PATROL_LEASH_RADIUS: float = 10.0
const DEFAULT_ARRIVAL_DISTANCE: float = 0.35
const _DISTANCE_EPSILON: float = 0.000001


## Stance-specific chase leash used when no positive leash is supplied.
## Aggressive units have no leash and report 0.
static func default_leash_radius(stance: StringName) -> float:
	match stance:
		CombatStance.DEFEND:
			return DEFAULT_DEFEND_LEASH_RADIUS
		CombatStance.PATROL:
			return DEFAULT_PATROL_LEASH_RADIUS
		_:
			return 0.0


## Resolves [param leash_radius] against the stance default. Zero, negative or
## non-finite values mean "use the stance default".
static func resolve_leash_radius(stance: StringName, leash_radius: float) -> float:
	if is_finite(leash_radius) and leash_radius > 0.0:
		return leash_radius
	return default_leash_radius(stance)


## Picks the nearest valid hostile candidate for [param stance], or -1.
##
## A candidate is valid when it has an integer id > 0, a finite Vector3
## position, `alive == true` and `hostile == true`. AGGRESSIVE and PATROL
## measure the aggro radius from [param unit_pos]; DEFEND measures it from
## [param anchor], and its chase point is leashed separately by
## [method clamp_chase_destination] using [param leash_radius]. Ties are broken
## by the lowest id so the result never depends on candidate order.
@warning_ignore("unused_parameter")
static func select_acquire_target(
		stance: StringName,
		unit_pos: Vector3,
		anchor: Vector3,
		candidates: Array[Dictionary],
		aggro_radius: float = DEFAULT_AGGRO_RADIUS,
		leash_radius: float = -1.0
) -> int:
	if not CombatStance.is_valid(stance):
		return -1
	if not unit_pos.is_finite() or not anchor.is_finite():
		return -1
	if not is_finite(aggro_radius) or aggro_radius <= 0.0:
		return -1
	var origin: Vector3 = anchor if stance == CombatStance.DEFEND else unit_pos
	var best_id: int = -1
	var best_distance: float = INF
	for candidate: Dictionary in candidates:
		if not is_valid_hostile_candidate(candidate):
			continue
		var candidate_position: Vector3 = candidate["position"]
		var distance: float = CombatRules.flat_distance(origin, candidate_position)
		if distance > aggro_radius + _DISTANCE_EPSILON:
			continue
		var candidate_id: int = int(candidate["id"])
		if best_id == -1 or distance < best_distance - _DISTANCE_EPSILON:
			best_id = candidate_id
			best_distance = distance
		elif absf(distance - best_distance) <= _DISTANCE_EPSILON and candidate_id < best_id:
			best_id = candidate_id
			best_distance = distance
	return best_id


## Auto-retaliation is stance-independent: any living hostile attacker that hit
## a living victim provokes retaliation.
@warning_ignore("unused_parameter")
static func should_retaliate(stance: StringName, attacker_alive: bool, attacker_hostile: bool, victim_alive: bool) -> bool:
	return attacker_alive and attacker_hostile and victim_alive


## Returns the attacker id when it is a valid hostile attacker (overriding the
## current target), otherwise keeps [param current_target_id].
static func resolve_retaliation_target(attacker_id: int, attacker_alive: bool, attacker_hostile: bool, current_target_id: int) -> int:
	if attacker_id > 0 and attacker_alive and attacker_hostile:
		return attacker_id
	return current_target_id


## Chase destination for [param target_pos]. AGGRESSIVE (or unknown stances)
## return it unchanged. DEFEND and PATROL clamp it horizontally to
## [param leash_radius] around [param anchor] (default per stance); the target's
## Y is preserved so the destination stays on the target's ground level.
static func clamp_chase_destination(stance: StringName, anchor: Vector3, target_pos: Vector3, leash_radius: float = -1.0) -> Vector3:
	if not target_pos.is_finite():
		return target_pos
	if stance != CombatStance.DEFEND and stance != CombatStance.PATROL:
		return target_pos
	if not anchor.is_finite():
		return target_pos
	var leash: float = resolve_leash_radius(stance, leash_radius)
	if leash <= 0.0:
		return Vector3(anchor.x, target_pos.y, anchor.z)
	var offset_x: float = target_pos.x - anchor.x
	var offset_z: float = target_pos.z - anchor.z
	var distance: float = sqrt(offset_x * offset_x + offset_z * offset_z)
	if distance <= leash:
		return target_pos
	var scale: float = leash / distance
	return Vector3(anchor.x + offset_x * scale, target_pos.y, anchor.z + offset_z * scale)


## True only for DEFEND when the unit stands farther than [param arrival_distance]
## from its anchor and should walk back. Invalid stances/distances return false.
static func should_return_to_anchor(stance: StringName, unit_pos: Vector3, anchor: Vector3, arrival_distance: float = DEFAULT_ARRIVAL_DISTANCE) -> bool:
	if stance != CombatStance.DEFEND:
		return false
	if not unit_pos.is_finite() or not anchor.is_finite():
		return false
	if not is_finite(arrival_distance) or arrival_distance < 0.0:
		return false
	return CombatRules.flat_distance(unit_pos, anchor) > arrival_distance


## Next patrol waypoint after [param current_index], wrapping around the list.
## Empty input yields `{"position": Vector3.ZERO, "index": -1}`. Out-of-range
## indices wrap with posmod, and non-finite waypoints are skipped; when no
## finite waypoint exists the same empty result is returned.
static func next_patrol_point(points: Array[Vector3], current_index: int) -> Dictionary:
	var count: int = points.size()
	if count == 0:
		return {"position": Vector3.ZERO, "index": -1}
	var start: int = posmod(current_index + 1, count)
	for step: int in range(count):
		var candidate_index: int = (start + step) % count
		var point: Vector3 = points[candidate_index]
		if point.is_finite():
			return {"position": point, "index": candidate_index}
	return {"position": Vector3.ZERO, "index": -1}


static func is_valid_hostile_candidate(candidate: Dictionary) -> bool:
	if not bool(candidate.get("alive", false)):
		return false
	if not bool(candidate.get("hostile", false)):
		return false
	var id_value: Variant = candidate.get("id", 0)
	if typeof(id_value) != TYPE_INT or int(id_value) <= 0:
		return false
	var position_value: Variant = candidate.get("position", null)
	if typeof(position_value) != TYPE_VECTOR3:
		return false
	return (position_value as Vector3).is_finite()
