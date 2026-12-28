class_name InspectContentFormat
extends RefCounted
## Shared value formatting and definition lookups for [InspectContentBuilder].
##
## Presentation only: every helper formats live authored data (definitions,
## registries, ability resources) as plain English strings. No gameplay state
## is read or mutated.

const RESOURCE_ORDER: Array[StringName] = [&"wood", &"stone", &"gold", &"food", &"iron", &"mana"]
const RESOURCE_LABELS: Dictionary = {
	&"wood": "wood", &"stone": "stone", &"gold": "gold",
	&"food": "food", &"iron": "iron", &"mana": "mana",
}
const EFFECT_LABELS: Dictionary = {
	"gather_rate_multiplier": "Gather rate",
	"build_speed_multiplier": "Build speed",
	"melee_damage_multiplier": "Melee damage",
	"ranged_damage_multiplier": "Ranged damage",
	"unit_health_multiplier": "Unit health",
	"move_speed_multiplier": "Move speed",
	"building_health_multiplier": "Building health",
	"tower_damage_multiplier": "Tower damage",
	"train_time_multiplier": "Train time",
	"ranged_range_bonus": "Ranged range",
}
const ABILITY_DIR: String = "res://data/abilities"


## Compact number text: "15", "4.6", "0.35" (no trailing zeros).
static func fmt(value: float) -> String:
	if not is_finite(value):
		return "0"
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	if is_equal_approx(value * 10.0, roundf(value * 10.0)):
		return "%.1f" % value
	return "%.2f" % value


## Signed percent for a multiplier: 1.15 -> "+15%", 0.75 -> "-25%".
static func pct(multiplier: float) -> String:
	var percent: int = int(roundf((multiplier - 1.0) * 100.0))
	if percent > 0:
		return "+%d%%" % percent
	return "%d%%" % percent


## Keeps only positive numeric cost entries keyed by StringName resource kind.
static func normalize_cost(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var dict: Dictionary = raw as Dictionary
	for raw_kind: Variant in dict.keys():
		var kind: StringName = StringName(str(raw_kind))
		var raw_amount: Variant = dict[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount: int = int(raw_amount)
		if amount > 0:
			out[kind] = amount
	return out


## Effective cost: [param target] `cost_override` (computed by the HUD, e.g.
## the nation Worker wood/food mix) wins; otherwise the definition cost.
static func effective_cost(target: Dictionary, fallback: Variant) -> Dictionary:
	var override: Dictionary = normalize_cost(target.get("cost_override", {}))
	if not override.is_empty():
		return override
	return normalize_cost(fallback)


## "15 wood, 35 food" (only positive entries, canonical resource order).
static func format_cost(cost: Dictionary) -> String:
	var normalized: Dictionary = normalize_cost(cost)
	var parts: Array[String] = []
	for kind: StringName in RESOURCE_ORDER:
		if normalized.has(kind):
			parts.append("%d %s" % [int(normalized[kind]), str(RESOURCE_LABELS[kind])])
	for raw_kind: Variant in normalized.keys():
		var kind: StringName = StringName(str(raw_kind))
		if not RESOURCE_ORDER.has(kind):
			parts.append("%d %s" % [int(normalized[raw_kind]), String(kind)])
	if parts.is_empty():
		return "Free"
	return ", ".join(parts)


static func humanize_id(raw: String) -> String:
	var text: String = raw
	for prefix: String in ["unit.", "building.", "tech.", "age.", "ability.", "hero.", "worker."]:
		text = text.trim_prefix(prefix)
	var words: Array[String] = []
	for part: String in text.replace("-", "_").split("_", false):
		words.append(part.capitalize())
	return " ".join(words)


static func humanize_tag(tag: String) -> String:
	var words: Array[String] = []
	for part: String in tag.split("_", false):
		words.append(part.capitalize())
	return " ".join(words) if not words.is_empty() else tag


static func join_or_none(names: Array[String], empty_text: String = "None") -> String:
	if names.is_empty():
		return empty_text
	return ", ".join(names)


static func building_name(building_id: StringName) -> String:
	if building_id == &"":
		return ""
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name.strip_edges()
	if SkirmishHudFormat.BUILDING_DISPLAY_NAMES.has(building_id):
		return str(SkirmishHudFormat.BUILDING_DISPLAY_NAMES[building_id])
	return humanize_id(String(building_id))


static func unit_name(unit_id: StringName) -> String:
	if unit_id == &"":
		return ""
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name.strip_edges()
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(unit_id)
	if hero != null and not hero.display_name.strip_edges().is_empty():
		return hero.display_name.strip_edges()
	return SkirmishHudFormat.humanize_unit_id(unit_id)


static func tech_name(tech_id: StringName) -> String:
	if tech_id == &"":
		return ""
	var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name.strip_edges()
	return humanize_id(String(tech_id))


static func age_name(age_id: StringName) -> String:
	if age_id == &"":
		return ""
	var definition: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name.strip_edges()
	return humanize_id(String(age_id))


static func owner_nation_name(item_id: StringName) -> String:
	var nation: NationDefinition = NationRegistry.get_item_owner_nation(item_id)
	if nation == null:
		return "Shared"
	var label: String = nation.display_name.strip_edges()
	return label if not label.is_empty() else String(nation.nation_id)


static func unlock_age_text(item_id: StringName) -> String:
	var age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(item_id)
	if age == null:
		return "Available from start"
	return age_name(age.age_id)


static func load_ability(ability_id: StringName) -> AbilityDefinition:
	if ability_id == &"":
		return null
	for definition: AbilityDefinition in HeroSkillRules.load_skill_definitions().values():
		if definition != null and definition.ability_id == ability_id:
			return definition
	var suffix: String = String(ability_id).trim_prefix("ability.")
	var path: String = "%s/%s.tres" % [ABILITY_DIR, suffix]
	if not ResourceLoader.exists(path):
		return null
	var resource: Resource = ResourceLoader.load(path) as Resource
	if resource is AbilityDefinition and (resource as AbilityDefinition).is_valid():
		return resource as AbilityDefinition
	return null


static func ability_summary(definition: AbilityDefinition) -> String:
	if definition == null:
		return ""
	var summary: String = HelpContentBuilder.format_ability_value(definition)
	return summary if not summary.strip_edges().is_empty() else String(definition.kind).capitalize()


## Formatted effect lines for technology stat modifiers and age perks.
static func effect_lines(effects: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		if not effects.has(key):
			continue
		var multiplier: float = float(effects[key])
		if is_equal_approx(multiplier, 1.0):
			continue
		var label: String = str(EFFECT_LABELS.get(key, humanize_tag(key)))
		var suffix: String = ""
		if key == "train_time_multiplier":
			suffix = " (faster)" if multiplier < 1.0 else " (slower)"
		lines.append("%s %s%s" % [label, pct(multiplier), suffix])
	for key: String in TechnologyDefinition.ADDITIVE_EFFECT_KEYS:
		if not effects.has(key):
			continue
		var bonus: float = float(effects[key])
		if is_zero_approx(bonus):
			continue
		lines.append("%s +%s m" % [str(EFFECT_LABELS.get(key, humanize_tag(key))), fmt(bonus)])
	return lines


## Combat attribute rows shared by unit and hero pages.
static func combat_rows(
	max_health: float, attack_damage: float, damage_type: StringName, armor_type: StringName,
	attack_range: float, attack_interval: float, move_speed: float, vision_range: float
) -> Array[Dictionary]:
	var dps: float = attack_damage / attack_interval if attack_interval > 0.0 else 0.0
	return [
		{"label": "Health", "value": fmt(max_health), "detail": "", "cost": {}},
		{"label": "Attack damage", "value": fmt(attack_damage), "detail": "", "cost": {}},
		{"label": "Damage type", "value": String(damage_type).capitalize(), "detail": "", "cost": {}},
		{"label": "Armor type", "value": String(armor_type).capitalize(), "detail": "", "cost": {}},
		{"label": "Attack range", "value": "%s m" % fmt(attack_range), "detail": "", "cost": {}},
		{"label": "Attack interval", "value": "%s s" % fmt(attack_interval), "detail": "", "cost": {}},
		{"label": "DPS", "value": "%.1f" % dps, "detail": "", "cost": {}},
		{"label": "Move speed", "value": "%s m/s" % fmt(move_speed), "detail": "", "cost": {}},
		{"label": "Vision", "value": "%s m" % fmt(vision_range), "detail": "", "cost": {}},
	]


## Passive-income rows for building inspect pages: authored base rate, enforced
## condition text, Field aura radius and 0..cap scaling table. Pure formatting.
static func passive_income_function_rows(definition: BuildingDefinition) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if definition == null:
		return rows
	var aura_context: Dictionary = {
		"aura_radius": definition.income_field_aura_radius,
		"bonus_per_extra": definition.income_field_bonus_per_extra,
		"max_fields": definition.income_field_max_fields,
	}
	if definition.income_food_per_second > 0.0:
		rows.append({
			"label": "Passive income",
			"value": "+%s food /s" % fmt(definition.income_food_per_second),
			"detail": "%s Only paid while the condition is met (0/s otherwise)." % PassiveIncomeRules.describe_condition(
				definition.income_condition_kind, aura_context
			),
			"cost": {},
		})
	if definition.income_gold_per_second > 0.0:
		rows.append({
			"label": "Passive income",
			"value": "+%s gold /s" % fmt(definition.income_gold_per_second),
			"detail": "%s Only paid while the condition is met (0/s otherwise)." % PassiveIncomeRules.describe_condition(
				definition.income_condition_kind
			),
			"cost": {},
		})
	if definition.requires_field_aura():
		var table_parts: PackedStringArray = PackedStringArray(["0 Fields: 0/s (inactive)"])
		for field_count: int in range(1, definition.income_field_max_fields + 1):
			var sample: Dictionary = PassiveIncomeRules.compute_building_income(
				definition, PassiveIncomeRules.RESOURCE_FOOD, {"field_count": field_count}
			)
			var capped: bool = field_count == definition.income_field_max_fields
			table_parts.append("%d%s%s: %s/s (x%s%s)" % [
				field_count, "+" if capped else "", " Field" if field_count == 1 else " Fields",
				PassiveIncomeRules.format_number(float(sample["condition_rate"])),
				PassiveIncomeRules.format_multiplier(float(sample["multiplier"])), " cap" if capped else "",
			])
		var max_multiplier: float = 1.0 + definition.income_field_bonus_per_extra * float(maxi(definition.income_field_max_fields, 1) - 1)
		rows.append({
			"label": "Field aura",
			"value": "%s m radius · +%d%% per extra Field (cap %d, max x%s)" % [
				fmt(definition.income_field_aura_radius), roundi(definition.income_field_bonus_per_extra * 100.0),
				definition.income_field_max_fields, PassiveIncomeRules.format_multiplier(max_multiplier),
			],
			"detail": "%s · %s. Only own completed living Fields inside the aura count; overlapping auras may share Fields." % [
				PassiveIncomeRules.describe_condition(definition.income_condition_kind, aura_context),
				" · ".join(table_parts),
			],
			"cost": {},
		})
	return rows
