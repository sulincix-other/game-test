class_name InspectTransportInfo
extends RefCounted
## Transport/unarmed-hull inspect text helpers split out of
## [InspectContentBuilder] to keep that script inside the line budget. All
## numbers come from live definitions and technologies.


static func is_transport_like(definition: UnitDefinition) -> bool:
	if definition == null:
		return false
	return definition.is_transport() or definition.transport_capacity > 0 or definition.tags.has(&"transport")


static func _row(label: String, value: String, detail: String = "") -> Dictionary:
	return {"label": label, "value": value, "detail": detail, "cost": {}}


## Accurate summary for troop transports / unarmed naval hulls; "" otherwise.
static func summary_text(definition: UnitDefinition) -> String:
	if is_transport_like(definition):
		var progression: Dictionary = InspectGuideFormat.transport_capacity_progression(definition)
		return (
			"Unarmed non-siege troop transport. Embark land non-siege units, ferry them across water and land them on a shore, Dock or ford. "
			+ "Cargo capacity %s slots (base %d, upgrades to %d); it cannot attack and does not fight."
			% [str(progression["chain"]), int(progression["base"]), int(progression["max"])]
		)
	if definition.attack_damage <= 0.0 and definition.role == &"naval":
		return "Unarmed naval vessel that cannot attack; it supports the fleet instead of fighting."
	return ""


## Combat & attributes rows for unarmed units (never shows Attack damage 0,
## range, interval or DPS for a hull without a weapon).
static func unarmed_combat_rows(definition: UnitDefinition) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [
		_row("Health", InspectContentFormat.fmt(definition.max_health)),
		_row("Attack", "Unarmed", "This unit has no weapon and cannot attack; it is not a combat ship."),
	]
	if is_transport_like(definition):
		rows.append(_row(
			"Siege", "Non-siege",
			"Does not qualify as a siege attacker; cannot damage fortified walls or gates."
		))
	rows.append(_row("Armor type", String(definition.armor_type).capitalize()))
	rows.append(_row("Move speed", "%s m/s" % InspectContentFormat.fmt(definition.move_speed)))
	rows.append(_row("Vision", "%s m" % InspectContentFormat.fmt(definition.vision_range)))
	return rows


## Cargo & embark / landing rows for transports ("" empty when not a transport).
static func transport_stat_rows(definition: UnitDefinition) -> Array[Dictionary]:
	if not is_transport_like(definition):
		return [] as Array[Dictionary]
	var progression: Dictionary = InspectGuideFormat.transport_capacity_progression(definition)
	var bonus_pairs: Array[Dictionary] = []
	for raw_tech_id: Variant in SkirmishContentRegistry.get_technology_ids():
		var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(raw_tech_id as StringName)
		if tech != null and tech.transport_capacity_bonus > 0:
			bonus_pairs.append({"bonus": tech.transport_capacity_bonus, "name": tech.display_name})
	bonus_pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["bonus"]) < int(b["bonus"]))
	var tech_names: Array[String] = []
	for pair: Dictionary in bonus_pairs:
		tech_names.append(str(pair["name"]))
	return [
		_row(
			"Cargo & embark", "%s land units" % str(progression["chain"]),
			InspectGuideFormat.transport_capacity_detail(definition, tech_names)
			+ " Cargo upgrades: base %s." % str(progression["chain"])
		),
		_row(
			"Landing", "Shore, Dock or ford",
			"Unloads the next embarked passenger with saved health; with no passengers the transport lands itself at a valid landing point. Right-click water to move, right-click a friendly ship to embark."
		),
	]
