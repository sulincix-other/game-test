class_name DamageMatrix
extends RefCounted
## Pure, renderer-free damage-type × armor-type multiplier table plus the
## canonical damage resolution helper shared by world hooks, AI and tests.
##
## Legacy parity: slash × light = 1.0 and an empty tag bonus table leaves the
## numbers of existing units/buildings unchanged. Unknown types fall back to
## a neutral 1.0 multiplier so malformed data can never crash a hit.

const DAMAGE_TYPES: Array[StringName] = [&"pierce", &"slash", &"blunt", &"siege", &"magic", &"fire"]
const ARMOR_TYPES: Array[StringName] = [&"light", &"medium", &"heavy", &"fortified", &"ethereal"]
const DEFAULT_DAMAGE_TYPE: StringName = &"slash"
const DEFAULT_ARMOR_TYPE: StringName = &"light"
const NEUTRAL_MULTIPLIER: float = 1.0

## Rows = damage types, columns = armor types [light, medium, heavy, fortified, ethereal].
const _MATRIX: Dictionary = {
	&"pierce": [1.0, 0.9, 0.7, 0.5, 0.8],
	&"slash": [1.0, 1.0, 0.8, 0.5, 0.75],
	&"blunt": [0.9, 1.1, 1.25, 0.8, 0.7],
	&"siege": [0.8, 0.9, 1.0, 1.5, 0.6],
	&"magic": [1.1, 1.05, 1.0, 0.8, 1.4],
	&"fire": [1.2, 1.05, 0.9, 0.8, 0.65],
}


static func is_valid_damage_type(damage_type: StringName) -> bool:
	return DAMAGE_TYPES.has(damage_type)


static func is_valid_armor_type(armor_type: StringName) -> bool:
	return ARMOR_TYPES.has(armor_type)


## Multiplier for [param damage_type] against [param armor_type]. Neutral 1.0
## for unknown types. Values are always finite and positive.
static func get_multiplier(damage_type: StringName, armor_type: StringName) -> float:
	var row: Variant = _MATRIX.get(damage_type)
	if not (row is Array):
		return NEUTRAL_MULTIPLIER
	var column: int = ARMOR_TYPES.find(armor_type)
	if column < 0:
		return NEUTRAL_MULTIPLIER
	return float((row as Array)[column])


## Returns a defensive copy of one damage-type row keyed by armor type name.
static func get_row(damage_type: StringName) -> Dictionary:
	var result: Dictionary = {}
	for armor: StringName in ARMOR_TYPES:
		result[armor] = get_multiplier(damage_type, armor)
	return result


## Returns a defensive copy of the full matrix keyed by damage then armor type.
static func get_matrix() -> Dictionary:
	var result: Dictionary = {}
	for damage: StringName in DAMAGE_TYPES:
		result[damage] = get_row(damage)
	return result


## Base damage after the matrix multiplier and an optional external multiplier
## (formation, ability, morale, ...). Non-positive or non-finite base damage
## deals nothing; an invalid external multiplier is treated as neutral.
static func compute_damage(
	base_damage: float,
	damage_type: StringName,
	armor_type: StringName,
	bonus_multiplier: float = 1.0
) -> float:
	if not is_finite(base_damage) or base_damage <= 0.0:
		return 0.0
	var multiplier: float = 1.0
	if is_finite(bonus_multiplier) and bonus_multiplier > 0.0:
		multiplier = bonus_multiplier
	return base_damage * get_multiplier(damage_type, armor_type) * multiplier


## Reads [member damage_type]/[member armor_type] from a definition Resource or
## Dictionary with safe legacy fallbacks. Accepts String or StringName values.
static func read_damage_type(definition: Variant) -> StringName:
	var raw: Variant = _read_field(definition, "damage_type", DEFAULT_DAMAGE_TYPE)
	var value: StringName = _to_string_name(raw)
	if is_valid_damage_type(value):
		return value
	return DEFAULT_DAMAGE_TYPE


static func read_armor_type(definition: Variant) -> StringName:
	var raw: Variant = _read_field(definition, "armor_type", DEFAULT_ARMOR_TYPE)
	var value: StringName = _to_string_name(raw)
	if is_valid_armor_type(value):
		return value
	return DEFAULT_ARMOR_TYPE


## Full hit resolution: base damage × matrix × dynamic tag bonus × context
## bonus multiplier. Returns a Dictionary containing the `combat_hit` payload
## fields (attacker_id, target_id, damage, raw_damage, damage_type, armor_type,
## matrix_multiplier, tag_multiplier, ability_id) plus diagnostics.
static func resolve(
	attacker_def: Variant,
	target_def: Variant,
	base_damage: float,
	context: Dictionary = {}
) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	var damage_type: StringName = read_damage_type(attacker_def)
	var raw_override: Variant = typed_context.get("damage_type", null)
	if raw_override != null and is_valid_damage_type(_to_string_name(raw_override)):
		damage_type = _to_string_name(raw_override)
	var armor_type: StringName = read_armor_type(target_def)
	var armor_override: Variant = typed_context.get("armor_type", null)
	if armor_override != null and is_valid_armor_type(_to_string_name(armor_override)):
		armor_type = _to_string_name(armor_override)

	var matrix_multiplier: float = get_multiplier(damage_type, armor_type)
	var tag_multiplier: float = CounterRules.compute_tag_bonus(attacker_def, target_def, typed_context)
	var tag_override: Variant = typed_context.get("tag_multiplier", null)
	if tag_override != null and (tag_override is float or tag_override is int):
		var override_value: float = float(tag_override)
		if is_finite(override_value) and override_value > 0.0:
			tag_multiplier = override_value
	var bonus_multiplier: float = 1.0
	var bonus_raw: Variant = typed_context.get("bonus_multiplier", 1.0)
	if bonus_raw != null and (bonus_raw is float or bonus_raw is int):
		var bonus_value: float = float(bonus_raw)
		if is_finite(bonus_value) and bonus_value > 0.0:
			bonus_multiplier = bonus_value

	var safe_base: float = 0.0
	if is_finite(base_damage) and base_damage > 0.0:
		safe_base = base_damage
	var total_multiplier: float = matrix_multiplier * tag_multiplier * bonus_multiplier
	var damage: float = safe_base * total_multiplier
	return {
		"attacker_id": int(typed_context.get("attacker_id", 0)),
		"target_id": int(typed_context.get("target_id", 0)),
		"ability_id": _to_string_name(typed_context.get("ability_id", &"")),
		"damage": damage,
		"raw_damage": safe_base,
		"base_damage": safe_base,
		"damage_type": damage_type,
		"armor_type": armor_type,
		"matrix_multiplier": matrix_multiplier,
		"tag_multiplier": tag_multiplier,
		"bonus_multiplier": bonus_multiplier,
		"total_multiplier": total_multiplier,
	}


## Builds the EventBus `combat_hit` payload from a [method resolve] result.
static func to_hit_payload(resolution: Dictionary) -> Dictionary:
	return {
		"attacker_id": int(resolution.get("attacker_id", 0)),
		"target_id": int(resolution.get("target_id", 0)),
		"damage": float(resolution.get("damage", 0.0)),
		"raw_damage": float(resolution.get("raw_damage", 0.0)),
		"damage_type": StringName(resolution.get("damage_type", DEFAULT_DAMAGE_TYPE)),
		"armor_type": StringName(resolution.get("armor_type", DEFAULT_ARMOR_TYPE)),
		"matrix_multiplier": float(resolution.get("matrix_multiplier", 1.0)),
		"tag_multiplier": float(resolution.get("tag_multiplier", 1.0)),
		"ability_id": StringName(resolution.get("ability_id", &"")),
	}


static func _read_field(definition: Variant, key: String, fallback: Variant) -> Variant:
	if definition == null:
		return fallback
	if definition is Dictionary:
		var dict: Dictionary = definition as Dictionary
		if dict.has(key):
			return dict[key]
		if dict.has(StringName(key)):
			return dict[StringName(key)]
		return fallback
	if definition is Object:
		var object: Object = definition as Object
		var value: Variant = object.get(key)
		if value != null:
			return value
	return fallback


static func _to_string_name(value: Variant) -> StringName:
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName((value as String).strip_edges().to_lower())
	return &""
