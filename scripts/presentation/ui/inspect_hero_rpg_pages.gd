class_name InspectHeroRpgPages
extends RefCounted
## Inspect page sections for hero RPG progression and relics. Kept in its own
## file so InspectContentBuilder stays within the script size budget.

const FOOTER_TEXT: String = "Right-click any command tile or selection card to open this page. Esc or Close returns to the match."
const ACQUISITION_MAP: String = "Map relic site"
const ACQUISITION_TEMPLE: String = "Temple relic (placed as a world relic site in skirmish)"
const BONUS_LABELS: Dictionary = {
	"gold_income_multiplier": "Gold income",
	"move_speed_multiplier": "Unit move speed",
	"armor_multiplier": "Armor",
	"building_health_multiplier": "Building health",
	"hero_aura_radius_multiplier": "Command aura radius",
	"mana_per_second": "Mana income",
	"ranged_range_bonus": "Ranged range",
	"lifesteal_fraction": "Lifesteal",
}
const BONUS_DETAILS: Dictionary = {
	"gold_income_multiplier": "Scales active building gold income and trade gold for the bearer's player only while a living hero carries this relic (relics drop on hero death).",
	"move_speed_multiplier": "Scales movement speed for the bearer's living units.",
	"armor_multiplier": "Divides incoming damage to the bearer's units by 1 plus the bonus.",
	"building_health_multiplier": "Scales maximum health of the bearer's buildings, including existing ones.",
	"hero_aura_radius_multiplier": "Scales the hero command aura radius that boosts nearby allied damage.",
	"mana_per_second": "Adds passive mana every second to the bearer's player only while a living hero carries this relic (relics drop on hero death).",
	"ranged_range_bonus": "Adds flat metres to the hero aimed ranged attack range.",
	"lifesteal_fraction": "Heals the bearer hero for this fraction of damage dealt to enemies.",
}

static var _relic_cache: Dictionary = {}


## Adds live hero level/XP/relic rows to the inspect CURRENT SELECTION section.
## Relic rows only appear for hero selections (or when a hero level/relic field
## is present); buildings, units and resource nodes never show "Relic: None".
static func append_selection_rows(
	selection: Dictionary, rows: Array[Dictionary], include_relic: bool = false
) -> void:
	if selection.is_empty():
		return
	var level: int = int(selection.get("hero_level", 0))
	if level > 0:
		var max_level: int = int(selection.get("hero_max_level", 0))
		rows.append(_row("Hero level", "Level %d / %d" % [level, max_level]))
		var xp_to_next: int = int(selection.get("hero_xp_to_next", 0))
		if xp_to_next > 0:
			rows.append(_row(
				"Experience",
				"XP %d / %d" % [int(selection.get("hero_xp", 0)), xp_to_next],
				"%d%% toward the next level." % int(round(
					float(selection.get("hero_xp", 0)) / float(xp_to_next) * 100.0
				))
			))
		else:
			rows.append(_row("Experience", "Max level"))
		var next_unlock: String = str(selection.get("hero_next_unlock_text", "")).strip_edges()
		rows.append(_row(
			"Next unlock (class ability)",
			next_unlock if not next_unlock.is_empty() else "None",
			"Class ability unlocked through hero levels; active hero skills in the Hero tab are usable from level 1."
		))
	var relic_id: StringName = StringName(str(selection.get("hero_relic_id", &"")))
	var relic_name: String = str(selection.get("hero_relic_name", "")).strip_edges()
	var show_relic: bool = include_relic or level > 0 or relic_id != &"" or not relic_name.is_empty()
	if not show_relic:
		return
	if relic_id != &"" or not relic_name.is_empty():
		var summary: String = str(selection.get("hero_relic_summary", "")).strip_edges()
		var value: String = relic_name if not relic_name.is_empty() else String(relic_id)
		if not summary.is_empty():
			value = "%s — %s" % [value, summary]
		rows.append(_row("Relic", value))
	else:
		rows.append(_row("Relic", "None equipped"))


## Builds the Hero-inspect progression and relic/loot sections.
static func build_hero_sections(hero: HeroDefinition, target: Dictionary) -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	if hero == null:
		return sections
	var selection_raw: Variant = target.get("selection", {})
	var selection: Dictionary = selection_raw as Dictionary if selection_raw is Dictionary else {}
	var progression_rows: Array[Dictionary] = []
	progression_rows.append(_row("Level cap", "%d" % hero.max_level))
	progression_rows.append(_row(
		"XP curve",
		"Level 1 to 2: %d XP · growth ×%s per level" % [
			HeroProgression.get_xp_to_next_for_level(1, hero),
			HeroRpgRules.format_number(hero.xp_growth_multiplier),
		],
		"XP beyond the level cap is discarded."
	))
	var step_bonuses: Dictionary = HeroProgression.get_level_bonuses_for(2, hero)
	progression_rows.append(_row(
		"Per-level bonus",
		"+%s max health, +%s attack damage, +%s armor" % [
			HeroRpgRules.format_number(float(step_bonuses.get("max_health_bonus", 0.0))),
			HeroRpgRules.format_number(float(step_bonuses.get("attack_damage_bonus", 0.0))),
			HeroRpgRules.format_number(float(step_bonuses.get("armor_bonus", 0.0))),
		],
		"Level-up max health adds the same delta to current health, preserving damage taken."
	))
	progression_rows.append(_row(
		"XP table",
		_xp_table_text(hero),
		"XP sources: unit kills %d, building kills %d, site captures %d, objectives %d." % [
			HeroRpgRules.XP_KILL_UNIT, HeroRpgRules.XP_KILL_BUILDING,
			HeroRpgRules.XP_SITE_CAPTURE, HeroRpgRules.XP_OBJECTIVE,
		]
	))
	var active_skills_text: String = _active_skills_text(hero)
	if not active_skills_text.is_empty():
		progression_rows.append(_row(
			"Active skill bar", active_skills_text,
			"Active hero skills in the Hero tab, usable from level 1; level-ups unlock class abilities below."
		))
	var unlocks_text: String = _ability_unlocks_text(hero)
	if not unlocks_text.is_empty():
		progression_rows.append(_row(
			"Class ability unlocks", unlocks_text,
			"Class abilities unlock through hero levels and are listed under HERO ABILITIES & SKILLS."
		))
	var next_unlock: String = str(selection.get("hero_next_unlock_text", "")).strip_edges()
	if not next_unlock.is_empty():
		progression_rows.append(_row(
			"Next unlock (class ability)", next_unlock,
			"Next class ability unlock; active hero skills are already usable from level 1."
		))
	sections.append(_section("progression", "HERO PROGRESSION", progression_rows))

	var relic_rows: Array[Dictionary] = []
	relic_rows.append(_row("Relic slots", "%d" % hero.relic_slots))
	var definitions: Dictionary = _relic_definitions()
	var starting_names: Array[String] = []
	for relic_id: StringName in hero.starting_relic_ids:
		var starting: RelicDefinition = definitions.get(relic_id) as RelicDefinition
		if starting != null:
			var summary: String = HeroRpgRules.summarize_bonuses(starting.get_bonuses())
			starting_names.append(
				"%s (%s)" % [starting.display_name, summary] if not summary.is_empty() else starting.display_name
			)
		else:
			starting_names.append(String(relic_id))
	relic_rows.append(_row(
		"Starting relic",
		", ".join(starting_names) if not starting_names.is_empty() else "None",
		"One unique world copy per relic; starting relics are skipped if already owned."
	))
	relic_rows.append(_row(
		"World relic sites",
		"Neutral relic sites spawn on the map",
		"Bring a living hero within %s m and hold for %s s to equip the relic." % [
			HeroRpgRules.format_number(HeroRpgRules.PICKUP_RADIUS),
			HeroRpgRules.format_number(HeroRpgRules.PICKUP_CHANNEL_SECONDS),
		]
	))
	relic_rows.append(_row(
		"Carry limit",
		"%d relics per hero" % hero.relic_slots,
		"Each relic has one world copy and never stacks on two heroes at once."
	))
	relic_rows.append(_row(
		"Drop on death",
		"Owned relics drop at the hero's fall position",
		"Any living hero can recover a dropped relic; progression and level persist across recall."
	))
	var owned_raw: Variant = selection.get("hero_owned_relic_ids", [])
	if owned_raw is Array and not (owned_raw as Array).is_empty():
		var owned_names: Array[String] = []
		for raw_id: Variant in owned_raw as Array:
			var relic_id: StringName = StringName(str(raw_id))
			var relic: RelicDefinition = definitions.get(relic_id) as RelicDefinition
			if relic == null:
				owned_names.append(String(relic_id))
				continue
			var owned_summary: String = HeroRpgRules.summarize_bonuses(relic.get_bonuses())
			owned_names.append(
				"%s (%s)" % [relic.display_name, owned_summary] if not owned_summary.is_empty() else relic.display_name
			)
		relic_rows.append(_row("Owned relics", ", ".join(owned_names)))
	sections.append(_section("relics", "RELICS & LOOT", relic_rows))
	return sections


## Builds the inspect page for one relic id (or a pickup/loot target).
static func build_relic(relic_id: StringName, target: Dictionary) -> Dictionary:
	var definitions: Dictionary = _relic_definitions()
	var relic: RelicDefinition = definitions.get(relic_id) as RelicDefinition
	if relic == null:
		return _missing_relic_page(relic_id, target)
	var sections: Array[Dictionary] = []
	var summary: String = HeroRpgRules.summarize_bonuses(relic.get_bonuses())
	var effect_rows: Array[Dictionary] = []
	effect_rows.append(_row("Effect summary", summary if not summary.is_empty() else "No active bonus"))
	for entry: Dictionary in HeroRpgRules.describe_bonus_rows(relic.get_bonuses()):
		var key: String = str(entry.get("key", ""))
		effect_rows.append(_row(
			String(BONUS_LABELS.get(key, key.replace("_", " "))),
			str(entry.get("text", "")),
			String(BONUS_DETAILS.get(key, "Applied by the authoritative world simulation."))
		))
	var bonuses: Dictionary = relic.get_bonuses()
	if bonuses.has("gold_income_multiplier") or bonuses.has("mana_per_second"):
		effect_rows.append(_row(
			"Passive condition",
			"Living hero equipped",
			PassiveIncomeRules.describe_condition(PassiveIncomeRules.KIND_HERO_RELIC)
		))
	sections.append(_section("effects", "RELIC EFFECTS", effect_rows))
	var acquisition_text: String = (
		ACQUISITION_TEMPLE if relic.is_temple_relic() else ACQUISITION_MAP
	)
	var acquisition_rows: Array[Dictionary] = [
		_row("Source", acquisition_text, relic.description.strip_edges()),
		_row(
			"Pickup",
			"Hero within %s m for %s s" % [
				HeroRpgRules.format_number(HeroRpgRules.PICKUP_RADIUS),
				HeroRpgRules.format_number(HeroRpgRules.PICKUP_CHANNEL_SECONDS),
			],
			"Only a living hero of an active player can channel a relic; dead heroes and ended matches cannot pick up loot."
		),
		_row(
			"Carry limit",
			"One world copy per match",
			"A hero equips relics into free relic slots from its hero definition; duplicates are rejected."
		),
		_row(
			"Drop on death",
			"Drops at the hero's death position",
			"The relic becomes a neutral pickup again and can be recovered by any living hero."
		),
	]
	var pickup_raw: Variant = target.get("pickup", {})
	if pickup_raw is Dictionary and not (pickup_raw as Dictionary).is_empty():
		var pickup: Dictionary = pickup_raw as Dictionary
		var status_text: String = "Neutral world relic site"
		if bool(pickup.get("dropped", false)):
			status_text = "Dropped by Player %d" % int(pickup.get("dropped_by_player_id", 0))
		acquisition_rows.append(_row("Pickup status", status_text))
		var pos: Vector3 = pickup.get("position", Vector3.ZERO) as Vector3
		acquisition_rows.append(_row(
			"Map position", "%s, %s" % [InspectContentFormat.fmt(pos.x), InspectContentFormat.fmt(pos.z)]
		))
	sections.append(_section("acquisition", "ACQUISITION & DROP", acquisition_rows))
	var page: Dictionary = _page(
		&"relic", String(relic.relic_id),
		"RELIC · %s" % ("TEMPLE" if relic.is_temple_relic() else "MAP COLLECTIBLE"),
		relic.display_name, "Hero relic", relic.description.strip_edges(),
		&"action.hero", sections
	)
	return page


## Unlock level of class ability [param ability_id] in [param hero]'s tree (0 absent).
static func class_unlock_level(hero: HeroDefinition, ability_id: StringName) -> int:
	if hero == null:
		return 0
	var tree := HeroAbilityTree.new()
	tree.configure(hero)
	if not tree.has_ability(ability_id):
		return 0
	return tree.get_unlock_level(ability_id)


static func _ability_unlocks_text(hero: HeroDefinition) -> String:
	if hero == null or hero.ability_ids.is_empty():
		return ""
	var tree := HeroAbilityTree.new()
	tree.configure(hero)
	var parts: Array[String] = []
	for entry: Dictionary in tree.get_entries():
		var level: int = int(entry.get("unlock_level", 1))
		var name: String = str(entry.get("display_name", "")).strip_edges()
		if name.is_empty():
			name = String(entry.get("ability_id", &""))
		parts.append("Level %d: %s" % [level, name])
	return ", ".join(parts)


## Active hero skill bar names in HUD order (HeroSkillRules single source of
## truth: Warhorse, Mend Allies, Call Retinue, plus the nation skill).
static func _active_skills_text(hero: HeroDefinition) -> String:
	if hero == null:
		return ""
	var definitions: Dictionary = HeroSkillRules.load_skill_definitions()
	var names: Array[String] = []
	for skill_id: StringName in HeroSkillRules.get_skill_ids_for_hero(hero.hero_id):
		var ability: AbilityDefinition = definitions.get(skill_id) as AbilityDefinition
		var label: String = (
			ability.display_name.strip_edges() if ability != null
			else InspectContentFormat.humanize_id(String(skill_id))
		)
		if not label.is_empty():
			names.append(label)
	return ", ".join(names)


static func _xp_table_text(hero: HeroDefinition) -> String:
	var parts: Array[String] = []
	for row: Dictionary in HeroRpgRules.build_xp_table(hero):
		var next_xp: int = int(row.get("xp_to_next", 0))
		if next_xp <= 0:
			continue
		parts.append("Lv %d to %d: %d" % [int(row.get("level", 1)), int(row.get("level", 1)) + 1, next_xp])
	return ", ".join(parts)


static func _relic_definitions() -> Dictionary:
	if _relic_cache.is_empty():
		_relic_cache = HeroRpgService.load_relic_definitions()
	return _relic_cache


static func _page(
	kind: StringName, id: String, kicker: String, title: String, subtitle: String,
	summary: String, icon_key: StringName, sections: Array[Dictionary]
) -> Dictionary:
	var safe_icon: StringName = icon_key if icon_key != &"" else &"action.help"
	return {
		"ok": true, "missing_definition": false, "kind": kind, "id": id,
		"kicker": kicker, "title": title, "subtitle": subtitle, "summary": summary,
		"icon_key": safe_icon, "thumbnail_key": safe_icon,
		"sections": sections, "footer": FOOTER_TEXT,
	}


static func _missing_relic_page(relic_id: StringName, target: Dictionary) -> Dictionary:
	var title_text: String = InspectContentFormat.humanize_id(String(relic_id))
	if title_text.is_empty():
		title_text = "Relic"
	var icon_raw: Variant = target.get("icon_key", &"action.help")
	var icon_key: StringName = StringName(str(icon_raw)) if str(icon_raw) != "" else &"action.help"
	return {
		"ok": false, "missing_definition": true, "kind": &"relic", "id": String(relic_id),
		"kicker": "INSPECT", "title": title_text, "subtitle": "Relic details",
		"summary": "No relic definition is registered for this entry.",
		"icon_key": icon_key, "thumbnail_key": icon_key,
		"sections": [], "footer": FOOTER_TEXT,
	}


static func _section(section_id: String, title: String, rows: Array[Dictionary], note: String = "") -> Dictionary:
	return {"id": section_id, "title": title, "rows": rows, "note": note}


static func _row(label: String, value: String, detail: String = "", cost: Dictionary = {}) -> Dictionary:
	return {"label": label, "value": value, "detail": detail, "cost": cost}
