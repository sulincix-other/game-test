class_name SkirmishHudFormat
extends RefCounted
## Pure text formatting helpers shared by the skirmish HUD, match wiring and tests.
##
## Presentation only: nothing here reads or mutates gameplay state.

const RESOURCE_ORDER: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
const RESOURCE_LABELS: Dictionary = {
	&"wood": "Wood",
	&"stone": "Stone",
	&"gold": "Gold",
	&"food": "Food",
	&"berry": "Berry",
	&"sheep": "Sheep",
	&"deer": "Deer",
	&"boar": "Boar",
	&"fish": "Fish",
}
const COMPACT_SUFFIX: Dictionary = {
	&"wood": "w",
	&"stone": "s",
	&"gold": "g",
	&"food": "f",
}

## Build bar order and the canonical display names used when no definition is
## available (the HUD prefers the live BuildingDefinition.display_name).
const BUILDING_ORDER: Array[StringName] = [
	&"building.town_center",
	&"building.campfire",
	&"building.resource_camp",
	&"building.barracks",
	&"building.archery_range",
	&"building.stable",
	&"building.workshop",
	&"building.watchtower",
	&"building.blacksmith",
	&"building.healing_shrine",
	&"building.wooden_wall",
	&"building.stone_wall",
	&"building.market",
	&"building.tavern",
	&"building.university",
	&"building.castle",
	&"building.dock",
	&"building.field",
]
const BUILDING_DISPLAY_NAMES: Dictionary = {
	&"building.town_center": "Town Center",
	&"building.campfire": "Campfire",
	&"building.resource_camp": "Resource Camp",
	&"building.barracks": "Barracks",
	&"building.archery_range": "Archery Range",
	&"building.stable": "Stable",
	&"building.workshop": "Workshop",
	&"building.watchtower": "Watchtower",
	&"building.blacksmith": "Blacksmith",
	&"building.healing_shrine": "Healing Shrine",
	&"building.wooden_wall": "Wooden Wall",
	&"building.stone_wall": "Stone Wall",
	&"building.reinforced_wall": "Reinforced Wall",
	&"building.stone_gate": "Stone Gate",
	&"building.reinforced_gate": "Reinforced Gate",
	&"building.great_gate": "Great Gate",
	&"building.guard_tower": "Guard Tower",
	&"building.ballista_tower": "Ballista Tower",
	&"building.market": "Market",
	&"building.tavern": "Tavern",
	&"building.siege_foundry": "Siege Foundry",
	&"building.command_post": "Command Post",
	&"building.university": "University",
	&"building.grand_bastion": "Grand Bastion",
	&"building.castle": "Castle",
	&"building.grand_castle": "Grand Castle",
	&"building.dock": "Dock",
	&"building.wooden_bridge": "Wooden Bridge",
	&"building.field": "Field",
}

const RESULT_PROMPT_TEXT: String = "Press Enter to skirmish again"


## "100 wood, 20 stone" (only non-zero entries, fixed wood/stone/gold/food order).
static func format_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: StringName in RESOURCE_ORDER:
		var amount: int = int(cost.get(kind, cost.get(String(kind), 0)))
		if amount > 0:
			parts.append("%d %s" % [amount, String(RESOURCE_LABELS[kind]).to_lower()])
	if parts.is_empty():
		return "Free"
	return ", ".join(parts)


## "100w 20s 30g 10f" for compact build-bar buttons and tile badges.
static func format_compact_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: StringName in RESOURCE_ORDER:
		var amount: int = int(cost.get(kind, cost.get(String(kind), 0)))
		if amount > 0:
			parts.append("%d%s" % [amount, String(COMPACT_SUFFIX[kind])])
	if parts.is_empty():
		return "Free"
	return " ".join(parts)


## "Wood 200    Stone 100    Gold 50    Food 100" when food is provided (>=
## 0); the legacy three-resource call keeps its original three-pool text.
static func format_resources(wood: int, stone: int, gold: int, food: int = -1) -> String:
	var base: String = "Wood %d    Stone %d    Gold %d" % [
		maxi(wood, 0), maxi(stone, 0), maxi(gold, 0),
	]
	if food < 0:
		return base
	return "%s    Food %d" % [base, maxi(food, 0)]


static func format_population(used: int, cap: int) -> String:
	return "Population %d / %d" % [maxi(used, 0), maxi(cap, 0)]


## Right-click instruction for an own ship selection card: landing hint while
## carrying passengers, boarding hint while empty, "" for invalid input.
static func format_ship_transport_instruction(passengers: int) -> String:
	if passengers < 0:
		return ""
	if passengers > 0:
		return "Right-click a valid shore to land next passenger."
	return "Right-click ship to embark land units."


## "Cargo 3 / 8" for a selected ship; "" when the ship has no capacity.
static func format_ship_cargo_line(passengers: int, capacity: int) -> String:
	if capacity <= 0:
		return ""
	return "Cargo %d / %d" % [maxi(passengers, 0), capacity]


## Multi-selection transport summary/hint for groups containing ships:
## "Cargo 3 / 8 across 2 ships  ·  Right-click shore to land" or
## "Cargo 0 / 5  ·  Right-click own ship to embark land units"; "" when no ships.
static func format_group_transport_line(
	ship_count: int, land_count: int, loaded_ship_count: int,
	passengers: int, capacity: int
) -> String:
	if ship_count <= 0:
		return ""
	var parts: Array[String] = []
	if capacity > 0:
		if ship_count > 1:
			parts.append("Cargo %d / %d across %d ships" % [
				maxi(passengers, 0), capacity, ship_count,
			])
		else:
			parts.append("Cargo %d / %d" % [maxi(passengers, 0), capacity])
	if land_count > 0 and loaded_ship_count > 0:
		parts.append("Right-click ship to embark, shore to land")
	else:
		if land_count > 0:
			parts.append("Right-click own ship to embark land units")
		if loaded_ship_count > 0:
			parts.append("Right-click shore to land")
	return "  ·  ".join(parts)


## Morale status line for a unit when the morale/rout option is active:
## "Morale 70 / 100 — Steady", "… — Shaken (…)" or
## "Routed — recovering (Morale 14 / 100)  ·  cannot attack".
static func format_morale_line(morale: float, state: StringName = &"") -> String:
	var value: float = MoraleRules.clamp_morale(morale)
	var resolved: StringName = (
		state if MoraleRules.STATES.has(state) else MoraleRules.get_state(value)
	)
	match resolved:
		MoraleRules.STATE_ROUTED:
			return "Routed — recovering (Morale %d / 100)  ·  cannot attack" % int(roundf(value))
		MoraleRules.STATE_SHAKEN:
			return "Morale %d / 100 — Shaken (−10%% damage, −5%% speed)" % int(roundf(value))
	return "Morale %d / 100 — Steady" % int(roundf(value))


## Group morale summary for multi-selection cards ("" when all steady/empty).
static func format_morale_summary(states: Array[StringName]) -> String:
	var routed: int = 0
	var shaken: int = 0
	for state: StringName in states:
		if state == MoraleRules.STATE_ROUTED:
			routed += 1
		elif state == MoraleRules.STATE_SHAKEN:
			shaken += 1
	if routed > 0 and shaken > 0:
		return "%d routed — recovering  ·  %d shaken" % [routed, shaken]
	if routed > 0:
		return "%d routed — recovering" % routed
	if shaken > 0:
		return "%d shaken" % shaken
	return ""


## Selection-card stance line ("Stance: Defend"); "" when stances are not
## supported by the world or the stance id is not a real CombatStance value.
static func format_stance_line(stance: StringName, supported: bool = true) -> String:
	if not supported or not CombatStance.is_valid(stance):
		return ""
	return "Stance: %s" % CombatStance.get_display_name(stance)


static func format_train_button_text(unit_name: String, cost: Dictionary) -> String:
	return "Train %s (%s)" % [unit_name, format_cost(cost)]


static func format_build_button_text(building_name: String, cost: Dictionary) -> String:
	return "%s\n%s" % [building_name, format_compact_cost(cost)]


static func format_health(current: float, maximum: float) -> String:
	if maximum <= 0.0:
		return "-- / --"
	return "%d / %d" % [int(round(maxf(current, 0.0))), int(round(maximum))]


static func get_result_title(winner_player_id: int, local_player_id: int = 1) -> String:
	if winner_player_id == 0:
		return "DRAW"
	return "VICTORY" if winner_player_id == local_player_id else "DEFEAT"


static func get_result_message(winner_player_id: int, local_player_id: int = 1) -> String:
	if winner_player_id == 0:
		return "Both settlements have fallen."
	if winner_player_id == local_player_id:
		return "The enemy Town Center has fallen. Test Valley is yours."
	return "Your Town Center has fallen. The enemy holds Test Valley."


## Worker task readout, including what the worker is carrying when relevant.
static func format_worker_status(task: StringName, carried_kind: StringName, carried_amount: int) -> String:
	var carry_text: String = ""
	var kind_label: String = String(RESOURCE_LABELS.get(carried_kind, "")).to_lower()
	if carried_amount > 0 and not kind_label.is_empty():
		carry_text = " (carrying %d %s)" % [carried_amount, kind_label]
	match task:
		&"idle":
			return "Idle" + carry_text
		&"move":
			return "Moving" + carry_text
		&"gather":
			if kind_label.is_empty():
				return "Gathering" + carry_text
			return "Gathering %s%s" % [kind_label, carry_text]
		&"deliver":
			return "Delivering%s" % carry_text
		&"build":
			return "Building%s" % carry_text
		&"repair":
			return "Repairing%s" % carry_text
		&"plant":
			return "Planting sapling%s" % carry_text
		&"attack":
			return "Fighting%s" % carry_text
	if task == &"":
		return "Idle" + carry_text
	return String(task).capitalize() + carry_text


static func format_role_status(role: StringName, attacking: bool) -> String:
	var role_text: String = String(role).capitalize() if not String(role).is_empty() else "Unit"
	if attacking:
		return "%s  ·  Fighting" % role_text
	return "%s  ·  Ready" % role_text


static func format_building_status(constructed: bool, progress: float) -> String:
	if constructed:
		return "Operational"
	return "Under construction %d%%" % int(clampf(progress, 0.0, 1.0) * 100.0)


static func format_resource_node_status(kind: StringName, remaining: int, maximum: int) -> String:
	var label: String = String(RESOURCE_LABELS.get(kind, String(kind).capitalize()))
	return "%s deposit  ·  %d / %d remaining" % [label, maxi(remaining, 0), maxi(maximum, 0)]


## Accepts legacy unit-id entries or queue entry dictionaries
## `{"unit_id": StringName, "is_drill": bool}`; drill entries are marked "(drill)".
static func format_queue_text(queue: Array, progress: float, unit_names: Dictionary = {}) -> String:
	if queue.is_empty():
		return "Queue empty"
	var names: Array[String] = []
	for entry: Variant in queue:
		var unit_id: StringName = &""
		var is_drill: bool = false
		if entry is Dictionary:
			var entry_dict: Dictionary = entry as Dictionary
			unit_id = StringName(str(entry_dict.get("unit_id", &"")))
			is_drill = bool(entry_dict.get("is_drill", false))
		else:
			unit_id = StringName(str(entry))
		var label: String = String(unit_names.get(unit_id, humanize_unit_id(unit_id)))
		if is_drill:
			label = "%s (drill)" % label
		names.append(label)
	var head: String = "Training %s %d%%" % [names[0], int(clampf(progress, 0.0, 1.0) * 100.0)]
	if names.size() > 1:
		return "%s  ·  Queue: %s" % [head, ", ".join(names.slice(1))]
	return head


## "unit.man_at_arms" -> "Man At Arms" (fallback when no definition name exists).
static func humanize_unit_id(unit_id: StringName) -> String:
	var raw: String = String(unit_id).replace("unit.", "")
	var words: Array[String] = []
	for part: String in raw.split("_", false):
		words.append(part.capitalize())
	if words.is_empty():
		return raw
	return " ".join(words)


## "Drill Swordsman · Barracks (36 wood, 12 gold)".
static func format_drill_button_text(unit_name: String, building_name: String, drill_cost: Dictionary) -> String:
	return "Drill %s · %s (%s)" % [unit_name, building_name, format_cost(drill_cost)]


## "Farmer · +60% wood".
static func format_specialize_button_text(display_name: String, bonus_summary: String) -> String:
	var summary: String = bonus_summary.strip_edges()
	if summary.is_empty():
		return display_name
	return "%s · %s" % [display_name, summary]


## Fallback bonus text from definition fields when no authored summary exists.
static func format_specialization_bonus(
	bonus_resources: Array,
	gather_rate_multiplier: float,
	build_speed_multiplier: float
) -> String:
	var parts: Array[String] = []
	if gather_rate_multiplier > 1.0 and not bonus_resources.is_empty():
		var kinds: Array[String] = []
		for kind: Variant in bonus_resources:
			var kind_id: StringName = StringName(str(kind))
			kinds.append(String(RESOURCE_LABELS.get(kind_id, String(kind_id))).to_lower())
		var percent: int = int(round((gather_rate_multiplier - 1.0) * 100.0))
		parts.append("+%d%% %s" % [percent, " & ".join(kinds)])
	if build_speed_multiplier > 1.0:
		var build_percent: int = int(round((build_speed_multiplier - 1.0) * 100.0))
		parts.append("+%d%% build speed" % build_percent)
	if parts.is_empty():
		return "No bonus"
	return " · ".join(parts)


## Fallback drawback text from definition fields when no authored summary exists.
static func format_specialization_drawback(
	off_role_multiplier: float, build_speed_multiplier: float
) -> String:
	var parts: Array[String] = []
	if is_finite(off_role_multiplier) and off_role_multiplier >= 0.0 and off_role_multiplier < 1.0:
		parts.append("-%d%% other gathering" % int(round((1.0 - off_role_multiplier) * 100.0)))
	if is_finite(build_speed_multiplier) and build_speed_multiplier > 0.0 and build_speed_multiplier < 1.0:
		parts.append("-%d%% build speed" % int(round((1.0 - build_speed_multiplier) * 100.0)))
	if parts.is_empty():
		return "No drawback"
	return " · ".join(parts)


## "Advantage: +60% wood · Drawback: -20% other gathering · -25% build speed".
static func format_specialization_terms(bonus_summary: String, drawback_summary: String) -> String:
	var bonus: String = bonus_summary.strip_edges()
	if bonus == "No bonus":
		bonus = ""
	var drawback: String = drawback_summary.strip_edges()
	if drawback == "No drawback":
		drawback = ""
	var parts: Array[String] = []
	if not bonus.is_empty():
		parts.append("Advantage: %s" % bonus)
	if not drawback.is_empty():
		parts.append("Drawback: %s" % drawback)
	return " · ".join(parts)


## "Wood 1.28/s · Stone 0.80/s · Gold 0.80/s · Build 1.0x".
static func format_effective_rates(
	wood_rate: float, stone_rate: float, gold_rate: float, build_power: float
) -> String:
	return "Wood %.2f/s · Stone %.2f/s · Gold %.2f/s · Build %.1fx" % [
		wood_rate, stone_rate, gold_rate, build_power,
	]


## "Swordsman ×2, Archer" (first-seen order; extra types collapsed to "+N more").
static func format_composition(names: Array, max_types: int = 4) -> String:
	var order: Array[String] = []
	var counts: Dictionary = {}
	for entry: Variant in names:
		var label: String = str(entry).strip_edges()
		if label.is_empty():
			label = "Unit"
		if not counts.has(label):
			order.append(label)
			counts[label] = 0
		counts[label] = int(counts[label]) + 1
	var parts: Array[String] = []
	var limit: int = maxi(max_types, 1)
	for index: int in range(order.size()):
		if index >= limit:
			break
		var label: String = order[index]
		var count: int = int(counts[label])
		parts.append("%s ×%d" % [label, count] if count > 1 else label)
	var remaining: int = order.size() - limit
	if remaining > 0:
		parts.append("+%d more" % remaining)
	return ", ".join(parts)


## "3 units · Swordsman ×2, Archer" for the multi-select card title.
static func format_multi_selection_title(names: Array, max_types: int = 4) -> String:
	var total: int = names.size()
	var noun: String = "unit" if total == 1 else "units"
	return "%d %s · %s" % [total, noun, format_composition(names, max_types)]


## "Infantry ×2  ·  Ranged" role mix for the multi-select status line.
static func format_role_mix(roles: Array) -> String:
	var order: Array[String] = []
	var counts: Dictionary = {}
	for entry: Variant in roles:
		var label: String = str(entry).strip_edges()
		if label.is_empty():
			label = "Unit"
		if not counts.has(label):
			order.append(label)
			counts[label] = 0
		counts[label] = int(counts[label]) + 1
	var parts: Array[String] = []
	for label: String in order:
		var count: int = int(counts[label])
		parts.append("%s ×%d" % [label, count] if count > 1 else label)
	if parts.is_empty():
		return "Selected"
	return "  ·  ".join(parts)


static func describe_reason(reason: StringName) -> String:
	match reason:
		&"ok":
			return "OK"
		&"unknown_building":
			return "Unknown building."
		&"out_of_bounds":
			return "Cannot build outside the valley."
		&"blocked":
			return "Blocked by another structure or resource."
		&"not_enough_resources":
			return "Not enough resources."
		&"match_over":
			return "The match is already over."
		&"not_owner":
			return "That building belongs to the enemy."
		&"not_constructed":
			return "That building is not finished yet."
		&"cannot_train":
			return "That building cannot train this unit."
		&"queue_full":
			return "Production queue is full."
		&"population_cap":
			return "Population cap reached. Build a Town Center or Resource Camp."
		&"no_workers", &"no_worker":
			return "Select at least one Worker first."
		&"not_placing":
			return "No building is being placed."
		&"no_target":
			return "Nothing there."
		&"not_worker":
			return "Only Workers can do that."
		&"unknown_specialization":
			return "Unknown specialization."
		&"already_specialized":
			return "That Worker is already specialized."
		&"max_age":
			return "Already at the final age."
		&"advancing":
			return "Already advancing to the next age."
		&"missing_building":
			return "Required building is missing."
		&"unknown_tech":
			return "Unknown technology."
		&"age_locked":
			return "Requires a later age."
		&"already_researched":
			return "Already researched."
		&"missing_prerequisite":
			return "Prerequisites are not met."
		&"research_in_progress":
			return "Another research is already in progress."
		&"already_upgrading":
			return "That building is already upgrading."
		&"no_upgrade":
			return "That building has no upgrade."
		&"upgrade_blocked":
			return "Needs more room to upgrade."
		&"nation_locked":
			return "Not available to your nation."
		&"not_buildable":
			return "Upgrade-only: upgrade a lower building instead."
		&"wall_endpoint":
			return "Wall line endpoints cannot become a gate."
		&"wall_pair_not_collinear":
			return "Gate needs an adjacent wall in the same line."
		&"wall_neighbor_missing":
			return "Gate needs a completed adjacent wall of the same type."
		&"wall_pair_not_owned":
			return "Both walls in the gate pair must be yours."
		&"wall_pair_not_same_tier":
			return "Both walls in the gate pair must be the same wall tier."
		&"wall_pair_incomplete":
			return "Both walls in the gate pair must be completed."
		&"wall_pair_busy":
			return "That wall is already part of another upgrade."
		&"heroes_disabled":
			return "Heroes are not enabled in this match."
		&"hero_alive":
			return "Your hero is still alive."
		&"no_fallen_hero":
			return "Your hero has not fallen."
		&"recall_in_progress":
			return "Your hero is already being recalled."
		&"town_center_required":
			return "A completed Town Center is required to recall your hero."
		&"no_space":
			return "No free space beside the Town Center."
		&"eliminated":
			return "Your nation has been eliminated."
		&"match_inactive":
			return "The match is not active."
		&"no_hero":
			return "No hero available."
		&"hero_dead":
			return "Your hero has fallen."
		&"unknown_skill":
			return "Unknown hero skill."
		&"on_cooldown":
			return "Skill is on cooldown."
		&"out_of_range":
			return "Target is out of range."
		&"no_targets":
			return "No targets in range."
		&"needs_siege":
			return "Siege weapons are required to attack stone fortifications."
		&"invalid_option":
			return "That upgrade is not available for this building."
	if String(reason).is_empty():
		return "Order rejected."
	return "Order rejected (%s)." % String(reason)

## Positive resource entries for compact cost badges (wood/stone/gold/food).
static func get_cost_entries(cost: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for kind: StringName in RESOURCE_ORDER:
		var amount: int = int(cost.get(kind, cost.get(String(kind), 0)))
		if amount > 0:
			entries.append({"kind": kind, "amount": amount})
			if entries.size() >= 4:
				break
	return entries


## Multi-line tile/button tooltip: name, cost, description and block reason.
static func format_tile_tooltip(
	display_name: String,
	cost: Dictionary,
	description: String = "",
	state_text: String = ""
) -> String:
	var lines: Array[String] = []
	var title: String = display_name.strip_edges()
	if not title.is_empty():
		lines.append(title)
	if cost != null and not cost.is_empty():
		lines.append("Cost: %s" % format_cost(cost))
	var clean_description: String = description.strip_edges()
	if not clean_description.is_empty():
		lines.append(clean_description)
	var clean_state: String = state_text.strip_edges()
	if not clean_state.is_empty():
		lines.append(clean_state)
	return "\n".join(lines)


## Short queue/progress caption for the menu status strip (<= ~24 chars).
static func format_short_queue_text(queue: Array, progress: float, unit_names: Dictionary = {}) -> String:
	if queue.is_empty():
		return "Queue empty"
	var first_id: StringName = &""
	var is_drill: bool = false
	var first_entry: Variant = queue[0]
	if first_entry is Dictionary:
		var entry_dict: Dictionary = first_entry as Dictionary
		first_id = StringName(str(entry_dict.get("unit_id", &"")))
		is_drill = bool(entry_dict.get("is_drill", false))
	else:
		first_id = StringName(str(first_entry))
	var label: String = String(unit_names.get(first_id, humanize_unit_id(first_id)))
	if is_drill:
		label = "%s drill" % label
	var text: String = "%s %d%%" % [label, int(round(clampf(progress, 0.0, 1.0) * 100.0))]
	if queue.size() > 1:
		text = "%s  ×%d" % [text, queue.size()]
	return text


## Short active-progress caption: "42% · 18s" or "42%".
static func format_progress_caption(progress: float, remaining: float = 0.0) -> String:
	var percent: int = int(round(clampf(progress, 0.0, 1.0) * 100.0))
	if remaining > 0.0:
		return "%d%% · %ds" % [percent, int(ceil(remaining))]
	return "%d%%" % percent


## Short header status line: keeps only the first non-empty line, trimmed and
## in full. The [param _max_chars] argument is kept for call-site compatibility;
## labels wrap or expand instead of truncating text.
static func first_line(text: String, _max_chars: int = 28) -> String:
	for raw_line: String in text.split("\n"):
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue
		return line
	return ""


## HUD/inspect lines for hero level, XP progress, next unlock and active relic.
static func format_hero_progression_lines(progression: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if progression.is_empty():
		return lines
	var level: int = int(progression.get("level", 0))
	var max_level: int = int(progression.get("max_level", 0))
	var xp: int = int(progression.get("xp", 0))
	var xp_to_next: int = int(progression.get("xp_to_next", 0))
	if xp_to_next <= 0 or (max_level > 0 and level >= max_level):
		lines.append("Level %d / %d  ·  Max level" % [level, max_level])
	else:
		var progress: float = clampf(float(progression.get("xp_progress", 0.0)), 0.0, 1.0)
		lines.append("Level %d / %d  ·  XP %d / %d (%d%%)" % [
			level, max_level, xp, xp_to_next, int(round(progress * 100.0)),
		])
	var next_unlock: Dictionary = progression.get("next_unlock", {}) as Dictionary
	if not next_unlock.is_empty():
		var headline: String = str(next_unlock.get("headline", "")).strip_edges()
		if headline.is_empty():
			headline = "Next class unlock: %s" % _class_unlock_text(next_unlock)
		lines.append(headline)
	elif max_level > 0 and level >= max_level:
		lines.append("All class abilities unlocked")
	else:
		lines.append("No further class ability unlocks")
	var active_raw: Variant = progression.get("active_skill_names", [])
	if active_raw is Array and not (active_raw as Array).is_empty():
		var active_names: PackedStringArray = PackedStringArray()
		for raw_name: Variant in active_raw as Array:
			var skill_name: String = str(raw_name).strip_edges()
			if not skill_name.is_empty():
				active_names.append(skill_name)
		if not active_names.is_empty():
			lines.append("Active skill bar: %s (usable from level 1)" % ", ".join(active_names))
	lines.append(format_hero_relic_line(progression))
	return lines


## Short class-ability unlock label, e.g. "Healing Aura (level 3)".
static func _class_unlock_text(entry: Dictionary) -> String:
	var unlock_name: String = str(entry.get("display_name", "")).strip_edges()
	if unlock_name.is_empty():
		unlock_name = String(entry.get("ability_id", &""))
	return "%s (level %d)" % [unlock_name, int(entry.get("unlock_level", 0))]


## Single-line relic summary for a hero progression dictionary.
static func format_hero_relic_line(progression: Dictionary) -> String:
	if progression.is_empty():
		return "Relic: none"
	var relic_id: StringName = progression.get("relic_id", &"") as StringName
	if relic_id == &"":
		return "Relic: none"
	var relic_name: String = str(progression.get("relic_name", "")).strip_edges()
	if relic_name.is_empty():
		relic_name = String(relic_id)
	var summary: String = str(progression.get("relic_summary", "")).strip_edges()
	var line: String = "Relic: %s" % relic_name
	if not summary.is_empty():
		line += " — %s" % summary
	var slots: int = int(progression.get("relic_slots", 0))
	if slots > 0:
		line += " (%d/%d slots)" % [int(progression.get("relic_slots_used", 1)), slots]
	return line


## Compact status-strip string, e.g. "Lv 2 · XP 60/135 · Sunstone".
static func format_hero_progression_compact(progression: Dictionary) -> String:
	if progression.is_empty():
		return ""
	var level: int = int(progression.get("level", 0))
	var xp_to_next: int = int(progression.get("xp_to_next", 0))
	var parts: Array[String] = []
	if xp_to_next <= 0:
		parts.append("Lv %d · Max level" % level)
	else:
		parts.append("Lv %d · XP %d/%d" % [level, int(progression.get("xp", 0)), xp_to_next])
	var relic_id: StringName = progression.get("relic_id", &"") as StringName
	if relic_id != &"":
		var relic_name: String = str(progression.get("relic_name", "")).strip_edges()
		parts.append(relic_name if not relic_name.is_empty() else String(relic_id))
	else:
		parts.append("No relic")
	return " · ".join(parts)


## Selection-context keys consumed by the Hero tab and the inspect page.
static func build_hero_rpg_context(progression: Dictionary) -> Dictionary:
	if progression.is_empty():
		return {}
	var next_unlock: Dictionary = progression.get("next_unlock", {}) as Dictionary
	var next_unlock_text: String = ""
	var next_unlock_headline: String = ""
	if not next_unlock.is_empty():
		next_unlock_text = _class_unlock_text(next_unlock)
		next_unlock_headline = str(next_unlock.get("headline", "")).strip_edges()
		if next_unlock_headline.is_empty():
			next_unlock_headline = "Next class unlock: %s" % next_unlock_text
	var lines: Array[String] = format_hero_progression_lines(progression)
	return {
		"hero_level": int(progression.get("level", 0)),
		"hero_max_level": int(progression.get("max_level", 0)),
		"hero_xp": int(progression.get("xp", 0)),
		"hero_xp_to_next": int(progression.get("xp_to_next", 0)),
		"hero_next_unlock_text": next_unlock_text,
		"hero_next_unlock_headline": next_unlock_headline,
		"hero_next_unlock_category": "class_ability" if not next_unlock.is_empty() else "",
		"hero_active_skill_names": progression.get("active_skill_names", [] as Array),
		"hero_relic_id": progression.get("relic_id", &"") as StringName,
		"hero_relic_name": str(progression.get("relic_name", "")),
		"hero_relic_summary": str(progression.get("relic_summary", "")),
		"hero_owned_relic_ids": progression.get("owned_relic_ids", [] as Array[StringName]),
		"hero_equipped_relic_ids": progression.get("equipped_relic_ids", [] as Array[StringName]),
		"hero_rpg_compact": format_hero_progression_compact(progression),
		"hero_relic_text": format_hero_relic_line(progression),
		"hero_rpg_text": "\n".join(lines),
	}

