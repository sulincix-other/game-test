class_name NationDefinition
extends ContentResource
## Authored, immutable-during-match definition of a playable Wars of Zurna nation.
##
## A nation declares its identity (name, motto, palette, described strengths and
## weaknesses), the unique units/buildings it owns and the age each becomes
## available in, its starting resource bonus and its economy/combat multipliers
## (all clamped to 0.5-1.5, neutral default 1.0).
##
## Nation-unique content is never listed in age unlock lists: ownership and
## unlock age come from this definition and are resolved through
## [NationRegistry]. Shared content stays available to every nation.

const VALID_AGE_IDS: Array[StringName] = [
	&"age.outpost", &"age.feudal", &"age.castle", &"age.imperial",
]
const VALID_STARTING_RESOURCES: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
const MULTIPLIER_MIN: float = 0.5
const MULTIPLIER_MAX: float = 1.5
const MULTIPLIER_KEYS: Array[String] = [
	"gold_income_multiplier",
	"food_income_multiplier",
	"research_speed_multiplier",
	"building_hp_multiplier",
	"unit_hp_multiplier",
	"unit_speed_multiplier",
	"melee_damage_multiplier",
	"ranged_damage_multiplier",
	"cavalry_speed_multiplier",
	"wood_gather_multiplier",
	"stone_gather_multiplier",
	"gold_gather_multiplier",
	"food_gather_multiplier",
]

@export var nation_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var motto: String = ""
@export var primary_color: Color = Color(0.8, 0.65, 0.35, 1.0)
@export var accent_color: Color = Color(0.95, 0.93, 0.86, 1.0)
@export var strengths: Array[String] = []
@export var weaknesses: Array[String] = []
@export var unique_units: Array[StringName] = []
@export var unique_buildings: Array[StringName] = []
## Hero definition id spawned for this nation at match start (empty = none).
@export var hero_id: StringName = &""
## Item id (unit/building) -> age id in which this nation unlocks it.
@export var unique_unlock_ages: Dictionary = {}
## Resource kind (&"wood"/&"stone"/&"gold"/&"food") -> flat bonus added on match start.
@export var starting_resources: Dictionary = {}
## Wood charged per Worker for this nation (mixed with [member worker_cost_food]).
@export_range(0, 10000, 1) var worker_cost_wood: int = 50
## Food charged per Worker for this nation (mixed with [member worker_cost_wood]).
@export_range(0, 10000, 1) var worker_cost_food: int = 0
@export_range(0.5, 1.5, 0.01) var gold_income_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var food_income_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var research_speed_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var building_hp_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var unit_hp_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var unit_speed_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var melee_damage_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var ranged_damage_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var cavalry_speed_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var wood_gather_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var stone_gather_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var gold_gather_multiplier: float = 1.0
@export_range(0.5, 1.5, 0.01) var food_gather_multiplier: float = 1.0


func get_resource_id() -> StringName:
	return nation_id


func get_content_kind() -> StringName:
	return &"nation"


## Returns human-readable validation errors. Empty means the definition is safe.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(nation_id).strip_edges().is_empty():
		errors.append("nation_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if motto.strip_edges().is_empty():
		errors.append("motto must not be empty.")
	if not is_color_valid(primary_color):
		errors.append("primary_color must have finite components within [0, 1] and alpha > 0.")
	if not is_color_valid(accent_color):
		errors.append("accent_color must have finite components within [0, 1] and alpha > 0.")
	if primary_color.is_equal_approx(accent_color):
		errors.append("primary_color and accent_color must be distinct.")
	for key: String in MULTIPLIER_KEYS:
		var value: float = float(get(key))
		if not is_finite(value) or value < MULTIPLIER_MIN or value > MULTIPLIER_MAX:
			errors.append("%s must be within [%.2f, %.2f]." % [key, MULTIPLIER_MIN, MULTIPLIER_MAX])
	_validate_trait_list("strengths", strengths, errors)
	_validate_trait_list("weaknesses", weaknesses, errors)
	var seen_items: Dictionary = {}
	_validate_unique_list("unique_units", unique_units, "unit.", seen_items, errors)
	_validate_unique_list("unique_buildings", unique_buildings, "building.", seen_items, errors)
	_validate_unlock_ages(seen_items, errors)
	_validate_starting_resources(errors)
	if worker_cost_wood < 0 or worker_cost_wood > 10000:
		errors.append("worker_cost_wood must be within [0, 10000].")
	if worker_cost_food < 0 or worker_cost_food > 10000:
		errors.append("worker_cost_food must be within [0, 10000].")
	if worker_cost_wood == 0 and worker_cost_food == 0:
		errors.append("worker_cost_wood + worker_cost_food must be greater than 0.")
	var hero_text: String = String(hero_id).strip_edges()
	if not hero_text.is_empty() and not hero_text.begins_with("hero."):
		errors.append("hero_id must be empty or start with 'hero.'.")
	return errors


## True when [param color] has finite components inside [0, 1] and visible alpha.
static func is_color_valid(color: Color) -> bool:
	var channels: Array[float] = [color.r, color.g, color.b, color.a]
	for channel: float in channels:
		if not is_finite(channel) or channel < 0.0 or channel > 1.0:
			return false
	return color.a > 0.0


## Flat starting bonus for [param kind] (0 when the nation grants none).
func get_starting_resource_bonus(kind: StringName) -> int:
	var value: Variant = _lookup_kind_value(starting_resources, kind)
	if value is int or value is float:
		return int(value)
	return 0


## Nation hero definition id (empty when the nation declares no hero).
func get_hero_id() -> StringName:
	return hero_id


## Every unique unit and building id declared by this nation (units first).
func get_all_unique_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.append_array(unique_units)
	ids.append_array(unique_buildings)
	return ids


## True when [param item_id] is one of this nation's unique units/buildings.
func owns_unique_item(item_id: StringName) -> bool:
	return unique_units.has(item_id) or unique_buildings.has(item_id)


## Age id in which [param item_id] unlocks for this nation (&"" when unknown).
func get_unlock_age_id(item_id: StringName) -> StringName:
	var value: Variant = _lookup_kind_value(unique_unlock_ages, item_id)
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName(value as String)
	return &""


## Dictionary lookup tolerant of String vs StringName keys in authored .tres.
static func _lookup_kind_value(table: Dictionary, key_id: StringName) -> Variant:
	if table.has(key_id):
		return table[key_id]
	for raw_key: Variant in table.keys():
		if StringName(String(raw_key)) == key_id:
			return table[raw_key]
	return null


## Effective Worker training cost for this nation as a wood/food dictionary
## (`{"wood": n}`, `{"food": m}`, or both, omitting zeros); empty when total is 0.
func get_worker_cost() -> Dictionary:
	var cost: Dictionary = {}
	if worker_cost_wood > 0:
		cost["wood"] = worker_cost_wood
	if worker_cost_food > 0:
		cost["food"] = worker_cost_food
	return cost


## Human-readable Worker cost label, e.g. "15 wood, 35 food", "50 food" or "Free".
func get_worker_cost_label() -> String:
	var cost: Dictionary = get_worker_cost()
	if cost.is_empty():
		return "Free"
	var parts: Array[String] = []
	if cost.has("wood"):
		parts.append("%d wood" % int(cost["wood"]))
	if cost.has("food"):
		parts.append("%d food" % int(cost["food"]))
	return ", ".join(parts)


## Gather multiplier for [param gathered_kind]; fish/meat map onto food.
func get_gather_multiplier(gathered_kind: StringName) -> float:
	match gathered_kind:
		&"wood":
			return wood_gather_multiplier
		&"stone":
			return stone_gather_multiplier
		&"gold":
			return gold_gather_multiplier
		&"food", &"fish", &"meat":
			return food_gather_multiplier
	return 1.0


## Sanitised multiplier payload consumed by SkirmishWorld/tests. Every key from
## [constant MULTIPLIER_KEYS] is present plus a copy of starting_resources.
func get_modifiers() -> Dictionary:
	var payload: Dictionary = {}
	for key: String in MULTIPLIER_KEYS:
		payload[key] = float(get(key))
	payload["starting_resources"] = starting_resources.duplicate()
	return payload


func _validate_trait_list(label: String, entries: Array[String], errors: PackedStringArray) -> void:
	if entries.is_empty():
		errors.append("%s must not be empty." % label)
		return
	var seen: Dictionary = {}
	for entry: String in entries:
		var text: String = entry.strip_edges()
		if text.is_empty():
			errors.append("%s must not contain empty text." % label)
			continue
		if seen.has(text):
			errors.append("%s contains duplicate text '%s'." % [label, text])
		seen[text] = true


func _validate_unique_list(
	label: String,
	ids: Array[StringName],
	required_prefix: String,
	seen_items: Dictionary,
	errors: PackedStringArray
) -> void:
	if ids.is_empty():
		errors.append("%s must not be empty." % label)
		return
	for raw_id: StringName in ids:
		var id_text: String = String(raw_id).strip_edges()
		if id_text.is_empty():
			errors.append("%s must not contain empty ids." % label)
			continue
		if not id_text.begins_with(required_prefix):
			errors.append("%s entry '%s' must start with '%s'." % [label, id_text, required_prefix])
		if id_text == String(nation_id):
			errors.append("%s entry '%s' must not reference the nation itself." % [label, id_text])
		if seen_items.has(raw_id):
			errors.append("%s contains duplicate or overlapping id '%s'." % [label, id_text])
			continue
		seen_items[raw_id] = true


func _validate_unlock_ages(unique_items: Dictionary, errors: PackedStringArray) -> void:
	for raw_key: Variant in unique_unlock_ages.keys():
		var item_text: String = String(raw_key).strip_edges()
		if item_text.is_empty():
			errors.append("unique_unlock_ages must not contain empty item ids.")
			continue
		if not unique_items.has(StringName(item_text)):
			errors.append("unique_unlock_ages key '%s' is not listed in unique_units/unique_buildings." % item_text)
		var age_id: StringName = get_unlock_age_id(StringName(item_text))
		if not VALID_AGE_IDS.has(age_id):
			errors.append("unique_unlock_ages['%s'] has invalid age id '%s'." % [item_text, String(age_id)])


func _validate_starting_resources(errors: PackedStringArray) -> void:
	for raw_key: Variant in starting_resources.keys():
		var key_type: int = typeof(raw_key)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			errors.append("starting_resources keys must be resource kinds.")
			continue
		var kind: StringName = StringName(String(raw_key))
		if not VALID_STARTING_RESOURCES.has(kind):
			errors.append("starting_resources has unsupported resource kind '%s'." % String(kind))
			continue
		var value: Variant = starting_resources[raw_key]
		if value is int:
			if int(value) <= 0:
				errors.append("starting_resources['%s'] must be a positive int." % String(kind))
		elif value is float:
			if not is_finite(float(value)) or float(value) <= 0.0 or float(value) != floorf(float(value)):
				errors.append("starting_resources['%s'] must be a positive int." % String(kind))
		else:
			errors.append("starting_resources['%s'] must be a positive int." % String(kind))
