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


## Combat attribute rows shared by unit and hero pages. Unarmed units
## (attack_damage <= 0) never show attack range/interval/DPS rows.
static func combat_rows(
	max_health: float, attack_damage: float, damage_type: StringName, armor_type: StringName,
	attack_range: float, attack_interval: float, move_speed: float, vision_range: float
) -> Array[Dictionary]:
	if not is_finite(attack_damage) or attack_damage <= 0.0:
		return [
			{"label": "Health", "value": fmt(max_health), "detail": "", "cost": {}},
			{"label": "Attack", "value": "Unarmed", "detail": "This unit has no weapon and cannot attack.", "cost": {}},
			{"label": "Armor type", "value": String(armor_type).capitalize(), "detail": "", "cost": {}},
			{"label": "Move speed", "value": "%s m/s" % fmt(move_speed), "detail": "", "cost": {}},
			{"label": "Vision", "value": "%s m" % fmt(vision_range), "detail": "", "cost": {}},
		]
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


## Explanation for an effective health value that differs from the authored
## base (e.g. nation modifier -10%: base 420 -> 378). Empty when identical or
## when neither a differing base nor a HUD-supplied note exists.
static func health_detail_text(base_max: float, effective_max: float, note: String = "") -> String:
	var cleaned_note: String = note.strip_edges()
	var has_base: bool = is_finite(base_max) and base_max > 0.0
	var has_effective: bool = is_finite(effective_max) and effective_max > 0.0
	if has_base and has_effective and not is_equal_approx(base_max, effective_max):
		var pct_change: int = int(roundf((effective_max / base_max - 1.0) * 100.0))
		var base_part: String = "Base %s; effective %s in this match (%+d%%)." % [
			fmt(base_max), fmt(effective_max), pct_change,
		]
		if not cleaned_note.is_empty():
			# A HUD health_note that already states base/effective (e.g.
			# "Base 420 · nation -10% → 378") replaces the derived sentence.
			if cleaned_note.to_lower().contains("base") and cleaned_note.contains(String(fmt(effective_max))):
				return cleaned_note
			return "%s %s" % [base_part, cleaned_note]
		return base_part
	if not cleaned_note.is_empty():
		return cleaned_note
	return ""


## CURRENT SELECTION section rows for an inspect target (empty {} without a
## selection). Relic rows only appear for hero/selection targets or when hero
## level/relic fields are present. Lives here so InspectContentBuilder stays
## inside the script size budget.
static func build_selection_section(target: Dictionary) -> Dictionary:
	var raw: Variant = target.get("selection", {})
	if not (raw is Dictionary):
		return {}
	var selection: Dictionary = raw as Dictionary
	if selection.is_empty():
		return {}
	var rows: Array[Dictionary] = []
	var hp_max: float = float(selection.get("hp_max", 0.0))
	var health_text: String = str(selection.get("health_text", "")).strip_edges()
	if hp_max > 0.0 or not health_text.is_empty():
		if health_text.is_empty():
			health_text = "HP %s / %s" % [fmt(float(selection.get("hp_current", 0.0))), fmt(hp_max)]
		rows.append({
			"label": "Health", "value": health_text,
			"detail": selection_health_detail(selection, hp_max, target), "cost": {},
		})
	var status: String = str(selection.get("status", "")).strip_edges()
	if not status.is_empty():
		rows.append({"label": "Status", "value": status, "detail": "", "cost": {}})
	var kicker: String = str(selection.get("kicker", "")).strip_edges()
	if not kicker.is_empty():
		rows.append({"label": "Owner", "value": kicker, "detail": "", "cost": {}})
	if StringName(str(selection.get("building_id", &""))) != &"" and not bool(selection.get("constructed", true)):
		var progress: float = clampf(float(selection.get("build_progress", 0.0)), 0.0, 1.0)
		rows.append({
			"label": "Construction", "value": SkirmishHudFormat.format_building_status(false, progress),
			"detail": "", "cost": {},
		})
	var kind: StringName = StringName(str(target.get("kind", &"")))
	var show_relic: bool = kind == &"hero" or kind == &"selection" or int(selection.get("hero_level", 0)) > 0
	InspectHeroRpgPages.append_selection_rows(selection, rows, show_relic)
	if rows.is_empty():
		return {}
	return {"id": "selection", "title": "CURRENT SELECTION", "rows": rows, "note": ""}


## Adds the effective-vs-base health explanation from HUD target/selection keys
## (`health_base_max`, `health_effective_max` / `hp_max`, `health_note`) to a
## definition Health row when its detail is still empty.
static func apply_definition_health_detail(rows: Array[Dictionary], base_max: float, target: Dictionary) -> void:
	if base_max <= 0.0:
		return
	var raw: Variant = target.get("selection", {})
	var selection: Dictionary = raw as Dictionary if raw is Dictionary else {}
	var effective_max: float = float(target.get("health_effective_max", selection.get("hp_max", 0.0)))
	var base_override: float = float(target.get("health_base_max", selection.get("health_base_max", base_max)))
	var note: String = str(target.get("health_note", selection.get("health_note", "")))
	var detail: String = health_detail_text(base_override, effective_max if effective_max > 0.0 else base_override, note)
	if detail.is_empty():
		return
	for row: Dictionary in rows:
		if str(row.get("label", "")) == "Health" and str(row.get("detail", "")).strip_edges().is_empty():
			row["detail"] = detail
			return


## Reads the HUD live passive-income contract from a target (`passive_income` or
## `live_passive_income`; {} when absent or malformed).
static func live_passive_income_from_target(target: Dictionary) -> Dictionary:
	var raw: Variant = target.get("passive_income", {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		raw = target.get("live_passive_income", {})
	if raw is Dictionary:
		return raw as Dictionary
	return {}


## Extracts live health explanation fields from a HUD selection dictionary,
## falling back to target-level keys supplied by the HUD
## (`health_base_max`, `health_effective_max`, `health_note`). All keys are
## optional/tolerant; returns "" when there is nothing to explain.
static func selection_health_detail(
	selection: Dictionary, fallback_effective: float = 0.0, target: Dictionary = {}
) -> String:
	var base_max: float = float(selection.get("health_base_max", target.get("health_base_max", 0.0)))
	var effective_max: float = float(selection.get("hp_max", target.get("health_effective_max", fallback_effective)))
	var note: String = str(selection.get("health_note", target.get("health_note", "")))
	if base_max <= 0.0 and effective_max <= 0.0 and note.strip_edges().is_empty():
		return ""
	return health_detail_text(base_max, effective_max, note)


## Live passive-income dictionary contract (tolerant; supplied by the HUD as
## inspect target key `passive_income` or `live_passive_income`):
## - `active` / `is_active`: bool — condition currently met.
## - `effective_rate` / `rate` / `current_rate`: float — live rate per second.
## - `summary` / `message` / `status_text`: String — live condition sentence.
## - `resource_kind`: "food" | "gold" (optional; applies to matching row only).
## - `field_count`: int and/or `aura_summary` / `aura: {summary,message,field_count}`
##   — live Farm/Mill 8 m aura state.
## Empty dictionary keeps the static authored rows unchanged.
static func _live_income_bool(live: Dictionary, key: String, fallback: bool = false) -> bool:
	if live.has(key):
		return bool(live[key])
	return fallback


static func _live_income_text(live: Dictionary) -> String:
	for key: String in ["summary", "message", "status_text"]:
		var text: String = str(live.get(key, "")).strip_edges()
		if not text.is_empty():
			return text
	return "Active" if _live_income_bool(live, "active", _live_income_bool(live, "is_active", false)) else "Inactive"


static func _live_income_rate(live: Dictionary, fallback: float) -> float:
	for key: String in ["effective_rate", "rate", "current_rate"]:
		if live.has(key):
			var value: float = float(live[key])
			if is_finite(value):
				return maxf(value, 0.0)
	return maxf(fallback, 0.0)


static func _live_income_applies(live: Dictionary, resource_kind: String) -> bool:
	var raw_kind: String = str(live.get("resource_kind", "")).strip_edges().to_lower()
	if raw_kind.is_empty():
		return true
	return raw_kind == resource_kind


static func _live_aura_text(live: Dictionary) -> String:
	var raw_aura: Variant = live.get("aura", {})
	var aura: Dictionary = raw_aura as Dictionary if raw_aura is Dictionary else {}
	for key: String in ["aura_summary", "field_aura_summary"]:
		var direct: String = str(live.get(key, "")).strip_edges()
		if not direct.is_empty():
			return direct
	for key: String in ["summary", "message", "status_text"]:
		var nested: String = str(aura.get(key, "")).strip_edges()
		if not nested.is_empty():
			return nested
	var field_count: int = -1
	if live.has("field_count"):
		field_count = int(live.get("field_count", -1))
	elif aura.has("field_count"):
		field_count = int(aura.get("field_count", -1))
	if field_count >= 0:
		var noun: String = "Field" if field_count == 1 else "Fields"
		return "%d own %s counted inside the aura." % [field_count, noun]
	return ""


static func _apply_live_income(row: Dictionary, live: Dictionary, resource_kind: String, base_rate: float) -> Dictionary:
	if live.is_empty() or not _live_income_applies(live, resource_kind):
		return row
	var active: bool = _live_income_bool(live, "active", _live_income_bool(live, "is_active", false))
	var effective: float = _live_income_rate(live, base_rate) if active else 0.0
	var summary: String = _live_income_text(live)
	# Rules-authored live summaries often already end with a full stop; avoid
	# appending a second one when the summary is the whole live line.
	var terminal: String = "" if summary.ends_with(".") else "."
	var live_line: String = ""
	if active:
		if summary.contains("+"):
			live_line = "Live: %s%s" % [summary, terminal]
		else:
			live_line = "Live: active at +%s %s/s (%s)." % [fmt(effective), resource_kind, summary]
	else:
		if summary.to_lower().contains("inactive") or summary.to_lower().begins_with("preview"):
			live_line = "Live: %s%s" % [summary, terminal]
		else:
			live_line = "Live: inactive at 0 %s/s (%s)." % [resource_kind, summary]
	var static_text: String = str(row.get("detail", "")).strip_edges()
	row["value"] = (
		"+%s %s /s · Active" % [fmt(effective), resource_kind]
		if active
		else "0 %s /s · Inactive" % resource_kind
	)
	var detail: String = "%s Base +%s %s /s. %s" % [live_line, fmt(base_rate), resource_kind, static_text]
	if not active:
		detail += " Only paid while the condition is met (0/s otherwise)."
	row["detail"] = detail.strip_edges()
	return row


static func _apply_live_aura(row: Dictionary, live: Dictionary) -> Dictionary:
	if live.is_empty():
		return row
	var aura_text: String = _live_aura_text(live)
	if not aura_text.is_empty():
		row["detail"] = ("Live: %s %s" % [aura_text, str(row.get("detail", ""))]).strip_edges()
	return row


## Passive-income rows for building inspect pages: authored base rate, enforced
## condition text, Field aura radius and 0..cap scaling table. Pure formatting.
## When [param live_income] is non-empty the rows show the live active state,
## effective rate and HUD summary alongside the authored base/condition text.
static func passive_income_function_rows(
	definition: BuildingDefinition, live_income: Dictionary = {}
) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if definition == null:
		return rows
	var aura_context: Dictionary = {
		"aura_radius": definition.income_field_aura_radius,
		"bonus_per_extra": definition.income_field_bonus_per_extra,
		"max_fields": definition.income_field_max_fields,
	}
	if definition.income_food_per_second > 0.0:
		var food_row: Dictionary = {
			"label": "Passive income",
			"value": "+%s food /s" % fmt(definition.income_food_per_second),
			"detail": "%s Only paid while the condition is met (0/s otherwise)." % PassiveIncomeRules.describe_condition(
				definition.income_condition_kind, aura_context
			),
			"cost": {},
		}
		rows.append(_apply_live_income(food_row, live_income, "food", definition.income_food_per_second))
	if definition.income_gold_per_second > 0.0:
		var gold_row: Dictionary = {
			"label": "Passive income",
			"value": "+%s gold /s" % fmt(definition.income_gold_per_second),
			"detail": "%s Only paid while the condition is met (0/s otherwise)." % PassiveIncomeRules.describe_condition(
				definition.income_condition_kind
			),
			"cost": {},
		}
		rows.append(_apply_live_income(gold_row, live_income, "gold", definition.income_gold_per_second))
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
		var aura_row: Dictionary = {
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
		}
		rows.append(_apply_live_aura(aura_row, live_income))
	return rows
