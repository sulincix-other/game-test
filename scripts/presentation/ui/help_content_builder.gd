class_name HelpContentBuilder
extends RefCounted
## Data-driven content for the [HelpOverlay] codex.
##
## Presentation only: builds plain section/card/row dictionaries from live
## registries and authored resources (InputMap, SkirmishContentRegistry,
## data/abilities, NationRegistry, NationHeroCatalog, CaptureSiteRegistry,
## CounterRules and DamageMatrix). Key labels are read from InputMap so
## rebinding never makes the codex drift. No gameplay state is mutated.

const SECTION_ORDER: Array[StringName] = [
	&"start", &"legend", &"controls", &"economy", &"ages", &"counters", &"heroes", &"map", &"victory",
]

const SECTION_META: Dictionary = {
	&"legend": {
		"title": "Icon Legend",
		"kicker": "QUICK REFERENCE",
		"subtitle": "Icons + short labels: resources, roles, commands, map rules, stances and ages.",
	},
	&"start": {
		"title": "Start Here",
		"kicker": "QUICK START",
		"subtitle": "The first five minutes of a skirmish and the keys you need most.",
	},
	&"controls": {
		"title": "Controls",
		"kicker": "KEY BINDINGS",
		"subtitle": "Generated live from the InputMap, so rebinding keys updates this page.",
	},
	&"economy": {
		"title": "Economy",
		"kicker": "RESOURCES & WORKERS",
		"subtitle": "Gathering, sheep, farms, fields, trade and worker specializations.",
	},
	&"ages": {
		"title": "Ages & Research",
		"kicker": "PROGRESSION",
		"subtitle": "Every age, its unlocks and every technology in the codex.",
	},
	&"counters": {
		"title": "Counters",
		"kicker": "COMBAT GUIDE",
		"subtitle": "Soft counters, real bonus multipliers and the damage-type matrix.",
	},
	&"heroes": {
		"title": "Heroes & Abilities",
		"kicker": "HERO ACTION",
		"subtitle": "Hero mode, hero skills, nation heroes, recall and the ability catalogue.",
	},
	&"map": {
		"title": "Map & Terrain",
		"kicker": "FIELD GUIDE",
		"subtitle": "Fog of war, obstacles, walls, gates and territory capture sites.",
	},
	&"victory": {
		"title": "Victory & Match Flow",
		"kicker": "WINNING & MENUS",
		"subtitle": "How matches are won, paused, restarted and read on the HUD.",
	},
}

const RESOURCE_KEYS: Array[String] = ["wood", "stone", "gold", "food"]
const DAMAGE_TYPE_ORDER: Array[StringName] = [&"pierce", &"slash", &"blunt", &"siege", &"magic", &"fire"]
const DAMAGE_TYPE_LABELS: Dictionary = {
	&"pierce": "Pierce", &"slash": "Slash", &"blunt": "Blunt",
	&"siege": "Siege", &"magic": "Magic", &"fire": "Fire",
}

## Shared ability definitions (everything in data/abilities except the hero
## skills loaded through [HeroSkillRules]). Stored as ids only; paths are
## resolved below so content validation never mistakes this list for a registry.
const ABILITY_DIR: String = "res://data/abilities"
const SHARED_ABILITY_IDS: Array[StringName] = [
	&"ability.healing_aura", &"ability.rally_cry", &"ability.poison_cloud",
	&"ability.incendiary_volley", &"ability.frost_field", &"ability.shield_wall",
	&"ability.campfire_warmth", &"ability.command_aura", &"ability.siege_sunder",
]

## Hero skill slot order on keys 1 to 4 (nation skills share slot 4).
const HERO_SKILL_KEY_ACTIONS: Dictionary = {
	&"ability.warhorse": &"hero_skill_mount",
	&"ability.mend_allies": &"hero_skill_mend",
	&"ability.call_retinue": &"hero_skill_retinue",
}
const NATION_SKILL_KEY_ACTION: StringName = &"hero_skill_nation"

## Soft-counter examples. Multipliers are computed live through [CounterRules];
## the fallback values are only used when a definition fails to load.
const COUNTER_EXAMPLES: Array[Dictionary] = [
	{"attacker": &"unit.spearman", "target": &"unit.cavalry", "fallback": 1.5,
		"title": "Spearmen beat Cavalry", "note": "Anti-cavalry infantry"},
	{"attacker": &"unit.cavalry", "target": &"unit.archer", "fallback": 1.25,
		"title": "Cavalry beat Ranged", "note": "Flank archers and crossbows"},
	{"attacker": &"unit.cavalry", "target": &"unit.catapult", "fallback": 1.25,
		"title": "Cavalry beat Siege", "note": "Ride down siege engines"},
	{"attacker": &"unit.archer", "target": &"unit.militia", "fallback": 1.35,
		"title": "Archers beat Light Infantry", "note": "Focus unarmored infantry"},
	{"attacker": &"unit.crossbowman", "target": &"unit.foot_knight", "fallback": 1.8,
		"title": "Crossbows beat Armored Infantry", "note": "Pierce heavy armor"},
	{"attacker": &"unit.catapult", "target": &"building.barracks", "fallback": 1.5,
		"title": "Siege beats Fortifications", "note": "Break walls and buildings"},
]


# --- Public API ---------------------------------------------------------------

static func get_section_ids() -> Array[StringName]:
	return SECTION_ORDER.duplicate()


static func get_section_meta(section_id: StringName) -> Dictionary:
	var meta: Dictionary = (SECTION_META.get(section_id, {}) as Dictionary).duplicate(true)
	if meta.has("subtitle"):
		meta["subtitle"] = _resolve_section_subtitle(section_id, String(meta.get("subtitle", "")))
	return meta


## Number of authored ages from data/ages for count-consistent copy.
static func get_age_count() -> int:
	return get_ages().size()


## Number of hero skill key slots (shared skills plus the nation skill slot).
static func get_hero_skill_slot_count() -> int:
	var count: int = HERO_SKILL_KEY_ACTIONS.size()
	if NATION_SKILL_KEY_ACTION != &"":
		count += 1
	return count


## Number of hero skill definitions shown in the codex.
static func get_hero_skill_count() -> int:
	var loaded: int = get_hero_skill_abilities().size()
	return loaded if loaded > 0 else HeroSkillRules.ALL_SKILL_IDS.size()


## Number of shared ability catalogue entries authored for the codex.
static func get_shared_ability_count() -> int:
	var loaded: int = get_shared_ability_abilities().size()
	return loaded if loaded > 0 else SHARED_ABILITY_IDS.size()


static func build_section(section_id: StringName) -> Dictionary:
	var normalized: StringName = section_id if SECTION_ORDER.has(section_id) else &"start"
	if normalized == &"legend":
		return _make_section(&"legend")
	return HelpContentSections.build(normalized)


## Every section in navigation order: {id, title, kicker, subtitle, cards}.
static func build_sections() -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	for section_id: StringName in SECTION_ORDER:
		sections.append(build_section(section_id))
	return sections


## Searches every card of every section. Case-insensitive; an empty query
## returns an empty array. Each match is {section_id, section_title, card}.
static func search_sections(sections: Array[Dictionary], query: String) -> Array[Dictionary]:
	var needle: String = query.strip_edges().to_lower()
	var matches: Array[Dictionary] = []
	if needle.is_empty():
		return matches
	for section: Dictionary in sections:
		var section_id: StringName = section.get("id", &"") as StringName
		var section_title: String = String(section.get("title", ""))
		for card: Dictionary in section.get("cards", []) as Array:
			if _card_search_text(card).contains(needle):
				matches.append({
					"section_id": section_id,
					"section_title": section_title,
					"card": card,
				})
	return matches


# --- Controls -----------------------------------------------------------------

static func get_controls_groups() -> Array[Dictionary]:
	var groups: Array[Dictionary] = [
		{
			"name": "CAMERA",
			"note": "Edge pan is enabled in Settings. Drag pan holds the middle mouse button.",
			"rows": [
				_action_row("Pan camera up", [&"camera_pan_up"]),
				_action_row("Pan camera down", [&"camera_pan_down"]),
				_action_row("Pan camera left", [&"camera_pan_left"]),
				_action_row("Pan camera right", [&"camera_pan_right"]),
				_note_row("Edge pan", ["Screen edge"], "Move the cursor to a screen edge to pan."),
				_action_row("Drag pan", [&"camera_drag"]),
				_action_row("Zoom camera", [&"camera_zoom_in", &"camera_zoom_out"]),
				_action_row("Focus selection", [&"focus_selection"]),
			],
		},
		{
			"name": "SELECTION & ORDERS",
			"note": "Right-click is the context command: move, gather, attack, build, rally, embark or land. With land units selected, hover an own ship for the embark cursor/hint; with a loaded ship selected, hover a shore or own Dock for the landing cursor/hint.",
			"rows": [
				_action_row(
					"Select / box select", [&"select"],
					"Left-click a unit, building or resource node. Drag a box to select your own units."
				),
				_action_row(
					"Context command", [&"command"],
					"Right-click ground to move, or a target to gather, attack, help build or rally."
				),
				_action_row(
					"Add to selection / queue orders", [&"add_to_selection", &"queue_order"],
					"Shift-click or Shift-drag adds to the selection. Shift with a command queues the order."
				),
				_action_row("Attack-move", [&"attack_move"], "Advance toward a point and engage enemies on the way."),
				_action_row("Stop", [&"stop"], "Stop the current order."),
				_action_row("Cycle stance", [&"cycle_stance"], "Cycle the selected units' combat stance: Aggressive (chase), Defend (hold post and leash) or Patrol (loop route). Stance tiles also appear in the Orders tab for military units; units always auto-retaliate when attacked."),
				_action_row("Build menu", [&"toggle_build_menu"], "Open the build page for the selected Worker."),
				_action_row("Select idle worker", [&"select_idle_worker"], "Cycle through your idle Workers."),
				_action_row("Select all army", [&"select_all_army"], "Select every fighting unit you own."),
				_action_row(
					"Carry sheep", [&"carry_sheep"],
					"With Workers selected, press this key and left-click a live sheep: the nearest Worker picks it up and carries it. Plain right-click slaughters the sheep; sheep themselves cannot be ordered."
				),
				_action_row("Control groups 1 to 5", [&"group_1", &"group_2", &"group_3", &"group_4", &"group_5"],
					"Assign and recall control groups for fast selection."),
			],
		},
		{
			"name": "HERO MODE",
			"note": "Hero mode swaps the RTS camera for third-person control of your nation hero. Use Warhorse to mount or dismiss your animated warhorse.",
			"rows": [
				_action_row(
					"Toggle hero mode", [&"toggle_hero_mode"],
					"Enter hero mode, or press again to return to the RTS view. Esc also leaves hero mode."
				),
				_action_row(
					"Move in hero mode", [&"camera_pan_up", &"camera_pan_down", &"camera_pan_left", &"camera_pan_right"],
					"Move the hero relative to the camera. Mouse look steers the camera; the wheel zooms."
				),
				_action_row("Sprint", [&"hero_sprint"], "Hold Shift to sprint in hero mode."),
				_action_row("Aim ranged attack", [&"hero_ranged_aim"], "Hold right mouse to aim with a ranged hero; the amber reticle shows the aim line."),
				_action_row("Shoot / strike", [&"hero_attack"], "Left-click to loose the aimed shot with a ranged hero or strike in a melee cone. A miss shows a notice."),
				_action_row(
					"Hero skills 1 to %d" % get_hero_skill_slot_count(), [&"hero_skill_mount", &"hero_skill_mend", &"hero_skill_retinue", &"hero_skill_nation"],
					"%s Warhorse (mount/dismount), %s Mend Allies, %s Call Retinue, %s your nation skill. Full details are in Heroes & Abilities." % [
						_action_first_key(&"hero_skill_mount", "1"), _action_first_key(&"hero_skill_mend", "2"),
						_action_first_key(&"hero_skill_retinue", "3"), _action_first_key(&"hero_skill_nation", "4"),
					]
				),
			],
		},
		{
			"name": "MATCH & HUD",
			"note": "Mouse wheel zooms the camera; over the command menu it flips pages.",
			"rows": [
				_action_row("Combat log", [&"toggle_combat_log"], "Open or close the combat log inside the command menu; newest entries appear first."),
				_action_row("Help Codex", [&"toggle_help"], "Open this Help Codex during a match. Esc closes it; local Skirmish pauses while it is open, online matches keep running on the server. Rebind this key in Settings, Controls."),
				_action_row("Hide / show HUD", [&"toggle_hud"], "Toggle the HUD on and off."),
				_action_row(
					"Cancel action / Pause menu", [&"cancel_action"],
					"Cancel placement or close the open panel; otherwise open the pause menu. Local Skirmish pauses; online matches keep running on the dedicated server."
				),
				_action_row("Restart skirmish", [&"restart_match"], "Start a fresh local Skirmish after the match has ended; online rematches use the result panel."),
				_note_row("Mouse wheel", ["Wheel"], "Zoom the camera, or flip pages while hovering the command menu."),
			],
		},
	]
	return groups


# --- Abilities ----------------------------------------------------------------

## All authored abilities: hero skills first, then shared catalogue entries.
static func get_abilities() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry: Dictionary in get_hero_skill_abilities():
		entries.append(entry)
	for entry: Dictionary in get_shared_ability_abilities():
		entries.append(entry)
	return entries


## Hero skills (data/abilities loaded through HeroSkillRules) in slot order.
static func get_hero_skill_abilities() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var definitions: Dictionary = HeroSkillRules.load_skill_definitions()
	for skill_id: StringName in HeroSkillRules.ALL_SKILL_IDS:
		var definition: AbilityDefinition = definitions.get(skill_id) as AbilityDefinition
		if definition == null:
			continue
		var key_action: StringName = HERO_SKILL_KEY_ACTIONS.get(skill_id, NATION_SKILL_KEY_ACTION) as StringName
		var owner_text: String = _hero_skill_owner_text(skill_id)
		var detail: String = definition.description
		if not owner_text.is_empty():
			detail = "%s %s" % [detail, owner_text]
		entries.append({
			"ability_id": definition.ability_id,
			"display_name": definition.display_name,
			"description": definition.description,
			"summary": format_ability_value(definition),
			"keys": get_action_keys(key_action),
			"key_action": key_action,
			"hero_skill": true,
			"owner_text": owner_text,
			"cooldown": definition.cooldown,
			"radius": definition.radius,
			"detail": detail,
		})
	return entries


## The shared ability catalogue definitions from data/abilities.
static func get_shared_ability_abilities() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for ability_id: StringName in SHARED_ABILITY_IDS:
		var path: String = "%s/%s.tres" % [ABILITY_DIR, String(ability_id).trim_prefix("ability.")]
		if not ResourceLoader.exists(path):
			continue
		var definition: AbilityDefinition = load(path) as AbilityDefinition
		if definition == null or not definition.is_valid():
			continue
		entries.append({
			"ability_id": definition.ability_id,
			"display_name": definition.display_name,
			"description": definition.description,
			"summary": format_ability_value(definition),
			"keys": [] as Array[String],
			"key_action": &"",
			"hero_skill": false,
			"owner_text": "",
			"cooldown": definition.cooldown,
			"radius": definition.radius,
			"detail": definition.description,
		})
	return entries


## Human-readable magnitude summary for an ability, built from its data fields.
static func format_ability_value(definition: AbilityDefinition) -> String:
	var parts: Array[String] = []
	if definition.cooldown > 0.0:
		parts.append("%s s cooldown" % _format_number(definition.cooldown))
	if definition.effect_id == HeroSkillRules.EFFECT_RETINUE:
		parts.append("Up to %d followers" % HeroSkillRules.RETINUE_MAX_UNITS)
	if definition.heal_per_tick > 0.0:
		parts.append("Heal %s%s" % [_format_number(definition.heal_per_tick), _tick_suffix(definition)])
	if definition.damage_per_tick > 0.0:
		parts.append("%s %s damage%s" % [
			_format_number(definition.damage_per_tick), String(definition.damage_type), _tick_suffix(definition),
		])
	if definition.siege_damage > 0.0:
		parts.append("%s siege damage" % _format_number(definition.siege_damage))
	if definition.duration > 0.0:
		parts.append("%s s duration" % _format_number(definition.duration))
	if definition.radius > 0.0:
		parts.append("%s m radius" % _format_number(definition.radius))
	if definition.secondary_radius > 0.0:
		parts.append("%s m inner radius" % _format_number(definition.secondary_radius))
	if definition.cast_range > 0.0:
		parts.append("%s m range" % _format_number(definition.cast_range))
	if definition.effect_id == HeroSkillRules.EFFECT_MOUNT:
		var mount_multiplier: float = HeroSkillRules.resolve_mount_multiplier(definition)
		parts.append("+%d%% speed while mounted" % int(roundf((mount_multiplier - 1.0) * 100.0)))
	if not is_equal_approx(definition.damage_multiplier, 1.0):
		parts.append(_percent_phrase("Outgoing damage", definition.damage_multiplier - 1.0))
	if not is_equal_approx(definition.damage_taken_multiplier, 1.0):
		parts.append(_percent_phrase("Incoming damage", definition.damage_taken_multiplier - 1.0))
	if not is_equal_approx(definition.move_speed_multiplier, 1.0) and definition.effect_id != HeroSkillRules.EFFECT_MOUNT:
		parts.append(_percent_phrase("Move speed", definition.move_speed_multiplier - 1.0))
	if definition.morale_delta > 0.0:
		parts.append("+%s morale" % _format_number(definition.morale_delta))
	if definition.morale_per_tick > 0.0:
		parts.append("+%s morale%s" % [_format_number(definition.morale_per_tick), _tick_suffix(definition)])
	if parts.is_empty():
		return String(definition.kind).capitalize()
	return " · ".join(parts)


# --- Key labels from InputMap -------------------------------------------------

static func get_action_keys(action: StringName) -> Array[String]:
	var labels: Array[String] = []
	if not InputMap.has_action(action):
		return labels
	for event: InputEvent in InputMap.action_get_events(action):
		var label: String = format_event_label(event)
		if not label.is_empty() and not labels.has(label):
			labels.append(label)
	return labels


static func get_action_keys_text(action: StringName, fallback: String = "") -> String:
	var labels: Array[String] = get_action_keys(action)
	if labels.is_empty():
		return fallback
	return " / ".join(labels)


## Primary (first) key label for [param action], or [param fallback] when unbound.
static func _action_first_key(action: StringName, fallback: String) -> String:
	var labels: Array[String] = get_action_keys(action)
	return labels[0] if not labels.is_empty() else fallback


static func format_event_label(event: InputEvent) -> String:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		var code: int = key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		var key_label: String = _key_code_label(code)
		if key_event.ctrl_pressed:
			key_label = "Ctrl+%s" % key_label
		if key_event.alt_pressed:
			key_label = "Alt+%s" % key_label
		if key_event.shift_pressed and code != KEY_SHIFT:
			key_label = "Shift+%s" % key_label
		return key_label
	if event is InputEventMouseButton:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "Left Click"
			MOUSE_BUTTON_RIGHT:
				return "Right Click"
			MOUSE_BUTTON_MIDDLE:
				return "Middle Click"
			MOUSE_BUTTON_WHEEL_UP:
				return "Wheel Up"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "Wheel Down"
	return ""


static func _key_code_label(code: int) -> String:
	match code:
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
		KEY_SPACE:
			return "Space"
		KEY_ENTER, KEY_KP_ENTER:
			return "Enter"
		KEY_ESCAPE:
			return "Esc"
		KEY_SHIFT:
			return "Shift"
		KEY_CTRL:
			return "Ctrl"
		KEY_TAB:
			return "Tab"
		KEY_BACKSPACE:
			return "Backspace"
		KEY_DELETE:
			return "Delete"
		KEY_PAGEUP:
			return "PgUp"
		KEY_PAGEDOWN:
			return "PgDn"
		KEY_HOME:
			return "Home"
		KEY_END:
			return "End"
	return OS.get_keycode_string(code)


# --- Shared formatting helpers ------------------------------------------------

static func format_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: String in RESOURCE_KEYS:
		var amount: int = _cost_value(cost, kind)
		if amount > 0:
			parts.append("%d %s" % [amount, kind])
	for raw_key: Variant in cost.keys():
		var key: String = String(raw_key)
		if RESOURCE_KEYS.has(key):
			continue
		var extra: int = int(cost[raw_key]) if cost[raw_key] is int or cost[raw_key] is float else 0
		if extra > 0:
			parts.append("%d %s" % [extra, key])
	if parts.is_empty():
		return "Free"
	return " · ".join(parts)


static func _cost_value(cost: Dictionary, kind: String) -> int:
	var raw: Variant = cost.get(kind, cost.get(StringName(kind), 0))
	if raw is int or raw is float:
		return int(raw)
	return 0


static func _format_number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.1f" % value


## Tile size text loaded from the map profile when present (fallback 1.1 m).
static func get_tile_size_text() -> String:
	var profile_path: String = "res://scripts/domain/maps/map_biome_profile.gd"
	if ResourceLoader.exists(profile_path):
		var script: Script = load(profile_path) as Script
		if script != null:
			var constants: Dictionary = script.get_script_constant_map()
			if constants.has("TILE_SIZE"):
				return _format_number(float(constants["TILE_SIZE"]))
	return "1.1"


static func _tick_suffix(definition: AbilityDefinition) -> String:
	if definition.tick_interval > 0.0 and (definition.is_aura() or definition.duration > 0.0):
		return "/s"
	return ""


static func _percent_phrase(label: String, delta: float) -> String:
	var percent: int = int(roundf(absf(delta) * 100.0))
	if delta >= 0.0:
		return "%s +%d%%" % [label, percent]
	return "%s -%d%%" % [label, percent]


static func _row(label: String, keys: Array = [], value: String = "", detail: String = "") -> Dictionary:
	var typed_keys: Array[String] = []
	for raw_key: Variant in keys:
		var text: String = str(raw_key)
		if not text.is_empty():
			typed_keys.append(text)
	return {"label": label, "keys": typed_keys, "value": value, "detail": detail}


static func _action_row(label: String, actions: Array, detail: String = "") -> Dictionary:
	var keys: Array[String] = []
	for raw_action: Variant in actions:
		var action: StringName = StringName(str(raw_action))
		for key_label: String in get_action_keys(action):
			if not keys.has(key_label):
				keys.append(key_label)
	return _row(label, keys, "", detail)


static func _note_row(label: String, keys: Array, detail: String) -> Dictionary:
	return _row(label, keys, "", detail)


static func _card(title: String, rows: Array[Dictionary], note: String = "") -> Dictionary:
	return {"title": title, "note": note, "rows": rows}


static func _make_section(section_id: StringName) -> Dictionary:
	var meta: Dictionary = SECTION_META.get(section_id, {}) as Dictionary
	var fallback_subtitle: String = String(meta.get("subtitle", ""))
	return {
		"id": section_id,
		"title": String(meta.get("title", String(section_id).capitalize())),
		"kicker": String(meta.get("kicker", "")),
		"subtitle": _resolve_section_subtitle(section_id, fallback_subtitle),
		"cards": [] as Array[Dictionary],
	}


static func _resolve_section_subtitle(section_id: StringName, fallback: String) -> String:
	if section_id == &"ages":
		var count: int = get_age_count()
		var noun: String = "age" if count == 1 else "ages"
		return "The %d %s, their unlocks and every technology in the codex." % [count, noun]
	return fallback


static func _card_search_text(card: Dictionary) -> String:
	var parts: Array[String] = [String(card.get("title", "")), String(card.get("note", ""))]
	for raw_row: Variant in card.get("rows", []) as Array:
		if raw_row is Dictionary:
			var row: Dictionary = raw_row as Dictionary
			parts.append(String(row.get("label", "")))
			parts.append(String(row.get("value", "")))
			parts.append(String(row.get("detail", "")))
			for raw_key: Variant in row.get("keys", []) as Array:
				parts.append(str(raw_key))
	return "\n".join(parts).to_lower()


# --- Section: Ages & Research -------------------------------------------------

static func get_ages() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for age_id: StringName in SkirmishContentRegistry.get_age_ids():
		var age: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		if age == null:
			continue
		var cost: Dictionary = age.get_cost()
		var value: String = "Starting age"
		if age.order > 1:
			value = "%s · %s s" % [format_cost(cost), _format_number(age.research_time)]
		entries.append({
			"age_id": age.age_id,
			"order": age.order,
			"display_name": age.display_name,
			"description": age.description,
			"value": value,
			"cost_text": format_cost(cost),
			"research_time": age.research_time,
			"population_bonus": age.population_bonus,
			"required_building_ids": age.required_buildings.duplicate(),
			"required_building_names": _building_names(age.required_buildings),
			"unlocked_unit_ids": age.unlocked_units.duplicate(),
			"unlocked_unit_names": _unit_names(age.unlocked_units),
			"unlocked_building_ids": age.unlocked_buildings.duplicate(),
			"unlocked_building_names": _building_names(age.unlocked_buildings),
			"unlocked_tech_ids": age.unlocked_technologies.duplicate(),
			"unlocked_tech_names": _technology_names(age.unlocked_technologies),
			"unit_count": age.unlocked_units.size(),
			"building_count": age.unlocked_buildings.size(),
			"tech_count": age.unlocked_technologies.size(),
		})
	return entries


static func get_technologies() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var seen: Dictionary = {}
	for raw_age: Dictionary in get_ages():
		for tech_id: Variant in raw_age.get("unlocked_tech_ids", []) as Array:
			var typed_id: StringName = StringName(str(tech_id))
			if seen.has(typed_id):
				continue
			seen[typed_id] = true
			var entry: Dictionary = _technology_entry(typed_id)
			if not entry.is_empty():
				entry["age_name"] = String(raw_age.get("display_name", ""))
				entries.append(entry)
	for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
		if seen.has(tech_id):
			continue
		var extra: Dictionary = _technology_entry(tech_id)
		if not extra.is_empty():
			entries.append(extra)
	return entries


static func _technology_entry(tech_id: StringName) -> Dictionary:
	var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
	if tech == null:
		return {}
	var building_name: String = _building_name(tech.required_building)
	var value: String = "Tier %d" % tech.tier
	if not building_name.is_empty():
		value += " · Requires %s" % building_name
	var unlock_names: Array[String] = []
	unlock_names.append_array(_unit_names(tech.unlocked_units))
	unlock_names.append_array(_building_names(tech.unlocked_buildings))
	var detail: String = tech.description
	if not unlock_names.is_empty():
		detail += " Unlocks: %s." % ", ".join(unlock_names)
	return {
		"tech_id": tech.tech_id,
		"display_name": tech.display_name,
		"description": tech.description,
		"value": value,
		"tier": tech.tier,
		"required_building_name": building_name,
		"unlocks": unlock_names,
		"detail": detail,
	}


# --- Section: Counters --------------------------------------------------------

## Soft-counter rows with multipliers computed from live unit/building data.
static func get_counter_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for spec: Dictionary in COUNTER_EXAMPLES:
		rows.append(_build_counter_row(spec))
	rows.append(_row(
		"Infantry screens ranged & siege", [], "Formation tip",
		"Keep Swordsmen, Spearmen and Halberdiers between enemy cavalry and your Archers, Crossbowmen and siege engines. Cavalry beats ranged and siege one-on-one, so block charges with infantry."
	))
	return rows


static func _build_counter_row(spec: Dictionary) -> Dictionary:
	var attacker_id: StringName = spec["attacker"] as StringName
	var target_id: StringName = spec["target"] as StringName
	var attacker: Variant = _counter_subject(attacker_id)
	var target: Variant = _counter_subject(target_id)
	var title: String = String(spec.get("title", ""))
	var note: String = String(spec.get("note", ""))
	if attacker == null or target == null:
		return _row(title, [], "×%.2f damage" % float(spec.get("fallback", 1.0)),
			"%s. %s." % [note, "Counters are soft and depend on positioning and numbers."])
	var attacker_name: String = _subject_name(attacker, String(attacker_id))
	var target_name: String = _subject_name(target, String(target_id))
	var hint: Dictionary = CounterRules.get_counter_hint(attacker, target)
	var multiplier: float = float(hint.get("multiplier", 1.0))
	var breakdown: Dictionary = CounterRules.get_counter_multiplier(attacker, target)
	var damage_type: StringName = breakdown.get("damage_type", &"slash") as StringName
	var armor_type: StringName = breakdown.get("armor_type", &"light") as StringName
	var matrix_multiplier: float = float(breakdown.get("matrix_multiplier", 1.0))
	var tag_multiplier: float = float(breakdown.get("tag_multiplier", 1.0))
	var matched: Array = hint.get("matched_tags", []) as Array
	var tag_detail: String = "no tag bonus"
	if not matched.is_empty():
		var tag_names: Array[String] = []
		for raw_tag: Variant in matched:
			tag_names.append(String(raw_tag))
		tag_detail = "%s tag ×%.2f" % [", ".join(PackedStringArray(tag_names)), tag_multiplier]
	var detail: String = "%s vs %s: ×%.2f total damage (%s vs %s armor ×%.2f; %s). %s." % [
		attacker_name, target_name, multiplier, String(damage_type), String(armor_type),
		matrix_multiplier, tag_detail, note,
	]
	return _row(title, [], "×%.2f damage" % multiplier, detail)


static func _subject_name(definition: Variant, fallback: String) -> String:
	if definition is UnitDefinition:
		return (definition as UnitDefinition).display_name
	if definition is BuildingDefinition:
		return (definition as BuildingDefinition).display_name
	return fallback


static func _counter_subject(content_id: StringName) -> Variant:
	var unit_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(content_id)
	if unit_def != null:
		return unit_def
	return SkirmishContentRegistry.get_building_definition(content_id)


static func get_damage_matrix_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for damage_type: StringName in DAMAGE_TYPE_ORDER:
		var parts: Array[String] = []
		for armor_type: StringName in DamageMatrix.ARMOR_TYPES:
			parts.append("%s ×%.2f" % [String(armor_type).capitalize(), DamageMatrix.get_multiplier(damage_type, armor_type)])
		rows.append(_row(
			String(DAMAGE_TYPE_LABELS.get(damage_type, damage_type)), [], "", " · ".join(PackedStringArray(parts))
		))
	return rows


# --- Section: Heroes & Abilities ----------------------------------------------

## Nation hero roster rows: nation, hero, class, key skill and recall price.
static func get_hero_roster() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for nation_id: StringName in NationRegistry.get_nation_ids():
		var nation: NationDefinition = NationRegistry.get_nation_definition(nation_id)
		if nation == null:
			continue
		var hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition(nation)
		if hero == null:
			continue
		var skill_id: StringName = HeroSkillRules.get_nation_skill_id(nation_id)
		var skill_name: String = _ability_display_name(skill_id)
		var recall_cost: Dictionary = {"gold": 150, "food": 100}
		if hero.has_method("get_recall_cost"):
			var raw_recall_cost: Variant = hero.call("get_recall_cost")
			if raw_recall_cost is Dictionary:
				recall_cost = raw_recall_cost as Dictionary
		var detail: String = "HP %s · Move %s · Attack %s · Recall %s." % [
			_format_number(hero.max_health), _format_number(hero.move_speed),
			_format_number(hero.attack_damage), format_cost(recall_cost),
		]
		if not skill_name.is_empty():
			detail += " Nation skill: %s." % skill_name
		rows.append(_row(
			"%s — %s" % [hero.display_name, nation.display_name],
			[], "%s · %s" % [String(hero.hero_class).capitalize(), skill_name if not skill_name.is_empty() else "No nation skill"],
			detail
		))
	return rows


static func _hero_skill_owner_text(skill_id: StringName) -> String:
	if HeroSkillRules.UNIVERSAL_SKILL_IDS.has(skill_id):
		return "Available to every hero."
	for nation_id: StringName in NationRegistry.get_nation_ids():
		if HeroSkillRules.get_nation_skill_id(nation_id) != skill_id:
			continue
		var nation: NationDefinition = NationRegistry.get_nation_definition(nation_id)
		var hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition(nation)
		if nation == null:
			return ""
		if hero != null:
			return "Nation skill of %s (%s)." % [nation.display_name, hero.display_name]
		return "Nation skill of %s." % nation.display_name
	return ""


static func _ability_display_name(ability_id: StringName) -> String:
	if ability_id == &"":
		return ""
	for entry: Dictionary in get_abilities():
		if (entry.get("ability_id", &"") as StringName) == ability_id:
			return String(entry.get("display_name", ""))
	return ""


# --- Section: Map & Terrain ---------------------------------------------------

static func get_territory_sites() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for definition: CaptureSiteDefinition in CaptureSiteRegistry.get_definitions():
		var income_text: String = format_capture_site_income(definition)
		var detail: String = "%s Holds: %s. Capture time %s s for one unit; up to %d units capture faster. Contested sites stop progress." % [
			definition.description, income_text, _format_number(definition.capture_seconds), definition.max_capturers,
		]
		rows.append(_row(
			definition.display_name, [],
			"Radius %s m · +%s score/s" % [_format_number(definition.capture_radius), _format_number(definition.score_per_second)],
			detail
		))
	return rows


## One capture site's income text, e.g. `15 gold every 10 s`.
static func format_capture_site_income(definition: CaptureSiteDefinition, include_interval: bool = true) -> String:
	if definition == null:
		return "no resource income"
	var income_parts: Array[String] = []
	if definition.wood_per_interval > 0:
		income_parts.append("%d wood" % definition.wood_per_interval)
	if definition.gold_per_interval > 0:
		income_parts.append("%d gold" % definition.gold_per_interval)
	if definition.food_per_interval > 0:
		income_parts.append("%d food" % definition.food_per_interval)
	if income_parts.is_empty():
		return "no resource income"
	var income_text: String = ", ".join(PackedStringArray(income_parts))
	if include_interval and definition.income_interval > 0.0:
		return "%s every %s s" % [income_text, _format_number(definition.income_interval)]
	return income_text


## Summary of every authored capture site and its payout, e.g.
## `Crossroads (15 gold), River Ford (15 food) and Gold Pass (20 gold) pay every 10 s`.
static func get_capture_site_income_summary() -> String:
	var definitions: Array[CaptureSiteDefinition] = CaptureSiteRegistry.get_definitions()
	if definitions.is_empty():
		return "Captured sites"
	var uniform_interval: bool = true
	var first_interval: float = definitions[0].income_interval
	for definition: CaptureSiteDefinition in definitions:
		if not is_equal_approx(definition.income_interval, first_interval):
			uniform_interval = false
			break
	var parts: Array[String] = []
	for definition: CaptureSiteDefinition in definitions:
		var income_text: String = format_capture_site_income(definition, not uniform_interval)
		parts.append("%s (%s)" % [definition.display_name, income_text])
	var joined: String = _join_words(parts, "and")
	var verb: String = "pays" if definitions.size() == 1 else "pay"
	if uniform_interval and first_interval > 0.0:
		return "%s %s every %s s" % [joined, verb, _format_number(first_interval)]
	return "%s %s" % [joined, verb]


# --- Name resolution helpers --------------------------------------------------

static func _building_name(building_id: StringName) -> String:
	if building_id == &"":
		return ""
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
	if definition != null:
		return definition.display_name
	return String(building_id).trim_prefix("building.").capitalize()


static func _building_names(ids: Array[StringName]) -> Array[String]:
	var names: Array[String] = []
	for building_id: StringName in ids:
		names.append(_building_name(building_id))
	return names


static func _unit_name(unit_id: StringName) -> String:
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
	if definition != null:
		return definition.display_name
	return String(unit_id).trim_prefix("unit.").capitalize()


static func _unit_names(ids: Array[StringName]) -> Array[String]:
	var names: Array[String] = []
	for unit_id: StringName in ids:
		names.append(_unit_name(unit_id))
	return names


static func _technology_names(ids: Array[StringName]) -> Array[String]:
	var names: Array[String] = []
	for tech_id: StringName in ids:
		var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
		if definition != null:
			names.append(definition.display_name)
		else:
			names.append(String(tech_id).trim_prefix("tech.").capitalize())
	return names


static func _join_or(labels: Array[String], fallback: String) -> String:
	if labels.is_empty():
		return fallback
	return " or ".join(PackedStringArray(labels)) if labels.size() > 1 else labels[0]


## Joins labels with commas and a final conjunction, e.g. `A, B and C`.
static func _join_words(labels: Array[String], conjunction: String) -> String:
	if labels.is_empty():
		return ""
	if labels.size() == 1:
		return labels[0]
	if labels.size() == 2:
		return "%s %s %s" % [labels[0], conjunction, labels[1]]
	var head: PackedStringArray = PackedStringArray()
	for index: int in range(labels.size() - 1):
		head.append(labels[index])
	return "%s %s %s" % [", ".join(head), conjunction, labels[labels.size() - 1]]
