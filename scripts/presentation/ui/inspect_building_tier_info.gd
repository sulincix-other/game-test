class_name InspectBuildingTierInfo
extends RefCounted
## Presentation-only tier/family rows for building inspect pages.
##
## Reads authored BuildingDefinitions through SkirmishContentRegistry: tier
## labels, primary upgrade paths, per-tier unit unlocks, next-tier preview and
## family-hosted research. Non-tiered buildings (no member above Tier I) get
## empty rows so existing pages stay unchanged.

const TIER_ROMAN: Array[String] = ["I", "II", "III"]


static func roman(tier: int) -> String:
	if tier >= 1 and tier <= TIER_ROMAN.size():
		return TIER_ROMAN[tier - 1]
	return str(tier)


## All definitions in [param definition]'s tier chain (same model, e.g. base
## -> Veteran -> Elite) sorted by tier; conversions such as Command Post are
## excluded; non-tiered buildings return themselves.
static func family_definitions(definition: BuildingDefinition) -> Array[BuildingDefinition]:
	var result: Array[BuildingDefinition] = []
	if definition == null:
		return result
	var family_ids: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(definition.building_id)
	if family_ids.is_empty():
		family_ids.append(definition.building_id)
	for raw_id: StringName in family_ids:
		var member: BuildingDefinition = SkirmishContentRegistry.get_building_definition(raw_id)
		if member != null and member.model_key == definition.model_key and not result.has(member):
			result.append(member)
	result.sort_custom(func(a: BuildingDefinition, b: BuildingDefinition) -> bool:
		if a.tier_level != b.tier_level:
			return a.tier_level < b.tier_level
		return String(a.building_id) < String(b.building_id)
	)
	return result


static func is_tiered(definition: BuildingDefinition) -> bool:
	if definition == null:
		return false
	if definition.tier_level > BuildingDefinition.MIN_TIER_LEVEL:
		return true
	for member: BuildingDefinition in family_definitions(definition):
		if member.tier_level > BuildingDefinition.MIN_TIER_LEVEL:
			return true
	return false


## Technologies hosted by the definition itself or any member of its upgrade
## lineage (tiers and conversions, e.g. Forgehold hosts Blacksmith research).
static func research_names(building_id: StringName) -> Array[String]:
	var names: Array[String] = []
	var host_ids: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if host_ids.is_empty():
		host_ids.append(building_id)
	for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
		var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
		if tech != null and host_ids.has(tech.required_building):
			names.append(InspectContentFormat.tech_name(tech_id))
	return names


## Display names of every building that upgrades/converts into [param building_id].
static func upgrade_source_names(building_id: StringName) -> Array[String]:
	var names: Array[String] = []
	for source_id: StringName in SkirmishContentRegistry.get_building_ids():
		var source: BuildingDefinition = SkirmishContentRegistry.get_building_definition(source_id)
		if source != null and source.get_upgrade_target_ids().has(building_id):
			names.append(InspectContentFormat.building_name(source_id))
	return names


## Subtitle suffix "Tier II of III" for tiered buildings; empty otherwise.
static func subtitle(definition: BuildingDefinition) -> String:
	if not is_tiered(definition):
		return ""
	var maximum: int = _family_max_level(family_definitions(definition))
	return "Tier %s of %s" % [roman(definition.tier_level), roman(maximum)]


## Construction-section rows: tier identity, family path and next-tier target.
static func construction_rows(definition: BuildingDefinition, display_name: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not is_tiered(definition):
		return rows
	var family: Array[BuildingDefinition] = family_definitions(definition)
	var maximum: int = _family_max_level(family)
	rows.append(_row(
		"Tier", "Tier %s of %s · %s" % [roman(definition.tier_level), roman(maximum), display_name]
	))
	var path_names: Array[String] = []
	for member: BuildingDefinition in family:
		path_names.append(_building_display_name(member))
	rows.append(_row("Tier path", " → ".join(path_names), "In-place upgrade chain for each building instance."))
	var next_def: BuildingDefinition = _next_tier_definition(definition)
	if next_def != null:
		var next_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
			definition, next_def, next_def.building_id
		)
		var next_time: float = BuildingUpgradeRules.get_upgrade_time(
			definition, next_def, next_def.building_id
		)
		rows.append(_row(
			"Next tier",
			"%s · %s · %s s" % [
				_building_display_name(next_def),
				InspectContentFormat.format_cost(next_cost),
				InspectContentFormat.fmt(next_time),
			],
			"Upgrade in place to Tier %s; keeps every lower-tier unit." % roman(next_def.tier_level)
		))
	else:
		rows.append(_row("Next tier", "None — final tier", "No further tier upgrade."))
	return rows


## Function-section rows: per-tier unlock summary and next-tier unit preview.
static func function_rows(definition: BuildingDefinition) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not is_tiered(definition):
		return rows
	var family: Array[BuildingDefinition] = family_definitions(definition)
	var summary: String = _unlock_summary(family)
	if not summary.is_empty():
		rows.append(_row(
			"Tier unlocks", summary,
			"Units available at each tier; higher tiers keep every lower-tier unit."
		))
	var next_def: BuildingDefinition = _next_tier_definition(definition)
	if next_def != null:
		var next_added: Array[String] = _added_unit_names(definition, next_def)
		if not next_added.is_empty():
			rows.append(_row(
				"Next tier unlocks", ", ".join(next_added),
				"New units unlocked by upgrading to %s." % _building_display_name(next_def)
			))
	return rows


static func _building_display_name(definition: BuildingDefinition) -> String:
	if definition == null:
		return ""
	var display_name: String = definition.display_name.strip_edges()
	if not display_name.is_empty():
		return display_name
	return InspectContentFormat.building_name(definition.building_id)


static func _row(label: String, value: String, detail: String = "") -> Dictionary:
	return {"label": label, "value": value, "detail": detail, "cost": {}}


static func _family_max_level(family: Array[BuildingDefinition]) -> int:
	var maximum: int = BuildingDefinition.MIN_TIER_LEVEL
	for member: BuildingDefinition in family:
		maximum = maxi(maximum, member.tier_level)
	return maximum


static func _next_tier_definition(definition: BuildingDefinition) -> BuildingDefinition:
	if definition == null or String(definition.upgrades_to).strip_edges().is_empty():
		return null
	var target: BuildingDefinition = SkirmishContentRegistry.get_building_definition(definition.upgrades_to)
	if target == null or target.tier_level != definition.tier_level + 1:
		return null
	return target


static func _added_unit_names(lower: BuildingDefinition, higher: BuildingDefinition) -> Array[String]:
	var names: Array[String] = []
	if lower == null or higher == null:
		return names
	for unit_id: StringName in higher.trains:
		if lower.trains.has(unit_id):
			continue
		names.append(InspectContentFormat.unit_name(unit_id))
	return names


static func _unlock_summary(family: Array[BuildingDefinition]) -> String:
	var parts: Array[String] = []
	var previous: BuildingDefinition = null
	for member: BuildingDefinition in family:
		var added: Array[String] = []
		for unit_id: StringName in member.trains:
			if previous != null and previous.trains.has(unit_id):
				continue
			added.append(InspectContentFormat.unit_name(unit_id))
		if not added.is_empty():
			var label: String = "Tier %s" % roman(member.tier_level)
			if previous != null:
				label += " adds"
			parts.append("%s: %s" % [label, ", ".join(added)])
		previous = member
	return " · ".join(parts)
