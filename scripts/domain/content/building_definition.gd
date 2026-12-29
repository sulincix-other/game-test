class_name BuildingDefinition
extends ContentResource
## Authored, immutable-during-match definition of a skirmish building.

const VALID_DROPOFF_KINDS: Array[StringName] = [
	&"wood", &"stone", &"gold", &"food", &"fish", &"iron", &"mana",
]
const MIN_TIER_LEVEL: int = 1
const MAX_TIER_LEVEL: int = 3

@export var building_id: StringName = &""
@export var display_name: String = ""
@export var model_key: StringName = &""
@export_range(1.0, 10000.0, 1.0) var max_health: float = 400.0
## Axis-aligned XZ footprint in metres. Ordinary buildings must be whole
## multiples of BuildGrid.TILE_SIZE (1.1 m); free-placed walls/gates/bridges
## are exempt from the tile lattice.
@export var footprint: Vector2 = Vector2(2.2, 2.2)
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
## Condition that must hold before passive income is paid (PassiveIncomeRules):
## none (no passive income), field_aura, trade_network or fishing_fleet.
## Positive passive income requires an explicit non-none condition.
@export var income_condition_kind: StringName = &"none"
## field_aura: radius (metres, XZ) in which own completed living Fields count.
@export_range(0.0, 40.0, 0.1) var income_field_aura_radius: float = 0.0
## field_aura: extra multiplier per counted Field beyond the first (0.5 = +50%).
@export_range(0.0, 5.0, 0.05) var income_field_bonus_per_extra: float = 0.5
## field_aura: maximum own Fields counted toward scaling (0 = invalid if used).
@export_range(0, 20, 1) var income_field_max_fields: int = 4
## False = upgrade-only structure (never offered for direct construction).
@export var buildable: bool = true
## Upgrade tier of this structure (1 = base definition, 2/3 = upgrade-only
## tiers reached in place through [member upgrades_to]).
@export_range(1, 3, 1) var tier_level: int = 1
## True for walls/gates: completed instances block unit movement.
@export var blocks_movement: bool = false
## Next tier building id for the primary in-place upgrade (legacy single
## option, always listed first when [member upgrade_options] is also set).
@export var upgrades_to: StringName = &""
## Additional in-place upgrade target ids offered after [member upgrades_to]
## (e.g. a wall converting either to a gate or to a tower).
@export var upgrade_options: Array[StringName] = []
## Optional source-specific upgrade cost override keyed by offered target id
## (e.g. a wall->gate pair crediting the absorbed neighbor wall). Missing kinds
## default to zero; see BuildingUpgradeRules.
@export var upgrade_cost_overrides: Dictionary = {}
## Optional source-specific upgrade duration override (seconds) keyed by offered
## target id; must be finite and greater than zero.
@export var upgrade_time_overrides: Dictionary = {}
## True for gate buildings: closed unless a friendly unit approaches; opened
## gates let every unit (including enemies) pass.
@export var is_gate: bool = false
## Seconds a gate takes to open once triggered (must be > 0).
@export_range(0.05, 30.0, 0.05) var gate_open_seconds: float = 1.0
## Seconds a gate takes to close once clear (must be > 0).
@export_range(0.05, 30.0, 0.05) var gate_close_seconds: float = 1.0
## Distance (metres from the gate center) at which friendly units trigger it.
@export_range(0.5, 20.0, 0.1) var gate_trigger_radius: float = 2.6
## True when only siege attackers may damage this wall/gate (stone+ walls).
@export var siege_only_attack: bool = false
## Short unique role sentence shown in tooltips and selection panels.
@export var role_summary: String = ""
## Building ids that must be owned and completed before this one can be built.
@export var prerequisite_buildings: Array[StringName] = []
## True for shoreline buildings (Dock): placement requires a still water shore
## (lake, pond/oasis pool or ocean coast; rivers are not navigable).
@export var requires_water: bool = false
## True for neutral wooden bridges buildable on water or land: land units walk
## over their constructed deck while ships are blocked; ownerless once
## constructed (still destructible).
@export var is_bridge: bool = false
## True for diggable neutral ditches: free-placed chainable earthworks that
## block land, fill with navigable water when connected to a still-water shore
## and become walkable when spanned by a completed wooden bridge deck.
@export var is_ditch: bool = false
## Armor class used by the damage matrix; legacy default fortified.
@export var armor_type: StringName = &"fortified"
## Combat damage school for tower/defensive attacks; legacy default slash.
@export var damage_type: StringName = &"slash"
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
	elif not BuildGrid.is_exempt(self) and not BuildGrid.is_normalized_footprint(footprint):
		errors.append(
			"footprint must be a multiple of %.1f m tiles for non-wall buildings." % BuildGrid.TILE_SIZE
		)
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
	_validate_passive_income(errors)
	if attack_damage > 0.0 and attack_range <= 0.0:
		errors.append("attack_range must be greater than zero when attack_damage is positive.")
	if tier_level < MIN_TIER_LEVEL or tier_level > MAX_TIER_LEVEL:
		errors.append("tier_level must be between %d and %d." % [MIN_TIER_LEVEL, MAX_TIER_LEVEL])
	elif tier_level > MIN_TIER_LEVEL and buildable:
		errors.append("tier_level > 1 buildings must be upgrade-only (buildable = false).")
	if not String(upgrades_to).strip_edges().is_empty() and upgrades_to == building_id:
		errors.append("upgrades_to must not reference the building itself.")
	var seen_upgrade_options: Dictionary = {}
	for raw_option: StringName in upgrade_options:
		var option: StringName = StringName(String(raw_option).strip_edges())
		if String(option).is_empty():
			errors.append("upgrade_options must not contain empty ids.")
			continue
		if option == building_id:
			errors.append("upgrade_options must not reference the building itself.")
		if seen_upgrade_options.has(option):
			errors.append("upgrade_options contains duplicate id '%s'." % String(option))
		seen_upgrade_options[option] = true
	errors.append_array(BuildingUpgradeRules.validate_overrides(self))
	if is_gate:
		if not blocks_movement:
			errors.append("gates must have blocks_movement = true.")
		if not String(upgrades_to).strip_edges().is_empty() or not upgrade_options.is_empty():
			errors.append("gates must not offer further upgrades.")
		if not is_finite(gate_open_seconds) or gate_open_seconds <= 0.0:
			errors.append("gate_open_seconds must be greater than zero.")
		if not is_finite(gate_close_seconds) or gate_close_seconds <= 0.0:
			errors.append("gate_close_seconds must be greater than zero.")
		if not is_finite(gate_trigger_radius) or gate_trigger_radius <= 0.0:
			errors.append("gate_trigger_radius must be greater than zero.")
	if siege_only_attack and not blocks_movement:
		errors.append("siege_only_attack is only valid for walls and gates.")
	if is_ditch:
		if not blocks_movement:
			errors.append("ditches must have blocks_movement = true.")
		if is_bridge:
			errors.append("a building cannot be both a ditch and a bridge.")
		if is_gate:
			errors.append("a ditch cannot be a gate.")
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
	if not UnitDefinition.VALID_DAMAGE_TYPES.has(damage_type):
		errors.append("damage_type must be one of %s." % str(UnitDefinition.VALID_DAMAGE_TYPES))
	var seen_tags: Dictionary = {}
	for raw_tag: StringName in tags:
		var tag: String = String(raw_tag).strip_edges()
		if tag.is_empty():
			errors.append("tags must not contain empty tags.")
			continue
		if seen_tags.has(tag):
			errors.append("tags contains duplicate tag '%s'." % tag)
		seen_tags[tag] = true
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


## True when this definition is an upgrade-only tier above the base structure.
func is_upgrade_tier() -> bool:
	return tier_level > MIN_TIER_LEVEL


## True when the building authors a positive passive gold/food income rate.
func has_passive_income() -> bool:
	return income_gold_per_second > 0.0 or income_food_per_second > 0.0


## True when the building authors trade-network-gated passive gold income.
func requires_trade_network() -> bool:
	return income_gold_per_second > 0.0 and income_condition_kind == PassiveIncomeRules.KIND_TRADE_NETWORK


## True when the building authors Field-aura-gated passive food income.
func requires_field_aura() -> bool:
	return income_food_per_second > 0.0 and income_condition_kind == PassiveIncomeRules.KIND_FIELD_AURA


func _validate_passive_income(errors: PackedStringArray) -> void:
	if not PassiveIncomeRules.VALID_BUILDING_INCOME_CONDITIONS.has(income_condition_kind):
		errors.append(
			"income_condition_kind '%s' must be one of %s."
			% [String(income_condition_kind), str(PassiveIncomeRules.VALID_BUILDING_INCOME_CONDITIONS)]
		)
	if not is_finite(income_field_aura_radius) or income_field_aura_radius < 0.0 or income_field_aura_radius > 40.0:
		errors.append("income_field_aura_radius must be within [0.0, 40.0].")
	if not is_finite(income_field_bonus_per_extra) or income_field_bonus_per_extra < 0.0 or income_field_bonus_per_extra > 5.0:
		errors.append("income_field_bonus_per_extra must be within [0.0, 5.0].")
	if income_field_max_fields < 0 or income_field_max_fields > 20:
		errors.append("income_field_max_fields must be within [0, 20].")
	var has_gold: bool = income_gold_per_second > 0.0
	var has_food: bool = income_food_per_second > 0.0
	if has_gold and has_food:
		errors.append("a building may author at most one passive income resource (gold or food).")
	if not has_gold and not has_food:
		if income_condition_kind != PassiveIncomeRules.KIND_NONE:
			errors.append("income_condition_kind must be 'none' when no passive income is authored.")
		if not is_equal_approx(income_field_aura_radius, 0.0):
			errors.append("income_field_aura_radius must be zero when no passive income is authored.")
		return
	if income_condition_kind == PassiveIncomeRules.KIND_NONE:
		errors.append(
			"passive income requires an explicit income_condition_kind (field_aura, trade_network or fishing_fleet)."
		)
		return
	if income_condition_kind == PassiveIncomeRules.KIND_FIELD_AURA:
		if not has_food:
			errors.append("field_aura passive income is only valid for food income.")
		if income_field_aura_radius <= 0.0:
			errors.append("income_field_aura_radius must be greater than zero for field_aura income.")
		if income_field_max_fields < 1:
			errors.append("income_field_max_fields must be at least 1 for field_aura income.")
	elif income_condition_kind == PassiveIncomeRules.KIND_TRADE_NETWORK:
		if not has_gold:
			errors.append("trade_network passive income is only valid for gold income.")
	elif income_condition_kind == PassiveIncomeRules.KIND_FISHING_FLEET:
		if not has_food:
			errors.append("fishing_fleet passive income is only valid for food income.")
	if income_condition_kind != PassiveIncomeRules.KIND_FIELD_AURA and not is_equal_approx(income_field_aura_radius, 0.0):
		errors.append("income_field_aura_radius must be zero unless income_condition_kind is field_aura.")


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


## Half-extent of the larger footprint axis, used for range math and broad
## phase checks. Exact placement/collision uses [FootprintCollision].
func get_footprint_radius() -> float:
	return maxf(footprint.x, footprint.y) * 0.5


## Whole tile footprint for tile-grid buildings.
func get_footprint_tiles() -> Vector2i:
	return BuildGrid.get_definition_tiles(self)


## True when this building is free-placed and exempt from the tile grid
## (walls, gates and wooden bridges).
func is_tile_exempt() -> bool:
	return BuildGrid.is_exempt(self)


## Merged in-place upgrade targets in offer order: legacy [member upgrades_to]
## first, then [member upgrade_options] without duplicates.
func get_upgrade_target_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	if not String(upgrades_to).strip_edges().is_empty():
		ids.append(upgrades_to)
	for raw_option: StringName in upgrade_options:
		var option: StringName = StringName(String(raw_option).strip_edges())
		if String(option).is_empty() or ids.has(option):
			continue
		ids.append(option)
	return ids
