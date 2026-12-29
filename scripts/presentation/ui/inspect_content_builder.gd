class_name InspectContentBuilder
extends RefCounted
## Data-driven page builder for the full-screen [InspectOverlay].
##
## Presentation only: turns an inspect target dictionary
## `{"kind", "id", ...optional context...}` into a plain page dictionary
## (`kicker`, `title`, `subtitle`, `summary`, `icon_key`, `sections`, `footer`).
## Every number comes from live authored definitions and registries
## (SkirmishContentRegistry, NationRegistry, NationHeroCatalog, HeroSkillRules
## and the ability resources in `res://data/abilities`). Optional target keys:
## - `cost_override`: effective cost computed by the HUD (nation Worker mix).
## - `selection`: current HUD selection snapshot (HP, status, owner, ...).
## - `state`, `state_text`: live tile status (researched, researching, ...).
## - `drill`: drill cost/time/host info for a worker drill tile.
## - `upgrade_from_id`: source building id for an upgrade tile.
## - `final_age`: true when an age tile represents the highest age.
## Missing definitions never crash: they return a readable fallback page.

const ROLE_LABELS: Dictionary = {
	&"worker": "Worker", &"infantry": "Infantry", &"ranged": "Ranged",
	&"cavalry": "Cavalry", &"siege": "Siege", &"support": "Support", &"naval": "Naval",
}
const ROLE_DESCRIPTIONS: Dictionary = {
	&"worker": "Gathers wood, stone, gold and food, constructs and repairs buildings, and can specialize at a Worker tab.",
	&"infantry": "Front-line melee soldier that holds the line and screens ranged and siege units.",
	&"ranged": "Ranged attacker that damages enemies from a distance and punishes light targets.",
	&"cavalry": "Fast mounted fighter that flanks ranged units, siege engines and exposed workers.",
	&"siege": "Siege engine built to break fortifications, walls and buildings from long range.",
	&"support": "Support unit that heals, converts or aids nearby allies.",
	&"naval": "Naval vessel that patrols water, escorts fishing boats and controls the shoreline.",
}
const HERO_CLASS_DESCRIPTIONS: Dictionary = {
	&"knight": "Durable front-line champion with strong melee staying power.",
	&"ranger": "Mobile ranged skirmisher with a strong aimed shot.",
	&"rogue": "Fast flanker that hunts vulnerable targets.",
	&"commander": "Inspires nearby units with a command aura and warband support skills.",
}
const HERO_SKILL_KEY_ACTIONS: Dictionary = {
	&"ability.warhorse": &"hero_skill_mount",
	&"ability.mend_allies": &"hero_skill_mend",
	&"ability.call_retinue": &"hero_skill_retinue",
}
const NATION_SKILL_KEY_ACTION: StringName = &"hero_skill_nation"
const FOOTER_TEXT: String = "Right-click any command tile or selection card to open this page. Esc or Close returns to the match."


# --- Public API ---------------------------------------------------------------

## Builds a full inspect page for [param target]. Always returns a dictionary
## with a readable title; `ok` is false for missing definitions/unknown kinds.
static func build(target: Dictionary) -> Dictionary:
	var kind: StringName = StringName(str(target.get("kind", &"")))
	var id: StringName = StringName(str(target.get("id", &"")))
	match kind:
		&"unit":
			return _build_unit(id, target)
		&"hero":
			return _build_hero(id, target)
		&"building":
			return _build_building(id, target)
		&"technology":
			return _build_technology(id, target)
		&"age":
			return _build_age(id, target)
		&"ability":
			return _build_ability(id, target)
		&"specialization":
			return _build_specialization(id, target)
		&"recall":
			return _build_recall(id, target)
		&"resource":
			return _build_resource_page(target)
		&"selection":
			return _build_selection_page(target)
		&"relic", &"relic_pickup":
			return InspectHeroRpgPages.build_relic(id, target)
	if id == &"":
		return _missing_page(kind, &"", target, "No selection or entry to inspect.")
	return _missing_page(kind, id, target, "No inspect page is registered for this entry.")


## Flattens every visible text of [param page] into one string (tests/tooltips).
static func flatten_page_text(page: Dictionary) -> String:
	var parts: Array[String] = []
	for key: String in ["kicker", "title", "subtitle", "summary"]:
		var text: String = str(page.get(key, "")).strip_edges()
		if not text.is_empty():
			parts.append(text)
	for raw_section: Variant in page.get("sections", []) as Array:
		if not (raw_section is Dictionary):
			continue
		var section: Dictionary = raw_section as Dictionary
		parts.append(str(section.get("title", "")))
		var note: String = str(section.get("note", "")).strip_edges()
		if not note.is_empty():
			parts.append(note)
		for raw_row: Variant in section.get("rows", []) as Array:
			if not (raw_row is Dictionary):
				continue
			var row: Dictionary = raw_row as Dictionary
			for row_key: String in ["label", "value", "detail"]:
				var row_text: String = str(row.get(row_key, "")).strip_edges()
				if not row_text.is_empty():
					parts.append(row_text)
	return "\n".join(parts)


# --- Page / section / row helpers --------------------------------------------

static func _page(
	kind: StringName, id: String, kicker: String, title: String, subtitle: String,
	summary: String, icon_key: StringName, sections: Array[Dictionary]
) -> Dictionary:
	var safe_icon: StringName = icon_key if icon_key != &"" else &"action.help"
	return {
		"ok": true,
		"missing_definition": false,
		"kind": kind,
		"id": id,
		"kicker": kicker,
		"title": title,
		"subtitle": subtitle,
		"summary": summary,
		"icon_key": safe_icon,
		"thumbnail_key": safe_icon,
		"sections": sections,
		"footer": FOOTER_TEXT,
	}


static func _section(
	section_id: String, title: String, rows: Array[Dictionary], note: String = ""
) -> Dictionary:
	return {"id": section_id, "title": title, "rows": rows, "note": note}


static func _row(label: String, value: String, detail: String = "", cost: Dictionary = {}) -> Dictionary:
	return {"label": label, "value": value, "detail": detail, "cost": cost}


static func _missing_page(
	kind: StringName, id: StringName, target: Dictionary, reason: String
) -> Dictionary:
	var title_text: String = InspectContentFormat.humanize_id(String(id))
	if title_text.is_empty():
		title_text = "Details"
	var icon_raw: Variant = target.get("icon_key", &"action.help")
	var icon_key: StringName = StringName(str(icon_raw)) if str(icon_raw) != "" else &"action.help"
	var rows: Array[Dictionary] = []
	if id != &"":
		rows.append(_row("Entry", String(id)))
	if target.has("state_text") and not str(target.get("state_text", "")).strip_edges().is_empty():
		rows.append(_row("Status", str(target.get("state_text", "")).strip_edges()))
	var sections: Array[Dictionary] = []
	if not rows.is_empty():
		sections.append(_section("entry", "ENTRY", rows))
	var page: Dictionary = _page(kind, String(id), "INSPECT", title_text, "Entry details", reason, icon_key, sections)
	page["ok"] = false
	page["missing_definition"] = true
	return page


# --- Unit pages ---------------------------------------------------------------

static func _bonus_damage_text(bonuses: Dictionary) -> String:
	var parts: Array[String] = []
	for raw_tag: Variant in bonuses.keys():
		var tag: String = str(raw_tag)
		var multiplier: float = float(bonuses[raw_tag])
		if is_equal_approx(multiplier, 1.0):
			continue
		parts.append("%s ×%s" % [InspectContentFormat.humanize_tag(tag), InspectContentFormat.fmt(multiplier)])
	return ", ".join(parts)


static func _train_host_names(unit_id: StringName) -> Array[String]:
	var names: Array[String] = []
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition != null and definition.trains.has(unit_id):
			names.append(InspectContentFormat.building_name(building_id))
	return names


static func _unit_summary(definition: UnitDefinition) -> String:
	var role: StringName = definition.role
	var text: String = str(ROLE_DESCRIPTIONS.get(role, "A %s unit." % String(role)))
	var special_summary: String = InspectTransportInfo.summary_text(definition)
	if not special_summary.is_empty():
		text = special_summary
	var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(definition.unit_id)
	if owner_nation != null:
		text += " Unique to %s." % InspectContentFormat.owner_nation_name(definition.unit_id)
	return text


static func _unit_extra_sections(definition: UnitDefinition, target: Dictionary) -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	var bonus_text: String = _bonus_damage_text(definition.bonus_damage_by_tag)
	if not bonus_text.is_empty():
		sections.append(_section("bonuses", "BONUS DAMAGE", [
			_row("Bonus damage by tag", bonus_text, "Outgoing damage multiplier against defenders carrying these tags."),
		]))
	if definition.damage_multiplier_vs_naval > 1.0:
		sections.append(_section("naval_bonus", "NAVAL BONUS", [
			_row("Damage vs naval", "×%s" % InspectContentFormat.fmt(definition.damage_multiplier_vs_naval)),
		]))
	var ability_rows: Array[Dictionary] = []
	for ability_id: StringName in definition.ability_ids:
		var ability: AbilityDefinition = InspectContentFormat.load_ability(ability_id)
		if ability != null:
			ability_rows.append(_row(ability.display_name, InspectContentFormat.ability_summary(ability), ability.description))
		else:
			ability_rows.append(_row(InspectContentFormat.humanize_id(String(ability_id)), String(ability_id)))
	if not ability_rows.is_empty():
		sections.append(_section("abilities", "ABILITIES", ability_rows))
	var stat_rows: Array[Dictionary] = []
	if definition.gather_rate > 0.0:
		stat_rows.append(_row("Gather rate", "%s /s" % InspectContentFormat.fmt(definition.gather_rate)))
	if definition.carry_capacity > 0:
		stat_rows.append(_row("Carry capacity", str(definition.carry_capacity)))
	if definition.build_power > 0.0:
		stat_rows.append(_row("Build power", InspectContentFormat.fmt(definition.build_power)))
	elif definition.role == &"worker":
		stat_rows.append(_row("Build power", "Cannot construct"))
	if definition.movement_domain == &"naval":
		stat_rows.append(_row("Movement domain", "Naval (water only)"))
	if definition.trade_gold_per_second > 0.0:
		stat_rows.append(_row("Trade income", "+%s gold /s" % InspectContentFormat.fmt(definition.trade_gold_per_second),
			PassiveIncomeRules.describe_condition(definition.trade_income_condition)))
	if definition.can_convert:
		stat_rows.append(_row(
			"Conversion",
			"%s m range · %s s channel · %s s converted" % [
				InspectContentFormat.fmt(definition.conversion_range), InspectContentFormat.fmt(definition.conversion_channel_seconds),
				InspectContentFormat.fmt(definition.conversion_duration_seconds),
			],
			"Cooldown %s s; interrupted conversions recover for %s s." % [
				InspectContentFormat.fmt(definition.conversion_cooldown_seconds), InspectContentFormat.fmt(definition.conversion_interrupt_cooldown_seconds),
			]
		))
	if definition.role == &"worker" and definition.movement_domain != &"naval":
		var spec_names: Array[String] = []
		for spec_id: StringName in SkirmishContentRegistry.get_worker_specialization_ids():
			var spec: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(spec_id)
			if spec != null and not spec.display_name.strip_edges().is_empty():
				spec_names.append(spec.display_name.strip_edges())
		if not spec_names.is_empty():
			stat_rows.append(_row("Specializations", ", ".join(spec_names), "Right-click a specialization tile for its full effects."))
	if not stat_rows.is_empty():
		sections.append(_section("worker_stats", "WORKER & SHIP STATS", stat_rows))
	var drill_raw: Variant = target.get("drill", {})
	if drill_raw is Dictionary and not (drill_raw as Dictionary).is_empty():
		var drill: Dictionary = drill_raw as Dictionary
		var drill_rows: Array[Dictionary] = []
		var drill_cost: Dictionary = InspectContentFormat.normalize_cost(drill.get("cost", {}))
		drill_rows.append(_row("Drill cost", InspectContentFormat.format_cost(drill_cost), "", drill_cost))
		if drill.has("time"):
			drill_rows.append(_row("Drill time", "%s s" % InspectContentFormat.fmt(float(drill.get("time", 0.0)))))
		var host_id: StringName = StringName(str(drill.get("building_id", &"")))
		if host_id != &"":
			drill_rows.append(_row("Host building", InspectContentFormat.building_name(host_id)))
		var drill_status: String = str(drill.get("state_text", "")).strip_edges()
		if not drill_status.is_empty():
			drill_rows.append(_row("Status", drill_status))
		if not drill_rows.is_empty():
			sections.append(_section("drill", "DRILL TRAINING", drill_rows, str(drill.get("description", ""))))
	sections.append_array(InspectCharacterGuide.build_unit_guide_sections(definition.unit_id, definition, target))
	return sections


static func _build_unit(unit_id: StringName, target: Dictionary) -> Dictionary:
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
	if definition == null:
		return _missing_page(&"unit", unit_id, target, "No definition is registered for this unit.")
	var sections: Array[Dictionary] = []
	var selection_section: Dictionary = InspectContentFormat.build_selection_section(target)
	if not selection_section.is_empty():
		sections.append(selection_section)
	var transport_rows: Array[Dictionary] = InspectTransportInfo.transport_stat_rows(definition)
	if not transport_rows.is_empty():
		sections.append(_section(
			"transport", "CARGO & EMBARK", transport_rows,
			"Unarmed transport: embark land non-siege units and land them on a shore, Dock or ford."
		))
	var cost: Dictionary = InspectContentFormat.effective_cost(target, definition.get_cost())
	var role_label: String = str(ROLE_LABELS.get(definition.role, String(definition.role).capitalize()))
	if InspectTransportInfo.is_transport_like(definition):
		role_label = "Transport"
	var domain_label: String = "Naval" if definition.movement_domain == &"naval" else "Land"
	var train_rows: Array[Dictionary] = [
		_row("Cost", InspectContentFormat.format_cost(cost), "", cost),
		_row("Train time", "%s s" % InspectContentFormat.fmt(definition.train_time_seconds)),
		_row("Population", str(definition.population_cost)),
		_row("Trained at", InspectContentFormat.join_or_none(_train_host_names(definition.unit_id), "Not trained in buildings")),
		_row("Age", InspectContentFormat.unlock_age_text(definition.unit_id)),
		_row("Nation", InspectContentFormat.owner_nation_name(definition.unit_id)),
	]
	if definition.unit_id == &"unit.worker":
		train_rows.insert(1, _row("Worker cost", InspectContentFormat.format_cost(cost), "Nation-specific Worker cost uses only wood and food; the effective mix is shown above.", cost))
	sections.append(_section("training", "TRAINING", train_rows))
	var combat_rows: Array[Dictionary] = InspectContentFormat.combat_rows(
		definition.max_health, definition.attack_damage, definition.damage_type, definition.armor_type,
		definition.attack_range, definition.attack_interval, definition.move_speed, definition.vision_range
	)
	if definition.attack_damage <= 0.0:
		combat_rows = InspectTransportInfo.unarmed_combat_rows(definition)
	InspectContentFormat.apply_definition_health_detail(combat_rows, definition.max_health, target)
	if not definition.tags.is_empty():
		var tag_names: Array[String] = []
		for tag: StringName in definition.tags:
			tag_names.append(InspectContentFormat.humanize_tag(String(tag)))
		combat_rows.append(_row("Tags", ", ".join(tag_names)))
	sections.append(_section("combat", "COMBAT & ATTRIBUTES", combat_rows))
	for extra: Dictionary in _unit_extra_sections(definition, target):
		sections.append(extra)
	var display_name: String = definition.display_name.strip_edges() if not definition.display_name.strip_edges().is_empty() else InspectContentFormat.unit_name(unit_id)
	return _page(
		&"unit", String(unit_id), "UNIT · %s" % role_label.to_upper(), display_name,
		"%s · %s unit" % [role_label, domain_label], _unit_summary(definition),
		definition.unit_id, sections
	)


# --- Hero pages ---------------------------------------------------------------

static func _hero_nation_name(hero_id: StringName) -> String:
	for raw_nation: Variant in NationRegistry.get_nation_definitions().values():
		var nation: NationDefinition = raw_nation as NationDefinition
		if nation != null and nation.get_hero_id() == hero_id:
			var label: String = nation.display_name.strip_edges()
			return label if not label.is_empty() else String(nation.nation_id)
	return "Legacy hero"


static func _hero_ability_ids(hero: HeroDefinition) -> Array[StringName]:
	var ids: Array[StringName] = []
	for ability_id: StringName in hero.ability_ids:
		if not ids.has(ability_id):
			ids.append(ability_id)
	for skill_id: StringName in HeroSkillRules.get_skill_ids_for_hero(hero.hero_id):
		if not ids.has(skill_id):
			ids.append(skill_id)
	return ids


static func _hero_mount_text(hero_id: StringName) -> String:
	var warhorse: AbilityDefinition = InspectContentFormat.load_ability(HeroSkillRules.ABILITY_WARHORSE)
	var multiplier: float = HeroSkillRules.resolve_mount_multiplier(warhorse)
	var percent: int = int(roundf((multiplier - 1.0) * 100.0))
	var cooldown_text: String = ""
	if warhorse != null and warhorse.cooldown > 0.0:
		cooldown_text = " · %s s toggle cooldown" % InspectContentFormat.fmt(warhorse.cooldown)
	var taken_percent: int = int(roundf((HeroSkillRules.resolve_mount_damage_taken_multiplier(warhorse) - 1.0) * 100.0))
	var skill_text: String = "Summon or dismiss the hero's warhorse"
	if HeroSkillRules.get_skill_ids_for_hero(hero_id).has(HeroSkillRules.ABILITY_WARHORSE):
		skill_text = "Warhorse skill: summon or dismiss the mount"
	return "%s. +%d%% move speed and +%d%% damage taken while mounted%s." % [
		skill_text, percent, taken_percent, cooldown_text
	]


static func _hero_ranged_row(hero: HeroDefinition) -> Dictionary:
	if not hero.has_ranged_attack():
		return _row("Ranged attack", "Melee only", "This hero has no aimed ranged attack.")
	var parts: Array[String] = [
		"%s %s damage" % [InspectContentFormat.fmt(hero.ranged_damage), String(hero.ranged_damage_type)],
		"%s m range" % InspectContentFormat.fmt(hero.ranged_range),
		"%s s interval" % InspectContentFormat.fmt(hero.ranged_interval),
		"%s %s" % [String(hero.ranged_projectile_kind).capitalize(), "shot"],
	]
	var detail: String = "Projectile speed %s m/s · %s degree aim cone · DPS %.1f" % [
		InspectContentFormat.fmt(hero.ranged_projectile_speed), InspectContentFormat.fmt(hero.ranged_aim_cone_degrees),
		hero.ranged_damage / hero.ranged_interval if hero.ranged_interval > 0.0 else 0.0,
	]
	return _row("Ranged attack", " · ".join(parts), detail)


static func _build_hero(hero_id: StringName, target: Dictionary) -> Dictionary:
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
	if hero == null:
		return _missing_page(&"hero", hero_id, target, "No hero definition is registered for this entry.")
	var nation_name: String = _hero_nation_name(hero.hero_id)
	var class_key: StringName = hero.hero_class
	var class_label: String = String(class_key).capitalize()
	var class_description: String = str(HERO_CLASS_DESCRIPTIONS.get(class_key, "A skirmish hero class."))
	var sections: Array[Dictionary] = []
	var selection_section: Dictionary = InspectContentFormat.build_selection_section(target)
	if not selection_section.is_empty():
		sections.append(selection_section)
	var identity_rows: Array[Dictionary] = [
		_row("Nation", nation_name),
		_row("Class", "%s — %s" % [class_label, class_description]),
		_row("Level cap", "%d (max level)" % hero.max_level),
		_row(
			"Command aura",
			"Radius %s m · +%s morale · ×%s damage" % [
				InspectContentFormat.fmt(hero.command_aura_radius), InspectContentFormat.fmt(hero.command_aura_morale_bonus), InspectContentFormat.fmt(hero.command_aura_damage_multiplier),
			],
			"Passive aura that strengthens nearby allied units." if hero.has_command_aura() else "No command aura."
		),
		_row("Relic slots", str(hero.relic_slots)),
	]
	sections.append(_section("identity", "HERO IDENTITY", identity_rows))
	sections.append_array(InspectHeroRpgPages.build_hero_sections(hero, target))
	var combat_rows: Array[Dictionary] = InspectContentFormat.combat_rows(
		hero.max_health, hero.attack_damage, hero.damage_type, hero.armor_type,
		hero.attack_range, hero.attack_interval, hero.move_speed, hero.vision_range
	)
	InspectContentFormat.apply_definition_health_detail(combat_rows, hero.max_health, target)
	combat_rows.append(_row("Mount", _hero_mount_text(hero.hero_id), "Toggle the Warhorse skill to ride or dismount."))
	combat_rows.append(_hero_ranged_row(hero))
	sections.append(_section("combat", "COMBAT & MOUNT", combat_rows))
	var skill_bar_ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(hero.hero_id)
	var ability_rows: Array[Dictionary] = []
	for ability_id: StringName in _hero_ability_ids(hero):
		var ability: AbilityDefinition = InspectContentFormat.load_ability(ability_id)
		var ability_name: String = (
			ability.display_name if ability != null
			else InspectContentFormat.humanize_id(String(ability_id))
		)
		var ability_value: String = (
			InspectContentFormat.ability_summary(ability) if ability != null
			else String(ability_id)
		)
		var ability_detail: String = ability.description if ability != null else "Ability definition unavailable."
		if skill_bar_ids.has(ability_id):
			ability_detail = "Active hero skill (Hero tab, usable from level 1). %s" % ability_detail
		else:
			var unlock_level: int = InspectHeroRpgPages.class_unlock_level(hero, ability_id)
			if unlock_level > 0:
				ability_detail = "Class ability (unlocks at hero level %d). %s" % [unlock_level, ability_detail]
		ability_rows.append(_row(ability_name, ability_value, ability_detail))
	if not ability_rows.is_empty():
		sections.append(_section(
			"abilities", "HERO ABILITIES & SKILLS", ability_rows,
			"Active hero skills are usable from level 1 in the Hero tab; class abilities unlock as the hero levels up."
		))
	var recall_cost: Dictionary = hero.get_recall_cost()
	var recall_rows: Array[Dictionary] = [
		_row("Recall cost", InspectContentFormat.format_cost(recall_cost), "", recall_cost),
		_row("Instructions", "Select your completed Town Center, open the Hero tab and press the recall tile. The Town Center pays the cost and your fallen hero returns beside it."),
		_row("Requires", "Your hero must be fallen and your Town Center must be completed."),
	]
	sections.append(_section("recall", "TOWN CENTER RECALL", recall_rows))
	sections.append_array(InspectCharacterGuide.build_hero_guide_sections(hero.hero_id, hero, target))
	var display_name: String = hero.display_name.strip_edges() if not hero.display_name.strip_edges().is_empty() else InspectContentFormat.humanize_id(String(hero_id))
	var page: Dictionary = _page(
		&"hero", String(hero.hero_id), "HERO · %s" % class_label.to_upper(), display_name,
		"%s · %s hero" % [nation_name, class_label], "%s %s" % [class_label, class_description.to_lower()],
		hero.hero_id, sections
	)
	page["thumbnail_key"] = SkirmishHeroRules.get_model_key(hero)
	return page


# --- Building pages -----------------------------------------------------------

static func _footprint_text(definition: BuildingDefinition) -> String:
	var footprint: Vector2 = definition.footprint
	var base_text: String = "%s × %s m" % [InspectContentFormat.fmt(footprint.x), InspectContentFormat.fmt(footprint.y)]
	var tiles: Vector2i = definition.get_footprint_tiles()
	if tiles.x > 0 and tiles.y > 0:
		return "%s (%d × %d tiles)" % [base_text, tiles.x, tiles.y]
	return "%s (grid-exempt wall or gate)" % base_text


static func _building_research_names(building_id: StringName) -> Array[String]:
	return InspectBuildingTierInfo.research_names(building_id)

static func _building_function_rows(definition: BuildingDefinition, target: Dictionary = {}) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not definition.dropoff_kinds.is_empty():
		var kinds: Array[String] = []
		for raw_kind: StringName in definition.dropoff_kinds:
			kinds.append(InspectContentFormat.humanize_tag(String(raw_kind)))
		rows.append(_row("Drop-off kinds", ", ".join(kinds)))
	rows.append_array(InspectContentFormat.passive_income_function_rows(definition, InspectContentFormat.live_passive_income_from_target(target)))
	if definition.heal_per_second > 0.0:
		rows.append(_row("Healing", "+%s HP /s to nearby allies" % InspectContentFormat.fmt(definition.heal_per_second)))
	var train_names: Array[String] = []
	for unit_id: StringName in definition.trains:
		train_names.append(InspectContentFormat.unit_name(unit_id))
	if not train_names.is_empty():
		rows.append(_row("Trains", ", ".join(train_names)))
	rows.append_array(InspectBuildingTierInfo.function_rows(definition))
	var research_names: Array[String] = _building_research_names(definition.building_id)
	if not research_names.is_empty():
		rows.append(_row("Researches", ", ".join(research_names)))
	if not String(definition.aura_ability_id).strip_edges().is_empty():
		var aura: AbilityDefinition = InspectContentFormat.load_ability(definition.aura_ability_id)
		if aura != null:
			rows.append(_row("Aura: %s" % aura.display_name, InspectContentFormat.ability_summary(aura), aura.description))
		else:
			rows.append(_row("Aura", InspectContentFormat.humanize_id(String(definition.aura_ability_id))))
	var garrison_summary: String = GarrisonAlarmRules.format_inspect_summary(definition.building_id)
	if not garrison_summary.is_empty():
		rows.append(_row(
			"Garrison alarm", garrison_summary,
			"On a city raid press %s (Garrison alarm) or use the Garrison tab: own Workers inside the effective aura are sheltered up to capacity (nearest first). A defensive tower inside the aura adds its own aura and capacity chain. Workers return automatically after 5.0 s without danger or when dismissed; a destroyed host loses its sheltered Workers." % HelpContentBuilder.get_action_keys_text(&"garrison_alarm", "G")
		))
	if definition.field_food_capacity > 0:
		rows.append(_row("Field food capacity", str(definition.field_food_capacity)))
		rows.append(_row(
			"Field replant",
			"%d wood · %s s" % [definition.field_renew_wood_cost, InspectContentFormat.fmt(definition.field_renew_seconds)],
			"Not a passive trickle: workers harvest the plot. A depleted Field replants only while its owner can afford the wood cost (condition: affordable wood); otherwise it waits."
		))
	if definition.is_gate:
		rows.append(_row(
			"Gate behavior",
			"Opens in %s s for friendly units within %s m; closes in %s s." % [
				InspectContentFormat.fmt(definition.gate_open_seconds), InspectContentFormat.fmt(definition.gate_trigger_radius), InspectContentFormat.fmt(definition.gate_close_seconds),
			]
		))
	if definition.siege_only_attack:
		rows.append(_row("Siege-only", "Only siege attackers can damage this fortification."))
	if definition.blocks_movement:
		rows.append(_row("Blocks movement", "Yes — completed structures stop units from walking through."))
	if definition.requires_water:
		rows.append(_row("Placement", "Must be placed on a still water shoreline."))
	return rows


static func _build_building(building_id: StringName, target: Dictionary) -> Dictionary:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
	if definition == null:
		return _missing_page(&"building", building_id, target, "No definition is registered for this building.")
	var sections: Array[Dictionary] = []
	var selection_section: Dictionary = InspectContentFormat.build_selection_section(target)
	if not selection_section.is_empty():
		sections.append(selection_section)
	var upgrade_from_id: StringName = StringName(str(target.get("upgrade_from_id", &"")))
	if upgrade_from_id != &"":
		var upgrade_cost: Dictionary = InspectContentFormat.effective_cost(target, {})
		var upgrade_rows: Array[Dictionary] = [_row("Upgrade from", InspectContentFormat.building_name(upgrade_from_id))]
		if not upgrade_cost.is_empty():
			upgrade_rows.append(_row("Upgrade cost", InspectContentFormat.format_cost(upgrade_cost), "", upgrade_cost))
		if target.has("time") and float(target.get("time", 0.0)) > 0.0:
			upgrade_rows.append(_row("Upgrade time", "%s s" % InspectContentFormat.fmt(float(target.get("time", 0.0)))))
		var upgrade_status: String = str(target.get("state_text", "")).strip_edges()
		if not upgrade_status.is_empty():
			upgrade_rows.append(_row("Status", upgrade_status))
		sections.append(_section("upgrade", "UPGRADE", upgrade_rows, "Upgrades this building in place."))
	var cost: Dictionary = InspectContentFormat.effective_cost(target, definition.get_cost())
	var display_name: String = definition.display_name.strip_edges() if not definition.display_name.strip_edges().is_empty() else InspectContentFormat.building_name(building_id)
	var prereq_names: Array[String] = []
	for prereq_id: StringName in definition.prerequisite_buildings:
		prereq_names.append(InspectContentFormat.building_name(prereq_id))
	var build_rows: Array[Dictionary] = [
		_row("Cost", InspectContentFormat.format_cost(cost), "", cost),
		_row("Build time", "%s s" % InspectContentFormat.fmt(definition.build_time_seconds)),
		_row("Health", InspectContentFormat.fmt(definition.max_health)),
		_row("Footprint", _footprint_text(definition)),
		_row("Population bonus", "+%d" % definition.population_bonus if definition.population_bonus > 0 else "None"),
		_row("Vision", "%s m" % InspectContentFormat.fmt(definition.vision_range)),
		_row("Prerequisites", InspectContentFormat.join_or_none(prereq_names)),
		_row("Age", InspectContentFormat.unlock_age_text(definition.building_id)),
		_row("Nation", InspectContentFormat.owner_nation_name(definition.building_id)),
	]
	build_rows.append_array(InspectBuildingTierInfo.construction_rows(definition, display_name))
	InspectContentFormat.apply_definition_health_detail(build_rows, definition.max_health, target)
	if not definition.tags.is_empty():
		var tag_names: Array[String] = []
		for tag: StringName in definition.tags:
			tag_names.append(InspectContentFormat.humanize_tag(String(tag)))
		build_rows.append(_row("Tags", ", ".join(tag_names)))
	var upgrade_targets: Array[String] = []
	for target_id: StringName in definition.get_upgrade_target_ids():
		upgrade_targets.append(InspectContentFormat.building_name(target_id))
	if not upgrade_targets.is_empty():
		build_rows.append(_row("Upgrades to", ", ".join(upgrade_targets)))
	if not definition.buildable:
		build_rows.append(_row("Buildable", "No — upgrade-only structure.", "Workers cannot build it; upgrade from: %s." % (
			InspectContentFormat.join_or_none(InspectBuildingTierInfo.upgrade_source_names(definition.building_id)))))
	sections.append(_section("construction", "CONSTRUCTION & ATTRIBUTES", build_rows))
	var function_rows: Array[Dictionary] = _building_function_rows(definition, target)
	if not function_rows.is_empty():
		sections.append(_section("functions", "FUNCTIONS & INCOME", function_rows))
	if definition.attack_damage > 0.0:
		var dps: float = definition.attack_damage / definition.attack_interval if definition.attack_interval > 0.0 else 0.0
		var defense_rows: Array[Dictionary] = [
			_row("Attack damage", InspectContentFormat.fmt(definition.attack_damage)),
			_row("Damage type", String(definition.damage_type).capitalize()),
			_row("Attack range", "%s m" % InspectContentFormat.fmt(definition.attack_range)),
			_row("Attack interval", "%s s" % InspectContentFormat.fmt(definition.attack_interval)),
			_row("DPS", "%.1f" % dps),
			_row("Armor type", String(definition.armor_type).capitalize()),
		]
		sections.append(_section("defense", "DEFENSE", defense_rows))
	var summary: String = definition.role_summary.strip_edges()
	if summary.is_empty():
		summary = "%s is a %s structure." % [display_name, "buildable" if definition.buildable else "upgrade-only"]
	var subtitle: String = "Building · %s" % ("Buildable" if definition.buildable else "Upgrade only")
	var tier_subtitle: String = InspectBuildingTierInfo.subtitle(definition)
	if not tier_subtitle.is_empty():
		subtitle = "Building · %s" % tier_subtitle
	return _page(
		&"building", String(definition.building_id), "BUILDING", display_name, subtitle, summary,
		definition.building_id, sections
	)


# --- Technology pages ---------------------------------------------------------

static func _build_technology(tech_id: StringName, target: Dictionary) -> Dictionary:
	var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
	if definition == null:
		return _missing_page(&"technology", tech_id, target, "No definition is registered for this technology.")
	var sections: Array[Dictionary] = []
	var status_text: String = str(target.get("state_text", "")).strip_edges()
	if not status_text.is_empty():
		sections.append(_section("status", "RESEARCH STATUS", [_row("Status", status_text)]))
	var cost: Dictionary = InspectContentFormat.effective_cost(target, definition.get_cost())
	var host_name: String = InspectContentFormat.building_name(definition.required_building)
	if host_name.is_empty():
		host_name = "No host building required"
	var prereq_names: Array[String] = []
	for prereq_id: StringName in definition.get_all_prerequisite_ids():
		prereq_names.append(InspectContentFormat.tech_name(prereq_id))
	var research_rows: Array[Dictionary] = [
		_row("Cost", InspectContentFormat.format_cost(cost), "", cost),
		_row("Research time", "%s s" % InspectContentFormat.fmt(definition.research_time)),
		_row("Host building", host_name),
		_row("Tier", "Tier %d" % definition.tier),
		_row("Age", InspectContentFormat.unlock_age_text(definition.tech_id)),
		_row("Prerequisites", InspectContentFormat.join_or_none(prereq_names)),
	]
	sections.append(_section("research", "RESEARCH", research_rows))
	var effect_rows: Array[Dictionary] = []
	var effect_lines: Array[String] = InspectContentFormat.effect_lines(definition.stat_modifiers)
	if effect_lines.is_empty():
		effect_rows.append(_row("Effects", "No direct stat modifiers."))
	else:
		for line: String in effect_lines:
			effect_rows.append(_row("Effect", line))
	var unlocked_units: Array[String] = []
	for unit_id: StringName in definition.unlocked_units:
		unlocked_units.append(InspectContentFormat.unit_name(unit_id))
	if not unlocked_units.is_empty():
		effect_rows.append(_row("Unlocks units", ", ".join(unlocked_units)))
	var unlocked_buildings: Array[String] = []
	for building_id: StringName in definition.unlocked_buildings:
		unlocked_buildings.append(InspectContentFormat.building_name(building_id))
	if not unlocked_buildings.is_empty():
		effect_rows.append(_row("Unlocks buildings", ", ".join(unlocked_buildings)))
	sections.append(_section("effects", "EFFECTS & UNLOCKS", effect_rows))
	var display_name: String = definition.display_name.strip_edges() if not definition.display_name.strip_edges().is_empty() else InspectContentFormat.tech_name(tech_id)
	var summary: String = definition.description.strip_edges()
	if summary.is_empty():
		summary = "%s is a tier %d technology." % [display_name, definition.tier]
	var page: Dictionary = _page(
		&"technology", String(definition.tech_id), "TECHNOLOGY", display_name,
		"Technology · Tier %d" % definition.tier, summary, definition.tech_id, sections
	)
	page["thumbnail_key"] = StringName(str(target.get("icon_key", definition.tech_id)))
	return page


# --- Age pages ----------------------------------------------------------------

static func _age_max_order() -> int:
	var max_order: int = 1
	for age_id: StringName in SkirmishContentRegistry.get_age_ids():
		var definition: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		if definition != null:
			max_order = maxi(max_order, definition.order)
	return max_order


static func _build_age(age_id: StringName, target: Dictionary) -> Dictionary:
	var definition: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
	if definition == null:
		return _missing_page(&"age", age_id, target, "No definition is registered for this age.")
	var sections: Array[Dictionary] = []
	var status_text: String = str(target.get("state_text", "")).strip_edges()
	if not status_text.is_empty():
		sections.append(_section("status", "STATUS", [_row("Status", status_text)]))
	var order_text: String = "Age %d of %d" % [definition.order, _age_max_order()]
	var is_final: bool = definition.order >= _age_max_order() or bool(target.get("final_age", false))
	if is_final:
		sections.append(_section("advance", "ADVANCE", [
			_row("Order", order_text),
			_row("Advance", "Highest age reached; there is no further age to advance into."),
		]))
	else:
		var cost: Dictionary = InspectContentFormat.effective_cost(target, definition.get_cost())
		var host_name: String = InspectContentFormat.building_name(definition.host_building_id)
		if host_name.is_empty():
			host_name = "No host building required"
		var required_buildings: Array[String] = []
		for building_id: StringName in definition.required_buildings:
			required_buildings.append(InspectContentFormat.building_name(building_id))
		var required_techs: Array[String] = []
		for tech_id: StringName in definition.required_techs:
			required_techs.append(InspectContentFormat.tech_name(tech_id))
		var advance_rows: Array[Dictionary] = [
			_row("Order", order_text),
			_row("Cost", InspectContentFormat.format_cost(cost), "", cost),
			_row("Advance time", "%s s" % InspectContentFormat.fmt(definition.research_time)),
			_row("Host building", host_name),
			_row("Required buildings", InspectContentFormat.join_or_none(required_buildings)),
			_row("Minimum buildings", str(definition.min_buildings)),
			_row("Required technologies", InspectContentFormat.join_or_none(required_techs)),
		]
		sections.append(_section("advance", "ADVANCE", advance_rows))
	var benefit_rows: Array[Dictionary] = [
		_row("Population bonus", "+%d" % definition.population_bonus if definition.population_bonus > 0 else "None"),
	]
	var perk_lines: Array[String] = InspectContentFormat.effect_lines(definition.get_perk_effects())
	if perk_lines.is_empty():
		benefit_rows.append(_row("Perks", "No passive perks in this age."))
	else:
		for line: String in perk_lines:
			benefit_rows.append(_row("Perk", line))
	var unlock_units: Array[String] = []
	for unit_id: StringName in definition.unlocked_units:
		unlock_units.append(InspectContentFormat.unit_name(unit_id))
	if not unlock_units.is_empty():
		benefit_rows.append(_row("Unlocks units", ", ".join(unlock_units)))
	var unlock_buildings: Array[String] = []
	for building_id: StringName in definition.unlocked_buildings:
		unlock_buildings.append(InspectContentFormat.building_name(building_id))
	if not unlock_buildings.is_empty():
		benefit_rows.append(_row("Unlocks buildings", ", ".join(unlock_buildings)))
	var unlock_techs: Array[String] = []
	for tech_id: StringName in definition.unlocked_technologies:
		unlock_techs.append(InspectContentFormat.tech_name(tech_id))
	if not unlock_techs.is_empty():
		benefit_rows.append(_row("Unlocks technologies", ", ".join(unlock_techs)))
	sections.append(_section("benefits", "BENEFITS & UNLOCKS", benefit_rows))
	var display_name: String = definition.display_name.strip_edges() if not definition.display_name.strip_edges().is_empty() else InspectContentFormat.age_name(age_id)
	var summary: String = definition.description.strip_edges()
	if summary.is_empty():
		summary = "%s is age %d of %d." % [display_name, definition.order, _age_max_order()]
	var icon_raw: String = str(target.get("icon_key", &""))
	var icon_key: StringName = StringName(icon_raw) if not icon_raw.is_empty() else definition.age_id
	var page: Dictionary = _page(
		&"age", String(definition.age_id), "AGE", display_name, order_text, summary, icon_key, sections
	)
	page["thumbnail_key"] = definition.age_id
	return page


# --- Ability / hero skill pages -----------------------------------------------

static func _ability_action(ability_id: StringName) -> StringName:
	if HERO_SKILL_KEY_ACTIONS.has(ability_id):
		return HERO_SKILL_KEY_ACTIONS[ability_id] as StringName
	if HeroSkillRules.ALL_SKILL_IDS.has(ability_id):
		return NATION_SKILL_KEY_ACTION
	return &""


static func _ability_hero_names(ability_id: StringName) -> Array[String]:
	var names: Array[String] = []
	for hero_id: StringName in NationHeroCatalog.get_hero_ids():
		var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
		if hero == null:
			continue
		var knows: bool = hero.ability_ids.has(ability_id)
		if not knows:
			knows = HeroSkillRules.get_skill_ids_for_hero(hero.hero_id).has(ability_id)
		if knows:
			var label: String = hero.display_name.strip_edges()
			names.append(label if not label.is_empty() else String(hero.hero_id))
	return names


static func _ability_unit_names(ability_id: StringName) -> Array[String]:
	var names: Array[String] = []
	for raw_definition: Variant in SkirmishContentRegistry.get_unit_definitions().values():
		var definition: UnitDefinition = raw_definition as UnitDefinition
		if definition != null and definition.ability_ids.has(ability_id):
			var label: String = definition.display_name.strip_edges()
			names.append(label if not label.is_empty() else InspectContentFormat.unit_name(definition.unit_id))
	return names


static func _ability_effect_rows(definition: AbilityDefinition) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var summary: String = InspectContentFormat.ability_summary(definition)
	rows.append(_row("Effects", summary if not summary.strip_edges().is_empty() else String(definition.kind).capitalize()))
	var tick_suffix: String = " per tick" if definition.is_ticking() else " on cast"
	if definition.heal_per_tick > 0.0:
		rows.append(_row("Healing", "%s%s" % [InspectContentFormat.fmt(definition.heal_per_tick), tick_suffix]))
	if definition.damage_per_tick > 0.0:
		rows.append(_row("Damage", "%s %s%s" % [InspectContentFormat.fmt(definition.damage_per_tick), String(definition.damage_type), tick_suffix]))
	if definition.siege_damage > 0.0:
		rows.append(_row("Siege damage", InspectContentFormat.fmt(definition.siege_damage)))
	if not is_zero_approx(definition.morale_delta):
		rows.append(_row("Morale", "%+d on cast" % int(roundf(definition.morale_delta))))
	if not is_zero_approx(definition.morale_per_tick):
		rows.append(_row("Morale per tick", "%+d" % int(roundf(definition.morale_per_tick))))
	if not is_equal_approx(definition.damage_multiplier, 1.0):
		rows.append(_row("Outgoing damage", InspectContentFormat.pct(definition.damage_multiplier)))
	if not is_equal_approx(definition.damage_taken_multiplier, 1.0):
		rows.append(_row("Incoming damage", InspectContentFormat.pct(definition.damage_taken_multiplier)))
	if not is_equal_approx(definition.move_speed_multiplier, 1.0):
		rows.append(_row("Move speed", InspectContentFormat.pct(definition.move_speed_multiplier)))
	if definition.range_bonus > 0.0:
		rows.append(_row("Range bonus", "+%s m" % InspectContentFormat.fmt(definition.range_bonus)))
	if definition.effect_id == HeroSkillRules.EFFECT_RETINUE:
		rows.append(_row("Retinue", "Up to %d followers" % HeroSkillRules.RETINUE_MAX_UNITS))
	return rows


static func _build_ability(ability_id: StringName, target: Dictionary) -> Dictionary:
	var definition: AbilityDefinition = InspectContentFormat.load_ability(ability_id)
	if definition == null:
		return _missing_page(&"ability", ability_id, target, "No definition is registered for this ability.")
	var is_hero_skill: bool = HeroSkillRules.ALL_SKILL_IDS.has(ability_id) or definition.tags.has(&"hero_skill")
	var sections: Array[Dictionary] = []
	var status_text: String = str(target.get("state_text", "")).strip_edges()
	if not status_text.is_empty():
		sections.append(_section("status", "STATUS", [_row("Current status", status_text)]))
	var target_label: String = "%s · %s" % [String(definition.target_type).capitalize(), String(definition.target_filter).capitalize()]
	var use_rows: Array[Dictionary] = [
		_row("Kind", String(definition.kind).capitalize()),
		_row("Target", target_label),
		_row("Cooldown", "%s s" % InspectContentFormat.fmt(definition.cooldown) if definition.cooldown > 0.0 else "None"),
		_row("Radius", "%s m" % InspectContentFormat.fmt(definition.radius) if definition.radius > 0.0 else "None"),
	]
	if definition.secondary_radius > 0.0:
		use_rows.append(_row("Secondary radius", "%s m" % InspectContentFormat.fmt(definition.secondary_radius)))
	if definition.cast_range > 0.0:
		use_rows.append(_row("Cast range", "%s m" % InspectContentFormat.fmt(definition.cast_range)))
	if definition.duration > 0.0:
		use_rows.append(_row("Duration", "%s s" % InspectContentFormat.fmt(definition.duration)))
	if definition.tick_interval > 0.0:
		use_rows.append(_row("Tick interval", "%s s" % InspectContentFormat.fmt(definition.tick_interval)))
	if is_hero_skill:
		var action: StringName = _ability_action(ability_id)
		var shortcut: String = HelpContentBuilder.get_action_keys_text(action, "") if action != &"" else ""
		if not shortcut.is_empty():
			use_rows.append(_row("Shortcut", shortcut))
	sections.append(_section("use", "USE", use_rows))
	sections.append(_section("effects", "EFFECTS", _ability_effect_rows(definition)))
	var hero_names: Array[String] = _ability_hero_names(ability_id)
	var unit_names: Array[String] = _ability_unit_names(ability_id)
	var owners: Array[Dictionary] = [
		_row("Heroes", InspectContentFormat.join_or_none(hero_names)),
		_row("Units", InspectContentFormat.join_or_none(unit_names)),
	]
	sections.append(_section("owners", "HEROES & UNITS", owners))
	var display_name: String = definition.display_name.strip_edges() if not definition.display_name.strip_edges().is_empty() else InspectContentFormat.humanize_id(String(ability_id))
	var summary: String = definition.description.strip_edges()
	if summary.is_empty():
		summary = "%s is an %s ability." % [display_name, String(definition.kind)]
	var kicker: String = "HERO SKILL" if is_hero_skill else "ABILITY"
	return _page(
		&"ability", String(definition.ability_id), kicker, display_name,
		"%s · %s" % [String(definition.kind).capitalize(), target_label], summary,
		definition.ability_id, sections
	)


# --- Recall page --------------------------------------------------------------

static func _build_recall(hero_id: StringName, target: Dictionary) -> Dictionary:
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
	var cost: Dictionary = InspectContentFormat.normalize_cost(target.get("cost_override", {}))
	if cost.is_empty() and hero != null:
		cost = hero.get_recall_cost()
	if cost.is_empty():
		cost = (HeroDefinition.new() as HeroDefinition).get_recall_cost()
	var hero_name: String = "Your hero"
	if hero != null and not hero.display_name.strip_edges().is_empty():
		hero_name = hero.display_name.strip_edges()
	var title_text: String = "%s Recall" % hero_name if hero != null else "Hero Recall"
	var sections: Array[Dictionary] = []
	var status_text: String = str(target.get("state_text", "")).strip_edges()
	if not status_text.is_empty():
		sections.append(_section("status", "STATUS", [_row("Status", status_text)]))
	var recall_rows: Array[Dictionary] = [
		_row("Recall cost", InspectContentFormat.format_cost(cost), "", cost),
		_row("Hero", hero_name),
		_row("Requires", "Your hero must be fallen and your Town Center must be completed."),
		_row("Where", "Town Center · Hero tab"),
		_row("Instructions", "Select your completed Town Center, open the Hero tab and press the recall tile. The Town Center pays the cost and your fallen hero returns beside it."),
		_row("Result", "The hero returns to life beside your Town Center and can be commanded again."),
	]
	sections.append(_section("recall", "RECALL", recall_rows))
	return _page(
		&"recall", String(hero_id) if hero_id != &"" else "recall", "HERO RECALL", title_text,
		"Town Center hero skill", "Return your fallen hero to the fight beside your Town Center.",
		&"action.recall_hero", sections
	)


# --- Worker specialization pages ----------------------------------------------

static func _spec_resource_names(definition: WorkerSpecializationDefinition) -> Array[String]:
	var names: Array[String] = []
	for raw_kind: StringName in definition.bonus_resources:
		names.append(InspectContentFormat.humanize_tag(String(raw_kind)))
	return names


static func _build_specialization(spec_id: StringName, target: Dictionary) -> Dictionary:
	var definition: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(spec_id)
	if definition == null:
		return _missing_page(&"specialization", spec_id, target, "No definition is registered for this specialization.")
	var sections: Array[Dictionary] = []
	var status_text: String = str(target.get("state_text", "")).strip_edges()
	if not status_text.is_empty():
		sections.append(_section("status", "STATUS", [_row("Status", status_text)]))
	var cost: Dictionary = InspectContentFormat.effective_cost(target, definition.get_cost())
	sections.append(_section("cost", "SPECIALIZATION FEE", [
		_row("Cost", InspectContentFormat.format_cost(cost), "", cost),
		_row("How it works", "Each Worker can specialize once, instantly and in place from the Worker tab."),
	]))
	var effect_rows: Array[Dictionary] = []
	var bonus_names: Array[String] = _spec_resource_names(definition)
	if not bonus_names.is_empty():
		effect_rows.append(_row(
			"Bonus resources",
			"%s %s" % [", ".join(bonus_names), InspectContentFormat.pct(definition.gather_rate_multiplier)]
		))
	if definition.off_role_multiplier < 0.999:
		effect_rows.append(_row("Off-role gathering", "%s on other resources" % InspectContentFormat.pct(definition.off_role_multiplier)))
	if not is_equal_approx(definition.build_speed_multiplier, 1.0):
		effect_rows.append(_row("Build speed", InspectContentFormat.pct(definition.build_speed_multiplier)))
	if not is_equal_approx(definition.gold_income_multiplier, 1.0):
		effect_rows.append(_row("Gold income", InspectContentFormat.pct(definition.gold_income_multiplier)))
	if not is_equal_approx(definition.research_speed_multiplier, 1.0):
		effect_rows.append(_row("Research speed", InspectContentFormat.pct(definition.research_speed_multiplier)))
	if not is_equal_approx(definition.trade_bonus_multiplier, 1.0):
		effect_rows.append(_row("Trade bonus", InspectContentFormat.pct(definition.trade_bonus_multiplier)))
	if effect_rows.is_empty():
		effect_rows.append(_row("Effects", "No modifiers beyond the base Worker stats."))
	sections.append(_section("effects", "EFFECTS & DRAWBACKS", effect_rows))
	var icon_key: StringName = spec_id if SkirmishHudIcons.is_known_key(spec_id) else StringName("specialization.%s" % String(spec_id))
	var display_name: String = definition.display_name.strip_edges() if not definition.display_name.strip_edges().is_empty() else InspectContentFormat.humanize_id(String(spec_id))
	var summary: String = definition.description.strip_edges()
	if summary.is_empty():
		summary = "%s is a Worker specialization." % display_name
	return _page(
		&"specialization", String(definition.specialization_id), "WORKER SPECIALIZATION", display_name,
		"Worker Specialization", summary, icon_key, sections
	)


# --- Selection fallbacks ------------------------------------------------------

static func _build_resource_page(target: Dictionary) -> Dictionary:
	var selection_raw: Variant = target.get("selection", {})
	var selection: Dictionary = selection_raw as Dictionary if selection_raw is Dictionary else {}
	var title_text: String = str(selection.get("title", "")).strip_edges()
	if title_text.is_empty():
		title_text = "Resource Node"
	var icon_raw: StringName = StringName(str(selection.get("icon_key", &"resource.wood")))
	var sections: Array[Dictionary] = []
	var selection_section: Dictionary = InspectContentFormat.build_selection_section(target)
	if not selection_section.is_empty():
		sections.append(selection_section)
	sections.append(_section("gathering", "GATHERING", [
		_row("Gatherers", "Workers collect this deposit and carry it to a matching drop-off building."),
		_row("Drop-offs", "Town Center and Resource Camp accept every resource; Mills accept food."),
	]))
	return _page(
		&"resource", str(target.get("id", &"resource")), "RESOURCE NODE", title_text,
		"Resource Node", "A finite resource deposit on the map. Right-click it with selected Workers to gather.",
		icon_raw, sections
	)


static func _build_selection_page(target: Dictionary) -> Dictionary:
	var selection_raw: Variant = target.get("selection", {})
	var selection: Dictionary = selection_raw as Dictionary if selection_raw is Dictionary else {}
	var title_text: String = str(selection.get("title", "")).strip_edges()
	if title_text.is_empty():
		title_text = "Selection"
	var icon_raw: StringName = StringName(str(selection.get("icon_key", &"action.focus")))
	var sections: Array[Dictionary] = []
	var selection_section: Dictionary = InspectContentFormat.build_selection_section(target)
	if not selection_section.is_empty():
		sections.append(selection_section)
	var chips_raw: Variant = selection.get("chips", [])
	if chips_raw is Array and not (chips_raw as Array).is_empty():
		var chip_parts: Array[String] = []
		for raw_chip: Variant in chips_raw as Array:
			if raw_chip is Dictionary:
				var chip: Dictionary = raw_chip as Dictionary
				var count: int = maxi(int(chip.get("count", 1)), 1)
				chip_parts.append("%s ×%d" % [str(chip.get("label", "")), count])
		if not chip_parts.is_empty():
			sections.append(_section("group", "SELECTED UNITS", [
				_row("Group", ", ".join(chip_parts)),
				_row("Tip", "Right-click a unit chip or the selection card to inspect that unit type."),
			]))
	return _page(
		&"selection", str(target.get("id", &"selection")), str(selection.get("kicker", "SELECTION")),
		title_text, "Selection", "Details for the current selection.", icon_raw, sections
	)

