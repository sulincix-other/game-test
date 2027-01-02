class_name HudParityRules
extends RefCounted
## Pure server->HUD parity projections shared by the resource/hero HUD and
## regression tests. Everything is derived from authoritative world queries so
## client widgets never maintain a second copy of economy/cooldown rules.

const FIELD_SLOTS_HARD_CAP: int = 4


## Field aura row parity: active slot count clamped to 0..max (0..4) and the
## exact server multiplier for each farm/building with field-scaled income.
static func field_slots_from_breakdown(breakdown: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw_row: Variant in breakdown.get("rows", []) as Array:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row as Dictionary
		if row.get("condition_kind") != PassiveIncomeRules.KIND_FIELD_AURA:
			continue
		var max_fields: int = clampi(
			int(row.get("max_fields", PassiveIncomeRules.DEFAULT_FIELD_MAX_FIELDS)),
			1, FIELD_SLOTS_HARD_CAP
		)
		var raw_count: int = maxi(int(row.get("field_count", 0)), 0)
		var active_slots: int = 0
		if bool(row.get("active", false)):
			active_slots = clampi(int(row.get("counted_fields", raw_count)), 0, max_fields)
		result.append({
			"entity_id": int(row.get("entity_id", 0)),
			"source_id": row.get("source_id", &"") as StringName,
			"name": str(row.get("name", "")),
			"resource_kind": row.get("resource_kind", &"") as StringName,
			"active": bool(row.get("active", false)),
			"field_count": raw_count,
			"active_slots": active_slots,
			"max_slots": max_fields,
			"multiplier": float(row.get("multiplier", 0.0)),
			"effective_rate": float(row.get("effective_rate", 0.0)),
			"slot_text": "%d/%d slots · ×%s" % [
				active_slots, max_fields,
				PassiveIncomeRules.format_multiplier(float(row.get("multiplier", 0.0))),
			],
		})
	return result


## One passive row projection including Market/Relic/Site classification.
static func passive_rows_from_breakdown(breakdown: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw_row: Variant in breakdown.get("rows", []) as Array:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row as Dictionary
		var source_kind: StringName = row.get("source_kind", &"") as StringName
		var condition_kind: StringName = row.get("condition_kind", &"") as StringName
		var category: StringName = &"other"
		match source_kind:
			PassiveIncomeRules.SOURCE_KIND_RELIC:
				category = &"relic"
			PassiveIncomeRules.SOURCE_KIND_SITE:
				category = &"site"
			PassiveIncomeRules.SOURCE_KIND_UNIT:
				category = &"trade"
			PassiveIncomeRules.SOURCE_KIND_BUILDING:
				if (
					condition_kind == PassiveIncomeRules.KIND_TRADE_NETWORK
					or condition_kind == PassiveIncomeRules.KIND_TRADE_HUB
					or PassiveIncomeRules.TRADE_HUB_BUILDING_IDS.has(row.get("source_id", &""))
				):
					category = &"market"
				elif condition_kind == PassiveIncomeRules.KIND_FIELD_AURA:
					category = &"field"
				else:
					category = &"building"
		result.append({
			"category": category,
			"source_kind": source_kind,
			"source_id": row.get("source_id", &"") as StringName,
			"entity_id": int(row.get("entity_id", 0)),
			"name": str(row.get("name", "")),
			"resource_kind": row.get("resource_kind", &"") as StringName,
			"active": bool(row.get("active", false)),
			"effective_rate": float(row.get("effective_rate", 0.0)),
			"multiplier": float(row.get("multiplier", 0.0)),
			"reason": row.get("reason", &"") as StringName,
			"field_count": int(row.get("field_count", 0)),
			"counted_fields": int(row.get("counted_fields", 0)),
			"max_fields": int(row.get("max_fields", 0)),
		})
	return result


## Own hero skill cooldown parity rows (same source as the Hero Skills tab).
static func hero_skill_rows(world: Object, player_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world == null or not is_instance_valid(world) or not world.has_method("get_hero_skills"):
		return result
	var raw: Variant = world.call("get_hero_skills", player_id)
	if not (raw is Array):
		return result
	for entry_raw: Variant in raw as Array:
		if not (entry_raw is Dictionary):
			continue
		var entry: Dictionary = entry_raw as Dictionary
		var remaining: float = maxf(float(entry.get("cooldown_remaining", 0.0)), 0.0)
		result.append({
			"ability_id": entry.get("ability_id", &"") as StringName,
			"display_name": str(entry.get("display_name", "")),
			"cooldown": maxf(float(entry.get("cooldown", 0.0)), 0.0),
			"cooldown_remaining": remaining,
			"ready": bool(entry.get("ready", false)),
			"badge": skill_badge_text(remaining),
			"state_text": skill_state_text(entry),
		})
	return result


static func skill_badge_text(cooldown_remaining: float) -> String:
	if not is_finite(cooldown_remaining) or cooldown_remaining <= 0.0:
		return ""
	return "%ds" % maxi(1, int(ceilf(cooldown_remaining)))


static func skill_state_text(entry: Dictionary) -> String:
	var remaining: float = maxf(float(entry.get("cooldown_remaining", 0.0)), 0.0)
	if remaining > 0.0:
		return "On cooldown — %ds" % maxi(1, int(ceilf(remaining)))
	if bool(entry.get("ready", false)):
		return "Ready"
	return "Unavailable"


## Full HUD parity snapshot used by tests and HUD projections.
static func build_snapshot(world: Object, player_id: int) -> Dictionary:
	if world == null or not is_instance_valid(world):
		return {"field_slots": [] as Array[Dictionary], "passive_rows": [] as Array[Dictionary], "hero_skills": [] as Array[Dictionary]}
	var breakdown: Dictionary = {}
	if world.has_method("get_passive_income_breakdown"):
		var raw: Variant = world.call("get_passive_income_breakdown", player_id)
		if raw is Dictionary:
			breakdown = raw as Dictionary
	return {
		"field_slots": field_slots_from_breakdown(breakdown),
		"passive_rows": passive_rows_from_breakdown(breakdown),
		"hero_skills": hero_skill_rows(world, player_id),
	}
