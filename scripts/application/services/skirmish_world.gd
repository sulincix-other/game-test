class_name SkirmishWorld
extends Node3D
## Authoritative local skirmish simulation facade (Age of Empires-style).
##
## Owns every runtime entity, player economy, production queue, worker task,
## combat tick and win condition. Presentation code only calls the public
## intents/getters and listens to signals; all rules run headless.

signal match_ended(winner_player_id: int)
## Emitted once when an active player owns no alive units or buildings.
signal player_eliminated(player_id: int)
signal resources_changed(player_id: int, wood: int, stone: int, gold: int)
signal gold_changed(player_id: int, gold: int)
signal food_changed(player_id: int, food: int)
signal iron_changed(player_id: int, iron: int)
signal mana_changed(player_id: int, mana: int)
signal population_changed(player_id: int, used: int, cap: int)
signal entity_spawned(entity: Node3D)
signal entity_removed(entity_id: int)
signal building_completed(building: BuildingEntity)
## Emitted when a production building's rally point is stored or cleared
## (Vector3.INF = cleared).
signal rally_point_changed(building_entity_id: int, rally_point: Vector3)
signal unit_trained(unit: SkirmishUnitEntity)
signal worker_specialized(worker: SkirmishUnitEntity, specialization_id: StringName)
signal building_upgraded(building: BuildingEntity, previous_id: StringName, new_id: StringName)
signal field_depleted(building: BuildingEntity)
signal field_renew_started(building: BuildingEntity, wood_spent: int)
signal field_renewed(building: BuildingEntity)
signal feedback(player_id: int, message: String, is_error: bool)
signal research_started(player_id: int, tech_id: StringName)
signal research_completed(player_id: int, tech_id: StringName)
signal age_advance_started(player_id: int, target_age_id: StringName)
signal age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName)
signal tree_felled(node_id: int, world_position: Vector3, variant: StringName)
signal animal_killed(node_id: int, kind: StringName, world_position: Vector3, by_combat: bool)
signal harvest_strike(
	node_id: int,
	kind: StringName,
	strike_kind: StringName,
	hits_done: int,
	hits_total: int,
	world_position: Vector3
)
signal berry_bush_depleted(node_id: int, world_position: Vector3)
signal berry_bush_regrown(node_id: int, world_position: Vector3)
signal unit_conversion_started(priest: SkirmishUnitEntity, target: SkirmishUnitEntity)
signal unit_converted(unit: SkirmishUnitEntity, from_player_id: int, to_player_id: int, duration_seconds: float)
signal unit_conversion_reverted(unit: SkirmishUnitEntity, to_player_id: int)
signal unit_conversion_cancelled(priest_entity_id: int, target_entity_id: int, reason: StringName)
## Emitted when a viewer's fog grid revision changed (start, movement, deaths).
signal visibility_updated(player_id: int)
## Emitted when a live sheep changes owning nation (0 = wild/neutral).
signal livestock_owner_changed(sheep_id: int, previous_owner: int, new_owner: int)
signal hero_spawned(player_id: int, hero: SkirmishUnitEntity)
signal hero_died(player_id: int, hero_id: StringName)
signal hero_ranged_shot_fired(shot: Dictionary)
signal hero_ranged_shot_resolved(shot: Dictionary)
## Territory signals (P0-04); only emitted while territory is enabled.
signal capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int)
signal capture_site_contested_changed(site_id: StringName, contested: bool)
signal match_score_changed(team_id: int, score: float)
signal match_time_warning(seconds_remaining: float)

const PLAYER_ID: int = 1
const ENEMY_ID: int = 2
const STARTING_WOOD: int = 200
const STARTING_STONE: int = 100
const STARTING_GOLD: int = 50
const STARTING_FOOD: int = 100
const STARTING_WORKERS: int = 2
const STARTING_MILITIA: int = 1
const PLACEMENT_GAP: float = 0.4
## Wall segments may butt against each other (center distance >= radius sum
## minus this tolerance) so a chained line forms a continuous barrier. Other
## structure pairs keep PLACEMENT_GAP.
const WALL_JOIN_TOLERANCE: float = 0.05
## Maximum wall segments accepted in one request_build_wall_line batch.
const MAX_WALL_LINE_SEGMENTS: int = 24
const ARRIVAL_DISTANCE: float = 0.06
const MOVE_BOUNDS_INSET: float = 0.3
## Resource nodes and animals (sheep/deer/boar) keep this far inside bounds.
const RESOURCE_BOUNDS_INSET: float = 0.15
const HEAL_RADIUS: float = 6.0
const TARGET_UNIT_RADIUS: float = 0.35
const FORMATION_SPACING: float = 1.15
## Battle Realms-style drill: converting an existing Worker is cheaper/faster.
const DRILL_COST_MULTIPLIER: float = 0.6
const DRILL_TIME_MULTIPLIER: float = 0.7
## Wall movement checks use this body radius around the unit's centre.
const UNIT_BODY_RADIUS: float = 0.38
## Blocked attackers switch to an adjacent enemy wall after this long.
const BLOCKED_ATTACK_SWITCH_SECONDS: float = 0.8
const BLOCKED_ATTACK_WALL_SEARCH_RADIUS: float = 2.2
## Ships must stay at least this far inside the lake shoreline.
const SHIP_WATER_MARGIN: float = 0.85
## Minimum distance inside the lake for a ship spawn / free-ship spacing.
const NAVAL_SPAWN_WATER_MARGIN: float = 0.9
const NAVAL_SPAWN_FREE_DISTANCE: float = 1.2
const NAVAL_SPAWN_RING_RADII: Array[float] = [2.2, 2.8, 3.4, 4.0, 4.6, 5.0]
const NAVAL_SPAWN_ANGLE_STEPS: int = 16
const DOCK_MAX_SHORE_DISTANCE: float = 3.2
## Dry-land route planner candidate spacing around lake and river banks.
const LAKE_DETOUR_MARGIN: float = 2.8
const LAKE_DETOUR_POINTS: int = 12
const RIVER_BANK_DETOUR_MARGIN: float = 2.2
const LAND_ROUTE_CACHE_LIMIT: int = 256
## Fog-of-war grid cell size in metres (matches overlay/minimap resolution).
const FOG_CELL_SIZE: float = 2.0
## Sanitized bool match options accepted by configure()/set_match_options().
const MATCH_OPTION_KEYS: Array[String] = [
	"auto_attack_enabled", "fog_of_war_enabled", "fog_start_explored", "heroes_enabled",
]
## Hero spawn offset behind the player's Town Center (clear of plinth/workers/militia).
const HERO_SPAWN_OFFSET: Vector3 = Vector3(-4.4, 0.0, -3.2)
## Wild animals / sheep must spawn at least this far from every active player's
## spawn point so heroes and workers do not start next to huntable animals.
const ANIMAL_SPAWN_CLEARANCE: float = 6.5
const WILD_ANIMAL_KINDS: Array[StringName] = [&"sheep", &"deer", &"boar"]
const ANIMAL_SEARCH_RADII: Array[float] = [0.0, 1.5, 3.0, 4.5, 6.0, 8.0, 10.0, 12.0, 15.0, 18.0, 22.0, 26.0]
const ANIMAL_SEARCH_ANGLES: int = 12
const ANIMAL_NODE_CLEARANCE: float = 1.8
## Lower-case resource names used in rally/delivery feedback messages.
const RESOURCE_KIND_LABELS: Dictionary = {
	&"wood": "wood", &"stone": "stone", &"gold": "gold", &"food": "food",
	&"fish": "fish", &"iron": "iron", &"mana": "mana",
}

## Legacy fallback resource layout (55 nodes: 24 trees, 4 wood stacks, 4 stone,
## 4 gold, 4 berry, 6 sheep, 4 deer, 2 boar, 3 fish). Used only when the map has
## no authored [MapDefinition]; generated maps use [MapGenerator].
const NODE_LAYOUT: Array[Dictionary] = [
	{"kind": &"tree", "pos": Vector2(-14.698, 2.953), "amount": 142, "variant": &"birch"},
	{"kind": &"tree", "pos": Vector2(-11.528, 2.953), "amount": 170, "variant": &"pine"},
	{"kind": &"tree", "pos": Vector2(-12.721, 5.431), "amount": 157, "variant": &"pine"},
	{"kind": &"tree", "pos": Vector2(-15.403, 6.044), "amount": 167, "variant": &"pine"},
	{"kind": &"tree", "pos": Vector2(-17.554, 4.328), "amount": 148, "variant": &"birch"},
	{"kind": &"tree", "pos": Vector2(-17.554, 1.578), "amount": 140, "variant": &"birch"},
	{"kind": &"tree", "pos": Vector2(-15.403, -0.137), "amount": 147, "variant": &"birch"},
	{"kind": &"tree", "pos": Vector2(-12.721, 0.475), "amount": 135, "variant": &"birch"},
	{"kind": &"tree", "pos": Vector2(2.494, 12.296), "amount": 163, "variant": &"pine"},
	{"kind": &"tree", "pos": Vector2(5.449, 13.442), "amount": 152, "variant": &"pine"},
	{"kind": &"tree", "pos": Vector2(3.440, 15.321), "amount": 135, "variant": &"birch"},
	{"kind": &"tree", "pos": Vector2(0.718, 14.922), "amount": 153, "variant": &"pine"},
	{"kind": &"tree", "pos": Vector2(-0.666, 12.545), "amount": 152, "variant": &"birch"},
	{"kind": &"tree", "pos": Vector2(0.328, 9.980), "amount": 180, "variant": &"pine"},
	{"kind": &"tree", "pos": Vector2(2.954, 9.159), "amount": 162, "variant": &"maple"},
	{"kind": &"tree", "pos": Vector2(5.233, 10.700), "amount": 180, "variant": &"pine"},
	{"kind": &"tree", "pos": Vector2(0.264, -2.669), "amount": 197, "variant": &"oak"},
	{"kind": &"tree", "pos": Vector2(2.605, -0.532), "amount": 201, "variant": &"oak"},
	{"kind": &"tree", "pos": Vector2(0.052, 0.494), "amount": 183, "variant": &"maple"},
	{"kind": &"tree", "pos": Vector2(-2.341, -0.863), "amount": 182, "variant": &"maple"},
	{"kind": &"tree", "pos": Vector2(-2.773, -3.579), "amount": 179, "variant": &"maple"},
	{"kind": &"tree", "pos": Vector2(-0.918, -5.611), "amount": 193, "variant": &"oak"},
	{"kind": &"tree", "pos": Vector2(1.827, -5.427), "amount": 205, "variant": &"oak"},
	{"kind": &"tree", "pos": Vector2(3.394, -3.167), "amount": 187, "variant": &"oak"},
	{"kind": &"wood", "pos": Vector2(-3.507, -6.093), "amount": 120},
	{"kind": &"wood", "pos": Vector2(-5.276, -2.886), "amount": 129},
	{"kind": &"wood", "pos": Vector2(4.772, 7.907), "amount": 127},
	{"kind": &"wood", "pos": Vector2(7.337, 12.243), "amount": 139},
	{"kind": &"stone", "pos": Vector2(-2.986, -13.980), "amount": 518},
	{"kind": &"stone", "pos": Vector2(19.000, 8.898), "amount": 493},
	{"kind": &"stone", "pos": Vector2(7.687, -7.847), "amount": 535},
	{"kind": &"stone", "pos": Vector2(14.112, 16.000), "amount": 474},
	{"kind": &"gold", "pos": Vector2(-12.497, -1.990), "amount": 580},
	{"kind": &"gold", "pos": Vector2(2.940, 5.026), "amount": 622},
	{"kind": &"gold", "pos": Vector2(4.629, 2.502), "amount": 518},
	{"kind": &"gold", "pos": Vector2(-6.411, 1.118), "amount": 507},
	{"kind": &"berry", "pos": Vector2(-17.161, -2.811), "amount": 351},
	{"kind": &"berry", "pos": Vector2(9.240, 10.534), "amount": 366},
	{"kind": &"berry", "pos": Vector2(6.795, -1.817), "amount": 365},
	{"kind": &"berry", "pos": Vector2(-19.754, 7.116), "amount": 325},
	{"kind": &"sheep", "pos": Vector2(-10.177, -10.440), "amount": 110},
	{"kind": &"sheep", "pos": Vector2(-10.526, -0.900), "amount": 110},
	{"kind": &"sheep", "pos": Vector2(-12.186, -11.679), "amount": 110},
	{"kind": &"sheep", "pos": Vector2(12.457, 3.149), "amount": 110},
	{"kind": &"sheep", "pos": Vector2(10.773, 0.500), "amount": 110},
	{"kind": &"sheep", "pos": Vector2(10.755, 8.775), "amount": 110},
	{"kind": &"deer", "pos": Vector2(13.688, -10.193), "amount": 150},
	{"kind": &"deer", "pos": Vector2(16.682, -10.381), "amount": 150},
	{"kind": &"deer", "pos": Vector2(13.571, -13.101), "amount": 150},
	{"kind": &"deer", "pos": Vector2(10.694, -13.951), "amount": 150},
	{"kind": &"boar", "pos": Vector2(4.994, -7.048), "amount": 200},
	{"kind": &"boar", "pos": Vector2(-3.462, 13.393), "amount": 200},
	{"kind": &"fish", "pos": Vector2(-7.537, 7.939), "amount": 400},
	{"kind": &"fish", "pos": Vector2(-5.892, 3.609), "amount": 400},
	{"kind": &"fish", "pos": Vector2(-4.884, 7.675), "amount": 400},
]

var _map: TestValleyMap = null
var _unit_definitions: Dictionary = {}
var _building_definitions: Dictionary = {}
var _worker_specializations: Dictionary = {}
var _economies: Dictionary = {}
var _entities: Dictionary = {}
var _roster: MatchRoster = null
var _active_player_ids: Array[int] = [PLAYER_ID, ENEMY_ID]
var _ai_controllers: Dictionary = {}
var _eliminated_players: Dictionary = {}
var _winner_team_id: int = 0
var _worker_service: SkirmishWorkerService = null
var _production_service: SkirmishProductionService = null
var _conversion_service: ConversionService = null
var _hero_ranged_service: HeroRangedAttackService = null
var _visibility_service: VisibilityService = VisibilityService.new()
## Territory controller (P0-04): disabled unless configure()/set_match_options()
## supplies territory keys. Legacy worlds keep the exact old four-key options.
var _territory_service: TerritoryService = TerritoryService.new()
## Sanitized territory options from configure()/set_match_options(); empty =
## territory disabled (legacy default).
var _territory_options: Dictionary = {}
## Filled once when the match ends; get_match_result() exposes it read-only.
var _match_result: Dictionary = {}
## Legacy-neutral defaults: fog and auto-attack stay off unless configured.
var _match_options: Dictionary = {
	"auto_attack_enabled": false,
	"fog_of_war_enabled": false,
	"fog_start_explored": false,
	"heroes_enabled": false,
}
## unit entity_id -> {target_id: int, anchor: Vector3, vision_range: float}
var _auto_attack_state: Dictionary = {}
var _technology_definitions: Dictionary = {}
var _technology_service: TechnologyService = null
var _age_service: AgeService = null
var _tower_cooldowns: Dictionary = {}
var _blocked_attack_time: Dictionary = {}
## worker entity_id -> Array[int] of wall site ids built in sequence after a
## chained wall-line placement (front = site the worker is currently building).
var _wall_chain_queues: Dictionary = {}
var _land_route_cache: Dictionary = {}
var _livestock_tick_accum: float = 0.0
## building entity_id -> validated rally point Vector3 for production buildings.
var _rally_points: Dictionary = {}
## player_id -> remaining respawn seconds for a fallen nation hero.
var _hero_respawn_timers: Dictionary = {}
## hero_id -> cached zero-population UnitDefinition adapted from HeroDefinition.
var _hero_unit_definitions: Dictionary = {}
var _ai_enabled: bool = true
var _match_started: bool = false
var _match_over: bool = false
var _winner_player_id: int = 0
var _next_entity_id: int = 1
var _income_accumulators: Dictionary = {}
var _field_depletion_notified: Dictionary = {}
var _food_income_accumulators: Dictionary = {}
var _unit_gold_income_accumulators: Dictionary = {}
var _last_food: Dictionary = {}
var _last_iron: Dictionary = {}
var _last_mana: Dictionary = {}
var _last_felled_variant: StringName = &""
var _player_nations: Dictionary = {}
## Nation modifiers/starting bonuses apply once a nation is assigned through
## configure(..., nations) or set_player_nation(). Unconfigured sandbox worlds
## still report the default Aurelith/Ironvale identities but stay stat-neutral.
var _nations_active: bool = false


func _init() -> void:
	_unit_definitions = SkirmishContentRegistry.get_unit_definitions()
	_building_definitions = SkirmishContentRegistry.get_building_definitions()
	_worker_specializations = SkirmishContentRegistry.get_worker_specialization_definitions().duplicate()
	_worker_service = SkirmishWorkerService.new()
	_worker_service.configure(self)
	_production_service = SkirmishProductionService.new()
	_production_service.configure(_unit_definitions)
	_conversion_service = ConversionService.new()
	_conversion_service.configure(self)
	_conversion_service.conversion_started.connect(_on_conversion_started)
	_conversion_service.conversion_completed.connect(_on_conversion_completed)
	_conversion_service.conversion_cancelled.connect(_on_conversion_cancelled)
	_conversion_service.conversion_reverted.connect(_on_conversion_reverted)
	_hero_ranged_service = HeroRangedAttackService.new()
	_hero_ranged_service.configure(self)
	_hero_ranged_service.shot_fired.connect(_on_hero_ranged_shot_fired)
	_hero_ranged_service.shot_resolved.connect(_on_hero_ranged_shot_resolved)
	_technology_definitions = SkirmishContentRegistry.get_technology_definitions()
	_technology_service = TechnologyService.new()
	_technology_service.name = "TechnologyService"
	_technology_service.configure(TechnologyTree.new(_technology_definitions))
	_technology_service.set_auto_process(false)
	_technology_service.research_started.connect(_on_research_started)
	_technology_service.research_completed.connect(_on_research_completed)
	add_child(_technology_service)
	_age_service = AgeService.new()
	_age_service.name = "AgeService"
	_age_service.configure(SkirmishContentRegistry.get_age_definitions())
	_age_service.set_auto_process(false)
	_age_service.age_advance_started.connect(_on_age_advance_started)
	_age_service.age_advanced.connect(_on_age_advanced)
	add_child(_age_service)
	_territory_service.site_owner_changed.connect(_on_capture_site_owner_changed)
	_territory_service.site_contested_changed.connect(_on_capture_site_contested_changed)
	_territory_service.score_changed.connect(_on_territory_score_changed)
	_territory_service.time_warning.connect(_on_territory_time_warning)
	_territory_service.victory_decided.connect(_on_territory_victory_decided)
	_rebuild_ai_controllers()


# --- Setup ------------------------------------------------------------------

func configure(
	map: TestValleyMap,
	nations: Dictionary = {},
	match_options: Dictionary = {},
	roster: MatchRoster = null
) -> void:
	_map = map
	_territory_options.clear()
	set_match_options(match_options)
	_player_nations.clear()
	_nations_active = false
	set_roster(roster)
	_apply_nation_configuration(nations)


## Applies [param roster] (duplicated, names/nations resolved) or restores the
## legacy 2-player defaults when null. Rebuilds AI controllers for AI slots.
func set_roster(roster: MatchRoster) -> void:
	_roster = roster.duplicate_roster() if roster != null else null
	if _roster != null:
		_roster.resolve_names(_roster.seed)
		_apply_active_player_ids(_roster.get_active_player_ids())
	else:
		_apply_active_player_ids([PLAYER_ID, ENEMY_ID])
	_rebuild_ai_controllers()
	_apply_roster_nations()


func get_roster() -> MatchRoster:
	return _roster.duplicate_roster() if _roster != null else null


func _apply_active_player_ids(ids: Array[int]) -> void:
	var normalized: Array[int] = []
	for raw_id: int in ids:
		if raw_id > 0 and not normalized.has(raw_id):
			normalized.append(raw_id)
	normalized.sort()
	if normalized.size() < 2:
		normalized = [PLAYER_ID, ENEMY_ID] as Array[int]
	_active_player_ids = normalized


func _apply_nation_configuration(nations: Dictionary) -> void:
	for raw_player: Variant in nations.keys():
		var player_id: int = int(raw_player)
		if not is_active_player(player_id):
			continue
		var raw_value: Variant = nations[raw_player]
		if raw_value is NationDefinition:
			var definition: NationDefinition = raw_value as NationDefinition
			if _is_assignable_nation(definition):
				_player_nations[player_id] = definition
				_nations_active = true
		else:
			var normalized: StringName = NationRegistry.normalize_choice(StringName(String(raw_value)))
			if normalized != NationRegistry.RANDOM_CHOICE and not String(normalized).is_empty():
				var definition: NationDefinition = NationRegistry.get_nation_definition(normalized)
				if _is_assignable_nation(definition):
					_player_nations[player_id] = definition
					_nations_active = true
	_apply_roster_nations()


func _apply_roster_nations() -> void:
	if _roster == null:
		return
	for player_id: int in _active_player_ids:
		if _is_assignable_nation(_player_nations.get(player_id) as NationDefinition):
			continue
		var slot_nation: StringName = _roster.get_slot_nation(player_id)
		if slot_nation == &"":
			continue
		var definition: NationDefinition = NationRegistry.get_nation_definition(slot_nation)
		if _is_assignable_nation(definition):
			_player_nations[player_id] = definition
			_nations_active = true


func get_active_player_ids() -> Array[int]:
	return _active_player_ids.duplicate()


func is_active_player(player_id: int) -> bool:
	return _active_player_ids.has(player_id)


func get_player_team(player_id: int) -> int:
	if _roster != null:
		return _roster.get_team_id(player_id)
	return player_id if is_active_player(player_id) else 0


## Display name for [param player_id] from the roster, or the legacy fallback.
func get_player_display_name(player_id: int) -> String:
	if _roster != null:
		var roster_name: String = _roster.get_player_name(player_id)
		if not roster_name.is_empty():
			return roster_name
	return "Player %d" % player_id


func get_player_name(player_id: int) -> String:
	return get_player_display_name(player_id)


## True when both ids are active players on different teams. Legacy no-roster
## worlds treat every distinct pair of active players as hostile.
func is_hostile(first_player_id: int, second_player_id: int) -> bool:
	if not is_active_player(first_player_id) or not is_active_player(second_player_id):
		return false
	if _roster != null:
		return _roster.is_hostile(first_player_id, second_player_id)
	return first_player_id != second_player_id


func get_hostile_player_ids(player_id: int) -> Array[int]:
	var result: Array[int] = []
	if not is_active_player(player_id):
		return result
	for other_id: int in _active_player_ids:
		if other_id != player_id and is_hostile(player_id, other_id):
			result.append(other_id)
	result.sort()
	return result


func get_allied_player_ids(player_id: int) -> Array[int]:
	var result: Array[int] = []
	if not is_active_player(player_id):
		return result
	for other_id: int in _active_player_ids:
		if other_id != player_id and not is_hostile(player_id, other_id):
			result.append(other_id)
	result.sort()
	return result


## First hostile player id of [param player_id], or 0 when none exists.
func get_opposing_player_id(player_id: int = PLAYER_ID) -> int:
	var hostiles: Array[int] = get_hostile_player_ids(player_id)
	return hostiles[0] if not hostiles.is_empty() else 0


func _ai_player_ids() -> Array[int]:
	if _roster != null:
		var ids: Array[int] = _roster.get_ai_player_ids()
		ids.sort()
		return ids
	return [ENEMY_ID] as Array[int]


func _rebuild_ai_controllers() -> void:
	for controller: SkirmishAiController in _ai_controllers.values():
		if controller != null and is_instance_valid(controller):
			if controller.get_parent() == self:
				remove_child(controller)
			controller.queue_free()
	_ai_controllers.clear()
	for ai_id: int in _ai_player_ids():
		var controller := SkirmishAiController.new()
		controller.name = "SkirmishAiController" if ai_id == ENEMY_ID else "SkirmishAiController%d" % ai_id
		controller.configure(self, ai_id)
		controller.set_enabled(_ai_enabled)
		add_child(controller)
		_ai_controllers[ai_id] = controller


func is_ai_player(player_id: int) -> bool:
	if _roster != null:
		return _roster.get_ai_player_ids().has(player_id)
	return _ai_enabled and player_id == ENEMY_ID


## Merges sanitized bool match options; unknown keys and non-bool values are
## ignored. Legacy defaults stay false/false/false until configured.
func set_match_options(options: Dictionary) -> void:
	for key: String in MATCH_OPTION_KEYS:
		if options.has(key) and options[key] is bool:
			_match_options[key] = bool(options[key])
	var raw_enabled: Variant = _option_value(options, TerritoryService.OPTION_ENABLED)
	if raw_enabled is bool:
		_territory_options[TerritoryService.OPTION_ENABLED] = bool(raw_enabled)
	var raw_time: Variant = _option_value(options, TerritoryService.OPTION_TIME_LIMIT)
	if raw_time is int or raw_time is float:
		_territory_options[TerritoryService.OPTION_TIME_LIMIT] = (
			TerritoryVictoryRules.sanitize_time_limit(raw_time)
		)
	var raw_target: Variant = _option_value(options, TerritoryService.OPTION_SCORE_TARGET)
	if raw_target is int or raw_target is float:
		_territory_options[TerritoryService.OPTION_SCORE_TARGET] = (
			TerritoryVictoryRules.sanitize_score_target(raw_target)
		)


func _option_value(options: Dictionary, key: String) -> Variant:
	if options.has(key):
		return options[key]
	var key_name: StringName = StringName(key)
	if options.has(key_name):
		return options[key_name]
	return null


func get_match_options() -> Dictionary:
	return _match_options.duplicate()


## Effective territory options (non-persisted): enabled flag, sanitized time
## limit and score target. Legacy worlds without territory keys report disabled.
func get_territory_options() -> Dictionary:
	return {
		TerritoryService.OPTION_ENABLED: is_territory_enabled(),
		TerritoryService.OPTION_TIME_LIMIT: TerritoryVictoryRules.sanitize_time_limit(
			_territory_options.get(
				TerritoryService.OPTION_TIME_LIMIT,
				TerritoryVictoryRules.DEFAULT_TIME_LIMIT_SECONDS
			)
		),
		TerritoryService.OPTION_SCORE_TARGET: TerritoryVictoryRules.sanitize_score_target(
			_territory_options.get(
				TerritoryService.OPTION_SCORE_TARGET,
				TerritoryVictoryRules.DEFAULT_SCORE_TARGET
			)
		),
	}


func is_territory_enabled() -> bool:
	return bool(_territory_options.get(TerritoryService.OPTION_ENABLED, false))


func is_sudden_death() -> bool:
	return _territory_service.is_enabled() and _territory_service.is_sudden_death()


func start_match() -> void:
	if _match_started:
		return
	if _map == null:
		push_error("SkirmishWorld.start_match requires configure(map) first.")
		return
	_match_started = true
	_match_over = false
	_winner_player_id = 0
	_winner_team_id = 0
	_match_result = {}
	_eliminated_players.clear()
	_next_entity_id = 1
	_livestock_tick_accum = 0.0
	_hero_respawn_timers.clear()
	_wall_chain_queues.clear()
	if _conversion_service != null:
		_conversion_service.reset()
	if _hero_ranged_service != null:
		_hero_ranged_service.reset()
	_income_accumulators.clear()
	_food_income_accumulators.clear()
	_unit_gold_income_accumulators.clear()
	_last_food.clear()
	_last_iron.clear()
	_last_mana.clear()
	if _nations_active:
		_ensure_player_nations()
	for player_id: int in _active_player_ids:
		var bonus_wood: int = 0
		var bonus_stone: int = 0
		var bonus_gold: int = 0
		var bonus_food: int = 0
		if _nations_active:
			var nation: NationDefinition = get_player_nation(player_id)
			if nation != null:
				bonus_wood = nation.get_starting_resource_bonus(&"wood")
				bonus_stone = nation.get_starting_resource_bonus(&"stone")
				bonus_gold = nation.get_starting_resource_bonus(&"gold")
				bonus_food = nation.get_starting_resource_bonus(&"food")
		var inventory := ResourceInventory.new(
			STARTING_WOOD + bonus_wood, STARTING_STONE + bonus_stone,
			STARTING_GOLD + bonus_gold, STARTING_FOOD + bonus_food
		)
		inventory.changed.connect(_on_inventory_changed.bind(player_id))
		_economies[player_id] = inventory
		_technology_service.configure_player(player_id)
		_age_service.configure_player(player_id)
	_spawn_resource_layout()
	for player_id: int in _active_player_ids:
		_spawn_starting_force(player_id, _spawn_position_for_player(player_id))
	if is_heroes_enabled():
		_ensure_player_nations()
		for player_id: int in _active_player_ids:
			_spawn_nation_hero(player_id, _spawn_position_for_player(player_id))
	for ai_id: int in _sorted_ai_player_ids():
		var controller: SkirmishAiController = _ai_controllers.get(ai_id) as SkirmishAiController
		if controller != null:
			controller.reset_timers()
			controller.set_enabled(_ai_enabled)
	for player_id: int in _active_player_ids:
		_emit_resources_changed(player_id)
		_emit_population_changed(player_id)
	_setup_territory()
	_setup_visibility()
	_refresh_eliminations_and_victory()


func _spawn_position_for_player(player_id: int) -> Vector3:
	if _map == null:
		return Vector3.ZERO
	if _map.has_method("get_spawn_position_for"):
		return _map.get_spawn_position_for(player_id)
	if player_id == PLAYER_ID:
		return _map.get_spawn_position()
	if player_id == ENEMY_ID:
		return _map.get_opposing_spawn_position()
	return _map.get_spawn_position()


func _sorted_ai_player_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _ai_controllers.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func set_ai_enabled(enabled: bool) -> void:
	_ai_enabled = enabled
	for controller: SkirmishAiController in _ai_controllers.values():
		if controller != null:
			controller.set_enabled(enabled)


func get_ai_controller(player_id: int = ENEMY_ID) -> SkirmishAiController:
	return _ai_controllers.get(player_id) as SkirmishAiController


func get_ai_controllers() -> Dictionary:
	return _ai_controllers.duplicate()


# --- Vision, fog of war & auto-attack ---------------------------------------

func get_visibility_service() -> VisibilityService:
	return _visibility_service


func is_fog_enabled() -> bool:
	return bool(_match_options["fog_of_war_enabled"])


func is_auto_attack_enabled() -> bool:
	return bool(_match_options["auto_attack_enabled"])


func get_auto_attack_target_id(unit_entity_id: int) -> int:
	var state: Dictionary = _auto_attack_state.get(unit_entity_id, {}) as Dictionary
	return int(state.get("target_id", 0))


func is_unit_auto_attacking(unit_entity_id: int) -> bool:
	return _auto_attack_state.has(unit_entity_id)


func get_entity_vision_range(entity: Node3D) -> float:
	if entity == null or not is_instance_valid(entity):
		return 0.0
	if not entity.has_method("get_vision_range"):
		return 0.0
	var value: float = float(entity.call("get_vision_range"))
	return value if is_finite(value) and value > 0.0 else 0.0


func is_position_visible_to(player_id: int, world_position: Vector3) -> bool:
	return _visibility_service.is_position_visible(player_id, world_position)


func is_position_explored_to(player_id: int, world_position: Vector3) -> bool:
	return _visibility_service.is_position_explored(player_id, world_position)


func get_fog_state_at(player_id: int, world_position: Vector3) -> int:
	return _visibility_service.get_state_at(player_id, world_position)


## Own entities are always visible; neutral/enemy entities require the position
## to be currently VISIBLE for [param player_id]. Fog disabled reports all true.
func is_entity_visible_to(player_id: int, entity_or_id: Variant) -> bool:
	if not is_fog_enabled():
		return true
	var entity: Node3D = null
	if entity_or_id is Node3D:
		entity = entity_or_id as Node3D
	elif entity_or_id is int or entity_or_id is float:
		entity = get_entity_by_id(int(entity_or_id))
	if entity == null or not is_instance_valid(entity):
		return false
	var raw_owner: Variant = entity.get("owner_player_id")
	var owner_id: int = int(raw_owner) if (raw_owner is int or raw_owner is float) else 0
	if owner_id > 0 and owner_id == player_id:
		return true
	if (
		owner_id > 0 and is_active_player(owner_id) and is_active_player(player_id)
		and not is_hostile(player_id, owner_id)
	):
		return true
	return _visibility_service.is_entity_visible(player_id, owner_id, entity.global_position)


## Sorted ids of hostile units currently visible to [param player_id].
func get_visible_enemy_unit_ids(player_id: int) -> Array[int]:
	var ids: Array[int] = []
	for entity: Node3D in _entities.values():
		if not (entity is SkirmishUnitEntity):
			continue
		var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		if not unit.is_alive() or not _is_enemy_attack_target(unit, player_id):
			continue
		if is_fog_enabled() and not is_entity_visible_to(player_id, unit):
			continue
		ids.append(unit.entity_id)
	ids.sort()
	return ids


func _clear_auto_attack(unit_entity_id: int) -> void:
	_auto_attack_state.erase(unit_entity_id)


func _setup_visibility() -> void:
	_auto_attack_state.clear()
	var bounds: Rect2 = _map.get_playable_bounds() if _map != null else Rect2()
	_visibility_service.configure(
		bounds,
		bool(_match_options["fog_of_war_enabled"]),
		bool(_match_options["fog_start_explored"]),
		FOG_CELL_SIZE,
		_active_player_ids.duplicate()
	)
	_update_visibility()


## Rebuilds every active viewer grid (own + allied sources). Returns true when
## any grid revision changed and emits visibility_updated per changed viewer.
func _update_visibility() -> bool:
	if not _visibility_service.is_enabled():
		return false
	var before: Dictionary = {}
	for player_id: int in _active_player_ids:
		before[player_id] = _visibility_service.get_revision(player_id)
	var changed: bool = _visibility_service.update_from_world(self)
	if not changed:
		return false
	for player_id: int in _active_player_ids:
		if _visibility_service.get_revision(player_id) != int(before.get(player_id, 0)):
			visibility_updated.emit(player_id)
	return true


# --- Nations ----------------------------------------------------------------

## Assigns [param nation_id] to an active [param player_id]. Accepts full ids
## ("nation.aurelith") or short names ("aurelith"); random/unknown are rejected.
func set_player_nation(player_id: int, nation_id: StringName) -> bool:
	if not is_active_player(player_id):
		return false
	var normalized: StringName = NationRegistry.normalize_choice(nation_id)
	if normalized == NationRegistry.RANDOM_CHOICE or String(normalized).is_empty():
		return false
	var definition: NationDefinition = NationRegistry.get_nation_definition(normalized)
	if not _is_assignable_nation(definition):
		return false
	_player_nations[player_id] = definition
	_nations_active = true
	return true


## Nation definition for [param player_id]; players 1/2 default to Aurelith and
## Ironvale when none was assigned (null for any other id).
func get_player_nation(player_id: int) -> NationDefinition:
	var assigned: NationDefinition = _player_nations.get(player_id) as NationDefinition
	if _is_assignable_nation(assigned):
		return assigned
	if player_id == PLAYER_ID:
		return NationRegistry.get_nation_definition(NationRegistry.get_default_player_nation_id())
	if is_active_player(player_id):
		return NationRegistry.get_nation_definition(NationRegistry.get_default_enemy_nation_id())
	return null


func get_player_nation_id(player_id: int) -> StringName:
	var definition: NationDefinition = get_player_nation(player_id)
	return definition.nation_id if definition != null else &""


## Sanitized nation modifiers for [param player_id] (all 13 multipliers plus a
## copy of starting_resources; neutral 1.0 payload for unknown players).
func get_nation_modifiers(player_id: int) -> Dictionary:
	var definition: NationDefinition = get_player_nation(player_id) if _nations_active else null
	if definition != null:
		return definition.get_modifiers()
	var neutral: Dictionary = {}
	for key: String in NationDefinition.MULTIPLIER_KEYS:
		neutral[key] = 1.0
	neutral["starting_resources"] = {}
	return neutral


func get_nation_unit_max_health(player_id: int, definition: UnitDefinition) -> float:
	if definition == null:
		return 0.0
	var modifiers: Dictionary = get_nation_modifiers(player_id)
	return maxf(definition.max_health * float(modifiers["unit_hp_multiplier"]), SkirmishTechBonuses.MIN_HEALTH)


## Outgoing damage multiplier for [param definition] under its owner's nation:
## melee roles (infantry/cavalry/support) use melee_damage_multiplier, ranged
## roles use ranged_damage_multiplier; other roles stay neutral.
func get_nation_unit_damage_multiplier(player_id: int, definition: UnitDefinition) -> float:
	if definition == null:
		return 1.0
	var modifiers: Dictionary = get_nation_modifiers(player_id)
	match _unit_damage_role(definition):
		&"ranged":
			return float(modifiers["ranged_damage_multiplier"])
		&"melee":
			return float(modifiers["melee_damage_multiplier"])
	return 1.0


func get_nation_unit_speed_multiplier(player_id: int, definition: UnitDefinition) -> float:
	if definition == null:
		return 1.0
	var modifiers: Dictionary = get_nation_modifiers(player_id)
	var multiplier: float = float(modifiers["unit_speed_multiplier"])
	if definition.role == &"cavalry":
		multiplier *= float(modifiers["cavalry_speed_multiplier"])
	return multiplier


func get_nation_gather_multiplier(player_id: int, gathered_kind: StringName) -> float:
	var definition: NationDefinition = get_player_nation(player_id) if _nations_active else null
	if definition == null:
		return 1.0
	# Food-yield nodes report raw kinds (berry/sheep/deer/boar/fish); normalize
	# them (plus "meat") to the food axis so food_gather_multiplier applies.
	var normalized: StringName = StringName(HarvestState.get_deposit_kind(gathered_kind))
	if gathered_kind == &"meat":
		normalized = &"food"
	return definition.get_gather_multiplier(normalized)


func get_nation_gold_income_multiplier(player_id: int) -> float:
	return float(get_nation_modifiers(player_id)["gold_income_multiplier"])


func get_nation_food_income_multiplier(player_id: int) -> float:
	return float(get_nation_modifiers(player_id)["food_income_multiplier"])


func get_nation_research_speed_multiplier(player_id: int) -> float:
	return float(get_nation_modifiers(player_id)["research_speed_multiplier"])


func get_nation_building_hp_multiplier(player_id: int) -> float:
	return float(get_nation_modifiers(player_id)["building_hp_multiplier"])


func _is_assignable_nation(definition: NationDefinition) -> bool:
	return definition != null and definition.validate().is_empty()


func _ensure_player_nations() -> void:
	for player_id: int in _active_player_ids:
		if _is_assignable_nation(_player_nations.get(player_id) as NationDefinition):
			continue
		var default_id: StringName = (
			NationRegistry.get_default_player_nation_id()
			if player_id == PLAYER_ID
			else NationRegistry.get_default_enemy_nation_id()
		)
		_player_nations[player_id] = NationRegistry.get_nation_definition(default_id)


func _player_owns_nation(player_id: int, nation: NationDefinition) -> bool:
	if nation == null or not is_active_player(player_id):
		return false
	return get_player_nation_id(player_id) == nation.nation_id


## &"nation_locked" when [param item_id] is another nation's unique content,
## &"" when shared or owned by [param player_id]'s nation.
func _nation_lock_reason(player_id: int, item_id: StringName) -> StringName:
	var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(item_id)
	if owner_nation == null or _player_owns_nation(player_id, owner_nation):
		return &""
	return &"nation_locked"


func _unit_damage_role(definition: UnitDefinition) -> StringName:
	if definition == null:
		return &""
	match definition.role:
		&"ranged":
			return &"ranged"
		&"infantry", &"cavalry", &"support":
			return &"melee"
		&"naval":
			return &"ranged" if definition.attack_range > 3.0 else &"melee"
	return &""


## Tech/age-resolved unit stats with nation max-health and speed modifiers
## folded in (nation damage applies when the unit deals damage).
func _resolve_unit_stats_for(player_id: int, definition: UnitDefinition) -> Dictionary:
	var stats: Dictionary = SkirmishTechBonuses.resolve_unit_stats(definition, get_effects(player_id))
	if definition == null:
		return stats
	var modifiers: Dictionary = get_nation_modifiers(player_id)
	stats["max_health"] = maxf(
		float(stats.get("max_health", 0.0)) * float(modifiers["unit_hp_multiplier"]),
		SkirmishTechBonuses.MIN_HEALTH
	)
	stats["move_speed"] = float(stats.get("move_speed", 0.0)) * get_nation_unit_speed_multiplier(player_id, definition)
	return stats


## Tech/age-resolved building stats with the nation building_hp_multiplier folded in.
func _resolve_building_stats_for(player_id: int, definition: BuildingDefinition) -> Dictionary:
	var stats: Dictionary = SkirmishTechBonuses.resolve_building_stats(definition, get_effects(player_id))
	if definition == null:
		return stats
	stats["max_health"] = maxf(
		float(stats.get("max_health", 0.0)) * get_nation_building_hp_multiplier(player_id),
		SkirmishTechBonuses.MIN_HEALTH
	)
	return stats


func _spawn_resource_layout() -> void:
	var layout: Array[Dictionary] = []
	var definition: MapDefinition = get_map_definition()
	if definition != null:
		layout = MapGenerator.build_resource_layout(definition)
	if layout.is_empty():
		layout = NODE_LAYOUT
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		var raw_pos: Vector2 = entry["pos"] as Vector2
		var adjusted: Vector2 = _animal_spawn_position(kind, raw_pos)
		if not is_finite(adjusted.x) or not is_finite(adjusted.y):
			continue
		_spawn_resource_node(
			kind,
			int(entry["amount"]),
			adjusted,
			entry.get("variant", &"") as StringName
		)


## Deterministic spawn position for sheep/deer/boar: keeps [param map_position]
## when it is already dry land at least ANIMAL_SPAWN_CLEARANCE from every
## active player's spawn, else searches nearby rings for a valid spot. Returns
## Vector2(INF, INF) when no valid spot exists (the node is skipped).
func _animal_spawn_position(kind: StringName, map_position: Vector2) -> Vector2:
	# Legacy worlds (heroes disabled) keep the authored animal layout untouched;
	# hero worlds push sheep/wild animals clear of spawn + hero spawn so the
	# third-person strike never auto-targets an animal at match start.
	if not WILD_ANIMAL_KINDS.has(kind) or _map == null or not is_heroes_enabled():
		return map_position
	var anchors: Array[Vector2] = []
	for player_id: int in _active_player_ids:
		var spawn: Vector3 = _spawn_position_for_player(player_id)
		anchors.append(Vector2(spawn.x, spawn.z))
		var hero_spot: Vector3 = spawn + HERO_SPAWN_OFFSET
		anchors.append(Vector2(hero_spot.x, hero_spot.z))
	if anchors.is_empty() or _animal_spot_ok(map_position, anchors):
		return map_position
	for ring: float in ANIMAL_SEARCH_RADII:
		var steps: int = 1 if ring <= 0.0 else ANIMAL_SEARCH_ANGLES
		for step: int in range(steps):
			var angle: float = TAU * float(step) / float(ANIMAL_SEARCH_ANGLES)
			var candidate: Vector2 = map_position + Vector2(cos(angle), sin(angle)) * ring
			if _animal_spot_ok(candidate, anchors):
				return candidate
	return Vector2(INF, INF)


func _animal_spot_ok(candidate: Vector2, anchors: Array[Vector2]) -> bool:
	if not is_finite(candidate.x) or not is_finite(candidate.y):
		return false
	var bounds: Rect2 = get_bounds()
	var inset: float = RESOURCE_BOUNDS_INSET + 0.4
	if (
		bounds.size.x <= 0.0
		or candidate.x < bounds.position.x + inset or candidate.x > bounds.end.x - inset
		or candidate.y < bounds.position.y + inset or candidate.y > bounds.end.y - inset
	):
		return false
	for anchor: Vector2 in anchors:
		if candidate.distance_to(anchor) < ANIMAL_SPAWN_CLEARANCE:
			return false
	if not _is_resource_position_dry(candidate.x, candidate.y):
		return false
	if is_water_position(candidate.x, candidate.y, 0.1):
		return false
	for entity: Node3D in _entities.values():
		if entity is ResourceNodeEntity and is_instance_valid(entity):
			var node: ResourceNodeEntity = entity as ResourceNodeEntity
			if Vector2(node.global_position.x, node.global_position.z).distance_to(candidate) < ANIMAL_NODE_CLEARANCE:
				return false
	return true


func _spawn_starting_force(player_id: int, base_position: Vector3) -> void:
	_spawn_building(player_id, &"building.town_center", base_position, true)
	for index: int in range(STARTING_WORKERS):
		var side: float = 1.0 if index % 2 == 0 else -1.0
		# 4.8 m Town Center footprint: start workers just outside the plinth.
		var worker_pos: Vector3 = base_position + Vector3(3.4, 0.0, 1.9 * side)
		_spawn_unit(player_id, &"unit.worker", worker_pos)
	for index: int in range(STARTING_MILITIA):
		var militia_pos: Vector3 = base_position + Vector3(3.8, 0.0, -1.2 + 1.2 * float(index))
		_spawn_unit(player_id, &"unit.militia", militia_pos)


func _register_entity(entity: Node3D, entity_id: int) -> void:
	_entities[entity_id] = entity
	add_child(entity)
	entity_spawned.emit(entity)


func _spawn_resource_node(
	kind: StringName,
	amount: int,
	map_position: Vector2,
	variant: StringName = &""
) -> ResourceNodeEntity:
	var node := ResourceNodeEntity.new()
	var node_id: int = _next_entity_id
	_next_entity_id += 1
	node.setup(node_id, kind, amount, variant)
	var safe_spot: Vector3 = _clamp_to_bounds(
		Vector3(map_position.x, 0.0, map_position.y), RESOURCE_BOUNDS_INSET
	)
	var node_y: float = get_water_level() if kind == &"fish" else _ground_height_at(safe_spot.x, safe_spot.z)
	node.position = Vector3(safe_spot.x, node_y, safe_spot.z)
	node.set_home_position(node.position)
	_register_entity(node, node_id)
	return node


## Ground anchor for a building footprint: highest of 9 footprint samples (centre,
## 4 corners, 4 edge midpoints). The Foundation skirt (1.0 m) covers the rest.
func _building_anchor_y(definition: BuildingDefinition, position: Vector3) -> float:
	var map_definition: MapDefinition = get_map_definition()
	if definition == null or map_definition == null:
		return _ground_height_at(position.x, position.z)
	return BuildingGrounding.sample_anchor_y(map_definition, position, definition.footprint)


func _spawn_building(
	player_id: int,
	building_id: StringName,
	position: Vector3,
	constructed: bool
) -> BuildingEntity:
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null or not is_finite(position.x) or not is_finite(position.z):
		return null
	var building := BuildingEntity.new()
	var building_entity_id: int = _next_entity_id
	_next_entity_id += 1
	var stats: Dictionary = _resolve_building_stats_for(player_id, definition)
	building.setup(building_entity_id, definition, player_id, constructed, stats)
	building.position = Vector3(position.x, _building_anchor_y(definition, position), position.z)
	if definition.is_field():
		building.ensure_field_state(constructed)
		building.apply_field_visual(building.get_field_state().get_state())
	building.get_state().died.connect(_on_building_died.bind(building))
	_register_entity(building, building_entity_id)
	return building


func _spawn_unit(player_id: int, unit_id: StringName, position: Vector3) -> SkirmishUnitEntity:
	return _spawn_unit_with_definition(player_id, get_unit_definition(unit_id), position)


## Spawns one unit from an explicit definition (registry units and adapted
## nation heroes share this path so movement/combat/visibility stay identical).
func _spawn_unit_with_definition(
	player_id: int, definition: UnitDefinition, position: Vector3
) -> SkirmishUnitEntity:
	if definition == null or not is_finite(position.x) or not is_finite(position.z):
		return null
	var unit := SkirmishUnitEntity.new()
	var unit_entity_id: int = _next_entity_id
	_next_entity_id += 1
	var effects: Dictionary = get_effects(player_id)
	var stats: Dictionary = _resolve_unit_stats_for(player_id, definition)
	unit.setup(unit_entity_id, definition, player_id, stats)
	unit.set_economy_multipliers(
		SkirmishTechBonuses.get_multiplier(effects, "gather_rate_multiplier"),
		SkirmishTechBonuses.get_multiplier(effects, "build_speed_multiplier")
	)
	var spawn_spot: Vector3 = _clamp_to_bounds(position, MOVE_BOUNDS_INSET)
	var spawn_y: float = get_water_level() if definition.is_naval() else _ground_height_at(spawn_spot.x, spawn_spot.z)
	unit.position = Vector3(spawn_spot.x, spawn_y, spawn_spot.z)
	unit.set_movement_blocker(
		Callable(self, "is_position_blocked_for_unit").bind(UNIT_BODY_RADIUS, definition.movement_domain)
	)
	unit.get_state().died.connect(_on_unit_died.bind(unit))
	_register_entity(unit, unit_entity_id)
	return unit


## Spawns the nation hero for [param player_id] at [param base_position].
## Heroes are zero-population units flagged with `is_hero` metadata so world
## queries can identify them; the hero is validated through the same combat,
## fog and damage pipeline as every other unit.
func _spawn_nation_hero(player_id: int, base_position: Vector3) -> SkirmishUnitEntity:
	var hero_definition: HeroDefinition = get_player_hero_definition(player_id)
	if hero_definition == null:
		return null
	var unit_definition: UnitDefinition = _hero_unit_definitions.get(hero_definition.hero_id) as UnitDefinition
	if unit_definition == null:
		unit_definition = SkirmishHeroRules.build_unit_definition(hero_definition)
		if unit_definition == null:
			return null
		_hero_unit_definitions[hero_definition.hero_id] = unit_definition
	var unit: SkirmishUnitEntity = _spawn_unit_with_definition(
		player_id, unit_definition, base_position + HERO_SPAWN_OFFSET
	)
	if unit == null:
		return null
	unit.set_meta(&"is_hero", true)
	unit.set_meta(&"hero_id", hero_definition.hero_id)
	hero_spawned.emit(player_id, unit)
	return unit


func _ground_height_at(x: float, z: float) -> float:
	if _map == null:
		return 0.0
	return _map.get_ground_height(Vector3(x, 0.0, z))


# --- Water / forest helpers -------------------------------------------------

## Authored [MapDefinition] backing the current map, or null when unavailable.
func get_map_definition() -> MapDefinition:
	if _map == null:
		return null
	return _map.get_definition()


func has_water() -> bool:
	if _map != null and _map.has_method("has_water"):
		return bool(_map.call("has_water"))
	var definition: MapDefinition = get_map_definition()
	return definition != null and definition.has_water()


## True when (x, z) is any gameplay water (lake or river, fords excluded).
## Positive [param margin] shrinks usable water.
func is_water_position(x: float, z: float, margin: float = 0.0) -> bool:
	var definition: MapDefinition = get_map_definition()
	if definition == null:
		return false
	return TerrainShape.is_water(definition, x, z, margin)


## True when (x, z) is navigable ship water (lake only).
func is_naval_water_position(x: float, z: float, margin: float = 0.0) -> bool:
	var definition: MapDefinition = get_map_definition()
	if definition == null:
		return false
	return TerrainShape.is_naval_water(definition, x, z, margin)


func get_water_level() -> float:
	if _map != null and _map.has_method("get_water_surface_y"):
		return float(_map.call("get_water_surface_y"))
	var definition: MapDefinition = get_map_definition()
	if definition != null and definition.has_water():
		return definition.water_level
	return 0.0


## Bounding rect of the lake (empty when the map has no lake).
func get_water_bounds() -> Rect2:
	var definition: MapDefinition = get_map_definition()
	if definition == null or definition.water_radius <= 0.0:
		return Rect2()
	var r: float = definition.water_radius * 1.12
	return Rect2(definition.water_center - Vector2(r, r), Vector2(r, r) * 2.0)


## Forest zones of the current map: `[{center, radius, theme, species}]`.
func get_forest_zones() -> Array[Dictionary]:
	var definition: MapDefinition = get_map_definition()
	if definition == null:
		return []
	return MapGenerator.get_forest_zones(definition)


func get_tree_nodes() -> Array[ResourceNodeEntity]:
	var result: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in get_resource_nodes():
		if node.resource_kind == &"tree":
			result.append(node)
	return result


## Variant of the most recently felled tree (presentation convenience).
func get_last_felled_variant() -> StringName:
	return _last_felled_variant


func _emit_resources_changed(player_id: int) -> void:
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null:
		return
	var snapshot: Dictionary = inventory.get_extended_snapshot()
	resources_changed.emit(player_id, int(snapshot["wood"]), int(snapshot["stone"]), int(snapshot["gold"]))
	_last_food[player_id] = int(snapshot["food"])
	food_changed.emit(player_id, int(snapshot["food"]))
	_last_iron[player_id] = int(snapshot["iron"])
	iron_changed.emit(player_id, int(snapshot["iron"]))
	_last_mana[player_id] = int(snapshot["mana"])
	mana_changed.emit(player_id, int(snapshot["mana"]))


func _on_inventory_changed(wood: int, stone: int, gold: int, player_id: int) -> void:
	resources_changed.emit(player_id, wood, stone, gold)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null:
		return
	var food_total: int = inventory.get_amount(ResourceInventory.FOOD)
	if food_total != int(_last_food.get(player_id, -1)):
		_last_food[player_id] = food_total
		food_changed.emit(player_id, food_total)
	var iron_total: int = inventory.get_amount(ResourceInventory.IRON)
	if iron_total != int(_last_iron.get(player_id, -1)):
		_last_iron[player_id] = iron_total
		iron_changed.emit(player_id, iron_total)
	var mana_total: int = inventory.get_amount(ResourceInventory.MANA)
	if mana_total != int(_last_mana.get(player_id, -1)):
		_last_mana[player_id] = mana_total
		mana_changed.emit(player_id, mana_total)


func _emit_population_changed(player_id: int) -> void:
	if not _economies.has(player_id):
		return
	var population: Dictionary = get_population(player_id)
	population_changed.emit(player_id, int(population["used"]), int(population["cap"]))


func _emit_feedback(player_id: int, message: String, is_error: bool) -> void:
	feedback.emit(player_id, message, is_error)


# --- Priest conversion (authoritative state in _conversion_service) ----------

func get_conversion_service() -> ConversionService:
	return _conversion_service


## Requests a conversion of [param target_entity_id] by [param player_id]'s
## [param priest_entity_id]. Emits mapped failure feedback and returns ok.
func request_convert_unit(player_id: int, priest_entity_id: int, target_entity_id: int) -> bool:
	if not _is_match_live() or _conversion_service == null:
		return false
	# ConversionService only knows self-vs-other; reject allied targets at the
	# same validation stage so same-team units can never be converted while
	# earlier priest/ownership/cooldown failure reasons stay identical.
	var target_unit: SkirmishUnitEntity = get_unit_by_id(target_entity_id)
	var priest_unit: SkirmishUnitEntity = get_unit_by_id(priest_entity_id)
	if (
		target_unit != null and target_unit.is_alive()
		and target_unit.owner_player_id > 0 and target_unit.owner_player_id != player_id
		and not is_hostile(player_id, target_unit.owner_player_id)
		and priest_unit != null and priest_unit.is_alive()
		and priest_unit.owner_player_id == player_id
		and priest_unit.definition != null and priest_unit.definition.can_convert
		and not is_priest_channeling(priest_entity_id)
		and get_priest_cooldown_remaining(priest_entity_id) <= 0.0
	):
		_emit_feedback(
			player_id,
			_conversion_failure_message(ConversionRules.REASON_TARGET_NOT_ENEMY),
			true
		)
		return false
	var result: Dictionary = _conversion_service.request_convert(
		player_id, priest_entity_id, target_entity_id
	)
	if bool(result.get("ok", false)):
		_clear_auto_attack(priest_entity_id)
		_clear_auto_attack(target_entity_id)
		return true
	var reason: StringName = result.get("reason", &"") as StringName
	_emit_feedback(player_id, _conversion_failure_message(reason), true)
	return false


func is_priest_channeling(entity_id: int) -> bool:
	return _conversion_service != null and _conversion_service.is_channeling(entity_id)


func get_priest_conversion_progress(entity_id: int) -> float:
	if _conversion_service == null:
		return 0.0
	return _conversion_service.get_channel_progress(entity_id)


func get_priest_cooldown_remaining(entity_id: int) -> float:
	if _conversion_service == null:
		return 0.0
	return _conversion_service.get_cooldown_remaining(entity_id)


## Empty, or {remaining_seconds, total_seconds, converted_player_id, original_player_id}.
func get_unit_conversion_status(entity_id: int) -> Dictionary:
	if _conversion_service == null:
		return {}
	var active: Dictionary = _conversion_service.get_active_conversion(entity_id)
	if active.is_empty():
		return {}
	return {
		"remaining_seconds": float(active.get("remaining_seconds", 0.0)),
		"total_seconds": float(active.get("total_seconds", 0.0)),
		"converted_player_id": int(active.get("converted_player_id", 0)),
		"original_player_id": int(active.get("original_player_id", 0)),
	}


func get_converted_unit_ids(player_id: int) -> Array[int]:
	if _conversion_service == null:
		var empty: Array[int] = []
		return empty
	return _conversion_service.get_converted_unit_ids(player_id)


## Stops every order of [param unit_entity_id] when its channel starts.
func stop_unit_orders_for_conversion(unit_entity_id: int) -> void:
	var unit: SkirmishUnitEntity = get_unit_by_id(unit_entity_id)
	if unit == null:
		return
	_clear_auto_attack(unit_entity_id)
	_blocked_attack_time.erase(unit_entity_id)
	_drop_carried_sheep(unit)
	unit.order_stop()


## Any explicit world order breaks a channeling Priest's conversion.
func _cancel_conversion_for_order(unit: SkirmishUnitEntity) -> void:
	if _conversion_service != null and unit != null:
		_conversion_service.cancel_for_priest(unit.entity_id, ConversionRules.REASON_ORDER_CHANGED)


func _unit_display_name(entity_id: int) -> String:
	var unit: SkirmishUnitEntity = get_unit_by_id(entity_id)
	if unit != null:
		return unit.get_display_name()
	return "unit"


# --- Technology and age event handlers --------------------------------------

func _on_research_started(player_id: int, tech_id: StringName) -> void:
	research_started.emit(player_id, tech_id)
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition != null:
		_emit_feedback(player_id, "Researching %s." % definition.display_name, false)


func _on_research_completed(player_id: int, tech_id: StringName) -> void:
	refresh_player_effects(player_id)
	research_completed.emit(player_id, tech_id)
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition != null:
		_emit_feedback(player_id, "%s research complete." % definition.display_name, false)


func _on_age_advance_started(player_id: int, target_age_id: StringName) -> void:
	age_advance_started.emit(player_id, target_age_id)
	var target: AgeDefinition = SkirmishContentRegistry.get_age_definition(target_age_id)
	if target != null:
		_emit_feedback(player_id, "Advancing to %s." % target.display_name, false)


func _on_age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName) -> void:
	refresh_player_effects(player_id)
	age_advanced.emit(player_id, previous_age_id, new_age_id)
	var new_age: AgeDefinition = SkirmishContentRegistry.get_age_definition(new_age_id)
	if new_age != null:
		_emit_feedback(player_id, "%s reached!" % new_age.display_name, false)
	_emit_population_changed(player_id)


## Recomputes combined tech x age effects for [param player_id] and applies them
## to existing units and buildings (health ratio preserved; buildings are never
## killed or revived). Gather/build multipliers stack with worker
## specializations inside the entities.
func refresh_player_effects(player_id: int) -> void:
	var effects: Dictionary = get_effects(player_id)
	var gather_multiplier: float = SkirmishTechBonuses.get_multiplier(effects, "gather_rate_multiplier")
	var build_multiplier: float = SkirmishTechBonuses.get_multiplier(effects, "build_speed_multiplier")
	for entity: Node3D in _entities.values():
		if entity is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
			if unit.owner_player_id != player_id or not unit.is_alive() or unit.definition == null:
				continue
			unit.apply_resolved_stats(_resolve_unit_stats_for(player_id, unit.definition))
			unit.set_economy_multipliers(gather_multiplier, build_multiplier)
		elif entity is BuildingEntity:
			var building: BuildingEntity = entity as BuildingEntity
			if building.owner_player_id != player_id or not building.is_alive() or building.definition == null:
				continue
			building.apply_resolved_stats(_resolve_building_stats_for(player_id, building.definition))


# --- Getters ----------------------------------------------------------------

## Returns the per-player wallet map: { player_id: ResourceInventory }.
func get_economy() -> Dictionary:
	return _economies


func get_bounds() -> Rect2:
	return _map.get_playable_bounds() if _map != null else Rect2()


func get_units(player_id: int) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for entity: Node3D in _entities.values():
		if entity is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
			if unit.owner_player_id == player_id and unit.is_alive():
				result.append(unit)
	return result


func get_buildings(player_id: int) -> Array[BuildingEntity]:
	var result: Array[BuildingEntity] = []
	for entity: Node3D in _entities.values():
		if entity is BuildingEntity:
			var building: BuildingEntity = entity as BuildingEntity
			if building.owner_player_id == player_id and building.is_alive():
				result.append(building)
	return result


func get_resource_nodes() -> Array[ResourceNodeEntity]:
	var result: Array[ResourceNodeEntity] = []
	for entity: Node3D in _entities.values():
		if entity is ResourceNodeEntity:
			var node: ResourceNodeEntity = entity as ResourceNodeEntity
			# Carried sheep travel on a worker's shoulders, not as world nodes.
			if node.is_alive() and not node.is_carried():
				result.append(node)
	return result


# --- Livestock ownership & carrying (server authoritative) ------------------

## Owning player id of a sheep entity (0 = wild/neutral or not a sheep).
func get_livestock_owner(sheep_entity_id: int) -> int:
	var node: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	if node == null or node.resource_kind != &"sheep":
		return 0
	return node.get_owner_player_id()


## Entity ids of every sheep currently owned by [param player_id].
func get_owned_sheep_ids(player_id: int) -> Array[int]:
	var result: Array[int] = []
	for entity: Node3D in _entities.values():
		if not (entity is ResourceNodeEntity):
			continue
		var node: ResourceNodeEntity = entity as ResourceNodeEntity
		if not is_instance_valid(node) or node.resource_kind != &"sheep":
			continue
		if node.get_owner_player_id() == player_id:
			result.append(node.entity_id)
	result.sort()
	return result


## True while a live sheep is being carried by a worker.
func is_sheep_carried(sheep_entity_id: int) -> bool:
	var node: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	return node != null and node.is_carried()


## Entity id of the worker carrying [param sheep_entity_id] (0 when not carried).
func get_carrying_worker_id(sheep_entity_id: int) -> int:
	var node: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	return node.get_carrier_entity_id() if node != null else 0


func get_selectables() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for entity: Node3D in _entities.values():
		if is_instance_valid(entity) and bool(entity.call("is_selectable")):
			result.append(entity)
	return result


func get_entity_by_id(id: int) -> Node3D:
	var entity: Node3D = _entities.get(id) as Node3D
	if entity != null and is_instance_valid(entity):
		return entity
	return null


func get_resource_node_by_id(id: int) -> ResourceNodeEntity:
	return get_entity_by_id(id) as ResourceNodeEntity


func get_building_by_id(id: int) -> BuildingEntity:
	return get_entity_by_id(id) as BuildingEntity


func get_unit_by_id(id: int) -> SkirmishUnitEntity:
	return get_entity_by_id(id) as SkirmishUnitEntity


func get_unit_definition(unit_id: StringName) -> UnitDefinition:
	return _unit_definitions.get(unit_id) as UnitDefinition


func get_building_definition(building_id: StringName) -> BuildingDefinition:
	return _building_definitions.get(building_id) as BuildingDefinition


## Prerequisite building ids for [param building_id] in authored order.
func get_building_prerequisites(building_id: StringName) -> Array[StringName]:
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return []
	return definition.get_prerequisites()


## Prerequisites of [param building_id] not yet completed by [param player_id]
## (own, alive, constructed buildings only; order preserved from the definition).
func get_missing_prerequisites(player_id: int, building_id: StringName) -> Array[StringName]:
	var missing: Array[StringName] = []
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return missing
	var completed: Dictionary = {}
	for completed_id: StringName in _completed_building_ids(player_id):
		completed[completed_id] = true
	for prerequisite_id: StringName in definition.prerequisite_buildings:
		if not completed.has(prerequisite_id):
			missing.append(prerequisite_id)
	return missing


func has_building_prerequisites(player_id: int, building_id: StringName) -> bool:
	return get_missing_prerequisites(player_id, building_id).is_empty()


## Short unique role sentence for tooltips/selection (empty when unknown).
func get_building_role_summary(building_id: StringName) -> String:
	var definition: BuildingDefinition = get_building_definition(building_id)
	return definition.role_summary if definition != null else ""


## Side-effect-free construction gate. Reason precedence: match_over,
## unknown_building, not_buildable, nation_locked/age_locked, missing_prerequisite,
## not_enough_resources (only when include_cost). No position/terrain/worker checks.
func can_build_building(player_id: int, building_id: StringName, include_cost: bool = true) -> Dictionary:
	var missing: Array[StringName] = []
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over", "missing_prerequisites": missing}
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_building", "missing_prerequisites": missing}
	if not definition.buildable:
		return {"ok": false, "reason": &"not_buildable", "missing_prerequisites": missing}
	if not is_building_unlocked(player_id, building_id):
		var lock_reason: StringName = _nation_lock_reason(player_id, building_id)
		return {
			"ok": false,
			"reason": lock_reason if lock_reason != &"" else &"age_locked",
			"missing_prerequisites": missing,
		}
	missing = get_missing_prerequisites(player_id, building_id)
	if not missing.is_empty():
		return {"ok": false, "reason": &"missing_prerequisite", "missing_prerequisites": missing}
	if include_cost:
		var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if inventory == null or not inventory.can_afford_cost(definition.get_cost()):
			return {"ok": false, "reason": &"not_enough_resources", "missing_prerequisites": missing}
	return {"ok": true, "reason": &"ok", "missing_prerequisites": missing}


## Buildable building ids in deterministic authored order (never upgrade-only).
func get_buildable_building_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for building_id: StringName in _building_definitions.keys():
		var definition: BuildingDefinition = _building_definitions[building_id] as BuildingDefinition
		if definition != null and definition.buildable:
			ids.append(building_id)
	return ids


## Buildable building ids offered to [param player_id]'s build menu: every
## shared buildable structure plus that player's own nation-unique building
## (age gating stays with [method is_building_unlocked]/[method can_place_building]).
func get_buildable_building_ids_for_player(player_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not is_active_player(player_id):
		return ids
	for building_id: StringName in get_buildable_building_ids():
		var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(building_id)
		if owner_nation == null or _player_owns_nation(player_id, owner_nation):
			ids.append(building_id)
	return ids


## Unit ids [param trainer_building_id] can currently train for [param player_id]
## (age-unlocked shared units plus own nation-unique units only).
func get_trainable_unit_ids_for_player(player_id: int, trainer_building_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not is_active_player(player_id):
		return ids
	var definition: BuildingDefinition = get_building_definition(trainer_building_id)
	if definition == null:
		return ids
	for unit_id: StringName in definition.trains:
		if is_unit_unlocked(player_id, unit_id):
			ids.append(unit_id)
	return ids


## Next-tier definition for an existing building, or null when it has none.
func get_upgrade_target_definition(building_entity_id: int) -> BuildingDefinition:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or building.definition == null:
		return null
	var target_id: StringName = building.definition.upgrades_to
	if target_id == &"":
		return null
	return get_building_definition(target_id)


## Target cost for the next upgrade tier; zeros when there is no upgrade.
func get_upgrade_cost(building_entity_id: int) -> Dictionary:
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id)
	if target == null:
		return {"wood": 0, "stone": 0, "gold": 0}
	return target.get_cost()


## Upgrade duration (target build time); 0.0 when there is no upgrade.
## Flat passive gold income per second authored on [param building_id] (0.0 for
## unknown buildings or structures without income).
func get_building_income_gold_per_second(building_id: StringName) -> float:
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return 0.0
	return definition.income_gold_per_second


## Flat passive food income per second authored on [param building_id] (0.0 for
## unknown buildings or structures without food income).
func get_building_income_food_per_second(building_id: StringName) -> float:
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return 0.0
	return definition.income_food_per_second


## Unit ids [param building_entity_id]'s owner may currently train there,
## filtered by the owner's unlocked age content (definition order).
func get_units_for_building(building_entity_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if (
		building == null or building.definition == null
		or not building.is_alive() or not building.is_constructed()
	):
		return ids
	for unit_id: StringName in building.definition.trains:
		if is_unit_unlocked(building.owner_player_id, unit_id):
			ids.append(unit_id)
	return ids


func get_upgrade_time(building_entity_id: int) -> float:
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id)
	if target == null:
		return 0.0
	return target.build_time_seconds


func get_worker_specialization_definition(spec_id: StringName) -> WorkerSpecializationDefinition:
	return _worker_specializations.get(spec_id) as WorkerSpecializationDefinition


func get_worker_specialization_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for spec_id: StringName in _worker_specializations.keys():
		ids.append(spec_id)
	return ids


## Returns the live specialization registry: { specialization_id: definition }.
func get_worker_specializations() -> Dictionary:
	return _worker_specializations


func get_player_resources(player_id: int) -> Dictionary:
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null:
		return {"wood": 0, "stone": 0, "gold": 0, "food": 0}
	_flush_income(player_id)
	return inventory.get_snapshot()


## Extended 6-key wallet view (wood, stone, gold, food, iron, mana).
## get_player_resources keeps its legacy 4-key shape for existing callers/tests.
func get_player_extended_resources(player_id: int) -> Dictionary:
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null:
		return {"wood": 0, "stone": 0, "gold": 0, "food": 0, "iron": 0, "mana": 0}
	_flush_income(player_id)
	return inventory.get_extended_snapshot()


func get_player_iron(player_id: int) -> int:
	return int(get_player_extended_resources(player_id).get("iron", 0))


func get_player_mana(player_id: int) -> int:
	return int(get_player_extended_resources(player_id).get("mana", 0))


## 6-layer economy snapshot: resources (6 kinds), population (used/cap) and
## income (gold_per_second includes the owner's Trader specialization; food is
## the sum of constructed buildings' income_food_per_second).
func get_economy_layers(player_id: int) -> Dictionary:
	var resources: Dictionary = get_player_extended_resources(player_id)
	var population: Dictionary = get_population(player_id)
	return {
		"resources": resources,
		"population": {"used": int(population["used"]), "cap": int(population["cap"])},
		"income": {
			"gold_per_second": get_player_gold_income_per_second(player_id),
			"food_per_second": get_player_food_income_per_second(player_id),
			"trade_gold_per_second": get_player_trade_gold_per_second(player_id),
		},
	}


## Effective passive food income per second for [param player_id]: sum of
## income_food_per_second over owned constructed, alive buildings.
func get_player_food_income_per_second(player_id: int) -> float:
	var rate: float = 0.0
	for building: BuildingEntity in get_buildings(player_id):
		if building.is_constructed() and building.definition != null:
			rate += building.definition.income_food_per_second
	return rate * get_nation_food_income_multiplier(player_id)


## Effective passive gold income per second for [param player_id], including the
## highest owned Trader worker specialization multiplier (non-stacking).
func get_player_gold_income_per_second(player_id: int) -> float:
	var base_rate: float = 0.0
	for building: BuildingEntity in get_buildings(player_id):
		if building.is_constructed() and building.definition != null:
			base_rate += building.definition.income_gold_per_second
	if base_rate <= 0.0:
		return 0.0
	return SkirmishTechBonuses.apply_gold_income_multiplier(
		base_rate, _get_player_gold_income_multiplier(player_id)
	)


## Effective passive trade gold per second for [param player_id]: sum of
## trade_gold_per_second over living owned units, scaled by the same gold-income
## multiplier chain as building gold income (1.0 by default).
func get_player_trade_gold_per_second(player_id: int) -> float:
	var base_rate: float = 0.0
	for unit: SkirmishUnitEntity in get_units(player_id):
		base_rate += get_unit_trade_gold_per_second(unit.definition)
	if base_rate <= 0.0:
		return 0.0
	return SkirmishTechBonuses.apply_gold_income_multiplier(
		base_rate, _get_player_gold_income_multiplier(player_id)
	)


## Sanitized passive trade gold per second for a single unit definition.
func get_unit_trade_gold_per_second(definition: UnitDefinition) -> float:
	if definition == null or not is_finite(definition.trade_gold_per_second):
		return 0.0
	return maxf(definition.trade_gold_per_second, 0.0)


func _get_player_gold_income_multiplier(player_id: int) -> float:
	var best: float = 1.0
	for unit: SkirmishUnitEntity in get_units(player_id):
		var definition: WorkerSpecializationDefinition = unit.get_specialization_definition()
		if definition == null:
			continue
		best = maxf(best, SkirmishTechBonuses.get_gold_income_multiplier(definition))
	return best * get_nation_gold_income_multiplier(player_id)


func get_population(player_id: int) -> Dictionary:
	var used: int = 0
	for unit: SkirmishUnitEntity in get_units(player_id):
		if unit.definition != null:
			used += unit.definition.population_cost
	var cap: int = 0
	for building: BuildingEntity in get_buildings(player_id):
		if building.is_constructed() and building.definition != null:
			cap += building.definition.population_bonus
	if _age_service != null:
		cap += _age_service.get_population_bonus(player_id)
	return {"used": used, "cap": cap}


# --- Age and technology getters ---------------------------------------------

func get_age_service() -> AgeService:
	return _age_service


func get_technology_service() -> TechnologyService:
	return _technology_service


func get_technology_definition(tech_id: StringName) -> TechnologyDefinition:
	return _technology_definitions.get(tech_id) as TechnologyDefinition


## All authored technology ids in deterministic registry order.
func get_technology_ids() -> Array[StringName]:
	return SkirmishContentRegistry.get_technology_ids()


## Technologies hosted by [param building_id], sorted by unlocking age order,
## then tier, then id. Unknown/empty building ids yield an empty list.
func get_technologies_for_building(building_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if String(building_id).strip_edges().is_empty():
		return result
	for tech_id: StringName in get_technology_ids():
		var definition: TechnologyDefinition = get_technology_definition(tech_id)
		if definition != null and definition.required_building == building_id:
			result.append(tech_id)
	result.sort_custom(func(a: StringName, b: StringName) -> bool:
		var age_a: AgeDefinition = get_unlocking_age_definition(a)
		var age_b: AgeDefinition = get_unlocking_age_definition(b)
		var order_a: int = age_a.order if age_a != null else 999999
		var order_b: int = age_b.order if age_b != null else 999999
		if order_a != order_b:
			return order_a < order_b
		var tier_a: int = int((get_technology_definition(a) as TechnologyDefinition).tier)
		var tier_b: int = int((get_technology_definition(b) as TechnologyDefinition).tier)
		if tier_a != tier_b:
			return tier_a < tier_b
		return String(a) < String(b)
	)
	return result


## Host building id of a known technology, or &"" when unknown/unhosted.
func get_technology_host_building_id(tech_id: StringName) -> StringName:
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition == null:
		return &""
	return definition.required_building


## Combined effects for [param player_id]: researched technologies multiplied
## with the current age's perks (all 10 canonical keys present).
func get_effects(player_id: int) -> Dictionary:
	var tech_effects: Dictionary = {}
	if _technology_service != null:
		tech_effects = _technology_service.get_effects(player_id)
	var age_perks: Dictionary = {}
	if _age_service != null:
		age_perks = _age_service.get_perk_effects(player_id)
	return SkirmishTechBonuses.combine_effects(tech_effects, age_perks)


func get_researched_technologies(player_id: int) -> Array[StringName]:
	if _technology_service == null:
		return []
	return _technology_service.get_researched(player_id)


func get_active_research(player_id: int) -> StringName:
	if _technology_service == null:
		return &""
	return _technology_service.get_active_research(player_id)


## Active research progress in [0.0, 1.0]; 0.0 when idle.
func get_research_progress(player_id: int) -> float:
	if _technology_service == null:
		return 0.0
	return _technology_service.get_active_progress(player_id)


## Seconds remaining on the active research; 0.0 when idle.
func get_research_remaining(player_id: int) -> float:
	if _technology_service == null:
		return 0.0
	return _technology_service.get_active_remaining(player_id)


## Technologies whose prerequisites/building are satisfied and whose age is
## unlocked, excluding already researched ones (sorted). Affordability is
## intentionally not considered; use [method can_research] for the full gate.
func get_available_research_ids(player_id: int) -> Array[StringName]:
	var available: Array[StringName] = []
	if _technology_service == null or _technology_service.get_technology_tree() == null:
		return available
	var tree: TechnologyTree = _technology_service.get_technology_tree()
	var candidates: Array[StringName] = tree.get_available_ids(
		get_researched_technologies(player_id), _completed_building_ids(player_id)
	)
	for tech_id: StringName in candidates:
		if is_technology_unlocked(player_id, tech_id):
			available.append(tech_id)
	return available


func get_current_age(player_id: int) -> StringName:
	if _age_service == null:
		return &""
	return _age_service.get_current_age(player_id)


func get_current_age_definition(player_id: int) -> AgeDefinition:
	if _age_service == null:
		return null
	return _age_service.get_current_age_definition(player_id)


func get_next_age_definition(player_id: int) -> AgeDefinition:
	if _age_service == null:
		return null
	return _age_service.get_next_age_definition(player_id)


## Host building id required to advance to [param player_id]'s next age, or &""
## at max age / when no next age exists.
func get_age_host_building_id(player_id: int) -> StringName:
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	if next_definition == null:
		return &""
	return next_definition.host_building_id


func is_advancing_age(player_id: int) -> bool:
	return _age_service != null and _age_service.is_advancing(player_id)


func get_age_advance_progress(player_id: int) -> float:
	if _age_service == null:
		return 0.0
	return _age_service.get_advance_progress(player_id)


func get_age_advance_remaining(player_id: int) -> float:
	if _age_service == null:
		return 0.0
	return _age_service.get_advance_remaining(player_id)


## Cost of advancing to the next age; zeros when already at the final age.
func get_age_advance_cost(player_id: int) -> Dictionary:
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	if next_definition == null:
		return {"wood": 0, "stone": 0, "gold": 0}
	return next_definition.get_advance_cost()


## Active age perks only (not combined with technologies; see [method get_effects]).
func get_age_perk_effects(player_id: int) -> Dictionary:
	if _age_service == null:
		return SkirmishTechBonuses.combine_effects({}, {})
	return _age_service.get_perk_effects(player_id)


func get_age_population_bonus(player_id: int) -> int:
	if _age_service == null:
		return 0
	return _age_service.get_population_bonus(player_id)


## Cumulative unlocked unit ids up to the player's current age.
func get_unlocked_unit_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "units")


## Cumulative unlocked building ids up to the player's current age.
func get_unlocked_building_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "buildings")


## Cumulative unlocked technology ids up to the player's current age.
func get_unlocked_technology_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "technologies")


func is_unit_unlocked(player_id: int, unit_id: StringName) -> bool:
	return _is_unlocked_item(player_id, unit_id, "units")


func is_building_unlocked(player_id: int, building_id: StringName) -> bool:
	return _is_unlocked_item(player_id, building_id, "buildings")


func is_technology_unlocked(player_id: int, tech_id: StringName) -> bool:
	return _is_unlocked_item(player_id, tech_id, "technologies")


## Age whose unlock list contains [param item_id], or null (for "Requires X").
func get_unlocking_age_definition(item_id: StringName) -> AgeDefinition:
	return SkirmishContentRegistry.get_unlocking_age_definition(item_id)


func _unlocked_list(player_id: int, key: String) -> Array[StringName]:
	var result: Array[StringName] = []
	if _age_service == null:
		return result
	var current_order: int = _age_service.get_current_age_order(player_id)
	var unlocked: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(current_order)
	var source: Array = unlocked.get(key, []) as Array
	for item: Variant in source:
		result.append(StringName(item))
	if key != "units" and key != "buildings":
		return result
	# Shared content is always included above; once nations are assigned, add
	# this player's own nation uniques whose unlock age order is at or below the
	# current age. Other nations' uniques are never added (_nation_lock_reason).
	if not _nations_active:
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


func _is_unlocked_item(player_id: int, item_id: StringName, key: String) -> bool:
	if String(item_id).strip_edges().is_empty():
		return false
	return _unlocked_list(player_id, key).has(item_id)


func get_production_queue(building_entity_id: int) -> Array[StringName]:
	return _production_service.get_queue(building_entity_id)


func get_production_progress(building_entity_id: int) -> float:
	return _production_service.get_progress(building_entity_id)


## Queue entry copies: `{"unit_id": StringName, "is_drill": bool}`.
func get_production_queue_entries(building_entity_id: int) -> Array[Dictionary]:
	return _production_service.get_entries(building_entity_id)


## Discounted resource cost for converting a Worker into [param unit_id].
## Unknown units return zeroed costs.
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


## Discounted drill duration for [param unit_id] without owner modifiers
## (0.0 for unknown units). Kept base for HUD display; see
## [method get_drill_time_for_player] for the duration actually enqueued.
func get_drill_time(unit_id: StringName) -> float:
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null:
		return 0.0
	return definition.train_time_seconds * DRILL_TIME_MULTIPLIER


## Drill duration for [param unit_id] including the owner's combined
## tech/age `train_time_multiplier` (the duration enqueued by
## [method request_drill_worker]).
func get_drill_time_for_player(player_id: int, unit_id: StringName) -> float:
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null:
		return 0.0
	return SkirmishTechBonuses.apply_train_time_multiplier(
		definition.train_time_seconds * DRILL_TIME_MULTIPLIER, get_effects(player_id)
	)


func is_match_over() -> bool:
	return _match_over


func get_winner_player_id() -> int:
	return _winner_player_id


func get_winner_team_id() -> int:
	return _winner_team_id


func is_player_eliminated(player_id: int) -> bool:
	return _eliminated_players.has(player_id)


func is_match_started() -> bool:
	return _match_started


# --- Player intents ---------------------------------------------------------

func _is_match_live() -> bool:
	return _match_started and not _match_over


func _collect_owned_units(player_id: int, entity_ids: Array[int]) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	if entity_ids.is_empty():
		return result
	for entity_id: int in entity_ids:
		var unit: SkirmishUnitEntity = get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive() or unit.owner_player_id != player_id:
			return []
		result.append(unit)
	return result


func _collect_owned_workers(player_id: int, entity_ids: Array[int]) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for entity_id: int in entity_ids:
		var unit: SkirmishUnitEntity = get_unit_by_id(entity_id)
		if unit != null and unit.is_alive() and unit.owner_player_id == player_id and unit.is_worker():
			result.append(unit)
	return result


func request_move(player_id: int, entity_ids: Array[int], destination: Vector3) -> bool:
	if not _is_match_live():
		return false
	if not is_finite(destination.x) or not is_finite(destination.z):
		return false
	if not get_bounds().has_point(Vector2(destination.x, destination.z)):
		_emit_feedback(player_id, "Move destination is outside the battlefield.", true)
		return false
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, entity_ids)
	if units.is_empty():
		return false
	var has_land: bool = false
	var has_naval: bool = false
	for unit: SkirmishUnitEntity in units:
		if unit.definition != null and unit.definition.is_naval():
			has_naval = true
		else:
			has_land = true
	var destination_is_water: bool = is_naval_water_position(
		destination.x, destination.z, SHIP_WATER_MARGIN
	)
	if has_naval and not has_land and not destination_is_water:
		_emit_feedback(player_id, "Ships can only move on water.", true)
		return false
	var offsets: Array[Vector3] = _formation_offsets(units.size())
	for index: int in range(units.size()):
		var unit: SkirmishUnitEntity = units[index]
		var target: Vector3 = destination + offsets[index]
		_cancel_conversion_for_order(unit)
		_clear_auto_attack(unit.entity_id)
		if unit.definition != null and unit.definition.is_naval():
			if not is_naval_water_position(target.x, target.z, SHIP_WATER_MARGIN):
				if not destination_is_water:
					# Mixed group ordered onto land: keep ships where they are.
					continue
				target = destination
			unit.order_move(_clamp_to_bounds(target, MOVE_BOUNDS_INSET))
		else:
			var land_target: Vector3 = _clamp_to_bounds(target, MOVE_BOUNDS_INSET)
			unit.order_move(land_target)
			var via: Array[Vector3] = _ford_via_points(
				Vector2(unit.global_position.x, unit.global_position.z),
				Vector2(land_target.x, land_target.z)
			)
			if not via.is_empty():
				unit.set_move_via(via)
	return true


## Dry-land route planner: returns intermediate waypoints (fords, lake ring or
## river bank points) that keep every leg on walkable land. Empty when the
## straight line is already dry or no dry route exists.
func plan_land_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if _map == null:
		return result
	var definition: MapDefinition = _map.get_definition()
	if definition == null or not definition.has_water():
		return result
	if _land_segment_is_dry(from, to):
		return result
	var cache_key: String = "%d:%d:%d:%d:%d" % [
		definition.get_instance_id(),
		roundi(from.x * 4.0), roundi(from.y * 4.0),
		roundi(to.x * 4.0), roundi(to.y * 4.0),
	]
	if _land_route_cache.has(cache_key):
		var cached: Variant = _land_route_cache[cache_key]
		if cached is Array:
			for point: Variant in (cached as Array):
				result.append(point as Vector3)
		return result
	var nodes: Array[Vector2] = [from]
	_append_land_route_candidates(definition, nodes)
	nodes.append(to)
	var node_count: int = nodes.size()
	var target_index: int = node_count - 1
	var distances: Array[float] = []
	var previous: Array[int] = []
	var visited: Array[bool] = []
	for index: int in range(node_count):
		distances.append(INF)
		previous.append(-1)
		visited.append(false)
	distances[0] = 0.0
	for _iteration: int in range(node_count):
		var current: int = -1
		var best: float = INF
		for index: int in range(node_count):
			if not visited[index] and distances[index] < best:
				best = distances[index]
				current = index
		if current == -1 or current == target_index:
			break
		visited[current] = true
		for next: int in range(node_count):
			if next == current or visited[next]:
				continue
			var candidate_distance: float = distances[current] + nodes[current].distance_to(nodes[next])
			if candidate_distance >= distances[next]:
				continue
			if not _land_segment_is_dry(nodes[current], nodes[next]):
				continue
			distances[next] = candidate_distance
			previous[next] = current
	if previous[target_index] != -1:
		var chain: Array[Vector2] = []
		var cursor: int = previous[target_index]
		var safety: int = 0
		while cursor > 0 and safety < node_count:
			safety += 1
			chain.push_front(nodes[cursor])
			cursor = previous[cursor]
		for point: Vector2 in chain:
			result.append(Vector3(point.x, 0.0, point.y))
	if _land_route_cache.size() >= LAND_ROUTE_CACHE_LIMIT:
		_land_route_cache.clear()
	_land_route_cache[cache_key] = result.duplicate()
	return result


func _append_land_route_candidates(definition: MapDefinition, nodes: Array[Vector2]) -> void:
	var bounds: Rect2 = get_bounds().grow(-0.6)
	for ford: Vector2 in definition.ford_points:
		if bounds.has_point(ford):
			nodes.append(ford)
	if definition.water_radius > 0.0:
		var radius: float = definition.water_radius + LAKE_DETOUR_MARGIN
		for index: int in range(LAKE_DETOUR_POINTS):
			var angle: float = TAU * float(index) / float(LAKE_DETOUR_POINTS)
			var point := Vector2(
				definition.water_center.x + cos(angle) * radius,
				definition.water_center.y + sin(angle) * radius
			)
			if bounds.has_point(point) and not is_water_position(point.x, point.y, -0.25):
				nodes.append(point)
	if definition.has_river():
		var offset: float = definition.river_width * 0.5 + RIVER_BANK_DETOUR_MARGIN
		var river: PackedVector2Array = definition.river_points
		for index: int in range(river.size()):
			var tangent := Vector2.ZERO
			if index == 0:
				tangent = river[1] - river[0]
			elif index == river.size() - 1:
				tangent = river[index] - river[index - 1]
			else:
				tangent = river[index + 1] - river[index - 1]
			if tangent.length_squared() <= 0.0001:
				continue
			var normal: Vector2 = Vector2(-tangent.y, tangent.x).normalized() * offset
			for side: float in [1.0, -1.0]:
				var bank: Vector2 = river[index] + normal * side
				if bounds.has_point(bank) and not is_water_position(bank.x, bank.y, -0.25):
					nodes.append(bank)


## Dry-land route helper for move orders: when the straight line to [param to]
## crosses deep river/lake water, returns waypoints that keep every leg on
## walkable land. Empty when the direct line is already dry or no dry route
## exists (the unit then stops at the bank via the blocker).
func _ford_via_points(from: Vector2, to: Vector2) -> Array[Vector3]:
	return plan_land_route(from, to)


func _land_segment_is_dry(from: Vector2, to: Vector2) -> bool:
	var delta: Vector2 = to - from
	var distance: float = delta.length()
	if distance <= 0.001:
		return true
	var steps: int = maxi(int(ceil(distance / 0.3)), 1)
	for index: int in range(steps + 1):
		var point: Vector2 = from + delta * (float(index) / float(steps))
		if is_water_position(point.x, point.y, -0.25):
			return false
	return true


func request_stop(player_id: int, entity_ids: Array[int]) -> bool:
	if not _is_match_live():
		return false
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, entity_ids)
	if units.is_empty():
		return false
	for unit: SkirmishUnitEntity in units:
		_cancel_conversion_for_order(unit)
		_clear_auto_attack(unit.entity_id)
		_drop_carried_sheep(unit)
		unit.order_stop()
	return true


func request_gather(player_id: int, worker_ids: Array[int], node_entity_id: int) -> bool:
	if not _is_match_live():
		return false
	var node: ResourceNodeEntity = get_resource_node_by_id(node_entity_id)
	if node == null or not node.is_alive() or node.get_remaining() <= 0 or node.is_carried():
		_emit_feedback(player_id, "That resource node is no longer available.", true)
		return false
	if node.resource_kind == &"sheep" and node.get_stage() == ResourceNodeEntity.STAGE_ALIVE:
		var sheep_owner: int = node.get_owner_player_id()
		var friendly_owner: bool = sheep_owner == 0 or not _livestock_is_hostile(player_id, sheep_owner)
		if not LivestockRules.can_slaughter_gather(player_id, sheep_owner, friendly_owner):
			_emit_feedback(player_id, "That sheep belongs to another nation.", true)
			return false
	var workers: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, worker_ids)
	if workers.is_empty():
		return false
	for worker: SkirmishUnitEntity in workers:
		if not worker.is_worker():
			_emit_feedback(player_id, "Only workers can gather resources.", true)
			return false
		var worker_naval: bool = worker.definition != null and worker.definition.is_naval()
		if node.is_naval_kind() and not worker_naval:
			_emit_feedback(player_id, "Only fishing boats can gather fish.", true)
			return false
		if worker_naval and not node.is_naval_kind():
			_emit_feedback(player_id, "Fishing boats can only gather fish.", true)
			return false
	for worker: SkirmishUnitEntity in workers:
		_cancel_conversion_for_order(worker)
		_clear_auto_attack(worker.entity_id)
		_drop_carried_sheep(worker)
		_worker_service.assign_gather(worker, node)
	return true


## Orders the nearest eligible own worker to walk to a live sheep, pick it up
## and carry it. Neutral and friendly sheep are allowed; hostile-owned sheep are
## rejected with feedback. An already carrying worker drops its first sheep.
func request_carry_sheep(player_id: int, worker_ids: Array[int], sheep_entity_id: int) -> bool:
	if not _is_match_live():
		return false
	var sheep: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	if sheep == null or sheep.resource_kind != &"sheep" or not sheep.is_alive():
		return false
	if sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried():
		return false
	if _is_sheep_targeted_for_carry(sheep_entity_id):
		return false
	var owner_id: int = sheep.get_owner_player_id()
	var friendly: bool = owner_id == 0 or not _livestock_is_hostile(player_id, owner_id)
	var eligible: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in _collect_owned_units(player_id, worker_ids):
		var verdict: Dictionary = LivestockRules.can_carry(
			player_id, owner_id, worker.is_worker(), worker.is_naval(),
			false, worker.is_alive(), friendly
		)
		if bool(verdict.get("ok", false)):
			eligible.append(worker)
	if eligible.is_empty():
		if not friendly:
			_emit_feedback(player_id, "That sheep belongs to another nation.", true)
		return false
	var chosen: SkirmishUnitEntity = _nearest_unit_to_position(eligible, sheep.global_position)
	if chosen == null:
		return false
	if chosen.is_carrying_sheep():
		_drop_carried_sheep(chosen)
	_cancel_conversion_for_order(chosen)
	_clear_auto_attack(chosen.entity_id)
	chosen.order_carry_sheep(sheep.entity_id)
	var via: Array[Vector3] = plan_land_route(
		Vector2(chosen.global_position.x, chosen.global_position.z),
		Vector2(sheep.global_position.x, sheep.global_position.z)
	)
	if not via.is_empty():
		chosen.set_move_via(via)
	return true


func request_assign_build(player_id: int, worker_ids: Array[int], building_entity_id: int) -> bool:
	if not _is_match_live():
		return false
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return false
	if building.is_constructed():
		_emit_feedback(player_id, "That building is already complete.", true)
		return false
	var workers: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, worker_ids)
	if workers.is_empty():
		return false
	for worker: SkirmishUnitEntity in workers:
		if not worker.is_worker():
			_emit_feedback(player_id, "Only workers can construct buildings.", true)
			return false
		if worker.definition != null and worker.definition.is_naval():
			_emit_feedback(player_id, "Ships cannot construct buildings.", true)
			return false
	for worker: SkirmishUnitEntity in workers:
		_cancel_conversion_for_order(worker)
		_clear_auto_attack(worker.entity_id)
		_drop_carried_sheep(worker)
		_worker_service.assign_build(worker, building)
	return true


## Sends own Workers to tend a completed, ready Field. Rejects unconstructed,
## non-field, enemy, renewing or exhausted fields with player feedback.
func request_work_field(player_id: int, worker_ids: Array[int], building_entity_id: int) -> bool:
	if not _is_match_live():
		return false
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return false
	if not building.is_constructed() or not building.is_field():
		return false
	var field_state: FieldState = building.get_field_state()
	if field_state == null:
		return false
	if field_state.is_renewing():
		_emit_feedback(player_id, "The field is being replanted.", true)
		return false
	if not field_state.is_ready():
		_emit_feedback(player_id, "The field is exhausted: %d wood is needed to replant it." % field_state.get_renew_wood_cost(), true)
		return false
	var workers: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, worker_ids)
	if workers.is_empty():
		return false
	for worker: SkirmishUnitEntity in workers:
		if not worker.is_worker():
			_emit_feedback(player_id, "Only workers can tend fields.", true)
			return false
		if worker.definition != null and worker.definition.is_naval():
			_emit_feedback(player_id, "Ships cannot tend fields.", true)
			return false
	for worker: SkirmishUnitEntity in workers:
		_cancel_conversion_for_order(worker)
		_clear_auto_attack(worker.entity_id)
		_drop_carried_sheep(worker)
		_worker_service.assign_field(worker, building)
	return true


## Field state snapshot plus entity_id/player_id, or empty for non-field ids.
func get_field_state(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_field():
		return {}
	var field_state: FieldState = building.get_field_state()
	if field_state == null:
		return {}
	var snapshot: Dictionary = field_state.get_snapshot()
	snapshot["entity_id"] = building.entity_id
	snapshot["player_id"] = building.owner_player_id
	return snapshot


## Sets the rally point of one or more own, completed unit-producing buildings.
## Land producers clamp Y to the terrain height; naval-only producers (Dock,
## Shipyard) require navigable lake water and clamp Y to the water surface.
## Atomic: any invalid building/position leaves every building unchanged.
## Returns `{ok, reason, message, building_ids, position, naval}`; the caller
## shows `message` as feedback (the request itself never emits a toast).
func request_set_rally_point(
	player_id: int, building_ids: Array[int], position: Vector3
) -> Dictionary:
	if not _is_match_live():
		return _request_result(false, &"match_inactive", "The match is not running.")
	if building_ids.is_empty():
		return _request_result(false, &"no_buildings", "Select a production building first.")
	if not position.is_finite():
		return _request_result(false, &"invalid_position", "Cannot set a rally point there.")
	var bounds: Rect2 = get_bounds()
	if not bounds.has_point(Vector2(position.x, position.z)):
		return _request_result(false, &"out_of_bounds", "Rally point is outside the battlefield.")
	var buildings: Array[BuildingEntity] = []
	var naval_producer: bool = false
	for building_id: int in building_ids:
		var building: BuildingEntity = get_building_by_id(building_id)
		if building == null or not is_instance_valid(building) or not building.is_alive():
			return _request_result(false, &"invalid_building", "That building is no longer available.")
		if building.owner_player_id != player_id:
			return _request_result(false, &"not_owned", "You can only set rally points for your own buildings.")
		if not building.is_constructed():
			return _request_result(false, &"not_constructed", "Finish construction before setting a rally point.")
		if building.definition == null or building.definition.trains.is_empty():
			return _request_result(
				false, &"not_production", "%s does not train units." % building.get_display_name()
			)
		if buildings.is_empty():
			naval_producer = _is_naval_producer(building.definition)
		elif _is_naval_producer(building.definition) != naval_producer:
			return _request_result(
				false, &"mixed_producers", "Select land or naval production buildings, not both."
			)
		buildings.append(building)
	var resolved: Vector3 = Vector3.INF
	if naval_producer:
		if not is_naval_water_position(position.x, position.z, SHIP_WATER_MARGIN):
			return _request_result(false, &"naval_rally_needs_water", "Ships need a rally point on open water.")
		resolved = Vector3(position.x, get_water_level(), position.z)
	else:
		var land_x: float = clampf(
			position.x, bounds.position.x + MOVE_BOUNDS_INSET, bounds.end.x - MOVE_BOUNDS_INSET
		)
		var land_z: float = clampf(
			position.z, bounds.position.y + MOVE_BOUNDS_INSET, bounds.end.y - MOVE_BOUNDS_INSET
		)
		resolved = Vector3(land_x, _ground_height_at(land_x, land_z), land_z)
	var stored_ids: Array[int] = []
	for building: BuildingEntity in buildings:
		_rally_points[building.entity_id] = resolved
		stored_ids.append(building.entity_id)
		rally_point_changed.emit(building.entity_id, resolved)
	var message: String = "Rally point set."
	if stored_ids.size() > 1:
		message = "Rally point set for %d buildings." % stored_ids.size()
	elif naval_producer:
		message = "Rally point set on water."
	return {
		"ok": true,
		"reason": &"",
		"message": message,
		"building_ids": stored_ids,
		"position": resolved,
		"naval": naval_producer,
	}


## True when [param building_id] currently has a stored rally point.
func has_rally_point(building_id: int) -> bool:
	return _rally_points.has(building_id)


## Stored rally point for [param building_id], or Vector3.INF when unset.
func get_rally_point(building_id: int) -> Vector3:
	var raw: Variant = _rally_points.get(building_id)
	if raw is Vector3:
		return raw as Vector3
	return Vector3.INF


## Removes the stored rally point of one building (no-op when unset).
func clear_rally_point(building_id: int) -> void:
	if not _rally_points.has(building_id):
		return
	_rally_points.erase(building_id)
	rally_point_changed.emit(building_id, Vector3.INF)


## Orders own alive Workers to carry their current cargo to [param building_id],
## a completed own drop-off that accepts every carried resource kind. Workers
## previously gathering or building resume that job after unloading when its
## target is still valid; otherwise they stop idle. Workers carrying nothing are
## left untouched; the request fails when no selected Worker carries anything.
## Returns `{ok, reason, message, worker_ids, cargo, dropoff_id, delivered}`.
## `delivered` is what was banked immediately (always 0: the deposit happens on
## arrival through the normal worker tick). The request never emits a toast.
func request_deliver_resources(
	player_id: int, worker_ids: Array[int], building_id: int
) -> Dictionary:
	if not _is_match_live():
		return _request_result(false, &"match_inactive", "The match is not running.")
	var building: BuildingEntity = get_building_by_id(building_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return _request_result(false, &"invalid_building", "That drop-off building is no longer available.")
	if building.owner_player_id != player_id:
		return _request_result(false, &"not_owned", "You can only deliver to your own buildings.")
	if not building.is_constructed():
		return _request_result(false, &"not_constructed", "Finish construction before delivering there.")
	if building.definition == null or building.definition.dropoff_kinds.is_empty():
		return _request_result(
			false, &"not_dropoff", "%s does not accept resources." % building.get_display_name()
		)
	if worker_ids.is_empty():
		return _request_result(false, &"no_workers", "Select your own Workers first.")
	var workers: Array[SkirmishUnitEntity] = []
	for worker_id: int in worker_ids:
		var worker: SkirmishUnitEntity = get_unit_by_id(worker_id)
		if worker == null or not is_instance_valid(worker) or not worker.is_alive():
			return _request_result(false, &"invalid_worker", "That Worker is no longer available.")
		if worker.owner_player_id != player_id:
			return _request_result(false, &"not_owned", "You can only command your own Workers.")
		if not worker.is_worker():
			return _request_result(false, &"not_worker", "Only Workers can deliver resources.")
		workers.append(worker)
	var carrying: Array[SkirmishUnitEntity] = []
	var cargo: Dictionary = {}
	for worker: SkirmishUnitEntity in workers:
		var amount: int = worker.get_carried_amount()
		if amount <= 0:
			continue
		var kind: StringName = worker.get_carried_kind()
		if not building.definition.accepts_dropoff(kind):
			return _request_result(
				false, &"incompatible_cargo",
				"%s does not accept %s." % [building.get_display_name(), _resource_kind_label(kind)]
			)
		carrying.append(worker)
		cargo[kind] = int(cargo.get(kind, 0)) + amount
	if carrying.is_empty():
		return _request_result(false, &"nothing_carried", "Those Workers are not carrying any resources.")
	var commanded_ids: Array[int] = []
	var total: int = 0
	for worker: SkirmishUnitEntity in carrying:
		var resume_target_id: int = 0
		var task: StringName = worker.get_worker_task()
		if (
			task == SkirmishUnitEntity.TASK_GATHER
			or task == SkirmishUnitEntity.TASK_DELIVER
			or task == SkirmishUnitEntity.TASK_BUILD
		):
			resume_target_id = worker.get_task_target_id()
		_cancel_conversion_for_order(worker)
		_clear_auto_attack(worker.entity_id)
		_drop_carried_sheep(worker)
		_worker_service.assign_deliver(worker, building, resume_target_id)
		commanded_ids.append(worker.entity_id)
		total += worker.get_carried_amount()
	var message: String = "Workers delivering %d resources to %s." % [total, building.get_display_name()]
	if cargo.size() == 1:
		var only_kind: StringName = StringName(str(cargo.keys()[0]))
		message = "Workers delivering %d %s to %s." % [
			total, _resource_kind_label(only_kind), building.get_display_name()
		]
	return {
		"ok": true,
		"reason": &"",
		"message": message,
		"worker_ids": commanded_ids,
		"cargo": cargo,
		"dropoff_id": building.entity_id,
		"delivered": 0,
	}


## Shared `{ok, reason, message}` shape for the request_*_ point/delivery APIs.
static func _request_result(ok: bool, reason: StringName, message: String) -> Dictionary:
	return {"ok": ok, "reason": reason, "message": message}


## True when every unit trained by [param definition] is naval (Dock/Shipyard).
func _is_naval_producer(definition: BuildingDefinition) -> bool:
	if definition == null or definition.trains.is_empty():
		return false
	for unit_id: StringName in definition.trains:
		var unit_definition: UnitDefinition = get_unit_definition(unit_id)
		if unit_definition == null or not unit_definition.is_naval():
			return false
	return true


func _resource_kind_label(kind: StringName) -> String:
	return String(RESOURCE_KIND_LABELS.get(kind, String(kind)))


## Sends a freshly produced unit to its building's stored rally point using the
## same domain rules as request_move (ships stay on navigable water, land units
## route over fords). Returns true when a move order was issued.
func _apply_rally_point_to_unit(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	if unit == null or building == null or not unit.is_alive():
		return false
	if not _rally_points.has(building.entity_id):
		return false
	var point: Vector3 = _rally_points[building.entity_id] as Vector3
	if not point.is_finite() or not get_bounds().has_point(Vector2(point.x, point.z)):
		return false
	if unit.definition != null and unit.definition.is_naval():
		if not is_naval_water_position(point.x, point.z, SHIP_WATER_MARGIN):
			return false
		var ship_target := Vector3(point.x, get_water_level(), point.z)
		unit.order_move(_clamp_to_bounds(ship_target, MOVE_BOUNDS_INSET))
		return true
	var land_target := Vector3(point.x, _ground_height_at(point.x, point.z), point.z)
	land_target = _clamp_to_bounds(land_target, MOVE_BOUNDS_INSET)
	unit.order_move(land_target)
	var via: Array[Vector3] = _ford_via_points(
		Vector2(unit.global_position.x, unit.global_position.z),
		Vector2(land_target.x, land_target.z)
	)
	if not via.is_empty():
		unit.set_move_via(via)
	return true


func can_place_building(
	player_id: int,
	building_id: StringName,
	position: Vector3,
	include_cost: bool = true
) -> Dictionary:
	var early: Dictionary = can_build_building(player_id, building_id, false)
	if not bool(early["ok"]):
		return early
	var definition: BuildingDefinition = get_building_definition(building_id)
	if not is_finite(position.x) or not is_finite(position.y) or not is_finite(position.z):
		return {"ok": false, "reason": &"out_of_bounds", "missing_prerequisites": [] as Array[StringName]}
	var bounds: Rect2 = get_bounds()
	var radius: float = definition.get_footprint_radius()
	var xz := Vector2(position.x, position.z)
	if (
		xz.x < bounds.position.x + radius or xz.x > bounds.end.x - radius
		or xz.y < bounds.position.y + radius or xz.y > bounds.end.y - radius
	):
		return {"ok": false, "reason": &"out_of_bounds", "missing_prerequisites": [] as Array[StringName]}
	var terrain_reason: StringName = _validate_building_terrain(definition, position)
	if terrain_reason != &"":
		return {"ok": false, "reason": terrain_reason, "missing_prerequisites": [] as Array[StringName]}
	for entity: Node3D in _entities.values():
		if entity is BuildingEntity and (entity as BuildingEntity).is_alive():
			var other: BuildingEntity = entity as BuildingEntity
			var other_radius: float = other.get_footprint_radius()
			var gap: float = PLACEMENT_GAP
			if definition.blocks_movement and other.definition != null and other.definition.blocks_movement:
				gap = -WALL_JOIN_TOLERANCE
			if _planar_distance_xz(position, entity.position) < radius + other_radius + gap:
				return {"ok": false, "reason": &"blocked", "missing_prerequisites": [] as Array[StringName]}
		elif entity is ResourceNodeEntity:
			var node: ResourceNodeEntity = entity as ResourceNodeEntity
			if node.is_alive() and not node.is_carried():
				var node_radius: float = node.get_selection_radius()
				if _planar_distance_xz(position, node.position) < radius + node_radius + PLACEMENT_GAP:
					return {"ok": false, "reason": &"blocked", "missing_prerequisites": [] as Array[StringName]}
	if include_cost:
		var cost_check: Dictionary = can_build_building(player_id, building_id, true)
		if not bool(cost_check["ok"]):
			return cost_check
	return {"ok": true, "reason": &"ok", "missing_prerequisites": [] as Array[StringName]}


func request_build(
	player_id: int,
	worker_ids: Array[int],
	building_id: StringName,
	position: Vector3
) -> Dictionary:
	var validation: Dictionary = can_place_building(player_id, building_id, position, true)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		var missing: Array[StringName] = []
		if validation.has("missing_prerequisites"):
			missing.assign(validation["missing_prerequisites"])
		_emit_feedback(player_id, _placement_error_message(reason, building_id, missing), true)
		var rejected: Dictionary = {"ok": false, "reason": reason, "building": null}
		if not missing.is_empty():
			rejected["missing_prerequisites"] = missing
		return rejected
	var definition: BuildingDefinition = get_building_definition(building_id)
	var workers: Array[SkirmishUnitEntity] = _collect_owned_workers(player_id, worker_ids)
	if workers.is_empty():
		_emit_feedback(player_id, "Select at least one worker to build.", true)
		return {"ok": false, "reason": &"no_worker", "building": null}
	for worker: SkirmishUnitEntity in workers:
		if worker.definition != null and worker.definition.is_naval():
			_emit_feedback(player_id, "Ships cannot construct buildings.", true)
			return {"ok": false, "reason": &"no_worker", "building": null}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.spend_cost(definition.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources", "building": null}
	var building: BuildingEntity = _spawn_building(player_id, building_id, position, false)
	if building == null:
		inventory.refund_cost(definition.get_cost())
		return {"ok": false, "reason": &"unknown_building", "building": null}
	for worker: SkirmishUnitEntity in workers:
		_clear_auto_attack(worker.entity_id)
		_drop_carried_sheep(worker)
		_worker_service.assign_build(worker, building)
	_emit_feedback(player_id, "Construction site placed: %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok", "building": building}


## Places a chained line of wall construction sites (Age-of-Empires-style
## drag). Each center is validated and paid for individually: blocked or
## out-of-bounds segments are skipped and the batch stops when resources run
## out. Selected workers are assigned round-robin and keep building their share
## of the line as each segment completes. Returns {"ok", "reason", "placed",
## "placed_count", "skipped", "spent"}.
func request_build_wall_line(
	player_id: int,
	worker_ids: Array[int],
	building_id: StringName,
	positions: Array[Vector3]
) -> Dictionary:
	var result: Dictionary = {
		"ok": false, "reason": &"no_positions", "building_id": building_id,
		"placed": [] as Array[BuildingEntity], "placed_count": 0, "skipped": 0, "spent": {},
	}
	if positions.is_empty():
		_emit_feedback(player_id, "Drag across the ground to plan a wall line.", true)
		return result
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null or not SiegeRules.is_wall_definition(definition):
		result.reason = &"not_wall"
		_emit_feedback(player_id, "Only walls can be placed as a line.", true)
		return result
	var workers: Array[SkirmishUnitEntity] = _collect_owned_workers(player_id, worker_ids)
	if workers.is_empty():
		result.reason = &"no_worker"
		_emit_feedback(player_id, "Select at least one worker to build.", true)
		return result
	for worker: SkirmishUnitEntity in workers:
		if worker.definition != null and worker.definition.is_naval():
			result.reason = &"no_worker"
			_emit_feedback(player_id, "Ships cannot construct buildings.", true)
			return result
	var early: Dictionary = can_build_building(player_id, building_id, false)
	if not bool(early["ok"]):
		var early_reason: StringName = StringName(early.get("reason", &"blocked"))
		var early_missing: Array[StringName] = []
		if early.has("missing_prerequisites"):
			early_missing.assign(early["missing_prerequisites"])
		result.reason = early_reason
		_emit_feedback(player_id, _placement_error_message(early_reason, building_id, early_missing), true)
		if not early_missing.is_empty():
			result["missing_prerequisites"] = early_missing
		return result
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	var cost: Dictionary = definition.get_cost()
	var placed_sites: Array[BuildingEntity] = []
	var spent: Dictionary = {}
	var skipped: int = 0
	var last_reason: StringName = &"blocked"
	var stopped_for_resources: bool = false
	var limit: int = mini(positions.size(), MAX_WALL_LINE_SEGMENTS)
	for index: int in range(limit):
		var position: Vector3 = positions[index]
		var validation: Dictionary = can_place_building(player_id, building_id, position, true)
		if not bool(validation["ok"]):
			last_reason = StringName(validation.get("reason", &"blocked"))
			if last_reason == &"not_enough_resources":
				stopped_for_resources = true
				break
			skipped += 1
			continue
		if inventory == null or not inventory.spend_cost(cost):
			last_reason = &"not_enough_resources"
			stopped_for_resources = true
			break
		var building: BuildingEntity = _spawn_building(player_id, building_id, position, false)
		if building == null:
			inventory.refund_cost(cost)
			last_reason = &"unknown_building"
			skipped += 1
			continue
		for worker: SkirmishUnitEntity in workers:
			_clear_auto_attack(worker.entity_id)
			_drop_carried_sheep(worker)
		if placed_sites.size() < workers.size():
			var builder: SkirmishUnitEntity = workers[placed_sites.size() % workers.size()]
			_worker_service.assign_build(builder, building)
		placed_sites.append(building)
		_accumulate_spent_cost(spent, cost)
	result["placed"] = placed_sites
	result["placed_count"] = placed_sites.size()
	result["skipped"] = skipped + maxi(positions.size() - limit, 0)
	result["spent"] = spent
	if placed_sites.is_empty():
		result.reason = last_reason
		var failure: String = _placement_error_message(last_reason, building_id, [] as Array[StringName])
		if last_reason == &"blocked":
			failure = SkirmishHudFormat.describe_reason(&"blocked")
		_emit_feedback(player_id, failure, true)
		return result
	for worker_index: int in range(workers.size()):
		var worker: SkirmishUnitEntity = workers[worker_index]
		var queue: Array[int] = []
		var cursor: int = worker_index
		while cursor < placed_sites.size():
			queue.append(placed_sites[cursor].entity_id)
			cursor += workers.size()
		if queue.size() > 1:
			_wall_chain_queues[worker.entity_id] = queue
		else:
			_wall_chain_queues.erase(worker.entity_id)
	var summary: String = "Wall line placed: %d segment%s" % [
		placed_sites.size(), "" if placed_sites.size() == 1 else "s",
	]
	if skipped > 0:
		summary += " (%d skipped)" % skipped
	if stopped_for_resources:
		summary += " — out of resources"
	_emit_feedback(player_id, summary + ".", false)
	result["ok"] = true
	result["reason"] = &"ok"
	return result


func _accumulate_spent_cost(spent: Dictionary, cost: Dictionary) -> void:
	for raw_key: Variant in cost.keys():
		var amount: int = int(cost[raw_key])
		if amount <= 0:
			continue
		spent[raw_key] = int(spent.get(raw_key, 0)) + amount


func _collect_builders_of(building_entity_id: int) -> Array[SkirmishUnitEntity]:
	var builders: Array[SkirmishUnitEntity] = []
	for entity: Node3D in _entities.values():
		if not (entity is SkirmishUnitEntity):
			continue
		var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_BUILD and unit.get_task_target_id() == building_entity_id:
			builders.append(unit)
	return builders


## Moves each worker whose wall finished on to the next pending site of its
## chained line (pruning sites that were destroyed or already completed).
func _continue_wall_chains(workers: Array[SkirmishUnitEntity], completed_id: int) -> void:
	if workers.is_empty() or _wall_chain_queues.is_empty():
		return
	for worker: SkirmishUnitEntity in workers:
		if worker == null or not worker.is_alive():
			continue
		var raw_queue: Variant = _wall_chain_queues.get(worker.entity_id)
		if not (raw_queue is Array):
			continue
		var queue: Array = raw_queue as Array
		if not queue.is_empty() and int(queue[0]) == completed_id:
			queue.pop_front()
		var assigned: bool = false
		while not queue.is_empty():
			var next_id: int = int(queue[0])
			var site: BuildingEntity = get_building_by_id(next_id)
			if (
				site != null and site.is_alive() and not site.is_constructed()
				and site.owner_player_id == worker.owner_player_id
			):
				_worker_service.assign_build(worker, site)
				assigned = true
				break
			queue.pop_front()
		if not assigned:
			_wall_chain_queues.erase(worker.entity_id)


## Pushes land units standing inside a newly completed wall to the nearest
## free edge so a finished wall never traps its builder (matters when a worker
## builds a chained line segment by segment).
func _push_units_out_of_completed_wall(wall: BuildingEntity) -> void:
	if wall == null or not is_instance_valid(wall) or wall.definition == null:
		return
	if not wall.definition.blocks_movement:
		return
	var half: Vector2 = wall.definition.footprint * 0.5
	var margin: float = UNIT_BODY_RADIUS + 0.05
	var limit := Vector2(half.x + margin, half.y + margin)
	var center := Vector2(wall.global_position.x, wall.global_position.z)
	for entity: Node3D in _entities.values():
		if not (entity is SkirmishUnitEntity):
			continue
		var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		if not unit.is_alive() or unit.is_naval():
			continue
		var offset := Vector2(unit.global_position.x - center.x, unit.global_position.z - center.y)
		if absf(offset.x) >= limit.x or absf(offset.y) >= limit.y:
			continue
		var push_x: float = limit.x - absf(offset.x)
		var push_z: float = limit.y - absf(offset.y)
		if push_x <= push_z:
			unit.global_position.x = center.x + (limit.x if offset.x >= 0.0 else -limit.x)
		else:
			unit.global_position.z = center.y + (limit.y if offset.y >= 0.0 else -limit.y)
		clamp_entity_to_bounds(unit, MOVE_BOUNDS_INSET)
		snap_unit_to_ground(unit)


func request_attack(player_id: int, unit_ids: Array[int], target_entity_id: int) -> bool:
	if not _is_match_live():
		return false
	var target: Node3D = get_entity_by_id(target_entity_id)
	if not _is_enemy_attack_target(target, player_id):
		_emit_feedback(player_id, "Select an enemy unit, building or wild animal to attack.", true)
		return false
	if is_fog_enabled() and not is_entity_visible_to(player_id, target):
		_emit_feedback(player_id, "Target is hidden by fog of war.", true)
		return false
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	for unit: SkirmishUnitEntity in units:
		_cancel_conversion_for_order(unit)
		_clear_auto_attack(unit.entity_id)
		_blocked_attack_time.erase(unit.entity_id)
		_drop_carried_sheep(unit)
		unit.order_attack(target_entity_id)
	return true


func request_train(player_id: int, building_entity_id: int, unit_id: StringName) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_alive() or building.definition == null:
		return {"ok": false, "reason": &"not_constructed"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null or not building.definition.trains.has(unit_id):
		return {"ok": false, "reason": &"cannot_train"}
	if not is_unit_unlocked(player_id, unit_id):
		var lock_reason: StringName = _nation_lock_reason(player_id, unit_id)
		if lock_reason != &"":
			_emit_feedback(player_id, _placement_error_message(lock_reason, unit_id), true)
			return {"ok": false, "reason": lock_reason}
		_emit_feedback(player_id, _age_locked_message(unit_id), true)
		return {"ok": false, "reason": &"age_locked"}
	if definition.is_naval() and _find_naval_spawn_near_building(building) == Vector3.INF:
		_emit_feedback(player_id, "No space on water near the Dock.", true)
		return {"ok": false, "reason": &"no_spawn_space"}
	if _production_service.get_queue_length(building_entity_id) >= SkirmishProductionService.MAX_QUEUE_LENGTH:
		return {"ok": false, "reason": &"queue_full"}
	var population: Dictionary = get_population(player_id)
	if int(population["used"]) + definition.population_cost > int(population["cap"]):
		_emit_feedback(player_id, "Population cap reached. Build more structures.", true)
		return {"ok": false, "reason": &"population_cap"}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(definition.get_cost()):
		_emit_feedback(player_id, "Not enough resources to train %s." % definition.display_name, true)
		return {"ok": false, "reason": &"not_enough_resources"}
	if not inventory.spend_cost(definition.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	var duration: float = SkirmishTechBonuses.apply_train_time_multiplier(
		definition.train_time_seconds, get_effects(player_id)
	)
	_production_service.enqueue(building_entity_id, unit_id, duration)
	_emit_feedback(player_id, "Training %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok"}


## Side-effect-free validation for a Worker -> soldier drill conversion, using
## the exact same order and reasons as [method request_drill_worker].
func can_drill_worker(
	player_id: int,
	worker_entity_id: int,
	building_entity_id: int,
	unit_id: StringName
) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var worker: SkirmishUnitEntity = get_unit_by_id(worker_entity_id)
	if worker == null or not worker.is_alive() or worker.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not worker.is_worker():
		return {"ok": false, "reason": &"not_worker"}
	if worker.definition != null and worker.definition.is_naval():
		return {"ok": false, "reason": &"not_worker"}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed() or building.definition == null:
		return {"ok": false, "reason": &"not_constructed"}
	var target: UnitDefinition = get_unit_definition(unit_id)
	if target == null or target.is_worker() or target.is_naval() or not building.definition.trains.has(unit_id):
		return {"ok": false, "reason": &"cannot_train"}
	if not is_unit_unlocked(player_id, unit_id):
		return {"ok": false, "reason": &"age_locked"}
	if _production_service.get_queue_length(building_entity_id) >= SkirmishProductionService.MAX_QUEUE_LENGTH:
		return {"ok": false, "reason": &"queue_full"}
	var population: Dictionary = get_population(player_id)
	if int(population["used"]) - 1 + target.population_cost > int(population["cap"]):
		return {"ok": false, "reason": &"population_cap"}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(get_drill_cost(unit_id)):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


## Converts an existing Worker into a soldier at a constructed military
## building: spends discounted cost, consumes the Worker (carried resources are
## returned to the owner), and enqueues a drill entry that finishes faster than
## direct training.
func request_drill_worker(
	player_id: int,
	worker_entity_id: int,
	building_entity_id: int,
	unit_id: StringName
) -> Dictionary:
	var validation: Dictionary = can_drill_worker(player_id, worker_entity_id, building_entity_id, unit_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _drill_error_message(reason, unit_id), true)
		return {"ok": false, "reason": reason}
	var worker: SkirmishUnitEntity = get_unit_by_id(worker_entity_id)
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	var target: UnitDefinition = get_unit_definition(unit_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.spend_cost(get_drill_cost(unit_id)):
		return {"ok": false, "reason": &"not_enough_resources"}
	var worker_name: String = worker.get_display_name()
	var building_name: String = building.get_display_name()
	# Carried resources are returned to the owner before the Worker leaves.
	var carried_kind: StringName = worker.get_carried_kind()
	var carried_amount: int = worker.get_carried_amount()
	worker.clear_carried()
	if carried_amount > 0 and carried_kind != &"":
		inventory.add(carried_kind, carried_amount)
	_consume_worker_for_drill(worker)
	_production_service.enqueue(
		building_entity_id, unit_id, get_drill_time_for_player(player_id, unit_id), true
	)
	_emit_feedback(
		player_id,
		"%s entered %s for drill: %s." % [worker_name, building_name, target.display_name],
		false
	)
	return {"ok": true, "reason": &"ok"}


## Side-effect-free validation for an instant, one-time Worker specialization.
## Order: match live, owner/worker entity, worker role, known spec, not already
## specialized, optional cost affordability.
func can_specialize_worker(
	player_id: int, worker_entity_id: int, specialization_id: StringName
) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var worker: SkirmishUnitEntity = get_unit_by_id(worker_entity_id)
	if worker == null or not worker.is_alive() or worker.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not worker.is_worker():
		return {"ok": false, "reason": &"not_worker"}
	if worker.definition != null and worker.definition.is_naval():
		return {"ok": false, "reason": &"not_worker"}
	var definition: WorkerSpecializationDefinition = get_worker_specialization_definition(specialization_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_specialization"}
	if not worker.get_specialization().is_empty():
		return {"ok": false, "reason": &"already_specialized"}
	if definition.has_cost():
		var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if inventory == null or not inventory.can_afford_cost(definition.get_cost()):
			return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


## Specializes an owned generic Worker in place (instant, no population change).
## Specialization persists for the Worker's lifetime and through all orders.
func request_specialize_worker(
	player_id: int, worker_entity_id: int, specialization_id: StringName
) -> Dictionary:
	var validation: Dictionary = can_specialize_worker(player_id, worker_entity_id, specialization_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _specialization_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var worker: SkirmishUnitEntity = get_unit_by_id(worker_entity_id)
	var definition: WorkerSpecializationDefinition = get_worker_specialization_definition(specialization_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if definition.has_cost():
		if inventory == null or not inventory.spend_cost(definition.get_cost()):
			return {"ok": false, "reason": &"not_enough_resources"}
	if not worker.apply_specialization(definition):
		if definition.has_cost() and inventory != null:
			inventory.refund_cost(definition.get_cost())
		return {"ok": false, "reason": &"already_specialized"}
	worker_specialized.emit(worker, specialization_id)
	_emit_feedback(player_id, "Worker specialized as %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok"}


## Side-effect-free validation for upgrading an owned completed building in
## place. Order: match live, owner/alive, constructed, not upgrading, upgrade
## target exists, target cost affordable.
func can_upgrade_building(player_id: int, building_entity_id: int) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if building.is_upgrading():
		return {"ok": false, "reason": &"already_upgrading"}
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id)
	if building.definition == null or building.definition.upgrades_to == &"" or target == null:
		return {"ok": false, "reason": &"no_upgrade"}
	if not is_building_unlocked(player_id, target.building_id):
		return {"ok": false, "reason": &"age_locked"}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(target.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


## Starts an in-place upgrade: spends the target definition's cost atomically
## and lets the simulation tick the upgrade to completion (no worker needed).
func request_upgrade_building(player_id: int, building_entity_id: int) -> Dictionary:
	var validation: Dictionary = can_upgrade_building(player_id, building_entity_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		var rejected_target: BuildingDefinition = get_upgrade_target_definition(building_entity_id)
		_emit_feedback(
			player_id,
			_upgrade_error_message(reason, rejected_target.building_id if rejected_target != null else &""),
			true
		)
		return {"ok": false, "reason": reason}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or target == null or not inventory.spend_cost(target.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	var old_name: String = building.get_display_name()
	if not building.begin_upgrade(target):
		inventory.refund_cost(target.get_cost())
		return {"ok": false, "reason": &"already_upgrading"}
	_emit_feedback(player_id, "Upgrading %s to %s." % [old_name, target.display_name], false)
	return {"ok": true, "reason": &"ok"}


# --- Technology and age intents ---------------------------------------------

## Ids of the player's alive, constructed buildings (their definitions' ids).
func _completed_building_ids(player_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for building: BuildingEntity in get_buildings(player_id):
		if building.is_constructed() and building.definition != null:
			ids.append(building.definition.building_id)
	return ids


## True when [param player_id] owns an alive, constructed [param building_id].
func _has_completed_building(player_id: int, building_id: StringName) -> bool:
	if String(building_id).strip_edges().is_empty():
		return true
	for building: BuildingEntity in get_buildings(player_id):
		if (
			building.is_constructed()
			and building.definition != null
			and building.definition.building_id == building_id
		):
			return true
	return false


## Side-effect-free research gate. Order: valid player id (not_owner), match
## live (match_over), known tech (unknown_tech), age unlock (age_locked), tree
## and single-research checks (unknown_tech, already_researched,
## missing_prerequisite, missing_building, research_in_progress), affordability
## (not_enough_resources).
func can_research(player_id: int, tech_id: StringName) -> Dictionary:
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_tech"}
	if not is_technology_unlocked(player_id, tech_id):
		return {"ok": false, "reason": &"age_locked"}
	var service_check: Dictionary = _technology_service.can_start_research(
		player_id, tech_id, _completed_building_ids(player_id)
	)
	if not bool(service_check.get("ok", false)):
		return {
			"ok": false,
			"reason": StringName(service_check.get("reason", &"unknown_tech")),
		}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(definition.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


## Requests one technology research. Spends [method TechnologyDefinition.get_cost]
## atomically once and starts it; no worker/building busy state is involved.
func request_research(player_id: int, tech_id: StringName) -> Dictionary:
	var validation: Dictionary = can_research(player_id, tech_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _research_error_message(reason, tech_id), true)
		return {"ok": false, "reason": reason}
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if definition == null or inventory == null or not inventory.spend_cost(definition.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	var start_result: Dictionary = _technology_service.start_research(
		player_id, tech_id, _completed_building_ids(player_id)
	)
	if not bool(start_result.get("ok", false)):
		inventory.refund_cost(definition.get_cost())
		return {"ok": false, "reason": StringName(start_result.get("reason", &"unknown_tech"))}
	return {"ok": true, "reason": &"ok"}


## Side-effect-free age advance gate. Order: valid player id (not_owner), match
## live (match_over), AgeService checks (max_age, advancing, missing_building
## from own alive constructed buildings), affordability (not_enough_resources).
func can_advance_age(player_id: int) -> Dictionary:
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var completed_buildings: Array[StringName] = _completed_building_ids(player_id)
	var service_check: Dictionary = _age_service.can_start_advance(
		player_id, completed_buildings
	)
	if not bool(service_check.get("ok", false)):
		return {
			"ok": false,
			"reason": StringName(service_check.get("reason", &"max_age")),
		}
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	if next_definition == null:
		return {"ok": false, "reason": &"max_age"}
	var host_building_id: StringName = next_definition.host_building_id
	if (
		not String(host_building_id).strip_edges().is_empty()
		and not completed_buildings.has(host_building_id)
	):
		return {"ok": false, "reason": &"missing_building"}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(next_definition.get_advance_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


## Starts advancing to the next age: spends the age's advance cost atomically,
## then starts the deterministic [AgeService] timer. Only one advance per player
## at a time; no cancel or refund once started.
func request_advance_age(player_id: int) -> Dictionary:
	var validation: Dictionary = can_advance_age(player_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _age_error_message(reason, player_id), true)
		return {"ok": false, "reason": reason}
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if next_definition == null or inventory == null or not inventory.spend_cost(next_definition.get_advance_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	var start_result: Dictionary = _age_service.start_advance(
		player_id, _completed_building_ids(player_id)
	)
	if not bool(start_result.get("ok", false)):
		inventory.refund_cost(next_definition.get_advance_cost())
		return {"ok": false, "reason": StringName(start_result.get("reason", &"max_age"))}
	return {"ok": true, "reason": &"ok"}


## Convenience: reason of [method can_advance_age] (`&"ok"` when advanceable).
func get_age_advance_block_reason(player_id: int) -> StringName:
	return StringName(can_advance_age(player_id).get("reason", &"ok"))


# --- Simulation ticks -------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _is_match_live() and delta > 0.0 and is_finite(delta):
		advance(delta)


## Advances the whole simulation deterministically by [param delta] seconds.
## Public so tests can drive gameplay without waiting real physics frames.
func advance(delta: float) -> void:
	if not _is_match_live() or delta <= 0.0 or not is_finite(delta):
		return
	# Research and age timers tick first so their completion handlers refresh
	# unit/building effects before production, combat and AI run this step.
	_tick_research(delta)
	_tick_age_advance(delta)
	_tick_production(delta)
	if not _is_match_live():
		return
	_tick_upgrades(delta)
	if not _is_match_live():
		return
	_tick_income(delta)
	_tick_fields(delta)
	_tick_resource_nodes(delta)
	_tick_units(delta)
	if not _is_match_live():
		return
	if _territory_service.is_enabled():
		_territory_service.tick(delta)
	if not _is_match_live():
		return
	_tick_towers(delta)
	if not _is_match_live():
		return
	_tick_healing(delta)
	_tick_hero_respawns(delta)
	if _hero_ranged_service != null:
		_hero_ranged_service.tick(delta)
	if _conversion_service != null:
		_conversion_service.advance(delta)
	if not _is_match_live():
		return
	if _ai_enabled and _is_match_live():
		for ai_id: int in _sorted_ai_player_ids():
			if not _is_match_live():
				break
			var ai_controller: SkirmishAiController = _ai_controllers.get(ai_id) as SkirmishAiController
			if ai_controller != null:
				ai_controller.advance(delta)
	if _is_match_live():
		enforce_world_bounds()
	if _is_match_live() and _visibility_service.is_enabled():
		_update_visibility()


func _tick_research(delta: float) -> void:
	if _technology_service == null:
		return
	# Nation research_speed_multiplier scales each player's research progress.
	# Active research only ticks while its host building stands for that player;
	# without the host the timer pauses (no refund or loss) and resumes later.
	for player_id: int in _active_player_ids:
		var active_tech: StringName = _technology_service.get_active_research(player_id)
		if active_tech == &"":
			continue
		var host_building_id: StringName = get_technology_host_building_id(active_tech)
		if not _has_completed_building(player_id, host_building_id):
			continue
		_technology_service.advance_player(player_id, delta * get_nation_research_speed_multiplier(player_id))


func _tick_age_advance(delta: float) -> void:
	if _age_service == null:
		return
	# Age advance only ticks while the next age's host building stands for that
	# player; without it the timer pauses and resumes when the host is rebuilt.
	for player_id: int in _active_player_ids:
		if not _age_service.is_advancing(player_id):
			continue
		var host_building_id: StringName = get_age_host_building_id(player_id)
		if not _has_completed_building(player_id, host_building_id):
			continue
		_age_service.advance_player(player_id, delta * get_nation_research_speed_multiplier(player_id))


func _tick_production(delta: float) -> void:
	var buildings: Array[BuildingEntity] = []
	for entity: Node3D in _entities.values():
		if entity is BuildingEntity:
			buildings.append(entity as BuildingEntity)
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if building.is_upgrading():
			continue
		if not _production_service.has_active_queue(building.entity_id):
			continue
		var was_drill: bool = _production_service.is_front_drill(building.entity_id)
		var unit_id: StringName = _production_service.advance(building.entity_id, delta)
		if unit_id == &"" or not building.is_alive():
			continue
		var definition: UnitDefinition = get_unit_definition(unit_id)
		if definition == null:
			continue
		var spawn_position: Vector3 = _find_spawn_position(building)
		if definition.is_naval():
			spawn_position = _find_naval_spawn_near_building(building)
			if spawn_position == Vector3.INF:
				var refund_inventory: ResourceInventory = _economies.get(building.owner_player_id) as ResourceInventory
				if refund_inventory != null:
					refund_inventory.refund_cost(definition.get_cost())
				_emit_feedback(building.owner_player_id, "No space on water near the Dock.", true)
				continue
		var unit: SkirmishUnitEntity = _spawn_unit(building.owner_player_id, unit_id, spawn_position)
		if unit == null:
			continue
		# Newly produced units walk to the building's rally point when one is set.
		_apply_rally_point_to_unit(unit, building)
		_emit_population_changed(building.owner_player_id)
		unit_trained.emit(unit)
		if was_drill:
			_emit_feedback(building.owner_player_id, "Drill complete: %s." % definition.display_name, false)
		else:
			_emit_feedback(building.owner_player_id, "%s trained." % definition.display_name, false)
		if not _is_match_live():
			return


func _tick_upgrades(delta: float) -> void:
	var buildings: Array[BuildingEntity] = []
	for entity: Node3D in _entities.values():
		if entity is BuildingEntity:
			buildings.append(entity as BuildingEntity)
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive():
			continue
		if not building.is_upgrading():
			continue
		var target: BuildingDefinition = building.get_upgrade_target_definition()
		if target == null or target.build_time_seconds <= 0.0:
			continue
		if not building.advance_upgrade(delta / target.build_time_seconds):
			continue
		if not building.is_alive():
			continue
		var previous_id: StringName = building.definition.building_id if building.definition != null else &""
		var new_id: StringName = target.building_id
		var target_stats: Dictionary = _resolve_building_stats_for(building.owner_player_id, target)
		if not building.complete_upgrade(target_stats):
			continue
		_emit_population_changed(building.owner_player_id)
		building_upgraded.emit(building, previous_id, new_id)
		_emit_feedback(building.owner_player_id, "%s completed." % building.get_display_name(), false)
		if not _is_match_live():
			return


## Accumulates fractional passive gold and food income from owned constructed,
## alive buildings and banks whole units through the inventory (emits
## resources_changed/food_changed via the inventory's changed signal). Multiple
## income buildings stack per player; destroyed/unconstructed ones contribute
## nothing.
func _tick_income(delta: float) -> void:
	if delta <= 0.0:
		return
	for entity: Node3D in _entities.values():
		if not (entity is BuildingEntity):
			continue
		var building: BuildingEntity = entity as BuildingEntity
		if not building.is_alive() or not building.is_constructed() or building.definition == null:
			continue
		var player_id: int = building.owner_player_id
		var gold_rate: float = building.definition.income_gold_per_second
		if gold_rate > 0.0:
			var gold_total: float = float(_income_accumulators.get(player_id, 0.0)) + gold_rate * _get_player_gold_income_multiplier(player_id) * delta
			var gold_whole: int = int(floor(gold_total))
			if gold_whole > 0:
				_income_accumulators[player_id] = gold_total - float(gold_whole)
				var gold_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
				if gold_inventory != null:
					gold_inventory.add(ResourceInventory.GOLD, gold_whole)
			else:
				_income_accumulators[player_id] = gold_total
		var food_rate: float = building.definition.income_food_per_second
		if food_rate > 0.0:
			var food_total: float = float(_food_income_accumulators.get(player_id, 0.0)) + food_rate * get_nation_food_income_multiplier(player_id) * delta
			var food_whole: int = int(floor(food_total))
			if food_whole > 0:
				_food_income_accumulators[player_id] = food_total - float(food_whole)
				var food_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
				if food_inventory != null:
					food_inventory.add(ResourceInventory.FOOD, food_whole)
			else:
				_food_income_accumulators[player_id] = food_total
	_tick_trade_income(delta)


## Advances every constructed, alive Field: depleted fields auto-spend wood to
## start replanting as soon as the owner can afford it (silent while broke);
## renewing fields count down and refill on completion.
func _tick_fields(delta: float) -> void:
	if delta <= 0.0:
		return
	for entity: Node3D in _entities.values():
		if not (entity is BuildingEntity):
			continue
		var building: BuildingEntity = entity as BuildingEntity
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if not building.is_field():
			continue
		var field_state: FieldState = building.get_field_state()
		if field_state == null:
			continue
		if field_state.is_depleted():
			_try_start_field_renew(building, field_state)
			continue
		if not field_state.is_renewing():
			continue
		if not field_state.advance(delta):
			continue
		building.apply_field_visual(field_state.get_state())
		_field_depletion_notified.erase(building.entity_id)
		field_renewed.emit(building)
		EventBus.publish(&"field_renewed", {
			"building_id": building.definition.building_id,
			"entity_id": building.entity_id,
			"player_id": building.owner_player_id,
			"position": _ground_position(building.global_position),
			"remaining": field_state.get_remaining(),
			"capacity": field_state.get_capacity(),
		})
		_emit_feedback(building.owner_player_id, "%s renewed: %d food ready." % [
			building.get_display_name(), field_state.get_remaining(),
		], false)


## Atomically spends the field's replant wood and starts its regrow timer.
## Returns false (without spending or feedback) when not depleted/unaffordable.
func _try_start_field_renew(building: BuildingEntity, field_state: FieldState) -> bool:
	if building == null or field_state == null or not field_state.is_depleted():
		return false
	var player_id: int = building.owner_player_id
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	var cost: int = field_state.get_renew_wood_cost()
	if inventory == null or cost <= 0 or not inventory.can_afford_cost({"wood": cost}):
		return false
	if not inventory.spend_cost({"wood": cost}):
		return false
	if not field_state.begin_renew():
		inventory.refund_cost({"wood": cost})
		return false
	building.apply_field_visual(field_state.get_state())
	field_renew_started.emit(building, cost)
	EventBus.publish(&"field_renew_started", {
		"building_id": building.definition.building_id,
		"entity_id": building.entity_id,
		"player_id": player_id,
		"position": _ground_position(building.global_position),
		"wood_spent": cost,
	})
	_emit_feedback(player_id, "Spent %d wood to replant the %s." % [cost, building.get_display_name()], false)
	return true


## Accumulates passive trade gold from living units (e.g. Merchant Cog 0.5/s) per
## player, scaled by the building gold-income multiplier chain and banked as whole
## coins (emits resources_changed via the inventory plus gold_changed).
func _tick_trade_income(delta: float) -> void:
	for player_id: int in _active_player_ids:
		var trade_rate: float = get_player_trade_gold_per_second(player_id)
		if trade_rate <= 0.0:
			continue
		var total: float = float(_unit_gold_income_accumulators.get(player_id, 0.0)) + trade_rate * delta
		var whole: int = int(floor(total))
		if whole > 0:
			_unit_gold_income_accumulators[player_id] = total - float(whole)
			var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
			if inventory != null:
				inventory.add(ResourceInventory.GOLD, whole)
				gold_changed.emit(player_id, inventory.get_amount(ResourceInventory.GOLD))
		else:
			_unit_gold_income_accumulators[player_id] = total


## Banks any whole gold and food pending in [param player_id]'s fractional
## income accumulators (also replayed on resource reads).
func _flush_income(player_id: int) -> void:
	var total: float = float(_income_accumulators.get(player_id, 0.0))
	if total >= 1.0:
		var whole: int = int(floor(total))
		_income_accumulators[player_id] = total - float(whole)
		var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if inventory != null:
			inventory.add(ResourceInventory.GOLD, whole)
	var food_total: float = float(_food_income_accumulators.get(player_id, 0.0))
	if food_total >= 1.0:
		var food_whole: int = int(floor(food_total))
		_food_income_accumulators[player_id] = food_total - float(food_whole)
		var food_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if food_inventory != null:
			food_inventory.add(ResourceInventory.FOOD, food_whole)
	var trade_total: float = float(_unit_gold_income_accumulators.get(player_id, 0.0))
	if trade_total >= 1.0:
		var trade_whole: int = int(floor(trade_total))
		_unit_gold_income_accumulators[player_id] = trade_total - float(trade_whole)
		var trade_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if trade_inventory != null:
			trade_inventory.add(ResourceInventory.GOLD, trade_whole)
			gold_changed.emit(player_id, trade_inventory.get_amount(ResourceInventory.GOLD))


func _tick_units(delta: float) -> void:
	var units: Array[SkirmishUnitEntity] = []
	for entity: Node3D in _entities.values():
		if entity is SkirmishUnitEntity:
			units.append(entity as SkirmishUnitEntity)
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		unit.tick_attack_cooldown(delta)
		# Channeling Priests stand still and never run move/attack/auto-acquire
		# ticks; they still count for population and other world queries.
		if _conversion_service != null and _conversion_service.is_channeling(unit.entity_id):
			continue
		var task: StringName = unit.get_worker_task()
		if unit.is_worker() and task == SkirmishUnitEntity.TASK_CARRY:
			_tick_carry_task(unit, delta)
			continue
		if unit.is_worker() and (
			task == SkirmishUnitEntity.TASK_GATHER
			or task == SkirmishUnitEntity.TASK_DELIVER
			or task == SkirmishUnitEntity.TASK_BUILD
		):
			_worker_service.tick_worker(unit, delta)
			continue
		if task == SkirmishUnitEntity.TASK_MOVE:
			_tick_move_task(unit, delta)
		elif task == SkirmishUnitEntity.TASK_ATTACK:
			_tick_attack_task(unit, delta)
	# Server-authority safety net: no unit, hero, worker, ship or animal may
	# leave the playable bounds, whatever route, chase or push-out moved it.
	enforce_world_bounds()
	# Carried sheep mirror their carrier's final position for this tick.
	_sync_carried_livestock_nodes(units)
	if is_auto_attack_enabled():
		_tick_auto_attack(units)


## Validates running auto-attacks (drop + return when the target died, became
## hidden or left the leash), then lets idle combat units acquire the nearest
## visible hostile unit inside their own vision range.
func _tick_auto_attack(units: Array[SkirmishUnitEntity]) -> void:
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit):
			continue
		if not unit.is_alive():
			_clear_auto_attack(unit.entity_id)
			continue
		if not _auto_attack_state.has(unit.entity_id):
			continue
		if is_priest_channeling(unit.entity_id):
			continue
		var state: Dictionary = _auto_attack_state[unit.entity_id] as Dictionary
		var target_id: int = int(state.get("target_id", 0))
		var anchor: Vector3 = state.get("anchor", unit.global_position) as Vector3
		var vision: float = float(state.get("vision_range", unit.get_vision_range()))
		var target: SkirmishUnitEntity = get_unit_by_id(target_id)
		var still_valid: bool = (
			target != null and target.is_alive()
			and _is_enemy_attack_target(target, unit.owner_player_id)
			and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK
			and unit.get_task_target_id() == target_id
			and AutoAttackRules.is_within_leash(anchor, target.global_position, vision)
			and (not is_fog_enabled() or is_entity_visible_to(unit.owner_player_id, target))
		)
		if still_valid:
			continue
		_clear_auto_attack(unit.entity_id)
		if AutoAttackRules.should_return_to_anchor(anchor, unit.global_position):
			request_move(unit.owner_player_id, [unit.entity_id] as Array[int], anchor)
		else:
			unit.order_stop()
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		if _auto_attack_state.has(unit.entity_id):
			continue
		if unit.get_task() != SkirmishUnitEntity.TASK_IDLE:
			continue
		if not AutoAttackRules.can_auto_attack(unit, unit.is_worker(), is_priest_channeling(unit.entity_id)):
			continue
		var vision: float = unit.get_vision_range()
		if vision <= 0.0:
			continue
		var candidates: Array[Dictionary] = []
		for other: SkirmishUnitEntity in units:
			if other == unit or not is_instance_valid(other) or not other.is_alive():
				continue
			if not _is_enemy_attack_target(other, unit.owner_player_id):
				continue
			candidates.append({
				"entity_id": other.entity_id,
				"position": other.global_position,
				"owner_player_id": other.owner_player_id,
				"targetable": true,
				"visible": not is_fog_enabled() or is_entity_visible_to(unit.owner_player_id, other),
			})
		var acquired_id: int = AutoAttackRules.select_target(candidates, unit.global_position, vision)
		if acquired_id <= 0:
			continue
		_auto_attack_state[unit.entity_id] = {
			"target_id": acquired_id,
			"anchor": unit.global_position,
			"vision_range": vision,
		}
		unit.order_attack(acquired_id)


func _tick_move_task(unit: SkirmishUnitEntity, delta: float) -> void:
	if unit.has_move_via():
		if unit.advance_towards(unit.peek_move_via(), ARRIVAL_DISTANCE, delta):
			unit.pop_move_via()
		snap_unit_to_ground(unit)
		return
	if unit.advance_towards(unit.get_move_target(), ARRIVAL_DISTANCE, delta):
		if unit.is_carrying_sheep():
			_drop_carried_sheep(unit)
		unit.order_stop()
	snap_unit_to_ground(unit)


func _tick_attack_task(unit: SkirmishUnitEntity, delta: float) -> void:
	if _conversion_service != null and _conversion_service.is_channeling(unit.entity_id):
		return
	var target: Node3D = get_entity_by_id(unit.get_task_target_id())
	if not _is_enemy_attack_target(target, unit.owner_player_id):
		_blocked_attack_time.erase(unit.entity_id)
		unit.order_stop()
		return
	if unit.definition == null or unit.get_attack_damage() <= 0.0:
		_blocked_attack_time.erase(unit.entity_id)
		unit.order_stop()
		return
	var reach: float = unit.get_attack_range() + _get_target_body_radius(target)
	var arrived: bool = unit.advance_towards(target.global_position, reach, delta)
	snap_unit_to_ground(unit)
	# Units blocked by walls for long enough turn on the nearest enemy wall.
	if unit.was_step_blocked():
		var blocked_time: float = float(_blocked_attack_time.get(unit.entity_id, 0.0)) + delta
		_blocked_attack_time[unit.entity_id] = blocked_time
		if blocked_time > BLOCKED_ATTACK_SWITCH_SECONDS:
			var wall: BuildingEntity = _find_blocking_enemy_wall(unit, BLOCKED_ATTACK_WALL_SEARCH_RADIUS)
			if wall != null and wall.entity_id != target.entity_id:
				_blocked_attack_time[unit.entity_id] = 0.0
				unit.order_attack(wall.entity_id)
				return
	else:
		_blocked_attack_time[unit.entity_id] = 0.0
	if not arrived:
		return
	if unit.is_attack_ready():
		unit.start_attack_cooldown()
		_apply_damage_to_entity(target, unit.get_attack_damage(), unit)


## Nearest alive, completed enemy wall (blocks_movement) within [param max_distance].
func _find_blocking_enemy_wall(unit: SkirmishUnitEntity, max_distance: float) -> BuildingEntity:
	var best: BuildingEntity = null
	var best_distance: float = max_distance + 0.0001
	for entity: Node3D in _entities.values():
		if not (entity is BuildingEntity):
			continue
		var building: BuildingEntity = entity as BuildingEntity
		if not building.is_alive() or not building.is_constructed():
			continue
		if not is_hostile(unit.owner_player_id, building.owner_player_id):
			continue
		if building.definition == null or not building.definition.blocks_movement:
			continue
		var distance: float = _planar_distance_xz(unit.global_position, building.global_position)
		if distance <= best_distance:
			best_distance = distance
			best = building
	return best


func _apply_damage_to_entity(target: Node3D, amount: float, source: Node3D = null) -> void:
	if target == null or not is_instance_valid(target) or amount <= 0.0:
		return
	var final_amount: float = amount
	if source is SkirmishUnitEntity:
		# Nation melee/ranged damage multipliers scale outgoing unit damage.
		var attacker: SkirmishUnitEntity = source as SkirmishUnitEntity
		if attacker.definition != null:
			final_amount *= get_nation_unit_damage_multiplier(attacker.owner_player_id, attacker.definition)
	if target is SkirmishUnitEntity and source is SkirmishUnitEntity:
		var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
		var source_unit: SkirmishUnitEntity = source as SkirmishUnitEntity
		if (
			target_unit.definition != null and target_unit.definition.is_naval()
			and source_unit.definition != null
			and source_unit.definition.damage_multiplier_vs_naval > 1.0
		):
			final_amount *= source_unit.definition.damage_multiplier_vs_naval
	if target is ResourceNodeEntity:
		# Living game animals take combat damage; the killing hit turns them
		# into a harvestable carcass and stops their attackers.
		var animal: ResourceNodeEntity = target as ResourceNodeEntity
		if source is Node3D and animal.resource_kind == &"sheep":
			animal.note_threat((source as Node3D).global_position)
		if animal.apply_damage(final_amount):
			var killer_player_id: int = 0
			if source is SkirmishUnitEntity:
				killer_player_id = (source as SkirmishUnitEntity).owner_player_id
			handle_game_killed(animal, true, killer_player_id)
		return
	var state: UnitState = target.call("get_state") as UnitState
	if state != null:
		state.apply_damage(final_amount)


## Deterministic resource-node behavior tick (sheep wander, deer flee, boar
## attacks, berry regrow) running before worker ticks so a boar can interrupt a
## harvester. Also sweeps nodes whose stage transition still needs world work.
func _tick_resource_nodes(delta: float) -> void:
	var nodes: Array[ResourceNodeEntity] = []
	for entity: Node3D in _entities.values():
		if entity is ResourceNodeEntity:
			nodes.append(entity as ResourceNodeEntity)
	if nodes.is_empty():
		return
	var units: Array = []
	for entity: Node3D in _entities.values():
		if entity is SkirmishUnitEntity and (entity as SkirmishUnitEntity).is_alive():
			units.append(entity)
	var map_context: Dictionary = {
		"bounds": get_bounds(),
		"is_dry": Callable(self, "_is_resource_position_dry"),
		"ground_height": Callable(self, "_ground_height_at"),
	}
	for node: ResourceNodeEntity in nodes:
		if not is_instance_valid(node):
			continue
		node.advance_behavior(delta, units, map_context)
		if node.awaiting_felling():
			handle_tree_felled(node)
			continue
		handle_game_killed(node, false, 0)
		if node.consume_regrow_event():
			_on_berry_bush_regrown(node)
	_tick_livestock(delta, nodes, units)


## Livestock pass: mirrors carried sheep onto their carrier every tick and, on
## the 0.5 s ownership cadence, awards each live free sheep to the nearest
## active nation (with hysteresis; carried sheep stay with the carrier's side).
func _tick_livestock(delta: float, nodes: Array, units: Array) -> void:
	_sync_carried_livestock_nodes(units)
	_livestock_tick_accum += maxf(delta, 0.0)
	if _livestock_tick_accum + 0.000001 < LivestockRules.OWNERSHIP_TICK_INTERVAL:
		return
	_livestock_tick_accum = 0.0
	var player_ids: Array[int] = _livestock_player_ids()
	for raw_node: Variant in nodes:
		if not (raw_node is ResourceNodeEntity):
			continue
		var sheep: ResourceNodeEntity = raw_node as ResourceNodeEntity
		if not is_instance_valid(sheep) or _entities.get(sheep.entity_id) != sheep:
			continue
		if sheep.resource_kind != &"sheep" or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE:
			continue
		if sheep.is_carried():
			var carrier: Node3D = sheep.get_carrier()
			if carrier is SkirmishUnitEntity:
				var carrier_unit: SkirmishUnitEntity = carrier as SkirmishUnitEntity
				if carrier_unit.is_alive() and carrier_unit.is_carrying_sheep():
					_apply_livestock_owner(sheep, carrier_unit.owner_player_id)
				else:
					_drop_carried_sheep(carrier_unit)
			continue
		if sheep.has_method("is_sheep_distressed") and sheep.is_sheep_distressed():
			continue
		if player_ids.is_empty():
			continue
		var distances: Dictionary = {}
		for player_id: int in player_ids:
			var nearest: float = _nearest_owned_livestock_distance(
				player_id, sheep.global_position, sheep.entity_id
			)
			if nearest >= 0.0:
				distances[player_id] = nearest
		var chosen: int = LivestockRules.choose_owner(sheep.get_owner_player_id(), distances)
		if chosen != sheep.get_owner_player_id():
			_apply_livestock_owner(sheep, chosen)


## Sorted ids of every active player (multi-player safe: uses Agent M's
## get_active_player_ids() once present, else the configured economies).
func _livestock_player_ids() -> Array[int]:
	var result: Array[int] = []
	if has_method("get_active_player_ids"):
		var raw: Variant = call("get_active_player_ids")
		if raw is Array:
			for raw_id: Variant in raw as Array:
				var parsed: int = int(raw_id)
				if parsed > 0 and not result.has(parsed):
					result.append(parsed)
	if result.is_empty():
		for raw_key: Variant in _economies.keys():
			var parsed_key: int = int(raw_key)
			if parsed_key > 0 and not result.has(parsed_key):
				result.append(parsed_key)
	result.sort()
	return result


## Team-aware hostility (delegates to Agent M's is_hostile() when available).
func _livestock_is_hostile(first_player_id: int, second_player_id: int) -> bool:
	if first_player_id <= 0 or second_player_id <= 0:
		return false
	if has_method("is_hostile"):
		return bool(call("is_hostile", first_player_id, second_player_id))
	return first_player_id != second_player_id


## Planar distance from [param from] to the nearest alive building or unit
## owned by [param player_id]; -1.0 when that player owns nothing alive.
func _nearest_owned_livestock_distance(
	player_id: int, from: Vector3, _sheep_entity_id: int = 0
) -> float:
	var best: float = INF
	for entity: Node3D in _entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if entity is BuildingEntity:
			var building: BuildingEntity = entity as BuildingEntity
			if building.owner_player_id == player_id and building.is_alive():
				best = minf(best, _planar_distance_xz(from, building.global_position))
		elif entity is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
			if unit.owner_player_id == player_id and unit.is_alive():
				best = minf(best, _planar_distance_xz(from, unit.global_position))
	return best if is_finite(best) else -1.0


func _livestock_owner_color(player_id: int) -> Color:
	for method_name: StringName in [&"get_player_team_color", &"get_player_color"]:
		if has_method(method_name):
			var raw: Variant = call(method_name, player_id)
			if raw is Color:
				return raw as Color
	return TeamColors.get_team_color(player_id)


func _livestock_owner_name(player_id: int) -> String:
	for method_name: StringName in [&"get_player_display_name", &"get_player_name"]:
		if has_method(method_name):
			var raw: Variant = call(method_name, player_id)
			if raw is String and not (raw as String).is_empty():
				return raw as String
	return "Player %d" % player_id


func _is_livestock_human_player(player_id: int) -> bool:
	if player_id <= 0:
		return false
	if has_method("is_ai_player"):
		return not bool(call("is_ai_player", player_id))
	return not (_ai_enabled and player_id == ENEMY_ID)


## Applies an ownership change to [param sheep]: entity signal + tint, world
## signal, then optional claim feedback to the affected human players.
func _apply_livestock_owner(sheep: ResourceNodeEntity, new_owner: int) -> void:
	if sheep == null or not is_instance_valid(sheep):
		return
	var normalized: int = maxi(new_owner, 0)
	var previous: int = sheep.get_owner_player_id()
	if previous == normalized:
		return
	sheep.set_owner_player_id(normalized)
	if normalized > 0:
		var owner_color: Color = _livestock_owner_color(normalized)
		if not owner_color.is_equal_approx(TeamColors.get_team_color(normalized)):
			sheep.set_owner_color(owner_color)
	livestock_owner_changed.emit(sheep.entity_id, previous, normalized)
	if _is_livestock_human_player(normalized):
		_emit_feedback(normalized, "Your nation claims a sheep.", false)
	if previous > 0 and _is_livestock_human_player(previous):
		_emit_feedback(
			previous, "A sheep was claimed by %s." % _livestock_owner_name(normalized), false
		)


func _is_sheep_targeted_for_carry(sheep_entity_id: int) -> bool:
	for entity: Node3D in _entities.values():
		if not (entity is SkirmishUnitEntity):
			continue
		var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		if (
			unit.is_alive()
			and unit.get_worker_task() == SkirmishUnitEntity.TASK_CARRY
			and unit.get_task_target_id() == sheep_entity_id
		):
			return true
	return false


## First eligible worker in input order wins ties (strict planar comparison).
func _nearest_unit_to_position(
	units: Array[SkirmishUnitEntity], from: Vector3
) -> SkirmishUnitEntity:
	var best: SkirmishUnitEntity = null
	var best_distance: float = INF
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit):
			continue
		var distance: float = _planar_distance_xz(unit.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = unit
	return best


func _tick_carry_task(unit: SkirmishUnitEntity, delta: float) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return
	if unit.is_carrying_sheep():
		unit.order_stop()
		return
	var sheep: ResourceNodeEntity = get_resource_node_by_id(unit.get_task_target_id())
	if (
		sheep == null or sheep.resource_kind != &"sheep" or not sheep.is_alive()
		or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried()
	):
		unit.order_stop()
		return
	var arrived: bool = false
	if unit.has_move_via():
		# Dry-land detour waypoint (lake/river); resume straight approach once done.
		if unit.advance_towards(unit.peek_move_via(), 0.15, delta):
			unit.pop_move_via()
		snap_unit_to_ground(unit)
		if unit.has_move_via():
			return
		arrived = (
			_planar_distance_xz(unit.global_position, sheep.global_position)
			<= LivestockRules.CARRY_PICKUP_DISTANCE
		)
	else:
		arrived = unit.advance_towards(
			sheep.global_position, LivestockRules.CARRY_PICKUP_DISTANCE, delta
		)
		snap_unit_to_ground(unit)
	if (
		not arrived
		and _planar_distance_xz(unit.global_position, sheep.global_position)
		> LivestockRules.CARRY_PICKUP_DISTANCE
	):
		return
	# Re-check the sheep: it may have died or been picked up during the walk.
	if (
		not sheep.is_alive() or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE
		or sheep.is_carried()
	):
		unit.order_stop()
		return
	var owner_id: int = sheep.get_owner_player_id()
	sheep.set_carried_by(unit)
	unit.set_carried_sheep_id(sheep.entity_id)
	unit.order_stop()
	if owner_id == 0 or not _livestock_is_hostile(unit.owner_player_id, owner_id):
		_apply_livestock_owner(sheep, unit.owner_player_id)
	_sync_carried_sheep_node(sheep, unit)


## Mirrors every carried sheep to its carrier's transform and recovers stale
## links (dead/freed carrier, sheep already unlinked or turned carcass).
func _sync_carried_livestock_nodes(units: Array) -> void:
	for raw_unit: Variant in units:
		if not (raw_unit is SkirmishUnitEntity):
			continue
		var carrier: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
		if not is_instance_valid(carrier):
			continue
		var carried_id: int = carrier.get_carried_sheep_id()
		if carried_id <= 0:
			continue
		var sheep: ResourceNodeEntity = get_resource_node_by_id(carried_id)
		if (
			sheep == null or not is_instance_valid(sheep) or sheep.resource_kind != &"sheep"
			or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE
			or not carrier.is_alive() or not carrier.is_carrying_sheep()
		):
			carrier.clear_carried_sheep()
			continue
		if not sheep.is_carried():
			_drop_carried_sheep(carrier)
			continue
		if sheep.get_carrier_entity_id() != carrier.entity_id:
			carrier.clear_carried_sheep()
			continue
		_sync_carried_sheep_node(sheep, carrier)


func _sync_carried_sheep_node(sheep: ResourceNodeEntity, carrier: SkirmishUnitEntity) -> void:
	if sheep == null or carrier == null:
		return
	if not is_instance_valid(sheep) or not is_instance_valid(carrier):
		return
	sheep.global_position = carrier.global_position
	sheep.rotation.y = carrier.global_rotation.y
	sheep.set_moving_this_tick(carrier.is_moving())


## Sets a carried sheep down just in front of [param unit] (clamped inside the
## playfield and onto dry land, else at the carrier's feet), re-homes it and
## claims it for the carrier when it was wild or hostile-owned.
func _drop_carried_sheep(unit: SkirmishUnitEntity) -> ResourceNodeEntity:
	if unit == null or not is_instance_valid(unit):
		return null
	var carried_id: int = unit.get_carried_sheep_id()
	unit.clear_carried_sheep()
	if carried_id <= 0:
		return null
	var sheep: ResourceNodeEntity = get_resource_node_by_id(carried_id)
	if sheep == null or not is_instance_valid(sheep):
		return null
	var carrier_pos: Vector3 = unit.global_position
	if not sheep.is_carried():
		# Already released (e.g. carcass): never reposition a dead animal.
		if sheep.resource_kind == &"sheep" and sheep.get_stage() == ResourceNodeEntity.STAGE_ALIVE:
			sheep.set_home_position(sheep.global_position)
		return sheep
	var drop_pos: Vector3 = LivestockRules.get_drop_position(
		carrier_pos, unit.global_rotation.y, LivestockRules.CARRY_DROP_DISTANCE
	)
	var bounds: Rect2 = get_bounds()
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		drop_pos = _clamp_to_bounds(drop_pos, MOVE_BOUNDS_INSET)
	drop_pos.y = _ground_height_at(drop_pos.x, drop_pos.z)
	if not _is_resource_position_dry(drop_pos.x, drop_pos.z):
		drop_pos = Vector3(
			carrier_pos.x, _ground_height_at(carrier_pos.x, carrier_pos.z), carrier_pos.z
		)
	sheep.global_position = drop_pos
	sheep.clear_carried_by()
	sheep.set_home_position(drop_pos)
	var owner_id: int = sheep.get_owner_player_id()
	if owner_id == 0 or _livestock_is_hostile(unit.owner_player_id, owner_id):
		_apply_livestock_owner(sheep, unit.owner_player_id)
	return sheep


func _drop_all_carried_sheep() -> void:
	for entity: Node3D in _entities.values():
		if entity is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
			if is_instance_valid(unit) and unit.get_carried_sheep_id() > 0:
				_drop_carried_sheep(unit)


func _is_resource_position_dry(x: float, z: float) -> bool:
	if is_water_position(x, z, 0.05):
		return false
	return not is_position_blocked_by_wall(x, z, 0.3)


func is_naval_unit(unit: Node3D) -> bool:
	if unit is SkirmishUnitEntity:
		return (unit as SkirmishUnitEntity).is_naval()
	return false


func _tick_towers(delta: float) -> void:
	for key: int in _tower_cooldowns.keys():
		_tower_cooldowns[key] = maxf(float(_tower_cooldowns[key]) - delta, 0.0)
	var buildings: Array[BuildingEntity] = []
	for entity: Node3D in _entities.values():
		if entity is BuildingEntity:
			buildings.append(entity as BuildingEntity)
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if building.is_upgrading():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null or building.get_attack_damage() <= 0.0 or definition.attack_range <= 0.0:
			continue
		var cooldown: float = float(_tower_cooldowns.get(building.entity_id, 0.0))
		if cooldown > 0.0:
			continue
		var target: SkirmishUnitEntity = _find_nearest_hostile_unit(
			building.owner_player_id, building.global_position, definition.attack_range
		)
		if target == null:
			continue
		_tower_cooldowns[building.entity_id] = definition.attack_interval
		_apply_damage_to_entity(target, building.get_attack_damage())
		if not _is_match_live():
			return


func _tick_healing(delta: float) -> void:
	var buildings: Array[BuildingEntity] = []
	for entity: Node3D in _entities.values():
		if entity is BuildingEntity:
			buildings.append(entity as BuildingEntity)
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null or definition.heal_per_second <= 0.0:
			continue
		var amount: float = definition.heal_per_second * delta
		for unit: SkirmishUnitEntity in get_units(building.owner_player_id):
			if _planar_distance_xz(unit.global_position, building.global_position) > HEAL_RADIUS:
				continue
			if unit.get_health() < unit.get_max_health():
				unit.get_state().heal(amount)


func _find_nearest_hostile_unit(player_id: int, from: Vector3, max_range: float) -> SkirmishUnitEntity:
	var best: SkirmishUnitEntity = null
	var best_distance: float = max_range + 0.0001
	for hostile_id: int in get_hostile_player_ids(player_id):
		for unit: SkirmishUnitEntity in get_units(hostile_id):
			var distance: float = _planar_distance_xz(unit.global_position, from)
			if distance <= best_distance:
				best_distance = distance
				best = unit
	return best


# --- Internal hooks used by worker service and runtime entities -------------

## Returns true when a unit body of [param radius] centred at (x, z) overlaps
## an alive, completed building with [member BuildingDefinition.blocks_movement]
## (own and enemy walls both block; unfinished wall sites do not).
func is_position_blocked_by_wall(x: float, z: float, radius: float = UNIT_BODY_RADIUS) -> bool:
	for entity: Node3D in _entities.values():
		if not (entity is BuildingEntity):
			continue
		var building: BuildingEntity = entity as BuildingEntity
		if not building.is_alive() or not building.is_constructed():
			continue
		if building.definition == null or not building.definition.blocks_movement:
			continue
		var half: Vector2 = building.definition.footprint * 0.5
		if (
			absf(x - building.global_position.x) <= half.x + radius
			and absf(z - building.global_position.z) <= half.y + radius
		):
			return true
	return false


## Unified movement blocker for [param domain]: land units are blocked by
## walls and water; ships are blocked by everything that is not lake water.
func is_position_blocked_for_unit(
	x: float, z: float, radius: float = UNIT_BODY_RADIUS, domain: StringName = &"land"
) -> bool:
	if domain == &"naval":
		return not is_naval_water_position(x, z, SHIP_WATER_MARGIN)
	return is_position_blocked_by_wall(x, z, radius) or is_water_position(x, z, -0.25)


func snap_unit_to_ground(unit: SkirmishUnitEntity) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var clamped: Vector3 = _clamp_to_bounds(unit.global_position, MOVE_BOUNDS_INSET)
	if unit.is_naval():
		unit.global_position = Vector3(clamped.x, get_water_level(), clamped.z)
		return
	unit.global_position = Vector3(
		clamped.x, _ground_height_at(clamped.x, clamped.z), clamped.z
	)


func deposit_resource(player_id: int, kind: StringName, amount: int) -> void:
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or amount <= 0:
		return
	inventory.add(kind, amount)


func handle_resource_node_depleted(node: ResourceNodeEntity, player_id: int = 0) -> void:
	if node == null or not is_instance_valid(node):
		return
	if _entities.get(node.entity_id) != node:
		return
	if node.is_fellable():
		# Trees only ever leave the world by being felled into a log pile.
		handle_tree_felled(node)
		return
	if node.can_regrow() and node.begin_regrow():
		# Berry bushes survive picking: the entity stays and regrows later.
		node.set_selected(false)
		var bush_pos: Vector3 = _ground_position(node.global_position)
		berry_bush_depleted.emit(node.entity_id, bush_pos)
		EventBus.publish(&"berry_bush_depleted", {
			"node_id": node.entity_id,
			"position": bush_pos,
		})
		if player_id != 0:
			_emit_feedback(player_id, HarvestState.BERRY_DEPLETED_FEEDBACK, false)
		return
	node.set_selected(false)
	_entities.erase(node.entity_id)
	entity_removed.emit(node.entity_id)
	node.queue_free()


## Fells a tree exactly once: emits tree_felled before removal, removes the
## tree, spawns a Log Pile at the same ground position carrying the species
## wood yield, and retargets every gatherer/deliverer of the tree to the pile.
## Returns the spawned log pile (null when the node is not a registered tree).
func handle_tree_felled(node: ResourceNodeEntity) -> ResourceNodeEntity:
	if node == null or not is_instance_valid(node):
		return null
	if _entities.get(node.entity_id) != node or not node.is_fellable():
		return null
	var tree_id: int = node.entity_id
	var ground_pos: Vector3 = _ground_position(node.global_position)
	var variant: StringName = node.get_variant()
	var wood_amount: int = maxi(node.get_yield_amount(), 0)
	_last_felled_variant = variant
	tree_felled.emit(tree_id, ground_pos, variant)
	node.set_selected(false)
	_entities.erase(tree_id)
	entity_removed.emit(tree_id)
	node.queue_free()
	var log_pile: ResourceNodeEntity = null
	if wood_amount > 0:
		log_pile = _spawn_resource_node(&"logs", wood_amount, Vector2(ground_pos.x, ground_pos.z), variant)
		for entity: Node3D in _entities.values():
			if entity is SkirmishUnitEntity:
				var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
				var task: StringName = unit.get_worker_task()
				if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
					continue
				if unit.get_task_target_id() == tree_id:
					unit.retarget_gather_node(log_pile.entity_id)
	EventBus.publish(&"tree_felled", {
		"node_id": tree_id,
		"variant": variant,
		"position": ground_pos,
		"log_pile_id": log_pile.entity_id if log_pile != null else 0,
		"wood_amount": wood_amount,
	})
	return log_pile


## Reports an animal death (worker slaughter/hunt or combat kill). Emits
## animal_killed once per animal, stops its attackers and sends feedback.
## Returns true when this call handled the kill.
func handle_game_killed(node: ResourceNodeEntity, by_combat: bool, killer_player_id: int = 0) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if _entities.get(node.entity_id) != node:
		return false
	if not node.consume_kill_event():
		return false
	var kind: StringName = node.resource_kind
	var ground_pos: Vector3 = _ground_position(node.global_position)
	_clear_attackers_of(node.entity_id)
	if kind == &"sheep":
		# A sheep killed while linked to a carrier must free the worker's hands.
		for entity: Node3D in _entities.values():
			if entity is SkirmishUnitEntity:
				var carrier: SkirmishUnitEntity = entity as SkirmishUnitEntity
				if carrier.get_carried_sheep_id() == node.entity_id:
					carrier.clear_carried_sheep()
	animal_killed.emit(node.entity_id, kind, ground_pos, by_combat)
	EventBus.publish(&"animal_killed", {
		"node_id": node.entity_id,
		"kind": kind,
		"position": ground_pos,
		"by_combat": by_combat,
		"killer_player_id": killer_player_id,
	})
	if killer_player_id != 0:
		_emit_feedback(killer_player_id, HarvestState.get_kill_feedback(kind, by_combat), false)
	return true


## Emits harvest_strike for chop/slaughter/hunt strike batches (FX/audio hook).
func report_harvest_strikes(node: ResourceNodeEntity, strikes: int) -> void:
	if node == null or not is_instance_valid(node) or strikes <= 0:
		return
	if _entities.get(node.entity_id) != node:
		return
	var strike_kind: StringName = HarvestState.get_strike_kind_for_kind(node.resource_kind)
	if strike_kind == &"":
		return
	var ground_pos: Vector3 = _ground_position(node.global_position)
	var hits: Vector2i = node.get_stage_hits()
	harvest_strike.emit(
		node.entity_id, node.resource_kind, strike_kind, hits.x, hits.y, ground_pos
	)
	EventBus.publish(&"harvest_strike", {
		"node_id": node.entity_id,
		"kind": node.resource_kind,
		"stage": node.get_stage(),
		"strike_kind": strike_kind,
		"hits_done": hits.x,
		"hits_total": hits.y,
		"position": ground_pos,
	})


func _on_berry_bush_regrown(node: ResourceNodeEntity) -> void:
	if node == null or not is_instance_valid(node) or _entities.get(node.entity_id) != node:
		return
	var ground_pos: Vector3 = _ground_position(node.global_position)
	berry_bush_regrown.emit(node.entity_id, ground_pos)
	EventBus.publish(&"berry_bush_regrown", {
		"node_id": node.entity_id,
		"position": ground_pos,
	})


func _ground_position(position: Vector3) -> Vector3:
	return Vector3(position.x, _ground_height_at(position.x, position.z), position.z)


## Handles a Field being harvested clean: emits field_depleted once per cycle,
## publishes the EventBus topic, gives afford/need feedback and immediately
## tries to start the wood-funded replant (which may begin the same tick).
func handle_field_depleted(building: BuildingEntity, _player_id: int) -> void:
	if building == null or not is_instance_valid(building):
		return
	if _entities.get(building.entity_id) != building:
		return
	if not building.is_alive() or not building.is_field():
		return
	var field_state: FieldState = building.get_field_state()
	if field_state == null or not field_state.is_depleted():
		return
	if _field_depletion_notified.has(building.entity_id):
		return
	_field_depletion_notified[building.entity_id] = true
	var owner_id: int = building.owner_player_id
	var cost: int = field_state.get_renew_wood_cost()
	building.apply_field_visual(field_state.get_state())
	field_depleted.emit(building)
	EventBus.publish(&"field_depleted", {
		"building_id": building.definition.building_id,
		"entity_id": building.entity_id,
		"player_id": owner_id,
		"position": _ground_position(building.global_position),
		"capacity": field_state.get_capacity(),
		"renew_wood_cost": cost,
	})
	var inventory: ResourceInventory = _economies.get(owner_id) as ResourceInventory
	var affordable: bool = inventory != null and inventory.can_afford_cost({"wood": cost})
	if affordable:
		_emit_feedback(owner_id, "Field harvested clean. Replanting for %d wood" % cost, false)
	else:
		_emit_feedback(owner_id, "Field exhausted. Not enough wood to replant (needs %d wood)." % cost, true)
	_try_start_field_renew(building, field_state)


func handle_building_completed(building: BuildingEntity) -> void:
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return
	var chain_builders: Array[SkirmishUnitEntity] = _collect_builders_of(building.entity_id)
	_clear_builders_of(building.entity_id)
	_push_units_out_of_completed_wall(building)
	_continue_wall_chains(chain_builders, building.entity_id)
	_emit_population_changed(building.owner_player_id)
	if building.is_field():
		if building.get_field_state() == null:
			building.ensure_field_state(true)
		var field_state: FieldState = building.get_field_state()
		if field_state != null:
			field_state.fill()
			building.apply_field_visual(field_state.get_state())
			_field_depletion_notified.erase(building.entity_id)
	building_completed.emit(building)
	_emit_feedback(building.owner_player_id, "%s completed." % building.get_display_name(), false)


func _on_unit_died(unit: SkirmishUnitEntity) -> void:
	if unit == null or _entities.get(unit.entity_id) != unit:
		return
	_clear_auto_attack(unit.entity_id)
	_blocked_attack_time.erase(unit.entity_id)
	_wall_chain_queues.erase(unit.entity_id)
	_drop_carried_sheep(unit)
	if _conversion_service != null:
		_conversion_service.notify_unit_removed(unit.entity_id)
	_clear_attackers_of(unit.entity_id)
	unit.set_selected(false)
	var was_hero: bool = unit.has_meta(&"is_hero")
	var dead_hero_id: StringName = &""
	var dead_hero_owner: int = unit.owner_player_id
	if was_hero:
		var raw_hero_id: Variant = unit.get_meta(&"hero_id", &"")
		if raw_hero_id is StringName:
			dead_hero_id = raw_hero_id as StringName
		elif raw_hero_id is String:
			dead_hero_id = StringName(raw_hero_id as String)
		if is_heroes_enabled():
			_hero_respawn_timers[dead_hero_owner] = SkirmishHeroRules.HERO_RESPAWN_SECONDS
	_entities.erase(unit.entity_id)
	entity_removed.emit(unit.entity_id)
	_emit_population_changed(unit.owner_player_id)
	unit.queue_free()
	if was_hero and _is_match_live():
		hero_died.emit(dead_hero_owner, dead_hero_id)
		_refresh_eliminations_and_victory()
		return
	_refresh_eliminations_and_victory()


func _on_building_died(building: BuildingEntity) -> void:
	if building == null or _entities.get(building.entity_id) != building:
		return
	_clear_attackers_of(building.entity_id)
	_production_service.clear(building.entity_id)
	if _rally_points.has(building.entity_id):
		_rally_points.erase(building.entity_id)
		rally_point_changed.emit(building.entity_id, Vector3.INF)
	_tower_cooldowns.erase(building.entity_id)
	_field_depletion_notified.erase(building.entity_id)
	building.cancel_upgrade()
	building.set_selected(false)
	_entities.erase(building.entity_id)
	entity_removed.emit(building.entity_id)
	_emit_population_changed(building.owner_player_id)
	var was_town_center: bool = (
		building.definition != null and building.definition.building_id == &"building.town_center"
	)
	var owner_id: int = building.owner_player_id
	building.queue_free()
	_refresh_eliminations_and_victory()
	# Legacy no-roster 2-player matches keep the original town-center-destruction
	# victory rule so existing 2p behavior stays identical. Roster/team worlds
	# use strict last-team-with-entities elimination above.
	if was_town_center and _roster == null and _is_match_live():
		var legacy_winner: int = get_opposing_player_id(owner_id)
		if legacy_winner > 0:
			_end_match(legacy_winner)


func _clear_builders_of(building_entity_id: int) -> void:
	for entity: Node3D in _entities.values():
		if entity is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
			if unit.get_worker_task() == SkirmishUnitEntity.TASK_BUILD and unit.get_task_target_id() == building_entity_id:
				unit.order_stop()


func _consume_worker_for_drill(worker: SkirmishUnitEntity) -> void:
	# No death event: the Worker leaves the roster alive to become a soldier.
	_clear_auto_attack(worker.entity_id)
	_blocked_attack_time.erase(worker.entity_id)
	if _conversion_service != null:
		_conversion_service.notify_unit_removed(worker.entity_id)
	_clear_attackers_of(worker.entity_id)
	_drop_carried_sheep(worker)
	worker.order_stop()
	worker.set_selected(false)
	_entities.erase(worker.entity_id)
	_emit_population_changed(worker.owner_player_id)
	entity_removed.emit(worker.entity_id)
	worker.queue_free()
	_refresh_eliminations_and_victory()


func _upgrade_error_message(reason: StringName, target_id: StringName = &"") -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Select your own building."
		&"not_constructed":
			return "That building is still under construction."
		&"already_upgrading":
			return "That building is already upgrading."
		&"no_upgrade":
			return "That building cannot be upgraded."
		&"age_locked":
			return _age_locked_message(target_id)
		&"not_enough_resources":
			return "Not enough resources to upgrade."
	return "Cannot upgrade that building."


func _specialization_error_message(reason: StringName) -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Select your own Worker."
		&"not_worker":
			return "Only Workers can be specialized."
		&"unknown_specialization":
			return "Unknown specialization."
		&"already_specialized":
			return "That Worker is already specialized."
		&"not_enough_resources":
			return "Not enough resources to specialize."
	return "Cannot specialize that Worker."


func _drill_error_message(reason: StringName, unit_id: StringName = &"") -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Select your own Worker and building."
		&"not_worker":
			return "Only Workers can enter drill."
		&"not_constructed":
			return "That building is still under construction."
		&"cannot_train":
			return "That building cannot drill this unit."
		&"age_locked":
			return _age_locked_message(unit_id)
		&"queue_full":
			return "Production queue is full."
		&"population_cap":
			return "Population cap reached."
		&"not_enough_resources":
			return "Not enough resources for drill."
	return "Cannot drill that unit."


func _clear_attackers_of(target_entity_id: int) -> void:
	for entity: Node3D in _entities.values():
		if entity is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
			if unit.get_worker_task() == SkirmishUnitEntity.TASK_ATTACK and unit.get_task_target_id() == target_entity_id:
				unit.order_stop()


func _on_conversion_started(priest_entity_id: int, target_entity_id: int, owner_player_id: int) -> void:
	var priest: SkirmishUnitEntity = get_unit_by_id(priest_entity_id)
	var target: SkirmishUnitEntity = get_unit_by_id(target_entity_id)
	EventBus.publish(&"unit_conversion_started", {
		"priest_entity_id": priest_entity_id,
		"target_entity_id": target_entity_id,
		"owner_player_id": owner_player_id,
	})
	unit_conversion_started.emit(priest, target)
	_emit_feedback(
		owner_player_id, "Priest is converting %s." % _unit_display_name(target_entity_id), false
	)


func _on_conversion_completed(
	target_entity_id: int, from_player_id: int, to_player_id: int, duration_seconds: float
) -> void:
	var unit: SkirmishUnitEntity = get_unit_by_id(target_entity_id)
	if unit == null:
		return
	_transfer_converted_owner(unit, to_player_id)
	var unit_name: String = unit.get_display_name()
	EventBus.publish(&"unit_converted", {
		"entity_id": target_entity_id,
		"from_player_id": from_player_id,
		"to_player_id": to_player_id,
		"duration_seconds": duration_seconds,
		"world_position": unit.global_position,
	})
	unit_converted.emit(unit, from_player_id, to_player_id, duration_seconds)
	var seconds: int = int(roundf(duration_seconds))
	_emit_feedback(to_player_id, "%s converted to your side for %ds!" % [unit_name, seconds], false)
	_emit_feedback(from_player_id, "Your %s was converted by an enemy Priest!" % unit_name, true)


func _on_conversion_reverted(target_entity_id: int, to_player_id: int) -> void:
	var unit: SkirmishUnitEntity = get_unit_by_id(target_entity_id)
	if unit == null or not unit.is_alive():
		return
	var converter_id: int = unit.owner_player_id
	_transfer_converted_owner(unit, to_player_id)
	var unit_name: String = unit.get_display_name()
	EventBus.publish(&"unit_conversion_reverted", {
		"entity_id": target_entity_id,
		"from_player_id": converter_id,
		"to_player_id": to_player_id,
		"world_position": unit.global_position,
	})
	unit_conversion_reverted.emit(unit, to_player_id)
	_emit_feedback(to_player_id, "%s returned to your command." % unit_name, false)
	if converter_id != to_player_id:
		_emit_feedback(converter_id, "%s broke free and returned to the enemy." % unit_name, true)


func _on_conversion_cancelled(
	priest_entity_id: int, target_entity_id: int, owner_player_id: int, reason: StringName
) -> void:
	EventBus.publish(&"unit_conversion_cancelled", {
		"priest_entity_id": priest_entity_id,
		"target_entity_id": target_entity_id,
		"owner_player_id": owner_player_id,
		"reason": reason,
	})
	unit_conversion_cancelled.emit(priest_entity_id, target_entity_id, reason)
	_emit_feedback(
		owner_player_id,
		_conversion_cancel_message(reason),
		reason != ConversionRules.REASON_ORDER_CHANGED
	)


## Switches [param unit] to [param new_owner_player_id], clears its orders and
## refreshes both populations. Converted units count for the new owner.
func _transfer_converted_owner(unit: SkirmishUnitEntity, new_owner_player_id: int) -> void:
	var previous_owner: int = unit.owner_player_id
	_clear_auto_attack(unit.entity_id)
	_blocked_attack_time.erase(unit.entity_id)
	_drop_carried_sheep(unit)
	unit.set_owner_player_id(new_owner_player_id)
	_clear_attackers_of(unit.entity_id)
	if previous_owner != new_owner_player_id:
		_emit_population_changed(previous_owner)
		_emit_population_changed(new_owner_player_id)
		_refresh_eliminations_and_victory()


func _conversion_failure_message(reason: StringName) -> String:
	match reason:
		ConversionRules.REASON_INVALID_PRIEST:
			return "No Priest selected for conversion."
		ConversionRules.REASON_NOT_OWNER:
			return "You do not control that Priest."
		ConversionRules.REASON_PRIEST_DEAD:
			return "That Priest is dead."
		ConversionRules.REASON_NOT_A_PRIEST:
			return "Only Priests can convert units."
		ConversionRules.REASON_PRIEST_CHANNELING:
			return "That Priest is already channeling a conversion."
		ConversionRules.REASON_COOLDOWN:
			return "Priest ability is on cooldown."
		ConversionRules.REASON_INVALID_TARGET:
			return "Select an enemy unit to convert."
		ConversionRules.REASON_TARGET_NOT_ENEMY:
			return "Priest cannot convert that unit."
		ConversionRules.REASON_TARGET_DEAD:
			return "Target is already dead."
		ConversionRules.REASON_TARGET_NOT_CONVERTIBLE:
			return "Priest cannot convert that unit."
		ConversionRules.REASON_TARGET_RESERVED, ConversionRules.REASON_TARGET_CONVERTED:
			return "That unit is already being converted."
		ConversionRules.REASON_OUT_OF_RANGE:
			return "Target out of range."
		_:
			return "Conversion failed."


func _conversion_cancel_message(reason: StringName) -> String:
	match reason:
		ConversionRules.REASON_TARGET_OUT_OF_RANGE:
			return "Conversion cancelled: target left range."
		ConversionRules.REASON_TARGET_DIED:
			return "Conversion cancelled: target died."
		ConversionRules.REASON_PRIEST_DIED:
			return "Conversion cancelled: priest died."
		ConversionRules.REASON_TARGET_OWNER_CHANGED:
			return "Conversion cancelled: target changed sides."
		ConversionRules.REASON_ORDER_CHANGED:
			return "Conversion cancelled."
		_:
			return "Conversion cancelled."


func _end_match(winner_player_id: int, reason: StringName = &"") -> void:
	if _match_over:
		return
	_match_over = true
	_winner_player_id = winner_player_id
	_winner_team_id = get_player_team(winner_player_id) if winner_player_id > 0 else 0
	var resolved_reason: StringName = (
		reason if not String(reason).is_empty()
		else TerritoryVictoryRules.REASON_TOWN_CENTER_DESTROYED
	)
	if _territory_service.is_enabled():
		_territory_service.mark_finished(_winner_team_id, resolved_reason)
		_match_result = _territory_service.get_result(winner_player_id)
	else:
		_match_result = {
			"winner_player_id": winner_player_id,
			"winner_team_id": _winner_team_id,
			"reason": resolved_reason,
			"elapsed_seconds": 0.0,
			"team_scores": {},
			"sudden_death": false,
		}
	_drop_all_carried_sheep()
	match_ended.emit(winner_player_id)


# --- Territory, match clock, score and timer victory (P0-04) ----------------

## Places deterministic capture sites (derived from spawn layout/bounds) when
## territory is enabled. Legacy worlds stay inert: no sites, no timer, no score.
func _setup_territory() -> void:
	var options: Dictionary = get_territory_options()
	_territory_service.configure(self, bool(options[TerritoryService.OPTION_ENABLED]), options)
	if not _territory_service.is_enabled():
		return
	var spawns: Array[Vector3] = []
	for player_id: int in _active_player_ids:
		spawns.append(_spawn_position_for_player(player_id))
	var occupied: Array[Vector3] = []
	for entity: Node3D in _entities.values():
		if entity is ResourceNodeEntity or entity is BuildingEntity:
			occupied.append(entity.global_position)
	var placed: Array[Dictionary] = TerritoryPlacement.place_sites(
		_territory_service.get_definitions(),
		spawns,
		get_bounds(),
		Callable(self, "_is_capture_site_spot_valid"),
		occupied
	)
	for entry: Dictionary in placed:
		var definition: CaptureSiteDefinition = entry["definition"] as CaptureSiteDefinition
		var spot: Vector3 = entry["position"] as Vector3
		var pos: Vector3 = Vector3(spot.x, _ground_height_at(spot.x, spot.z), spot.z)
		_territory_service.add_site(definition, pos, 0)


## Walkability/clearance check used by deterministic site placement: centre and
## cardinal samples must be dry land inside bounds.
func _is_capture_site_spot_valid(x: float, z: float, radius: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return false
	var inset: float = maxf(2.0, radius * 0.6)
	if (
		x < bounds.position.x + inset or x > bounds.end.x - inset
		or z < bounds.position.y + inset or z > bounds.end.y - inset
	):
		return false
	if is_water_position(x, z, 0.25):
		return false
	var sample: float = maxf(radius * 0.5, 1.0)
	for offset: Vector2 in [
		Vector2(sample, 0.0), Vector2(-sample, 0.0),
		Vector2(0.0, sample), Vector2(0.0, -sample),
	]:
		if is_water_position(x + offset.x, z + offset.y, 0.1):
			return false
	return true


## Read-only snapshot of every placed capture site (empty when disabled).
func get_capture_sites() -> Array[Dictionary]:
	return _territory_service.get_sites()


## Read-only snapshot of one site, or {} when unknown/disabled.
func get_capture_site(site_id: StringName) -> Dictionary:
	return _territory_service.get_site(site_id)


func get_site_owner_team(site_id: StringName) -> int:
	return _territory_service.get_site_owner_team(site_id)


func get_site_capture_progress(site_id: StringName) -> float:
	return _territory_service.get_site_capture_progress(site_id)


func get_site_contested(site_id: StringName) -> bool:
	return _territory_service.is_site_contested(site_id)


func get_match_elapsed_seconds() -> float:
	if not _territory_service.is_enabled():
		return 0.0
	return _territory_service.get_elapsed_seconds()


func get_match_time_remaining() -> float:
	if not _territory_service.is_enabled():
		return 0.0
	return _territory_service.get_time_remaining()


func get_team_score(team_id: int) -> float:
	if not _territory_service.is_enabled():
		return 0.0
	return _territory_service.get_team_score(team_id)


## Result dictionary: {winner_player_id, winner_team_id, reason,
## elapsed_seconds, team_scores, sudden_death} (winner 0 / reason &"" while the
## match is still running).
func get_match_result() -> Dictionary:
	if not _match_result.is_empty():
		return _match_result.duplicate(true)
	var scores: Dictionary = (
		_territory_service.get_team_scores() if _territory_service.is_enabled() else {}
	)
	return {
		"winner_player_id": 0,
		"winner_team_id": 0,
		"reason": &"",
		"elapsed_seconds": get_match_elapsed_seconds(),
		"team_scores": scores,
		"sudden_death": is_sudden_death(),
	}


## Credits territory income trickle to one player's authoritative inventory.
func grant_territory_income(player_id: int, income: Dictionary) -> void:
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null:
		return
	for kind: StringName in [&"wood", &"gold", &"food"]:
		var raw_amount: Variant = income.get(String(kind), income.get(kind, 0))
		if raw_amount is int or raw_amount is float:
			var amount: int = int(raw_amount)
			if amount > 0:
				inventory.add(kind, amount)


func _on_capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int) -> void:
	capture_site_owner_changed.emit(site_id, owner_team, capturing_team)


func _on_capture_site_contested_changed(site_id: StringName, contested: bool) -> void:
	capture_site_contested_changed.emit(site_id, contested)


func _on_territory_score_changed(team_id: int, score: float) -> void:
	match_score_changed.emit(team_id, score)


func _on_territory_time_warning(seconds_remaining: float) -> void:
	match_time_warning.emit(seconds_remaining)


func _on_territory_victory_decided(winner_team_id: int, reason: StringName) -> void:
	var winner_id: int = _winner_player_for_team(winner_team_id)
	if winner_id > 0:
		_end_match(winner_id, reason)


## Marks any active player with zero alive units/buildings as eliminated and
## emits player_eliminated once per player (sorted id order). Ends the match
## when only one team still owns any entity; winner is the lowest human id of
## that team (else its lowest member id).
func _refresh_eliminations_and_victory() -> void:
	if not _match_started or _match_over:
		return
	for player_id: int in _active_player_ids:
		if _eliminated_players.has(player_id):
			continue
		if _player_has_alive_entity(player_id):
			continue
		_eliminated_players[player_id] = true
		player_eliminated.emit(player_id)
	var living_teams: Dictionary = {}
	for player_id: int in _active_player_ids:
		if _eliminated_players.has(player_id):
			continue
		living_teams[get_player_team(player_id)] = true
	if living_teams.size() != 1:
		return
	var winning_team: int = int(living_teams.keys()[0])
	var winner_id: int = _winner_player_for_team(winning_team)
	if winner_id > 0:
		_end_match(winner_id)


func _player_has_alive_entity(player_id: int) -> bool:
	for entity: Node3D in _entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if not (entity is SkirmishUnitEntity or entity is BuildingEntity):
			continue
		if int(entity.get("owner_player_id")) != player_id:
			continue
		if bool(entity.call("is_alive")):
			return true
	return false


func _winner_player_for_team(team_id: int) -> int:
	var members: Array[int] = []
	for player_id: int in _active_player_ids:
		if get_player_team(player_id) == team_id:
			members.append(player_id)
	if members.is_empty():
		return 0
	members.sort()
	if _roster != null:
		var human_ids: Array[int] = _roster.get_human_player_ids()
		for player_id: int in members:
			if human_ids.has(player_id):
				return player_id
	return members[0]


# --- Nation heroes (server-authoritative) -----------------------------------

## True when the match was configured to spawn nation heroes at start.
func is_heroes_enabled() -> bool:
	return bool(_match_options.get("heroes_enabled", false))


## True when [param unit] is a spawned nation hero.
func is_hero_unit(unit: SkirmishUnitEntity) -> bool:
	return unit != null and is_instance_valid(unit) and unit.has_meta(&"is_hero")


## Hero definition belonging to [param player_id]'s nation (null when none).
func get_player_hero_definition(player_id: int) -> HeroDefinition:
	return NationHeroCatalog.get_nation_hero_definition(get_player_nation(player_id))


## Alive hero unit owned by [param player_id], or null (dead / not spawned).
func get_hero_unit(player_id: int) -> SkirmishUnitEntity:
	var best_id: int = 0
	for entity: Node3D in _entities.values():
		if not (entity is SkirmishUnitEntity):
			continue
		var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		if unit.owner_player_id != player_id or not unit.is_alive() or not is_hero_unit(unit):
			continue
		if best_id == 0 or unit.entity_id < best_id:
			best_id = unit.entity_id
	return get_unit_by_id(best_id) if best_id > 0 else null


## Seconds until [param player_id]'s fallen hero respawns (0 when not waiting).
func get_hero_respawn_remaining(player_id: int) -> float:
	return maxf(float(_hero_respawn_timers.get(player_id, 0.0)), 0.0)


## Applies one frame of third-person hero input. [param move_direction] is the
## world-space XZ wish direction (clamped to unit length), [param look_direction]
## the camera aim used for facing, [param delta] clamped by SkirmishHeroRules.
## Moving cancels attacks/auto-attack; standing still lets auto-attack run.
func request_hero_move_input(
	player_id: int,
	hero_entity_id: int,
	move_direction: Vector3,
	look_direction: Vector3,
	delta: float,
	sprint: bool = false
) -> bool:
	if not _is_match_live():
		return false
	var hero: SkirmishUnitEntity = _owned_hero_unit(player_id, hero_entity_id)
	if hero == null:
		return false
	var step_delta: float = SkirmishHeroRules.sanitize_input_delta(delta)
	if step_delta <= 0.0:
		return false
	var input_direction: Vector3 = SkirmishHeroRules.sanitize_move_direction(move_direction)
	var look: Vector3 = SkirmishHeroRules.sanitize_look_direction(look_direction)
	if input_direction == Vector3.ZERO:
		if hero.get_task() == SkirmishUnitEntity.TASK_MOVE:
			hero.order_stop()
		elif hero.get_task() == SkirmishUnitEntity.TASK_IDLE and hero.is_moving():
			hero.order_stop()
		if look != Vector3.ZERO and hero.get_task() != SkirmishUnitEntity.TASK_ATTACK:
			hero.rotation.y = SkirmishHeroRules.get_facing_yaw(look)
		return true
	_clear_auto_attack(hero.entity_id)
	_blocked_attack_time.erase(hero.entity_id)
	if hero.get_task() != SkirmishUnitEntity.TASK_IDLE:
		hero.order_stop()
	var speed_multiplier: float = SkirmishHeroRules.get_sprint_multiplier(sprint)
	var step: float = hero.get_move_speed() * speed_multiplier * step_delta
	var destination: Vector3 = _clamp_to_bounds(
		hero.global_position + input_direction * maxf(step, 0.0001), MOVE_BOUNDS_INSET
	)
	hero.advance_towards(destination, 0.0, step_delta * speed_multiplier)
	clamp_entity_to_bounds(hero, MOVE_BOUNDS_INSET)
	snap_unit_to_ground(hero)
	if look != Vector3.ZERO:
		hero.rotation.y = SkirmishHeroRules.get_facing_yaw(look)
	return true


## Nearest hostile entity (unit, building or wild animal) in reach of the hero
## for a third-person strike, preferring targets inside the camera aim cone.
## Returns the target entity id or 0 when nothing is in reach/visible.
func find_hero_attack_target(
	player_id: int,
	hero_entity_id: int,
	aim_direction: Vector3,
	max_distance: float = SkirmishHeroRules.HERO_ATTACK_REACH
) -> int:
	if not _is_match_live():
		return 0
	var hero: SkirmishUnitEntity = _owned_hero_unit(player_id, hero_entity_id)
	if hero == null:
		return 0
	var candidates: Array[Dictionary] = []
	for entity: Node3D in _entities.values():
		if entity == null or not is_instance_valid(entity) or entity == hero:
			continue
		if not _is_enemy_attack_target(entity, player_id):
			continue
		if is_fog_enabled() and not is_entity_visible_to(player_id, entity):
			continue
		var raw_id: Variant = entity.get("entity_id")
		if raw_id == null:
			continue
		candidates.append({
			"entity_id": int(raw_id),
			"position": entity.global_position,
			"radius": _get_target_body_radius(entity),
		})
	var reach: float = max_distance
	if not is_finite(reach) or reach <= 0.0:
		reach = SkirmishHeroRules.HERO_ATTACK_REACH
	return SkirmishHeroRules.select_attack_target(candidates, hero.global_position, aim_direction, reach)


## Orders [param player_id]'s hero to attack [param target_entity_id] through
## the same validated attack path as every other unit.
func request_hero_attack(player_id: int, hero_entity_id: int, target_entity_id: int) -> bool:
	if _owned_hero_unit(player_id, hero_entity_id) == null:
		return false
	var ids: Array[int] = [hero_entity_id]
	return request_attack(player_id, ids, target_entity_id)


func _owned_hero_unit(player_id: int, hero_entity_id: int) -> SkirmishUnitEntity:
	var hero: SkirmishUnitEntity = get_unit_by_id(hero_entity_id)
	if hero == null or not hero.is_alive() or hero.owner_player_id != player_id:
		return null
	if not is_hero_unit(hero):
		return null
	return hero


## Public liveness query so services never depend on private world state.
func is_match_live() -> bool:
	return _is_match_live()


func get_hero_ranged_service() -> HeroRangedAttackService:
	return _hero_ranged_service


## Authoritative entry point for the hero-mode aimed ranged attack. The caller
## sends only an aim direction; ownership, cooldown, target pick and damage
## resolution happen in HeroRangedAttackService.
func request_hero_ranged_attack(
	player_id: int,
	hero_entity_id: int,
	aim_direction: Vector3,
	aim_distance: float = -1.0
) -> Dictionary:
	if _hero_ranged_service == null:
		return HeroRangedAttackService.build_failure_result(
			SkirmishHeroRangedRules.REASON_MATCH_INACTIVE
		)
	return _hero_ranged_service.request_fire(player_id, hero_entity_id, aim_direction, aim_distance)


## Applies ranged hero shot damage through the shared combat pipeline
## (nation multipliers, UnitState health, death/kill handlers).
func apply_hero_ranged_damage(target: Node3D, amount: float, source: Node3D = null) -> bool:
	if target == null or not is_instance_valid(target) or not is_finite(amount) or amount <= 0.0:
		return false
	if not (target is SkirmishUnitEntity or target is BuildingEntity):
		return false
	var state: UnitState = target.call("get_state") as UnitState
	if state == null or not state.is_alive():
		return false
	_apply_damage_to_entity(target, amount, source)
	return true


func _on_hero_ranged_shot_fired(shot: Dictionary) -> void:
	hero_ranged_shot_fired.emit(shot)


func _on_hero_ranged_shot_resolved(shot: Dictionary) -> void:
	hero_ranged_shot_resolved.emit(shot)


func _tick_hero_respawns(delta: float) -> void:
	if _hero_respawn_timers.is_empty():
		return
	var ready_players: Array[int] = []
	for raw_player: Variant in _hero_respawn_timers.keys():
		var player_id: int = int(raw_player)
		var remaining: float = float(_hero_respawn_timers[raw_player]) - delta
		if remaining <= 0.0:
			ready_players.append(player_id)
		else:
			_hero_respawn_timers[raw_player] = remaining
	ready_players.sort()
	for player_id: int in ready_players:
		_hero_respawn_timers.erase(player_id)
		if not is_active_player(player_id) or is_player_eliminated(player_id):
			continue
		if get_hero_unit(player_id) != null:
			continue
		var hero: SkirmishUnitEntity = _spawn_nation_hero(player_id, _spawn_position_for_player(player_id))
		if hero != null:
			_emit_feedback(player_id, "%s has returned to the fight." % hero.get_display_name(), false)


# --- Query / math helpers ---------------------------------------------------

func _is_enemy_attack_target(target: Node3D, player_id: int) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	# Living game animals (sheep/deer/boar) are valid targets for any player,
	# except a claimed live sheep (or a carried one), which only its owner's
	# enemies may attack. Carcasses are never attack targets, only harvestable.
	if target is ResourceNodeEntity:
		var node: ResourceNodeEntity = target as ResourceNodeEntity
		if not node.is_attackable_game():
			return false
		if node.resource_kind == &"sheep":
			if node.is_carried():
				return false
			var sheep_owner: int = node.get_owner_player_id()
			if sheep_owner != 0 and not _livestock_is_hostile(player_id, sheep_owner):
				return false
		return true
	if not (target is SkirmishUnitEntity or target is BuildingEntity):
		return false
	var owner_id: int = int(target.get("owner_player_id"))
	if owner_id == 0 or owner_id == player_id:
		return false
	if not is_hostile(player_id, owner_id):
		return false
	return bool(target.call("is_alive"))


func _get_target_body_radius(target: Node3D) -> float:
	if target is BuildingEntity:
		return (target as BuildingEntity).get_footprint_radius()
	if target is ResourceNodeEntity:
		return (target as ResourceNodeEntity).get_selection_radius() * 0.5
	return TARGET_UNIT_RADIUS


func _planar_distance_xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _clamp_to_bounds(position: Vector3, inset: float) -> Vector3:
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return position
	var safe_inset: float = clampf(inset, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	return Vector3(
		clampf(position.x, bounds.position.x + safe_inset, bounds.end.x - safe_inset),
		position.y,
		clampf(position.z, bounds.position.y + safe_inset, bounds.end.y - safe_inset)
	)


## Authoritative bounds clamp for one entity (XZ only; Y stays untouched).
## Returns true when the entity had to be moved back inside the bounds.
func clamp_entity_to_bounds(entity: Node3D, inset: float = MOVE_BOUNDS_INSET) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return false
	var pos: Vector3 = entity.global_position
	if not is_finite(pos.x) or not is_finite(pos.z):
		var center := Vector3(bounds.position.x + bounds.size.x * 0.5, pos.y, bounds.position.y + bounds.size.y * 0.5)
		entity.global_position = _clamp_to_bounds(center, inset)
		return true
	var clamped: Vector3 = _clamp_to_bounds(pos, inset)
	if clamped.x == pos.x and clamped.z == pos.z:
		return false
	entity.global_position = clamped
	return true


## Clamps every living unit, hero, worker, ship and animal resource node back
## inside the playable bounds. Called after every simulation tick so no move
## order, attack chase, worker route, push-out or wander can leave the map.
func enforce_world_bounds() -> int:
	var moved: int = 0
	for entity: Node3D in _entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if entity is SkirmishUnitEntity:
			if clamp_entity_to_bounds(entity, MOVE_BOUNDS_INSET):
				snap_unit_to_ground(entity as SkirmishUnitEntity)
				moved += 1
		elif entity is ResourceNodeEntity:
			var node: ResourceNodeEntity = entity as ResourceNodeEntity
			if node.is_carried():
				continue
			if not clamp_entity_to_bounds(node, RESOURCE_BOUNDS_INSET):
				continue
			var node_y: float = get_water_level() if node.resource_kind == &"fish" else _ground_height_at(node.global_position.x, node.global_position.z)
			node.global_position = Vector3(node.global_position.x, node_y, node.global_position.z)
			if node.resource_kind == &"sheep":
				node.set_home_position(node.global_position)
			moved += 1
	return moved


func _formation_offsets(count: int) -> Array[Vector3]:
	var offsets: Array[Vector3] = [Vector3.ZERO]
	var ring: int = 1
	while offsets.size() < count:
		var slots: int = 6 * ring
		var radius: float = FORMATION_SPACING * float(ring)
		for slot: int in range(slots):
			if offsets.size() >= count:
				break
			var angle: float = TAU * float(slot) / float(slots)
			offsets.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
		ring += 1
	return offsets


func _validate_building_terrain(definition: BuildingDefinition, position: Vector3) -> StringName:
	var x: float = position.x
	var z: float = position.z
	var map_definition: MapDefinition = get_map_definition()
	if definition.requires_water:
		if not has_water() or map_definition == null:
			return &"no_water"
		if is_water_position(x, z, -0.4):
			return &"needs_shore"
		if TerrainShape.water_distance(map_definition, x, z) > DOCK_MAX_SHORE_DISTANCE:
			return &"needs_shore"
		if TerrainShape.water_distance(map_definition, x, z) < 0.1:
			return &"needs_shore"
		var footprint: Vector2 = definition.footprint
		for sample: int in range(9):
			var sx: float = x
			var sz: float = z
			if sample > 0:
				var angle: float = TAU * float(sample - 1) / 8.0
				sx = x + cos(angle) * footprint.x * 0.5
				sz = z + sin(angle) * footprint.y * 0.5
			if TerrainShape.is_lake(map_definition, sx, sz, -0.1):
				return &"needs_shore"
			if TerrainShape.is_river(map_definition, sx, sz, 0.1):
				return &"needs_shore"
		return &""
	if is_water_position(x, z, -0.3):
		return &"invalid_terrain"
	return &""


func _find_naval_spawn_near_building(building: BuildingEntity) -> Vector3:
	if building == null or not is_instance_valid(building):
		return Vector3.INF
	var map_definition: MapDefinition = get_map_definition()
	if map_definition == null or map_definition.water_radius <= 0.0:
		return Vector3.INF
	var center: Vector3 = building.global_position
	var water_center: Vector2 = map_definition.water_center
	var base_angle: float = atan2(water_center.y - center.z, water_center.x - center.x)
	var water_y: float = get_water_level()
	for ring: float in NAVAL_SPAWN_RING_RADII:
		for step: int in range(NAVAL_SPAWN_ANGLE_STEPS):
			var half_step: int = (step + 1) / 2
			var signed_step: int = half_step if step % 2 == 1 else -half_step
			var angle: float = base_angle + TAU * float(signed_step) / float(NAVAL_SPAWN_ANGLE_STEPS)
			var candidate := Vector3(
				center.x + cos(angle) * ring,
				water_y,
				center.z + sin(angle) * ring
			)
			if not is_naval_water_position(candidate.x, candidate.z, NAVAL_SPAWN_WATER_MARGIN):
				continue
			if not _is_naval_spawn_free(candidate):
				continue
			return candidate
	var from_center := Vector2(center.x, center.z) - water_center
	var angle_to: float = (
		0.0 if from_center.length_squared() <= 0.0001 else atan2(from_center.y, from_center.x)
	)
	var edge: float = TerrainShape.water_edge_radius(map_definition, angle_to)
	var fallback_radius: float = maxf(edge - 1.0, 0.0)
	var fallback := Vector3(
		water_center.x + cos(angle_to) * fallback_radius,
		water_y,
		water_center.y + sin(angle_to) * fallback_radius
	)
	if is_naval_water_position(fallback.x, fallback.z, NAVAL_SPAWN_WATER_MARGIN) and _is_naval_spawn_free(fallback):
		return fallback
	for offset_angle: float in [0.35, -0.35, 0.7, -0.7]:
		var try_angle: float = angle_to + offset_angle
		var try_edge: float = TerrainShape.water_edge_radius(map_definition, try_angle)
		var try_radius: float = maxf(try_edge - 1.2, 0.0)
		var alt := Vector3(
			water_center.x + cos(try_angle) * try_radius,
			water_y,
			water_center.y + sin(try_angle) * try_radius
		)
		if is_naval_water_position(alt.x, alt.z, NAVAL_SPAWN_WATER_MARGIN) and _is_naval_spawn_free(alt):
			return alt
	return Vector3.INF


func _is_naval_spawn_free(candidate: Vector3) -> bool:
	if not get_bounds().grow(-0.5).has_point(Vector2(candidate.x, candidate.z)):
		return false
	for entity: Node3D in _entities.values():
		if entity is SkirmishUnitEntity:
			if _planar_distance_xz(candidate, entity.position) < NAVAL_SPAWN_FREE_DISTANCE:
				return false
		elif entity is BuildingEntity:
			var building: BuildingEntity = entity as BuildingEntity
			if _planar_distance_xz(candidate, building.position) < building.get_footprint_radius() + 0.8:
				return false
	# Resource nodes (fish shoals) are static lake dressing and never block a
	# ship spawn; only real mobile entities and buildings require clearance.
	return true


func _find_spawn_position(building: BuildingEntity) -> Vector3:
	var center: Vector3 = building.global_position
	var base_distance: float = building.get_footprint_radius() + 1.1
	var best_candidate: Vector3 = _clamp_to_bounds(center + Vector3(base_distance, 0.0, 0.0), 0.6)
	for ring: float in [1.0, 1.5, 2.0, 2.5]:
		for step: int in range(12):
			var angle: float = TAU * float(step) / 12.0
			var offset_distance: float = base_distance * ring
			var candidate := Vector3(
				center.x + cos(angle) * offset_distance,
				center.y,
				center.z + sin(angle) * offset_distance
			)
			if _is_spawn_candidate_free(candidate):
				return Vector3(candidate.x, _ground_height_at(candidate.x, candidate.z), candidate.z)
	return Vector3(best_candidate.x, _ground_height_at(best_candidate.x, best_candidate.z), best_candidate.z)


func _is_spawn_candidate_free(candidate: Vector3) -> bool:
	var bounds: Rect2 = get_bounds()
	var xz := Vector2(candidate.x, candidate.z)
	if (
		xz.x < bounds.position.x + 0.6 or xz.x > bounds.end.x - 0.6
		or xz.y < bounds.position.y + 0.6 or xz.y > bounds.end.y - 0.6
	):
		return false
	if is_position_blocked_by_wall(candidate.x, candidate.z):
		return false
	if is_water_position(candidate.x, candidate.z, 0.0):
		return false
	for entity: Node3D in _entities.values():
		if entity is BuildingEntity:
			var b: BuildingEntity = entity as BuildingEntity
			if _planar_distance_xz(candidate, b.position) < b.get_footprint_radius() + 0.7:
				return false
		elif entity is ResourceNodeEntity:
			var n: ResourceNodeEntity = entity as ResourceNodeEntity
			if not n.is_carried() and _planar_distance_xz(candidate, n.position) < n.get_selection_radius() + 0.5:
				return false
		elif entity is SkirmishUnitEntity:
			if _planar_distance_xz(candidate, entity.position) < 0.85:
				return false
	return true


func _age_locked_message(item_id: StringName) -> String:
	var age: AgeDefinition = get_unlocking_age_definition(item_id)
	if age != null:
		return "Requires %s." % age.display_name
	return "Requires a later age."


func _research_error_message(reason: StringName, tech_id: StringName) -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Only a match player can research."
		&"unknown_tech":
			return "Unknown technology."
		&"age_locked":
			return _age_locked_message(tech_id)
		&"already_researched":
			return "That technology is already researched."
		&"missing_prerequisite":
			return "Prerequisites are not met."
		&"missing_building":
			return "Required building is missing."
		&"research_in_progress":
			return "Another research is already in progress."
		&"not_enough_resources":
			return "Not enough resources to research."
	return "Cannot research that technology."


func _age_error_message(reason: StringName, player_id: int) -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Only a match player can advance age."
		&"max_age":
			return "Already in the final age."
		&"advancing":
			return "Already advancing to the next age."
		&"missing_building":
			var next_definition: AgeDefinition = get_next_age_definition(player_id)
			if next_definition != null:
				var completed: Array[StringName] = _completed_building_ids(player_id)
				var names: PackedStringArray = PackedStringArray()
				for required_id: StringName in next_definition.required_buildings:
					if completed.has(required_id):
						continue
					var required_def: BuildingDefinition = get_building_definition(required_id)
					names.append(required_def.display_name if required_def != null else String(required_id))
				var host_id: StringName = next_definition.host_building_id
				if (
					not String(host_id).strip_edges().is_empty()
					and not completed.has(host_id)
					and not next_definition.required_buildings.has(host_id)
				):
					var host_def: BuildingDefinition = get_building_definition(host_id)
					names.append(host_def.display_name if host_def != null else String(host_id))
				if not names.is_empty():
					return "Requires completed %s." % ", ".join(names)
			return "Required buildings are missing."
		&"not_enough_resources":
			return "Not enough resources to advance age."
	return "Cannot advance age."


## Public placement failure text for UI/placer feedback.
func get_placement_error_message(
	reason: StringName,
	building_id: StringName = &"",
	missing_prerequisites: Array[StringName] = []
) -> String:
	return _placement_error_message(reason, building_id, missing_prerequisites)


func _placement_error_message(
	reason: StringName,
	building_id: StringName = &"",
	missing_prerequisites: Array[StringName] = []
) -> String:
	match reason:
		&"unknown_building":
			return "Unknown building."
		&"out_of_bounds":
			return "Cannot build outside the battlefield."
		&"blocked":
			return "That spot is blocked."
		&"not_enough_resources":
			return "Not enough resources."
		&"not_buildable":
			return "That structure is upgrade-only; upgrade a lower tier instead."
		&"age_locked":
			return _age_locked_message(building_id)
		&"nation_locked":
			return "Not available to your nation."
		&"match_over":
			return "The match is over."
		&"invalid_terrain":
			return "Cannot build on water."
		&"no_water":
			return "This map has no water."
		&"needs_shore":
			return "Dock must be built on a shoreline."
		&"missing_prerequisite":
			var missing: Array[StringName] = missing_prerequisites
			if missing.is_empty():
				missing = get_building_prerequisites(building_id)
			var names: PackedStringArray = PackedStringArray()
			for prerequisite_id: StringName in missing:
				var prerequisite_def: BuildingDefinition = get_building_definition(prerequisite_id)
				names.append(prerequisite_def.display_name if prerequisite_def != null else String(prerequisite_id))
			if not names.is_empty():
				return "Requires %s." % ", ".join(names)
			return "Requires a prerequisite building."
	return "Cannot build there."
