class_name NetworkMatchViewModel
extends RefCounted
## Pure presentation helpers shared by the networked skirmish match controller,
## presenter and combat log. HUD formatting/layout lives in the shared
## [SkirmishHud] / [MatchResultModel] / [SkirmishHudFormat] code.

const TEAM_NAMES: Array[String] = ["A", "B", "C", "D", "E", "F", "G", "H"]

static var _ability_cache: Dictionary = {}


## Resolves an [AbilityDefinition] from the shared ability folder (cached).
static func ability_definition(ability_id: StringName) -> AbilityDefinition:
	if _ability_cache.is_empty():
		_ability_cache = HeroAbilityTree.load_ability_library()
	return _ability_cache.get(ability_id, null) as AbilityDefinition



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


static func _player_name(mirror: NetworkMatchMirror, player_id: int) -> String:
	var roster: MatchRoster = mirror.get_roster()
	if roster != null and roster.is_active(player_id):
		return roster.get_player_name(player_id)
	return "Player %d" % player_id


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
