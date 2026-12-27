class_name AgeDefinition
extends ProgressionResource
## Authored, immutable-during-match definition of a skirmish age (era).
##
## Canonical progression schema from [ProgressionResource]: [member resource_cost]
## (advance cost), [member research_time] (advance duration) and
## [member required_techs]. Legacy accessors [member advance_wood_cost],
## [member advance_stone_cost], [member advance_gold_cost] and
## [member advance_time_seconds] delegate to the canonical fields.
##
## Unlock lists contain only the items newly available in this age; callers
## compute cumulative unlock sets up to the current age. Perk multipliers and
## [member population_bonus] are the active totals while the player is in this
## age (they are not summed across ages). Advancing into an age requires its
## [member required_buildings], [member min_buildings] and [member required_techs].
## Requirements are ignored for the first age.

const MIN_ORDER: int = 1
const MAX_ORDER: int = 4
const LEGACY_COST_KINDS: Array[String] = ["wood", "stone", "gold"]

@export var age_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export_range(1, 4, 1) var order: int = 1
## Minimum number of completed buildings the player must own before advancing.
@export_range(0, 100, 1) var min_buildings: int = 0
## Completed buildings the player must own before advancing into this age.
@export var required_buildings: Array[StringName] = []
## Building that hosts the advance into this age. The player's own completed,
## alive building of this id must exist to start and to progress the advance.
## Empty means the advance is not hosted by a building.
@export var host_building_id: StringName = &"building.town_center"
@export var unlocked_units: Array[StringName] = []
@export var unlocked_buildings: Array[StringName] = []
@export var unlocked_technologies: Array[StringName] = []
@export_range(0, 500, 1) var population_bonus: int = 0
# Cumulative perks active while in this age. Keys match TechnologyDefinition.
@export var gather_rate_multiplier: float = 1.0
@export var build_speed_multiplier: float = 1.0
@export var melee_damage_multiplier: float = 1.0
@export var ranged_damage_multiplier: float = 1.0
@export var unit_health_multiplier: float = 1.0
@export var building_health_multiplier: float = 1.0
@export var tower_damage_multiplier: float = 1.0
@export var train_time_multiplier: float = 1.0
@export var ranged_range_bonus: float = 0.0

## Legacy accessors delegating to [member resource_cost] / [member research_time].
var advance_wood_cost: int:
	get:
		return int(resource_cost.get("wood", 0))
	set(value):
		resource_cost["wood"] = value
var advance_stone_cost: int:
	get:
		return int(resource_cost.get("stone", 0))
	set(value):
		resource_cost["stone"] = value
var advance_gold_cost: int:
	get:
		return int(resource_cost.get("gold", 0))
	set(value):
		resource_cost["gold"] = value
var advance_time_seconds: float:
	get:
		return research_time
	set(value):
		research_time = value


func get_resource_id() -> StringName:
	return age_id


func get_content_kind() -> StringName:
	return &"age"


## Returns human-readable validation errors. Empty means the definition is safe to use.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = validate_progression()
	if String(age_id).strip_edges().is_empty():
		errors.append("age_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if order < MIN_ORDER or order > MAX_ORDER:
		errors.append("order must be between %d and %d." % [MIN_ORDER, MAX_ORDER])
	if advance_wood_cost < 0 or advance_stone_cost < 0 or advance_gold_cost < 0:
		errors.append("advance costs must not be negative.")
	if not is_finite(research_time) or research_time <= 0.0:
		errors.append("advance_time_seconds must be finite and greater than zero.")
	if min_buildings < 0:
		errors.append("min_buildings must not be negative.")
	if population_bonus < 0:
		errors.append("population_bonus must not be negative.")
	_validate_id_list("required_techs", required_techs, errors)
	_validate_id_list("required_buildings", required_buildings, errors)
	_validate_id_list("unlocked_units", unlocked_units, errors)
	_validate_id_list("unlocked_buildings", unlocked_buildings, errors)
	_validate_id_list("unlocked_technologies", unlocked_technologies, errors)
	var perks: Dictionary = get_perk_effects()
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		_validate_perk(key, float(perks[key]), errors)
	for key: String in TechnologyDefinition.ADDITIVE_EFFECT_KEYS:
		_validate_perk(key, float(perks[key]), errors)
	return errors


func is_valid() -> bool:
	return validate().is_empty()


## Legacy advance-cost Dictionary: wood/stone/gold always present, extra kinds
## (food/iron/mana) only when authored above zero.
func get_advance_cost() -> Dictionary:
	var cost: Dictionary = {
		"wood": advance_wood_cost,
		"stone": advance_stone_cost,
		"gold": advance_gold_cost,
	}
	for raw_key: Variant in resource_cost.keys():
		var key: String = String(raw_key)
		if LEGACY_COST_KINDS.has(key):
			continue
		var value: Variant = resource_cost[raw_key]
		if (value is int or value is float) and int(value) > 0:
			cost[key] = int(value)
	return cost


## True when the age has any non-zero advance cost (any resource kind).
func has_advance_cost() -> bool:
	return not get_cost().is_empty()


## All 10 canonical technology effect keys with this age's active perk values
## (multipliers default to 1.0, `ranged_range_bonus` defaults to 0.0).
func get_perk_effects() -> Dictionary:
	return {
		"gather_rate_multiplier": gather_rate_multiplier,
		"build_speed_multiplier": build_speed_multiplier,
		"melee_damage_multiplier": melee_damage_multiplier,
		"ranged_damage_multiplier": ranged_damage_multiplier,
		"unit_health_multiplier": unit_health_multiplier,
		"move_speed_multiplier": 1.0,
		"building_health_multiplier": building_health_multiplier,
		"tower_damage_multiplier": tower_damage_multiplier,
		"train_time_multiplier": train_time_multiplier,
		"ranged_range_bonus": ranged_range_bonus,
	}


func is_first_age() -> bool:
	return order <= MIN_ORDER


func _validate_id_list(label: String, ids: Array[StringName], errors: PackedStringArray) -> void:
	var seen: Dictionary = {}
	for raw_id: StringName in ids:
		if String(raw_id).strip_edges().is_empty():
			errors.append("%s must not contain empty ids." % label)
			continue
		if seen.has(raw_id):
			errors.append("%s contains duplicate id '%s'." % [label, String(raw_id)])
		seen[raw_id] = true


func _validate_perk(key: String, value: float, errors: PackedStringArray) -> void:
	if TechnologyDefinition.is_effect_value_valid(key, value):
		return
	errors.append("%s must be finite and within [%.2f, %.2f]." % [
		key, TechnologyDefinition.get_effect_min(key), TechnologyDefinition.get_effect_max(key),
	])
