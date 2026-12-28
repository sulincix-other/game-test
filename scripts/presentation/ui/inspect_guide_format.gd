class_name InspectGuideFormat
extends RefCounted
## Shared formatting, lookup and applicability helpers for
## [InspectCharacterGuide]. Presentation only: reads live authored definitions
## and registries without touching gameplay state. Guards every lookup so a
## missing definition or malformed field never breaks an inspect page.

const TONE_POSITIVE: String = "positive"
const TONE_WARNING: String = "warning"
const TONE_DANGER: String = "danger"
const TONE_MUTED: String = "muted"
const BASE_EFFECT_KEYS: Array[String] = [
	"unit_health_multiplier", "move_speed_multiplier", "train_time_multiplier",
]
const RANGED_EFFECT_KEYS: Array[String] = [
	"ranged_damage_multiplier", "ranged_range_bonus",
]
const MELEE_EFFECT_KEYS: Array[String] = ["melee_damage_multiplier"]
const WORKER_EFFECT_KEYS: Array[String] = [
	"gather_rate_multiplier", "build_speed_multiplier",
]
const RELIC_LABELS: Dictionary = {
	"gold_income_multiplier": "Gold income",
	"move_speed_multiplier": "Unit move speed",
	"armor_multiplier": "Armor",
	"building_health_multiplier": "Building health",
	"hero_aura_radius_multiplier": "Command aura radius",
	"mana_per_second": "Mana income",
	"ranged_range_bonus": "Ranged range",
	"lifesteal_fraction": "Lifesteal",
}


static func fmt(value: float) -> String:
	return InspectContentFormat.fmt(value)


static func pct(multiplier: float) -> String:
	return InspectContentFormat.pct(multiplier)


static func cost_text(cost: Variant) -> String:
	return InspectContentFormat.format_cost(InspectContentFormat.normalize_cost(cost))


static func text_or(value: String, fallback: String) -> String:
	var cleaned: String = value.strip_edges()
	return cleaned if not cleaned.is_empty() else fallback


static func row(label: String, value: String, detail: String = "", cost: Dictionary = {}, tone: String = "") -> Dictionary:
	var out: Dictionary = {
		"label": label.strip_edges(),
		"value": value.strip_edges(),
		"detail": detail.strip_edges(),
		"cost": InspectContentFormat.normalize_cost(cost),
	}
	if not tone.is_empty():
		out["tone"] = tone
	return out


static func section(
	section_id: String, title: String, rows: Array[Dictionary], note: String = "", chips: Array[String] = []
) -> Dictionary:
	var out: Dictionary = {"id": section_id, "title": title, "rows": rows, "note": note.strip_edges()}
	if not chips.is_empty():
		out["chips"] = chips.duplicate()
	return out


static func building_name(building_id: StringName) -> String:
	if building_id == &"":
		return ""
	return InspectContentFormat.building_name(building_id)


static func unit_name(unit_id: StringName) -> String:
	if unit_id == &"":
		return ""
	return InspectContentFormat.unit_name(unit_id)


static func tech_name(tech_id: StringName) -> String:
	if tech_id == &"":
		return ""
	return InspectContentFormat.tech_name(tech_id)


static func age_name(age_id: StringName) -> String:
	if age_id == &"":
		return ""
	return InspectContentFormat.age_name(age_id)


static func humanize_tag(tag: String) -> String:
	return InspectContentFormat.humanize_tag(tag)


static func ability_summary(ability: AbilityDefinition) -> String:
	if ability == null:
		return ""
	return InspectContentFormat.ability_summary(ability)


static func action_key(action: StringName, fallback: String) -> String:
	if not InputMap.has_action(action):
		return fallback
	var labels: Array[String] = []
	for event: InputEvent in InputMap.action_get_events(action):
		var label: String = _event_key_label(event)
		if not label.is_empty() and not labels.has(label):
			labels.append(label)
	if labels.is_empty():
		return fallback
	return " / ".join(labels)


static func _event_key_label(event: InputEvent) -> String:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		var code: int = key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		var key_text: String = OS.get_keycode_string(code)
		if key_text.is_empty():
			return ""
		if key_event.ctrl_pressed:
			key_text = "Ctrl+%s" % key_text
		if key_event.alt_pressed:
			key_text = "Alt+%s" % key_text
		if key_event.shift_pressed and code != KEY_SHIFT:
			key_text = "Shift+%s" % key_text
		return key_text
	if event is InputEventMouseButton:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "LMB"
			MOUSE_BUTTON_RIGHT:
				return "RMB"
			MOUSE_BUTTON_MIDDLE:
				return "MMB"
	return ""


## Effect keys that [SkirmishTechBonuses.resolve_unit_stats] actually applies
## to [param definition]. Mirrors the resolver so the guide never advertises a
## technology that leaves the unit unchanged.
static func applicable_effect_keys(definition: UnitDefinition) -> Array[String]:
	var keys: Array[String] = []
	if definition == null:
		return keys
	keys.append_array(BASE_EFFECT_KEYS)
	if definition.gather_rate > 0.0:
		keys.append("gather_rate_multiplier")
	if definition.build_power > 0.0:
		keys.append("build_speed_multiplier")
	if definition.role == &"ranged":
		keys.append_array(RANGED_EFFECT_KEYS)
	elif definition.role == &"naval":
		if definition.attack_range > 3.0:
			keys.append_array(RANGED_EFFECT_KEYS)
		else:
			keys.append_array(MELEE_EFFECT_KEYS)
	elif definition.role == &"infantry" or definition.role == &"cavalry":
		keys.append_array(MELEE_EFFECT_KEYS)
	return keys


## Filters a stat modifier dictionary down to the keys that affect the unit,
## dropping neutral values. Keeps authored key order via effect_lines.
static func applicable_effects(definition: UnitDefinition, effects: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if not (effects is Dictionary):
		return out
	var allowed: Array[String] = applicable_effect_keys(definition)
	for raw_key: Variant in effects.keys():
		var key: String = str(raw_key)
		if not allowed.has(key):
			continue
		var raw_value: Variant = effects[raw_key]
		if not (raw_value is int or raw_value is float):
			continue
		var value: float = float(raw_value)
		if key == "train_time_multiplier":
			if is_equal_approx(value, 1.0):
				continue
		elif TechnologyDefinition.is_multiplier_key(key):
			if is_equal_approx(value, 1.0):
				continue
		elif is_zero_approx(value):
			continue
		out[key] = value
	return out


static func effect_text(effects: Dictionary) -> String:
	var lines: Array[String] = InspectContentFormat.effect_lines(effects)
	return " · ".join(lines)


## Short description of a technology's cost, host, time, age and prerequisites.
static func tech_requirement_text(tech: TechnologyDefinition) -> String:
	if tech == null:
		return ""
	var parts: Array[String] = []
	var host: String = building_name(tech.required_building)
	if not host.is_empty():
		parts.append("Research at %s" % host)
	else:
		parts.append("No host building")
	var cost: String = cost_text(tech.get_cost())
	if cost != "Free":
		parts.append(cost)
	parts.append("%s s" % fmt(tech.research_time))
	var age: String = InspectContentFormat.unlock_age_text(tech.tech_id)
	if not age.is_empty():
		parts.append(age)
	var prereq_names: Array[String] = []
	for prereq_id: StringName in tech.get_all_prerequisite_ids():
		var name: String = tech_name(prereq_id)
		if not name.is_empty():
			prereq_names.append(name)
	if not prereq_names.is_empty():
		parts.append("Requires %s" % ", ".join(prereq_names))
	return " · ".join(parts)


static func tech_age_order(tech: TechnologyDefinition) -> int:
	if tech == null:
		return 9999
	var age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(tech.tech_id)
	return age.order if age != null else 0


static func age_order_for_item(item_id: StringName) -> int:
	var age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(item_id)
	return age.order if age != null else 0


static func building_trains(definition: BuildingDefinition, unit_id: StringName) -> bool:
	return definition != null and definition.trains.has(unit_id)


static func train_host_names(unit_id: StringName) -> Array[String]:
	var names: Array[String] = []
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if building_trains(definition, unit_id):
			names.append(building_name(building_id))
	return names


## "Requires Town Center, Barracks" or "No prerequisites".
static func prerequisite_text(definition: BuildingDefinition) -> String:
	if definition == null:
		return ""
	var names: Array[String] = []
	for prereq_id: StringName in definition.prerequisite_buildings:
		var name: String = building_name(prereq_id)
		if not name.is_empty():
			names.append(name)
	if names.is_empty():
		return "No prerequisites"
	return "Requires %s" % ", ".join(names)


## Transport cargo progression computed from live data: base capacity plus each
## authored transport technology bonus sorted ascending (e.g. 5 → 8 → 12).
static func transport_capacity_progression(definition: UnitDefinition) -> Dictionary:
	var base_capacity: int = TransportRules.get_base_capacity(definition)
	var bonuses: Array[int] = []
	for raw_tech_id: Variant in SkirmishContentRegistry.get_technology_ids():
		var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(raw_tech_id as StringName)
		if tech != null and tech.transport_capacity_bonus > 0:
			bonuses.append(tech.transport_capacity_bonus)
	bonuses.sort()
	var steps: Array[int] = [base_capacity]
	var running: int = base_capacity
	for bonus: int in bonuses:
		running = mini(running + bonus, TransportRules.MAX_TRANSPORT_CAPACITY)
		steps.append(running)
	var step_texts: Array[String] = []
	for step: int in steps:
		step_texts.append(str(step))
	return {
		"base": base_capacity,
		"bonuses": bonuses,
		"steps": steps,
		"chain": " → ".join(step_texts),
		"max": TransportRules.MAX_TRANSPORT_CAPACITY,
	}


static func transport_capacity_detail(definition: UnitDefinition, tech_names: Array[String] = []) -> String:
	var progression: Dictionary = transport_capacity_progression(definition)
	var parts: Array[String] = []
	for index: int in range((progression["bonuses"] as Array[int]).size()):
		var bonus: int = (progression["bonuses"] as Array[int])[index]
		var tech_name: String = tech_names[index] if index < tech_names.size() else "Transport upgrade"
		parts.append("%s +%d" % [tech_name, bonus])
	var upgrade_text: String = ", ".join(parts) if not parts.is_empty() else "No transport technologies authored"
	return "Current capacity chain %s (%d base slots; %s; cap %d). Only land non-siege, non-hero units can board; heroes, siege weapons and ships cannot." % [
		str(progression["chain"]), int(progression["base"]), upgrade_text, int(progression["max"]),
	]


static func formation_label(formation: StringName) -> String:
	match formation:
		&"line":
			return "Line"
		&"column":
			return "Column"
		&"wedge":
			return "Wedge"
		&"shield_wall":
			return "Shield Wall"
		&"loose":
			return "Loose"
	return String(formation).capitalize() if formation != &"" else "Line"


static func role_label(role: StringName) -> String:
	match role:
		&"worker":
			return "Worker"
		&"infantry":
			return "Infantry"
		&"ranged":
			return "Ranged"
		&"cavalry":
			return "Cavalry"
		&"siege":
			return "Siege"
		&"support":
			return "Support"
		&"naval":
			return "Naval"
		&"hero":
			return "Hero"
	return String(role).capitalize() if role != &"" else "Unit"


static func relic_bonus_text(relic: RelicDefinition) -> String:
	if relic == null:
		return ""
	var bonuses: Dictionary = relic.get_bonuses()
	var parts: Array[String] = []
	for raw_key: Variant in bonuses.keys():
		var key: String = str(raw_key)
		var value: float = float(bonuses[raw_key])
		var label: String = str(RELIC_LABELS.get(key, humanize_tag(key)))
		if key == "ranged_range_bonus":
			parts.append("%s +%s m" % [label, fmt(value)])
		elif key == "mana_per_second":
			parts.append("%s +%s /s" % [label, fmt(value)])
		elif key == "lifesteal_fraction":
			parts.append("%s +%d%%" % [label, int(roundf(value * 100.0))])
		else:
			parts.append("%s %s" % [label, pct(1.0 + value)])
	return ", ".join(parts) if not parts.is_empty() else "No bonus"


# --- Upgrade sections ---------------------------------------------------------

## "How to upgrade & improve" rows for a unit. All paths come from live data:
## ages (perks + unlock), technologies (applicable stat modifiers, unlocks and
## transport capacity), host building upgrade chains, Worker specializations.
static func build_unit_upgrades_section(unit_id: StringName, definition: UnitDefinition) -> Dictionary:
	var rows: Array[Dictionary] = []
	if definition == null:
		return section("guide_upgrades", "HOW TO UPGRADE & IMPROVE", rows, "")
	var unlock_age: String = InspectContentFormat.unlock_age_text(unit_id)
	rows.append(row(
		"Unlock age", unlock_age,
		"Advance at the Town Center to unlock this unit; later age perks apply automatically to living and new units."
	))
	var applied_age_perks: int = 0
	for raw_age_id: Variant in SkirmishContentRegistry.get_age_ids():
		var age: AgeDefinition = SkirmishContentRegistry.get_age_definition(raw_age_id as StringName)
		if age == null:
			continue
		var effects: Dictionary = applicable_effects(definition, age.get_perk_effects())
		if effects.is_empty():
			continue
		var age_unlocks: bool = age.unlocked_units.has(unit_id)
		if not age_unlocks and age.order < age_order_for_item(unit_id):
			continue
		var value: String = effect_text(effects)
		if age_unlocks:
			value = "Unlocks this unit · %s" % value
		rows.append(row(age.display_name, value, "Age perk applied on advance (population +%d)." % age.population_bonus, {}, TONE_POSITIVE))
		applied_age_perks += 1
	if applied_age_perks == 0:
		rows.append(row("Age perks", "No later age modifies this unit's stats", "Later ages may still unlock its host buildings or related technologies."))
	var tech_rows: int = 0
	var transport_rows: Array[Dictionary] = []
	for raw_tech_id: Variant in SkirmishContentRegistry.get_technology_ids():
		var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(raw_tech_id as StringName)
		if tech == null:
			continue
		var value_parts: Array[String] = []
		var effects: Dictionary = applicable_effects(definition, tech.stat_modifiers)
		if not effects.is_empty():
			value_parts.append(effect_text(effects))
		if tech.unlocked_units.has(unit_id):
			value_parts.append("Unlocks this unit")
		if tech.transport_capacity_bonus > 0 and (definition.is_transport() or definition.transport_capacity > 0):
			value_parts.append("Transport capacity +%d slots" % tech.transport_capacity_bonus)
		if value_parts.is_empty():
			continue
		var cost: Dictionary = tech.get_cost()
		var detail: String = tech_requirement_text(tech)
		if not tech.description.strip_edges().is_empty():
			detail = "%s. %s" % [tech.description.strip_edges(), detail]
		var tech_row: Dictionary = row(tech.display_name, " · ".join(value_parts), detail, cost)
		if tech.transport_capacity_bonus > 0:
			transport_rows.append(tech_row)
		else:
			rows.append(tech_row)
		tech_rows += 1
	if definition.is_transport() or definition.transport_capacity > 0:
		var base_capacity: int = TransportRules.get_base_capacity(definition)
		rows.append(row(
			"Transport capacity", "%d base slots (max %d)" % [base_capacity, TransportRules.MAX_TRANSPORT_CAPACITY],
			"Researched transport technologies add slots additively: base %d, then +3 and +4. Only land non-siege, non-hero units can board."
			% base_capacity,
			{}, TONE_POSITIVE
		))
		for transport_row: Dictionary in transport_rows:
			rows.append(transport_row)
		tech_rows += transport_rows.size()
	if tech_rows == 0:
		rows.append(row("Technologies", "No technology modifies this unit directly", "Use age perks and host building upgrades to strengthen its army."))
	var host_rows: int = 0
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		var host: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if host == null or not host.trains.has(unit_id):
			continue
		var targets: Array[StringName] = host.get_upgrade_target_ids()
		if targets.is_empty():
			continue
		var target_names: Array[String] = []
		for target_id: StringName in targets:
			target_names.append(building_name(target_id))
		rows.append(row(
			"Host upgrade: %s" % host.display_name, "Upgrades to %s" % ", ".join(target_names),
			"Upgrade this host in place from its Upgrade tab to open higher-tier units and technologies at the same building."
		))
		host_rows += 1
	if host_rows == 0:
		rows.append(row("Host upgrades", "Host building has no in-place upgrade", "Direct training stays at its current host building tier."))
	if definition.role == &"worker" and not definition.is_naval():
		for raw_spec_id: Variant in SkirmishContentRegistry.get_worker_specialization_ids():
			var spec: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(raw_spec_id as StringName)
			if spec == null:
				continue
			var spec_cost: Dictionary = spec.get_cost()
			rows.append(row(
				spec.display_name, spec.get_bonus_summary(),
				"Drawback: %s. Fee: %s. Worker tab: one specialization per Worker, instant, permanent, cannot be changed; returns no refund."
				% [spec.get_drawback_summary(), cost_text(spec_cost)],
				spec_cost
			))
		rows.append(row(
			"Worker drill", "Convert this Worker into a soldier",
			"Worker tab drill tile at a completed military building: %d%% cost, %d%% train time, consumes the Worker and returns carried resources."
			% [int(roundf(SkirmishWorld.DRILL_COST_MULTIPLIER * 100.0)), int(roundf(SkirmishWorld.DRILL_TIME_MULTIPLIER * 100.0))]
		))
	var note: String = "Upgrade rows only list effects that the live tech resolver applies to this unit. Click any technology, age or host tile to inspect it."
	return section("guide_upgrades", "HOW TO UPGRADE & IMPROVE", rows, note)


## "How to improve this hero": hero levels/XP, ability unlock levels, relics,
## aura, and army-wide age/technology scaling resolved through the hero unit.
static func build_hero_upgrades_section(
	hero_id: StringName, hero: HeroDefinition, hero_view: UnitDefinition
) -> Dictionary:
	var rows: Array[Dictionary] = []
	if hero == null:
		return section("guide_upgrades", "HOW TO UPGRADE & IMPROVE", rows, "")
	rows.append(row(
		"Level & skills", "Level 1 to %d · see HERO PROGRESSION" % hero.max_level,
		"Kill units (%d XP), buildings (%d XP), capture sites (%d XP) and complete objectives (%d XP) to level up; each level adds health, attack damage and armor. Class ability unlock levels are listed in HERO PROGRESSION."
		% [
			HeroRpgRules.XP_KILL_UNIT, HeroRpgRules.XP_KILL_BUILDING,
			HeroRpgRules.XP_SITE_CAPTURE, HeroRpgRules.XP_OBJECTIVE,
		]
	))
	if hero.has_command_aura():
		var aura_relics: Array[String] = []
		for relic: RelicDefinition in _relic_definitions():
			if relic.get_bonuses().has("hero_aura_radius_multiplier"):
				aura_relics.append("%s (+%d%% radius)" % [
					relic.display_name, int(roundf(float(relic.get_bonuses()["hero_aura_radius_multiplier"]) * 100.0)),
				])
		rows.append(row(
			"Command aura", "Radius %s m · +%s morale · ×%s allied damage" % [
				fmt(hero.command_aura_radius), fmt(hero.command_aura_morale_bonus), fmt(hero.command_aura_damage_multiplier),
			],
			"Passive aura boosts nearby allied units (not the hero). Relic upgrades: %s." % text_or(", ".join(aura_relics), "none")
		))
	var pickup_text: String = "Carry within %s m for %s s to equip; %d slots; drops on death; one world copy per relic." % [
		fmt(HeroRpgRules.PICKUP_RADIUS), fmt(HeroRpgRules.PICKUP_CHANNEL_SECONDS), hero.relic_slots,
	]
	var relic_rows: int = 0
	for relic: RelicDefinition in _relic_definitions():
		var source: String = "Temple relic" if relic.is_temple_relic() else "Map collectible"
		var starting: bool = hero.starting_relic_ids.has(relic.relic_id)
		var detail: String = "%s · %s" % [source, pickup_text]
		if starting:
			detail = "Starting relic for this hero · %s" % detail
		rows.append(row(
			"Relic: %s" % relic.display_name, relic_bonus_text(relic), detail,
			{}, TONE_POSITIVE if starting else ""
		))
		relic_rows += 1
	if relic_rows == 0:
		rows.append(row("Relics", "No relic definitions found", "Relic pickups are unavailable until content data loads."))
	if hero_view != null:
		var tech_parts: Array[String] = []
		for raw_tech_id: Variant in SkirmishContentRegistry.get_technology_ids():
			var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(raw_tech_id as StringName)
			if tech == null:
				continue
			var effects: Dictionary = applicable_effects(hero_view, tech.stat_modifiers)
			if effects.is_empty():
				continue
			tech_parts.append("%s: %s (%s)" % [tech.display_name, effect_text(effects), tech_requirement_text(tech)])
		rows.append(row(
			"Army technologies", text_or("; ".join(tech_parts), "No technology modifies the hero's unit stats"),
			"Resolved through the hero's unit role (%s). Technologies also upgrade the army fighting beside the hero." % role_label(hero_view.role)
		))
	var recall_cost: Dictionary = hero.get_recall_cost()
	rows.append(row(
		"Recall", cost_text(recall_cost),
		"Completed Town Center → Hero tab → Recall tile. A fallen hero keeps level, XP and unlocked abilities; equipped relics drop at the fall position and must be recovered.",
		recall_cost
	))
	var note: String = "Level/XP and class ability unlock levels live under HERO PROGRESSION; equipped relic pickup and drop rules under RELICS & LOOT. Rows here cover relic effects to collect, aura synergy, army technology scaling and recall."
	return section("guide_upgrades", "HOW TO UPGRADE & IMPROVE", rows, note)


static func _relic_definitions() -> Array[RelicDefinition]:
	var out: Array[RelicDefinition] = []
	var raw: Dictionary = HeroRpgService.load_relic_definitions()
	var ids: Array = raw.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	for raw_id: Variant in ids:
		var relic: RelicDefinition = raw[raw_id] as RelicDefinition
		if relic != null:
			out.append(relic)
	return out
