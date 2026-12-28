class_name UnitDefinition
extends ContentResource
## Authored, immutable-during-match definition of a trainable skirmish unit.

const VALID_ROLES: Array[StringName] = [
	&"worker", &"infantry", &"ranged", &"cavalry", &"siege", &"support", &"naval",
]
const VALID_MOVEMENT_DOMAINS: Array[StringName] = [&"land", &"naval"]
const VALID_DAMAGE_TYPES: Array[StringName] = [
	&"pierce", &"slash", &"blunt", &"siege", &"magic", &"fire",
]
const VALID_ARMOR_TYPES: Array[StringName] = [
	&"light", &"medium", &"heavy", &"fortified", &"ethereal",
]
const VALID_FORMATIONS: Array[StringName] = [&"line", &"column", &"wedge", &"shield_wall", &"loose"]
const TAG_BONUS_MIN: float = 0.1
const TAG_BONUS_MAX: float = 10.0
const TRANSPORT_CAPACITY_MIN: int = 0
const TRANSPORT_CAPACITY_MAX: int = 20

@export var unit_id: StringName = &""
@export var display_name: String = ""
@export var role: StringName = &"infantry"
@export var model_key: StringName = &""
@export_range(1.0, 10000.0, 1.0) var max_health: float = 60.0
@export_range(0.1, 30.0, 0.1) var move_speed: float = 4.5
@export_range(0.0, 1000.0, 1.0) var attack_damage: float = 10.0
@export_range(0.1, 30.0, 0.1) var attack_range: float = 1.6
@export_range(0.1, 10.0, 0.05) var attack_interval: float = 1.2
## Radius (metres, XZ plane) in which this unit reveals fog and spots auto-attack targets.
@export_range(0.0, 60.0, 0.1) var vision_range: float = 9.0
@export_range(0.0, 20.0, 0.05) var gather_rate: float = 0.0
@export_range(0, 500, 1) var carry_capacity: int = 0
@export_range(0.0, 20.0, 0.05) var build_power: float = 0.0
@export_range(0, 10000, 1) var wood_cost: int = 0
@export_range(0, 10000, 1) var stone_cost: int = 0
@export_range(0, 10000, 1) var gold_cost: int = 0
@export_range(0, 10000, 1) var food_cost: int = 0
@export_range(0, 10000, 1) var iron_cost: int = 0
@export_range(0, 10000, 1) var mana_cost: int = 0
@export_range(0.1, 600.0, 0.1) var train_time_seconds: float = 10.0
@export_range(0, 100, 1) var population_cost: int = 1
## &"land" (default) or &"naval" (ships; restricted to lake water).
@export var movement_domain: StringName = &"land"
## Damage multiplier applied when this unit attacks a naval target (ram ship 1.5).
@export_range(1.0, 10.0, 0.05) var damage_multiplier_vs_naval: float = 1.0
## Combat damage school; legacy default slash keeps existing numbers unchanged.
@export var damage_type: StringName = &"slash"
## Armor class targeted by the damage matrix; legacy default light = 1.0 vs slash.
@export var armor_type: StringName = &"light"
## Defender tag (String/StringName) -> outgoing damage multiplier (empty = none).
@export var bonus_damage_by_tag: Dictionary = {}
## Active/aura ability ids granted by this unit (resolved against ability data).
@export var ability_ids: Array[StringName] = []
## Preferred group formation for movement orders.
@export var preferred_formation: StringName = &"line"
## Conversion ability profile (Priest). Defaults leave existing units unchanged.
@export var can_convert: bool = false
@export var conversion_range: float = 7.0
@export var conversion_channel_seconds: float = 2.5
@export var conversion_cooldown_seconds: float = 16.0
@export var conversion_duration_seconds: float = 30.0
@export var conversion_interrupt_cooldown_seconds: float = 3.0
## Passive trade gold per second granted while this unit stays alive (Merchant Cog 0.35).
@export_range(0.0, 100.0, 0.05) var trade_gold_per_second: float = 0.0
## Condition required before passive trade gold is paid (PassiveIncomeRules):
## none (no trade income) or trade_hub (own completed Market/Bazaar/Caravanserai).
## Positive trade_gold_per_second requires trade_hub.
@export var trade_income_condition: StringName = &"none"
## Base number of land units this ship can transport (0 = not a transport ship;
## legacy ships without an authored value fall back to TransportRules' legacy 4).
@export_range(0, 20, 1) var transport_capacity: int = 0


func get_resource_id() -> StringName:
	return unit_id


func get_content_kind() -> StringName:
	return &"unit"


## Returns human-readable validation errors. Empty means the definition is safe to use.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(unit_id).strip_edges().is_empty():
		errors.append("unit_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if not VALID_ROLES.has(role):
		errors.append("role must be one of %s." % str(VALID_ROLES))
	if not VALID_MOVEMENT_DOMAINS.has(movement_domain):
		errors.append("movement_domain must be one of %s." % str(VALID_MOVEMENT_DOMAINS))
	if not VALID_DAMAGE_TYPES.has(damage_type):
		errors.append("damage_type must be one of %s." % str(VALID_DAMAGE_TYPES))
	if not VALID_ARMOR_TYPES.has(armor_type):
		errors.append("armor_type must be one of %s." % str(VALID_ARMOR_TYPES))
	if not VALID_FORMATIONS.has(preferred_formation):
		errors.append("preferred_formation must be one of %s." % str(VALID_FORMATIONS))
	if damage_multiplier_vs_naval < 1.0:
		errors.append("damage_multiplier_vs_naval must be at least 1.0.")
	if String(model_key).strip_edges().is_empty():
		errors.append("model_key must not be empty.")
	if max_health <= 0.0:
		errors.append("max_health must be greater than zero.")
	if move_speed <= 0.0:
		errors.append("move_speed must be greater than zero.")
	if attack_damage < 0.0:
		errors.append("attack_damage must not be negative.")
	if attack_range <= 0.0:
		errors.append("attack_range must be greater than zero.")
	if attack_interval <= 0.0:
		errors.append("attack_interval must be greater than zero.")
	if not is_finite(vision_range) or vision_range <= 0.0:
		errors.append("vision_range must be greater than zero.")
	if gather_rate < 0.0:
		errors.append("gather_rate must not be negative.")
	if carry_capacity < 0:
		errors.append("carry_capacity must not be negative.")
	if build_power < 0.0:
		errors.append("build_power must not be negative.")
	if wood_cost < 0 or stone_cost < 0 or gold_cost < 0 or food_cost < 0 or iron_cost < 0 or mana_cost < 0:
		errors.append("resource costs must not be negative.")
	if train_time_seconds <= 0.0:
		errors.append("train_time_seconds must be greater than zero.")
	if population_cost < 0:
		errors.append("population_cost must not be negative.")
	_validate_tag_bonuses(errors)
	_validate_tags(errors)
	_validate_conversion_profile(errors)
	_validate_trade_income(errors)
	_validate_transport_capacity(errors)
	_validate_id_list("ability_ids", ability_ids, errors)
	if role == &"worker":
		if gather_rate <= 0.0:
			errors.append("worker gather_rate must be greater than zero.")
		if carry_capacity <= 0:
			errors.append("worker carry_capacity must be greater than zero.")
		# Naval workers (fishing boats) cannot construct, so build_power 0 is valid.
		if build_power <= 0.0 and movement_domain != &"naval":
			errors.append("worker build_power must be greater than zero.")
	return errors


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


func is_worker() -> bool:
	return role == &"worker"


## True for ships (movement_domain == &"naval").
func is_naval() -> bool:
	return movement_domain == &"naval"


## Outgoing damage multiplier against a defender carrying [param tags].
## Legacy default (empty bonus table) always returns 1.0.
func get_tag_damage_multiplier(defender_tags: Array[StringName]) -> float:
	if bonus_damage_by_tag.is_empty() or defender_tags.is_empty():
		return 1.0
	var multiplier: float = 1.0
	for raw_key: Variant in bonus_damage_by_tag.keys():
		var tag: StringName = StringName(String(raw_key))
		if not defender_tags.has(tag):
			continue
		var value: Variant = bonus_damage_by_tag[raw_key]
		if value is int or value is float:
			var number: float = float(value)
			if is_finite(number) and number > 0.0:
				multiplier *= number
	return multiplier


func _validate_conversion_profile(errors: PackedStringArray) -> void:
	if conversion_range < 0.0:
		errors.append("conversion_range must not be negative.")
	if conversion_channel_seconds < 0.0:
		errors.append("conversion_channel_seconds must not be negative.")
	if conversion_cooldown_seconds < 0.0:
		errors.append("conversion_cooldown_seconds must not be negative.")
	if conversion_duration_seconds < 0.0:
		errors.append("conversion_duration_seconds must not be negative.")
	if conversion_interrupt_cooldown_seconds < 0.0:
		errors.append("conversion_interrupt_cooldown_seconds must not be negative.")
	if not can_convert:
		return
	if conversion_range < 1.0:
		errors.append("conversion_range must be at least 1.0 when can_convert is true.")
	if conversion_channel_seconds <= 0.0:
		errors.append("conversion_channel_seconds must be greater than zero when can_convert is true.")
	if conversion_duration_seconds <= 0.0:
		errors.append("conversion_duration_seconds must be greater than zero when can_convert is true.")


func _validate_trade_income(errors: PackedStringArray) -> void:
	if not is_finite(trade_gold_per_second) or trade_gold_per_second < 0.0 or trade_gold_per_second > 100.0:
		errors.append("trade_gold_per_second must be within [0.0, 100.0].")
	if not PassiveIncomeRules.VALID_UNIT_TRADE_CONDITIONS.has(trade_income_condition):
		errors.append(
			"trade_income_condition '%s' must be one of %s."
			% [String(trade_income_condition), str(PassiveIncomeRules.VALID_UNIT_TRADE_CONDITIONS)]
		)
	elif trade_gold_per_second > 0.0 and trade_income_condition == PassiveIncomeRules.KIND_NONE:
		errors.append("trade_gold_per_second requires trade_income_condition = trade_hub.")
	elif trade_gold_per_second <= 0.0 and trade_income_condition != PassiveIncomeRules.KIND_NONE:
		errors.append("trade_income_condition must be 'none' when trade_gold_per_second is zero.")


## True when this unit authors a positive passive trade gold rate.
func has_trade_income() -> bool:
	return is_finite(trade_gold_per_second) and trade_gold_per_second > 0.0


func _validate_transport_capacity(errors: PackedStringArray) -> void:
	if transport_capacity < TRANSPORT_CAPACITY_MIN or transport_capacity > TRANSPORT_CAPACITY_MAX:
		errors.append("transport_capacity must be within [%d, %d]." % [
			TRANSPORT_CAPACITY_MIN, TRANSPORT_CAPACITY_MAX,
		])
	elif transport_capacity > 0 and movement_domain != &"naval":
		errors.append("transport_capacity must be zero for non-naval units.")


## True when this ship is an authored troop transport (naval + capacity > 0).
func is_transport() -> bool:
	return is_naval() and transport_capacity > 0


func _validate_tag_bonuses(errors: PackedStringArray) -> void:
	for raw_key: Variant in bonus_damage_by_tag.keys():
		var key_type: int = typeof(raw_key)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			errors.append("bonus_damage_by_tag keys must be Strings.")
			continue
		if String(raw_key).strip_edges().is_empty():
			errors.append("bonus_damage_by_tag must not contain empty tags.")
			continue
		var value: Variant = bonus_damage_by_tag[raw_key]
		if not (value is int or value is float):
			errors.append("bonus_damage_by_tag['%s'] must be numeric." % String(raw_key))
			continue
		var number: float = float(value)
		if not is_finite(number) or number < TAG_BONUS_MIN or number > TAG_BONUS_MAX:
			errors.append("bonus_damage_by_tag['%s'] must be within [%.2f, %.2f]." % [
				String(raw_key), TAG_BONUS_MIN, TAG_BONUS_MAX,
			])


func _validate_tags(errors: PackedStringArray) -> void:
	var seen: Dictionary = {}
	for raw_tag: StringName in tags:
		var tag: String = String(raw_tag).strip_edges()
		if tag.is_empty():
			errors.append("tags must not contain empty tags.")
			continue
		if seen.has(tag):
			errors.append("tags contains duplicate tag '%s'." % tag)
		seen[tag] = true


func _validate_id_list(label: String, ids: Array[StringName], errors: PackedStringArray) -> void:
	var seen: Dictionary = {}
	for raw_id: StringName in ids:
		if String(raw_id).strip_edges().is_empty():
			errors.append("%s must not contain empty ids." % label)
			continue
		if seen.has(raw_id):
			errors.append("%s contains duplicate id '%s'." % [label, String(raw_id)])
		seen[raw_id] = true
