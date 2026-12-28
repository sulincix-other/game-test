class_name NetworkHudPassiveBreakdown
extends RefCounted
## Synthesizes a [PassiveIncomeRules] breakdown for the network HUD adapter from
## replicated per-building passive details (authoritative active/rates/field
## count) plus local content definitions. Used by resource tooltips and live
## inspect pages so network matches show the same passive-income contract as
## local matches. Read-only; never simulates economy state.

const TRADE_HUB_IDS: Array[StringName] = PassiveIncomeRules.TRADE_HUB_BUILDING_IDS


static func build(world: Node3D, player_id: int) -> Dictionary:
	var rows: Array[Dictionary] = []
	if world != null and player_id > 0:
		var raw_buildings: Variant = world.call("get_buildings", player_id)
		var buildings: Array = raw_buildings as Array if raw_buildings is Array else []
		var context_counts: Dictionary = _counts(world, player_id, buildings)
		for raw: Variant in buildings:
			var wrapper: NetworkHudEntity = raw as NetworkHudEntity
			if wrapper == null or not is_instance_valid(wrapper) or not wrapper.is_alive():
				continue
			if not wrapper.is_constructed() or not (wrapper.definition is BuildingDefinition):
				continue
			var definition: BuildingDefinition = wrapper.definition as BuildingDefinition
			if definition.income_food_per_second <= 0.0 and definition.income_gold_per_second <= 0.0:
				continue
			var row: Dictionary = _building_row(wrapper, definition, context_counts)
			if not row.is_empty():
				rows.append(row)
	var sorted: Array[Dictionary] = PassiveIncomeRules.sort_breakdown_rows(rows)
	var food_total: float = 0.0
	var gold_total: float = 0.0
	var active_count: int = 0
	var inactive_count: int = 0
	for row: Dictionary in sorted:
		var active: bool = bool(row.get("active", false))
		if active:
			active_count += 1
		else:
			inactive_count += 1
		var effective: float = float(row.get("effective_rate", 0.0))
		var resource_kind: StringName = row.get("resource_kind", &"") as StringName
		if resource_kind == PassiveIncomeRules.RESOURCE_FOOD:
			food_total += effective
		elif resource_kind == PassiveIncomeRules.RESOURCE_GOLD:
			gold_total += effective
	return {
		"player_id": player_id, "rows": sorted,
		"food_per_second": food_total, "gold_per_second": gold_total,
		"trade_gold_per_second": 0.0, "mana_per_second": 0.0,
		"site_wood_per_second": 0.0, "site_gold_per_second": 0.0,
		"site_food_per_second": 0.0,
		"gold_income_multiplier": 1.0, "food_income_multiplier": 1.0,
		"active_source_count": active_count, "inactive_source_count": inactive_count,
	}


static func _counts(world: Node3D, player_id: int, buildings: Array) -> Dictionary:
	var trade_hubs: int = 0
	for raw: Variant in buildings:
		var building: NetworkHudEntity = raw as NetworkHudEntity
		if building == null or not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if TRADE_HUB_IDS.has(building.get_definition_id()):
			trade_hubs += 1
	var cogs: int = 0
	var boats: int = 0
	var raw_units: Variant = world.call("get_units", player_id)
	if raw_units is Array:
		for raw: Variant in raw_units as Array:
			var unit: NetworkHudEntity = raw as NetworkHudEntity
			if unit == null or not is_instance_valid(unit) or not unit.is_alive():
				continue
			if unit.get_definition_id() == &"unit.merchant_cog":
				cogs += 1
			elif unit.get_definition_id() == &"unit.fishing_boat":
				boats += 1
	return {
		"trade_hub_count": trade_hubs, "trader_count": 0, "merchant_cog_count": cogs,
		"fishing_boat_count": boats,
	}


static func _building_row(
	wrapper: NetworkHudEntity, definition: BuildingDefinition, counts: Dictionary
) -> Dictionary:
	var resource_kind: StringName = PassiveIncomeRules.RESOURCE_FOOD \
		if definition.income_food_per_second > 0.0 else PassiveIncomeRules.RESOURCE_GOLD
	var entry: Dictionary = wrapper.entry
	var active: bool = bool(entry.get("passive_active", false))
	var effective: float = float(entry.get("passive_effective_rate", 0.0)) if active else 0.0
	var condition_rate: float = float(entry.get("passive_condition_rate", 0.0)) if active else 0.0
	var field_count: int = int(entry.get("passive_field_count", 0)) if active else 0
	var condition_kind: StringName = definition.income_condition_kind
	var context: Dictionary = {}
	match condition_kind:
		PassiveIncomeRules.KIND_FIELD_AURA:
			context = {
				"field_count": field_count,
				"aura_radius": definition.income_field_aura_radius,
				"bonus_per_extra": definition.income_field_bonus_per_extra,
				"max_fields": definition.income_field_max_fields,
			}
		PassiveIncomeRules.KIND_TRADE_NETWORK:
			context = {
				"trader_count": int(counts.get("trader_count", 0)),
				"merchant_cog_count": int(counts.get("merchant_cog_count", 0)),
			}
		PassiveIncomeRules.KIND_TRADE_HUB:
			context = {"trade_hub_count": int(counts.get("trade_hub_count", 0))}
		PassiveIncomeRules.KIND_FISHING_FLEET:
			context = {"fishing_boat_count": int(counts.get("fishing_boat_count", 0))}
	var computed: Dictionary = PassiveIncomeRules.compute_building_income(definition, resource_kind, context)
	var base_rate: float = float(computed.get("base_rate", 0.0))
	var computed_active: bool = bool(computed.get("active", false))
	computed["active"] = active
	computed["condition_rate"] = condition_rate
	computed["effective_rate"] = effective
	computed["field_count"] = field_count
	if base_rate > 0.0:
		computed["multiplier"] = condition_rate / base_rate
	var max_fields: int = int(computed.get("max_fields", 0))
	computed["counted_fields"] = mini(field_count, max_fields) if max_fields > 0 else 0
	if active and not computed_active:
		computed["reason"] = PassiveIncomeRules.REASON_OK
		computed["message"] = "Active."
	elif not active and computed_active:
		computed["reason"] = PassiveIncomeRules.REASON_NO_CONDITION
		computed["message"] = "Inactive — condition not met."
	var player_multiplier: float = 1.0
	if condition_rate > 0.0:
		player_multiplier = effective / condition_rate
	elif active:
		player_multiplier = float(computed.get("player_multiplier", 1.0))
	var condition_text: String = str(computed.get("condition_text", ""))
	if condition_text.is_empty():
		condition_text = PassiveIncomeRules.describe_condition(condition_kind, {
			"aura_radius": definition.income_field_aura_radius,
			"bonus_per_extra": definition.income_field_bonus_per_extra,
			"max_fields": definition.income_field_max_fields,
		})
	return {
		"source_kind": PassiveIncomeRules.SOURCE_KIND_BUILDING,
		"entity_id": wrapper.entity_id,
		"source_id": definition.building_id,
		"name": definition.display_name,
		"resource_kind": resource_kind,
		"base_rate": base_rate,
		"condition_rate": condition_rate,
		"effective_rate": effective,
		"multiplier": float(computed.get("multiplier", 0.0)),
		"player_multiplier": player_multiplier,
		"active": active,
		"reason": computed.get("reason", PassiveIncomeRules.REASON_UNKNOWN_CONDITION) as StringName,
		"condition_kind": computed.get("condition_kind", condition_kind) as StringName,
		"condition_text": condition_text,
		"message": str(computed.get("message", "")),
		"field_count": field_count,
		"counted_fields": int(computed.get("counted_fields", 0)),
		"max_fields": max_fields,
		"aura_radius": float(computed.get("aura_radius", 0.0)),
		"field_bonus_per_extra": float(computed.get("field_bonus_per_extra", 0.0)),
	}
