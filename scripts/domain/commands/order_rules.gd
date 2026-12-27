class_name OrderRules
extends RefCounted
## Pure, renderer-free command rules for attack-move engagement and rally points.
##
## Reuses [AutoAttackRules] for planar distance/leash math and
## [FormationRules.compute_slots] for formation slot offsets (no duplicate
## formation solver). Callers stay authoritative: this module only classifies
## candidates and returns deterministic decisions/destinations.
##
## Candidate dictionaries for attack-move use:
## `{entity_id:int, position:Vector3, hostile:bool, visible:bool,
##   targetable:bool, alive:bool (optional, default true)}`.
## Ties break on the smaller entity_id; invisible, dead, allied, untargetable
## and malformed candidates are ignored.

const DEFAULT_ACQUISITION_RADIUS: float = CombatStanceRules.DEFAULT_AGGRO_RADIUS
const DEFAULT_ARRIVAL_DISTANCE: float = CombatStanceRules.DEFAULT_ARRIVAL_DISTANCE
const DISTANCE_EPSILON: float = 0.000001

const ACTION_ATTACK: StringName = &"attack"
const ACTION_MOVE: StringName = &"move"
const ACTION_ARRIVED: StringName = &"arrived"
const ACTION_IDLE: StringName = &"idle"

const REASON_CURRENT_TARGET: StringName = &"current_target"
const REASON_ACQUIRED: StringName = &"acquired"
const REASON_RESUME_MOVE: StringName = &"resume_move"
const REASON_MOVE_TO_DESTINATION: StringName = &"move_to_destination"
const REASON_ARRIVED: StringName = &"arrived"
const REASON_INVALID: StringName = &"invalid"


## Effective chase leash radius. [param leash_radius] <= 0 or non-finite uses
## [AutoAttackRules.get_leash_radius] (1.5x acquisition radius).
static func get_leash_radius(acquisition_radius: float, leash_radius: float = -1.0) -> float:
	if not is_finite(acquisition_radius) or acquisition_radius <= 0.0:
		return 0.0
	if is_finite(leash_radius) and leash_radius > 0.0:
		return leash_radius
	return AutoAttackRules.get_leash_radius(acquisition_radius)


## True while [param target_position] stays within leash of [param acquire_anchor].
static func is_within_leash(
	acquire_anchor: Vector3,
	target_position: Vector3,
	acquisition_radius: float,
	leash_radius: float = -1.0
) -> bool:
	var radius: float = get_leash_radius(acquisition_radius, leash_radius)
	if radius <= 0.0 or not acquire_anchor.is_finite() or not target_position.is_finite():
		return false
	return AutoAttackRules.planar_distance(acquire_anchor, target_position) <= radius + DISTANCE_EPSILON


## Picks the nearest visible, alive, hostile and targetable candidate within
## [param acquisition_radius] of [param unit_position]. Returns 0 when none.
static func select_attack_move_target(
	unit_position: Vector3,
	candidates: Array[Dictionary],
	acquisition_radius: float = DEFAULT_ACQUISITION_RADIUS,
	exclude_entity_id: int = 0
) -> int:
	if not unit_position.is_finite() or not is_finite(acquisition_radius) or acquisition_radius <= 0.0:
		return 0
	var best_id: int = 0
	var best_distance: float = INF
	for candidate: Dictionary in candidates:
		if not _is_valid_candidate(candidate, exclude_entity_id):
			continue
		var entity_id: int = int(candidate.get("entity_id", 0))
		var position: Vector3 = candidate.get("position") as Vector3
		var distance: float = AutoAttackRules.planar_distance(unit_position, position)
		if distance > acquisition_radius + DISTANCE_EPSILON:
			continue
		if best_id == 0 or distance < best_distance - DISTANCE_EPSILON:
			best_id = entity_id
			best_distance = distance
		elif absf(distance - best_distance) <= DISTANCE_EPSILON and entity_id < best_id:
			best_id = entity_id
	return best_id


## One deterministic attack-move decision.
##
## Returns `{action, target_id, destination, reason}` where `action` is
## &"attack" (engage current/acquired target), &"move" (continue/resume toward
## destination), &"arrived" (within arrival distance of destination) or
## &"idle" (invalid input). An existing target is kept only while
## [param target_valid] and within leash of [param acquire_anchor] (the unit
## position when the chase began; pass [constant Vector3.INF] to use the
## current unit position). Otherwise a new target is acquired within
## [param acquisition_radius], or the unit resumes moving to [param destination].
static func decide_attack_move(
	unit_position: Vector3,
	destination: Vector3,
	candidates: Array[Dictionary],
	target_id: int = 0,
	target_position: Vector3 = Vector3.ZERO,
	target_valid: bool = false,
	acquire_anchor: Vector3 = Vector3.INF,
	acquisition_radius: float = DEFAULT_ACQUISITION_RADIUS,
	arrival_distance: float = DEFAULT_ARRIVAL_DISTANCE,
	leash_radius: float = -1.0
) -> Dictionary:
	if not unit_position.is_finite() or not destination.is_finite():
		return _decision(ACTION_IDLE, 0, destination, REASON_INVALID)
	if not is_finite(acquisition_radius) or acquisition_radius <= 0.0:
		return _decision(ACTION_IDLE, 0, destination, REASON_INVALID)
	if not is_finite(arrival_distance) or arrival_distance < 0.0:
		return _decision(ACTION_IDLE, 0, destination, REASON_INVALID)
	if AutoAttackRules.planar_distance(unit_position, destination) <= arrival_distance + DISTANCE_EPSILON:
		return _decision(ACTION_ARRIVED, 0, destination, REASON_ARRIVED)
	var anchor: Vector3 = acquire_anchor if acquire_anchor.is_finite() else unit_position
	if target_id > 0 and target_valid and target_position.is_finite():
		if is_within_leash(anchor, target_position, acquisition_radius, leash_radius):
			return _decision(ACTION_ATTACK, target_id, destination, REASON_CURRENT_TARGET)
	var selected: int = select_attack_move_target(unit_position, candidates, acquisition_radius)
	if selected > 0:
		return _decision(ACTION_ATTACK, selected, destination, REASON_ACQUIRED)
	var reason: StringName = REASON_RESUME_MOVE if target_id > 0 else REASON_MOVE_TO_DESTINATION
	return _decision(ACTION_MOVE, 0, destination, reason)


static func _is_valid_candidate(candidate: Dictionary, exclude_entity_id: int) -> bool:
	var entity_id: int = int(candidate.get("entity_id", 0))
	if entity_id <= 0 or entity_id == exclude_entity_id:
		return false
	if not bool(candidate.get("hostile", false)):
		return false
	if not bool(candidate.get("visible", false)):
		return false
	if not bool(candidate.get("targetable", false)):
		return false
	if candidate.has("alive") and not bool(candidate.get("alive", true)):
		return false
	var raw_position: Variant = candidate.get("position", null)
	return raw_position is Vector3 and (raw_position as Vector3).is_finite()


static func _decision(
	action: StringName, target_id: int, destination: Vector3, reason: StringName
) -> Dictionary:
	return {
		"action": action,
		"target_id": target_id,
		"destination": destination,
		"reason": reason,
	}


## True when [param position] is finite and inside [param bounds] shrunk by
## [param inset] on every side (XZ). Invalid bounds / negative or non-finite
## inset return false.
static func is_valid_rally_position(position: Vector3, bounds: Rect2, inset: float = 0.0) -> bool:
	if not position.is_finite():
		return false
	if not bounds.position.is_finite() or not bounds.size.is_finite():
		return false
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return false
	if not is_finite(inset) or inset < 0.0:
		return false
	var inner: Rect2 = bounds.grow(-inset)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return false
	return inner.has_point(Vector2(position.x, position.z))


## Formation slot world positions around [param rally_position] (XZ offsets from
## [FormationRules.compute_slots], clamped into [param bounds] shrunk by
## [param inset]). Returns [] for an invalid rally/bounds, non-positive count
## or invalid inset. Y is kept from [param rally_position].
static func get_rally_slots(
	rally_position: Vector3,
	unit_count: int,
	bounds: Rect2,
	formation: StringName = FormationRules.LINE,
	facing: Vector3 = Vector3.FORWARD,
	spacing: float = -1.0,
	inset: float = 0.0
) -> Array[Vector3]:
	var slots: Array[Vector3] = []
	if unit_count <= 0 or not is_valid_rally_position(rally_position, bounds, inset):
		return slots
	var inner: Rect2 = bounds.grow(-inset)
	var offsets: Array[Vector3] = FormationRules.compute_slots(formation, unit_count, facing, spacing)
	for offset: Vector3 in offsets:
		var x: float = clampf(rally_position.x + offset.x, inner.position.x, inner.end.x)
		var z: float = clampf(rally_position.z + offset.z, inner.position.y, inner.end.y)
		slots.append(Vector3(x, rally_position.y, z))
	return slots


## True when [param unit_position] is within [param arrival_distance] (planar
## XZ) of [param rally_position]. Invalid input returns false.
static func is_at_rally(
	unit_position: Vector3,
	rally_position: Vector3,
	arrival_distance: float = DEFAULT_ARRIVAL_DISTANCE
) -> bool:
	if not unit_position.is_finite() or not rally_position.is_finite():
		return false
	if not is_finite(arrival_distance) or arrival_distance < 0.0:
		return false
	return AutoAttackRules.planar_distance(unit_position, rally_position) <= arrival_distance + DISTANCE_EPSILON
