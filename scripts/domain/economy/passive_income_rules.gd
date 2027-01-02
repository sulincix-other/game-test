class_name PassiveIncomeRules
extends RefCounted
## Pure, deterministic rules for conditional passive resource income.
##
## Every passive resource source has an explicit, enforced condition. This class
## owns the condition vocabulary, evaluation, Field aura scaling, rate math,
## breakdown rows/totals and presentation copy. It never touches scene nodes or
## SkirmishWorld: callers pass plain snapshot dictionaries (or authored domain
## definitions) and receive plain dictionaries back.
##
## Condition kinds:
## - field_aura: own completed living Fields within the aura radius scale food
##   income (0 fields -> inactive; 1 field -> base; +bonus per extra field up to
##   the cap). One Field may support several buildings with overlapping auras.
## - trade_network: at least one own living Trader-specialized worker or own
##   living Merchant Cog.
## - trade_hub: at least one own completed living Market, Bazaar or Caravanserai.
## - fishing_fleet: at least one own living Fishing Boat.
## - site_owned: territory site owned by the player's team, owning team alive
##   and the site not contested.
## - hero_relic: living hero carries the relic (relics drop when the hero dies).
## - always: internal/test-only; never valid for authored passive content.

enum Condition {
	ALWAYS,
	FIELD_AURA,
	TRADE_NETWORK,
	TRADE_HUB,
	FISHING_FLEET,
	SITE_OWNED,
	HERO_RELIC,
}

const KIND_NONE: StringName = &"none"
const KIND_ALWAYS: StringName = &"always"
const KIND_FIELD_AURA: StringName = &"field_aura"
const KIND_TRADE_NETWORK: StringName = &"trade_network"
const KIND_TRADE_HUB: StringName = &"trade_hub"
const KIND_FISHING_FLEET: StringName = &"fishing_fleet"
const KIND_SITE_OWNED: StringName = &"site_owned"
const KIND_HERO_RELIC: StringName = &"hero_relic"

const RESOURCE_WOOD: StringName = &"wood"
const RESOURCE_GOLD: StringName = &"gold"
const RESOURCE_FOOD: StringName = &"food"
const RESOURCE_MANA: StringName = &"mana"

const REASON_OK: StringName = &"ok"
const REASON_NO_INCOME: StringName = &"no_income"
const REASON_NO_CONDITION: StringName = &"no_condition"
const REASON_UNKNOWN_CONDITION: StringName = &"unknown_condition"
const REASON_NO_FIELD_IN_AURA: StringName = &"no_field_in_aura"
const REASON_FIELD_AURA_DISABLED: StringName = &"field_aura_disabled"
const REASON_NO_TRADE_NETWORK: StringName = &"no_trade_network"
const REASON_NO_TRADE_HUB: StringName = &"no_trade_hub"
const REASON_NO_FISHING_BOAT: StringName = &"no_fishing_boat"
const REASON_SITE_NOT_OWNED: StringName = &"site_not_owned"
const REASON_SITE_CONTESTED: StringName = &"site_contested"
const REASON_SITE_OWNER_ELIMINATED: StringName = &"site_owner_eliminated"
const REASON_HERO_NOT_ALIVE: StringName = &"hero_not_alive"
const REASON_RELIC_NOT_EQUIPPED: StringName = &"relic_not_equipped"

const FIELD_BUILDING_ID: StringName = &"building.field"
const TRADER_SPEC_ID: StringName = &"worker.trader"
const MERCHANT_COG_ID: StringName = &"unit.merchant_cog"
const FISHING_BOAT_ID: StringName = &"unit.fishing_boat"
const TRADE_HUB_BUILDING_IDS: Array[StringName] = [
	&"building.market", &"building.bazaar", &"building.caravanserai",
]

## Authored condition kinds accepted on BuildingDefinition passive income.
const VALID_BUILDING_INCOME_CONDITIONS: Array[StringName] = [
	KIND_NONE, KIND_FIELD_AURA, KIND_TRADE_NETWORK, KIND_FISHING_FLEET,
]
## Authored condition kinds accepted on UnitDefinition passive trade gold.
const VALID_UNIT_TRADE_CONDITIONS: Array[StringName] = [KIND_NONE, KIND_TRADE_HUB]
const VALID_CONDITION_KINDS: Array[StringName] = [
	KIND_NONE, KIND_ALWAYS, KIND_FIELD_AURA, KIND_TRADE_NETWORK, KIND_TRADE_HUB,
	KIND_FISHING_FLEET, KIND_SITE_OWNED, KIND_HERO_RELIC,
]

const DEFAULT_FIELD_AURA_RADIUS: float = 8.0
const DEFAULT_FIELD_BONUS_PER_EXTRA: float = 0.5
const DEFAULT_FIELD_MAX_FIELDS: int = 4

const SOURCE_KIND_BUILDING: StringName = &"building"
const SOURCE_KIND_UNIT: StringName = &"unit"
const SOURCE_KIND_RELIC: StringName = &"relic"
const SOURCE_KIND_SITE: StringName = &"site"
const SOURCE_KIND_ORDER: Array[StringName] = [
	SOURCE_KIND_BUILDING, SOURCE_KIND_UNIT, SOURCE_KIND_RELIC, SOURCE_KIND_SITE,
]
const RESOURCE_KIND_ORDER: Array[StringName] = [
	RESOURCE_FOOD, RESOURCE_GOLD, RESOURCE_WOOD, RESOURCE_MANA,
]

## Maps a condition kind StringName onto [enum Condition] (-1 when unknown).
static func condition_from_kind(kind: StringName) -> int:
	match kind:
		KIND_ALWAYS:
			return Condition.ALWAYS
		KIND_FIELD_AURA:
			return Condition.FIELD_AURA
		KIND_TRADE_NETWORK:
			return Condition.TRADE_NETWORK
		KIND_TRADE_HUB:
			return Condition.TRADE_HUB
		KIND_FISHING_FLEET:
			return Condition.FISHING_FLEET
		KIND_SITE_OWNED:
			return Condition.SITE_OWNED
		KIND_HERO_RELIC:
			return Condition.HERO_RELIC
		_:
			return -1

## Maps an [enum Condition] value onto its StringName ("" when unknown).
static func kind_from_condition(condition: int) -> StringName:
	match condition:
		Condition.ALWAYS:
			return KIND_ALWAYS
		Condition.FIELD_AURA:
			return KIND_FIELD_AURA
		Condition.TRADE_NETWORK:
			return KIND_TRADE_NETWORK
		Condition.TRADE_HUB:
			return KIND_TRADE_HUB
		Condition.FISHING_FLEET:
			return KIND_FISHING_FLEET
		Condition.SITE_OWNED:
			return KIND_SITE_OWNED
		Condition.HERO_RELIC:
			return KIND_HERO_RELIC
		_:
			return &""

## Evaluates one condition against plain context keys. Result:
## {active: bool, reason: StringName, condition_kind: StringName, message: String}.
static func evaluate_condition(condition_kind: StringName, context: Dictionary = {}) -> Dictionary:
	match condition_kind:
		KIND_ALWAYS:
			return _verdict(true, REASON_OK, condition_kind, "Always active.")
		KIND_FIELD_AURA:
			return _evaluate_field_aura(context)
		KIND_TRADE_NETWORK:
			return _evaluate_trade_network(context)
		KIND_TRADE_HUB:
			return _evaluate_trade_hub(context)
		KIND_FISHING_FLEET:
			return _evaluate_fishing_fleet(context)
		KIND_SITE_OWNED:
			return _evaluate_site_owned(context)
		KIND_HERO_RELIC:
			return _evaluate_hero_relic(context)
		KIND_NONE:
			return _verdict(
				false, REASON_NO_CONDITION, KIND_NONE,
				"Inactive — no condition authored; not a passive income source."
			)
		_:
			return _verdict(
				false, REASON_UNKNOWN_CONDITION, condition_kind,
				"Inactive — unknown passive income condition '%s'." % String(condition_kind)
			)

## Team/site helper shared by TerritoryService: owned site income requires a
## valid owning team, an alive team and an uncontested site.
static func is_site_income_active(owner_team: int, owner_team_alive: bool, contested: bool) -> bool:
	return owner_team > 0 and owner_team_alive and not contested

## Computes base -> condition-scaled rate for one source (player multipliers are
## applied later by [method build_player_breakdown]). Field aura scaling:
## 0 fields = 0, 1 field = base, N fields = base * (1 + bonus * (min(N, max) - 1)).
static func compute_rate(base_rate: float, condition_kind: StringName, context: Dictionary = {}) -> Dictionary:
	var clean_base: float = base_rate if is_finite(base_rate) and base_rate > 0.0 else 0.0
	var aura_radius: float = _sanitize_radius(context.get("aura_radius", DEFAULT_FIELD_AURA_RADIUS))
	var max_fields: int = _sanitize_max_fields(context.get("max_fields", DEFAULT_FIELD_MAX_FIELDS))
	var bonus_per_extra: float = _sanitize_bonus(
		context.get("bonus_per_extra", DEFAULT_FIELD_BONUS_PER_EXTRA)
	)
	var field_count: int = 0
	var counted_fields: int = 0
	var condition_multiplier: float = 0.0
	var active: bool = false
	var reason: StringName = REASON_NO_INCOME
	var message: String = "No authored passive income."
	if clean_base > 0.0:
		if condition_kind == KIND_FIELD_AURA:
			field_count = maxi(int(context.get("field_count", 0)), 0)
			var aura_context: Dictionary = context.duplicate()
			aura_context["aura_radius"] = aura_radius
			aura_context["max_fields"] = max_fields
			var verdict: Dictionary = _evaluate_field_aura(aura_context)
			active = bool(verdict["active"])
			reason = verdict["reason"] as StringName
			message = str(verdict["message"])
			if active:
				counted_fields = mini(field_count, max_fields)
				condition_multiplier = 1.0 + bonus_per_extra * float(counted_fields - 1)
				if field_count > max_fields:
					message += " Counted %d (cap %d) → ×%s." % [
						counted_fields, max_fields, format_multiplier(condition_multiplier),
					]
				else:
					message += " → ×%s." % format_multiplier(condition_multiplier)
		else:
			var verdict: Dictionary = evaluate_condition(condition_kind, context)
			active = bool(verdict["active"])
			reason = verdict["reason"] as StringName
			message = str(verdict["message"])
			condition_multiplier = 1.0 if active else 0.0
	var condition_rate: float = clean_base * condition_multiplier
	var is_field_aura: bool = condition_kind == KIND_FIELD_AURA
	return {
		"base_rate": clean_base,
		"condition_rate": condition_rate,
		"effective_rate": condition_rate,
		"multiplier": condition_multiplier,
		"player_multiplier": 1.0,
		"active": active,
		"reason": reason,
		"condition_kind": condition_kind,
		"message": message,
		"field_count": field_count,
		"counted_fields": counted_fields,
		"max_fields": max_fields if is_field_aura else 0,
		"aura_radius": aura_radius if is_field_aura else 0.0,
		"field_bonus_per_extra": bonus_per_extra if is_field_aura else 0.0,
	}

## Rate for one authored building passive income resource ("food" or "gold").
## Fails closed (inactive, reason no_condition) when positive income lacks a
## valid authored condition.
static func compute_building_income(
	definition: BuildingDefinition, resource_kind: StringName, context: Dictionary = {}
) -> Dictionary:
	if definition == null:
		return compute_rate(0.0, KIND_NONE, context)
	var base_rate: float = 0.0
	if resource_kind == RESOURCE_FOOD:
		base_rate = definition.income_food_per_second
	elif resource_kind == RESOURCE_GOLD:
		base_rate = definition.income_gold_per_second
	else:
		return compute_rate(0.0, KIND_NONE, context)
	var condition_kind: StringName = definition.income_condition_kind
	if not VALID_BUILDING_INCOME_CONDITIONS.has(condition_kind):
		condition_kind = KIND_NONE
	if condition_kind == KIND_NONE and base_rate > 0.0:
		var failed: Dictionary = compute_rate(base_rate, KIND_NONE, context)
		failed["reason"] = REASON_NO_CONDITION
		failed["message"] = "Inactive — passive income has no valid authored condition."
		return failed
	var merged: Dictionary = context.duplicate()
	if condition_kind == KIND_FIELD_AURA:
		merged["aura_radius"] = definition.income_field_aura_radius
		merged["bonus_per_extra"] = definition.income_field_bonus_per_extra
		merged["max_fields"] = definition.income_field_max_fields
	return compute_rate(base_rate, condition_kind, merged)

## Rate for one authored unit passive trade gold source. Fails closed when
## positive trade gold lacks a valid authored condition.
static func compute_unit_trade_income(definition: UnitDefinition, context: Dictionary = {}) -> Dictionary:
	if definition == null:
		return compute_rate(0.0, KIND_NONE, context)
	var base_rate: float = 0.0
	if is_finite(definition.trade_gold_per_second) and definition.trade_gold_per_second > 0.0:
		base_rate = definition.trade_gold_per_second
	var condition_kind: StringName = definition.trade_income_condition
	if not VALID_UNIT_TRADE_CONDITIONS.has(condition_kind):
		condition_kind = KIND_NONE
	if condition_kind == KIND_NONE and base_rate > 0.0:
		var failed: Dictionary = compute_rate(base_rate, KIND_NONE, context)
		failed["reason"] = REASON_NO_CONDITION
		failed["message"] = "Inactive — trade gold has no valid authored condition."
		return failed
	return compute_rate(base_rate, condition_kind, context)

## Counts own completed living Field snapshots within [param aura_radius] (XZ,
## inclusive) of [param building_position]. Each snapshot dictionary accepts
## owner_id/owner_player_id, position: Vector2, constructed, alive, and
## source_id/building_id/definition/is_field to identify a Field.
static func count_aura_fields(
	building_owner_id: int, building_position: Vector2, aura_radius: float, fields: Array
) -> int:
	if building_owner_id <= 0 or not is_finite(aura_radius) or aura_radius <= 0.0:
		return 0
	var radius_sq: float = aura_radius * aura_radius
	var count: int = 0
	for raw_field: Variant in fields:
		if not (raw_field is Dictionary):
			continue
		var field: Dictionary = raw_field as Dictionary
		if not bool(field.get("alive", true)) or not bool(field.get("constructed", true)):
			continue
		if _entry_owner_id(field) != building_owner_id:
			continue
		if not _entry_is_field(field):
			continue
		var pos: Variant = field.get("position", Vector2.ZERO)
		if not (pos is Vector2):
			continue
		var offset: Vector2 = (pos as Vector2) - building_position
		if offset.length_squared() <= radius_sq:
			count += 1
	return count

## Summarizes own units for condition contexts:
## {trader_count, merchant_cog_count, fishing_boat_count, trade_network_count}.
static func summarize_units(units: Array, player_id: int) -> Dictionary:
	var trader_count: int = 0
	var cog_count: int = 0
	var boat_count: int = 0
	for raw_unit: Variant in units:
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit as Dictionary
		if _entry_owner_id(unit) != player_id or not bool(unit.get("alive", true)):
			continue
		var spec_id: StringName = _entry_spec_id(unit)
		if spec_id == TRADER_SPEC_ID:
			trader_count += 1
		var unit_id: StringName = _entry_source_id(unit)
		if unit_id == MERCHANT_COG_ID:
			cog_count += 1
		elif unit_id == FISHING_BOAT_ID:
			boat_count += 1
	return {
		"trader_count": trader_count,
		"merchant_cog_count": cog_count,
		"fishing_boat_count": boat_count,
		"trade_network_count": trader_count + cog_count,
	}

## Counts own completed living trade hub buildings (Market/Bazaar/Caravanserai).
static func count_trade_hubs(buildings: Array, player_id: int) -> int:
	var hubs: int = 0
	for raw_building: Variant in buildings:
		if not (raw_building is Dictionary):
			continue
		var entry: Dictionary = raw_building as Dictionary
		if _entry_owner_id(entry) != player_id:
			continue
		if not bool(entry.get("alive", true)) or not bool(entry.get("constructed", true)):
			continue
		if TRADE_HUB_BUILDING_IDS.has(_entry_source_id(entry)):
			hubs += 1
	return hubs

## Human-readable condition sentence for authored/UI copy.
static func describe_condition(condition_kind: StringName, context: Dictionary = {}) -> String:
	match condition_kind:
		KIND_FIELD_AURA:
			var radius: float = _sanitize_radius(
				context.get("aura_radius", DEFAULT_FIELD_AURA_RADIUS)
			)
			var bonus: float = _sanitize_bonus(
				context.get("bonus_per_extra", DEFAULT_FIELD_BONUS_PER_EXTRA)
			)
			var cap: int = _sanitize_max_fields(
				context.get("max_fields", DEFAULT_FIELD_MAX_FIELDS)
			)
			return (
				"Needs at least 1 own completed Field within %s m; each extra Field up to %d adds +%d%% (max ×%s)."
				% [format_number(radius), cap, roundi(bonus * 100.0), format_multiplier(1.0 + bonus * float(cap - 1))]
			)
		KIND_TRADE_NETWORK:
			return "Needs an active trade network: at least 1 own living Trader worker or living Merchant Cog."
		KIND_TRADE_HUB:
			return "Needs at least 1 own completed Market, Bazaar or Caravanserai."
		KIND_FISHING_FLEET:
			return "Needs at least 1 own living Fishing Boat."
		KIND_SITE_OWNED:
			return "Pays only while the site is owned by your team, your team is alive and the site is not contested."
		KIND_HERO_RELIC:
			return "Works only while a living hero carries the relic."
		KIND_ALWAYS:
			return "Always active (internal only)."
		_:
			return "No passive income condition."

## Human-readable reason for an inactive source.
static func describe_reason(reason: StringName) -> String:
	match reason:
		REASON_OK:
			return "Active"
		REASON_NO_INCOME:
			return "No passive income authored"
		REASON_NO_CONDITION:
			return "No valid passive income condition authored"
		REASON_UNKNOWN_CONDITION:
			return "Unknown condition"
		REASON_NO_FIELD_IN_AURA:
			return "No own completed Field within aura"
		REASON_FIELD_AURA_DISABLED:
			return "Field aura radius not configured"
		REASON_NO_TRADE_NETWORK:
			return "No living Trader worker or Merchant Cog"
		REASON_NO_TRADE_HUB:
			return "No completed Market, Bazaar or Caravanserai"
		REASON_NO_FISHING_BOAT:
			return "No living Fishing Boat"
		REASON_SITE_NOT_OWNED:
			return "Site not owned by your team"
		REASON_SITE_CONTESTED:
			return "Site is contested"
		REASON_SITE_OWNER_ELIMINATED:
			return "Owning team is eliminated"
		REASON_HERO_NOT_ALIVE:
			return "No living hero carries the relic"
		REASON_RELIC_NOT_EQUIPPED:
			return "Relic is not equipped"
		_:
			return String(reason)

## "+0.35 food /s · Active" or "0 food /s · Inactive — No own completed Field within aura".
static func format_rate_line(resource_kind: StringName, result: Dictionary) -> String:
	var active: bool = bool(result.get("active", false))
	var effective: float = float(result.get("effective_rate", 0.0))
	var label: String = format_resource_kind(resource_kind)
	if active:
		return "+%s %s /s · %s" % [
			format_number(effective), label, str(result.get("message", describe_reason(REASON_OK))),
		]
	var prefix: String = "0 %s /s" % label
	var detail: String = str(result.get("message", "")).strip_edges()
	if detail.is_empty():
		detail = "Inactive — %s" % describe_reason(result.get("reason", REASON_UNKNOWN_CONDITION) as StringName)
	return "%s · %s" % [prefix, detail]

## Multi-line inspect/HUD text: condition sentence + current status.
static func format_inspect_lines(condition_kind: StringName, result: Dictionary, context: Dictionary = {}) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(describe_condition(condition_kind, context))
	var status_text: String = "Inactive — %s" % describe_reason(
		result.get("reason", REASON_UNKNOWN_CONDITION) as StringName
	)
	if bool(result.get("active", false)):
		status_text = "Active"
		if condition_kind == KIND_FIELD_AURA:
			status_text += ": %d Field%s in %s m (" % [
				int(result.get("field_count", 0)),
				"" if int(result.get("field_count", 0)) == 1 else "s",
				format_number(float(result.get("aura_radius", DEFAULT_FIELD_AURA_RADIUS))),
			]
			status_text += "×%s)" % format_multiplier(float(result.get("multiplier", 1.0)))
	lines.append(status_text)
	return "\n".join(lines)

static func format_resource_kind(resource_kind: StringName) -> String:
	match resource_kind:
		RESOURCE_WOOD:
			return "wood"
		RESOURCE_GOLD:
			return "gold"
		RESOURCE_FOOD:
			return "food"
		RESOURCE_MANA:
			return "mana"
		_:
			return String(resource_kind)

static func format_number(value: float) -> String:
	if not is_finite(value):
		return "0"
	if is_equal_approx(value, roundf(value)):
		return "%d" % roundi(value)
	return String.num(value, 4).rstrip("0").rstrip(".")

static func format_multiplier(value: float) -> String:
	if not is_finite(value):
		return "1.00"
	return "%.2f" % value

## Builds the authoritative passive-income breakdown for one player from plain
## snapshot arrays. All rows are returned in deterministic sorted order and the
## per-resource totals equal the sum of their active rows' effective rates.
##
## Snapshot entry contracts:
## - buildings: {entity_id, owner_id, position: Vector2, constructed, alive,
##   definition: BuildingDefinition}
## - units: {entity_id, owner_id, alive, definition: UnitDefinition,
##   specialization_id: StringName}
## - hero: {alive: bool, equipped_relic_ids: Array}
## - sites: {site_id, name, owner_team, player_team, owner_team_alive,
##   contested, income: Dictionary, interval_seconds: float}
## - relic_specs: {relic_id, display_name, resource_kind, base_rate,
##   modifier_bonus, bonus_key}
## - multipliers: {gold_income_multiplier, food_income_multiplier}
static func build_player_breakdown(
	player_id: int,
	buildings: Array,
	units: Array,
	hero: Dictionary = {},
	sites: Array = [],
	relic_specs: Array = [],
	multipliers: Dictionary = {}
) -> Dictionary:
	var gold_mult: float = _sanitize_multiplier(multipliers.get("gold_income_multiplier", 1.0))
	var food_mult: float = _sanitize_multiplier(multipliers.get("food_income_multiplier", 1.0))

	var own_fields: Array = []
	var own_income_buildings: Array[Dictionary] = []
	for raw_building: Variant in buildings:
		if not (raw_building is Dictionary):
			continue
		var entry: Dictionary = raw_building as Dictionary
		if _entry_owner_id(entry) != player_id:
			continue
		if not bool(entry.get("alive", true)) or not bool(entry.get("constructed", true)):
			continue
		var definition: BuildingDefinition = entry.get("definition") as BuildingDefinition
		if definition == null:
			continue
		if definition.is_field() or definition.building_id == FIELD_BUILDING_ID:
			own_fields.append(entry)
		if definition.income_food_per_second > 0.0 or definition.income_gold_per_second > 0.0:
			own_income_buildings.append(entry)
	var trade_hub_count: int = count_trade_hubs(buildings, player_id)
	var unit_summary: Dictionary = summarize_units(units, player_id)
	var trade_network_context: Dictionary = {
		"trader_count": int(unit_summary["trader_count"]),
		"merchant_cog_count": int(unit_summary["merchant_cog_count"]),
	}
	var rows: Array[Dictionary] = []

	for entry: Dictionary in own_income_buildings:
		var definition: BuildingDefinition = entry.get("definition") as BuildingDefinition
		var resource_kind: StringName = RESOURCE_FOOD
		var source_context: Dictionary = {}
		var player_multiplier: float = food_mult
		if definition.income_gold_per_second > 0.0:
			resource_kind = RESOURCE_GOLD
			source_context = trade_network_context.duplicate()
			player_multiplier = gold_mult
		elif definition.income_food_per_second > 0.0:
			var position: Vector2 = _entry_position(entry)
			source_context = {
				"field_count": count_aura_fields(
					player_id, position, definition.income_field_aura_radius, own_fields
				),
				"trader_count": int(unit_summary["trader_count"]),
				"merchant_cog_count": int(unit_summary["merchant_cog_count"]),
				"fishing_boat_count": int(unit_summary["fishing_boat_count"]),
				"trade_hub_count": trade_hub_count,
			}
		var computed: Dictionary = compute_building_income(definition, resource_kind, source_context)
		rows.append(_make_row(
			SOURCE_KIND_BUILDING, int(entry.get("entity_id", 0)),
			definition.building_id, definition.display_name, resource_kind,
			computed, player_multiplier,
			describe_condition(computed["condition_kind"] as StringName, {
				"aura_radius": definition.income_field_aura_radius,
				"bonus_per_extra": definition.income_field_bonus_per_extra,
				"max_fields": definition.income_field_max_fields,
			})
		))

	for raw_unit: Variant in units:
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit as Dictionary
		if _entry_owner_id(unit) != player_id or not bool(unit.get("alive", true)):
			continue
		var unit_def: UnitDefinition = unit.get("definition") as UnitDefinition
		if unit_def == null:
			continue
		if not is_finite(unit_def.trade_gold_per_second) or unit_def.trade_gold_per_second <= 0.0:
			continue
		var computed: Dictionary = compute_unit_trade_income(
			unit_def, {"trade_hub_count": trade_hub_count}
		)
		rows.append(_make_row(
			SOURCE_KIND_UNIT, int(unit.get("entity_id", 0)),
			unit_def.unit_id, unit_def.display_name, RESOURCE_GOLD,
			computed, gold_mult,
			describe_condition(computed["condition_kind"] as StringName)
		))

	var hero_alive: bool = bool(hero.get("alive", hero.get("hero_alive", false)))
	var equipped_ids: Array = _entry_relic_ids(hero)
	var hero_context: Dictionary = {"hero_alive": hero_alive, "relic_equipped": false}
	for raw_spec: Variant in relic_specs:
		if not (raw_spec is Dictionary):
			continue
		var spec: Dictionary = raw_spec as Dictionary
		var relic_id: StringName = StringName(str(spec.get("relic_id", "")))
		if String(relic_id).is_empty():
			continue
		var resource_kind: StringName = _to_string_name(spec.get("resource_kind", RESOURCE_GOLD))
		var base_rate: float = maxf(float(spec.get("base_rate", 0.0)), 0.0)
		var modifier_bonus: float = maxf(float(spec.get("modifier_bonus", 0.0)), 0.0)
		var relic_context: Dictionary = {
			"hero_alive": hero_alive, "relic_equipped": equipped_ids.has(relic_id),
		}
		var verdict: Dictionary = evaluate_condition(KIND_HERO_RELIC, relic_context)
		var active: bool = bool(verdict["active"])
		var condition_rate: float = base_rate if active else 0.0
		var computed: Dictionary = {
			"base_rate": base_rate, "condition_rate": condition_rate,
			"effective_rate": condition_rate, "multiplier": 1.0 if active else 0.0,
			"player_multiplier": 1.0, "active": active,
			"reason": verdict["reason"], "condition_kind": KIND_HERO_RELIC,
			"message": str(verdict["message"]), "field_count": 0, "counted_fields": 0,
			"max_fields": 0, "aura_radius": 0.0, "field_bonus_per_extra": 0.0,
		}
		var row: Dictionary = _make_row(
			SOURCE_KIND_RELIC, 0, relic_id, str(spec.get("display_name", String(relic_id))),
			resource_kind, computed, 1.0, describe_condition(KIND_HERO_RELIC)
		)
		row["modifier_bonus"] = modifier_bonus
		row["applied_modifier_bonus"] = modifier_bonus if active else 0.0
		row["bonus_key"] = str(spec.get("bonus_key", ""))
		row["effect_kind"] = &"modifier" if base_rate <= 0.0 else &"source"
		rows.append(row)

	for raw_site: Variant in sites:
		if not (raw_site is Dictionary):
			continue
		var site: Dictionary = raw_site as Dictionary
		var site_id: StringName = _to_string_name(site.get("site_id", &""))
		if String(site_id).is_empty():
			continue
		var income: Dictionary = {}
		var interval: float = float(site.get("interval_seconds", 0.0))
		var site_def: CaptureSiteDefinition = site.get("definition") as CaptureSiteDefinition
		if site_def != null:
			income = site_def.get_income_per_interval()
			interval = site_def.income_interval
		elif site.get("income") is Dictionary:
			income = site.get("income") as Dictionary
		if not is_finite(interval) or interval <= 0.0:
			continue
		var site_context: Dictionary = {
			"owner_team": int(site.get("owner_team", 0)),
			"player_team": int(site.get("player_team", 0)),
			"owner_team_alive": bool(site.get("owner_team_alive", true)),
			"contested": bool(site.get("contested", false)),
		}
		var verdict: Dictionary = evaluate_condition(KIND_SITE_OWNED, site_context)
		var active: bool = bool(verdict["active"])
		for raw_kind: StringName in [RESOURCE_WOOD, RESOURCE_GOLD, RESOURCE_FOOD]:
			var amount: int = int(income.get(String(raw_kind), income.get(raw_kind, 0)))
			if amount <= 0:
				continue
			var base_rate: float = float(amount) / interval
			var computed: Dictionary = {
				"base_rate": base_rate, "condition_rate": base_rate if active else 0.0,
				"effective_rate": base_rate if active else 0.0,
				"multiplier": 1.0 if active else 0.0, "player_multiplier": 1.0,
				"active": active, "reason": verdict["reason"],
				"condition_kind": KIND_SITE_OWNED, "message": str(verdict["message"]),
				"field_count": 0, "counted_fields": 0, "max_fields": 0,
				"aura_radius": 0.0, "field_bonus_per_extra": 0.0,
			}
			var row: Dictionary = _make_row(
				SOURCE_KIND_SITE, 0, site_id, str(site.get("name", String(site_id))),
				raw_kind, computed, 1.0, describe_condition(KIND_SITE_OWNED)
			)
			row["per_interval"] = amount
			row["interval_seconds"] = interval
			rows.append(row)

	var sorted_rows: Array[Dictionary] = sort_breakdown_rows(rows)
	var food_total: float = 0.0
	var gold_total: float = 0.0
	var trade_total: float = 0.0
	var mana_total: float = 0.0
	var site_wood_total: float = 0.0
	var site_gold_total: float = 0.0
	var site_food_total: float = 0.0
	var active_count: int = 0
	var inactive_count: int = 0
	for row: Dictionary in sorted_rows:
		if bool(row["active"]):
			active_count += 1
		else:
			inactive_count += 1
		var effective: float = float(row["effective_rate"])
		var source_kind: StringName = row["source_kind"] as StringName
		var resource_kind: StringName = row["resource_kind"] as StringName
		match source_kind:
			SOURCE_KIND_BUILDING:
				if resource_kind == RESOURCE_FOOD:
					food_total += effective
				elif resource_kind == RESOURCE_GOLD:
					gold_total += effective
			SOURCE_KIND_UNIT:
				if resource_kind == RESOURCE_GOLD:
					trade_total += effective
			SOURCE_KIND_RELIC:
				if resource_kind == RESOURCE_MANA:
					mana_total += effective
				elif resource_kind == RESOURCE_GOLD and float(row["base_rate"]) > 0.0:
					gold_total += effective
				elif resource_kind == RESOURCE_FOOD and float(row["base_rate"]) > 0.0:
					food_total += effective
			SOURCE_KIND_SITE:
				if resource_kind == RESOURCE_WOOD:
					site_wood_total += effective
				elif resource_kind == RESOURCE_GOLD:
					site_gold_total += effective
				elif resource_kind == RESOURCE_FOOD:
					site_food_total += effective
	return {
		"player_id": player_id,
		"rows": sorted_rows,
		"food_per_second": food_total,
		"gold_per_second": gold_total,
		"trade_gold_per_second": trade_total,
		"mana_per_second": mana_total,
		"site_wood_per_second": site_wood_total,
		"site_gold_per_second": site_gold_total,
		"site_food_per_second": site_food_total,
		"gold_income_multiplier": gold_mult,
		"food_income_multiplier": food_mult,
		"active_source_count": active_count,
		"inactive_source_count": inactive_count,
	}

## Deterministic breakdown ordering: source kind, resource kind, source id,
## entity id (then remaining keys are already tied by the same source).
static func sort_breakdown_rows(rows: Array[Dictionary]) -> Array[Dictionary]:
	var sorted_rows: Array[Dictionary] = rows.duplicate()
	sorted_rows.sort_custom(_compare_breakdown_rows)
	return sorted_rows

## Finds one row by source kind + source id (+ resource kind / entity id when
## needed). Returns {} when not present.
static func find_breakdown_row(
	rows: Array, source_kind: StringName, source_id: StringName,
	resource_kind: StringName = &"", entity_id: int = -1
) -> Dictionary:
	for raw_row: Variant in rows:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row as Dictionary
		if row.get("source_kind") != source_kind or row.get("source_id") != source_id:
			continue
		if String(resource_kind) != "" and row.get("resource_kind") != resource_kind:
			continue
		if entity_id >= 0 and int(row.get("entity_id", 0)) != entity_id:
			continue
		return row
	return {}

## Active condition summary lines for HUD resource tooltip: one line per active
## or inactive passive source matching [param resource_kind] ("food"/"gold"/...
## plus "trade" for unit trade gold). Empty when the resource has no passive rows.
static func format_hud_passive_lines(breakdown: Dictionary, resource_kind: StringName) -> Array[String]:
	var lines: Array[String] = []
	var rows: Array = breakdown.get("rows", []) as Array
	for raw_row: Variant in rows:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row as Dictionary
		var row_kind: StringName = row.get("resource_kind", &"") as StringName
		var source_kind: StringName = row.get("source_kind", &"") as StringName
		var matches: bool = row_kind == resource_kind
		if resource_kind == RESOURCE_GOLD and source_kind == SOURCE_KIND_UNIT:
			matches = true
		if resource_kind == RESOURCE_WOOD and source_kind != SOURCE_KIND_SITE:
			matches = false
		if resource_kind == RESOURCE_GOLD and source_kind == SOURCE_KIND_RELIC:
			matches = row.get("effect_kind") == &"modifier"
		if not matches:
			continue
		var row_active: bool = bool(row.get("active", false))
		var row_reason: StringName = row.get("reason", REASON_UNKNOWN_CONDITION) as StringName
		var label: String = str(row.get("name", String(row.get("source_id", &""))))
		var field_suffix: String = ""
		if row.get("condition_kind", &"") == KIND_FIELD_AURA:
			var max_slots: int = clampi(int(row.get("max_fields", DEFAULT_FIELD_MAX_FIELDS)), 1, 4)
			var active_slots: int = 0
			if row_active:
				active_slots = clampi(int(row.get("counted_fields", 0)), 0, max_slots)
			field_suffix = " [%d/%d slots, ×%s]" % [active_slots, max_slots, format_multiplier(float(row.get("multiplier", 0.0)))]
		if row_active:
			lines.append("%s: +%s %s/s (%s)%s" % [
				label, format_number(float(row.get("effective_rate", 0.0))),
				format_resource_kind(row_kind), str(row.get("message", "Active")), field_suffix,
			])
		else:
			lines.append("%s: inactive — %s (%s)%s" % [
				label, describe_reason(row_reason), str(row.get("condition_text", "")), field_suffix,
			])
	return lines

static func _verdict(
	active: bool, reason: StringName, condition_kind: StringName, message: String
) -> Dictionary:
	return {
		"active": active, "reason": reason, "condition_kind": condition_kind, "message": message,
	}

static func _evaluate_field_aura(context: Dictionary) -> Dictionary:
	var aura_radius: float = _sanitize_radius(context.get("aura_radius", DEFAULT_FIELD_AURA_RADIUS))
	if aura_radius <= 0.0:
		return _verdict(
			false, REASON_FIELD_AURA_DISABLED, KIND_FIELD_AURA,
			"Inactive — Field aura radius is not configured."
		)
	var field_count: int = maxi(int(context.get("field_count", 0)), 0)
	if field_count <= 0:
		return _verdict(
			false, REASON_NO_FIELD_IN_AURA, KIND_FIELD_AURA,
			"Inactive — needs at least 1 own completed Field within %s m." % format_number(aura_radius)
		)
	return _verdict(
		true, REASON_OK, KIND_FIELD_AURA,
		"Active — %d Field%s within %s m." % [
			field_count, "" if field_count == 1 else "s", format_number(aura_radius),
		]
	)

static func _evaluate_trade_network(context: Dictionary) -> Dictionary:
	var traders: int = maxi(int(context.get("trader_count", 0)), 0)
	var cogs: int = maxi(int(context.get("merchant_cog_count", 0)), 0)
	if traders + cogs <= 0:
		return _verdict(
			false, REASON_NO_TRADE_NETWORK, KIND_TRADE_NETWORK,
			"Inactive — needs an active trade network (a living Trader worker or Merchant Cog)."
		)
	return _verdict(
		true, REASON_OK, KIND_TRADE_NETWORK,
		"Active — trade network: %d Trader%s, %d Merchant Cog%s." % [
			traders, "" if traders == 1 else "s", cogs, "" if cogs == 1 else "s",
		]
	)

static func _evaluate_trade_hub(context: Dictionary) -> Dictionary:
	var hubs: int = maxi(int(context.get("trade_hub_count", 0)), 0)
	if hubs <= 0:
		return _verdict(
			false, REASON_NO_TRADE_HUB, KIND_TRADE_HUB,
			"Inactive — needs at least 1 own completed Market, Bazaar or Caravanserai."
		)
	return _verdict(
		true, REASON_OK, KIND_TRADE_HUB,
		"Active — %d trade hub%s available." % [hubs, "" if hubs == 1 else "s"]
	)

static func _evaluate_fishing_fleet(context: Dictionary) -> Dictionary:
	var boats: int = maxi(int(context.get("fishing_boat_count", 0)), 0)
	if boats <= 0:
		return _verdict(
			false, REASON_NO_FISHING_BOAT, KIND_FISHING_FLEET,
			"Inactive — needs at least 1 own living Fishing Boat."
		)
	return _verdict(
		true, REASON_OK, KIND_FISHING_FLEET,
		"Active — %d Fishing Boat%s operating." % [boats, "" if boats == 1 else "s"]
	)

static func _evaluate_site_owned(context: Dictionary) -> Dictionary:
	var owner_team: int = int(context.get("owner_team", 0))
	var player_team: int = int(context.get("player_team", 0))
	var owner_alive: bool = bool(context.get("owner_team_alive", true))
	var contested: bool = bool(context.get("contested", false))
	if owner_team <= 0 or player_team <= 0 or owner_team != player_team:
		return _verdict(
			false, REASON_SITE_NOT_OWNED, KIND_SITE_OWNED,
			"Inactive — site is not owned by your team."
		)
	if not owner_alive:
		return _verdict(
			false, REASON_SITE_OWNER_ELIMINATED, KIND_SITE_OWNED,
			"Inactive — owning team is eliminated."
		)
	if contested:
		return _verdict(
			false, REASON_SITE_CONTESTED, KIND_SITE_OWNED,
			"Inactive — site is contested."
		)
	return _verdict(true, REASON_OK, KIND_SITE_OWNED, "Active — site owned and uncontested.")

static func _evaluate_hero_relic(context: Dictionary) -> Dictionary:
	if not bool(context.get("hero_alive", false)):
		return _verdict(
			false, REASON_HERO_NOT_ALIVE, KIND_HERO_RELIC,
			"Inactive — no living hero carries the relic."
		)
	if not bool(context.get("relic_equipped", false)):
		return _verdict(
			false, REASON_RELIC_NOT_EQUIPPED, KIND_HERO_RELIC,
			"Inactive — relic is not equipped."
		)
	return _verdict(true, REASON_OK, KIND_HERO_RELIC, "Active — carried by a living hero.")

static func _make_row(
	source_kind: StringName, entity_id: int, source_id: StringName, name: String,
	resource_kind: StringName, computed: Dictionary, player_multiplier: float,
	condition_text: String
) -> Dictionary:
	var condition_rate: float = float(computed.get("condition_rate", 0.0))
	var effective_rate: float = condition_rate * player_multiplier
	return {
		"source_kind": source_kind,
		"entity_id": entity_id,
		"source_id": source_id,
		"name": name,
		"resource_kind": resource_kind,
		"base_rate": float(computed.get("base_rate", 0.0)),
		"condition_rate": condition_rate,
		"effective_rate": effective_rate,
		"multiplier": float(computed.get("multiplier", 0.0)),
		"player_multiplier": player_multiplier,
		"active": bool(computed.get("active", false)),
		"reason": computed.get("reason", REASON_UNKNOWN_CONDITION),
		"condition_kind": computed.get("condition_kind", KIND_NONE),
		"condition_text": condition_text,
		"message": str(computed.get("message", "")),
		"field_count": int(computed.get("field_count", 0)),
		"counted_fields": int(computed.get("counted_fields", 0)),
		"max_fields": int(computed.get("max_fields", 0)),
		"aura_radius": float(computed.get("aura_radius", 0.0)),
		"field_bonus_per_extra": float(computed.get("field_bonus_per_extra", 0.0)),
	}

static func _compare_breakdown_rows(a: Dictionary, b: Dictionary) -> bool:
	var kind_a: int = SOURCE_KIND_ORDER.find(a.get("source_kind", &"") as StringName)
	var kind_b: int = SOURCE_KIND_ORDER.find(b.get("source_kind", &"") as StringName)
	if kind_a != kind_b:
		return kind_a < kind_b
	var resource_a: int = RESOURCE_KIND_ORDER.find(a.get("resource_kind", &"") as StringName)
	var resource_b: int = RESOURCE_KIND_ORDER.find(b.get("resource_kind", &"") as StringName)
	if resource_a != resource_b:
		return resource_a < resource_b
	var id_a: String = String(a.get("source_id", &""))
	var id_b: String = String(b.get("source_id", &""))
	if id_a != id_b:
		return id_a < id_b
	var entity_a: int = int(a.get("entity_id", 0))
	var entity_b: int = int(b.get("entity_id", 0))
	if entity_a != entity_b:
		return entity_a < entity_b
	return String(a.get("name", "")) < String(b.get("name", ""))

static func _sanitize_radius(value: Variant) -> float:
	var radius: float = float(value) if (value is int or value is float) else 0.0
	return radius if is_finite(radius) and radius > 0.0 else 0.0

static func _sanitize_max_fields(value: Variant) -> int:
	var max_fields: int = int(value) if (value is int or value is float) else DEFAULT_FIELD_MAX_FIELDS
	return clampi(max_fields, 1, 100)

static func _sanitize_bonus(value: Variant) -> float:
	var bonus: float = float(value) if (value is int or value is float) else DEFAULT_FIELD_BONUS_PER_EXTRA
	return bonus if is_finite(bonus) and bonus >= 0.0 else 0.0

static func _sanitize_multiplier(value: Variant) -> float:
	var multiplier: float = float(value) if (value is int or value is float) else 1.0
	return multiplier if is_finite(multiplier) and multiplier >= 0.0 else 1.0

static func _to_string_name(value: Variant) -> StringName:
	if value is StringName:
		return value as StringName
	return StringName(value as String) if value is String else &""

static func _entry_owner_id(entry: Dictionary) -> int:
	return int(entry.get("owner_id", entry.get("owner_player_id", 0)))

static func _entry_position(entry: Dictionary) -> Vector2:
	var pos: Variant = entry.get("position", Vector2.ZERO)
	return pos as Vector2 if pos is Vector2 else Vector2.ZERO

static func _entry_source_id(entry: Dictionary) -> StringName:
	for key: String in ["source_id", "unit_id", "building_id"]:
		var raw: Variant = entry.get(key, &"")
		if raw is StringName or raw is String:
			var id: StringName = _to_string_name(raw)
			if not String(id).is_empty():
				return id
	var definition: Resource = entry.get("definition") as Resource
	if definition != null and definition.has_method("get_resource_id"):
		return _to_string_name(definition.call("get_resource_id"))
	return &""

static func _entry_spec_id(entry: Dictionary) -> StringName:
	var raw: Variant = entry.get("specialization_id", &"")
	return _to_string_name(raw) if (raw is StringName or raw is String) else &""

static func _entry_is_field(entry: Dictionary) -> bool:
	if _entry_source_id(entry) == FIELD_BUILDING_ID:
		return true
	var definition: BuildingDefinition = entry.get("definition") as BuildingDefinition
	if definition != null:
		return definition.is_field() or definition.building_id == FIELD_BUILDING_ID
	return bool(entry.get("is_field", false))

static func _entry_relic_ids(hero: Dictionary) -> Array:
	var raw: Variant = hero.get("equipped_relic_ids", hero.get("relic_ids", []))
	var ids: Array = []
	if raw is Array:
		for item: Variant in raw as Array:
			ids.append(_to_string_name(item))
	return ids
