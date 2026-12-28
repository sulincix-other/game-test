class_name TechnologyDefinition
extends ProgressionResource
## Authored, immutable-during-match definition of a skirmish technology.
##
## Canonical progression schema from [ProgressionResource]: [member resource_cost],
## [member research_time], [member required_techs]. Canonical graph schema:
## [member prerequisite_techs], [member unlocked_units], [member unlocked_buildings]
## and [member stat_modifiers]. Legacy accessors [member prerequisites],
## [member effects], [member wood_cost], [member stone_cost], [member gold_cost]
## and [member research_time_seconds] delegate to the canonical fields.
##
## Effect keys are Strings mapping to floats. Multiplier keys default to 1.0 and
## must stay within [constant MULTIPLIER_MIN, constant MULTIPLIER_MAX]; additive
## keys default to 0.0 and must stay within their per-key range. A lower
## `train_time_multiplier` means faster training.

const MIN_TIER: int = 1
const MAX_TIER: int = 4
const MULTIPLIER_MIN: float = 0.1
const MULTIPLIER_MAX: float = 5.0
const RANGED_RANGE_BONUS_MIN: float = 0.0
const RANGED_RANGE_BONUS_MAX: float = 20.0
const TRANSPORT_CAPACITY_BONUS_MIN: int = 0
const TRANSPORT_CAPACITY_BONUS_MAX: int = 20

const MULTIPLIER_EFFECT_KEYS: Array[String] = [
	"gather_rate_multiplier",
	"build_speed_multiplier",
	"melee_damage_multiplier",
	"ranged_damage_multiplier",
	"unit_health_multiplier",
	"move_speed_multiplier",
	"building_health_multiplier",
	"tower_damage_multiplier",
	"train_time_multiplier",
]
const ADDITIVE_EFFECT_KEYS: Array[String] = [
	"ranged_range_bonus",
]

@export var tech_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export_range(1, 4, 1) var tier: int = 1
## Tech ids that must already be researched before this can start.
@export var prerequisite_techs: Array[StringName] = []
## Units newly available once this technology is researched (resolved against registry).
@export var unlocked_units: Array[StringName] = []
## Buildings newly available once this technology is researched (resolved against registry).
@export var unlocked_buildings: Array[StringName] = []
## Building id that must be owned and completed by the player. Empty means no
## building requirement (satisfied by Campfire / none).
@export var required_building: StringName = &""
## Effect key String -> float value. Validated by [method validate].
@export var stat_modifiers: Dictionary = {}
## Additive transport ship capacity slots granted to the researcher (0..20).
## Kept separate from stat_modifiers because it is an integer ship rule, not a
## combat/economy multiplier; summed by TransportRules.
@export_range(0, 20, 1) var transport_capacity_bonus: int = 0

## Legacy aliases (non-exported) delegating to the canonical fields.
var prerequisites: Array[StringName]:
	get:
		return prerequisite_techs
	set(value):
		prerequisite_techs = value
var effects: Dictionary:
	get:
		return stat_modifiers
	set(value):
		stat_modifiers = value
var wood_cost: int:
	get:
		return int(resource_cost.get("wood", 0))
	set(value):
		resource_cost["wood"] = value
var stone_cost: int:
	get:
		return int(resource_cost.get("stone", 0))
	set(value):
		resource_cost["stone"] = value
var gold_cost: int:
	get:
		return int(resource_cost.get("gold", 0))
	set(value):
		resource_cost["gold"] = value
var research_time_seconds: float:
	get:
		return research_time
	set(value):
		research_time = value


func get_resource_id() -> StringName:
	return tech_id


func get_content_kind() -> StringName:
	return &"technology"


static func is_multiplier_key(key: String) -> bool:
	return MULTIPLIER_EFFECT_KEYS.has(key)


static func is_additive_key(key: String) -> bool:
	return ADDITIVE_EFFECT_KEYS.has(key)


static func is_allowed_effect_key(key: String) -> bool:
	return is_multiplier_key(key) or is_additive_key(key)


## Neutral value for [param key]: 1.0 for multipliers, 0.0 for additive keys.
static func get_default_effect_value(key: String) -> float:
	if is_multiplier_key(key):
		return 1.0
	if is_additive_key(key):
		return 0.0
	return 0.0


## Inclusive valid range for [param key], or Vector2.ZERO for unknown keys.
static func get_effect_range(key: String) -> Vector2:
	if is_multiplier_key(key):
		return Vector2(MULTIPLIER_MIN, MULTIPLIER_MAX)
	if key == "ranged_range_bonus":
		return Vector2(RANGED_RANGE_BONUS_MIN, RANGED_RANGE_BONUS_MAX)
	return Vector2.ZERO


## Inclusive lower bound for [param key] as a 64-bit float (no Vector2 rounding).
static func get_effect_min(key: String) -> float:
	if is_multiplier_key(key):
		return MULTIPLIER_MIN
	if key == "ranged_range_bonus":
		return RANGED_RANGE_BONUS_MIN
	return 0.0


## Inclusive upper bound for [param key] as a 64-bit float (no Vector2 rounding).
static func get_effect_max(key: String) -> float:
	if is_multiplier_key(key):
		return MULTIPLIER_MAX
	if key == "ranged_range_bonus":
		return RANGED_RANGE_BONUS_MAX
	return 0.0


## Returns true when [param value] is numeric, finite and in range for [param key].
static func is_effect_value_valid(key: String, value: Variant) -> bool:
	if not is_allowed_effect_key(key):
		return false
	var value_type: int = typeof(value)
	if value_type != TYPE_INT and value_type != TYPE_FLOAT:
		return false
	var number: float = float(value)
	if not is_finite(number):
		return false
	return number >= get_effect_min(key) and number <= get_effect_max(key)


## Returns human-readable validation errors. Empty means the definition is safe to use.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = validate_progression()
	if String(tech_id).strip_edges().is_empty():
		errors.append("tech_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if tier < MIN_TIER or tier > MAX_TIER:
		errors.append("tier must be between %d and %d." % [MIN_TIER, MAX_TIER])
	_validate_id_list("prerequisite_techs", prerequisite_techs, errors)
	_validate_id_list("required_techs", required_techs, errors)
	_validate_id_list("unlocked_units", unlocked_units, errors)
	_validate_id_list("unlocked_buildings", unlocked_buildings, errors)
	if prerequisite_techs.has(tech_id) or required_techs.has(tech_id):
		errors.append("technology must not list itself as a prerequisite.")
	if wood_cost < 0 or stone_cost < 0 or gold_cost < 0:
		errors.append("resource costs must not be negative.")
	if not _has_positive_cost():
		errors.append("at least one resource cost must be greater than zero.")
	if not is_finite(research_time) or research_time <= 0.0:
		errors.append("research_time_seconds must be finite and greater than zero.")
	for raw_key: Variant in stat_modifiers.keys():
		_validate_effect(raw_key, stat_modifiers[raw_key], errors)
	if transport_capacity_bonus < TRANSPORT_CAPACITY_BONUS_MIN or transport_capacity_bonus > TRANSPORT_CAPACITY_BONUS_MAX:
		errors.append("transport_capacity_bonus must be within [%d, %d]." % [
			TRANSPORT_CAPACITY_BONUS_MIN, TRANSPORT_CAPACITY_BONUS_MAX,
		])
	return errors


func is_valid() -> bool:
	return validate().is_empty()


## Canonical research cost: sanitized copy of [member resource_cost] preserving
## zero-valued entries authored in the dictionary (legacy 3-key shape).
func get_cost() -> Dictionary:
	var result: Dictionary = {}
	for raw_key: Variant in resource_cost.keys():
		var key_type: int = typeof(raw_key)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			continue
		var key: String = String(raw_key)
		if not ProgressionResource.COST_KINDS.has(StringName(key)):
			continue
		var value: Variant = resource_cost[raw_key]
		if not (value is int or value is float):
			continue
		var amount: float = float(value)
		if not is_finite(amount) or amount < 0.0:
			continue
		result[key] = int(amount)
	return result


## All prerequisite gates: [member prerequisite_techs] followed by any extra
## [member required_techs], without duplicates.
func get_all_prerequisite_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for tech_id_ref: StringName in prerequisite_techs:
		if not result.has(tech_id_ref):
			result.append(tech_id_ref)
	for tech_id_ref: StringName in required_techs:
		if not result.has(tech_id_ref):
			result.append(tech_id_ref)
	return result


## Effect keys authored on this definition, in canonical key order.
func get_effect_keys() -> Array[String]:
	var keys: Array[String] = []
	for key: String in MULTIPLIER_EFFECT_KEYS:
		if stat_modifiers.has(key):
			keys.append(key)
	for key: String in ADDITIVE_EFFECT_KEYS:
		if stat_modifiers.has(key):
			keys.append(key)
	return keys


## Authored value for [param key], or the neutral default when absent/invalid.
func get_effect_value(key: String) -> float:
	var default_value: float = get_default_effect_value(key)
	if not stat_modifiers.has(key):
		return default_value
	var value: Variant = stat_modifiers[key]
	if not is_effect_value_valid(key, value):
		return default_value
	return float(value)


func has_effect(key: String) -> bool:
	return stat_modifiers.has(key)


func _has_positive_cost() -> bool:
	for raw_key: Variant in resource_cost.keys():
		var value: Variant = resource_cost[raw_key]
		if (value is int or value is float) and float(value) > 0.0:
			return true
	return false


func _validate_id_list(label: String, ids: Array[StringName], errors: PackedStringArray) -> void:
	var seen: Dictionary = {}
	for raw_id: StringName in ids:
		if String(raw_id).strip_edges().is_empty():
			errors.append("%s must not contain empty ids." % label)
			continue
		if seen.has(raw_id):
			errors.append("%s contains duplicate id '%s'." % [label, String(raw_id)])
		seen[raw_id] = true


func _validate_effect(raw_key: Variant, value: Variant, errors: PackedStringArray) -> void:
	var key_type: int = typeof(raw_key)
	if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
		errors.append("stat_modifiers key '%s' must be a String." % str(raw_key))
		return
	var key: String = String(raw_key)
	if not is_allowed_effect_key(key):
		errors.append("stat_modifiers contains unsupported key '%s'." % key)
		return
	var value_type: int = typeof(value)
	if value_type != TYPE_INT and value_type != TYPE_FLOAT:
		errors.append("stat_modifiers '%s' value must be numeric." % key)
		return
	var number: float = float(value)
	if not is_finite(number):
		errors.append("stat_modifiers '%s' value must be finite." % key)
		return
	var minimum: float = get_effect_min(key)
	var maximum: float = get_effect_max(key)
	if number < minimum or number > maximum:
		errors.append("stat_modifiers '%s' value %.4f must be within [%.2f, %.2f]." % [
			key, number, minimum, maximum,
		])
