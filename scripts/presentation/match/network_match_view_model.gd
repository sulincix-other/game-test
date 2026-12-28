class_name NetworkMatchViewModel
extends RefCounted
## Pure derivations/formatting for the networked skirmish HUD.
##
## Everything here reads [NetworkMatchMirror] snapshots, [MatchRoster] and
## content registries; nothing touches scene nodes, so the HUD rows and command
## options are unit-testable. Values the server snapshot does not carry
## (population cap, production queue, research progress) are either estimated
## from mirrored entities or omitted instead of being invented as facts.

const TEAM_NAMES: Array[String] = ["A", "B", "C", "D", "E", "F", "G", "H"]
const TASK_LABELS: Dictionary = {
	&"idle": "Idle", &"move": "Moving", &"gather": "Gathering", &"deliver": "Delivering",
	&"build": "Building", &"attack": "Attacking", &"carry": "Carrying",
}
const RESULT_REASON_FORFEIT: String = "Forfeit"

static var _ability_cache: Dictionary = {}


## Resolves an [AbilityDefinition] from the shared ability folder (cached).
static func ability_definition(ability_id: StringName) -> AbilityDefinition:
	if _ability_cache.is_empty():
		_ability_cache = HeroAbilityTree.load_ability_library()
	return _ability_cache.get(ability_id, null) as AbilityDefinition


static func format_clock(seconds: float) -> String:
	var total: int = maxi(int(floor(maxf(seconds, 0.0))), 0)
	return "%02d:%02d" % [total / 60, total % 60]


static func team_label(team_id: int) -> String:
	if team_id <= 0:
		return "Neutral"
	var index: int = clampi(team_id - 1, 0, TEAM_NAMES.size() - 1)
	return "Team %s" % TEAM_NAMES[index]


static func team_color(team_id: int) -> Color:
	if team_id <= 0:
		return Color(0.54, 0.58, 0.62, 1.0)
	return LobbyRosterModel.team_color(team_id)


static func nation_display_name(nation_id: StringName) -> String:
	var definition: NationDefinition = NationRegistry.get_nation_definition(nation_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name
	return "Random" if nation_id == &"" else String(nation_id)


static func age_display_name(age_id: StringName) -> String:
	var definition: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name
	return SkirmishHudFormat.humanize_unit_id(age_id)


static func task_label(task: StringName) -> String:
	return String(TASK_LABELS.get(task, String(task).capitalize() if not String(task).is_empty() else "Idle"))


static func can_afford(wallet: Dictionary, cost: Dictionary) -> bool:
	for raw_key: Variant in cost.keys():
		var key: String = String(raw_key)
		if int(wallet.get(key, 0)) < int(cost[raw_key]):
			return false
	return true


# --- Top bar / economy ---------------------------------------------------------

## Everything the top resource strip shows for the local seat.
static func build_top_bar(mirror: NetworkMatchMirror, elapsed_override: float = -1.0) -> Dictionary:
	var local_slot: int = mirror.get_local_slot()
	var wallet: Dictionary = mirror.get_player_state(local_slot)
	var wood: int = int(wallet.get("wood", 0))
	var stone: int = int(wallet.get("stone", 0))
	var gold: int = int(wallet.get("gold", 0))
	var food: int = int(wallet.get("food", 0))
	var age_id: StringName = StringName(String(wallet.get("age", mirror.get_option_string("starting_age_id", "age.outpost"))))
	var elapsed: float = elapsed_override if elapsed_override >= 0.0 else mirror.get_elapsed()
	var local_team: int = mirror.get_local_team()
	var team_score: int = mirror.get_team_score(local_team)
	var score_target: int = int(mirror.get_match_options().get("score_target", 600))
	var territory_enabled: bool = mirror.get_option_bool("territory_enabled", false) or mirror.get_site_count() > 0
	var territory_text: String = ""
	if territory_enabled:
		territory_text = "%s %d / %d" % [team_label(local_team), team_score, score_target]
	return {
		"wood": wood, "stone": stone, "gold": gold, "food": food,
		"resources_text": SkirmishHudFormat.format_resources(wood, stone, gold, food),
		"wallet": {"wood": wood, "stone": stone, "gold": gold, "food": food},
		"age_id": age_id, "age_text": age_display_name(age_id),
		"clock_text": format_clock(elapsed), "elapsed": elapsed,
		"score": team_score, "score_target": score_target,
		"territory_enabled": territory_enabled, "territory_text": territory_text,
		"pop_text": "Units %d" % mirror.estimate_population(local_slot),
		"territory_clock_text": _territory_clock_text(mirror, elapsed),
	}


static func _territory_clock_text(mirror: NetworkMatchMirror, elapsed: float) -> String:
	if not mirror.get_option_bool("territory_enabled", false) and mirror.get_site_count() == 0:
		return ""
	var limit: int = int(mirror.get_match_options().get("match_time_limit_seconds", 900))
	if limit <= 0:
		return ""
	return "Limit %s" % format_clock(maxf(float(limit) - elapsed, 0.0))


# --- Roster / team panel -------------------------------------------------------

## One row per active seat (humans + AI) with team/nation/economy summary.
static func build_roster_rows(mirror: NetworkMatchMirror, room_state: Dictionary = {}) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var roster: MatchRoster = mirror.get_roster()
	var connected_by_slot: Dictionary = {}
	for raw: Variant in room_state.get("players", []) as Array:
		if raw is Dictionary:
			var player: Dictionary = raw as Dictionary
			connected_by_slot[int(player.get("slot", 0))] = player
	for player_id: int in mirror.get_active_player_ids():
		var team_id: int = mirror.get_team_for_player(player_id)
		var state: Dictionary = mirror.get_player_state(player_id)
		var nation_id: StringName = mirror.get_player_nation_id(player_id)
		var name_text: String = "Player %d" % player_id
		var is_ai: bool = false
		if roster != null:
			name_text = roster.get_player_name(player_id)
			is_ai = roster.get_slot_kind(player_id) == MatchRoster.KIND_AI
		if connected_by_slot.has(player_id):
			var live: Dictionary = connected_by_slot[player_id] as Dictionary
			if bool(live.get("is_ai", false)):
				is_ai = true
			var live_name: String = String(live.get("name", ""))
			if not live_name.is_empty():
				name_text = live_name
		rows.append({
			"slot": player_id, "name": name_text, "is_ai": is_ai,
			"is_local": player_id == mirror.get_local_slot(),
			"team_id": team_id, "team_label": team_label(team_id),
			"team_color": team_color(team_id),
			"nation_id": nation_id, "nation_name": nation_display_name(nation_id),
			"eliminated": bool(state.get("eliminated", false)),
			"wood": int(state.get("wood", 0)), "gold": int(state.get("gold", 0)),
			"score": int(state.get("score", 0)),
			"age_text": age_display_name(StringName(String(state.get("age", &"")))),
			"summary": "%s  ·  %s  ·  %s" % [
				name_text, team_label(team_id), nation_display_name(nation_id),
			],
		})
	return rows


# --- Territory sites -----------------------------------------------------------

static func build_site_rows(mirror: NetworkMatchMirror) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for site: Dictionary in mirror.get_sites():
		var owner_team: int = int(site.get("owner_team", 0))
		var capturing: int = int(site.get("capturing_team", 0))
		var progress: float = clampf(float(site.get("progress", 0.0)), 0.0, 1.0)
		var contested: bool = bool(site.get("contested", false))
		var status_text: String = "Neutral"
		if contested:
			status_text = "Contested"
		elif owner_team > 0 and capturing == 0:
			status_text = "%s holds" % team_label(owner_team)
		elif capturing > 0:
			status_text = "%s capturing %d%%" % [team_label(capturing), int(round(progress * 100.0))]
		elif owner_team > 0:
			status_text = "%s holds" % team_label(owner_team)
		rows.append({
			"site_id": String(site.get("site_id", "")),
			"owner_team": owner_team, "capturing_team": capturing,
			"owner_label": team_label(owner_team) if owner_team > 0 else "Neutral",
			"owner_color": team_color(owner_team if owner_team > 0 else capturing),
			"progress": progress, "progress_text": "%d%%" % int(round(progress * 100.0)),
			"contested": contested, "status_text": status_text,
			"x": float(site.get("x", 0.0)), "z": float(site.get("z", 0.0)),
		})
	return rows


# --- Selection card ------------------------------------------------------------

## Selection card data for mirrored entities and/or livestock resource ids.
static func build_selection_summary(
	mirror: NetworkMatchMirror, selected_ids: Array, selected_livestock: Array = []
) -> Dictionary:
	var entries: Array[Dictionary] = []
	for raw_id: Variant in selected_ids:
		var entry: Dictionary = mirror.get_entity(int(raw_id))
		if not entry.is_empty():
			entries.append(entry)
	if entries.is_empty() and not selected_livestock.is_empty():
		return _livestock_selection(mirror, selected_livestock)
	if entries.is_empty():
		return {"empty": true, "title": "", "lines": [], "kind": &"none", "cost_text": ""}
	if entries.size() == 1:
		return _single_selection(mirror, entries[0])
	var names: Array = []
	var own_units: int = 0
	var own_buildings: int = 0
	for entry: Dictionary in entries:
		var definition: Resource = NetworkMatchMirror.definition_for_entity(entry)
		if definition is UnitDefinition:
			names.append((definition as UnitDefinition).display_name)
		elif definition is BuildingDefinition:
			names.append((definition as BuildingDefinition).display_name)
			if mirror.is_own_owner(int(entry.get("owner", 0))):
				own_buildings += 1
		if StringName(String(entry.get("kind", &""))) == &"unit" and mirror.is_own_owner(int(entry.get("owner", 0))):
			own_units += 1
	var title: String = "%d selected" % entries.size()
	var lines: Array[String] = []
	lines.append(SkirmishHudFormat.format_composition(names, 4))
	var own_names: Array = []
	for entry: Dictionary in entries:
		if mirror.is_own_owner(int(entry.get("owner", 0))):
			own_names.append(NetworkMatchMirror.display_name_for_entity(entry))
	if not own_names.is_empty():
		lines.append("Yours: %s" % SkirmishHudFormat.format_composition(own_names, 4))
	return {
		"empty": false, "title": title, "lines": lines, "kind": &"multi",
		"own_units": own_units, "own_buildings": own_buildings, "entries": entries,
		"cost_text": "",
	}


static func _single_selection(mirror: NetworkMatchMirror, entry: Dictionary) -> Dictionary:
	var owner: int = int(entry.get("owner", 0))
	var kind: StringName = StringName(String(entry.get("kind", &"unit")))
	var def_id: StringName = StringName(String(entry.get("def_id", &"")))
	var health: float = float(entry.get("health", 0.0))
	var max_health: float = float(entry.get("max_health", 0.0))
	var construction: float = float(entry.get("construction", 1.0))
	var state_text: String = "Complete"
	if kind == &"building":
		if construction < 0.999:
			state_text = "Under construction %d%%" % int(round(construction * 100.0))
		elif def_id.begins_with("building.field"):
			state_text = "Field"
	else:
		state_text = task_label(StringName(String(entry.get("state", &"idle"))))
	var relation: String = "Enemy"
	if mirror.is_own_owner(owner):
		relation = "You"
	elif mirror.is_allied_owner(owner):
		relation = "Ally"
	var lines: Array[String] = []
	lines.append("%s  ·  %s  ·  %s" % [relation, team_label(mirror.get_team_for_player(owner)), state_text])
	lines.append("Health %s" % SkirmishHudFormat.format_health(health, max_health))
	if kind == &"building" and construction < 0.999:
		lines.append("Construction %d%%" % int(round(construction * 100.0)))
	return {
		"empty": false, "title": NetworkMatchMirror.display_name_for_entity(entry),
		"lines": lines, "kind": kind, "def_id": def_id, "entity_id": int(entry.get("id", 0)),
		"owner": owner, "is_own": mirror.is_own_owner(owner),
		"is_worker": kind == &"unit" and def_id == &"unit.worker",
		"is_hero": def_id.begins_with("hero."),
		"health_text": SkirmishHudFormat.format_health(health, max_health),
		"state_text": state_text, "construction": construction,
		"cost_text": "", "entries": [entry],
	}


static func _livestock_selection(mirror: NetworkMatchMirror, selected_livestock: Array) -> Dictionary:
	var lines: Array[String] = []
	var count: int = 0
	for raw_id: Variant in selected_livestock:
		var node: Dictionary = mirror.get_resource(int(raw_id))
		if node.is_empty():
			continue
		count += 1
		if count == 1:
			lines.append("%s  ·  %s" % [
				StringName(String(node.get("kind", &"sheep"))).capitalize(),
				"Yours" if mirror.is_own_owner(int(node.get("owner", 0))) else "Wild",
			])
			lines.append("Remaining %d" % int(node.get("remaining", 0)))
	if count == 0:
		return {"empty": true, "title": "", "lines": [], "kind": &"none", "cost_text": ""}
	return {
		"empty": false, "title": "Sheep" if count == 1 else "%d Sheep" % count,
		"lines": lines, "kind": &"livestock", "entries": [], "cost_text": "",
	}


# --- Command options -----------------------------------------------------------

## Train buttons for an own building (uses [BuildingDefinition.trains]).
static func train_options(mirror: NetworkMatchMirror, building_entity_id: int) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var entry: Dictionary = mirror.get_entity(building_entity_id)
	if entry.is_empty() or not mirror.is_own_owner(int(entry.get("owner", 0))):
		return options
	var building_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(
		StringName(String(entry.get("def_id", &"")))
	)
	if building_def == null:
		return options
	var nation: NationDefinition = NationRegistry.get_nation_definition(
		mirror.get_player_nation_id(mirror.get_local_slot())
	)
	for raw_unit: Variant in building_def.trains:
		var unit_id: StringName = raw_unit as StringName
		var unit_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
		if unit_def == null:
			continue
		var cost: Dictionary = unit_def.get_cost()
		if unit_id == &"unit.worker" and nation != null:
			cost = nation.get_worker_cost()
		options.append({
			"id": unit_id, "label": unit_def.display_name,
			"cost_text": SkirmishHudFormat.format_cost(cost),
			"button_text": "%s (%s)" % [unit_def.display_name, SkirmishHudFormat.format_compact_cost(cost)],
			"cost": cost, "kind": &"train",
		})
	return options


## Build menu entries for selected workers (all directly buildable buildings).
static func build_options(owned_building_defs: Array = []) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for building_id: StringName in SkirmishContentRegistry.get_buildable_building_ids():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition == null or not definition.buildable:
			continue
		if building_id == &"building.town_center":
			continue
		var cost: Dictionary = definition.get_cost()
		options.append({
			"id": building_id, "label": definition.display_name,
			"cost_text": SkirmishHudFormat.format_cost(cost),
			"button_text": "%s (%s)" % [definition.display_name, SkirmishHudFormat.format_compact_cost(cost)],
			"cost": cost, "kind": &"build", "tooltip": definition.role_summary,
		})
	return options


## Upgrade targets for an own building.
static func upgrade_options(mirror: NetworkMatchMirror, building_entity_id: int) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var entry: Dictionary = mirror.get_entity(building_entity_id)
	if entry.is_empty() or not mirror.is_own_owner(int(entry.get("owner", 0))):
		return options
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(
		StringName(String(entry.get("def_id", &"")))
	)
	if definition == null:
		return options
	for target_id: StringName in definition.get_upgrade_target_ids():
		var target: BuildingDefinition = SkirmishContentRegistry.get_building_definition(target_id)
		if target == null:
			continue
		options.append({
			"id": target_id, "label": "Upgrade: %s" % target.display_name,
			"cost_text": SkirmishHudFormat.format_cost(target.get_cost()),
			"kind": &"upgrade",
		})
	return options


## Technologies that require one of the selected own buildings.
static func research_options(mirror: NetworkMatchMirror, selected_building_ids: Array) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var selected_defs: Dictionary = {}
	for raw_id: Variant in selected_building_ids:
		var entry: Dictionary = mirror.get_entity(int(raw_id))
		if entry.is_empty() or not mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		selected_defs[StringName(String(entry.get("def_id", &"")))] = true
	if selected_defs.is_empty():
		return options
	for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
		var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
		if tech == null:
			continue
		var required: StringName = tech.required_building
		if required != &"" and not selected_defs.has(required):
			continue
		if required == &"" and not selected_defs.has(&"building.town_center"):
			continue
		options.append({
			"id": tech_id, "label": tech.display_name,
			"cost_text": SkirmishHudFormat.format_cost(tech.get_cost()),
			"kind": &"research", "tooltip": tech.description,
		})
	return options


## Next-age advance button for the local player's current age, or {} at max age.
static func age_advance_option(mirror: NetworkMatchMirror) -> Dictionary:
	var wallet: Dictionary = mirror.get_player_state(mirror.get_local_slot())
	var age_id: StringName = StringName(String(wallet.get("age", mirror.get_option_string("starting_age_id", "age.outpost"))))
	var ids: Array[StringName] = SkirmishContentRegistry.get_age_ids()
	var index: int = ids.find(age_id)
	if index < 0 or index + 1 >= ids.size():
		return {}
	var next_def: AgeDefinition = SkirmishContentRegistry.get_age_definition(ids[index + 1])
	if next_def == null:
		return {}
	return {
		"id": ids[index + 1], "label": "Advance: %s" % next_def.display_name,
		"cost_text": SkirmishHudFormat.format_cost(next_def.get_advance_cost()),
		"cost": next_def.get_advance_cost(), "kind": &"age",
	}


## Active hero abilities from the player's nation hero definition.
static func hero_skill_options(mirror: NetworkMatchMirror, hero_entity_id: int) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var entry: Dictionary = mirror.get_entity(hero_entity_id)
	if entry.is_empty() or not mirror.is_own_owner(int(entry.get("owner", 0))):
		return options
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(StringName(String(entry.get("def_id", &""))))
	if hero == null:
		hero = NationHeroCatalog.get_nation_hero_definition_by_id(
			mirror.get_player_nation_id(mirror.get_local_slot())
		)
	if hero == null:
		return options
	for raw_ability: Variant in hero.ability_ids:
		var ability_id: StringName = raw_ability as StringName
		var ability: AbilityDefinition = ability_definition(ability_id)
		if ability == null or ability.is_passive():
			continue
		options.append({
			"id": ability_id, "label": ability.display_name, "kind": &"hero_skill",
			"target_type": ability.target_type, "tooltip": ability.description, "cost_text": "",
		})
	return options


## Worker specialization buttons from the content registry.
static func specialization_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for spec_id: StringName in SkirmishContentRegistry.get_worker_specialization_ids():
		var spec: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(spec_id)
		if spec == null:
			continue
		options.append({
			"id": spec_id, "label": spec.display_name, "kind": &"specialize",
			"cost_text": SkirmishHudFormat.format_cost(spec.get_cost()), "tooltip": spec.description,
		})
	return options


# --- Result summary ------------------------------------------------------------

## Result overlay data from the final snapshot + roster. Team victory counts as
## a win for every member of the winning team.
static func build_result_summary(
	mirror: NetworkMatchMirror, winner_player_id: int, winner_team_id: int, final_snapshot: Dictionary = {}
) -> Dictionary:
	var local_slot: int = mirror.get_local_slot()
	var local_team: int = mirror.get_local_team()
	var title: String = "DRAW"
	if winner_player_id > 0 or winner_team_id > 0:
		var local_won: bool = winner_player_id == local_slot or (
			winner_team_id > 0 and local_team == winner_team_id
		)
		title = "VICTORY" if local_won else "DEFEAT"
	var winner_name: String = ""
	if winner_player_id > 0:
		winner_name = _player_name(mirror, winner_player_id)
	var subtitle: String = "The match has ended."
	if winner_team_id > 0 and winner_player_id > 0:
		subtitle = "%s wins for %s." % [winner_name, team_label(winner_team_id)]
	elif winner_player_id > 0:
		subtitle = "%s wins the match." % winner_name
	elif winner_team_id > 0:
		subtitle = "%s wins the match." % team_label(winner_team_id)
	var players: Dictionary = {}
	if final_snapshot.has("players"):
		players = (final_snapshot.get("players", {}) as Dictionary).duplicate(true)
	else:
		players = mirror.get_players()
	var rows: Array[Dictionary] = []
	for player_id: int in mirror.get_active_player_ids():
		var state: Dictionary = {}
		if players.has(player_id):
			state = players[player_id] as Dictionary
		elif players.has(str(player_id)):
			state = players[str(player_id)] as Dictionary
		var team_id: int = mirror.get_team_for_player(player_id)
		rows.append({
			"slot": player_id, "name": _player_name(mirror, player_id),
			"is_local": player_id == local_slot, "is_winner": player_id == winner_player_id,
			"team_id": team_id, "team_label": team_label(team_id),
			"team_color": team_color(team_id),
			"score": int(state.get("score", 0)),
			"resources_text": SkirmishHudFormat.format_compact_cost({
				"wood": int(state.get("wood", 0)), "stone": int(state.get("stone", 0)),
				"gold": int(state.get("gold", 0)), "food": int(state.get("food", 0)),
			}),
			"eliminated": bool(state.get("eliminated", false)),
		})
	var elapsed: float = float(final_snapshot.get("elapsed", mirror.get_elapsed()))
	return {
		"title": title, "subtitle": subtitle,
		"winner_player_id": winner_player_id, "winner_team_id": winner_team_id,
		"winner_text": "%s  ·  %s" % [winner_name if not winner_name.is_empty() else "No winner", team_label(winner_team_id)],
		"elapsed_text": format_clock(elapsed), "rows": rows,
	}


static func _player_name(mirror: NetworkMatchMirror, player_id: int) -> String:
	var roster: MatchRoster = mirror.get_roster()
	if roster != null and roster.is_active(player_id):
		return roster.get_player_name(player_id)
	return "Player %d" % player_id


# --- Reliable event log --------------------------------------------------------

## One readable log line for a sanitized skirmish event, or "" when the event
## is too noisy for the HUD feed (tree fells / animal kills stay log-silent).
static func humanize_event(event: Dictionary, mirror: NetworkMatchMirror) -> String:
	var event_type: StringName = event.get("type", &"") as StringName
	match event_type:
		&"building_placed":
			return "%s started a %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				_def_name(StringName(String(event.get("def_id", &"")))),
			]
		&"building_completed":
			return "%s completed a %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				_def_name(StringName(String(event.get("def_id", &"")))),
			]
		&"unit_trained":
			return "%s trained a %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				_def_name(StringName(String(event.get("def_id", &"")))),
			]
		&"research_started":
			return "%s began research: %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				_tech_name(StringName(String(event.get("tech_id", &"")))),
			]
		&"research_completed":
			return "%s finished research: %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				_tech_name(StringName(String(event.get("tech_id", &"")))),
			]
		&"age_advance_started":
			return "%s is advancing to %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				age_display_name(StringName(String(event.get("target_age_id", &"")))),
			]
		&"age_advanced":
			return "%s reached %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				age_display_name(StringName(String(event.get("new_age_id", &"")))),
			]
		&"player_eliminated":
			return "%s was eliminated." % _owner_name(mirror, int(event.get("player_id", 0)))
		&"building_upgraded":
			return "%s upgraded %s to %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				_def_name(StringName(String(event.get("previous_id", &"")))),
				_def_name(StringName(String(event.get("new_id", &"")))),
			]
		&"worker_specialized":
			return "%s specialized a worker." % _owner_name(mirror, int(event.get("owner", 0)))
		&"hero_spawned":
			if mirror.is_own_owner(int(event.get("owner", 0))):
				return "Your hero joined the battle."
			return "%s's hero joined the battle." % _owner_name(mirror, int(event.get("owner", 0)))
		&"hero_died":
			if mirror.is_own_owner(int(event.get("owner", 0))):
				return "Your hero has fallen."
			return "%s's hero has fallen." % _owner_name(mirror, int(event.get("owner", 0)))
		&"hero_skill_used":
			return "%s used %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				_ability_name(StringName(String(event.get("ability_id", &"")))),
			]
		&"hero_mount_changed":
			return "%s %s." % [
				_owner_name(mirror, int(event.get("owner", 0))),
				"mounted up" if bool(event.get("mounted", false)) else "dismounted",
			]
		&"wall_breached":
			return "A wall was breached."
		&"livestock_owner_changed":
			return "A sheep changed hands."
		&"site_captured":
			return "%s captured %s." % [
				team_label(int(event.get("capturing_team", 0))),
				String(event.get("site_id", "a site")),
			]
		&"unit_converted":
			return "%s converted a unit from %s." % [
				_owner_name(mirror, int(event.get("to_owner", 0))),
				_owner_name(mirror, int(event.get("from_owner", 0))),
			]
		&"entity_removed":
			return ""
		&"match_ended":
			return "Match ended."
		&"capture":
			return "%s captured %s." % [
				team_label(int(event.get("team_id", 0))),
				String(event.get("zone_id", "a site")),
			]
	return ""


static func _owner_name(mirror: NetworkMatchMirror, player_id: int) -> String:
	if player_id <= 0:
		return "Neutral"
	if mirror.is_own_owner(player_id):
		return "You"
	if mirror.is_allied_owner(player_id):
		return _player_name(mirror, player_id)
	return _player_name(mirror, player_id)


static func _def_name(def_id: StringName) -> String:
	var building: BuildingDefinition = SkirmishContentRegistry.get_building_definition(def_id)
	if building != null:
		return building.display_name
	var unit: UnitDefinition = SkirmishContentRegistry.get_unit_definition(def_id)
	if unit != null:
		return unit.display_name
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(def_id)
	if hero != null:
		return hero.display_name
	return SkirmishHudFormat.humanize_unit_id(def_id)


static func _tech_name(tech_id: StringName) -> String:
	var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
	if tech != null:
		return tech.display_name
	return String(tech_id)


static func _ability_name(ability_id: StringName) -> String:
	var ability: AbilityDefinition = ability_definition(ability_id)
	if ability != null:
		return ability.display_name
	return String(ability_id)
