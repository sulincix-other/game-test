class_name SkirmishInspectLiveFields
extends RefCounted
## Pure presentation helper that enriches HUD inspect targets with live values
## read from the authoritative world facade:
##  - `passive_income`: `{active, effective_rate, summary, ...}` for buildings
##    with authored passive income (Farm/Mill Field aura, Market/Bazaar/
##    Caravanserai trade network, Shipyard fishing fleet, ...), resolved from
##    `get_passive_income_breakdown(local_player_id)` rows.
##  - `health_base_max` / `health_effective_max` / `health_note`: when the live
##    effective max health differs from the definition base (nation/relic/tech
##    building HP modifiers).
## Never mutates gameplay state; missing world/APIs simply add nothing.

const HP_EPSILON: float = 0.01
const RATE_EPSILON: float = 0.000001


## Enriches [param target] in place for building [param building_id].
## [param entity_id] selects the concrete owned building entity when known
## (0 = auto-resolve the local player's first building with that id).
## [param effective_hp_max] is the live max health of the selected entity
## (0 = unknown; health fields are only added when it differs from the base).
static func enrich_building_target(
	target: Dictionary,
	world: Variant,
	local_player_id: int,
	building_id: StringName,
	entity_id: int = 0,
	effective_hp_max: float = 0.0
) -> void:
	if target.is_empty() or building_id == &"":
		return
	var world_ok: bool = world != null and is_instance_valid(world)
	var definition: BuildingDefinition = _lookup_definition(world, building_id)
	if _definition_has_passive_income(definition):
		var resolved_id: int = entity_id
		if resolved_id <= 0 and world_ok:
			resolved_id = resolve_entity_id(world, local_player_id, building_id)
		var passive: Dictionary = build_passive_income_dict(world, local_player_id, building_id, definition, resolved_id)
		if not passive.is_empty():
			target["passive_income"] = passive
	if definition != null and effective_hp_max > 0.0 and is_finite(effective_hp_max):
		if absf(effective_hp_max - definition.max_health) > HP_EPSILON:
			target["health_base_max"] = definition.max_health
			target["health_effective_max"] = effective_hp_max
			target["health_note"] = build_health_note(world, local_player_id, definition, effective_hp_max)


## First own building entity id matching [param building_id] (0 when absent).
static func resolve_entity_id(world: Variant, local_player_id: int, building_id: StringName) -> int:
	if world == null or not is_instance_valid(world) or not world.has_method("get_buildings"):
		return 0
	var raw: Variant = world.call("get_buildings", local_player_id)
	if not (raw is Array):
		return 0
	for entry: Variant in raw as Array:
		if entry == null or not (entry is Object) or not is_instance_valid(entry as Object):
			continue
		var obj: Object = entry as Object
		var def: Variant = null
		if obj.has_method("get_definition"):
			def = obj.call("get_definition")
		if def == null:
			continue
		var def_id: StringName = StringName(str(def.get("building_id"))) if def is Object else &""
		if def_id != building_id:
			continue
		var raw_id: Variant = obj.get("entity_id")
		if raw_id is int or raw_id is float:
			return int(raw_id)
	return 0


## Builds the live `passive_income` contract for a building target. Uses the
## concrete breakdown row when the entity exists (or a row for the same
## building id exists), else falls back to a deterministic data preview.
static func build_passive_income_dict(
	world: Variant, local_player_id: int, building_id: StringName,
	definition: BuildingDefinition, entity_id: int = 0
) -> Dictionary:
	if definition == null:
		return {}
	var resource_kind: StringName = PassiveIncomeRules.RESOURCE_GOLD
	if definition.income_food_per_second > 0.0:
		resource_kind = PassiveIncomeRules.RESOURCE_FOOD
	elif definition.income_gold_per_second > 0.0:
		resource_kind = PassiveIncomeRules.RESOURCE_GOLD
	else:
		return {}
	var row: Dictionary = {}
	if world != null and is_instance_valid(world) and world.has_method("get_passive_income_breakdown"):
		var raw_breakdown: Variant = world.call("get_passive_income_breakdown", local_player_id)
		if raw_breakdown is Dictionary:
			var rows: Array = (raw_breakdown as Dictionary).get("rows", []) as Array
			if entity_id > 0:
				row = PassiveIncomeRules.find_breakdown_row(
					rows, PassiveIncomeRules.SOURCE_KIND_BUILDING, building_id, resource_kind, entity_id
				)
			elif building_id != &"":
				for raw_row: Variant in rows:
					if not (raw_row is Dictionary):
						continue
					var candidate: Dictionary = raw_row as Dictionary
					if candidate.get("source_kind") != PassiveIncomeRules.SOURCE_KIND_BUILDING:
						continue
					if candidate.get("source_id") != building_id:
						continue
					if candidate.get("resource_kind") != resource_kind:
						continue
					row = candidate
					break
	if not row.is_empty():
		return _row_contract(row, resource_kind, false)
	var context: Dictionary = {}
	if definition.income_condition_kind == PassiveIncomeRules.KIND_FIELD_AURA:
		context = {
			"aura_radius": definition.income_field_aura_radius,
			"bonus_per_extra": definition.income_field_bonus_per_extra,
			"max_fields": definition.income_field_max_fields,
			"field_count": 0,
		}
	var computed: Dictionary = PassiveIncomeRules.compute_building_income(definition, resource_kind, context)
	var preview: Dictionary = computed.duplicate(true)
	preview["resource_kind"] = resource_kind
	preview["condition_rate"] = float(computed.get("condition_rate", 0.0))
	preview["effective_rate"] = 0.0
	preview["active"] = false
	preview["aura_radius"] = definition.income_field_aura_radius
	preview["max_fields"] = definition.income_field_max_fields
	# A preview without an owned entity cannot know live conditions; keep the
	# status honest instead of claiming an active payout.
	preview["summary"] = PassiveIncomeRules.format_rate_line(resource_kind, computed)
	return _row_contract(preview, resource_kind, true)


static func _row_contract(row: Dictionary, resource_kind: StringName, is_preview: bool) -> Dictionary:
	var active: bool = bool(row.get("active", false))
	var effective: float = float(row.get("effective_rate", 0.0))
	if active and effective < RATE_EPSILON:
		effective = 0.0
	var contract: Dictionary = {
		"active": active,
		"effective_rate": effective,
		"condition_rate": float(row.get("condition_rate", 0.0)),
		"base_rate": float(row.get("base_rate", 0.0)),
		"resource_kind": row.get("resource_kind", resource_kind) as StringName,
		"multiplier": float(row.get("multiplier", 0.0)),
		"player_multiplier": float(row.get("player_multiplier", 1.0)),
		"field_count": int(row.get("field_count", 0)),
		"counted_fields": int(row.get("counted_fields", 0)),
		"max_fields": int(row.get("max_fields", 0)),
		"aura_radius": float(row.get("aura_radius", 0.0)),
		"condition_kind": row.get("condition_kind", &"") as StringName,
		"reason": row.get("reason", &"") as StringName,
		"message": str(row.get("message", "")),
		"condition_text": str(row.get("condition_text", "")),
		"preview": is_preview,
	}
	var source: Dictionary = row.duplicate(true)
	source["active"] = active
	source["effective_rate"] = effective
	var summary: String = PassiveIncomeRules.format_rate_line(resource_kind, source)
	if is_preview:
		summary = "Preview (not built yet) — %s" % summary
	contract["summary"] = summary
	return contract


## Human-readable health delta note, e.g. "Base 420 · nation -10% → 378".
static func build_health_note(
	world: Variant, local_player_id: int, definition: BuildingDefinition, effective_hp_max: float
) -> String:
	var base_max: float = definition.max_health
	var parts: PackedStringArray = PackedStringArray()
	var nation_multiplier: float = 1.0
	if world != null and is_instance_valid(world) and world.has_method("get_nation_building_hp_multiplier"):
		var raw: Variant = world.call("get_nation_building_hp_multiplier", local_player_id)
		if raw is float or raw is int:
			nation_multiplier = float(raw)
	if absf(nation_multiplier - 1.0) > 0.005:
		parts.append("nation %s" % _signed_percent(roundi((nation_multiplier - 1.0) * 100.0)))
	var expected_after_nation: float = base_max * nation_multiplier
	if expected_after_nation > 0.0:
		var remaining_ratio: float = effective_hp_max / expected_after_nation
		if absf(remaining_ratio - 1.0) > 0.005:
			parts.append("relic/tech %s" % _signed_percent(roundi((remaining_ratio - 1.0) * 100.0)))
	if parts.is_empty():
		parts.append("nation/relic modifiers")
	return "Base %d · %s → %d" % [roundi(base_max), ", ".join(parts), roundi(effective_hp_max)]


static func _signed_percent(percent: int) -> String:
	if percent >= 0:
		return "+%d%%" % percent
	return "-%d%%" % absi(percent)


static func _definition_has_passive_income(definition: BuildingDefinition) -> bool:
	if definition == null:
		return false
	return definition.income_food_per_second > 0.0 or definition.income_gold_per_second > 0.0


static func _lookup_definition(world: Variant, building_id: StringName) -> BuildingDefinition:
	if world != null and is_instance_valid(world) and world.has_method("get_building_definition"):
		var raw: Variant = world.call("get_building_definition", building_id)
		if raw is BuildingDefinition:
			return raw as BuildingDefinition
	return _registry_definition(building_id)


static func _registry_definition(building_id: StringName) -> BuildingDefinition:
	# Definition registry is the trusted content source when no world exists.
	var raw: Variant = SkirmishContentRegistry.get_building_definition(building_id)
	return raw as BuildingDefinition if raw is BuildingDefinition else null
