class_name NetworkHudWorldRules
extends Node3D
## State + rules base for [NetworkHudWorld] (the networked skirmish HUD's
## world-like adapter).
##
## Holds the room/session bindings and every read-only query the shared HUD,
## minimap, territory panel, resource rates and inspect pages make against a
## local [SkirmishWorld]: players/economy/population, territory sites and
## elapsed match clock, map bounds/visibility, content unlocks, costs, age/research/upgrade/
## recall rules and production queue projections. Everything is derived from
## the server-authoritative [NetworkMatchMirror] snapshot state and content
## registries; nothing simulates or mutates gameplay.

const DRILL_COST_MULTIPLIER: float = 0.6
const DRILL_TIME_MULTIPLIER: float = 0.7
const DEFAULT_SCORE_TARGET: float = 600.0
const DEFAULT_RESOURCE_AMOUNTS: Dictionary = {

	&"tree": 40, &"wood": 20, &"logs": 20, &"stone": 50, &"gold": 60,
	&"berry": 25, &"sheep": 1, &"deer": 1, &"boar": 1, &"fish": 12,
}

var _mirror: NetworkMatchMirror = null
var _skirmish: SkirmishRoomClient = null
var _room_state: Dictionary = {}
var _roster: MatchRoster = null
var _map_definition: MapDefinition = null
var _local_slot: int = 0
var _match_live: bool = false
var _match_over: bool = false
var _match_result: Dictionary = {}

var _units: Dictionary = {}
var _buildings: Dictionary = {}
var _resources: Dictionary = {}
var _selectables: Array = []
var _researched: Dictionary = {}
var _fallen_heroes: Dictionary = {}
var _hero_seen: Dictionary = {}
var _resource_amounts: Dictionary = {}
var _site_definitions: Dictionary = {}
var _skill_definitions: Dictionary = {}
var _move_callback: Callable = Callable()
var _selected_entity_ids: Dictionary = {}

## Binds the adapter to one room session (call again on every match boot).
func configure(
	mirror: NetworkMatchMirror, skirmish: SkirmishRoomClient, room_state: Dictionary, local_slot: int
) -> void:
	_clear_wrappers()
	_mirror = mirror
	_skirmish = skirmish
	_room_state = room_state.duplicate(true)
	_local_slot = maxi(local_slot, 1)
	_roster = mirror.get_roster() if mirror != null else null
	if _roster == null and not _room_state.is_empty():
		var raw: Variant = _room_state.get("roster", {})
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			_roster = MatchRoster.from_dict(raw as Dictionary)
			_roster.resolve_names(_roster.seed)
	_match_live = true
	_match_over = false
	_match_result = {}
	_researched.clear()
	_fallen_heroes.clear()
	_hero_seen.clear()
	_selected_entity_ids.clear()
	_skill_definitions = HeroSkillRules.load_skill_definitions()
	_resource_amounts.clear()
	for kind: Variant in DEFAULT_RESOURCE_AMOUNTS.keys():
		_resource_amounts[kind] = DEFAULT_RESOURCE_AMOUNTS[kind]
	_site_definitions.clear()
	for definition: CaptureSiteDefinition in CaptureSiteRegistry.get_definitions():
		if definition != null:
			_site_definitions[definition.site_id] = definition

## Updates roster/room context without discarding the existing wrappers.
func refresh_room_state(room_state: Dictionary, local_slot: int) -> void:
	_room_state = room_state.duplicate(true)
	_local_slot = maxi(local_slot, 1)
	_roster = MatchRoster.from_dict((_room_state.get("roster", {}) as Dictionary).duplicate(true))
	_roster.resolve_names(_roster.seed)

## Stores the active map definition/bounds (safe before or after map build).
func set_map_definition(definition: MapDefinition) -> void:
	_map_definition = definition
	_resource_amounts.clear()
	for kind: Variant in DEFAULT_RESOURCE_AMOUNTS.keys():
		_resource_amounts[kind] = DEFAULT_RESOURCE_AMOUNTS[kind]
	if definition == null:
		return
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
	for entry: Dictionary in layout:
		var kind: StringName = entry.get("kind", &"") as StringName
		var amount: int = int(entry.get("amount", 0))
		if kind != &"" and amount > 0:
			_resource_amounts[kind] = amount

func set_match_state(live: bool, over: bool) -> void:
	_match_live = live
	_match_over = over

func set_match_result(result: Dictionary) -> void:
	_match_result = result.duplicate(true)

func set_move_callback(callback: Callable) -> void:
	_move_callback = callback

## Records a reliable server event for state the snapshot does not carry
## (researched technologies, fallen heroes so the Town Center recall tile shows).
func note_event(event: Dictionary) -> void:
	var event_type: StringName = event.get("type", &"") as StringName
	match event_type:
		&"research_completed":
			var owner_id: int = int(event.get("owner", 0))
			var tech_id: StringName = StringName(String(event.get("tech_id", &"")))
			if owner_id > 0 and tech_id != &"":
				_add_researched(owner_id, tech_id)
		&"hero_spawned":
			var owner_spawn: int = int(event.get("owner", 0))
			if owner_spawn > 0:
				_hero_seen[owner_spawn] = true
				_fallen_heroes.erase(owner_spawn)
		&"hero_died":
			var owner_died: int = int(event.get("owner", 0))
			if owner_died > 0:
				_fallen_heroes[owner_died] = true
		&"age_advanced":
			var owner_age: int = int(event.get("owner", 0))
			if owner_age > 0:
				_researched[owner_age] = []

func _add_researched(player_id: int, tech_id: StringName) -> void:
	var list: Array = _researched.get(player_id, []) as Array
	if not list.has(tech_id):
		list.append(tech_id)
	_researched[player_id] = list

# --- Players, economy, territory, clock ----------------------------------------

func get_active_player_ids() -> Array[int]:
	if _mirror != null:
		return _mirror.get_active_player_ids()
	var ids: Array[int] = []
	if _roster != null:
		return _roster.get_active_player_ids()
	return ids

func is_active_player(player_id: int) -> bool:
	return get_active_player_ids().has(player_id)

func is_player_eliminated(player_id: int) -> bool:
	if _mirror != null and _mirror.is_player_eliminated(player_id):
		return true
	return bool(get_player_state(player_id).get("eliminated", false))

func get_player_state(player_id: int) -> Dictionary:
	return _mirror.get_player_state(player_id) if _mirror != null else {}

func get_player_nation_id(player_id: int) -> StringName:
	if _roster != null and _roster.is_active(player_id):
		var nation_id: StringName = _roster.get_slot_nation(player_id)
		if nation_id != &"":
			return nation_id
	if _mirror != null:
		return _mirror.get_player_nation_id(player_id)
	if player_id == 1:
		return NationRegistry.get_default_player_nation_id()
	return NationRegistry.get_default_enemy_nation_id()

func get_player_nation(player_id: int) -> NationDefinition:
	return NationRegistry.get_nation_definition(get_player_nation_id(player_id))

func get_player_team(player_id: int) -> int:
	if _roster != null and _roster.is_active(player_id):
		return _roster.get_team_id(player_id)
	if _mirror != null:
		return _mirror.get_team_for_player(player_id)
	return player_id

func is_hostile(first: int, second: int) -> bool:
	if first <= 0 or second <= 0 or first == second:
		return false
	return get_player_team(first) != get_player_team(second)

func get_local_team() -> int:
	return get_player_team(_local_slot)

func get_player_display_name(player_id: int) -> String:
	if _roster != null and _roster.is_active(player_id):
		return _roster.get_player_name(player_id)
	return "Player %d" % player_id

func get_player_hero_definition(player_id: int) -> HeroDefinition:
	return NationHeroCatalog.get_nation_hero_definition(get_player_nation(player_id))

func get_live_player_name(player_id: int) -> String:
	for raw: Variant in _room_state.get("players", []) as Array:
		if raw is Dictionary and int((raw as Dictionary).get("slot", 0)) == player_id:
			var live_name: String = String((raw as Dictionary).get("name", "")).strip_edges()
			if not live_name.is_empty():
				return live_name
	return get_player_display_name(player_id)

func get_player_resources(player_id: int) -> Dictionary:
	var state: Dictionary = get_player_state(player_id)
	return {
		"wood": int(state.get("wood", 0)), "stone": int(state.get("stone", 0)),
		"gold": int(state.get("gold", 0)), "food": int(state.get("food", 0)),
	}

func get_population(player_id: int) -> Dictionary:
	if _skirmish != null and _skirmish.has_method("get_population_state"):
		var raw: Variant = _skirmish.call("get_population_state", player_id)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			var pop: Dictionary = raw as Dictionary
			if int(pop.get("cap", 0)) > 0 or int(pop.get("used", 0)) > 0:
				return {"used": int(pop.get("used", 0)), "cap": int(pop.get("cap", 0))}
	var state: Dictionary = get_player_state(player_id)
	if state.has("pop_used") or state.has("pop_cap"):
		return {"used": int(state.get("pop_used", 0)), "cap": int(state.get("pop_cap", 0))}
	var used: int = 0
	for raw: Variant in get_units(player_id):
		var unit: NetworkHudEntity = raw as NetworkHudEntity
		if unit != null and unit.definition is UnitDefinition:
			used += (unit.definition as UnitDefinition).population_cost
	var cap: int = 0
	for raw: Variant in get_buildings(player_id):
		var building: NetworkHudEntity = raw as NetworkHudEntity
		if building != null and building.is_constructed() and building.definition is BuildingDefinition:
			cap += (building.definition as BuildingDefinition).population_bonus
	return {"used": used, "cap": cap}

func is_heroes_enabled() -> bool:
	return _mirror.get_option_bool("heroes_enabled", false) if _mirror != null else false

func get_age_definition(age_id: StringName) -> AgeDefinition:
	return SkirmishContentRegistry.get_age_definition(age_id)

func get_unit_definition(unit_id: StringName) -> UnitDefinition:
	return SkirmishContentRegistry.get_unit_definition(unit_id)

func get_building_definition(building_id: StringName) -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(building_id)

func get_technology_definition(tech_id: StringName) -> TechnologyDefinition:
	return SkirmishContentRegistry.get_technology_definition(tech_id)

func get_worker_specialization_definition(spec_id: StringName) -> WorkerSpecializationDefinition:
	return SkirmishContentRegistry.get_worker_specialization_definition(spec_id)

func get_worker_specialization_ids() -> Array[StringName]:
	return SkirmishContentRegistry.get_worker_specialization_ids()

func get_technology_ids() -> Array[StringName]:
	return SkirmishContentRegistry.get_technology_ids()

func get_unlocking_age_definition(item_id: StringName) -> AgeDefinition:
	return SkirmishContentRegistry.get_unlocking_age_definition(item_id)

func get_technology_host_building_id(tech_id: StringName) -> StringName:
	var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
	return definition.required_building if definition != null else &""

func get_technologies_for_building(building_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if String(building_id).strip_edges().is_empty():
		return result
	for tech_id: StringName in get_technology_ids():
		var definition: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
		if definition != null and definition.required_building == building_id:
			result.append(tech_id)
	result.sort_custom(func(a: StringName, b: StringName) -> bool:
		var age_a: AgeDefinition = get_unlocking_age_definition(a)
		var age_b: AgeDefinition = get_unlocking_age_definition(b)
		var order_a: int = age_a.order if age_a != null else 999999
		var order_b: int = age_b.order if age_b != null else 999999
		if order_a != order_b:
			return order_a < order_b
		var tech_a: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(a)
		var tech_b: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(b)
		var tier_a: int = tech_a.tier if tech_a != null else 1
		var tier_b: int = tech_b.tier if tech_b != null else 1
		if tier_a != tier_b:
			return tier_a < tier_b
		return String(a) < String(b)
	)
	return result

func get_building_role_summary(building_id: StringName) -> String:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
	return definition.role_summary if definition != null else ""

func get_age_host_building_id(_player_id: int) -> StringName:
	var next_definition: AgeDefinition = get_next_age_definition(_local_slot)
	if next_definition == null:
		return &""
	return next_definition.host_building_id

# --- Territory / clock ---------------------------------------------------------

func is_territory_enabled() -> bool:
	if _mirror == null:
		return false
	return _mirror.get_option_bool("territory_enabled", false) or _mirror.get_site_count() > 0

## Effective territory options; matches are unlimited so the time limit is
## always the 0.0 unlimited sentinel regardless of legacy room options.
func get_territory_options() -> Dictionary:
	var options: Dictionary = _mirror.get_match_options() if _mirror != null else {}
	return {
		TerritoryService.OPTION_ENABLED: is_territory_enabled(),
		TerritoryService.OPTION_TIME_LIMIT: TerritoryVictoryRules.UNLIMITED_TIME_LIMIT,
		TerritoryService.OPTION_SCORE_TARGET: float(options.get("score_target", int(DEFAULT_SCORE_TARGET))),
	}

func get_match_elapsed_seconds() -> float:
	return _mirror.get_elapsed() if _mirror != null else 0.0

## Unlimited sentinel: always 0.0 (no countdown; never means "expired").
func get_match_time_remaining() -> float:
	return TerritoryVictoryRules.UNLIMITED_TIME_LIMIT

func is_sudden_death() -> bool:
	return false

func get_team_score(team_id: int) -> float:
	if _mirror == null or team_id <= 0:
		return 0.0
	return float(_mirror.get_team_score(team_id))

func get_match_result() -> Dictionary:
	if not _match_result.is_empty():
		return _match_result.duplicate(true)
	var scores: Dictionary = {}
	if is_territory_enabled():
		for player_id: int in get_active_player_ids():
			var team_id: int = get_player_team(player_id)
			if team_id > 0 and not scores.has(team_id):
				scores[team_id] = get_team_score(team_id)
	return {
		"winner_player_id": 0, "winner_team_id": 0, "reason": &"",
		"elapsed_seconds": get_match_elapsed_seconds(), "team_scores": scores,
		"sudden_death": false,
	}

func get_capture_sites() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _mirror == null:
		return result
	for raw_site: Dictionary in _mirror.get_sites():
		var site: Dictionary = raw_site.duplicate(true)
		var site_id: StringName = StringName(String(site.get("site_id", &"")))
		site["site_id"] = site_id
		if _site_definitions.has(site_id):
			site["definition"] = _site_definitions[site_id]
		result.append(site)
	return result

# --- Map / visibility ----------------------------------------------------------

func get_bounds() -> Rect2:
	if _map_definition != null:
		return _map_definition.playable_bounds
	return Rect2(-22.0, -19.0, 44.0, 38.0)

func get_map_definition() -> MapDefinition:
	return _map_definition

func is_fog_enabled() -> bool:
	return _mirror.get_option_bool("fog_of_war_enabled", false) if _mirror != null else false

## The network mirror carries no fog grid: hidden data simply never arrives.
func get_visibility_service() -> Variant:
	return null

func is_entity_visible_to(_player_id: int, entity: Variant) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity is NetworkHudEntity:
		var wrapper: NetworkHudEntity = entity as NetworkHudEntity
		return wrapper.alive and is_instance_valid(wrapper) and wrapper.get_parent() == self
	return true

func is_position_explored_to(_player_id: int, position: Vector3) -> bool:
	return is_position_visible_to(_player_id, position)

func is_position_visible_to(_player_id: int, position: Vector3) -> bool:
	if not is_fog_enabled():
		return true
	for raw: Variant in _selectables:
		var wrapper: NetworkHudEntity = raw as NetworkHudEntity
		if wrapper == null or not is_instance_valid(wrapper):
			continue
		var dx: float = wrapper.position.x - position.x
		var dz: float = wrapper.position.z - position.z
		if dx * dx + dz * dz <= 2.25:
			return true
	return false

# --- Unlocks, costs and buildability -------------------------------------------

func _current_age_order(player_id: int) -> int:
	var definition: AgeDefinition = get_current_age_definition(player_id)
	return definition.order if definition != null else 0

func _unlocked_list(player_id: int, key: String) -> Array[StringName]:
	var result: Array[StringName] = []
	var current_order: int = _current_age_order(player_id)
	var unlocked: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(current_order)
	var source: Array = unlocked.get(key, []) as Array
	for item: Variant in source:
		result.append(StringName(item))
	if key != "units" and key != "buildings":
		return result
	var nation: NationDefinition = get_player_nation(player_id)
	if nation == null:
		return result
	var unique_ids: Array[StringName] = nation.unique_units if key == "units" else nation.unique_buildings
	for item_id: StringName in unique_ids:
		if result.has(item_id):
			continue
		var unlock_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(item_id)
		if unlock_age != null and unlock_age.order <= current_order:
			result.append(item_id)
	return result

func get_unlocked_unit_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "units")

func get_unlocked_building_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "buildings")

func get_unlocked_technology_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "technologies")

func is_building_unlocked(player_id: int, building_id: StringName) -> bool:
	return get_unlocked_building_ids(player_id).has(building_id)

func is_unit_unlocked(player_id: int, unit_id: StringName) -> bool:
	return get_unlocked_unit_ids(player_id).has(unit_id)

func is_technology_unlocked(player_id: int, tech_id: StringName) -> bool:
	return get_unlocked_technology_ids(player_id).has(tech_id)

func get_buildable_building_ids_for_player(player_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not is_active_player(player_id):
		return ids
	var own_nation: StringName = get_player_nation_id(player_id)
	for building_id: StringName in SkirmishContentRegistry.get_buildable_building_ids():
		var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(building_id)
		if owner_nation == null or owner_nation.nation_id == own_nation:
			ids.append(building_id)
	return ids

func _completed_building_ids(player_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for raw: Variant in get_buildings(player_id):
		var building: NetworkHudEntity = raw as NetworkHudEntity
		if building == null or not building.is_constructed():
			continue
		for family_id: StringName in SkirmishContentRegistry.get_building_family_ids(building.get_definition_id()):
			if not ids.has(family_id):
				ids.append(family_id)
	return ids

func _owned_completed_building(player_id: int, building_id: StringName) -> NetworkHudEntity:
	for raw: Variant in get_buildings(player_id):
		var building: NetworkHudEntity = raw as NetworkHudEntity
		if building != null and building.is_constructed() and SkirmishContentRegistry.get_building_family_ids(building_id).has(building.get_definition_id()):
			return building
	return null

func get_missing_prerequisites(player_id: int, building_id: StringName) -> Array[StringName]:
	var missing: Array[StringName] = []
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return missing
	var completed: Array[StringName] = _completed_building_ids(player_id)
	for prerequisite: StringName in definition.prerequisite_buildings:
		if not completed.has(prerequisite):
			missing.append(prerequisite)
	return missing

func _can_afford(player_id: int, cost: Dictionary) -> bool:
	var wallet: Dictionary = get_player_resources(player_id)
	for raw_key: Variant in cost.keys():
		var key: String = String(raw_key)
		if int(wallet.get(key, 0)) < int(cost[raw_key]):
			return false
	return true

func can_build_building(player_id: int, building_id: StringName, include_cost: bool = true) -> Dictionary:
	var missing: Array[StringName] = []
	if not _match_live or _match_over:
		return {"ok": false, "reason": &"match_over", "missing_prerequisites": missing}
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_building", "missing_prerequisites": missing}
	if not definition.buildable:
		return {"ok": false, "reason": &"not_buildable", "missing_prerequisites": missing}
	if not is_building_unlocked(player_id, building_id):
		var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(building_id)
		var locked: StringName = &"age_locked"
		if owner_nation != null and owner_nation.nation_id != get_player_nation_id(player_id):
			locked = &"nation_locked"
		return {"ok": false, "reason": locked, "missing_prerequisites": missing}
	missing = get_missing_prerequisites(player_id, building_id)
	if not missing.is_empty():
		return {"ok": false, "reason": &"missing_prerequisite", "missing_prerequisites": missing}
	if include_cost and not _can_afford(player_id, definition.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources", "missing_prerequisites": missing}
	return {"ok": true, "reason": &"ok", "missing_prerequisites": missing}

func get_unit_cost(player_id: int, unit_id: StringName) -> Dictionary:
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null:
		return {}
	if unit_id == &"unit.worker":
		var nation: NationDefinition = get_player_nation(player_id)
		if nation != null:
			var nation_cost: Dictionary = nation.get_worker_cost()
			if not nation_cost.is_empty():
				return nation_cost
	return definition.get_cost()

func get_drill_cost(unit_id: StringName) -> Dictionary:
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null:
		return {"wood": 0, "stone": 0, "gold": 0}
	var cost: Dictionary = {
		"wood": ceili(float(definition.wood_cost) * DRILL_COST_MULTIPLIER),
		"stone": ceili(float(definition.stone_cost) * DRILL_COST_MULTIPLIER),
		"gold": ceili(float(definition.gold_cost) * DRILL_COST_MULTIPLIER),
	}
	if definition.food_cost > 0:
		cost["food"] = ceili(float(definition.food_cost) * DRILL_COST_MULTIPLIER)
	return cost

func get_drill_time(unit_id: StringName) -> float:
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null:
		return 0.0
	return definition.train_time_seconds * DRILL_TIME_MULTIPLIER

# --- Age and technology progression --------------------------------------------

func _age_id_for(player_id: int) -> StringName:
	var state: Dictionary = get_player_state(player_id)
	var age_id: StringName = StringName(String(state.get("age", &"")))
	if age_id != &"":
		return age_id
	if _mirror != null:
		return StringName(_mirror.get_option_string("starting_age_id", "age.outpost"))
	return &"age.outpost"

func get_current_age_definition(player_id: int) -> AgeDefinition:
	return get_age_definition(_age_id_for(player_id))

func get_next_age_definition(player_id: int) -> AgeDefinition:
	var ids: Array[StringName] = SkirmishContentRegistry.get_age_ids()
	var index: int = ids.find(_age_id_for(player_id))
	if index < 0 or index + 1 >= ids.size():
		return null
	return get_age_definition(ids[index + 1])

func _age_progress_state(player_id: int) -> Dictionary:
	if _skirmish != null and _skirmish.has_method("get_age_progress"):
		var raw: Variant = _skirmish.call("get_age_progress", player_id)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return raw as Dictionary
	var state: Dictionary = get_player_state(player_id)
	return {
		"age": state.get("age", &""), "advancing": bool(state.get("age_advancing", false)),
		"progress": float(state.get("age_progress", 0.0)), "remaining": float(state.get("age_remaining", 0.0)),
	}

func is_advancing_age(player_id: int) -> bool:
	return bool(_age_progress_state(player_id).get("advancing", false))

func get_age_advance_progress(player_id: int) -> float:
	return clampf(float(_age_progress_state(player_id).get("progress", 0.0)), 0.0, 1.0)

func get_age_advance_remaining(player_id: int) -> float:
	return maxf(float(_age_progress_state(player_id).get("remaining", 0.0)), 0.0)

func get_age_advance_cost(player_id: int) -> Dictionary:
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	if next_definition == null:
		return {"wood": 0, "stone": 0, "gold": 0}
	return next_definition.get_advance_cost()

func can_advance_age(player_id: int) -> Dictionary:
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	if not _match_live or _match_over:
		return {"ok": false, "reason": &"match_over"}
	if is_advancing_age(player_id):
		return {"ok": false, "reason": &"already_advancing"}
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	if next_definition == null:
		return {"ok": false, "reason": &"max_age"}
	var host_building_id: StringName = next_definition.host_building_id
	if not String(host_building_id).strip_edges().is_empty():
		if _owned_completed_building(player_id, host_building_id) == null:
			return {"ok": false, "reason": &"missing_building"}
	if not _can_afford(player_id, next_definition.get_advance_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}

func get_researched_technologies(player_id: int) -> Array[StringName]:
	var result: Array[StringName] = []
	var state: Dictionary = get_player_state(player_id)
	var mask: int = int(state.get("researched_mask", 0))
	if mask != 0:
		var tech_ids: Array[StringName] = get_technology_ids()
		for index: int in range(mini(tech_ids.size(), 32)):
			if (mask & (1 << index)) != 0 and not result.has(tech_ids[index]):
				result.append(tech_ids[index])
	for raw: Variant in _researched.get(player_id, []) as Array:
		var tech_id: StringName = StringName(String(raw))
		if not result.has(tech_id):
			result.append(tech_id)
	return result

func get_active_research(player_id: int) -> StringName:
	var state: Dictionary = get_player_state(player_id)
	var tech_id: StringName = StringName(String(state.get("research_id", &"")))
	if tech_id != &"":
		return tech_id
	if _skirmish != null and _skirmish.has_method("get_research_state"):
		var raw: Variant = _skirmish.call("get_research_state", player_id)
		if raw is Dictionary and bool((raw as Dictionary).get("active", false)):
			return StringName(String((raw as Dictionary).get("tech_id", &"")))
	return &""

func get_research_progress(player_id: int) -> float:
	return clampf(float(get_player_state(player_id).get("research_progress", 0.0)), 0.0, 1.0)

func get_research_remaining(player_id: int) -> float:
	return maxf(float(get_player_state(player_id).get("research_remaining", 0.0)), 0.0)

func can_research(player_id: int, tech_id: StringName) -> Dictionary:
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	if not _match_live or _match_over:
		return {"ok": false, "reason": &"match_over"}
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_tech"}
	if not is_technology_unlocked(player_id, tech_id):
		return {"ok": false, "reason": &"age_locked"}
	if get_active_research(player_id) != &"":
		return {"ok": false, "reason": &"already_researching"}
	var researched: Array[StringName] = get_researched_technologies(player_id)
	for prerequisite: StringName in definition.get_all_prerequisite_ids():
		if not researched.has(prerequisite):
			return {"ok": false, "reason": &"missing_prerequisite"}
	var required_building: StringName = definition.required_building
	if required_building != &"" and _owned_completed_building(player_id, required_building) == null:
		return {"ok": false, "reason": &"missing_building"}
	if not _can_afford(player_id, definition.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}

# --- Upgrades ------------------------------------------------------------------

func get_upgrade_target_definition(building_entity_id: int, target_id: StringName = &"") -> BuildingDefinition:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not (building.definition is BuildingDefinition):
		return null
	var options: Array[StringName] = (building.definition as BuildingDefinition).get_upgrade_target_ids()
	if options.is_empty():
		return null
	var wanted: StringName = target_id if target_id != &"" else options[0]
	if not options.has(wanted):
		return null
	return get_building_definition(wanted)

func get_upgrade_cost(building_entity_id: int, target_id: StringName = &"") -> Dictionary:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, target_id)
	var source: BuildingDefinition = building.definition as BuildingDefinition if building != null and building.definition is BuildingDefinition else null
	return BuildingUpgradeRules.get_upgrade_cost(source, target, target.building_id) if target != null else {"wood": 0, "stone": 0, "gold": 0}
func get_upgrade_time(building_entity_id: int, target_id: StringName = &"") -> float:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, target_id)
	var source: BuildingDefinition = building.definition as BuildingDefinition if building != null and building.definition is BuildingDefinition else null
	return BuildingUpgradeRules.get_upgrade_time(source, target, target.building_id) if target != null else 0.0

func can_upgrade_building_to(
	player_id: int, building_entity_id: int, target_id: StringName = &"", check_affordability: bool = true
) -> Dictionary:
	if not _match_live or _match_over:
		return {"ok": false, "reason": &"match_over"}
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if building.is_upgrading():
		return {"ok": false, "reason": &"already_upgrading"}
	if building.is_repairing():
		return {"ok": false, "reason": &"repair_in_progress"}
	if not (building.definition is BuildingDefinition):
		return {"ok": false, "reason": &"no_upgrade"}
	var options: Array[StringName] = (building.definition as BuildingDefinition).get_upgrade_target_ids()
	if options.is_empty():
		return {"ok": false, "reason": &"no_upgrade"}
	var wanted: StringName = target_id if target_id != &"" else options[0]
	if not options.has(wanted):
		return {"ok": false, "reason": &"invalid_option"}
	var target: BuildingDefinition = get_building_definition(wanted)
	if target == null:
		return {"ok": false, "reason": &"invalid_option", "target_id": wanted}
	if _foreign_nation_item(player_id, target.building_id):
		return {"ok": false, "reason": &"nation_locked", "target_id": wanted}
	if not is_building_unlocked(player_id, target.building_id):
		return {"ok": false, "reason": &"age_locked", "target_id": wanted}
	var pair_extra: Dictionary = {}
	var wall_def: BuildingDefinition = building.definition as BuildingDefinition
	if target.is_gate and WallLinePlanner.is_wall(wall_def):
		var pair: Dictionary = WallChainGhostPreview.validate_mirror_building_gate_pair(
			_mirror, player_id, building.entry, wall_def, building.get_yaw()
		)
		if not bool(pair.get("ok", false)):
			return {"ok": false, "reason": pair.get("reason", &"wall_neighbor_missing") as StringName, "target_id": wanted}
		pair_extra = {"neighbor_id": int(pair.get("neighbor_id", 0)),
			"pair_center": pair.get("center", Vector3.ZERO) as Vector3, "pair_yaw": float(pair.get("yaw", 0.0))}
	if check_affordability and not _can_afford(player_id, BuildingUpgradeRules.get_upgrade_cost(wall_def, target, wanted)):
		return {"ok": false, "reason": &"not_enough_resources", "target_id": wanted}
	var ok_result: Dictionary = {"ok": true, "reason": &"ok", "target_id": wanted}
	ok_result.merge(pair_extra, true)
	return ok_result

func get_wall_gate_upgrade_preview(player_id: int, building_entity_id: int, check_affordability: bool = true) -> Dictionary:
	return WallChainGhostPreview.mirror_wall_gate_upgrade_preview(self, player_id, building_entity_id, check_affordability)

func can_upgrade_wall_to_gate(player_id: int, building_entity_id: int, check_affordability: bool = true) -> Dictionary:
	return WallChainGhostPreview.mirror_can_upgrade_wall_to_gate(self, player_id, building_entity_id, check_affordability)

func can_upgrade_building(player_id: int, building_entity_id: int) -> Dictionary:
	return can_upgrade_building_to(player_id, building_entity_id, &"", true)

func get_upgrade_options(building_entity_id: int, player_id: int = 0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not (building.definition is BuildingDefinition):
		return result
	var viewer: int = player_id if player_id > 0 else building.owner_player_id
	for target_id: StringName in (building.definition as BuildingDefinition).get_upgrade_target_ids():
		var target: BuildingDefinition = get_building_definition(target_id)
		if target == null or _foreign_nation_item(viewer, target_id):
			continue
		var validation: Dictionary = can_upgrade_building_to(viewer, building_entity_id, target_id, true)
		var available: bool = bool(validation.get("ok", false))
		var reason: StringName = &"" if available else StringName(String(validation.get("reason", &"no_upgrade")))
		var reason_text: String = "" if available else _upgrade_error_message(reason)
		result.append({
			"option_id": target_id, "target_id": target_id, "name": target.display_name, "display_name": target.display_name,
			"cost": BuildingUpgradeRules.get_upgrade_cost(building.definition as BuildingDefinition, target, target_id),
			"time": BuildingUpgradeRules.get_upgrade_time(building.definition as BuildingDefinition, target, target_id), "time_seconds": BuildingUpgradeRules.get_upgrade_time(building.definition as BuildingDefinition, target, target_id),
			"available": available, "reason": reason, "reason_text": reason_text,
		})
	return result

func _foreign_nation_item(player_id: int, item_id: StringName) -> bool:
	var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(item_id)
	return owner_nation != null and owner_nation.nation_id != get_player_nation_id(player_id)

func _upgrade_error_message(reason: StringName) -> String:
	match reason:
		&"match_over": return "The match is over."
		&"not_owner": return "Select your own building."
		&"not_constructed": return "That building is still under construction."
		&"no_upgrade": return "That building cannot be upgraded."
		&"age_locked": return "Requires a later age."
		&"not_enough_resources": return "Not enough resources to upgrade."
		&"invalid_option": return "That upgrade is not available for this building."
		&"already_upgrading": return "An upgrade is already in progress."
		&"repair_in_progress": return "A repair crew is working on this building."
		&"wall_endpoint", &"wall_neighbor_missing", &"nation_locked", &"upgrade_blocked", &"wall_pair_not_collinear", &"wall_pair_not_owned", \
				&"wall_pair_not_same_tier", &"wall_pair_incomplete", &"wall_pair_busy":
			return SkirmishHudFormat.describe_reason(reason)
	return "Cannot upgrade that building."

# --- Hero skills / recall / production / worker helpers -------------------------

func is_hero_mounted(player_id: int) -> bool:
	var hero_wrapper: NetworkHudEntity = get_hero_unit(player_id)
	return hero_wrapper != null and hero_wrapper.is_mounted()
func _hero_recall_level(player_id: int) -> int:
	return maxi(int(call("get_hero_level", player_id)), 1) if has_method("get_hero_level") else 1

func get_hero_recall_cost(player_id: int) -> Dictionary:
	return HeroRecallRules.recall_cost(_hero_recall_level(player_id)) if get_player_hero_definition(player_id) != null else {}
func get_hero_recall_duration(player_id: int) -> float:
	return HeroRecallRules.recall_seconds(_hero_recall_level(player_id)) if get_player_hero_definition(player_id) != null else 0.0
func can_recall_hero(player_id: int) -> Dictionary:
	var definition: HeroDefinition = get_player_hero_definition(player_id)
	var cost: Dictionary = get_hero_recall_cost(player_id)
	var result: Dictionary = {
		"ok": false, "reason": &"heroes_disabled", "cost": cost, "missing": {},
		"hero_id": definition.hero_id if definition != null else &"", "hero_name": definition.display_name if definition != null else "",
		"hero_level": _hero_recall_level(player_id), "recall_seconds": get_hero_recall_duration(player_id),
		"recall_remaining": 0.0, "recall_progress": 0.0, "pending": false, "town_center_id": 0,
	}
	if not is_heroes_enabled():
		return result
	if not _match_live or _match_over:
		result["reason"] = &"match_over"
		return result
	if not is_active_player(player_id) or is_player_eliminated(player_id):
		result["reason"] = &"eliminated"
		return result
	if get_hero_unit(player_id) != null:
		result["reason"] = &"hero_alive"
		return result
	if definition == null:
		result["reason"] = &"no_fallen_hero"
		return result
	if _hero_seen.has(player_id) and not bool(_fallen_heroes.get(player_id, false)):
		result["reason"] = &"no_fallen_hero"
		return result
	var town_center: NetworkHudEntity = _owned_completed_building(player_id, &"building.town_center")
	if town_center == null:
		result["reason"] = &"town_center_required"
		return result
	result["town_center_id"] = town_center.entity_id
	var missing: Dictionary = {}
	var wallet: Dictionary = get_player_resources(player_id)
	for kind: String in ["gold", "food"]:
		var amount: int = int(cost.get(kind, 0))
		if amount <= 0:
			continue
		var have: int = int(wallet.get(kind, 0))
		if have < amount:
			missing[kind] = amount - have
	if not missing.is_empty():
		result["reason"] = &"not_enough_resources"
		result["missing"] = missing
		return result
	result["ok"] = true
	result["reason"] = &"ok"
	return result

func get_production_queue_entries(building_entity_id: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null:
		return entries
	var count: int = building.get_queue_count()
	var unit_id: StringName = building.get_queue_unit_id()
	if count <= 0 or unit_id == &"":
		return entries
	for _index: int in range(count):
		entries.append({"unit_id": unit_id, "is_drill": false})
	return entries

func get_production_progress(building_entity_id: int) -> float:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	return building.get_queue_progress() if building != null else 0.0

## Field internals are not replicated; the HUD falls back to authored capacity.
func get_field_state(_entity_id: int) -> Dictionary:
	return {}

## Replicated garrison occupancy/alarm state for own/allied host buildings.
func get_garrison_state(building_entity_id: int) -> Dictionary:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not (building.definition is BuildingDefinition):
		return {}
	if not GarrisonCatalog.is_host((building.definition as BuildingDefinition).building_id):
		return {}
	if is_hostile(building.owner_player_id, _local_slot) and building.owner_player_id != _local_slot:
		return {}
	var entry: Dictionary = building.entry
	var building_id: StringName = (building.definition as BuildingDefinition).building_id
	var capacity: int = int(entry.get("garrison_capacity", 0))
	if capacity <= 0 and building.owner_player_id == _local_slot:
		capacity = GarrisonCatalog.get_capacity(building_id)
	return {
		"host": building_entity_id, "host_entity_id": building_entity_id,
		"building_id": building_id, "owner_player_id": building.owner_player_id,
		"active": bool(entry.get("garrison_active", false)),
		"danger": bool(entry.get("garrison_danger", false)),
		"calm_remaining": float(entry.get("garrison_calm_remaining", 0.0)),
		"capacity": capacity,
		"worker_count": int(entry.get("garrison_count", 0)),
		"workers": [] as Array[int],
		"linked_tower_ids": [] as Array[int],
		"effective_aura_radius": 0.0, "danger_radius": 0.0,
	}

## Passive-income breakdown synthesized from replicated per-building details.
func get_passive_income_breakdown(player_id: int) -> Dictionary:
	if player_id != _local_slot:
		return {}
	if _mirror == null:
		return {}
	return NetworkHudPassiveBreakdown.build(self, player_id)

func get_nation_building_hp_multiplier(player_id: int) -> float:
	var nation: NationDefinition = get_player_nation(player_id)
	if nation == null:
		return 1.0
	return float(nation.get_modifiers().get("building_hp_multiplier", 1.0))

func get_ship_transport_capacity(ship_entity_id: int) -> int:
	var ship: NetworkHudEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_naval():
		return 0
	return maxi(int(ship.entry.get("cargo_capacity", 0)), 0)

func get_ship_max_capacity(ship_entity_id: int) -> int:
	return get_ship_transport_capacity(ship_entity_id)

func get_ship_passenger_count(ship_entity_id: int) -> int:
	var ship: NetworkHudEntity = get_unit_by_id(ship_entity_id)
	if ship == null:
		return 0
	return clampi(int(ship.entry.get("cargo_count", 0)), 0, get_ship_transport_capacity(ship_entity_id))

func get_ship_free_transport_slots(ship_entity_id: int) -> int:
	return maxi(get_ship_transport_capacity(ship_entity_id) - get_ship_passenger_count(ship_entity_id), 0)

func has_rally_point(entity_id: int) -> bool:
	var building: NetworkHudEntity = get_building_by_id(entity_id)
	return building != null and bool(building.entry.get("has_rally", false))

func get_rally_point(entity_id: int) -> Vector3:
	var building: NetworkHudEntity = get_building_by_id(entity_id)
	if building == null or not bool(building.entry.get("has_rally", false)):
		return Vector3.ZERO
	var entry: Dictionary = building.entry
	return Vector3(float(entry.get("rally_x", 0.0)), float(entry.get("rally_y", 0.0)), float(entry.get("rally_z", 0.0)))

## Pending Shift order queue replicated for own units (canonical order copies).
func get_order_queue(unit_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var unit: NetworkHudEntity = get_unit_by_id(unit_id)
	if unit == null:
		return result
	var raw: Variant = unit.entry.get("order_queue", [])
	if not (raw is Array):
		return result
	for item: Variant in raw as Array:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item as Dictionary
		result.append({
			"type": entry.get("type", &"") as StringName,
			"formation": entry.get("formation", &"") as StringName,
			"target_id": int(entry.get("target_id", 0)),
		})
	return result

func get_order_queues(player_id: int) -> Dictionary:
	var result: Dictionary = {}
	for raw: Variant in get_units(player_id):
		var unit: NetworkHudEntity = raw as NetworkHudEntity
		if unit == null:
			continue
		var queue: Array[Dictionary] = get_order_queue(unit.entity_id)
		if not queue.is_empty():
			result[unit.entity_id] = queue
	return result

func get_match_resources_gathered(_player_id: int) -> Variant:
	return null

# --- Movement forwarding (minimap right-click) ---------------------------------

func request_move(player_id: int, entity_ids: Array, destination: Vector3) -> bool:
	if player_id != _local_slot or _move_callback.is_null():
		return false
	return bool(_move_callback.call(entity_ids, destination))

# --- Wrapper registry hooks (implemented by [NetworkHudWorld]) -----------------

func _clear_wrappers() -> void:
	pass

func get_units(_player_id: int) -> Array:
	return []

func get_buildings(_player_id: int) -> Array:
	return []

func get_building_by_id(_entity_id: int) -> NetworkHudEntity:
	return null

func get_unit_by_id(_entity_id: int) -> NetworkHudEntity:
	return null

func get_hero_unit(_player_id: int) -> NetworkHudEntity:
	return null
