class_name FormationEffectsRules
extends RefCounted
## Pure, renderer-free application of [FormationRules] modifiers.
##
## Normalizes formation ids through [FormationRules] and safely scales outgoing
## damage, incoming damage (armor multiplier < 1.0 reduces damage), attack range
## and movement speed/tick deltas. Invalid or non-finite values are sanitized so
## authoritative simulation state never becomes NaN/INF.

const NEUTRAL_MULTIPLIER: float = 1.0
const _EFFECT_KEYS: Array[String] = [
	"move_speed_multiplier",
	"armor_multiplier",
	"range_multiplier",
	"damage_multiplier",
	"spacing",
]


## Normalizes [param formation] via [FormationRules] (unknown -> line).
static func normalize(formation: StringName) -> StringName:
	return FormationRules.normalize(formation)


## Defensive snapshot of all live effects for [param formation], with sanitized
## positive finite multipliers and normalized formation id.
static func get_formation_effects(formation: StringName) -> Dictionary:
	var normalized: StringName = normalize(formation)
	var result: Dictionary = FormationRules.get_modifiers(normalized)
	result["formation"] = normalized
	for key: String in _EFFECT_KEYS:
		var raw: Variant = result.get(key, null)
		if raw is float or raw is int:
			result[key] = _safe_multiplier(float(raw))
		else:
			result[key] = NEUTRAL_MULTIPLIER
	return result


## Sanitized outgoing damage multiplier for [param formation].
static func get_damage_multiplier(formation: StringName) -> float:
	return _safe_multiplier(FormationRules.get_damage_multiplier(normalize(formation)))


## Sanitized incoming damage multiplier (< 1.0 reduces damage) for [param formation].
static func get_armor_multiplier(formation: StringName) -> float:
	return _safe_multiplier(FormationRules.get_armor_multiplier(normalize(formation)))


## Sanitized attack range multiplier for [param formation].
static func get_range_multiplier(formation: StringName) -> float:
	return _safe_multiplier(FormationRules.get_range_multiplier(normalize(formation)))


## Sanitized movement speed multiplier for [param formation].
static func get_move_speed_multiplier(formation: StringName) -> float:
	return _safe_multiplier(FormationRules.get_move_speed_multiplier(normalize(formation)))


## Scales outgoing damage by the formation damage multiplier. Non-finite or
## non-positive values return 0.0.
static func apply_damage_multiplier(base_damage: float, formation: StringName) -> float:
	return _scale_value(base_damage, get_damage_multiplier(formation))


## Scales incoming damage by the formation armor multiplier (< 1.0 reduces
## damage). Non-finite or non-positive values return 0.0.
static func apply_armor_multiplier(incoming_damage: float, formation: StringName) -> float:
	return _scale_value(incoming_damage, get_armor_multiplier(formation))


## Scales unit attack range by the formation range multiplier. Non-finite or
## non-positive values return 0.0.
static func apply_range_multiplier(base_range: float, formation: StringName) -> float:
	return _scale_value(base_range, get_range_multiplier(formation))


## Scales a movement speed or tick delta by the formation move-speed
## multiplier. Non-finite or non-positive values return 0.0.
static func apply_move_speed_multiplier(base_value: float, formation: StringName) -> float:
	return _scale_value(base_value, get_move_speed_multiplier(formation))


static func _safe_multiplier(value: float) -> float:
	if not is_finite(value) or value <= 0.0:
		return NEUTRAL_MULTIPLIER
	return value


static func _scale_value(base_value: float, multiplier: float) -> float:
	if not is_finite(base_value) or base_value <= 0.0:
		return 0.0
	var scaled: float = base_value * _safe_multiplier(multiplier)
	return scaled if is_finite(scaled) else 0.0
