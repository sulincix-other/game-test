class_name BuildingDefinition
extends ContentResource
## Authored, immutable-during-match definition of a skirmish building.

const VALID_DROPOFF_KINDS: Array[StringName] = [
	&"wood", &"stone", &"gold", &"food", &"fish", &"iron", &"mana",
]

@export var building_id: StringName = &""
@export var display_name: String = ""
@export var model_key: StringName = &""
@export_range(1.0, 10000.0, 1.0) var max_health: float = 400.0
@export var footprint: Vector2 = Vector2(2.4, 2.4)
@export_range(0, 10000, 1) var wood_cost: int = 0
@export_range(0, 10000, 1) var stone_cost: int = 0
@export_range(0, 10000, 1) var gold_cost: int = 0
@export_range(0, 10000, 1) var food_cost: int = 0
@export_range(0, 10000, 1) var iron_cost: int = 0
@export_range(0, 10000, 1) var mana_cost: int = 0
@export_range(0.1, 600.0, 0.1) var build_time_seconds: float = 15.0
@export_range(0, 100, 1) var population_bonus: int = 0
@export var dropoff_kinds: Array[StringName] = []
@export var trains: Array[StringName] = []
@export_range(0.0, 1000.0, 1.0) var attack_damage: float = 0.0
@export_range(0.0, 30.0, 0.1) var attack_range: float = 0.0
@export_range(0.1, 10.0, 0.05) var attack_interval: float = 1.0
## Radius (metres, XZ plane) in which this constructed building reveals fog.
@export_range(0.0, 80.0, 0.1) var vision_range: float = 10.0
@export_range(0.0, 100.0, 0.5) var heal_per_second: float = 0.0
## Flat passive gold income per second while constructed and alive (0 = none).
@export_range(0.0, 10.0, 0.05) var income_gold_per_second: float = 0.0
## Flat passive food income per second while constructed and alive (0 = none).
@export_range(0.0, 10.0, 0.05) var income_food_per_second: float = 0.0
## False = upgrade-only structure (never offered for direct construction).
@export var buildable: bool = true
## True for walls: completed instances block unit movement.
@export var blocks_movement: bool = false
## Next tier building id for an in-place upgrade, empty when there is none.
@export var upgrades_to: StringName = &""
## Short unique role sentence shown in tooltips and selection panels.
@export var role_summary: String = ""
## Building ids that must be owned and completed before this one can be built.
@export var prerequisite_buildings: Array[StringName] = []
## True for shoreline buildings (Dock): placement requires a lake shore.
@export var requires_water: bool = false
## Armor class used by the damage matrix; legacy default fortified.
@export var armor_type: StringName = &"fortified"
## Ability id of a passive aura granted while this building stands (empty = none).
@export var aura_ability_id: StringName = &""
## Worker-tended Field food capacity (0 = not a Field).
@export_range(0, 10000, 1) var field_food_capacity: int = 0
## Wood automatically spent to replant a depleted Field.
@export_range(0, 10000, 1) var field_renew_wood_cost: int = 0
## Regrow duration in seconds before a replanting Field refills to capacity.
@export_range(0.0, 600.0, 0.5) var field_renew_seconds: float = 0.0


func get_resource_id() -> StringName:
	return building_id


func get_content_kind() -> StringName:
	return &"building"


## Returns human-readable validation errors. Empty means the definition is safe to use.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(building_id).strip_edges().is_empty():
		errors.append("building_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if String(model_key).strip_edges().is_empty():
		errors.append("model_key must not be empty.")
	if max_health <= 0.0:
		errors.append("max_health must be greater than zero.")
	if footprint.x <= 0.0 or footprint.y <= 0.0:
		errors.append("footprint must be positive on both axes.")
	if wood_cost < 0 or stone_cost < 0 or gold_cost < 0 or food_cost < 0 or iron_cost < 0 or mana_cost < 0:
		errors.append("resource costs must not be negative.")
	if build_time_seconds <= 0.0:
		errors.append("build_time_seconds must be greater than zero.")
	if population_bonus < 0:
		errors.append("population_bonus must not be negative.")
	if attack_damage < 0.0:
		errors.append("attack_damage must not be negative.")
	if attack_range < 0.0:
		errors.append("attack_range must not be negative.")
	if attack_interval <= 0.0:
		errors.append("attack_interval must be greater than zero.")
	if not is_finite(vision_range) or vision_range <= 0.0:
		errors.append("vision_range must be greater than zero.")
	if heal_per_second < 0.0:
		errors.append("heal_per_second must not be negative.")
	if income_gold_per_second < 0.0:
		errors.append("income_gold_per_second must not be negative.")
	if income_food_per_second < 0.0:
		errors.append("income_food_per_second must not be negative.")
	if attack_damage > 0.0 and attack_range <= 0.0:
		errors.append("attack_range must be greater than zero when attack_damage is positive.")
	if not String(upgrades_to).strip_edges().is_empty() and upgrades_to == building_id:
		errors.append("upgrades_to must not reference the building itself.")
	if role_summary.strip_edges().is_empty():
		errors.append("role_summary must not be empty.")
	var seen_prerequisites: Dictionary = {}
	for raw_prerequisite: StringName in prerequisite_buildings:
		var prerequisite: StringName = StringName(String(raw_prerequisite).strip_edges())
		if String(prerequisite).is_empty():
			errors.append("prerequisite_buildings must not contain empty ids.")
			continue
		if prerequisite == building_id:
			errors.append("prerequisite_buildings must not reference the building itself.")
		if seen_prerequisites.has(prerequisite):
			errors.append("prerequisite_buildings contains duplicate id '%s'." % String(prerequisite))
		seen_prerequisites[prerequisite] = true
	if not UnitDefinition.VALID_ARMOR_TYPES.has(armor_type):
		errors.append("armor_type must be one of %s." % str(UnitDefinition.VALID_ARMOR_TYPES))
	for kind: StringName in dropoff_kinds:
		if not VALID_DROPOFF_KINDS.has(kind):
			errors.append("dropoff_kinds contains unsupported kind '%s'." % String(kind))
	if field_food_capacity < 0:
		errors.append("field_food_capacity must not be negative.")
	if field_renew_wood_cost < 0:
		errors.append("field_renew_wood_cost must not be negative.")
	if not is_finite(field_renew_seconds) or field_renew_seconds < 0.0:
		errors.append("field_renew_seconds must not be negative.")
	if field_food_capacity > 0:
		if field_renew_wood_cost <= 0:
			errors.append("field_renew_wood_cost must be greater than zero when field_food_capacity is positive.")
		if not is_finite(field_renew_seconds) or field_renew_seconds <= 0.0:
			errors.append("field_renew_seconds must be greater than zero when field_food_capacity is positive.")
	else:
		if field_renew_wood_cost != 0:
			errors.append("field_renew_wood_cost must be zero when field_food_capacity is zero.")
		if field_renew_seconds != 0.0:
			errors.append("field_renew_seconds must be zero when field_food_capacity is zero.")
	return errors


## True when this definition describes a worker-tended Field.
func is_field() -> bool:
	return field_food_capacity > 0


## Prerequisite building ids in authored order (defensive copy).
func get_prerequisites() -> Array[StringName]:
	return prerequisite_buildings.duplicate()


## True when at least one completed prerequisite building is required.
func has_prerequisites() -> bool:
	return not prerequisite_buildings.is_empty()


func is_valid() -> bool:
	return validate().is_empty()


## Cost Dictionary. Legacy keys are always present; food/iron/mana only when > 0.
func get_cost() -> Dictionary:
	var cost: Dictionary = {"wood": wood_cost, "stone": stone_cost, "gold": gold_cost}
	if food_cost > 0:
		cost["food"] = food_cost
	if iron_cost > 0:
		cost["iron"] = iron_cost
	if mana_cost > 0:
		cost["mana"] = mana_cost
	return cost


func accepts_dropoff(kind: StringName) -> bool:
	return dropoff_kinds.has(kind)


func has_aura() -> bool:
	return not String(aura_ability_id).strip_edges().is_empty()


## Half-extent of the larger footprint axis, used for placement and range math.
func get_footprint_radius() -> float:
	return maxf(footprint.x, footprint.y) * 0.5
