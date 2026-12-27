class_name RelicDefinition
extends ContentResource
## Authored, immutable-during-match definition of a hero relic.
##
## Relics are acquired either as world map collectibles ([constant ACQUISITION_MAP_COLLECTIBLE])
## or from a captured temple ([constant ACQUISITION_TEMPLE]). They grant global
## hero/army bonuses through [member bonuses]; see [constant MULTIPLIER_BONUS_KEYS]
## and [constant FLAT_BONUS_KEYS] for the supported keys and their semantics.

const ACQUISITION_MAP_COLLECTIBLE: StringName = &"map_collectible"
const ACQUISITION_TEMPLE: StringName = &"temple"
const VALID_ACQUISITIONS: Array[StringName] = [ACQUISITION_MAP_COLLECTIBLE, ACQUISITION_TEMPLE]

## Percentage bonuses (0.10 = +10%). Multiple relics stack additively.
const MULTIPLIER_BONUS_KEYS: Array[String] = [
	"gold_income_multiplier",
	"move_speed_multiplier",
	"armor_multiplier",
	"building_health_multiplier",
	"hero_aura_radius_multiplier",
]
## Flat additive bonuses (mana per second, tiles of range, lifesteal fraction).
const FLAT_BONUS_KEYS: Array[String] = [
	"mana_per_second",
	"ranged_range_bonus",
	"lifesteal_fraction",
]
const ALL_BONUS_KEYS: Array[String] = [
	"gold_income_multiplier",
	"move_speed_multiplier",
	"armor_multiplier",
	"building_health_multiplier",
	"hero_aura_radius_multiplier",
	"mana_per_second",
	"ranged_range_bonus",
	"lifesteal_fraction",
]
## Technical validation bounds: bonuses are non-negative and bounded so a
## malformed .tres can never produce negative/absurd global modifiers.
const MIN_BONUS_VALUE: float = 0.0
const MAX_BONUS_VALUE: float = 5.0

@export var relic_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var acquisition: StringName = ACQUISITION_MAP_COLLECTIBLE
@export var bonuses: Dictionary = {}


func get_resource_id() -> StringName:
	return relic_id


func get_content_kind() -> StringName:
	return &"relic"


func is_temple_relic() -> bool:
	return acquisition == ACQUISITION_TEMPLE


func is_map_collectible() -> bool:
	return acquisition == ACQUISITION_MAP_COLLECTIBLE


## Returns a sanitized copy of the bonus table (unknown keys are dropped).
func get_bonuses() -> Dictionary:
	var result: Dictionary = {}
	for raw_key: Variant in bonuses.keys():
		var key: String = String(raw_key)
		if not ALL_BONUS_KEYS.has(key):
			continue
		var value: Variant = bonuses[raw_key]
		if not (value is int or value is float):
			continue
		var amount: float = float(value)
		if amount > 0.0:
			result[key] = amount
	return result


## Value for one bonus key, or [param fallback] when this relic does not grant it.
func get_bonus(key: String, fallback: float = 0.0) -> float:
	var value: Variant = get_bonuses().get(key, fallback)
	return float(value)


## Returns a new Dictionary with this relic's bonuses folded into [param target].
## Multiplier keys accumulate percentage deltas and flat keys accumulate absolute
## values, so callers apply the result as `base * (1.0 + delta)` or `base + delta`.
func apply_to_bonuses(target: Dictionary = {}) -> Dictionary:
	var result: Dictionary = target.duplicate(true)
	for raw_key: Variant in get_bonuses().keys():
		var key: String = String(raw_key)
		var existing: Variant = result.get(key, 0.0)
		var base_value: float = float(existing) if (existing is int or existing is float) else 0.0
		result[key] = base_value + float(get_bonuses()[raw_key])
	return result


## Folds a collection of relics into one bonus Dictionary (additive stacking).
static func combine_bonuses(relics: Array) -> Dictionary:
	var combined: Dictionary = {}
	for item: Variant in relics:
		if item is RelicDefinition:
			combined = (item as RelicDefinition).apply_to_bonuses(combined)
	return combined


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(relic_id).strip_edges().is_empty():
		errors.append("relic_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if not VALID_ACQUISITIONS.has(acquisition):
		errors.append("acquisition must be one of %s." % str(VALID_ACQUISITIONS))
	if bonuses.is_empty():
		errors.append("bonuses must not be empty.")
	for raw_key: Variant in bonuses.keys():
		var key: String = String(raw_key)
		if not ALL_BONUS_KEYS.has(key):
			errors.append("bonuses has unknown key '%s'." % key)
			continue
		var value: Variant = bonuses[raw_key]
		if not (value is int or value is float):
			errors.append("bonuses[%s] must be a number." % key)
			continue
		var amount: float = float(value)
		if not is_finite(amount) or amount <= MIN_BONUS_VALUE:
			errors.append("bonuses[%s] must be greater than zero." % key)
		elif amount > MAX_BONUS_VALUE:
			errors.append("bonuses[%s] exceeds the maximum of %.2f." % [key, MAX_BONUS_VALUE])
	if not has_valid_icon():
		errors.append("icon_path '%s' does not exist." % icon_path)
	return errors
