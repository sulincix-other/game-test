class_name AutoAttackRules
extends RefCounted
## Pure, deterministic helpers for idle-soldier auto-attack decisions.
##
## Server-authoritative gameplay uses these from SkirmishWorld; they contain no
## scene-tree, renderer or RPC dependencies so they can be unit tested headless.

## Auto-attacking units may chase at most this multiple of their vision range
## from the anchor position where they acquired the target.
const LEASH_MULTIPLIER: float = 1.5
## Default planar distance (metres) beyond which a returning unit walks home.
const DEFAULT_RETURN_EPSILON: float = 1.5
const DISTANCE_EPSILON: float = 0.000001


## True when a unit may automatically acquire targets: alive, positive attack
## damage, not a worker and not channeling an ability/conversion.
## [param definition_or_stats] accepts a UnitDefinition, a unit entity (uses
## is_alive()/get_attack_damage() or attack_damage), or a stats Dictionary
## with optional "alive" and "attack_damage" keys.
static func can_auto_attack(definition_or_stats: Variant, is_worker: bool, is_channeling: bool) -> bool:
	if is_worker or is_channeling:
		return false
	if definition_or_stats == null:
		return false
	if definition_or_stats is Dictionary:
		var stats: Dictionary = definition_or_stats as Dictionary
		if stats.has("alive") and not bool(stats.get("alive", true)):
			return false
		return _is_positive_number(stats.get("attack_damage", null))
	if definition_or_stats is Object:
		var source: Object = definition_or_stats as Object
		if not is_instance_valid(source):
			return false
		if source.has_method("is_alive"):
			var alive_value: Variant = source.call("is_alive")
			if not (alive_value is bool) or not bool(alive_value):
				return false
		else:
			var alive_property: Variant = source.get("is_alive")
			if alive_property is bool and not bool(alive_property):
				return false
		if source.has_method("get_attack_damage"):
			return _is_positive_number(source.call("get_attack_damage"))
		return _is_positive_number(source.get("attack_damage"))
	return false


## Picks the nearest hostile, targetable and visible candidate within
## [param vision_range] (planar XZ distance from [param from]). Candidate keys:
## entity_id:int, position:Vector3, owner_player_id:int, targetable:bool,
## visible:bool. Ties break on the smaller entity_id. Returns 0 when none match.
static func select_target(candidates: Array[Dictionary], from: Vector3, vision_range: float) -> int:
	if not from.is_finite() or not is_finite(vision_range) or vision_range <= 0.0:
		return 0
	var best_id: int = 0
	var best_distance: float = INF
	for candidate: Dictionary in candidates:
		if not bool(candidate.get("targetable", false)):
			continue
		if not bool(candidate.get("visible", false)):
			continue
		var entity_id: int = int(candidate.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var raw_position: Variant = candidate.get("position", null)
		if not (raw_position is Vector3):
			continue
		var position: Vector3 = raw_position as Vector3
		if not position.is_finite():
			continue
		var distance: float = planar_distance(from, position)
		if distance > vision_range + DISTANCE_EPSILON:
			continue
		if best_id == 0 or distance < best_distance - DISTANCE_EPSILON:
			best_id = entity_id
			best_distance = distance
		elif absf(distance - best_distance) <= DISTANCE_EPSILON and entity_id < best_id:
			best_id = entity_id
	return best_id


## Maximum chase radius from the acquire anchor for a unit with [param vision_range].
static func get_leash_radius(vision_range: float) -> float:
	if not is_finite(vision_range) or vision_range <= 0.0:
		return 0.0
	return vision_range * LEASH_MULTIPLIER


## True while [param target_pos] stays inside the leash radius around [param anchor].
static func is_within_leash(anchor: Vector3, target_pos: Vector3, vision_range: float) -> bool:
	var radius: float = get_leash_radius(vision_range)
	if radius <= 0.0 or not anchor.is_finite() or not target_pos.is_finite():
		return false
	return planar_distance(anchor, target_pos) <= radius + DISTANCE_EPSILON


## True when a disengaged unit is displaced from [param anchor] enough that it
## should walk back instead of simply stopping.
static func should_return_to_anchor(anchor: Vector3, unit_pos: Vector3, epsilon: float = DEFAULT_RETURN_EPSILON) -> bool:
	if not anchor.is_finite() or not unit_pos.is_finite():
		return false
	var threshold: float = epsilon if is_finite(epsilon) and epsilon >= 0.0 else DEFAULT_RETURN_EPSILON
	return planar_distance(anchor, unit_pos) > threshold


## Horizontal (XZ) distance between two positions.
static func planar_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


static func _is_positive_number(value: Variant) -> bool:
	var value_type: int = typeof(value)
	if value_type != TYPE_FLOAT and value_type != TYPE_INT:
		return false
	var number: float = float(value)
	return is_finite(number) and number > 0.0
