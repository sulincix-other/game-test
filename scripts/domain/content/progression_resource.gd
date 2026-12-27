class_name ProgressionResource
extends ContentResource
## Shared base for research/advance definitions (technologies and ages).
## Canonical requirement schema: [member resource_cost], [member research_time]
## and [member required_techs]. Costs are String-keyed Dictionaries over the
## six resource kinds (`wood`, `stone`, `gold`, `food`, `iron`, `mana`).

const COST_KINDS: Array[StringName] = [&"wood", &"stone", &"gold", &"food", &"iron", &"mana"]

## Canonical cost Dictionary, e.g. {"wood": 80, "stone": 40, "gold": 0}.
@export var resource_cost: Dictionary = {}
## Canonical research/advance duration in seconds (must be > 0).
@export_range(0.1, 600.0, 0.1) var research_time: float = 1.0
## Tech ids that must already be researched before this can start.
@export var required_techs: Array[StringName] = []


## Canonical research time in seconds.
func get_research_time() -> float:
	return research_time


## Returns a sanitized String-keyed cost Dictionary (missing keys omitted).
func get_cost() -> Dictionary:
	var result: Dictionary = {}
	for raw_key: Variant in resource_cost.keys():
		var key: String = String(raw_key)
		var value: Variant = resource_cost[raw_key]
		if not (value is int or value is float):
			continue
		var amount: int = int(value)
		if amount > 0:
			result[key] = amount
	return result


## Validation shared by progression definitions.
func validate_progression() -> PackedStringArray:
	var errors := PackedStringArray()
	if research_time <= 0.0 or not is_finite(research_time):
		errors.append("research_time must be greater than zero.")
	for raw_key: Variant in resource_cost.keys():
		var key: String = String(raw_key)
		if not COST_KINDS.has(StringName(key)):
			errors.append("resource_cost has unknown kind '%s'." % key)
			continue
		var value: Variant = resource_cost[raw_key]
		if not (value is int or value is float) or float(value) < 0.0:
			errors.append("resource_cost[%s] must be a non-negative number." % key)
	for tech_id: StringName in required_techs:
		if String(tech_id).strip_edges().is_empty():
			errors.append("required_techs must not contain empty ids.")
	return errors
