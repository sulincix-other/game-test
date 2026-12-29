class_name SkirmishWorld
extends Node3D
## Authoritative local skirmish simulation facade (Age of Empires-style).
##
## Owns every runtime entity, player economy, production queue, worker task,
## combat tick and win condition. Presentation code only calls the public
## intents/getters and listens to signals; all rules run headless.

class AutoAttackRecord:
	extends RefCounted
	var target_id: int = 0
	var anchor: Vector3 = Vector3.ZERO
	var vision_range: float = 0.0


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
signal garrison_alarm_changed(player_id: int, host_ids: Array[int], active: bool)
signal workers_garrisoned(player_id: int, host_entity_id: int, worker_ids: Array[int])
signal workers_released(player_id: int, host_entity_id: int, worker_ids: Array[int], reason: StringName)
## Emitted when a production building's rally point is stored or cleared
## (Vector3.INF = cleared).
signal rally_point_changed(building_entity_id: int, rally_point: Vector3)
signal unit_trained(unit: SkirmishUnitEntity)
signal worker_specialized(worker: SkirmishUnitEntity, specialization_id: StringName)
## Emitted when a Trader deposits cargo at a Market/Bazaar. [param
## resource_kind] / [param resource_amount] are units banked as that original
## resource (0 for gold cargo) and [param gold_amount] is the gold credited
## (converted half with trade bonus, or the full gold cargo at 1:1).
signal trader_cargo_deposited(
	player_id: int,
	worker_entity_id: int,
	building_entity_id: int,
	resource_kind: StringName,
	resource_amount: int,
	gold_amount: int
)
signal building_upgraded(building: BuildingEntity, previous_id: StringName, new_id: StringName)
## Cancel/refund/repair lifecycle signals (server-authoritative outcomes).
signal building_construction_canceled(building_entity_id: int, refund: Dictionary)
signal production_canceled(building_entity_id: int, unit_id: StringName, refund: Dictionary, index: int)
signal research_canceled(player_id: int, tech_id: StringName, refund: Dictionary)
signal upgrade_canceled(building_entity_id: int, target_id: StringName, refund: Dictionary)
signal repair_started(building_entity_id: int, worker_ids: Array[int])
signal repair_completed(building_entity_id: int)
signal repair_stopped(building_entity_id: int, reason: StringName)
## Emitted on every gate phase transition (closed/opening/open/closing) and
## when a closing gate reverses back to opening.
signal gate_state_changed(gate_entity_id: int, previous_state: StringName, new_state: StringName)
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
signal sapling_planted(node_id: int, world_position: Vector3, variant: StringName)
signal sapling_matured(node_id: int, world_position: Vector3, variant: StringName)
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
signal hero_skill_used(payload: Dictionary)
signal hero_mount_changed(player_id: int, mounted: bool)
signal hero_xp_changed(player_id: int, progression: Dictionary)
signal hero_leveled_up(player_id: int, level: int, unlocked_abilities: Array[StringName])
signal hero_relic_picked_up(player_id: int, relic_id: StringName, position: Vector3)
signal hero_relic_dropped(player_id: int, relic_id: StringName, position: Vector3)
## Territory signals (P0-04); only emitted while territory is enabled.
signal capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int)
signal capture_site_contested_changed(site_id: StringName, contested: bool)
signal match_score_changed(team_id: int, score: float)
## Legacy compatibility signal: unlimited matches never emit a timer warning.
signal match_time_warning(seconds_remaining: float)
## Combat tactics feedback (P1-01): resolved hit, wall breach, morale, landing.
signal combat_hit_resolved(payload: Dictionary)
signal wall_breached(payload: Dictionary)
signal unit_morale_changed(payload: Dictionary)
signal amphibious_landing(payload: Dictionary)
## RTS command layer: aggregated hostile-damage alert for one owner.
## severity is &"building" or &"unit"; suppressed/aggregated per player + area cell.
signal under_attack_alert(player_id: int, entity_id: int, position: Vector3, severity: StringName)

const PLAYER_ID: int = 1
const ENEMY_ID: int = 2
const STARTING_WOOD: int = 200
const STARTING_STONE: int = 100
const STARTING_GOLD: int = 50
const STARTING_FOOD: int = 100
const STARTING_WORKERS: int = 2
const STARTING_MILITIA: int = 1
## Trader-specialized Workers may only deposit at these completed own buildings.
const TRADER_DROPOFF_BUILDING_IDS: Array[StringName] = [
	&"building.market", &"building.bazaar",
]
const TRADER_REQUIRES_MARKET_MESSAGE: String = "Traders can only deliver to a Market or Bazaar."
const TRADER_MISSING_DROPOFF_MESSAGE: String = "Traders need a Market or Bazaar to deposit cargo."
## Minimum simulated seconds between repeated missing-dropoff toasts per player.
const TRADER_DROPOFF_FEEDBACK_INTERVAL_SECONDS: float = 5.0
const PLACEMENT_GAP: float = 0.4
## Wall segments may butt against each other (center distance >= radius sum
## minus this tolerance) so a chained line forms a continuous barrier. Other
## structure pairs keep PLACEMENT_GAP.
const WALL_JOIN_TOLERANCE: float = 0.05
## Maximum tile wall segments accepted in one request_build_wall_line batch
## (matches WallLinePlanner.MAX_SEGMENTS and SkirmishCommandCodec.MAX_WALL_SEGMENTS).
const MAX_WALL_LINE_SEGMENTS: int = 64
## Gate state machine phases (world-owned gameplay state per gate entity id).
const GATE_STATE_CLOSED: StringName = &"closed"
const GATE_STATE_OPENING: StringName = &"opening"
const GATE_STATE_OPEN: StringName = &"open"
const GATE_STATE_CLOSING: StringName = &"closing"
const ARRIVAL_DISTANCE: float = 0.06
const MOVE_BOUNDS_INSET: float = 0.3
## Resource nodes and animals (sheep/deer/boar) keep this far inside bounds.
const RESOURCE_BOUNDS_INSET: float = 0.15
const HEAL_RADIUS: float = 6.0
const TARGET_UNIT_RADIUS: float = 0.35
const FORMATION_SPACING: float = 1.15
## RTS command layer: pending queue depth per unit (current order is separate).
const ORDER_QUEUE_LIMIT: int = 8
## Under-attack alerts: per (player, area cell) suppression window in seconds.
const RouteBlockMask = preload("res://scripts/domain/world/route_block_mask.gd")
const UNDER_ATTACK_ALERT_COOLDOWN: float = 6.0
const UNDER_ATTACK_ALERT_CELL_SIZE: float = 10.0
## Battle Realms-style drill: converting an existing Worker is cheaper/faster.
const DRILL_COST_MULTIPLIER: float = 0.6
const DRILL_TIME_MULTIPLIER: float = 0.7
## Wall movement checks use this body radius around the unit's centre.
const UNIT_BODY_RADIUS: float = 0.38
## Blocked attackers switch to an adjacent enemy wall after this long.
const BLOCKED_ATTACK_SWITCH_SECONDS: float = 0.8
const BLOCKED_ATTACK_WALL_SEARCH_RADIUS: float = 2.2
## Ships must stay at least this far inside any navigable shoreline.
const SHIP_WATER_MARGIN: float = 0.85
## Minimum distance inside navigable water for a ship spawn / free-ship spacing.
const NAVAL_SPAWN_WATER_MARGIN: float = 0.9
const NAVAL_SPAWN_FREE_DISTANCE: float = 1.2
const NAVAL_SPAWN_RING_RADII: Array[float] = [2.2, 2.8, 3.4, 4.0, 4.6, 5.2, 5.8, 6.4, 7.2, 8.0, 9.0, 10.0]
const NAVAL_SPAWN_ANGLE_STEPS: int = 16
## Deterministic outward fallback search when a shoreline Dock sits between
## several water bodies or its first rings are crowded/too shallow.
const NAVAL_SPAWN_FALLBACK_STEP: float = 1.0
const NAVAL_SPAWN_FALLBACK_MAX_RADIUS: float = 24.0
const NAVAL_SPAWN_FALLBACK_ANGLE_STEPS: int = 24
const DOCK_MAX_SHORE_DISTANCE: float = 3.2
## Dry-land route planner candidate spacing around lake and river banks.
const LAKE_DETOUR_MARGIN: float = 2.8
const LAKE_DETOUR_POINTS: int = 12
const RIVER_BANK_DETOUR_MARGIN: float = 2.2
const LAND_ROUTE_CACHE_LIMIT: int = 1024
## Spatial-hash grid key packing for the per-tick unit spacing pass.
const SPACING_GRID_KEY_STRIDE: int = 2097152
const SPACING_GRID_KEY_OFFSET: int = 1048576
## Grid route planner cell size (metres) and stall/repath timing. 0.3 m
## resolves 1-tile (1.1 m) aisles between 1x1 tree footprints whose free
## centre corridor is 1.1 - 2 * (0.55 + 0.38) = 0.34 m.
const ROUTE_CELL_SIZE: float = 0.3
## Building placement may not sit on mountain skirts/slopes steeper than this.
const MAX_BUILDING_SLOPE_DEGREES: float = 22.0
const MOUNTAIN_BUILDING_CLEARANCE: float = 0.75
const MOVE_STALL_REPATH_SECONDS: float = 0.5
const MOVE_STALL_STOP_SECONDS: float = 1.6
const MOVE_STALL_PROGRESS_DISTANCE: float = 0.35
## Fog-of-war grid cell size in metres (matches overlay/minimap resolution).
const FOG_CELL_SIZE: float = 2.0
## Fog source/grid refresh cadence in simulation ticks (5 Hz at 30 Hz).
const FOG_UPDATE_INTERVAL_TICKS: int = 6
## Sanitized bool match options accepted by configure()/set_match_options().
const MATCH_OPTION_KEYS: Array[String] = [
	"auto_attack_enabled", "fog_of_war_enabled", "fog_start_explored", "heroes_enabled",
]
## Non-persisted combat option keys (separate from legacy 4-key match options).
const COMBAT_OPTION_KEYS: Array[String] = ["combat_morale_enabled"]
## Legacy max land passengers constant; runtime capacity now comes from
## TransportRules (transport ship base 5, legacy ships 4, plus researched tech bonuses).
const SHIP_TRANSPORT_CAPACITY: int = TransportRules.LEGACY_SHIP_TRANSPORT_CAPACITY
## Hero spawn offset behind the player's Town Center (clear of plinth/workers/militia).
const HERO_SPAWN_OFFSET: Vector3 = Vector3(-4.4, 0.0, -3.2)
## Wild animals / sheep must spawn at least this far from every active player's
## spawn point so heroes and workers do not start next to huntable animals.
const ANIMAL_SPAWN_CLEARANCE: float = 6.5
const WILD_ANIMAL_KINDS: Array[StringName] = [&"sheep", &"deer", &"boar"]
const ANIMAL_SEARCH_RADII: Array[float] = [0.0, 1.5, 3.0, 4.5, 6.0, 8.0, 10.0, 12.0, 15.0, 18.0, 22.0, 26.0]
const ANIMAL_SEARCH_ANGLES: int = 12
const ANIMAL_NODE_CLEARANCE: float = 1.8
## Authoritative resource kinds tracked in per-player cumulative match totals.
const GATHERED_RESOURCE_KINDS: Array[StringName] = [
	&"wood", &"stone", &"gold", &"food", &"iron", &"mana",
]
## Match reason recorded when an active player resigns/surrenders.
const MATCH_REASON_RESIGN: StringName = &"resign"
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
## Maintained per-kind entity lists kept in sync by _register_entity /
## _unregister_entity so per-tick passes skip scanning unrelated entity kinds.
var _unit_entities: Array[SkirmishUnitEntity] = []
var _building_entities: Array[BuildingEntity] = []
var _resource_node_entities: Array[ResourceNodeEntity] = []
## Reused per-tick snapshot buffers to avoid fresh array churn every tick.
var _tick_unit_buffer: Array[SkirmishUnitEntity] = []
var _tick_resource_unit_buffer: Array[SkirmishUnitEntity] = []
var _tick_building_buffer: Array[BuildingEntity] = []
var _tick_node_buffer: Array[ResourceNodeEntity] = []
var _tick_animal_node_buffer: Array[ResourceNodeEntity] = []
var _tick_sheep_node_buffer: Array[ResourceNodeEntity] = []
var _roster: MatchRoster = null
var _active_player_ids: Array[int] = [PLAYER_ID, ENEMY_ID]
var _ai_controllers: Dictionary = {}
var _eliminated_players: Dictionary = {}
var _winner_team_id: int = 0
var _worker_service: SkirmishWorkerService = null
var _production_service: SkirmishProductionService = null
var _conversion_service: ConversionService = null
var _hero_ranged_service: HeroRangedAttackService = null
var _hero_skill_service: HeroSkillService = null
var _hero_rpg_service: SkirmishHeroRpgService = null
var _visibility_service: VisibilityService = VisibilityService.new()
var _visibility_update_countdown: int = 0
var _visibility_dirty: bool = true
## Reused wild-animal map context dictionary (rebuilt per match).
var _resource_map_context: Dictionary = {}
var _ford_points_available: bool = false
## Cached age/nation unlock lists keyed by player, key, age order and nation.
var _unlocked_list_cache: Dictionary = {}
## Static per-map placement caches (terrain result keyed by footprint/flags/
## snapped position/yaw and footprint sample offsets keyed by footprint/yaw).
var _building_terrain_cache: Dictionary = {}
var _building_terrain_cache_map: MapDefinition = null
var _footprint_offsets_cache: Dictionary = {}
## Per-map point samples `Vector2i(round(x*1000), round(z*1000)) -> Vector3`
## storing (is_water, is_blocked_mountain, slope_degrees) for placement probes.
var _terrain_sample_cache: Dictionary = {}
var _terrain_sample_cache_map: MapDefinition = null
## Territory controller (P0-04): disabled unless configure()/set_match_options()
## supplies territory keys. Legacy worlds keep the exact old four-key options.
var _territory_service: TerritoryService = TerritoryService.new()
## Sanitized territory options from configure()/set_match_options(); empty =
## territory disabled (legacy default).
var _territory_options: Dictionary = {}
var _match_elapsed_seconds: float = 0.0
## Sanitized non-persisted combat options; empty = morale off (legacy default).
var _combat_options: Dictionary = {}
var _combat_resolver: SkirmishCombatResolver = SkirmishCombatResolver.new()
## building entity_id -> true once a wall segment has breached (stops blocking).
var _wall_breach_states: Dictionary = {}
## gate entity_id -> GATE_STATE_* phase; gate entity_id -> 0..1 openness.
var _gate_states: Dictionary = {}
var _gate_progress: Dictionary = {}
## ship entity_id -> Array[Dictionary] of embarked land passengers.
var _ship_passengers: Dictionary = {}
## unit entity_id -> {ship_id, player_id} pending approach-then-embark order.
var _pending_embarks: Dictionary = {}
## Ghost spawn anchors where neutral resource bases were spawned in empty areas.
var _ghost_resource_anchors: Array[Vector3] = []
## Garrison alarm (city raid): player_id -> { host_entity_id -> alarm state }.
var _garrison_alarm_states: Dictionary = {}
## host_entity_id -> Array[Dictionary] saved worker snapshots (off battlefield).
var _garrison_workers: Dictionary = {}
## worker_entity_id (original id) -> host_entity_id.
var _garrison_worker_hosts: Dictionary = {}
## Filled once when the match ends; get_match_result() exposes it read-only.
var _match_result: Dictionary = {}
## player_id -> {wood, stone, gold, food, iron, mana} cumulative positive
## economy credits for the current match (starting grants/refunds excluded).
var _resources_gathered: Dictionary = {}
## Legacy-neutral defaults: fog and auto-attack stay off unless configured.
var _match_options: Dictionary = {
	"auto_attack_enabled": false,
	"fog_of_war_enabled": false,
	"fog_start_explored": false,
	"heroes_enabled": false,
	"starting_age_id": "age.outpost",
}
## unit entity_id -> {target_id: int, anchor: Vector3, vision_range: float}
var _auto_attack_state: Dictionary = {}
var _auto_attack_visibility_caches: Dictionary = {}
var _auto_idle_buffer: Array[SkirmishUnitEntity] = []
var _technology_definitions: Dictionary = {}
var _technology_service: TechnologyService = null
var _age_service: AgeService = null
var _tower_cooldowns: Dictionary = {}
var _blocked_attack_time: Dictionary = {}
## unit entity_id -> {target: Vector3, time: float} for move orders stalled by obstacles.
var _move_stall_time: Dictionary = {}
## worker entity_id -> Array[int] of wall site ids built in sequence after a
## chained wall-line placement (front = site the worker is currently building).
var _wall_chain_queues: Dictionary = {}
## Quantized route result caches (default radius land/naval); cleared whenever
## the dynamic blocker version changes.
var _land_route_cache: Dictionary = {}
var _naval_route_cache: Dictionary = {}
var _deer_distressed_last: Dictionary = {}
## RoutePlanner per "domain:radius" key; grids rebuild lazily on version bump.
var _route_planners: Dictionary = {}
## Last blocker version each cached generic planner grid was refreshed for, so
## warm route queries skip mask/blocker refresh calls entirely.
var _route_planner_versions: Dictionary = {}
## Direct handles for the hot UNIT_BODY_RADIUS land/naval planners, avoiding
## per-query key formatting and mask refresh calls when the version matches.
var _default_land_route_planner: RoutePlanner = null
var _default_land_route_mask: RouteBlockMask = null
var _default_land_route_version: int = -1
var _default_naval_route_planner: RoutePlanner = null
var _default_naval_route_mask: RouteBlockMask = null
var _default_naval_route_version: int = -1
## Monotonic counter bumped when a dynamic blocker changes (building/natural
## node). Invalidates cached route grids and planned paths lazily.
var _route_blocker_version: int = 0
## Cached blocking buildings, rebuilt lazily on version bump: walls/gates for
## is_position_blocked_by_wall and completed solid ordinary buildings for
## is_position_blocked_by_building (both feed is_position_blocked_for_unit).
var _wall_blocker_cache: Array[BuildingEntity] = []
var _building_blocker_cache: Array[BuildingEntity] = []
var _wall_blocker_cache_version: int = -1
## Flattened cached OBB data for fast collision + route mask rasterisation.
var _wall_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
var _building_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
var _all_blocker_obbs: PackedFloat32Array = PackedFloat32Array()
## Exact precomputed route masks per planner key + cached natural obstacle data.
var _route_block_masks: Dictionary = {}
var _route_obstacle_flat: PackedFloat32Array = PackedFloat32Array()
var _route_obstacle_flat_version: int = -1
## unit entity_id -> cached attack-route approach state.
var _attack_route_targets: Dictionary = {}
## RTS command layer: unit entity_id -> OrderQueue of pending Shift orders.
var _order_queues: Dictionary = {}
## unit entity_id -> active attack-move/patrol state (destination, anchor...).
var _command_orders: Dictionary = {}
## unit entity_id -> explicit formation preference override (StringName).
var _unit_formations: Dictionary = {}
## "player_id:cell_x:cell_z" -> next allowed _world_sim_time for an alert.
var _under_attack_alert_cooldowns: Dictionary = {}
## Authoritative match simulation clock (advanced only by advance(delta)).
var _world_sim_time: float = 0.0
var _livestock_tick_accum: float = 0.0
## sheep entity_id -> seconds a drive order has been fully blocked (stall guard).
var _livestock_stall_time: Dictionary = {}
## Spatial hash of static natural obstacles: Vector2i cell -> Array[int] node ids.
var _natural_obstacle_grid: Dictionary = {}
## node entity_id -> Vector2i cell it is currently registered in.
var _natural_obstacle_cells: Dictionary = {}
## building entity_id -> validated rally point Vector3 for production buildings.
var _rally_points: Dictionary = {}
## Cancel/repair lifecycle snapshots (paid once, server-authoritative).
## building entity_id -> exact placement cost dict paid at placement.
var _building_placement_costs: Dictionary = {}
## planted sapling entity_id -> planter player id (nodes stay neutral/owner 0;
## this only drives the per-player sapling cap and maturity feedback).
var _sapling_planters: Dictionary = {}
## building entity_id -> exact upgrade target cost dict paid when upgrade started.
var _upgrade_paid_costs: Dictionary = {}
## player_id -> {"tech_id": StringName, "cost": Dictionary} active research paid.
var _research_paid_costs: Dictionary = {}
## building entity_id -> {"workers": Array[int], "remaining_hp": float, "total_hp": float}.
var _repair_states: Dictionary = {}
## player_id -> hero_id of a fallen nation hero awaiting a paid Town Center recall.
var _fallen_heroes: Dictionary = {}
## hero_id -> cached zero-population UnitDefinition adapted from HeroDefinition.
var _hero_unit_definitions: Dictionary = {}
var _ai_enabled: bool = true
## AI personality profile id applied to every AI controller built by this world
## (sanitized; empty = read MatchSetupState / default aggressive rusher).
var _ai_profile_id: StringName = &""
var _match_started: bool = false
var _match_over: bool = false
var _winner_player_id: int = 0
var _next_entity_id: int = 1
var _income_accumulators: Dictionary = {}
## Reused spatial-hash buffers for the per-tick unit spacing pass.
var _spacing_land_units: Array[SkirmishUnitEntity] = []
var _spacing_naval_units: Array[SkirmishUnitEntity] = []
var _spacing_positions: PackedVector2Array = PackedVector2Array()
var _spacing_radii: PackedFloat32Array = PackedFloat32Array()
var _spacing_deltas: PackedVector2Array = PackedVector2Array()
var _spacing_ids: PackedInt32Array = PackedInt32Array()
var _spacing_grid: Dictionary = {}
var _spacing_grid_touched: Array[int] = []
var _spacing_dirty_indices: Array[int] = []
## Passive-income breakdown cache per player, versioned for safe invalidation.
var _passive_income_cache: Dictionary = {}
var _passive_income_version: int = 0
var _field_depletion_notified: Dictionary = {}
var _food_income_accumulators: Dictionary = {}
var _unit_gold_income_accumulators: Dictionary = {}
## Last simulated time a missing-Market/Bazaar toast was emitted per player.
var _trader_dropoff_feedback_times: Dictionary = {}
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
	_hero_skill_service = HeroSkillService.new()
	_hero_skill_service.configure(self)
	_hero_skill_service.skill_used.connect(_on_hero_skill_used)
	_hero_skill_service.mount_changed.connect(_on_hero_mount_changed)
	_hero_rpg_service = SkirmishHeroRpgService.new()
	_hero_rpg_service.configure(self)
	_hero_rpg_service.hero_xp_changed.connect(_on_hero_rpg_xp_changed)
	_hero_rpg_service.hero_leveled_up.connect(_on_hero_rpg_leveled_up)
	_hero_rpg_service.relic_picked_up.connect(_on_hero_rpg_relic_picked_up)
	_hero_rpg_service.relic_dropped.connect(_on_hero_rpg_relic_dropped)
	_hero_rpg_service.relic_effects_changed.connect(_on_hero_rpg_relic_effects_changed)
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
	_match_options["starting_age_id"] = String(_default_starting_age_id())
	_age_service.set_starting_age(StringName(String(_match_options["starting_age_id"])))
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
	roster: MatchRoster = null,
	ai_profile_id: StringName = &""
) -> void:
	_map = map
	if not String(ai_profile_id).is_empty():
		_ai_profile_id = MatchSetupState.sanitize_ai_profile(ai_profile_id)
	else:
		_ai_profile_id = MatchSetupState.get_ai_profile_id()
	_route_block_masks.clear()
	_route_planners.clear()
	_route_planner_versions.clear()
	_land_route_cache.clear()
	_naval_route_cache.clear()
	_default_land_route_planner = null
	_default_land_route_mask = null
	_default_land_route_version = -1
	_default_naval_route_planner = null
	_default_naval_route_mask = null
	_default_naval_route_version = -1
	_route_obstacle_flat_version = -1
	_wall_blocker_cache_version = -1
	_passive_income_cache.clear()
	_passive_income_version += 1
	_spacing_grid.clear()
	_spacing_grid_touched.clear()
	_spacing_dirty_indices.clear()
	_spacing_land_units.clear()
	_spacing_naval_units.clear()
	_resource_map_context.clear()
	_building_terrain_cache.clear()
	_building_terrain_cache_map = null
	_footprint_offsets_cache.clear()
	_terrain_sample_cache.clear()
	_terrain_sample_cache_map = null
	_unlocked_list_cache.clear()
	_visibility_dirty = true
	_visibility_update_countdown = 0
	_territory_options.clear()
	_combat_options.clear()
	_resources_gathered.clear()
	_combat_resolver.set_morale_enabled(false)
	_ship_passengers.clear()
	_pending_embarks.clear()
	_ghost_resource_anchors.clear()
	_garrison_alarm_states.clear()
	_garrison_workers.clear()
	_garrison_worker_hosts.clear()
	if _technology_service != null:
		# New match/configure starts with fresh research state (no leaked transport bonuses).
		_technology_service.configure(TechnologyTree.new(_technology_definitions))
	_wall_breach_states.clear()
	_fallen_heroes.clear()
	_sapling_planters.clear()
	if _hero_rpg_service != null:
		_hero_rpg_service.reset()
	set_match_options(match_options)
	_player_nations.clear()
	_nations_active = false
	set_roster(roster)
	_apply_nation_configuration(nations)
	_invalidate_passive_income()


## Applies [param roster] (duplicated, names/nations resolved) or restores the
## legacy 2-player defaults when null. Rebuilds AI controllers for AI slots.
func set_roster(roster: MatchRoster) -> void:
	_invalidate_passive_income()
	_roster = roster.duplicate_roster() if roster != null else null
	if _roster != null:
		_roster.resolve_names(_roster.seed)
		_apply_active_player_ids(_roster.get_active_player_ids())
	else:
		_apply_active_player_ids([PLAYER_ID, ENEMY_ID])
	_rebuild_ai_controllers()
	_apply_roster_nations()
	# Re-apply the configured starting age so roster rebuilds and restarts
	# configure every active player (AI included) at that age.
	var stored_age: StringName = StringName(String(_match_options.get("starting_age_id", "")))
	if SkirmishContentRegistry.get_age_definition(stored_age) != null:
		_apply_starting_age(stored_age)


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
	_invalidate_passive_income()


func _apply_nation_configuration(nations: Dictionary) -> void:
	_invalidate_passive_income()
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
	_invalidate_passive_income()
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
	var profile_id: StringName = get_ai_profile_id()
	for ai_id: int in _ai_player_ids():
		var controller := SkirmishAiController.new()
		controller.name = "SkirmishAiController" if ai_id == ENEMY_ID else "SkirmishAiController%d" % ai_id
		controller.configure(self, ai_id, profile_id)
		controller.set_enabled(_ai_enabled)
		add_child(controller)
		_ai_controllers[ai_id] = controller


func is_ai_player(player_id: int) -> bool:
	if _roster != null:
		return _roster.get_ai_player_ids().has(player_id)
	return _ai_enabled and player_id == ENEMY_ID


## Effective AI profile id used for controllers built by this world (explicit
## configure/set value, else MatchSetupState selection, else default aggressive).
func get_ai_profile_id() -> StringName:
	if not String(_ai_profile_id).is_empty():
		return MatchSetupState.sanitize_ai_profile(_ai_profile_id)
	return MatchSetupState.get_ai_profile_id()


## Stores a sanitized AI profile id for this world. Unknown/empty ids return
## false and leave the current selection untouched. Rebuilds existing AI
## controllers with the new profile when the value changes.
func set_ai_profile_id(profile_id: StringName) -> bool:
	if not AiProfileCatalog.is_valid_profile_id(profile_id):
		return false
	if _ai_profile_id == profile_id:
		return true
	_ai_profile_id = profile_id
	if not _ai_controllers.is_empty():
		_rebuild_ai_controllers()
	return true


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
	if raw_time == null:
		raw_time = _option_value(options, "territory_time_limit")
	if raw_time is int or raw_time is float:
		# Matches are unlimited: legacy/positive limits from settings or room
		# options are always coerced to the 0.0 unlimited sentinel.
		_territory_options[TerritoryService.OPTION_TIME_LIMIT] = (
			TerritoryVictoryRules.sanitize_time_limit(raw_time)
		)
	var raw_target: Variant = _option_value(options, TerritoryService.OPTION_SCORE_TARGET)
	if raw_target is int or raw_target is float:
		_territory_options[TerritoryService.OPTION_SCORE_TARGET] = (
			TerritoryVictoryRules.sanitize_score_target(raw_target)
		)
	for key: String in COMBAT_OPTION_KEYS:
		var raw_combat: Variant = _option_value(options, key)
		if raw_combat is bool:
			_combat_options[key] = bool(raw_combat)
	_combat_resolver.set_morale_enabled(is_combat_morale_enabled())
	if _has_option(options, "starting_age_id"):
		var raw_age: Variant = _option_value(options, "starting_age_id")
		var requested_age: StringName = &""
		if raw_age is String or raw_age is StringName:
			requested_age = StringName(String(raw_age).strip_edges())
		var resolved_age: StringName = _default_starting_age_id()
		if (
			not String(requested_age).is_empty()
			and SkirmishContentRegistry.get_age_definition(requested_age) != null
		):
			resolved_age = requested_age
		_match_options["starting_age_id"] = String(resolved_age)
		_apply_starting_age(resolved_age)
	_invalidate_passive_income()


func _has_option(options: Dictionary, key: String) -> bool:
	return options.has(key) or options.has(StringName(key))


## First registered age id (Outpost in the shipped data), the fallback starting age.
func _default_starting_age_id() -> StringName:
	var age_ids: Array[StringName] = SkirmishContentRegistry.get_age_ids()
	if not age_ids.is_empty():
		return age_ids[0]
	return &"age.outpost"


func _apply_starting_age(age_id: StringName) -> void:
	if _age_service != null:
		_age_service.set_starting_age(age_id)
	_invalidate_passive_income()


func _option_value(options: Dictionary, key: String) -> Variant:
	if options.has(key):
		return options[key]
	var key_name: StringName = StringName(key)
	if options.has(key_name):
		return options[key_name]
	return null


func get_match_options() -> Dictionary:
	return _match_options.duplicate()


## Effective territory options (non-persisted): enabled flag, time limit
## (always the 0.0 unlimited sentinel) and score target. Legacy worlds without
## territory keys report disabled.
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


## Effective non-persisted combat options. Legacy worlds report morale off.
func get_combat_options() -> Dictionary:
	return {"combat_morale_enabled": is_combat_morale_enabled()}


## True when the morale/rout rules are enabled for this world.
func is_combat_morale_enabled() -> bool:
	return bool(_combat_options.get("combat_morale_enabled", false))


func get_combat_resolver() -> SkirmishCombatResolver:
	return _combat_resolver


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
	_resources_gathered.clear()
	for active_id: int in _active_player_ids:
		_resources_gathered[active_id] = _zero_gathered_resources()
	_eliminated_players.clear()
	_next_entity_id = 1
	_livestock_tick_accum = 0.0
	_livestock_stall_time.clear()
	_clear_natural_obstacle_grid()
	_fallen_heroes.clear()
	_move_stall_time.clear()
	_attack_route_targets.clear()
	_order_queues.clear()
	_command_orders.clear()
	_unit_formations.clear()
	_under_attack_alert_cooldowns.clear()
	_world_sim_time = 0.0
	_match_elapsed_seconds = 0.0
	_passive_income_cache.clear()
	_passive_income_version += 1
	_invalidate_routes()
	_wall_chain_queues.clear()
	_wall_breach_states.clear()
	_sapling_planters.clear()
	_ship_passengers.clear()
	_pending_embarks.clear()
	_ghost_resource_anchors.clear()
	_garrison_alarm_states.clear()
	_garrison_workers.clear()
	_garrison_worker_hosts.clear()
	_combat_resolver.reset()
	_combat_resolver.set_morale_enabled(is_combat_morale_enabled())
	if _conversion_service != null:
		_conversion_service.reset()
	if _hero_ranged_service != null:
		_hero_ranged_service.reset()
	if _hero_skill_service != null:
		_hero_skill_service.reset()
	if _hero_rpg_service != null:
		_hero_rpg_service.reset()
	_income_accumulators.clear()
	_food_income_accumulators.clear()
	_unit_gold_income_accumulators.clear()
	_trader_dropoff_feedback_times.clear()
	_last_food.clear()
	_last_iron.clear()
	_last_mana.clear()
	if _nations_active:
		_ensure_player_nations()
	var initial_age: StringName = StringName(String(_match_options.get("starting_age_id", "")))
	if SkirmishContentRegistry.get_age_definition(initial_age) != null:
		_apply_starting_age(initial_age)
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
	_spawn_relic_pickups()
	var map_definition: MapDefinition = get_map_definition()
	_ford_points_available = map_definition != null and not map_definition.ford_points.is_empty()
	_rebuild_resource_map_context()
	_setup_visibility()
	_prewarm_route_blockers()
	_refresh_eliminations_and_victory()
	_invalidate_passive_income()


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
	var record: AutoAttackRecord = _auto_attack_state.get(unit_entity_id, null) as AutoAttackRecord
	return record.target_id if record != null else 0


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
	for unit: SkirmishUnitEntity in _unit_entities:
		if not unit.is_alive() or not _is_enemy_attack_target(unit, player_id):
			continue
		if is_fog_enabled() and not is_entity_visible_to(player_id, unit):
			continue
		ids.append(unit.entity_id)
	return ids


func _clear_auto_attack(unit_entity_id: int) -> void:
	_auto_attack_state.erase(unit_entity_id)


func _rebuild_resource_map_context() -> void:
	_resource_map_context = {
		"bounds": get_bounds(),
		"is_dry": Callable(self, "_is_resource_position_dry"),
		"walkable": Callable(self, "_is_wild_animal_position_walkable"),
		"sheep_walkable": Callable(self, "_is_sheep_position_allowed"),
		"ground_height": Callable(self, "_ground_height_at"),
		"plan_route": Callable(self, "plan_land_route"),
	}


## Sheep walk predicate matching [WildAnimalContext.position_allowed]: bounds
## inset plus dry land, without the wild-animal obstacle probe.
func _is_sheep_position_allowed(x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if not get_bounds().grow(-0.15).has_point(Vector2(x, z)):
		return false
	return _is_resource_position_dry(x, z)


func _setup_visibility() -> void:
	_auto_attack_state.clear()
	_auto_attack_visibility_caches.clear()
	_auto_idle_buffer.clear()
	var bounds: Rect2 = _map.get_playable_bounds() if _map != null else Rect2()
	_visibility_service.configure(
		bounds,
		bool(_match_options["fog_of_war_enabled"]),
		bool(_match_options["fog_start_explored"]),
		FOG_CELL_SIZE,
		_active_player_ids.duplicate()
	)
	_update_visibility()
	_visibility_update_countdown = FOG_UPDATE_INTERVAL_TICKS - 1
	_visibility_dirty = false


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
	_invalidate_passive_income()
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
	_invalidate_passive_income()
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
	var relic_building_multiplier: float = 1.0
	if _hero_rpg_service != null and _hero_rpg_service.has_player(player_id):
		relic_building_multiplier = _hero_rpg_service.get_relic_multiplier(player_id, "building_health_multiplier")
	stats["max_health"] = maxf(
		float(stats.get("max_health", 0.0)) * get_nation_building_hp_multiplier(player_id) * relic_building_multiplier,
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
	_spawn_ghost_player_economy()


## Spawns neutral resource bases around unused potential player spawn slots on
## oversized maps (e.g. a 2-player match on a four/six/eight-seat map) so empty
## regions still generate resources as if a player occupied them.
func _spawn_ghost_player_economy() -> void:
	var definition: MapDefinition = get_map_definition()
	if definition == null:
		return
	var capacity: int = clampi(definition.player_capacity, 2, 8)
	var spawn_count: int = maxi(definition.get_spawn_count(), 1)
	var used_slots: int = maxi(spawn_count, _active_player_ids.size())
	if capacity <= used_slots:
		return
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var ring_radius: float = float(preset.get("ring_radius", 0.0))
	if ring_radius <= 0.0:
		ring_radius = minf(bounds.size.x, bounds.size.y) * 0.31
	var longest: float = maxf(bounds.size.x, bounds.size.y)
	var radii := Vector2(
		ring_radius * bounds.size.x / maxf(longest, 0.001),
		ring_radius * bounds.size.y / maxf(longest, 0.001)
	)
	var existing_spawns: Array[Vector2] = []
	for index: int in range(spawn_count):
		existing_spawns.append(definition.get_spawn_xz(index))
	for player_id: int in _active_player_ids:
		var spawn: Vector3 = _spawn_position_for_player(player_id)
		existing_spawns.append(Vector2(spawn.x, spawn.z))
	var base_rotation: float = 0.0
	if not existing_spawns.is_empty():
		var delta0: Vector2 = existing_spawns[0] - center
		base_rotation = atan2(delta0.y, delta0.x) if delta0.length_squared() > 0.0001 else 0.0
	var ghost_slots: int = capacity - used_slots
	var placed_anchors: Array[Vector2] = []
	var slot_index: int = 0
	for slot: int in range(capacity):
		if placed_anchors.size() >= ghost_slots:
			break
		var angle: float = base_rotation + TAU * float(slot) / float(capacity)
		var ideal: Vector2 = center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y)
		var too_close: bool = false
		for existing: Vector2 in existing_spawns:
			if ideal.distance_to(existing) < 6.0:
				too_close = true
				break
		if too_close:
			continue
		var anchor: Vector2 = _find_ghost_anchor(ideal, bounds, existing_spawns, placed_anchors)
		if anchor == Vector2.INF:
			continue
		placed_anchors.append(anchor)
		_spawn_ghost_cluster(anchor, definition.terrain_seed + slot * 97 + slot_index)
		_ghost_resource_anchors.append(Vector3(anchor.x, _ground_height_at(anchor.x, anchor.y), anchor.y))
		slot_index += 1


func _is_river_at_xz(x: float, z: float) -> bool:
	var definition: MapDefinition = get_map_definition()
	return definition != null and TerrainShape.is_river(definition, x, z)


func _find_ghost_anchor(
	ideal: Vector2, bounds: Rect2, existing_spawns: Array[Vector2], placed: Array[Vector2]
) -> Vector2:
	for ring: float in [0.0, 1.2, 2.4, 3.6, 4.8, 6.0]:
		var steps: int = 1 if ring <= 0.0 else 12
		for step: int in range(steps):
			var angle: float = TAU * float(step) / float(steps)
			var candidate: Vector2 = ideal + Vector2(cos(angle), sin(angle)) * ring
			if not bounds.grow(-2.2).has_point(candidate):
				continue
			if is_water_position(candidate.x, candidate.y, 0.6):
				continue
			if _is_river_at_xz(candidate.x, candidate.y) or is_ford_at(candidate.x, candidate.y):
				continue
			if _is_mountain_blocked(candidate.x, candidate.y, 1.0):
				continue
			var ok: bool = true
			for other: Vector2 in existing_spawns + placed:
				if candidate.distance_to(other) < 7.0:
					ok = false
					break
			if ok:
				return candidate
	return Vector2.INF


func _spawn_ghost_cluster(anchor: Vector2, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.ghost_base.%d.%d" % [int(anchor.x * 10.0), int(anchor.y * 10.0) ^ seed_value])
	var base_angle: float = rng.randf_range(0.0, TAU)
	_spawn_ghost_node(&"gold", rng.randi_range(MapBiomeProfile.GOLD_HOME_AMOUNT.x, MapBiomeProfile.GOLD_HOME_AMOUNT.y), anchor, base_angle + 0.0, 4.2)
	_spawn_ghost_node(&"gold", rng.randi_range(MapBiomeProfile.GOLD_HOME_AMOUNT.x, MapBiomeProfile.GOLD_HOME_AMOUNT.y), anchor, base_angle + 0.62, 4.2)
	_spawn_ghost_node(&"gold", rng.randi_range(MapBiomeProfile.GOLD_HOME_AMOUNT.x, MapBiomeProfile.GOLD_HOME_AMOUNT.y), anchor, base_angle - 0.62, 4.2)
	_spawn_ghost_node(&"stone", rng.randi_range(MapBiomeProfile.STONE_HOME_AMOUNT.x, MapBiomeProfile.STONE_HOME_AMOUNT.y), anchor, base_angle + PI + 0.28, 4.0)
	_spawn_ghost_node(&"stone", rng.randi_range(MapBiomeProfile.STONE_HOME_AMOUNT.x, MapBiomeProfile.STONE_HOME_AMOUNT.y), anchor, base_angle + PI - 0.28, 4.0)
	for index: int in range(MapBiomeProfile.BERRY_PATCH_SIZE):
		var berry_angle: float = base_angle + PI * 0.5 + TAU * float(index % 6) / 6.0
		_spawn_ghost_node(&"berry", rng.randi_range(MapBiomeProfile.BERRY_AMOUNT.x, MapBiomeProfile.BERRY_AMOUNT.y), anchor, berry_angle, 3.4)
	for index: int in range(MapBiomeProfile.WOOD_STACKS_PER_PLAYER):
		var wood_angle: float = base_angle + (-1.15 if index == 0 else 1.15)
		_spawn_ghost_node(&"wood", rng.randi_range(MapBiomeProfile.WOOD_STACK_AMOUNT.x, MapBiomeProfile.WOOD_STACK_AMOUNT.y), anchor, wood_angle, 2.8)
	for index: int in range(2):
		var sheep_angle: float = base_angle + (0.35 if index == 0 else -0.35)
		_spawn_ghost_node(&"sheep", MapBiomeProfile.SHEEP_AMOUNT, anchor, sheep_angle, 6.0)
	var tree_species: Array[StringName] = [&"pine", &"oak", &"birch", &"maple"]
	for index: int in range(4):
		var tree_angle: float = base_angle + 1.9 + TAU * float(index) / 4.0
		_spawn_ghost_node(&"tree", rng.randi_range(95, 135), anchor, tree_angle, 5.4, tree_species[index % tree_species.size()])


func _spawn_ghost_node(
	kind: StringName,
	amount: int,
	anchor: Vector2,
	angle: float,
	radius: float,
	variant: StringName = &""
) -> void:
	var desired: Vector2 = anchor + Vector2(cos(angle), sin(angle)) * radius
	var spot: Vector2 = _find_ghost_resource_spot(kind, desired)
	if spot == Vector2.INF:
		return
	_spawn_resource_node(kind, amount, spot, variant)


func _find_ghost_resource_spot(kind: StringName, desired: Vector2) -> Vector2:
	for ring: float in [0.0, 0.7, 1.4, 2.1, 2.8, 3.6]:
		var stems: int = 1 if ring <= 0.0 else 10
		for step: int in range(stems):
			var angle: float = TAU * float(step) / float(stems)
			var candidate: Vector2 = desired + Vector2(cos(angle), sin(angle)) * ring
			if _ghost_resource_spot_ok(kind, candidate):
				return candidate
	return Vector2.INF


func _ghost_resource_spot_ok(kind: StringName, candidate: Vector2) -> bool:
	var bounds: Rect2 = get_bounds().grow(-(RESOURCE_BOUNDS_INSET + 0.5))
	if not bounds.has_point(candidate):
		return false
	if kind == &"fish":
		return is_naval_water_position(candidate.x, candidate.y, 0.8)
	if is_water_position(candidate.x, candidate.y, 0.25):
		return false
	if _is_river_at_xz(candidate.x, candidate.y) or is_ford_at(candidate.x, candidate.y):
		return false
	if not _is_resource_position_dry(candidate.x, candidate.y):
		return false
	if _is_mountain_blocked(candidate.x, candidate.y, 0.6):
		return false
	var min_spacing: float = 1.35 if kind == &"tree" else 1.7
	for other: ResourceNodeEntity in _resource_node_entities:
		if not is_instance_valid(other):
			continue
		if kind != &"fish" and _planar_distance_xz(
			Vector3(candidate.x, 0.0, candidate.y), other.global_position
		) < min_spacing:
			return false
	return true


## Anchors of neutral ghost-player resource bases created in empty spawn areas.
func get_ghost_resource_anchors() -> Array[Vector3]:
	return _ghost_resource_anchors.duplicate()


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
	for node: ResourceNodeEntity in _resource_node_entities:
		if is_instance_valid(node) and Vector2(node.global_position.x, node.global_position.z).distance_to(candidate) < ANIMAL_NODE_CLEARANCE:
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
	if entity is SkirmishUnitEntity:
		_unit_entities.append(entity as SkirmishUnitEntity)
		_invalidate_passive_income()
		_visibility_dirty = true
	elif entity is BuildingEntity:
		_building_entities.append(entity as BuildingEntity)
		_invalidate_passive_income()
		_visibility_dirty = true
	elif entity is ResourceNodeEntity:
		_resource_node_entities.append(entity as ResourceNodeEntity)
	add_child(entity)
	entity_spawned.emit(entity)


## Removes one registered entity from _entities and its maintained kind list.
func _unregister_entity(entity_id: int, entity: Node3D) -> void:
	_entities.erase(entity_id)
	if entity is SkirmishUnitEntity:
		_unit_entities.erase(entity as SkirmishUnitEntity)
		_invalidate_passive_income()
		_visibility_dirty = true
	elif entity is BuildingEntity:
		_building_entities.erase(entity as BuildingEntity)
		_invalidate_passive_income()
		_visibility_dirty = true
	elif entity is ResourceNodeEntity:
		_resource_node_entities.erase(entity as ResourceNodeEntity)


func _invalidate_passive_income() -> void:
	_passive_income_version += 1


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
	_sync_natural_obstacle_node(node)
	return node


## Ground anchor for a building footprint: highest of 9 footprint samples (centre,
## 4 corners, 4 edge midpoints). The Foundation skirt (1.0 m) covers the rest.
func _building_anchor_y(definition: BuildingDefinition, position: Vector3, yaw: float = 0.0) -> float:
	if definition != null and definition.is_bridge:
		return get_water_level()
	var map_definition: MapDefinition = get_map_definition()
	if definition == null or map_definition == null:
		return _ground_height_at(position.x, position.z)
	var footprint: Vector2 = definition.footprint
	if is_zero_approx(yaw):
		return BuildingGrounding.sample_anchor_y(map_definition, position, footprint)
	# Rotated walls/gates sample their true OBB corners and edge midpoints so
	# no corner sinks under sloped terrain.
	var half: Vector2 = footprint * 0.5
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	var anchor: float = TerrainShape.height_at(map_definition, position.x, position.z)
	for local_x: float in [-half.x, 0.0, half.x]:
		for local_z: float in [-half.y, 0.0, half.y]:
			if is_zero_approx(local_x) and is_zero_approx(local_z):
				continue
			var wx: float = position.x + local_x * c + local_z * s
			var wz: float = position.z - local_x * s + local_z * c
			anchor = maxf(anchor, TerrainShape.height_at(map_definition, wx, wz))
	return anchor


## Effective placement yaw: only movement-blocking structures (walls and gates)
## may rotate; ordinary buildings always face 0. Square wall footprints fold
## into [0, 90] degrees.
func _normalize_building_yaw(definition: BuildingDefinition, yaw: float) -> float:
	if definition == null or not definition.blocks_movement:
		return 0.0
	return WallLinePlanner.normalize_wall_yaw(yaw)


## Placement OBB for a definition at [param position] / [param yaw].
func _definition_obb(definition: BuildingDefinition, position: Vector3, yaw: float = 0.0) -> Dictionary:
	var footprint: Vector2 = definition.footprint if definition != null else Vector2(2.2, 2.2)
	var effective_yaw: float = _normalize_building_yaw(definition, yaw)
	return FootprintCollision.make_obb(Vector2(position.x, position.z), footprint, effective_yaw)


## Live OBB for an existing building (uses its stored rotation/yaw).
func get_building_obb(building: BuildingEntity) -> Dictionary:
	if building == null or not is_instance_valid(building):
		return FootprintCollision.make_obb(Vector2.ZERO, Vector2(2.2, 2.2), 0.0)
	var footprint: Vector2 = building.definition.footprint if building.definition != null else Vector2(2.2, 2.2)
	return FootprintCollision.make_building_obb(building.global_position, footprint, building.get_yaw())


func _spawn_building(
	player_id: int,
	building_id: StringName,
	position: Vector3,
	constructed: bool,
	yaw: float = 0.0
) -> BuildingEntity:
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null or not is_finite(position.x) or not is_finite(position.z):
		return null
	var effective_yaw: float = _normalize_building_yaw(definition, yaw)
	var building := BuildingEntity.new()
	var building_entity_id: int = _next_entity_id
	_next_entity_id += 1
	var stats: Dictionary = _resolve_building_stats_for(player_id, definition)
	building.setup(building_entity_id, definition, player_id, constructed, stats)
	if definition.is_bridge and constructed:
		building.owner_player_id = 0
	building.rotation.y = effective_yaw
	building.position = Vector3(position.x, _building_anchor_y(definition, position, effective_yaw), position.z)
	if definition.is_field():
		building.ensure_field_state(constructed)
		building.apply_field_visual(building.get_field_state().get_state())
	building.get_state().died.connect(_on_building_died.bind(building))
	_register_entity(building, building_entity_id)
	_initialize_gate_state(building)
	if constructed and _definition_blocks_land_units(definition):
		_invalidate_routes()
	return building


# --- Gate state machine -------------------------------------------------------

## Seeds a closed gate record for [param building] (clears stale state for
## non-gates). Called on spawn and after an in-place upgrade.
func _initialize_gate_state(building: BuildingEntity) -> void:
	if building == null:
		return
	var entity_id: int = building.entity_id
	if building.definition != null and building.definition.is_gate:
		_gate_states[entity_id] = GATE_STATE_CLOSED
		_gate_progress[entity_id] = 0.0
	else:
		_gate_states.erase(entity_id)
		_gate_progress.erase(entity_id)


## Current gate phase for [param entity_id], or &"" when the entity is not a gate.
func get_gate_state(entity_id: int) -> StringName:
	var state: Variant = _gate_states.get(entity_id)
	if state is StringName:
		return state as StringName
	return &""


## True while [param entity_id] is a gate in the fully OPEN phase (every unit,
## including enemies, may pass; closed/opening/closing still block everyone).
func is_gate_open(entity_id: int) -> bool:
	return get_gate_state(entity_id) == GATE_STATE_OPEN


## 0..1 openness progress of a gate (0 closed, 1 fully open).
func get_gate_progress(entity_id: int) -> float:
	return clampf(float(_gate_progress.get(entity_id, 0.0)), 0.0, 1.0)


func _set_gate_state(building: BuildingEntity, new_state: StringName, progress: float = -1.0) -> void:
	if building == null:
		return
	var entity_id: int = building.entity_id
	var previous: StringName = get_gate_state(entity_id)
	if progress >= 0.0:
		_gate_progress[entity_id] = clampf(progress, 0.0, 1.0)
	elif new_state == GATE_STATE_CLOSED:
		_gate_progress[entity_id] = 0.0
	elif new_state == GATE_STATE_OPEN:
		_gate_progress[entity_id] = 1.0
	_gate_states[entity_id] = new_state
	if previous != new_state:
		# Only OPEN lets units through, so only transitions across OPEN change
		# blocking; invalidate unconditionally so caches stay simple and safe.
		_invalidate_routes()
		if new_state == GATE_STATE_OPEN:
			_replan_moving_land_units_for_open_gate(building)
		gate_state_changed.emit(entity_id, previous, new_state)


## Replans land move routes that were computed while a gate was closed so
## units use the freshly opened gateway instead of walking the old detour.
static func _world_unit_worker_task_uses_route(task: StringName) -> bool:
	return (
		task == SkirmishUnitEntity.TASK_GATHER or task == SkirmishUnitEntity.TASK_DELIVER
		or task == SkirmishUnitEntity.TASK_BUILD or task == SkirmishUnitEntity.TASK_REPAIR
		or task == SkirmishUnitEntity.TASK_PLANT
	)


func _replan_moving_land_units_for_open_gate(gate: BuildingEntity) -> void:
	var gate_pos: Vector3 = gate.global_position
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var task: StringName = unit.get_worker_task()
		if task == SkirmishUnitEntity.TASK_ATTACK:
			_attack_route_targets.erase(unit.entity_id)
			_clear_attack_route(unit)
			continue
		if task != SkirmishUnitEntity.TASK_MOVE:
			if unit.has_move_via() and _world_unit_worker_task_uses_route(task):
				unit.set_move_via([] as Array[Vector3])
				if _worker_service != null:
					_worker_service.clear_route_targets()
			continue
		if not unit.has_move_via() and _planar_distance_xz(unit.global_position, gate_pos) > 16.0:
			continue
		if _planar_distance_xz(unit.global_position, gate_pos) > 28.0 and not unit.has_move_via():
			continue
		_replan_unit_route(unit)


## Friendly (same team) living unit within the gate trigger radius.
func _gate_has_friendly_in_radius(gate: BuildingEntity) -> bool:
	if gate == null or gate.definition == null:
		return false
	var radius: float = maxf(gate.definition.gate_trigger_radius, 0.0)
	var radius_sq: float = radius * radius
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		if is_hostile(gate.owner_player_id, unit.owner_player_id):
			continue
		var dx: float = unit.global_position.x - gate.global_position.x
		var dz: float = unit.global_position.z - gate.global_position.z
		if dx * dx + dz * dz <= radius_sq:
			return true
	return false


## Any living land unit (friend or enemy) overlapping the gate's doorway OBB
## grown by the unit body radius; used to delay closing while units pass.
func _gate_has_unit_overlap(gate: BuildingEntity) -> bool:
	if gate == null:
		return false
	var obb: Dictionary = get_building_obb(gate)
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		if FootprintCollision.circle_overlap(
			obb, Vector2(unit.global_position.x, unit.global_position.z),
			UNIT_BODY_RADIUS + 0.05
		):
			return true
	return false


## Advances every gate's timed state machine:
## Closed -> Opening (gate_open_seconds) -> Open -> Closing (gate_close_seconds)
## -> Closed. Approaching friendly units trigger opening (enemies never do);
## any unit overlapping the gateway reverses Closing back to Opening and keeps
## Open from closing. Breached gates keep their permanent passage state.
func _tick_gates(delta: float) -> void:
	var buildings: Array[BuildingEntity] = _tick_building_buffer
	buildings.clear()
	buildings.append_array(_building_entities)
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive():
			continue
		if not building.is_constructed() or building.definition == null or not building.definition.is_gate:
			continue
		var entity_id: int = building.entity_id
		if _wall_breach_states.has(entity_id):
			continue
		if not _gate_states.has(entity_id):
			_gate_states[entity_id] = GATE_STATE_CLOSED
			_gate_progress[entity_id] = 0.0
		var state: StringName = _gate_states[entity_id] as StringName
		var progress: float = clampf(float(_gate_progress.get(entity_id, 0.0)), 0.0, 1.0)
		var definition: BuildingDefinition = building.definition
		match state:
			GATE_STATE_CLOSED:
				if _gate_has_friendly_in_radius(building):
					_set_gate_state(building, GATE_STATE_OPENING, 0.0)
			GATE_STATE_OPENING:
				progress = minf(progress + delta / maxf(definition.gate_open_seconds, 0.05), 1.0)
				_gate_progress[entity_id] = progress
				if progress >= 1.0 - 0.00001:
					_set_gate_state(building, GATE_STATE_OPEN, 1.0)
			GATE_STATE_OPEN:
				if not _gate_has_friendly_in_radius(building) and not _gate_has_unit_overlap(building):
					_set_gate_state(building, GATE_STATE_CLOSING, 1.0)
			GATE_STATE_CLOSING:
				if _gate_has_friendly_in_radius(building) or _gate_has_unit_overlap(building):
					# Re-open: reverse smoothly from the current openness.
					_set_gate_state(building, GATE_STATE_OPENING, progress)
				else:
					progress = maxf(progress - delta / maxf(definition.gate_close_seconds, 0.05), 0.0)
					_gate_progress[entity_id] = progress
					if progress <= 0.00001:
						_set_gate_state(building, GATE_STATE_CLOSED, 0.0)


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
	if _hero_rpg_service != null and _hero_rpg_service.has_player(player_id):
		unit.set_relic_move_speed_multiplier(
			_hero_rpg_service.get_relic_multiplier(player_id, "move_speed_multiplier")
		)
	var spawn_spot: Vector3 = _resolve_unit_spawn_position(
		_clamp_to_bounds(position, MOVE_BOUNDS_INSET), definition
	)
	var spawn_y: float = get_water_level() if definition.is_naval() else _ground_height_at(spawn_spot.x, spawn_spot.z)
	unit.position = Vector3(spawn_spot.x, spawn_y, spawn_spot.z)
	unit.set_movement_blocker(
		Callable(self, "is_position_blocked_for_unit").bind(UNIT_BODY_RADIUS, definition.movement_domain)
	)
	unit.get_state().died.connect(_on_unit_died.bind(unit))
	_register_entity(unit, unit_entity_id)
	if _combat_resolver.is_morale_enabled():
		_combat_resolver.register_unit(unit_entity_id)
	return unit


## Keeps an open spawn point exact; when a requested spawn overlaps a static
## blocker (resource node, natural obstacle, wall/building, water), searches
## deterministic rings for the nearest free land/water point so a freshly
## spawned unit is never trapped inside a blocker it cannot step out of.
func _resolve_unit_spawn_position(position: Vector3, definition: UnitDefinition) -> Vector3:
	var clamped: Vector3 = _clamp_to_bounds(position, MOVE_BOUNDS_INSET)
	var domain: StringName = definition.movement_domain if definition != null else &"land"
	if not is_position_blocked_for_unit(clamped.x, clamped.z, UNIT_BODY_RADIUS, domain):
		return clamped
	for ring: float in [0.5, 0.8, 1.1, 1.5, 2.0, 2.6, 3.3, 4.0, 5.0]:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var candidate: Vector3 = _clamp_to_bounds(
				Vector3(clamped.x + cos(angle) * ring, clamped.y, clamped.z + sin(angle) * ring),
				MOVE_BOUNDS_INSET
			)
			if not is_position_blocked_for_unit(candidate.x, candidate.z, UNIT_BODY_RADIUS, domain):
				return candidate
	return clamped


## Spawns the nation hero for [param player_id] at [param base_position].
## Heroes are zero-population units flagged with `is_hero` metadata so world
## queries can identify them; the hero is validated through the same combat,
## fog and damage pipeline as every other unit.
func _spawn_nation_hero(player_id: int, base_position: Vector3) -> SkirmishUnitEntity:
	return _spawn_nation_hero_at(player_id, base_position + HERO_SPAWN_OFFSET)


## Spawns the nation hero at an exact world position (already validated by the
## caller) and clears any fallen-hero record once the spawn succeeds.
func _spawn_nation_hero_at(player_id: int, spawn_position: Vector3) -> SkirmishUnitEntity:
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
		player_id, unit_definition, spawn_position
	)
	if unit == null:
		return null
	unit.set_meta(&"is_hero", true)
	unit.set_meta(&"hero_id", hero_definition.hero_id)
	if _hero_rpg_service != null:
		_hero_rpg_service.register_hero(player_id, hero_definition)
		_refresh_player_relic_effects(player_id)
	_fallen_heroes.erase(player_id)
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


## True when (x, z) is any gameplay water (lake, ponds, ocean or river, fords
## excluded). Positive [param margin] shrinks usable water.
func is_water_position(x: float, z: float, margin: float = 0.0) -> bool:
	var definition: MapDefinition = get_map_definition()
	if definition == null:
		return false
	return TerrainShape.is_water(definition, x, z, margin)


## True when (x, z) is navigable ship water (lake, ponds or ocean; rivers are
## too narrow for ships). Positive [param margin] shrinks usable water.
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
	_research_paid_costs.erase(player_id)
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
	_invalidate_passive_income()
	var effects: Dictionary = get_effects(player_id)
	var gather_multiplier: float = SkirmishTechBonuses.get_multiplier(effects, "gather_rate_multiplier")
	var build_multiplier: float = SkirmishTechBonuses.get_multiplier(effects, "build_speed_multiplier")
	for unit: SkirmishUnitEntity in _unit_entities:
		if unit.owner_player_id != player_id or not unit.is_alive() or unit.definition == null:
			continue
		unit.apply_resolved_stats(_resolve_unit_stats_for(player_id, unit.definition))
		unit.set_economy_multipliers(gather_multiplier, build_multiplier)
	for building: BuildingEntity in _building_entities:
		if building.owner_player_id != player_id or not building.is_alive() or building.definition == null:
			continue
		var building_stats: Dictionary = _resolve_building_stats_for(player_id, building.definition)
		building.apply_resolved_stats(building_stats)


# --- Getters ----------------------------------------------------------------

## Returns the per-player wallet map: { player_id: ResourceInventory }.
func get_economy() -> Dictionary:
	return _economies


func get_bounds() -> Rect2:
	return _map.get_playable_bounds() if _map != null else Rect2()


func get_units(player_id: int) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _unit_entities:
		if unit.owner_player_id == player_id and unit.is_alive():
			result.append(unit)
	return result


func get_buildings(player_id: int) -> Array[BuildingEntity]:
	var result: Array[BuildingEntity] = []
	for building: BuildingEntity in _building_entities:
		if building.owner_player_id == player_id and building.is_alive():
			result.append(building)
	return result


## Alive units/buildings grouped by owner in one _entities pass. Used by
## per-viewer snapshot extraction so each viewer no longer scans the whole
## entity list once per player (8 players x 8 viewers).
func get_alive_entities_by_owner() -> Dictionary:
	var units_by_owner: Dictionary = {}
	var buildings_by_owner: Dictionary = {}
	for unit: SkirmishUnitEntity in _unit_entities:
		if not unit.is_alive():
			continue
		var unit_owner: int = unit.owner_player_id
		var unit_list: Array = units_by_owner.get(unit_owner, []) as Array
		if not units_by_owner.has(unit_owner):
			units_by_owner[unit_owner] = unit_list
		unit_list.append(unit)
	for building: BuildingEntity in _building_entities:
		if not building.is_alive():
			continue
		var building_owner: int = building.owner_player_id
		var building_list: Array = buildings_by_owner.get(building_owner, []) as Array
		if not buildings_by_owner.has(building_owner):
			buildings_by_owner[building_owner] = building_list
		building_list.append(building)
	return {"units": units_by_owner, "buildings": buildings_by_owner}


func get_resource_nodes() -> Array[ResourceNodeEntity]:
	var result: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in _resource_node_entities:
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
	for node: ResourceNodeEntity in _resource_node_entities:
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
	for prerequisite_id: StringName in definition.prerequisite_buildings:
		if not _has_completed_building(player_id, prerequisite_id):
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


## Upgrade target definition for an existing building. [param target_id] empty
## selects the primary (first) option; unknown/unsupported ids return null.
func get_upgrade_target_definition(building_entity_id: int, target_id: StringName = &"") -> BuildingDefinition:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or building.definition == null:
		return null
	var wanted: StringName = target_id
	if wanted == &"":
		var options: Array[StringName] = building.definition.get_upgrade_target_ids()
		if options.is_empty():
			return null
		wanted = options[0]
	elif not building.definition.get_upgrade_target_ids().has(wanted):
		return null
	return get_building_definition(wanted)

## Target cost for one upgrade option (primary when [param target_id] empty);
## zeros when there is no such upgrade.
func get_upgrade_cost(building_entity_id: int, target_id: StringName = &"") -> Dictionary:
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, target_id)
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


func get_upgrade_time(building_entity_id: int, target_id: StringName = &"") -> float:
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, target_id)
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
## effective conditional income (all rates include passive conditions, Field
## aura scaling and the owner's active multiplier chain).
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


## Effective base building rate after passive condition and Field-aura scaling,
## before nation/trader/relic player multipliers. 0.0 when inactive or invalid.
func get_building_effective_food_income(building: BuildingEntity) -> float:
	return _get_effective_building_income(building, PassiveIncomeRules.RESOURCE_FOOD)


## Effective base building gold rate after the trade-network condition, before
## player multipliers. 0.0 when inactive or invalid.
func get_building_effective_gold_income(building: BuildingEntity) -> float:
	return _get_effective_building_income(building, PassiveIncomeRules.RESOURCE_GOLD)


## Number of own completed living Fields inside [param building]'s Field aura
## (0 when not built/alive or when the building has no Field-aura income).
func get_farm_field_count(building: BuildingEntity) -> int:
	if building == null or building.definition == null:
		return 0
	if not building.is_alive() or not building.is_constructed():
		return 0
	var breakdown: Dictionary = _get_passive_income_breakdown_cached(building.owner_player_id)
	for raw_row: Variant in breakdown.get("rows", []) as Array:
		var row: Dictionary = raw_row as Dictionary
		if row.get("source_kind") != PassiveIncomeRules.SOURCE_KIND_BUILDING:
			continue
		if int(row.get("entity_id", 0)) != building.entity_id:
			continue
		if row.get("condition_kind") == PassiveIncomeRules.KIND_FIELD_AURA:
			return int(row.get("field_count", 0))
	return 0


func _get_effective_building_income(building: BuildingEntity, resource_kind: StringName) -> float:
	if building == null or building.definition == null:
		return 0.0
	if not building.is_alive() or not building.is_constructed():
		return 0.0
	var breakdown: Dictionary = _get_passive_income_breakdown_cached(building.owner_player_id)
	for raw_row: Variant in breakdown.get("rows", []) as Array:
		var row: Dictionary = raw_row as Dictionary
		if row.get("source_kind") != PassiveIncomeRules.SOURCE_KIND_BUILDING:
			continue
		if int(row.get("entity_id", 0)) != building.entity_id:
			continue
		if row.get("resource_kind") != resource_kind:
			continue
		return float(row.get("condition_rate", 0.0))
	return 0.0


## Full conditional passive-income breakdown for [param player_id]:
## {player_id, rows, food_per_second, gold_per_second, trade_gold_per_second,
##  mana_per_second, site_*_per_second, gold_income_multiplier,
##  food_income_multiplier, active_source_count, inactive_source_count}.
## Totals equal the matching get_player_*_income_per_second() getters; rows are
## deterministically sorted by PassiveIncomeRules. Returns the shared cached
## snapshot: callers must treat it as read-only.
func get_passive_income_breakdown(player_id: int) -> Dictionary:
	return _get_passive_income_breakdown_cached(player_id)


## Shared cached breakdown for hot tick/query paths. The returned dictionary
## must be treated as read-only; every relevant entity/economy/territory
## change bumps [_passive_income_version] so the cache rebuilds lazily.
func _get_passive_income_breakdown_cached(player_id: int) -> Dictionary:
	var cached_variant: Variant = _passive_income_cache.get(player_id)
	if cached_variant is Dictionary:
		var cached: Dictionary = cached_variant as Dictionary
		if int(cached.get("version", -1)) == _passive_income_version:
			return cached["breakdown"] as Dictionary
	var buildings_snapshot: Array[Dictionary] = []
	for building: BuildingEntity in get_buildings(player_id):
		if building == null or building.definition == null:
			continue
		buildings_snapshot.append({
			"entity_id": building.entity_id,
			"owner_id": building.owner_player_id,
			"position": Vector2(building.global_position.x, building.global_position.z),
			"constructed": building.is_constructed(),
			"alive": building.is_alive(),
			"definition": building.definition,
		})
	var units_snapshot: Array[Dictionary] = []
	for unit: SkirmishUnitEntity in get_units(player_id):
		if unit == null or unit.definition == null:
			continue
		units_snapshot.append({
			"entity_id": unit.entity_id,
			"owner_id": unit.owner_player_id,
			"alive": unit.is_alive(),
			"definition": unit.definition,
			"specialization_id": unit.get_specialization(),
		})
	var hero_snapshot: Dictionary = {"alive": false, "equipped_relic_ids": [] as Array[StringName]}
	var hero_unit: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero_unit != null and hero_unit.is_alive():
		hero_snapshot["alive"] = true
		var relic_view: Dictionary = get_hero_relic(player_id)
		var equipped_raw: Variant = relic_view.get("equipped_relic_ids", [])
		var equipped_ids: Array[StringName] = []
		if equipped_raw is Array:
			for raw_id: Variant in equipped_raw as Array:
				equipped_ids.append(StringName(str(raw_id)))
		hero_snapshot["equipped_relic_ids"] = equipped_ids
	var sites_snapshot: Array[Dictionary] = []
	var player_team: int = get_player_team(player_id)
	for raw_site: Variant in get_capture_sites():
		if not (raw_site is Dictionary):
			continue
		var site: Dictionary = raw_site as Dictionary
		var site_def: CaptureSiteDefinition = site.get("definition") as CaptureSiteDefinition
		if site_def == null:
			continue
		var owner_team: int = int(site.get("owner_team", 0))
		sites_snapshot.append({
			"site_id": site.get("site_id", &""),
			"name": site_def.display_name,
			"owner_team": owner_team,
			"player_team": player_team,
			"owner_team_alive": _is_team_alive_for_passive_income(owner_team),
			"contested": bool(site.get("contested", false)),
			"definition": site_def,
		})
	var relic_specs: Array[Dictionary] = []
	if _hero_rpg_service != null:
		for relic_id: StringName in [&"relic.sunstone", &"relic.mana_crystal"]:
			var relic: RelicDefinition = _hero_rpg_service.get_relic_definition(relic_id)
			if relic == null:
				continue
			var bonuses: Dictionary = relic.get_bonuses()
			if relic_id == &"relic.sunstone":
				relic_specs.append({
					"relic_id": relic_id, "display_name": relic.display_name,
					"resource_kind": PassiveIncomeRules.RESOURCE_GOLD, "base_rate": 0.0,
					"modifier_bonus": float(bonuses.get("gold_income_multiplier", 0.0)),
					"bonus_key": "gold_income_multiplier",
				})
			elif relic_id == &"relic.mana_crystal":
				relic_specs.append({
					"relic_id": relic_id, "display_name": relic.display_name,
					"resource_kind": PassiveIncomeRules.RESOURCE_MANA,
					"base_rate": float(bonuses.get("mana_per_second", 0.0)),
					"modifier_bonus": 0.0, "bonus_key": "mana_per_second",
				})
	var multipliers: Dictionary = {
		"gold_income_multiplier": _get_player_gold_income_multiplier(player_id),
		"food_income_multiplier": get_nation_food_income_multiplier(player_id),
	}
	var breakdown: Dictionary = PassiveIncomeRules.build_player_breakdown(
		player_id, buildings_snapshot, units_snapshot, hero_snapshot,
		sites_snapshot, relic_specs, multipliers
	)
	_passive_income_cache[player_id] = {
		"version": _passive_income_version,
		"breakdown": breakdown,
	}
	return breakdown


func _is_team_alive_for_passive_income(team_id: int) -> bool:
	if team_id <= 0:
		return false
	for player_id: int in _active_player_ids:
		if get_player_team(player_id) == team_id and not is_player_eliminated(player_id):
			return true
	return false


## Effective passive food income per second: sum of condition-active building
## food rates (Field aura included; 0 without an own Field in aura), scaled by
## the nation food income multiplier.
func get_player_food_income_per_second(player_id: int) -> float:
	return float(_get_passive_income_breakdown_cached(player_id).get("food_per_second", 0.0))


## Effective passive gold income per second from buildings: Market/Bazaar/
## Caravanserai pay only with an active trade network (own living Trader or
## Merchant Cog); scaled by the gold-income multiplier chain when active.
func get_player_gold_income_per_second(player_id: int) -> float:
	return float(_get_passive_income_breakdown_cached(player_id).get("gold_per_second", 0.0))


## Effective passive trade gold per second: Merchant Cog pays only with an own
## completed Market/Bazaar/Caravanserai trade hub; scaled by the same gold chain.
func get_player_trade_gold_per_second(player_id: int) -> float:
	return float(_get_passive_income_breakdown_cached(player_id).get("trade_gold_per_second", 0.0))


## Sanitized authored passive trade gold per second for a single unit definition
## (before the trade-hub condition and income multipliers).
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
	# Sunstone (and any future gold-income relic) applies only while a living
	# hero carries it; hero death drops relics, and the live-hero check is an
	# explicit second guard for the HERO_RELIC passive condition.
	var relic_multiplier: float = 1.0
	if _hero_rpg_service != null and _hero_rpg_service.has_player(player_id) and get_hero_unit(player_id) != null:
		relic_multiplier = _hero_rpg_service.get_relic_multiplier(player_id, "gold_income_multiplier")
	return best * get_nation_gold_income_multiplier(player_id) * relic_multiplier


func get_population(player_id: int) -> Dictionary:
	var used: int = 0
	for unit: SkirmishUnitEntity in _unit_entities:
		if unit.owner_player_id == player_id and unit.is_alive() and unit.definition != null:
			used += unit.definition.population_cost
	var cap: int = 0
	for building: BuildingEntity in _building_entities:
		if (
			building.owner_player_id == player_id and building.is_alive()
			and building.is_constructed() and building.definition != null
		):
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
	# Tiered buildings (Veteran/Elite Barracks, Archery Range, Stable) host the
	# same technologies as their base family building.
	var family_ids: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if family_ids.is_empty():
		family_ids.append(building_id)
	for tech_id: StringName in get_technology_ids():
		var definition: TechnologyDefinition = get_technology_definition(tech_id)
		if definition != null and family_ids.has(definition.required_building):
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
	var nation: NationDefinition = get_player_nation(player_id) if _nations_active else null
	var nation_id: StringName = nation.nation_id if nation != null else &""
	var cache_key: String = "%d|%s|%d|%d|%s" % [
		player_id, key, current_order, 1 if _nations_active else 0, String(nation_id)
	]
	var cached: Variant = _unlocked_list_cache.get(cache_key)
	if cached is Array:
		return cached as Array[StringName]
	var unlocked: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(current_order)
	var source: Array = unlocked.get(key, []) as Array
	for item: Variant in source:
		result.append(StringName(item))
	# Shared content is always included above; once nations are assigned, add
	# this player's own nation uniques whose unlock age order is at or below the
	# current age. Other nations' uniques are never added (_nation_lock_reason).
	if _nations_active and nation != null and (key == "units" or key == "buildings"):
		var unique_ids: Array[StringName] = nation.unique_units if key == "units" else nation.unique_buildings
		for item_id: StringName in unique_ids:
			if result.has(item_id):
				continue
			var unlock_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(item_id)
			if unlock_age != null and unlock_age.order <= current_order:
				result.append(item_id)
	_unlocked_list_cache[cache_key] = result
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


## Effective training cost of [param unit_id] for [param player_id].
## Workers use the player's nation cost table when nations are active (e.g.
## Aurelith gold, Dunescar food, Ironvale stone, Thornwood wood); every other
## unit and legacy/sandbox worlds without active nations fall back to the
## authored UnitDefinition cost. Always returns a fresh dictionary.
func get_unit_cost(player_id: int, unit_id: StringName) -> Dictionary:
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null:
		return {}
	if unit_id == &"unit.worker" and _nations_active:
		var nation: NationDefinition = get_player_nation(player_id)
		if nation != null:
			var nation_cost: Dictionary = nation.get_worker_cost()
			if not nation_cost.is_empty():
				return nation_cost
	return definition.get_cost()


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


## Server-authoritative surrender intent. Accepts only an active, non-eliminated
## player in a live match; duplicate/ended/invalid requests return false.
## Ends the match once through [method _end_match] with reason `resign`.
## Winner policy: the resigner's team forfeits; the winner is the opposing
## living team. When several opposing teams remain (FFA), the highest territory
## score wins (ties -> lowest team id); without territory the lowest opposing
## team id wins deterministically. The winner player is resolved from that team
## by [method _winner_player_for_team] (lowest human, else lowest member).
func request_resign(player_id: int) -> bool:
	if not _is_match_live():
		return false
	if not is_active_player(player_id) or is_player_eliminated(player_id):
		return false
	var winner_id: int = _resign_winner_player_for(player_id)
	if winner_id <= 0 or winner_id == player_id:
		return false
	_end_match(winner_id, MATCH_REASON_RESIGN)
	return true


## Deterministic opposing winner for [method request_resign]; 0 when no living
## hostile player remains.
func _resign_winner_player_for(resigning_player_id: int) -> int:
	var team_scores: Dictionary = (
		_territory_service.get_team_scores() if _territory_service.is_enabled() else {}
	)
	var teams: Array[int] = []
	var opposing_players: Array[int] = []
	for candidate_id: int in get_hostile_player_ids(resigning_player_id):
		if is_player_eliminated(candidate_id):
			continue
		opposing_players.append(candidate_id)
		var team_id: int = get_player_team(candidate_id)
		if team_id > 0 and not teams.has(team_id):
			teams.append(team_id)
	if opposing_players.is_empty():
		return 0
	if not teams.is_empty():
		teams.sort()
		var winning_team: int = teams[0]
		if teams.size() > 1 and not team_scores.is_empty():
			var best_score: float = -INF
			for team_id: int in teams:
				var score: float = float(team_scores.get(team_id, team_scores.get(str(team_id), 0.0)))
				if score > best_score + TerritoryVictoryRules.SCORE_EPSILON:
					best_score = score
					winning_team = team_id
		var resolved: int = _winner_player_for_team(winning_team)
		if resolved > 0:
			return resolved
	opposing_players.sort()
	return opposing_players[0]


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


func request_move(
	player_id: int, entity_ids: Array[int], destination: Vector3,
	formation: StringName = &"", queued: bool = false
) -> bool:
	if not _is_match_live():
		return false
	if not is_finite(destination.x) or not is_finite(destination.z):
		return false
	if not get_bounds().has_point(Vector2(destination.x, destination.z)):
		_emit_feedback(player_id, "Move destination is outside the battlefield.", true)
		return false
	if queued:
		return _submit_queued_order(player_id, entity_ids, {
			"type": OrderQueue.ORDER_MOVE, "position": destination, "formation": formation,
		} if formation != &"" else {"type": OrderQueue.ORDER_MOVE, "position": destination})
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
		# Ships clicked onto land sail to the nearest navigable water point.
		var nearest_water: Vector3 = find_nearest_naval_water_point(destination)
		if nearest_water == Vector3.INF:
			_emit_feedback(player_id, "No navigable water near that destination.", true)
			return false
		destination = nearest_water
		destination_is_water = true
	var chosen_formation: StringName = _resolve_order_formation(player_id, formation, units)
	if chosen_formation == &"":
		return false
	var slots: Dictionary = _plan_group_slots(units, destination, chosen_formation)
	var no_path_warned: bool = false
	for unit: SkirmishUnitEntity in units:
		_clear_command_layer(unit.entity_id)
		var target: Vector3 = slots.get(unit.entity_id, destination) as Vector3
		if _order_group_move_unit(unit, target, destination) and not no_path_warned:
			no_path_warned = true
	if no_path_warned:
		_emit_feedback(player_id, "No path to destination.", true)
	return true


## Shared per-unit move dispatch for group orders (slots + naval fallback).
## Returns true when no complete path exists (warning flag for the caller).
func _order_group_move_unit(
	unit: SkirmishUnitEntity, target: Vector3, destination: Vector3
) -> bool:
	_cancel_conversion_for_order(unit)
	_clear_auto_attack(unit.entity_id)
	_move_stall_time.erase(unit.entity_id)
	_attack_route_targets.erase(unit.entity_id)
	_blocked_attack_time.erase(unit.entity_id)
	if unit.definition != null and unit.definition.is_naval():
		if not is_naval_water_position(target.x, target.z, SHIP_WATER_MARGIN):
			if is_naval_water_position(destination.x, destination.z, SHIP_WATER_MARGIN):
				target = destination
			else:
				# Mixed group ordered onto land: each ship heads to the nearest
				# navigable water point toward the click.
				var nearest_water: Vector3 = find_nearest_naval_water_point(target)
				if nearest_water == Vector3.INF:
					return false
				target = nearest_water
		return _order_unit_move_with_route(unit, target, &"naval")
	return _order_unit_move_with_route(unit, target, &"land")


## Resolves [param target_world] to a reachable point, plans a deterministic
## route for [param unit] and writes both move target and via waypoints.
## Returns true when no complete path exists (partial route to nearest cell).
func _order_unit_move_with_route(
	unit: SkirmishUnitEntity, target_world: Vector3, domain: StringName
) -> bool:
	var radius: float = UNIT_BODY_RADIUS
	var from2 := Vector2(unit.global_position.x, unit.global_position.z)
	var clamped: Vector3 = _clamp_to_bounds(target_world, MOVE_BOUNDS_INSET)
	var desired2 := Vector2(clamped.x, clamped.z)
	var resolved: Vector3 = resolve_reachable_destination(from2, desired2, radius, domain)
	var goal2 := Vector2(resolved.x, resolved.z)
	var route: Dictionary = _find_unit_route(from2, goal2, radius, domain)
	var no_path: bool = bool(route.get("no_path", false))
	var final_target: Vector3 = _route_target_vector(route, resolved)
	final_target.y = (
		get_water_level() if domain == &"naval"
		else _ground_height_at(final_target.x, final_target.z)
	)
	unit.order_move(final_target)
	var raw_waypoints: Variant = route.get("waypoints", null)
	if raw_waypoints is Array and not (raw_waypoints as Array).is_empty():
		var typed: Array[Vector3] = []
		for point: Variant in (raw_waypoints as Array):
			typed.append(point as Vector3)
		unit.set_move_via(typed)
	return no_path


## Bumps the dynamic route-blocker version and clears cached land paths.
func _invalidate_routes() -> void:
	_route_blocker_version += 1
	_land_route_cache.clear()
	_naval_route_cache.clear()


func _get_route_planner(radius: float, domain: StringName) -> RoutePlanner:
	var safe_radius: float = maxf(radius, 0.0)
	if is_equal_approx(safe_radius, UNIT_BODY_RADIUS):
		if domain == &"land":
			if (
				_default_land_route_planner != null
				and _default_land_route_version == _route_blocker_version
			):
				return _default_land_route_planner
			if _default_land_route_planner == null:
				_default_land_route_mask = _create_route_block_mask(
					safe_radius, &"land"
				)
				_default_land_route_planner = _create_route_planner(
					_default_land_route_mask, safe_radius, &"land"
				)
			_sync_route_planner(
				_default_land_route_planner, _default_land_route_mask, safe_radius, &"land"
			)
			_default_land_route_version = _route_blocker_version
			return _default_land_route_planner
		if domain == &"naval":
			if (
				_default_naval_route_planner != null
				and _default_naval_route_version == _route_blocker_version
			):
				return _default_naval_route_planner
			if _default_naval_route_planner == null:
				_default_naval_route_mask = _create_route_block_mask(
					safe_radius, &"naval"
				)
				_default_naval_route_planner = _create_route_planner(
					_default_naval_route_mask, safe_radius, &"naval"
				)
			_sync_route_planner(
				_default_naval_route_planner, _default_naval_route_mask, safe_radius, &"naval"
			)
			_default_naval_route_version = _route_blocker_version
			return _default_naval_route_planner
	var key: String = "%s:%.2f" % [String(domain), safe_radius]
	var cached_planner: RoutePlanner = _route_planners.get(key) as RoutePlanner
	if (
		cached_planner != null
		and int(_route_planner_versions.get(key, -1)) == _route_blocker_version
	):
		return cached_planner
	var mask: RouteBlockMask = _ensure_route_block_mask(key, safe_radius, domain)
	var planner: RoutePlanner = cached_planner
	if planner == null:
		planner = _create_route_planner(mask, safe_radius, domain)
		_route_planners[key] = planner
	_sync_route_planner(planner, mask, safe_radius, domain)
	_route_planner_versions[key] = _route_blocker_version
	return planner


func _create_route_block_mask(radius: float, domain: StringName) -> RouteBlockMask:
	var mask := RouteBlockMask.new()
	mask.configure(
		get_map_definition(), get_bounds(), ROUTE_CELL_SIZE, MOVE_BOUNDS_INSET,
		radius, domain, SHIP_WATER_MARGIN
	)
	return mask


func _create_route_planner(
	mask: RouteBlockMask, radius: float, domain: StringName
) -> RoutePlanner:
	var planner := RoutePlanner.new()
	planner.configure(radius, domain, Callable(mask, "is_point_blocked"))
	return planner


func _sync_route_planner(
	planner: RoutePlanner, mask: RouteBlockMask, radius: float, domain: StringName
) -> void:
	var cells: PackedByteArray = _refresh_route_block_mask(mask, radius, domain)
	planner.ensure_grid(
		_route_blocker_version, get_bounds(), ROUTE_CELL_SIZE, MOVE_BOUNDS_INSET, cells
	)


func _ensure_route_block_mask(key: String, radius: float, domain: StringName) -> RouteBlockMask:
	var mask: RouteBlockMask = _route_block_masks.get(key) as RouteBlockMask
	if mask == null:
		mask = _create_route_block_mask(radius, domain)
		_route_block_masks[key] = mask
	return mask


func _refresh_route_block_mask(
	mask: RouteBlockMask, _radius: float, _domain: StringName
) -> PackedByteArray:
	_ensure_building_blocker_caches()
	_ensure_route_obstacle_flat()
	return mask.get_cells(_route_blocker_version, _route_obstacle_flat, _all_blocker_obbs)


func _ensure_route_obstacle_flat() -> void:
	if _route_obstacle_flat_version == _route_blocker_version:
		return
	_route_obstacle_flat_version = _route_blocker_version
	_route_obstacle_flat = PackedFloat32Array()
	for raw_id: Variant in _natural_obstacle_cells.keys():
		var node_id: int = int(raw_id)
		var entity: Node3D = _entities.get(node_id) as Node3D
		if entity == null or not is_instance_valid(entity) or not (entity is ResourceNodeEntity):
			continue
		var node: ResourceNodeEntity = entity as ResourceNodeEntity
		if not node.blocks_land_movement():
			continue
		var obstacle_radius: float = node.get_blocking_radius()
		if obstacle_radius <= 0.0:
			continue
		_route_obstacle_flat.append(node.global_position.x)
		_route_obstacle_flat.append(node.global_position.z)
		_route_obstacle_flat.append(obstacle_radius)


func _is_route_point_blocked(x: float, z: float, radius: float, domain: StringName) -> bool:
	return is_position_blocked_for_unit(x, z, radius, domain)


## Builds static terrain masks and the initial dynamic blocker grid at match
## start so the first AI/order route never pays grid construction in a tick.
func _prewarm_route_blockers() -> void:
	if get_bounds().size.x <= 0.0 or get_bounds().size.y <= 0.0:
		return
	_get_route_planner(UNIT_BODY_RADIUS, &"land")
	_get_route_planner(UNIT_BODY_RADIUS, &"naval")


## Plans a route for one body radius and movement domain. Never mutates state.
## Returns RoutePlanner.find_path()'s dictionary: {ok, no_path, adjusted,
## target: Vector3, waypoints: Array[Vector3]}.
func _find_unit_route(
	from: Vector2, to: Vector2, radius: float = UNIT_BODY_RADIUS, domain: StringName = &"land"
) -> Dictionary:
	var planner: RoutePlanner = _get_route_planner(radius, domain)
	return planner.find_path(from, to)


## Legacy dry-land route helper (worker service + carry orders): returns the
## planned waypoints from [param from] to [param to], empty when the straight
## line is clear. Routes around every land blocker (water, walls, buildings,
## natural obstacles, mountains). Cached per blocker version and endpoints.
func plan_land_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _plan_cached_route("land", &"land", from, to)


## Naval route helper (fishing boats and ship worker legs): returns the planned
## water waypoints from [param from] to [param to], empty when the straight
## line is clear. Routes around islands and pond banks with the same grid
## planner as land units; never crosses land or dry river beds.
func plan_naval_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _plan_cached_route("naval", &"naval", from, to)


## True when a ship can reach [param to] from [param from] on navigable water
## (connected lake/pond/ocean); used to reject orders to fish shoals in a
## different pond before a boat gets stranded on a bank.
func can_naval_reach(from: Vector2, to: Vector2) -> bool:
	if _map == null:
		return false
	var route: Dictionary = _find_unit_route(from, to, UNIT_BODY_RADIUS, &"naval")
	return bool(route.get("ok", false)) and not bool(route.get("no_path", false))


func _plan_cached_route(
	_prefix: String, domain: StringName, from: Vector2, to: Vector2
) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if _map == null:
		return result
	var cache: Dictionary = _naval_route_cache if domain == &"naval" else _land_route_cache
	var cache_key := Vector4i(
		roundi(from.x * 4.0), roundi(from.y * 4.0),
		roundi(to.x * 4.0), roundi(to.y * 4.0)
	)
	var cached: Variant = cache.get(cache_key)
	if cached is Array:
		for point: Variant in (cached as Array):
			result.append(point as Vector3)
		return result
	var route: Dictionary = _find_unit_route(from, to, UNIT_BODY_RADIUS, domain)
	var waypoints: Variant = route.get("waypoints", null)
	if waypoints is Array:
		for point: Variant in (waypoints as Array):
			result.append(point as Vector3)
	if cache.size() >= LAND_ROUTE_CACHE_LIMIT:
		cache.clear()
	cache[cache_key] = result.duplicate()
	return result


## Legacy wrapper kept for internal callers.
func _ford_via_points(from: Vector2, to: Vector2) -> Array[Vector3]:
	return plan_land_route(from, to)


func request_stop(player_id: int, entity_ids: Array[int]) -> bool:
	if not _is_match_live():
		return false
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, entity_ids)
	if units.is_empty():
		return false
	for unit: SkirmishUnitEntity in units:
		_cancel_conversion_for_order(unit)
		_clear_auto_attack(unit.entity_id)
		_clear_command_layer(unit.entity_id)
		_drop_carried_sheep(unit)
		unit.order_stop()
	return true


# --- RTS command layer: formation, attack-move, patrol, Shift queue, alerts --

## Formation preference currently effective for [param unit_id]: explicit
## override from set_formation_preference, else definition.preferred_formation.
func get_unit_formation(unit_id: int) -> StringName:
	if _unit_formations.has(unit_id):
		return FormationRules.normalize(_unit_formations[unit_id] as StringName)
	var unit: SkirmishUnitEntity = get_unit_by_id(unit_id)
	if unit != null and unit.definition != null:
		return FormationRules.get_preferred_formation(unit.definition)
	return FormationRules.DEFAULT_FORMATION


## Read-only copy of the live [FormationRules] modifiers for [param unit_id],
## normalized through the unit's current formation preference.
func get_unit_formation_effects(unit_id: int) -> Dictionary:
	return FormationEffectsRules.get_formation_effects(get_unit_formation(unit_id))


## Group formation used when an order does not name one (majority of units,
## ties -> lowest selected id's formation).
func get_formation_for_units(unit_ids: Array[int]) -> StringName:
	var counts: Dictionary = {}
	var best: StringName = FormationRules.DEFAULT_FORMATION
	var best_count: int = 0
	for unit_id: int in unit_ids:
		var formation: StringName = get_unit_formation(unit_id)
		var count: int = int(counts.get(formation, 0)) + 1
		counts[formation] = count
		if count > best_count:
			best = formation
			best_count = count
	return best


## Sets the per-unit formation preference used by subsequent group orders.
func set_formation_preference(player_id: int, unit_ids: Array[int], formation: StringName) -> bool:
	if not _is_match_live():
		return false
	if not FormationRules.is_valid(formation):
		_emit_feedback(player_id, "Unknown formation.", true)
		return false
	var normalized: StringName = FormationRules.normalize(formation)
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	for unit: SkirmishUnitEntity in units:
		_unit_formations[unit.entity_id] = normalized
	_emit_feedback(player_id, "Formation: %s." % FormationRules.get_display_name(normalized), false)
	return true


## Pending (Shift-queued) orders of [param unit_id], execution order.
func get_order_queue(unit_id: int) -> Array[Dictionary]:
	var queue: OrderQueue = _order_queues.get(unit_id) as OrderQueue
	if queue == null:
		return []
	return queue.get_entries()


## All non-empty pending queues of [param player_id]: `{unit_id: [orders]}`.
func get_order_queues(player_id: int) -> Dictionary:
	var result: Dictionary = {}
	for unit: SkirmishUnitEntity in get_units(player_id):
		if unit == null or not unit.is_alive():
			continue
		var entries: Array[Dictionary] = get_order_queue(unit.entity_id)
		if not entries.is_empty():
			result[unit.entity_id] = entries
	return result


## Active command-layer order of [param unit_id] ({type, destination, ...} or {}).
func get_active_command_order(unit_id: int) -> Dictionary:
	var state: Dictionary = _command_orders.get(unit_id, {}) as Dictionary
	return state.duplicate(true)


func get_under_attack_alert_cooldown_seconds() -> float:
	return UNDER_ATTACK_ALERT_COOLDOWN


## Server-authoritative attack-move (R): advance toward [param destination] in
## formation, engaging visible hostiles inside each unit's vision along the way.
func request_attack_move(
	player_id: int, unit_ids: Array[int], destination: Vector3,
	formation: StringName = &"", queued: bool = false
) -> bool:
	if not _is_match_live():
		return false
	if not destination.is_finite() or not get_bounds().has_point(Vector2(destination.x, destination.z)):
		_emit_feedback(player_id, "Attack-move destination is outside the battlefield.", true)
		return false
	if queued:
		return _submit_queued_order(player_id, unit_ids, {
			"type": OrderQueue.ORDER_ATTACK_MOVE, "position": destination, "formation": formation,
		} if formation != &"" else {"type": OrderQueue.ORDER_ATTACK_MOVE, "position": destination})
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var chosen_formation: StringName = _resolve_order_formation(player_id, formation, units)
	if chosen_formation == &"":
		return false
	var slots: Dictionary = _plan_group_slots(units, destination, chosen_formation)
	for unit: SkirmishUnitEntity in units:
		_clear_command_layer(unit.entity_id)
		var slot: Vector3 = slots.get(unit.entity_id, destination) as Vector3
		_start_attack_move(unit, slot, destination, chosen_formation)
	return true


## Server-authoritative patrol (P): alternate between the unit's start point and
## [param target_point] in formation, engaging hostiles encountered on the way.
func request_patrol(
	player_id: int, unit_ids: Array[int], target_point: Vector3,
	formation: StringName = &"", queued: bool = false
) -> bool:
	if not _is_match_live():
		return false
	if not target_point.is_finite() or not get_bounds().has_point(Vector2(target_point.x, target_point.z)):
		_emit_feedback(player_id, "Patrol destination is outside the battlefield.", true)
		return false
	if queued:
		return _submit_queued_order(player_id, unit_ids, {
			"type": OrderQueue.ORDER_PATROL, "position": target_point, "formation": formation,
		} if formation != &"" else {"type": OrderQueue.ORDER_PATROL, "position": target_point})
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var chosen_formation: StringName = _resolve_order_formation(player_id, formation, units)
	if chosen_formation == &"":
		return false
	var slots: Dictionary = _plan_group_slots(units, target_point, chosen_formation)
	for unit: SkirmishUnitEntity in units:
		_clear_command_layer(unit.entity_id)
		var slot: Vector3 = slots.get(unit.entity_id, target_point) as Vector3
		_start_patrol(unit, slot, target_point, chosen_formation)
	return true


## Generic queue submission (HUD/network): order is one canonical order dict
## (move/attack/attack_move/patrol). shift_append=true appends behind pending
## orders; false replaces the queue and starts immediately.
func request_queue_order(
	player_id: int, unit_ids: Array[int], order: Dictionary, shift_append: bool = true
) -> bool:
	if not _is_match_live():
		return false
	if shift_append:
		return _submit_queued_order(player_id, unit_ids, order)
	var normalized: Dictionary = _normalize_world_order(player_id, order)
	if normalized.is_empty():
		_emit_feedback(player_id, "Invalid order.", true)
		return false
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	for unit: SkirmishUnitEntity in units:
		_clear_command_layer(unit.entity_id)
		_queue_for(unit.entity_id).replace_with(normalized)
		_advance_order_queue(unit)
	return true


## Cancels one pending queued order per selected unit (index -1 = newest).
func cancel_queued_order(player_id: int, unit_ids: Array[int], index: int = -1) -> bool:
	if not _is_match_live():
		return false
	if index < -1 or index >= ORDER_QUEUE_LIMIT:
		return false
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var removed: int = 0
	for unit: SkirmishUnitEntity in units:
		var queue: OrderQueue = _order_queues.get(unit.entity_id) as OrderQueue
		if queue == null or queue.is_empty():
			continue
		var ok: bool = queue.cancel_last() if index < 0 else queue.remove_at(index)
		if ok:
			removed += 1
	if removed <= 0:
		_emit_feedback(player_id, "No queued order to cancel.", true)
		return false
	return true


## Clears pending queued orders (current active order keeps running).
func clear_order_queue(player_id: int, unit_ids: Array[int]) -> bool:
	if not _is_match_live():
		return false
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var cleared: bool = false
	for unit: SkirmishUnitEntity in units:
		var queue: OrderQueue = _order_queues.get(unit.entity_id) as OrderQueue
		if queue != null and not queue.is_empty():
			queue.clear()
			cleared = true
	if not cleared:
		_emit_feedback(player_id, "No queued orders to clear.", true)
		return false
	return true


## True when hostile damage qualifies for a new alert (per player + 10 m cell
## cooldown). Exposed for deterministic tests without emitting signals.
func _maybe_emit_under_attack_alert(
	player_id: int, entity_id: int, position: Vector3, severity: StringName
) -> void:
	if player_id <= 0 or not position.is_finite():
		return
	var cell_x: int = int(floor(position.x / UNDER_ATTACK_ALERT_CELL_SIZE))
	var cell_z: int = int(floor(position.z / UNDER_ATTACK_ALERT_CELL_SIZE))
	var key: String = "%d:%d:%d" % [player_id, cell_x, cell_z]
	var next_allowed: float = float(_under_attack_alert_cooldowns.get(key, -INF))
	if _world_sim_time < next_allowed:
		return
	_under_attack_alert_cooldowns[key] = _world_sim_time + UNDER_ATTACK_ALERT_COOLDOWN
	under_attack_alert.emit(player_id, entity_id, position, severity)


func _queue_for(unit_id: int) -> OrderQueue:
	var queue: OrderQueue = _order_queues.get(unit_id) as OrderQueue
	if queue == null:
		queue = OrderQueue.new(ORDER_QUEUE_LIMIT)
		_order_queues[unit_id] = queue
	return queue


## Drops active command-layer state and pending queue for [param unit_id].
func _clear_command_layer(unit_id: int) -> void:
	_command_orders.erase(unit_id)
	var queue: OrderQueue = _order_queues.get(unit_id) as OrderQueue
	if queue != null:
		queue.clear()


func _clear_command_state(unit_id: int) -> void:
	_command_orders.erase(unit_id)


func _resolve_order_formation(
	player_id: int, formation: StringName, units: Array[SkirmishUnitEntity]
) -> StringName:
	if formation != &"":
		if not FormationRules.is_valid(formation):
			_emit_feedback(player_id, "Unknown formation.", true)
			return &""
		return FormationRules.normalize(formation)
	var ids: Array[int] = []
	for unit: SkirmishUnitEntity in units:
		ids.append(unit.entity_id)
	return get_formation_for_units(ids)


func _unit_facing(unit: SkirmishUnitEntity) -> Vector3:
	var heading := Vector3(sin(unit.rotation.y), 0.0, cos(unit.rotation.y))
	return heading if heading.length_squared() > 0.0001 else Vector3.FORWARD


## Deterministic world slots around [param destination], facing travel direction
## from the group's centroid (falls back to the first unit's facing at zero
## distance or for a single unit).
func _plan_group_slots(
	units: Array[SkirmishUnitEntity], destination: Vector3, formation: StringName
) -> Dictionary:
	var ids: Array[int] = []
	var centroid := Vector3.ZERO
	for unit: SkirmishUnitEntity in units:
		ids.append(unit.entity_id)
		centroid += unit.global_position
	if units.is_empty():
		return {}
	centroid /= float(units.size())
	var facing := Vector3(destination.x - centroid.x, 0.0, destination.z - centroid.z)
	if facing.length_squared() < 0.0001:
		facing = _unit_facing(units[0])
	else:
		facing = facing.normalized()
	return FormationRules.plan_slots(ids, destination, facing, formation)


## Canonicalizes one world-valid command order (supported queue types only).
func _normalize_world_order(player_id: int, raw: Dictionary) -> Dictionary:
	var normalized: Dictionary = OrderQueue.normalize_order(raw)
	if normalized.is_empty():
		return {}
	var order_type: StringName = normalized.get("type", &"") as StringName
	match order_type:
		OrderQueue.ORDER_MOVE, OrderQueue.ORDER_ATTACK_MOVE, OrderQueue.ORDER_PATROL:
			if not normalized.has("position"):
				return {}
			var position: Vector3 = normalized["position"] as Vector3
			if not position.is_finite() or not get_bounds().has_point(Vector2(position.x, position.z)):
				return {}
		OrderQueue.ORDER_ATTACK:
			if not normalized.has("target_id"):
				return {}
			var target: Node3D = get_entity_by_id(int(normalized["target_id"]))
			if target == null or not is_instance_valid(target) or not _is_enemy_attack_target(target, player_id):
				return {}
		_:
			return {}
	if normalized.has("formation"):
		var raw_formation: StringName = normalized["formation"] as StringName
		if not FormationRules.is_valid(raw_formation):
			return {}
		normalized["formation"] = FormationRules.normalize(raw_formation)
	return normalized


func _submit_queued_order(player_id: int, entity_ids: Array[int], raw: Dictionary) -> bool:
	if not _is_match_live():
		return false
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, entity_ids)
	if units.is_empty():
		return false
	var normalized: Dictionary = _normalize_world_order(player_id, raw)
	if normalized.is_empty():
		_emit_feedback(player_id, "Invalid queued order.", true)
		return false
	var appended: int = 0
	var full: bool = false
	for unit: SkirmishUnitEntity in units:
		var queue: OrderQueue = _queue_for(unit.entity_id)
		if queue.is_full():
			full = true
			continue
		if not queue.append(normalized):
			continue
		appended += 1
		if _is_unit_ready_for_next_order(unit):
			_advance_order_queue(unit)
	if full:
		_emit_feedback(player_id, "Order queue is full.", true)
	if appended <= 0:
		if not full:
			_emit_feedback(player_id, "Invalid queued order.", true)
		return false
	return true


func _is_unit_ready_for_next_order(unit: SkirmishUnitEntity) -> bool:
	if unit == null or not unit.is_alive():
		return false
	if _command_orders.has(unit.entity_id):
		return false
	if is_priest_channeling(unit.entity_id):
		return false
	return unit.get_task() == SkirmishUnitEntity.TASK_IDLE


func _advance_order_queue(unit: SkirmishUnitEntity) -> bool:
	if unit == null or not unit.is_alive():
		return false
	var guard: int = 0
	while guard <= ORDER_QUEUE_LIMIT:
		guard += 1
		var queue: OrderQueue = _order_queues.get(unit.entity_id) as OrderQueue
		if queue == null or queue.is_empty():
			return false
		var entry: Dictionary = queue.pop_next()
		if entry.is_empty():
			return false
		if _execute_order_entry(unit, entry):
			return true
	return false


## Executes one canonical order entry for a single unit. Returns true when the
## unit started executing it; false for stale/invalid entries (caller pops next).
func _execute_order_entry(unit: SkirmishUnitEntity, entry: Dictionary) -> bool:
	var order_type: StringName = entry.get("type", &"") as StringName
	var formation: StringName = entry.get("formation", &"") as StringName
	if order_type == OrderQueue.ORDER_ATTACK:
		var target_id: int = int(entry.get("target_id", 0))
		var target: Node3D = get_entity_by_id(target_id)
		if target == null or not is_instance_valid(target) or not _is_enemy_attack_target(target, unit.owner_player_id):
			return false
		_cancel_conversion_for_order(unit)
		_clear_auto_attack(unit.entity_id)
		_drop_carried_sheep(unit)
		_blocked_attack_time.erase(unit.entity_id)
		unit.order_attack(target_id)
		return true
	var position: Vector3 = entry.get("position", Vector3.ZERO) as Vector3
	if not position.is_finite() or not get_bounds().has_point(Vector2(position.x, position.z)):
		return false
	var facing: Vector3 = _unit_facing(unit)
	match order_type:
		OrderQueue.ORDER_MOVE:
			_clear_command_state(unit.entity_id)
			_order_group_move_unit(unit, position, position)
			return unit.get_task() == SkirmishUnitEntity.TASK_MOVE
		OrderQueue.ORDER_ATTACK_MOVE:
			_clear_command_state(unit.entity_id)
			_start_attack_move(unit, position, position, formation)
			return true
		OrderQueue.ORDER_PATROL:
			_clear_command_state(unit.entity_id)
			_start_patrol(unit, position, position, formation, facing)
			return true
	return false


func _command_acquisition_radius(unit: SkirmishUnitEntity) -> float:
	var vision: float = unit.get_vision_range()
	if not is_finite(vision) or vision <= 0.0:
		return OrderRules.DEFAULT_ACQUISITION_RADIUS
	return maxf(vision, 1.0)


func _start_attack_move(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3,
	formation: StringName
) -> void:
	var start: Vector3 = unit.global_position
	_command_orders[unit.entity_id] = {
		"type": &"attack_move",
		"destination": destination,
		"raw_destination": raw_destination,
		"anchor": start,
		"target_id": 0,
		"issued_move": false,
		"acquisition_radius": _command_acquisition_radius(unit),
		"formation": formation,
	}
	_issue_command_move(unit, destination, raw_destination)


func _start_patrol(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3,
	formation: StringName, return_facing: Vector3 = Vector3.ZERO
) -> void:
	var start: Vector3 = unit.global_position
	var facing_to_target := Vector3(destination.x - start.x, 0.0, destination.z - start.z)
	if facing_to_target.length_squared() < 0.0001:
		facing_to_target = return_facing if return_facing.length_squared() > 0.0001 else _unit_facing(unit)
	_command_orders[unit.entity_id] = {
		"type": &"patrol",
		"destination": destination,
		"raw_destination": raw_destination,
		"point_a": start,
		"point_b": destination,
		"heading_to_b": true,
		"anchor": start,
		"target_id": 0,
		"issued_move": false,
		"acquisition_radius": _command_acquisition_radius(unit),
		"formation": formation,
	}
	_issue_command_move(unit, destination, raw_destination)


func _issue_command_move(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3
) -> bool:
	var state: Dictionary = _command_orders.get(unit.entity_id, {}) as Dictionary
	_cancel_conversion_for_order(unit)
	_clear_auto_attack(unit.entity_id)
	_move_stall_time.erase(unit.entity_id)
	_attack_route_targets.erase(unit.entity_id)
	_blocked_attack_time.erase(unit.entity_id)
	var no_path: bool = false
	if unit.definition != null and unit.definition.is_naval():
		var target: Vector3 = destination
		if not is_naval_water_position(target.x, target.z, SHIP_WATER_MARGIN):
			target = raw_destination
		if not is_naval_water_position(target.x, target.z, SHIP_WATER_MARGIN):
			unit.order_stop()
			return false
		no_path = _order_unit_move_with_route(unit, target, &"naval")
	else:
		no_path = _order_unit_move_with_route(unit, destination, &"land")
	if not state.is_empty():
		state["issued_move"] = true
		state["target_id"] = 0
	return not no_path


func _execute_next_queued_order(unit: SkirmishUnitEntity) -> bool:
	return _advance_order_queue(unit)


func _advance_idle_order_queues(units: Array[SkirmishUnitEntity]) -> void:
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		if _command_orders.has(unit.entity_id):
			continue
		if not _is_unit_ready_for_next_order(unit):
			continue
		var queue: OrderQueue = _order_queues.get(unit.entity_id) as OrderQueue
		if queue == null or queue.is_empty():
			continue
		_advance_order_queue(unit)


## Builds visible hostile candidates for attack-move/patrol acquisition. Cached
## per owner and siege capability for the current tick.
func _command_candidates_for(unit: SkirmishUnitEntity, cache: Dictionary) -> Array[Dictionary]:
	if unit.get_attack_damage() <= 0.0:
		return [] as Array[Dictionary]
	var owner_id: int = unit.owner_player_id
	var is_siege: bool = unit.definition != null and SiegeRules.is_siege_attacker(unit.definition)
	var key: String = "%d:%s" % [owner_id, "siege" if is_siege else "line"]
	if cache.has(key):
		return cache[key] as Array[Dictionary]
	var list: Array[Dictionary] = []
	var hostile_set: Dictionary = {}
	for hostile_id: int in get_hostile_player_ids(owner_id):
		hostile_set[hostile_id] = true
	var fog_enabled: bool = is_fog_enabled()
	if not hostile_set.is_empty():
		for candidate_unit: SkirmishUnitEntity in _unit_entities:
			if not is_instance_valid(candidate_unit) or not candidate_unit.is_alive():
				continue
			var candidate_owner: int = candidate_unit.owner_player_id
			if candidate_owner <= 0 or not hostile_set.has(candidate_owner) or candidate_unit.entity_id <= 0:
				continue
			var candidate_position: Vector3 = candidate_unit.global_position
			if fog_enabled and not is_position_visible_to(owner_id, candidate_position):
				continue
			list.append({
				"entity_id": candidate_unit.entity_id,
				"position": candidate_position,
				"hostile": true,
				"visible": true,
				"targetable": true,
				"alive": true,
			})
		for building: BuildingEntity in _building_entities:
			if not is_instance_valid(building) or not building.is_alive():
				continue
			var building_owner: int = building.owner_player_id
			if building_owner <= 0 or not hostile_set.has(building_owner) or building.entity_id <= 0:
				continue
			if not is_siege:
				var building_def: BuildingDefinition = building.definition
				if building_def != null and SiegeRules.requires_siege_attacker(building_def):
					continue
			var building_position: Vector3 = building.global_position
			if fog_enabled and not is_position_visible_to(owner_id, building_position):
				continue
			list.append({
				"entity_id": building.entity_id,
				"position": building_position,
				"hostile": true,
				"visible": true,
				"targetable": true,
				"alive": true,
			})
		# Preserve the legacy _entities dictionary order (ascending entity id)
		# across the unit/building split so equidistant target ties are stable.
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["entity_id"]) < int(b["entity_id"])
		)
	cache[key] = list
	return list


func _tick_command_orders(units: Array[SkirmishUnitEntity]) -> void:
	if _command_orders.is_empty():
		return
	var candidates_by_owner: Dictionary = {}
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		if not _command_orders.has(unit.entity_id):
			continue
		if _conversion_service != null and _conversion_service.is_channeling(unit.entity_id):
			_clear_command_state(unit.entity_id)
			continue
		_tick_command_order_unit(unit, candidates_by_owner)


func _tick_command_order_unit(unit: SkirmishUnitEntity, candidates_by_owner: Dictionary) -> void:
	var state: Dictionary = _command_orders.get(unit.entity_id, {}) as Dictionary
	if state.is_empty():
		return
	var order_type: StringName = state.get("type", &"") as StringName
	var destination: Vector3 = state.get("destination", unit.global_position) as Vector3
	var raw_destination: Vector3 = state.get("raw_destination", destination) as Vector3
	var radius: float = float(state.get("acquisition_radius", OrderRules.DEFAULT_ACQUISITION_RADIUS))
	var task: StringName = unit.get_task()
	if task == SkirmishUnitEntity.TASK_ATTACK:
		var current_target_id: int = unit.get_task_target_id()
		var current_target: Node3D = get_entity_by_id(current_target_id)
		var anchor: Vector3 = state.get("anchor", unit.global_position) as Vector3
		var still_valid: bool = (
			current_target != null and is_instance_valid(current_target)
			and _is_enemy_attack_target(current_target, unit.owner_player_id)
			and OrderRules.is_within_leash(anchor, current_target.global_position, radius)
		)
		if still_valid:
			state["target_id"] = current_target_id
			return
		# Target died or left leash: drop the attack and re-decide this tick.
		_clear_attack_route(unit)
		unit.order_stop()
		state["target_id"] = 0
		task = unit.get_task()
	elif task != SkirmishUnitEntity.TASK_MOVE and task != SkirmishUnitEntity.TASK_IDLE:
		# Workers doing gather/build/carry keep worker priority; drop stale state.
		_clear_command_state(unit.entity_id)
		return
	var target_id: int = int(state.get("target_id", 0))
	var issued_move: bool = bool(state.get("issued_move", false))
	if task == SkirmishUnitEntity.TASK_IDLE and target_id == 0 and issued_move:
		var distance_to_destination: float = AutoAttackRules.planar_distance(unit.global_position, destination)
		if distance_to_destination > OrderRules.DEFAULT_ARRIVAL_DISTANCE:
			# Move ended early (blocked/stalled): finish this order cleanly.
			_finish_command_order(unit, order_type)
			return
	var candidates: Array[Dictionary] = _command_candidates_for(unit, candidates_by_owner)
	var decision: Dictionary = OrderRules.decide_attack_move(
		unit.global_position, destination, candidates, 0, Vector3.ZERO, false,
		Vector3.INF, radius, OrderRules.DEFAULT_ARRIVAL_DISTANCE
	)
	var action: StringName = decision.get("action", &"idle") as StringName
	if action == &"arrived":
		if order_type == &"patrol":
			var heading_to_b: bool = not bool(state.get("heading_to_b", true))
			state["heading_to_b"] = heading_to_b
			var next_destination: Vector3 = (
				(state["point_b"] as Vector3) if heading_to_b else (state["point_a"] as Vector3)
			)
			state["destination"] = next_destination
			state["raw_destination"] = next_destination
			state["target_id"] = 0
			var target_raw: Vector3 = raw_destination if heading_to_b else next_destination
			_issue_command_move(unit, next_destination, target_raw)
			return
		_finish_command_order(unit, order_type)
		return
	if action == &"attack":
		var acquired_id: int = int(decision.get("target_id", 0))
		if acquired_id > 0:
			if task != SkirmishUnitEntity.TASK_ATTACK:
				state["anchor"] = unit.global_position
				state["issued_move"] = false
				_blocked_attack_time.erase(unit.entity_id)
				_attack_route_targets.erase(unit.entity_id)
				unit.order_attack(acquired_id)
			state["target_id"] = acquired_id
		return
	if action == &"move":
		if task != SkirmishUnitEntity.TASK_MOVE:
			_issue_command_move(unit, destination, raw_destination)


func _finish_command_order(unit: SkirmishUnitEntity, _order_type: StringName) -> void:
	_clear_command_state(unit.entity_id)
	_advance_order_queue(unit)


func request_gather(player_id: int, worker_ids: Array[int], node_entity_id: int) -> bool:
	if not _is_match_live():
		return false
	var node: ResourceNodeEntity = get_resource_node_by_id(node_entity_id)
	if node != null and is_instance_valid(node) and node.is_sapling():
		_emit_feedback(
			player_id,
			"Saplings cannot be harvested yet. They grow into trees in %s." % TreePlantingRules.format_duration(node.get_growth_remaining_seconds()),
			true
		)
		return false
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
		if worker_naval:
			# Reject shoals in another disconnected pond/lake so a boat never
			# runs into the bank and stalls trying to reach unreachable water.
			var boat_point := Vector2(worker.global_position.x, worker.global_position.z)
			var fish_point := Vector2(node.global_position.x, node.global_position.z)
			if not can_naval_reach(boat_point, fish_point):
				_emit_feedback(player_id, "No water route to that fish shoal.", true)
				return false
	var assigned_workers: Array[SkirmishUnitEntity] = workers
	if node.resource_kind == &"tree":
		var requested_ids: Array[int] = []
		for worker: SkirmishUnitEntity in workers:
			requested_ids.append(worker.entity_id)
		if _tree_worker_occupant_id(node.entity_id, requested_ids) != 0:
			_emit_feedback(player_id, "A worker is already chopping this tree.", true)
			return false
		if workers.size() > 1:
			# One tree = one chopper: keep the closest worker (or the one
			# already assigned to this tree) and leave the others unchanged.
			var chosen: SkirmishUnitEntity = null
			for worker: SkirmishUnitEntity in workers:
				if worker.get_task_target_id() == node.entity_id \
						and (worker.get_worker_task() == SkirmishUnitEntity.TASK_GATHER \
						or worker.get_worker_task() == SkirmishUnitEntity.TASK_DELIVER):
					chosen = worker
					break
			if chosen == null:
				var best_distance: float = INF
				for worker: SkirmishUnitEntity in workers:
					var distance: float = _planar_distance_xz(worker.global_position, node.global_position)
					if chosen == null or distance < best_distance - 0.0001 \
							or (absf(distance - best_distance) <= 0.0001 and worker.entity_id < chosen.entity_id):
						chosen = worker
						best_distance = distance
			assigned_workers = [chosen] as Array[SkirmishUnitEntity]
			_emit_feedback(player_id, "Only one worker can chop each tree.", false)
	for worker: SkirmishUnitEntity in assigned_workers:
		_cancel_conversion_for_order(worker)
		_clear_auto_attack(worker.entity_id)
		_clear_command_layer(worker.entity_id)
		_drop_carried_sheep(worker)
		_worker_service.assign_gather(worker, node)
	return true


## True when another living Worker is already assigned to chop [param node_entity_id].
func is_tree_work_occupied(node_entity_id: int, excluding_worker_id: int = 0) -> bool:
	if node_entity_id <= 0:
		return false
	var ignored: Array[int] = []
	if excluding_worker_id > 0:
		ignored.append(excluding_worker_id)
	return _tree_worker_occupant_id(node_entity_id, ignored) != 0


func _tree_worker_occupant_id(node_entity_id: int, ignored_ids: Array[int]) -> int:
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive() or ignored_ids.has(unit.entity_id):
			continue
		var task: StringName = unit.get_worker_task()
		if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
			continue
		if unit.get_task_target_id() == node_entity_id:
			return unit.entity_id
	return 0


## Validates whether [param player_id] may plant a sapling at [param position].
## Returns `{ok, reason, message, cost, variant, position}` (never mutates).
## [param ignored_worker_id] lets a Worker arriving at the spot ignore its own
## body in the clearance check (other units/buildings still block).
func can_plant_sapling(player_id: int, position: Vector3, ignored_worker_id: int = 0) -> Dictionary:
	var cost: Dictionary = TreePlantingRules.get_cost()
	if not _is_match_live():
		return {"ok": false, "reason": TreePlantingRules.REASON_MATCH_OVER, "message": "The match is over.", "cost": cost}
	if not is_active_player(player_id):
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_PLAYER, "message": "Unknown player.", "cost": cost}
	if not is_finite(position.x) or not is_finite(position.z):
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION, "cost": cost}
	var x: float = position.x
	var z: float = position.z
	var bounds: Rect2 = get_bounds()
	var inset: float = TreePlantingRules.MIN_BOUNDS_INSET
	if bounds.size.x <= 0.0 or x < bounds.position.x + inset or x > bounds.end.x - inset or z < bounds.position.y + inset or z > bounds.end.y - inset:
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION, "cost": cost}
	if is_water_position(x, z, 0.5) or _is_mountain_blocked(x, z, 0.6) or not _is_resource_position_dry(x, z):
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION, "cost": cost}
	var clearance: float = TreePlantingRules.MIN_ENTITY_CLEARANCE
	if is_position_blocked_by_building(x, z, clearance) or is_position_blocked_by_wall(x, z, clearance) or is_position_blocked_by_natural_obstacle(x, z, 0.75):
		return {"ok": false, "reason": TreePlantingRules.REASON_POSITION_BLOCKED, "message": TreePlantingRules.FEEDBACK_POSITION_BLOCKED, "cost": cost}
	var too_close_result: Dictionary = {"ok": false, "reason": TreePlantingRules.REASON_TOO_CLOSE, "message": TreePlantingRules.FEEDBACK_TOO_CLOSE, "cost": cost}
	var sapling_count: int = 0
	for node: ResourceNodeEntity in get_resource_nodes():
		if node == null or not is_instance_valid(node):
			continue
		if node.is_sapling() and int(_sapling_planters.get(node.entity_id, 0)) == player_id:
			sapling_count += 1
		var node_dist: float = Vector2(x - node.global_position.x, z - node.global_position.z).length()
		var required: float = TreePlantingRules.MIN_SAPLING_SPACING if node.is_sapling() else clearance + maxf(node.get_blocking_radius(), 0.0)
		if node_dist < required:
			return too_close_result
	if sapling_count >= TreePlantingRules.MAX_SAPLINGS_PER_PLAYER:
		return {"ok": false, "reason": TreePlantingRules.REASON_SAPLING_LIMIT, "message": TreePlantingRules.get_limit_feedback(), "cost": cost}
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit):
			continue
		if ignored_worker_id > 0 and unit.entity_id == ignored_worker_id:
			continue
		if unit.is_alive() and not unit.is_naval() and Vector2(x - unit.global_position.x, z - unit.global_position.z).length() < clearance:
			return too_close_result
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building):
			continue
		if building.is_alive():
			var footprint: Vector2 = building.definition.footprint if building.definition != null else Vector2(2.2, 2.2)
			if Vector2(x - building.global_position.x, z - building.global_position.z).length() < footprint.length() * 0.5 + clearance:
				return too_close_result
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(cost):
		return {"ok": false, "reason": TreePlantingRules.REASON_NOT_ENOUGH_RESOURCES, "message": TreePlantingRules.get_not_enough_feedback(), "cost": cost}
	var species: StringName = TreePlantingRules.species_for_position(Vector3(x, 0.0, z))
	return {"ok": true, "reason": &"ok", "message": "Ready to plant.", "cost": cost, "variant": species, "position": Vector3(x, _ground_height_at(x, z), z)}


## Sends the nearest selected own land Worker to walk to [param position] and
## plant a sapling there. No food is spent and no entity spawns until the
## Worker arrives ([method complete_sapling_planting]). The planted sapling and
## its mature tree stay neutral (owner 0) like map trees; the planter id is
## tracked separately for the per-player sapling cap and feedback.
func request_plant_sapling(player_id: int, position: Vector3, worker_ids: Array[int] = []) -> Dictionary:
	var cost: Dictionary = TreePlantingRules.get_cost()
	if not _is_match_live():
		return {"ok": false, "reason": TreePlantingRules.REASON_MATCH_OVER, "message": "The match is over.", "cost": cost}
	if not is_active_player(player_id):
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_PLAYER, "message": "Unknown player.", "cost": cost}
	var workers: Array[SkirmishUnitEntity] = _collect_owned_workers(player_id, worker_ids)
	if workers.is_empty():
		var no_worker_msg: String = TreePlantingRules.get_no_worker_feedback()
		_emit_feedback(player_id, no_worker_msg, true)
		return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": no_worker_msg, "cost": cost}
	for worker: SkirmishUnitEntity in workers:
		if worker.is_naval():
			var naval_msg: String = TreePlantingRules.get_no_land_worker_feedback()
			_emit_feedback(player_id, naval_msg, true)
			return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": naval_msg, "cost": cost}
	var ground_target := Vector3(position.x, 0.0, position.z)
	var chosen: SkirmishUnitEntity = _nearest_unit_to_position(workers, ground_target)
	if chosen == null:
		var missing_msg: String = TreePlantingRules.get_no_worker_feedback()
		_emit_feedback(player_id, missing_msg, true)
		return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": missing_msg, "cost": cost}
	var validation: Dictionary = can_plant_sapling(player_id, position, chosen.entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation.get("reason", &"") as StringName
		var message: String = str(validation.get("message", TreePlantingRules.FEEDBACK_INVALID_POSITION))
		if reason != TreePlantingRules.REASON_MATCH_OVER and reason != TreePlantingRules.REASON_INVALID_PLAYER:
			_emit_feedback(player_id, message, true)
		return validation.duplicate(true)
	var planting_pos: Vector3 = validation.get("position", position) as Vector3
	var species: StringName = validation.get("variant", &"pine") as StringName
	_cancel_conversion_for_order(chosen)
	_clear_auto_attack(chosen.entity_id)
	_clear_command_layer(chosen.entity_id)
	_drop_carried_sheep(chosen)
	_worker_service.assign_plant(chosen, planting_pos)
	var heading_text: String = TreePlantingRules.get_heading_feedback()
	_emit_feedback(player_id, heading_text, false)
	return {
		"ok": true, "reason": &"ok", "message": heading_text, "cost": validation.get("cost", cost),
		"variant": species, "position": planting_pos, "worker_id": chosen.entity_id, "pending": true,
	}


## Completes a Worker's pending planting order once it reaches [param position].
## Re-validates ground/spacing/cap/cost on arrival (ignoring the planting Worker
## itself), spends food atomically and spawns a neutral sapling tracked to the
## Worker owner for the per-player cap and maturity feedback.
func complete_sapling_planting(unit: SkirmishUnitEntity, position: Vector3) -> Dictionary:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": TreePlantingRules.get_no_worker_feedback()}
	var player_id: int = unit.owner_player_id
	if not _is_match_live():
		return {"ok": false, "reason": TreePlantingRules.REASON_MATCH_OVER, "message": "The match is over."}
	if not unit.is_worker() or unit.is_naval() or not is_active_player(player_id):
		return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": TreePlantingRules.get_no_worker_feedback()}
	if not position.is_finite() or _planar_distance_xz(unit.global_position, position) > TreePlantingRules.WORKER_REACH + 0.2:
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION}
	var cost: Dictionary = TreePlantingRules.get_cost()
	var validation: Dictionary = can_plant_sapling(player_id, position, unit.entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation.get("reason", &"") as StringName
		var message: String = str(validation.get("message", TreePlantingRules.FEEDBACK_INVALID_POSITION))
		if reason != TreePlantingRules.REASON_MATCH_OVER and reason != TreePlantingRules.REASON_INVALID_PLAYER:
			_emit_feedback(player_id, message, true)
		return validation.duplicate(true)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.spend_cost(cost):
		_emit_feedback(player_id, TreePlantingRules.get_not_enough_feedback(), true)
		return {"ok": false, "reason": TreePlantingRules.REASON_NOT_ENOUGH_RESOURCES, "message": TreePlantingRules.get_not_enough_feedback(), "cost": cost}
	var ground_position: Vector3 = validation.get("position", position) as Vector3
	var species: StringName = validation.get("variant", &"pine") as StringName
	var sapling: ResourceNodeEntity = _spawn_resource_node(&"sapling", 0, Vector2(ground_position.x, ground_position.z), species)
	if sapling == null:
		inventory.refund_cost(cost)
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION, "cost": cost}
	sapling.set_owner_player_id(0)
	_sapling_planters[sapling.entity_id] = player_id
	var feedback_text: String = TreePlantingRules.get_planted_feedback(TreePlantingRules.FOOD_COST)
	_emit_feedback(player_id, feedback_text, false)
	sapling_planted.emit(sapling.entity_id, sapling.global_position, species)
	EventBus.publish(&"sapling_planted", {
		"node_id": sapling.entity_id, "owner_player_id": sapling.get_owner_player_id(),
		"planter_player_id": player_id,
		"variant": species, "position": sapling.global_position,
	})
	return {
		"ok": true, "reason": &"ok", "message": feedback_text, "cost": cost,
		"entity_id": sapling.entity_id, "variant": species,
		"position": sapling.global_position, "owner_player_id": 0, "planter_player_id": player_id,
	}


## Orders owned live sheep to walk to [param target]. Server-authoritative:
## rejects non-owned (neutral/enemy), dead or carried sheep with feedback.
## Returns true when at least one sheep received a drive order.
func request_move_livestock(player_id: int, sheep_ids: Array[int], target: Vector3) -> bool:
	if not _is_match_live():
		return false
	if not is_finite(target.x) or not is_finite(target.z):
		return false
	if not get_bounds().has_point(Vector2(target.x, target.z)):
		_emit_feedback(player_id, "Move destination is outside the battlefield.", true)
		return false
	if sheep_ids.is_empty():
		return false
	var sheep_list: Array[ResourceNodeEntity] = []
	for sheep_id: int in sheep_ids:
		var sheep: ResourceNodeEntity = get_resource_node_by_id(sheep_id)
		if (
			sheep == null or sheep.resource_kind != &"sheep" or not sheep.is_alive()
			or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried()
		):
			return false
		if sheep.get_owner_player_id() != player_id:
			_emit_feedback(player_id, "You can only move sheep your nation owns.", true)
			return false
		if not sheep_list.has(sheep):
			sheep_list.append(sheep)
	if sheep_list.is_empty():
		return false
	var resolved: Vector3 = _clamp_to_bounds(target, RESOURCE_BOUNDS_INSET)
	resolved = resolve_land_move_destination(resolved, 0.35)
	var offsets: Array[Vector3] = _formation_offsets(
		sheep_list.size(), LivestockRules.MOVE_TARGET_SPACING
	)
	for index: int in range(sheep_list.size()):
		var sheep: ResourceNodeEntity = sheep_list[index]
		var slot: Vector3 = _clamp_to_bounds(resolved + offsets[index], RESOURCE_BOUNDS_INSET)
		slot = resolve_land_move_destination(slot, 0.35)
		slot.y = _ground_height_at(slot.x, slot.z)
		if not sheep.set_livestock_move_target(slot):
			continue
		_livestock_stall_time.erase(sheep.entity_id)
	return true


## Stops owned sheep drive orders in place (they resume grazing at their
## current spot). Returns true when at least one sheep stopped.
func request_stop_livestock(player_id: int, sheep_ids: Array[int]) -> bool:
	if not _is_match_live() or sheep_ids.is_empty():
		return false
	var sheep_list: Array[ResourceNodeEntity] = []
	for sheep_id: int in sheep_ids:
		var sheep: ResourceNodeEntity = get_resource_node_by_id(sheep_id)
		if (
			sheep == null or sheep.resource_kind != &"sheep" or not sheep.is_alive()
			or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried()
		):
			continue
		if sheep.get_owner_player_id() != player_id:
			_emit_feedback(player_id, "You can only move sheep your nation owns.", true)
			return false
		sheep_list.append(sheep)
	if sheep_list.is_empty():
		return false
	for sheep: ResourceNodeEntity in sheep_list:
		sheep.clear_livestock_move_target()
		sheep.set_home_position(sheep.global_position)
		_livestock_stall_time.erase(sheep.entity_id)
	return true


## True when the sheep currently has an active player drive order.
func is_livestock_moving(sheep_entity_id: int) -> bool:
	var sheep: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	return sheep != null and sheep.has_livestock_move_target()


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
	_clear_command_layer(chosen.entity_id)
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
		_clear_command_layer(worker.entity_id)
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
		_clear_command_layer(worker.entity_id)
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
## Shipyard) require navigable still water (lake, pond or ocean) and clamp Y
## to the water surface.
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
	for worker: SkirmishUnitEntity in workers:
		if worker.get_carried_amount() <= 0:
			continue
		if worker.is_trader_worker() and not can_trader_deliver_to(building):
			return _request_result(
				false, &"trader_requires_market", TRADER_REQUIRES_MARKET_MESSAGE
			)
		carrying.append(worker)
	if carrying.is_empty():
		if building.definition == null or building.definition.dropoff_kinds.is_empty():
			return _request_result(
				false, &"not_dropoff", "%s does not accept resources." % building.get_display_name()
			)
		return _request_result(false, &"nothing_carried", "Those Workers are not carrying any resources.")
	if building.definition == null or building.definition.dropoff_kinds.is_empty():
		return _request_result(
			false, &"not_dropoff", "%s does not accept resources." % building.get_display_name()
		)
	var cargo: Dictionary = {}
	for worker: SkirmishUnitEntity in carrying:
		var amount: int = worker.get_carried_amount()
		var kind: StringName = worker.get_carried_kind()
		if not building.definition.accepts_dropoff(kind):
			return _request_result(
				false, &"incompatible_cargo",
				"%s does not accept %s." % [building.get_display_name(), _resource_kind_label(kind)]
			)
		cargo[kind] = int(cargo.get(kind, 0)) + amount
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
		_clear_command_layer(worker.entity_id)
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
		_order_unit_move_with_route(unit, ship_target, &"naval")
		return true
	var land_target := Vector3(point.x, _ground_height_at(point.x, point.z), point.z)
	_order_unit_move_with_route(unit, land_target, &"land")
	return true


## True while [param obb]'s axis-aligned bounds sit fully inside the world bounds.
func _placement_within_bounds(obb: Dictionary) -> bool:
	var bounds: Rect2 = get_bounds()
	var rect: Rect2 = FootprintCollision.obb_bounds(obb)
	return (
		rect.position.x >= bounds.position.x - 0.001
		and rect.position.y >= bounds.position.y - 0.001
		and rect.end.x <= bounds.end.x + 0.001
		and rect.end.y <= bounds.end.y + 0.001
	)


## True when a land-unit circle at [param xz] with [param radius] overlaps the
## OBB of [param building] grown by [param clearance].
func _circle_overlaps_building(building: BuildingEntity, xz: Vector2, radius: float, clearance: float = 0.0) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	return FootprintCollision.circle_overlap(get_building_obb(building), xz, maxf(radius, 0.0) + maxf(clearance, 0.0))


## Side-effect-free placement validation on the AoE2 tile grid.
## Every building snaps to whole [constant BuildGrid.TILE_SIZE] tiles before
## validation; walls/gates are 1x1 tile cells snapped to tile centers (1.1 m)
## and may still rotate via [param yaw] (line placement emits axis-aligned
## yaws only). Returns {ok, reason, missing_prerequisites, position, yaw};
## [code]position[/code]/[code]yaw[/code] are the authoritative snapped values.
func can_place_building(
	player_id: int,
	building_id: StringName,
	position: Vector3,
	include_cost: bool = true,
	yaw: float = 0.0,
	skip_capability_check: bool = false
) -> Dictionary:
	# Internal AI placement scans pass true after one capability check per
	# building; request_build still performs the full authoritative check.
	if not skip_capability_check:
		var early: Dictionary = can_build_building(player_id, building_id, false)
		if not bool(early["ok"]):
			return early
	var definition: BuildingDefinition = get_building_definition(building_id)
	if not is_finite(position.x) or not is_finite(position.y) or not is_finite(position.z):
		return {"ok": false, "reason": &"out_of_bounds", "missing_prerequisites": [] as Array[StringName]}
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, position)
	var effective_yaw: float = _normalize_building_yaw(definition, yaw)
	var obb: Dictionary = _definition_obb(definition, snapped, effective_yaw)
	if not _placement_within_bounds(obb):
		return {
			"ok": false, "reason": &"out_of_bounds",
			"missing_prerequisites": [] as Array[StringName],
			"position": snapped, "yaw": effective_yaw,
		}
	var terrain_reason: StringName = _validate_building_terrain(definition, snapped, effective_yaw)
	if terrain_reason != &"":
		return {
			"ok": false, "reason": terrain_reason,
			"missing_prerequisites": [] as Array[StringName],
			"position": snapped, "yaw": effective_yaw,
		}
	var snap_xz := Vector2(snapped.x, snapped.z)
	for other: BuildingEntity in _building_entities:
		if not is_instance_valid(other) or not other.is_alive():
			continue
		var gap: float = PLACEMENT_GAP
		if definition.blocks_movement and other.definition != null and other.definition.blocks_movement:
			gap = -WALL_JOIN_TOLERANCE
		if FootprintCollision.obb_overlap(obb, get_building_obb(other), gap):
			return {
				"ok": false, "reason": &"blocked",
				"missing_prerequisites": [] as Array[StringName],
				"position": snapped, "yaw": effective_yaw,
			}
	# Broadphase around the candidate footprint before testing every resource
	# node: AI placement rings probe many candidates per decision and most
	# resource nodes are far outside the candidate's neighbourhood.
	var resource_broad: Rect2 = FootprintCollision.obb_bounds(obb).grow(
		PLACEMENT_GAP + ResourceNodeEntity.DEFAULT_SELECTION_RADIUS
	)
	for node: ResourceNodeEntity in _resource_node_entities:
		if not is_instance_valid(node):
			continue
		var node_x: float = node.position.x
		var node_z: float = node.position.z
		if (
			node_x < resource_broad.position.x or node_x > resource_broad.end.x
			or node_z < resource_broad.position.y or node_z > resource_broad.end.y
		):
			continue
		if definition.is_bridge and not node.blocks_land_movement():
			# Bridges span open water: fish shoals and other non-blocking
			# water resources do not prevent placement.
			continue
		if node.is_alive() and not node.is_carried():
			var node_radius: float = node.get_selection_radius()
			if FootprintCollision.circle_overlap(
				obb, Vector2(node_x, node_z), node_radius, PLACEMENT_GAP
			):
				return {
					"ok": false, "reason": &"blocked",
					"missing_prerequisites": [] as Array[StringName],
					"position": snapped, "yaw": effective_yaw,
				}
	if include_cost:
		var cost_check: Dictionary = can_build_building(player_id, building_id, true)
		if not bool(cost_check["ok"]):
			cost_check["position"] = snapped
			cost_check["yaw"] = effective_yaw
			return cost_check
	return {
		"ok": true, "reason": &"ok",
		"missing_prerequisites": [] as Array[StringName],
		"position": snapped, "yaw": effective_yaw,
	}


func request_build(
	player_id: int,
	worker_ids: Array[int],
	building_id: StringName,
	position: Vector3,
	yaw: float = 0.0
) -> Dictionary:
	var validation: Dictionary = can_place_building(player_id, building_id, position, true, yaw)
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
	var placement_cost: Dictionary = _cost_snapshot(definition.get_cost())
	if inventory == null or not inventory.spend_cost(placement_cost):
		return {"ok": false, "reason": &"not_enough_resources", "building": null}
	var placed_position: Vector3 = validation.get("position", position) as Vector3
	var placed_yaw: float = float(validation.get("yaw", 0.0))
	var building: BuildingEntity = _spawn_building(player_id, building_id, placed_position, false, placed_yaw)
	if building == null:
		inventory.refund_cost(placement_cost)
		return {"ok": false, "reason": &"unknown_building", "building": null}
	_building_placement_costs[building.entity_id] = placement_cost.duplicate(true)
	for worker: SkirmishUnitEntity in workers:
		_clear_auto_attack(worker.entity_id)
		_clear_command_layer(worker.entity_id)
		_drop_carried_sheep(worker)
		_worker_service.assign_build(worker, building)
	_emit_feedback(player_id, "Construction site placed: %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok", "building": building}

## Per-segment wall yaws for a tile line batch: explicit [param yaws] entries
## win but are rounded to a right angle (tile cells never rotate diagonally);
## otherwise each segment follows its snapped tile step (previous -> current
## when available, else current -> next). Square 1x1 cells fold 90° to 0°.
func _resolve_wall_line_yaws(
	definition: BuildingDefinition, positions: Array[Vector3], yaws: Array
) -> Array[float]:
	if definition != null and not definition.blocks_movement:
		return []
	var resolved: Array[float] = []
	for index: int in range(positions.size()):
		if index < yaws.size():
			var raw_yaw: Variant = yaws[index]
			if raw_yaw is float or raw_yaw is int:
				var axis_yaw: float = WallLinePlanner.normalize_tile_yaw(float(raw_yaw))
				resolved.append(WallLinePlanner.normalize_wall_yaw(axis_yaw))
				continue
		var position: Vector3 = positions[index]
		var tile_yaw: float = 0.0
		var has_direction: bool = false
		if index > 0:
			var prev: Vector3 = positions[index - 1]
			if Vector2(position.x - prev.x, position.z - prev.z).length_squared() > 0.0001:
				tile_yaw = WallLinePlanner.get_tile_step_yaw(
					BuildGrid.get_tile_at(prev), BuildGrid.get_tile_at(position)
				)
				has_direction = true
		if not has_direction and index + 1 < positions.size():
			var next: Vector3 = positions[index + 1]
			if Vector2(next.x - position.x, next.z - position.z).length_squared() > 0.0001:
				tile_yaw = WallLinePlanner.get_tile_step_yaw(
					BuildGrid.get_tile_at(position), BuildGrid.get_tile_at(next)
				)
		resolved.append(WallLinePlanner.normalize_wall_yaw(tile_yaw))
	return resolved


## Places a chained line of tile wall construction sites (1x1 tile cells).
## Every requested center snaps to its 1.1 m tile cell first; cells are then
## validated/paid in order and placement stops at the FIRST invalid cell
## (blocked, duplicate/occupied, out-of-bounds, non-adjacent or insufficient
## resources). Only a contiguous prefix starting at index 0 is placed, so a
## wall line never has interior holes; an invalid first cell rejects the whole
## batch. Selected workers start on the first sites and keep building their
## share of the line via _wall_chain_queues as each segment completes.
## Returns {"ok", "reason", "placed", "placed_count", "skipped", "spent"}.
func request_build_wall_line(
	player_id: int,
	worker_ids: Array[int],
	building_id: StringName,
	positions: Array[Vector3],
	yaws: Array = []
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
	var last_reason: StringName = &"blocked"
	var stopped_for_resources: bool = false
	var limit: int = mini(positions.size(), MAX_WALL_LINE_SEGMENTS)
	# Snap every requested center to its 1x1 tile cell first (the same lattice
	# the client planner and can_place_building use).
	var snapped_positions: Array[Vector3] = []
	for raw_position: Vector3 in positions:
		snapped_positions.append(BuildGrid.snap_for_definition(definition, raw_position))
	var resolved_yaws: Array[float] = _resolve_wall_line_yaws(definition, snapped_positions, yaws)
	for index: int in range(limit):
		var position: Vector3 = snapped_positions[index]
		if index > 0:
			var prev_cell: Vector2i = BuildGrid.get_tile_at(snapped_positions[index - 1])
			var cell: Vector2i = BuildGrid.get_tile_at(position)
			if not WallLinePlanner.are_cells_edge_adjacent(prev_cell, cell):
				# Skip disconnected points; still build every valid segment.
				last_reason = &"not_contiguous"
				continue
		var segment_yaw: float = resolved_yaws[index] if index < resolved_yaws.size() else 0.0
		var validation: Dictionary = can_place_building(player_id, building_id, position, true, segment_yaw)
		if not bool(validation["ok"]):
			last_reason = StringName(validation.get("reason", &"blocked"))
			if last_reason == &"not_enough_resources":
				stopped_for_resources = true
				break
			# Ignore failing wall tiles (blocked/occupied/out-of-bounds/too
			# close) and continue placing every buildable segment in the drag.
			continue
		if inventory == null or not inventory.spend_cost(cost):
			last_reason = &"not_enough_resources"
			stopped_for_resources = true
			break
		var placed_position: Vector3 = validation.get("position", position) as Vector3
		var building: BuildingEntity = _spawn_building(
			player_id, building_id, placed_position, false, float(validation.get("yaw", segment_yaw))
		)
		if building == null:
			inventory.refund_cost(cost)
			last_reason = &"unknown_building"
			break
		_building_placement_costs[building.entity_id] = _cost_snapshot(cost)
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
	result["skipped"] = positions.size() - placed_sites.size()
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
	var not_placed: int = positions.size() - placed_sites.size()
	if not_placed > 0:
		summary += " (%d not placed)" % not_placed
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
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit):
			continue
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


## True for building definitions whose completed footprint is a solid land
## obstacle: ordinary land buildings plus walls/gates. Dock/Shipyard
## (requires_water) and Fields never block land units.
func _definition_blocks_land_units(definition: BuildingDefinition) -> bool:
	if definition == null:
		return false
	return not definition.requires_water and not definition.is_field()


## True when [param building] is currently a solid land obstacle: alive,
## completed, non-water/non-field, and for walls/gates neither open nor
## breached. Unfinished construction sites are walkable until completion.
func _building_blocks_land_units(building: BuildingEntity) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not building.is_alive() or not building.is_constructed():
		return false
	var definition: BuildingDefinition = building.definition
	if not _definition_blocks_land_units(definition):
		return false
	if definition.blocks_movement:
		if definition.is_gate and is_gate_open(building.entity_id):
			return false
		if not SiegeRules.blocks_movement(
			definition, building.get_health(), building.get_max_health()
		):
			return false
	return true


## Pushes land units standing inside a newly completed solid building (wall,
## gate, house, barracks, ...) to the nearest free edge so completion never
## traps builders or nearby units. Deterministic; avoids adjacent footprints.
func _push_units_out_of_completed_wall(wall: BuildingEntity) -> void:
	if wall == null or not is_instance_valid(wall) or wall.definition == null:
		return
	if not _building_blocks_land_units(wall):
		return
	_ensure_building_blocker_caches()
	var blockers: Array[BuildingEntity] = _collect_solid_blockers()
	_push_overlapping_units_out(blockers)


## Ordinary completed land buildings currently blocking movement (no walls).
func _collect_solid_blockers() -> Array[BuildingEntity]:
	var blockers: Array[BuildingEntity] = []
	for building: BuildingEntity in _building_blocker_cache:
		if is_instance_valid(building):
			blockers.append(building)
	for building: BuildingEntity in _wall_blocker_cache:
		if is_instance_valid(building):
			blockers.append(building)
	return blockers


func _push_overlapping_units_out(blockers: Array[BuildingEntity]) -> void:
	if blockers.is_empty():
		return
	# Build each blocker OBB/AABB once per tick instead of once per unit pair
	# (8p ~120 units x ~30 blockers used to rebuild OBB dictionaries every tick).
	var obbs: Array = []
	var obb_bounds: Array = []
	var broad_reach: float = UNIT_BODY_RADIUS + 0.06
	for building: BuildingEntity in blockers:
		var obb: Dictionary = get_building_obb(building)
		obbs.append(obb)
		obb_bounds.append(FootprintCollision.obb_bounds(obb).grow(broad_reach))
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		if _push_unit_out_of_solid_buildings(unit, blockers, obbs, obb_bounds):
			snap_unit_to_ground(unit)


## Server-authority safety net run once per simulation tick: any land unit
## whose body overlaps a solid building footprint is moved to the nearest free
## footprint edge (never naval units, never teleports across the map).
func _resolve_units_inside_solid_buildings() -> void:
	_ensure_building_blocker_caches()
	if _building_blocker_cache.is_empty() and _wall_blocker_cache.is_empty():
		return
	_push_overlapping_units_out(_collect_solid_blockers())


## Pushes [param unit] out of any solid building it overlaps. Returns true when
## its XZ position changed. Uses the closest exit that is itself clear of every
## other solid footprint and inside the playable bounds, so adjacent walls or
## dense bases cannot ping-pong a unit between neighbours.
func _push_unit_out_of_solid_buildings(
	unit: SkirmishUnitEntity, blockers: Array[BuildingEntity],
	obbs: Array = [], obb_bounds: Array = []
) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	var margin: float = UNIT_BODY_RADIUS + 0.05
	var point := Vector2(unit.global_position.x, unit.global_position.z)
	var current: Vector2 = point
	var moved: bool = false
	var use_cache: bool = obbs.size() == blockers.size() and obb_bounds.size() == blockers.size()
	for _iteration: int in range(3):
		var overlapping: BuildingEntity = null
		for index: int in range(blockers.size()):
			var building: BuildingEntity = blockers[index]
			if not is_instance_valid(building):
				continue
			var obb: Dictionary
			if use_cache:
				if not (obb_bounds[index] as Rect2).has_point(current):
					continue
				obb = obbs[index] as Dictionary
			else:
				obb = get_building_obb(building)
			if FootprintCollision.circle_overlap(obb, current, margin):
				overlapping = building
				break
		if overlapping == null:
			break
		var pushed: Vector2 = _nearest_free_building_exit(
			current, overlapping, blockers, margin
		)
		if pushed.distance_squared_to(current) <= 0.000001:
			break
		current = pushed
		moved = true
	if not moved:
		return false
	unit.global_position.x = current.x
	unit.global_position.z = current.y
	return true


func _nearest_free_building_exit(
	point: Vector2, primary: BuildingEntity, blockers: Array[BuildingEntity], margin: float
) -> Vector2:
	var obb: Dictionary = get_building_obb(primary)
	var bounds: Rect2 = get_bounds().grow(-MOVE_BOUNDS_INSET)
	for candidate: Vector2 in FootprintCollision.push_out_candidates(obb, point, margin):
		if bounds.size.x > 0.0 and not bounds.has_point(candidate):
			continue
		var blocked: bool = false
		for other: BuildingEntity in blockers:
			if other == primary or not is_instance_valid(other):
				continue
			if FootprintCollision.circle_overlap(get_building_obb(other), candidate, margin):
				blocked = true
				break
		if not blocked:
			return candidate
	return FootprintCollision.push_point_out(obb, point, margin)

## Feedback text shown when a non-siege attacker is ordered onto a stone+ wall/gate.
const SIEGE_REQUIRED_MESSAGE: String = "Siege weapons are required to attack stone fortifications."


## True when [param attacker_def] may damage [param target]: stone+ walls and
## gates authored with [member BuildingDefinition.siege_only_attack] only accept
## siege-capable attackers (role siege or ram/bombard/artillery/sunder tags).
func _attack_blocked_by_siege_requirement(attacker_def: Variant, target: Node3D) -> bool:
	if not (target is BuildingEntity):
		return false
	var building: BuildingEntity = target as BuildingEntity
	if building.definition == null or not SiegeRules.requires_siege_attacker(building.definition):
		return false
	return not SiegeRules.is_siege_attacker(attacker_def)


## Side-effect-free validation shared by every player attack order. Returns
## {ok, reason, message, unit_ids, skipped}: [code]reason[/code] is &"needs_siege"
## when none of the selected units can hurt a siege-only wall/gate, and
## [code]unit_ids[/code] holds the units that may legally receive the order
## (non-siege units are filtered out of a mixed selection).
func can_attack_target(player_id: int, unit_ids: Array[int], target_entity_id: int) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over", "message": "The match is over.", "unit_ids": [] as Array[int], "skipped": 0}
	var target: Node3D = get_entity_by_id(target_entity_id)
	if not _is_enemy_attack_target(target, player_id):
		return {
			"ok": false, "reason": &"invalid_target",
			"message": "Select an enemy unit, building or wild animal to attack.",
			"unit_ids": [] as Array[int], "skipped": 0,
		}
	if is_fog_enabled() and not is_entity_visible_to(player_id, target):
		return {
			"ok": false, "reason": &"hidden", "message": "Target is hidden by fog of war.",
			"unit_ids": [] as Array[int], "skipped": 0,
		}
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return {"ok": false, "reason": &"no_units", "message": "Select at least one unit.", "unit_ids": [] as Array[int], "skipped": 0}
	var siege_only_target: bool = (
		target is BuildingEntity and (target as BuildingEntity).definition != null
		and SiegeRules.requires_siege_attacker((target as BuildingEntity).definition)
	)
	var allowed_ids: Array[int] = []
	var skipped: int = 0
	for unit: SkirmishUnitEntity in units:
		if unit.definition == null or not SiegeRules.is_siege_attacker(unit.definition):
			if siege_only_target:
				skipped += 1
				continue
		allowed_ids.append(unit.entity_id)
	if allowed_ids.is_empty():
		return {
			"ok": false, "reason": &"needs_siege", "message": SIEGE_REQUIRED_MESSAGE,
			"unit_ids": allowed_ids, "skipped": skipped,
		}
	return {"ok": true, "reason": &"ok", "message": "", "unit_ids": allowed_ids, "skipped": skipped}


func request_attack(
	player_id: int, unit_ids: Array[int], target_entity_id: int, queued: bool = false
) -> bool:
	var check: Dictionary = can_attack_target(player_id, unit_ids, target_entity_id)
	if not bool(check.get("ok", false)):
		_emit_feedback(player_id, String(check.get("message", "Cannot attack that target.")), true)
		return false
	var target: Node3D = get_entity_by_id(target_entity_id)
	if target == null:
		return false
	var allowed_ids: Array[int] = []
	allowed_ids.assign(check.get("unit_ids", [] as Array[int]))
	if queued:
		return _submit_queued_order(player_id, allowed_ids, {
			"type": OrderQueue.ORDER_ATTACK, "target_id": target_entity_id,
		})
	var units: Array[SkirmishUnitEntity] = _collect_owned_units(player_id, allowed_ids)
	if units.is_empty():
		return false
	for unit: SkirmishUnitEntity in units:
		_cancel_conversion_for_order(unit)
		_clear_auto_attack(unit.entity_id)
		_clear_command_layer(unit.entity_id)
		_blocked_attack_time.erase(unit.entity_id)
		_drop_carried_sheep(unit)
		unit.order_attack(target_entity_id)
	if int(check.get("skipped", 0)) > 0:
		_emit_feedback(player_id, SIEGE_REQUIRED_MESSAGE, false)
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
	var cost: Dictionary = get_unit_cost(player_id, unit_id)
	if inventory == null or not inventory.can_afford_cost(cost):
		_emit_feedback(player_id, "Not enough resources to train %s." % definition.display_name, true)
		return {"ok": false, "reason": &"not_enough_resources"}
	if not inventory.spend_cost(cost):
		return {"ok": false, "reason": &"not_enough_resources"}
	var duration: float = SkirmishTechBonuses.apply_train_time_multiplier(
		definition.train_time_seconds, get_effects(player_id)
	)
	_production_service.enqueue(building_entity_id, unit_id, duration, false, cost)
	_emit_feedback(player_id, "Training %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok"}


## Side-effect-free validation for a Worker -> worker-type drill conversion,
## using the exact same order and reasons as [method request_drill_worker].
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
	# Worker drill conversions may only target worker unit types: a Worker
	# must never transform into a soldier, ship or other non-worker unit.
	if target == null or not target.is_worker() or target.is_naval() or not building.definition.trains.has(unit_id):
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


## Converts an existing Worker into a worker-type unit at a constructed
## building: spends discounted cost, consumes the Worker (carried resources are
## returned to the owner), and enqueues a drill entry that finishes faster than
## direct training. Non-worker targets are always rejected.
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
	var drill_cost: Dictionary = _cost_snapshot(get_drill_cost(unit_id))
	if inventory == null or not inventory.spend_cost(drill_cost):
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
		building_entity_id, unit_id, get_drill_time_for_player(player_id, unit_id), true, drill_cost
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
	_invalidate_passive_income()
	worker_specialized.emit(worker, specialization_id)
	_emit_feedback(player_id, "Worker specialized as %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok"}


## Side-effect-free validation for one in-place upgrade option. [param target_id]
## empty selects the primary (first) option. Order: match live, owner/alive,
## constructed, not upgrading, option belongs to the definition (no_upgrade /
## invalid_option), age unlock, cost affordable. [param check_affordability]
## false skips the cost check for HUD/list queries.
func can_upgrade_building_to(
	player_id: int,
	building_entity_id: int,
	target_id: StringName = &"",
	check_affordability: bool = true
) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if building.is_upgrading():
		return {"ok": false, "reason": &"already_upgrading"}
	if _has_active_repair(building_entity_id):
		return {"ok": false, "reason": &"repair_in_progress"}
	if building.definition == null:
		return {"ok": false, "reason": &"no_upgrade"}
	var options: Array[StringName] = building.definition.get_upgrade_target_ids()
	if options.is_empty():
		return {"ok": false, "reason": &"no_upgrade"}
	var wanted: StringName = target_id
	if wanted == &"":
		wanted = options[0]
	elif not options.has(wanted):
		return {"ok": false, "reason": &"invalid_option"}
	var target: BuildingDefinition = get_building_definition(wanted)
	if target == null:
		return {"ok": false, "reason": &"invalid_option"}
	if not is_building_unlocked(player_id, target.building_id):
		return {"ok": false, "reason": &"age_locked", "target_id": wanted}
	if check_affordability:
		var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if inventory == null or not inventory.can_afford_cost(target.get_cost()):
			return {"ok": false, "reason": &"not_enough_resources", "target_id": wanted}
	return {"ok": true, "reason": &"ok", "target_id": wanted}


## Legacy primary-option validation (first upgrade target).
func can_upgrade_building(player_id: int, building_entity_id: int) -> Dictionary:
	return can_upgrade_building_to(player_id, building_entity_id, &"")


## Ordered upgrade options for [param building_entity_id] as HUD-ready
## dictionaries: {option_id, target_id, name, display_name, cost, time,
## time_seconds, available, reason, reason_text}. [param player_id] 0 falls
## back to the building owner for read-only callers.
func get_upgrade_options(building_entity_id: int, player_id: int = 0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or building.definition == null:
		return result
	var viewer: int = player_id if player_id > 0 else building.owner_player_id
	var target_ids: Array[StringName] = building.definition.get_upgrade_target_ids()
	for target_id: StringName in target_ids:
		var target: BuildingDefinition = get_building_definition(target_id)
		if target == null:
			continue
		var validation: Dictionary = can_upgrade_building_to(viewer, building_entity_id, target_id, true)
		var available: bool = bool(validation.get("ok", false))
		var reason: StringName = &"" if available else StringName(validation.get("reason", &"no_upgrade"))
		var reason_text: String = "" if available else _upgrade_error_message(reason, target.building_id)
		var cost: Dictionary = target.get_cost()
		var duration: float = target.build_time_seconds
		result.append({
			"option_id": target_id,
			"target_id": target_id,
			"name": target.display_name,
			"display_name": target.display_name,
			"cost": cost,
			"time": duration,
			"time_seconds": duration,
			"available": available,
			"reason": reason,
			"reason_text": reason_text,
		})
	return result


## Starts an in-place upgrade to [param target_id] (empty = primary/first
## option): spends that target's cost atomically and lets the simulation tick
## the upgrade to completion (no worker needed).
func request_upgrade_building(
	player_id: int, building_entity_id: int, target_id: StringName = &""
) -> Dictionary:
	var validation: Dictionary = can_upgrade_building_to(player_id, building_entity_id, target_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		var rejected_target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, target_id)
		var rejected_id: StringName = (
			rejected_target.building_id if rejected_target != null else target_id
		)
		_emit_feedback(player_id, _upgrade_error_message(reason, rejected_id), true)
		return {"ok": false, "reason": reason}
	var resolved_target_id: StringName = validation.get("target_id", target_id) as StringName
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, resolved_target_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	var upgrade_cost: Dictionary = _cost_snapshot(target.get_cost()) if target != null else {}
	if inventory == null or target == null or not inventory.spend_cost(upgrade_cost):
		return {"ok": false, "reason": &"not_enough_resources"}
	var old_name: String = building.get_display_name()
	if not building.begin_upgrade(target):
		inventory.refund_cost(upgrade_cost)
		return {"ok": false, "reason": &"already_upgrading"}
	_upgrade_paid_costs[building_entity_id] = upgrade_cost.duplicate(true)
	_emit_feedback(player_id, "Upgrading %s to %s." % [old_name, target.display_name], false)
	return {"ok": true, "reason": &"ok"}

# --- Cancel / refund lifecycle (server-authoritative) ------------------------

## Copies positive integer cost entries into a normalized String-key snapshot.
func _cost_snapshot(cost: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw_kind: Variant in cost.keys():
		var key_type: int = typeof(raw_kind)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			continue
		var raw_amount: Variant = cost[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount: int = int(raw_amount)
		if amount > 0:
			result[String(raw_kind)] = amount
	return result


func _lifecycle_error_message(reason: StringName) -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Select your own building."
		&"already_constructed":
			return "That building is already completed."
		&"not_constructed":
			return "That building is still under construction."
		&"already_upgrading":
			return "That building is currently upgrading."
		&"not_upgrading":
			return "That building is not upgrading."
		&"empty_queue":
			return "Production queue is empty."
		&"invalid_index":
			return "No queued unit at that position."
		&"unknown_tech":
			return "Unknown technology."
		&"not_in_progress":
			return "That technology is not being researched."
		&"already_researched":
			return "That technology is already researched."
		&"full_health":
			return "That building is already at full health."
		&"repair_in_progress":
			return "That building is already being repaired."
		&"no_worker":
			return "Select at least one Worker."
		&"not_enough_resources":
			return "Not enough resources."
	return "Cannot do that right now."


func _construction_refund_for(building: BuildingEntity) -> Dictionary:
	if building == null or not is_instance_valid(building):
		return {}
	var stored: Variant = _building_placement_costs.get(building.entity_id)
	if stored is Dictionary and not (stored as Dictionary).is_empty():
		return _cost_snapshot(stored as Dictionary)
	if building.definition != null:
		return _cost_snapshot(building.definition.get_cost())
	return {}


## Exact placement cost a cancel would refund for an own construction site
## (empty when the building is missing/invalid). Read-only HUD preview.
func get_construction_refund(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return {}
	if building.is_constructed():
		return {}
	return _construction_refund_for(building)


## Side-effect-free validation for canceling an unfinished construction site.
## Only the owner's alive, incomplete, non-canceled site is eligible.
func can_cancel_construction(player_id: int, building_entity_id: int) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or building.is_canceled() or building.owner_player_id != player_id
	):
		return {"ok": false, "reason": &"not_owner"}
	if building.is_constructed():
		return {"ok": false, "reason": &"already_constructed"}
	if building.is_upgrading():
		return {"ok": false, "reason": &"already_upgrading"}
	return {
		"ok": true, "reason": &"ok",
		"refund": _construction_refund_for(building),
	}


## Cancels an own incomplete construction site: refunds the original placement
## cost exactly once, frees builders/wall chains, clears collision/routes and
## removes the site. Subsequent calls reject because the entity is gone.
func request_cancel_construction(player_id: int, building_entity_id: int) -> Dictionary:
	var validation: Dictionary = can_cancel_construction(player_id, building_entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if building == null or inventory == null:
		return {"ok": false, "reason": &"not_owner"}
	var refund: Dictionary = _construction_refund_for(building)
	building.mark_canceled()
	inventory.refund_cost(refund)
	var refund_text: String = SkirmishHudFormat.format_cost(refund)
	_despawn_canceled_building(building)
	_building_placement_costs.erase(building_entity_id)
	_emit_feedback(player_id, "Construction canceled: refunded %s." % refund_text, false)
	building_construction_canceled.emit(building_entity_id, refund.duplicate(true))
	return {"ok": true, "reason": &"ok", "refund": refund}


## Removes a canceled construction site without death morale, victory checks or
## elimination refresh. Frees assigned builders, prunes wall chain queues and
## clears every per-building cache before removing the entity.
func _despawn_canceled_building(building: BuildingEntity) -> void:
	var entity_id: int = building.entity_id
	var owner_id: int = building.owner_player_id
	_invalidate_routes()
	_wall_breach_states.erase(entity_id)
	_gate_states.erase(entity_id)
	_gate_progress.erase(entity_id)
	_clear_attackers_of(entity_id)
	_clear_builders_of(entity_id)
	_prune_wall_chain_queues_for(entity_id)
	_stop_repair_crew_of(entity_id, true)
	_production_service.clear(entity_id)
	if _rally_points.has(entity_id):
		_rally_points.erase(entity_id)
		rally_point_changed.emit(entity_id, Vector3.INF)
	_tower_cooldowns.erase(entity_id)
	_field_depletion_notified.erase(entity_id)
	building.cancel_upgrade()
	building.set_selected(false)
	_unregister_entity(entity_id, building)
	entity_removed.emit(entity_id)
	_emit_population_changed(owner_id)
	building.queue_free()


func _prune_wall_chain_queues_for(building_entity_id: int) -> void:
	if _wall_chain_queues.is_empty():
		return
	for raw_worker_id: Variant in _wall_chain_queues.keys():
		var worker_id: int = int(raw_worker_id)
		var raw_queue: Variant = _wall_chain_queues.get(worker_id)
		if not (raw_queue is Array):
			_wall_chain_queues.erase(worker_id)
			continue
		var queue: Array = raw_queue as Array
		while queue.has(building_entity_id):
			queue.erase(building_entity_id)
		if queue.is_empty():
			_wall_chain_queues.erase(worker_id)


func _production_refund_for_entry(
	building: BuildingEntity, unit_id: StringName, is_drill: bool
) -> Dictionary:
	if building == null or unit_id == &"":
		return {}
	if is_drill:
		return _cost_snapshot(get_drill_cost(unit_id))
	return _cost_snapshot(get_unit_cost(building.owner_player_id, unit_id))


## Read-only HUD preview for canceling production at [param index] (-1 = last).
## Cost comes from the stored paid snapshot (falls back to current rules only
## for legacy entries enqueued without one).
func get_production_cancel_preview(building_entity_id: int, index: int = -1) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return {"ok": false, "reason": &"not_owner", "cost": {}}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed", "cost": {}}
	var queue_length: int = _production_service.get_queue_length(building_entity_id)
	if queue_length <= 0:
		return {"ok": false, "reason": &"empty_queue", "cost": {}, "queue_length": 0}
	var resolved: int = _production_service.resolve_index(building_entity_id, index)
	if resolved < 0:
		return {
			"ok": false, "reason": &"invalid_index", "cost": {},
			"queue_length": queue_length, "building_entity_id": building_entity_id,
		}
	var entries: Array[Dictionary] = _production_service.get_entries(building_entity_id)
	if resolved >= entries.size():
		return {"ok": false, "reason": &"invalid_index", "cost": {}}
	var entry: Dictionary = entries[resolved]
	var unit_id: StringName = entry.get("unit_id", &"") as StringName
	var is_drill: bool = bool(entry.get("is_drill", false))
	var stored_cost: Dictionary = _production_service.get_entry_cost(building_entity_id, resolved)
	var cost: Dictionary = stored_cost if not stored_cost.is_empty() else _production_refund_for_entry(building, unit_id, is_drill)
	var definition: UnitDefinition = get_unit_definition(unit_id)
	var unit_name: String = definition.display_name if definition != null else String(unit_id)
	return {
		"ok": true, "reason": &"ok",
		"building_entity_id": building_entity_id,
		"index": resolved, "queue_length": queue_length, "was_front": resolved == 0,
		"unit_id": unit_id, "unit_name": unit_name, "is_drill": is_drill,
		"cost": _cost_snapshot(cost),
	}


## Side-effect-free validation for canceling one production queue entry.
func can_cancel_production(player_id: int, building_entity_id: int, index: int = -1) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or building.owner_player_id != player_id
	):
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	return get_production_cancel_preview(building_entity_id, index)


## Cancels a paid production queue entry: refunds its stored paid cost once,
## resets progress when the front entry is canceled and advances cleanly to the
## next entry. Population is counted from live units only (queues never reserve
## population), so no cap bookkeeping changes here.
func request_cancel_production(
	player_id: int, building_entity_id: int, index: int = -1
) -> Dictionary:
	var validation: Dictionary = can_cancel_production(player_id, building_entity_id, index)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null:
		return {"ok": false, "reason": &"not_owner"}
	var canceled: Dictionary = _production_service.cancel_entry(building_entity_id, index)
	if not bool(canceled.get("ok", false)):
		var cancel_reason: StringName = canceled.get("reason", &"empty_queue") as StringName
		_emit_feedback(player_id, _lifecycle_error_message(cancel_reason), true)
		return {"ok": false, "reason": cancel_reason}
	var unit_id: StringName = canceled.get("unit_id", &"") as StringName
	var is_drill: bool = bool(canceled.get("is_drill", false))
	var stored_cost: Dictionary = _cost_snapshot(canceled.get("cost", {}) as Dictionary)
	var refund: Dictionary = stored_cost
	if refund.is_empty():
		var building: BuildingEntity = get_building_by_id(building_entity_id)
		refund = _production_refund_for_entry(building, unit_id, is_drill)
	inventory.refund_cost(refund)
	var definition: UnitDefinition = get_unit_definition(unit_id)
	var unit_name: String = definition.display_name if definition != null else String(unit_id)
	var refund_text: String = SkirmishHudFormat.format_cost(refund)
	var resolved_index: int = int(canceled.get("index", 0))
	_emit_feedback(
		player_id,
		"Production canceled: %s — refunded %s." % [unit_name, refund_text],
		false
	)
	production_canceled.emit(building_entity_id, unit_id, refund, resolved_index)
	return {
		"ok": true, "reason": &"ok", "unit_id": unit_id, "index": resolved_index,
		"refund": refund, "queue_length": int(canceled.get("queue_length", 0)),
	}


func _upgrade_refund_for(building: BuildingEntity) -> Dictionary:
	if building == null or not is_instance_valid(building):
		return {}
	var stored: Variant = _upgrade_paid_costs.get(building.entity_id)
	if stored is Dictionary and not (stored as Dictionary).is_empty():
		return _cost_snapshot(stored as Dictionary)
	var target: BuildingDefinition = building.get_upgrade_target_definition()
	if target != null:
		return _cost_snapshot(target.get_cost())
	return {}


## Read-only HUD preview for canceling an active in-place upgrade.
func get_upgrade_cancel_preview(player_id: int, building_entity_id: int) -> Dictionary:
	var validation: Dictionary = can_cancel_upgrade(player_id, building_entity_id)
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	var target_name: String = ""
	var target_id: StringName = &""
	if building != null and is_instance_valid(building):
		target_id = building.get_upgrade_target_id()
		var target: BuildingDefinition = building.get_upgrade_target_definition()
		if target != null:
			target_name = target.display_name
		elif building.definition != null:
			target_name = building.definition.display_name
	var result: Dictionary = validation.duplicate(true)
	result["building_entity_id"] = building_entity_id
	result["target_id"] = target_id
	result["target_name"] = target_name
	if not result.has("refund"):
		result["refund"] = {}
	result["cost"] = result["refund"]
	return result


## Side-effect-free validation for canceling an active in-place upgrade. Only
## the owner's alive, completed, currently-upgrading building qualifies.
func can_cancel_upgrade(player_id: int, building_entity_id: int) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or building.owner_player_id != player_id
	):
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if not building.is_upgrading():
		return {"ok": false, "reason": &"not_upgrading"}
	return {"ok": true, "reason": &"ok", "refund": _upgrade_refund_for(building)}


## Cancels an active upgrade: refunds the paid target-definition cost once,
## clears progress/target state and keeps the previous definition, stats and
## visuals (nothing was swapped yet). Completion rejects as not_upgrading.
func request_cancel_upgrade(player_id: int, building_entity_id: int) -> Dictionary:
	var validation: Dictionary = can_cancel_upgrade(player_id, building_entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if building == null or inventory == null:
		return {"ok": false, "reason": &"not_owner"}
	var refund: Dictionary = _upgrade_refund_for(building)
	var target_id: StringName = building.get_upgrade_target_id()
	var target: BuildingDefinition = building.get_upgrade_target_definition()
	var target_name: String = target.display_name if target != null else String(target_id)
	building.cancel_upgrade()
	_upgrade_paid_costs.erase(building_entity_id)
	inventory.refund_cost(refund)
	_emit_feedback(
		player_id,
		"Upgrade canceled: %s — refunded %s." % [target_name, SkirmishHudFormat.format_cost(refund)],
		false
	)
	upgrade_canceled.emit(building_entity_id, target_id, refund.duplicate(true))
	return {"ok": true, "reason": &"ok", "target_id": target_id, "refund": refund}


# --- Technology and age intents ---------------------------------------------

## Ids of the player's alive, constructed buildings (their definitions' ids).
func _completed_building_ids(player_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for building: BuildingEntity in get_buildings(player_id):
		if building.is_constructed() and building.definition != null:
			for family_id: StringName in SkirmishContentRegistry.get_building_family_ids(building.definition.building_id):
				if not ids.has(family_id):
					ids.append(family_id)
			if not ids.has(building.definition.building_id):
				ids.append(building.definition.building_id)
	return ids


## True when [param player_id] owns an alive, constructed [param building_id]
## or any primary-upgrade tier in its building family.
func _has_completed_building(player_id: int, building_id: StringName) -> bool:
	if String(building_id).strip_edges().is_empty():
		return true
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if family.is_empty():
		family.append(building_id)
	for building: BuildingEntity in _building_entities:
		if (
			building != null and is_instance_valid(building)
			and building.owner_player_id == player_id
			and building.is_alive() and building.is_constructed()
			and building.definition != null
			and family.has(building.definition.building_id)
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
	var research_cost: Dictionary = _cost_snapshot(definition.get_cost()) if definition != null else {}
	if definition == null or inventory == null or not inventory.spend_cost(research_cost):
		return {"ok": false, "reason": &"not_enough_resources"}
	var start_result: Dictionary = _technology_service.start_research(
		player_id, tech_id, _completed_building_ids(player_id)
	)
	if not bool(start_result.get("ok", false)):
		inventory.refund_cost(research_cost)
		return {"ok": false, "reason": StringName(start_result.get("reason", &"unknown_tech"))}
	_research_paid_costs[player_id] = {"tech_id": tech_id, "cost": research_cost.duplicate(true)}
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


# --- Cancel research / repair lifecycle -------------------------------------

func _research_refund_for(player_id: int, tech_id: StringName) -> Dictionary:
	var stored: Variant = _research_paid_costs.get(player_id)
	if stored is Dictionary:
		var entry: Dictionary = stored as Dictionary
		if StringName(str(entry.get("tech_id", &""))) == tech_id:
			var stored_cost: Variant = entry.get("cost", {})
			if stored_cost is Dictionary and not (stored_cost as Dictionary).is_empty():
				return _cost_snapshot(stored_cost as Dictionary)
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition != null:
		return _cost_snapshot(definition.get_cost())
	return {}


## Side-effect-free validation for canceling the player's active research. Only
## the exact tech currently being researched qualifies; completed, idle and
## other-tech requests reject without mutation.
func can_cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if get_technology_definition(tech_id) == null:
		return {"ok": false, "reason": &"unknown_tech"}
	if _technology_service == null:
		return {"ok": false, "reason": &"not_in_progress"}
	var service_check: Dictionary = _technology_service.can_cancel_research(player_id, tech_id)
	if not bool(service_check.get("ok", false)):
		var reason: StringName = StringName(service_check.get("reason", &"not_in_progress"))
		return {"ok": false, "reason": reason}
	return {"ok": true, "reason": &"ok", "refund": _research_refund_for(player_id, tech_id)}


## Read-only HUD preview for canceling active research.
func get_research_cancel_preview(player_id: int, tech_id: StringName) -> Dictionary:
	var validation: Dictionary = can_cancel_research(player_id, tech_id)
	var result: Dictionary = {
		"ok": bool(validation.get("ok", false)),
		"reason": validation.get("reason", &"not_in_progress") as StringName,
		"tech_id": tech_id, "name": "", "cost": {}, "refund": {},
	}
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition != null:
		result["name"] = definition.display_name
	if bool(result["ok"]):
		var refund: Dictionary = _research_refund_for(player_id, tech_id)
		result["refund"] = refund
		result["cost"] = refund.duplicate(true)
	return result


## Cancels the active research of [param player_id] when it matches [param
## tech_id]: stops the timer, keeps the tech unresearched/restartable, applies
## no effects and refunds the paid cost exactly once.
func request_cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	var validation: Dictionary = can_cancel_research(player_id, tech_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or _technology_service == null:
		return {"ok": false, "reason": &"not_owner"}
	var canceled: Dictionary = _technology_service.cancel_research(player_id, tech_id)
	if not bool(canceled.get("ok", false)):
		var cancel_reason: StringName = StringName(canceled.get("reason", &"not_in_progress"))
		_emit_feedback(player_id, _lifecycle_error_message(cancel_reason), true)
		return {"ok": false, "reason": cancel_reason}
	var refund: Dictionary = _research_refund_for(player_id, tech_id)
	_research_paid_costs.erase(player_id)
	inventory.refund_cost(refund)
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	var tech_name: String = definition.display_name if definition != null else String(tech_id)
	_emit_feedback(
		player_id,
		"Research canceled: %s — refunded %s." % [tech_name, SkirmishHudFormat.format_cost(refund)],
		false
	)
	research_canceled.emit(player_id, tech_id, refund.duplicate(true))
	return {"ok": true, "reason": &"ok", "tech_id": tech_id, "refund": refund}


## Active repair crew state for [param building_entity_id], pruning workers
## whose task no longer targets this building. Empty when nobody is repairing.
func _prune_repair_state(building_entity_id: int) -> Dictionary:
	var raw: Variant = _repair_states.get(building_entity_id)
	if not (raw is Dictionary):
		return {}
	var state: Dictionary = raw as Dictionary
	var active: Array[int] = []
	var raw_workers: Variant = state.get("workers", [])
	if raw_workers is Array:
		for raw_id: Variant in raw_workers as Array:
			var worker_id: int = int(raw_id)
			var unit: SkirmishUnitEntity = get_unit_by_id(worker_id)
			if (
				unit != null and unit.is_alive()
				and unit.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR
				and unit.get_task_target_id() == building_entity_id
				and not active.has(worker_id)
			):
				active.append(worker_id)
	if active.is_empty():
		_repair_states.erase(building_entity_id)
		return {}
	state["workers"] = active
	return state


func _has_active_repair(building_entity_id: int) -> bool:
	return not _prune_repair_state(building_entity_id).is_empty()


## True while a live crew is assigned to repair [param building_entity_id].
func is_building_being_repaired(building_entity_id: int) -> bool:
	return _has_active_repair(building_entity_id)


## Remaining prepaid repair health for [param building_entity_id] (0 idle).
func get_repair_remaining_hp(building_entity_id: int) -> float:
	var state: Dictionary = _prune_repair_state(building_entity_id)
	if state.is_empty():
		return 0.0
	return maxf(float(state.get("remaining_hp", 0.0)), 0.0)


func _stop_repair_crew_of(building_entity_id: int, emit_stop: bool) -> void:
	var raw: Variant = _repair_states.get(building_entity_id)
	if not (raw is Dictionary):
		return
	var state: Dictionary = raw as Dictionary
	_repair_states.erase(building_entity_id)
	var raw_workers: Variant = state.get("workers", [])
	if raw_workers is Array:
		for raw_id: Variant in raw_workers as Array:
			var unit: SkirmishUnitEntity = get_unit_by_id(int(raw_id))
			if (
				unit != null and unit.is_alive()
				and unit.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR
				and unit.get_task_target_id() == building_entity_id
			):
				unit.order_stop()
	if emit_stop:
		repair_stopped.emit(building_entity_id, &"building_removed")


func _detach_worker_from_repairs(
	worker_id: int, reason: StringName, except_building_entity_id: int = 0
) -> void:
	if _repair_states.is_empty():
		return
	for raw_building_id: Variant in _repair_states.keys():
		var building_entity_id: int = int(raw_building_id)
		if building_entity_id == except_building_entity_id:
			continue
		var state: Dictionary = _repair_states[building_entity_id] as Dictionary
		var raw_workers: Variant = state.get("workers", [])
		if not (raw_workers is Array):
			_repair_states.erase(building_entity_id)
			continue
		var workers: Array = raw_workers as Array
		if not workers.has(worker_id):
			continue
		while workers.has(worker_id):
			workers.erase(worker_id)
		if workers.is_empty():
			_repair_states.erase(building_entity_id)
			repair_stopped.emit(building_entity_id, reason)
			var building: BuildingEntity = get_building_by_id(building_entity_id)
			if building != null and building.is_alive() and building.is_constructed():
				_emit_feedback(
					building.owner_player_id,
					"Repair stopped: no Workers remain.",
					true
				)


## Side-effect-free validation for repairing [param building_entity_id] as
## [param player_id]. Rejects enemy/missing, unfinished, upgrading, full-health
## and already-being-repaired buildings.
func can_repair_building(player_id: int, building_entity_id: int) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or building.owner_player_id != player_id
	):
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if building.is_upgrading():
		return {"ok": false, "reason": &"already_upgrading"}
	if not RepairRules.is_damaged(building.get_health(), building.get_max_health()):
		return {"ok": false, "reason": &"full_health"}
	if _has_active_repair(building_entity_id):
		return {"ok": false, "reason": &"repair_in_progress"}
	return {"ok": true, "reason": &"ok"}


## HUD/read-only repair estimate for [param building_entity_id]: health,
## up-front cost, estimated seconds for one generic worker and eligibility.
func get_repair_info(building_entity_id: int, player_id: int = 0) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return {"ok": false, "reason": &"not_owner", "cost": {}, "building_entity_id": building_entity_id}
	var owner_id: int = building.owner_player_id
	var viewer: int = player_id if player_id > 0 else owner_id
	var health: float = building.get_health()
	var max_health: float = building.get_max_health()
	var definition: BuildingDefinition = building.definition
	var missing: float = RepairRules.missing_health(health, max_health)
	var base_cost: Dictionary = definition.get_cost() if definition != null else {}
	var cost: Dictionary = _cost_snapshot(RepairRules.repair_cost(base_cost, health, max_health))
	var time_seconds: float = 0.0
	if definition != null:
		time_seconds = RepairRules.estimate_seconds(max_health, definition.build_time_seconds, missing)
	var validation: Dictionary = can_repair_building(viewer, building_entity_id)
	var repairing: bool = _has_active_repair(building_entity_id)
	return {
		"ok": bool(validation.get("ok", false)),
		"reason": validation.get("reason", &"not_owner") as StringName,
		"building_entity_id": building_entity_id,
		"building_id": definition.building_id if definition != null else &"",
		"name": building.get_display_name(),
		"owner_player_id": owner_id,
		"health": health, "max_health": max_health, "missing_health": missing,
		"cost": cost, "time_seconds": time_seconds, "repairing": repairing,
		"remaining_hp": get_repair_remaining_hp(building_entity_id),
	}


## Starts a repair order: validates the own constructed damaged building and
## owned land Workers, charges the up-front missing-health cost once, assigns
## every Worker to TASK_REPAIR and stores the prepaid repair ceiling.
func request_repair(
	player_id: int, worker_ids: Array[int], building_entity_id: int
) -> Dictionary:
	var validation: Dictionary = can_repair_building(player_id, building_entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_emit_feedback(player_id, _lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or building.definition == null:
		return {"ok": false, "reason": &"not_owner"}
	var workers: Array[SkirmishUnitEntity] = _collect_owned_workers(player_id, worker_ids)
	if workers.is_empty():
		_emit_feedback(player_id, "Select at least one Worker to repair.", true)
		return {"ok": false, "reason": &"no_worker"}
	for worker: SkirmishUnitEntity in workers:
		if worker.definition != null and worker.definition.is_naval():
			_emit_feedback(player_id, "Ships cannot repair buildings.", true)
			return {"ok": false, "reason": &"no_worker"}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	var health: float = building.get_health()
	var max_health: float = building.get_max_health()
	var missing: float = RepairRules.missing_health(health, max_health)
	var cost: Dictionary = _cost_snapshot(
		RepairRules.repair_cost(building.definition.get_cost(), health, max_health)
	)
	if inventory == null or not inventory.spend_cost(cost):
		_emit_feedback(player_id, "Not enough resources to repair %s." % building.get_display_name(), true)
		return {"ok": false, "reason": &"not_enough_resources"}
	var assigned_ids: Array[int] = []
	for worker: SkirmishUnitEntity in workers:
		if assigned_ids.has(worker.entity_id):
			continue
		_detach_worker_from_repairs(worker.entity_id, &"reassigned", building_entity_id)
		_clear_auto_attack(worker.entity_id)
		_clear_command_layer(worker.entity_id)
		_drop_carried_sheep(worker)
		_worker_service.assign_repair(worker, building)
		assigned_ids.append(worker.entity_id)
	if assigned_ids.is_empty():
		inventory.refund_cost(cost)
		return {"ok": false, "reason": &"no_worker"}
	_repair_states[building_entity_id] = {
		"workers": assigned_ids,
		"remaining_hp": missing,
		"total_hp": missing,
	}
	_emit_feedback(
		player_id,
		"Repair started: %s — paid %s." % [building.get_display_name(), SkirmishHudFormat.format_cost(cost)],
		false
	)
	repair_started.emit(building_entity_id, assigned_ids.duplicate())
	return {"ok": true, "reason": &"ok", "cost": cost, "assigned_workers": assigned_ids}


## True while [param unit] may keep repairing [param building]: still on
## TASK_REPAIR for that building, part of the active crew, building alive,
## constructed, not upgrading and still damaged.
func can_continue_repair(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return false
	if not unit.is_worker() or building == null or not is_instance_valid(building):
		return false
	if unit.get_worker_task() != SkirmishUnitEntity.TASK_REPAIR:
		return false
	if unit.get_task_target_id() != building.entity_id:
		return false
	if not building.is_alive() or not building.is_constructed() or building.is_upgrading():
		return false
	if not RepairRules.is_damaged(building.get_health(), building.get_max_health()):
		return false
	var state: Dictionary = _prune_repair_state(building.entity_id)
	if state.is_empty():
		return false
	var workers: Variant = state.get("workers", [])
	return workers is Array and (workers as Array).has(unit.entity_id)


## Applies authoritative repair work for one tick of [param unit]'s repair.
## Heals at most the prepaid remaining HP and never above max health; finishes
## and frees the crew when the prepaid work is exhausted.
func apply_repair_work(unit: SkirmishUnitEntity, building: BuildingEntity, delta: float) -> void:
	if not can_continue_repair(unit, building):
		return
	if delta <= 0.0 or not is_finite(delta):
		return
	var raw_state: Variant = _repair_states.get(building.entity_id)
	if not (raw_state is Dictionary):
		return
	var state: Dictionary = raw_state as Dictionary
	var definition: BuildingDefinition = building.definition
	if definition == null:
		return
	var remaining: float = maxf(float(state.get("remaining_hp", 0.0)), 0.0)
	if remaining <= RepairRules.DAMAGE_EPSILON:
		_finish_repair(building)
		return
	var total_power: float = unit.get_effective_build_power()
	var heal_amount: float = RepairRules.heal_for_delta(
		building.get_max_health(), definition.build_time_seconds, total_power, delta
	)
	if heal_amount <= 0.0:
		return
	var allowed: float = maxf(building.get_max_health() - building.get_health(), 0.0)
	var applied: float = minf(heal_amount, minf(remaining, allowed))
	if applied > 0.0:
		building.get_state().heal(applied)
		remaining = maxf(remaining - applied, 0.0)
		state["remaining_hp"] = remaining
	if remaining <= RepairRules.DAMAGE_EPSILON:
		_finish_repair(building)


func _finish_repair(building: BuildingEntity) -> void:
	if building == null or not is_instance_valid(building):
		return
	var building_entity_id: int = building.entity_id
	var raw_state: Variant = _repair_states.get(building_entity_id)
	_repair_states.erase(building_entity_id)
	if raw_state is Dictionary:
		var raw_workers: Variant = (raw_state as Dictionary).get("workers", [])
		if raw_workers is Array:
			for raw_id: Variant in raw_workers as Array:
				var unit: SkirmishUnitEntity = get_unit_by_id(int(raw_id))
				if (
					unit != null and unit.is_alive()
					and unit.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR
					and unit.get_task_target_id() == building_entity_id
				):
					unit.order_stop()
	var owner_id: int = building.owner_player_id
	var building_name: String = building.get_display_name()
	if RepairRules.is_damaged(building.get_health(), building.get_max_health()):
		repair_stopped.emit(building_entity_id, &"exhausted")
		_emit_feedback(owner_id, "Repairs on %s halted." % building_name, true)
		return
	repair_completed.emit(building_entity_id)
	_emit_feedback(owner_id, "%s repaired." % building_name, false)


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
	_world_sim_time += delta
	_match_elapsed_seconds += delta
	_tick_research(delta)
	_tick_age_advance(delta)
	_tick_production(delta)
	if not _is_match_live():
		return
	_tick_upgrades(delta)
	if not _is_match_live():
		return
	_tick_gates(delta)
	if not _is_match_live():
		return
	_tick_income(delta)
	_tick_fields(delta)
	_tick_resource_nodes(delta)
	_tick_units(delta)
	_tick_garrison_alarm(delta)
	_tick_combat_morale(delta)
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
	if _hero_ranged_service != null:
		_hero_ranged_service.tick(delta)
	if _hero_skill_service != null:
		_hero_skill_service.tick(delta)
	if _hero_rpg_service != null:
		_hero_rpg_service.tick(delta)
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
	if _is_match_live() and _visibility_service.is_enabled():
		if _visibility_dirty or _visibility_update_countdown <= 0:
			_update_visibility()
			_visibility_dirty = false
			_visibility_update_countdown = FOG_UPDATE_INTERVAL_TICKS - 1
		else:
			_visibility_update_countdown -= 1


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
	var buildings: Array[BuildingEntity] = _tick_building_buffer
	buildings.clear()
	buildings.append_array(_building_entities)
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
					refund_inventory.refund_cost(get_unit_cost(building.owner_player_id, unit_id))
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
	var buildings: Array[BuildingEntity] = _tick_building_buffer
	buildings.clear()
	buildings.append_array(_building_entities)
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
		_invalidate_passive_income()
		_upgrade_paid_costs.erase(building.entity_id)
		# A breached wall that converts into a fresh gate/tower/next tier is
		# repaired to full health, so clear its breach marker.
		if _wall_breach_states.has(building.entity_id):
			_wall_breach_states.erase(building.entity_id)
			building.set_meta(&"wall_breached", false)
			building.set_meta(&"wall_breach_visual", &"")
		_initialize_gate_state(building)
		_invalidate_routes()
		_push_units_out_of_completed_wall(building)
		_emit_population_changed(building.owner_player_id)
		building_upgraded.emit(building, previous_id, new_id)
		_emit_feedback(building.owner_player_id, "%s completed." % building.get_display_name(), false)
		if not _is_match_live():
			return


## Accumulates fractional passive gold and food income from the condition-aware
## breakdown (already includes Field aura scaling and active player multipliers)
## and banks whole units through the inventory. Inactive sources pay nothing and
## leave accumulators untouched (no payout, no fractional drift).
func _tick_income(delta: float) -> void:
	if delta <= 0.0:
		return
	var trade_rates: Array[float] = []
	for player_id: int in _active_player_ids:
		var breakdown: Dictionary = _get_passive_income_breakdown_cached(player_id)
		# Reuse this breakdown for the trade pass below instead of recomputing
		# every player's snapshots a second time (8p ~4.5 ms/tick saved).
		trade_rates.append(float(breakdown.get("trade_gold_per_second", 0.0)))
		var gold_rate: float = float(breakdown.get("gold_per_second", 0.0))
		if gold_rate > 0.0:
			var gold_total: float = float(_income_accumulators.get(player_id, 0.0)) + gold_rate * delta
			var gold_whole: int = int(floor(gold_total))
			if gold_whole > 0:
				_income_accumulators[player_id] = gold_total - float(gold_whole)
				var gold_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
				if gold_inventory != null:
					gold_inventory.add(ResourceInventory.GOLD, gold_whole)
					_record_resources_gathered(player_id, ResourceInventory.GOLD, gold_whole)
			else:
				_income_accumulators[player_id] = gold_total
		var food_rate: float = float(breakdown.get("food_per_second", 0.0))
		if food_rate > 0.0:
			var food_total: float = float(_food_income_accumulators.get(player_id, 0.0)) + food_rate * delta
			var food_whole: int = int(floor(food_total))
			if food_whole > 0:
				_food_income_accumulators[player_id] = food_total - float(food_whole)
				var food_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
				if food_inventory != null:
					food_inventory.add(ResourceInventory.FOOD, food_whole)
					_record_resources_gathered(player_id, ResourceInventory.FOOD, food_whole)
			else:
				_food_income_accumulators[player_id] = food_total
	for index: int in range(_active_player_ids.size()):
		var trade_rate: float = trade_rates[index]
		if trade_rate <= 0.0:
			continue
		var trade_player_id: int = _active_player_ids[index]
		var trade_total: float = (
			float(_unit_gold_income_accumulators.get(trade_player_id, 0.0)) + trade_rate * delta
		)
		var trade_whole: int = int(floor(trade_total))
		if trade_whole > 0:
			_unit_gold_income_accumulators[trade_player_id] = trade_total - float(trade_whole)
			var trade_inventory: ResourceInventory = _economies.get(trade_player_id) as ResourceInventory
			if trade_inventory != null:
				trade_inventory.add(ResourceInventory.GOLD, trade_whole)
				_record_resources_gathered(trade_player_id, ResourceInventory.GOLD, trade_whole)
				gold_changed.emit(trade_player_id, trade_inventory.get_amount(ResourceInventory.GOLD))
		else:
			_unit_gold_income_accumulators[trade_player_id] = trade_total


## Advances every constructed, alive Field: depleted fields auto-spend wood to
## start replanting as soon as the owner can afford it (silent while broke);
## renewing fields count down and refill on completion.
func _tick_fields(delta: float) -> void:
	if delta <= 0.0:
		return
	var buildings: Array[BuildingEntity] = _tick_building_buffer
	buildings.clear()
	buildings.append_array(_building_entities)
	for building: BuildingEntity in buildings:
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


## Accumulates passive trade gold from living owned Merchant Cogs (0.35/s each
## with an own completed Market/Bazaar/Caravanserai hub; 0 otherwise), scaled by
## the gold-income multiplier chain and banked as whole coins.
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
				_record_resources_gathered(player_id, ResourceInventory.GOLD, whole)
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
			_record_resources_gathered(player_id, ResourceInventory.GOLD, whole)
	var food_total: float = float(_food_income_accumulators.get(player_id, 0.0))
	if food_total >= 1.0:
		var food_whole: int = int(floor(food_total))
		_food_income_accumulators[player_id] = food_total - float(food_whole)
		var food_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if food_inventory != null:
			food_inventory.add(ResourceInventory.FOOD, food_whole)
			_record_resources_gathered(player_id, ResourceInventory.FOOD, food_whole)
	var trade_total: float = float(_unit_gold_income_accumulators.get(player_id, 0.0))
	if trade_total >= 1.0:
		var trade_whole: int = int(floor(trade_total))
		_unit_gold_income_accumulators[player_id] = trade_total - float(trade_whole)
		var trade_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if trade_inventory != null:
			trade_inventory.add(ResourceInventory.GOLD, trade_whole)
			_record_resources_gathered(player_id, ResourceInventory.GOLD, trade_whole)
			gold_changed.emit(player_id, trade_inventory.get_amount(ResourceInventory.GOLD))


func _tick_units(delta: float) -> void:
	_tick_pending_embarks()
	var units: Array[SkirmishUnitEntity] = _tick_unit_buffer
	units.clear()
	units.append_array(_unit_entities)
	var has_conversion: bool = _conversion_service != null
	var morale_enabled: bool = _combat_resolver.is_morale_enabled()
	var has_fords: bool = _ford_points_available
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		unit.tick_attack_cooldown(delta)
		# Channeling Priests stand still and never run move/attack/auto-acquire
		# ticks; they still count for population and other world queries.
		if has_conversion and _conversion_service.is_channeling(unit.entity_id):
			continue
		var morale_speed: float = 1.0
		if morale_enabled:
			if _combat_resolver.is_routed(unit.entity_id):
				_tick_routed_unit(unit, delta)
				continue
			morale_speed = _combat_resolver.get_move_speed_multiplier(unit.entity_id)
		var task_delta: float = delta * morale_speed
		if has_fords and _is_unit_in_ford(unit):
			task_delta *= AmphibiousRules.get_ford_speed_multiplier(true)
		var task: StringName = unit.get_worker_task()
		var is_worker: bool = unit.is_worker()
		if is_worker and task == SkirmishUnitEntity.TASK_CARRY:
			_tick_carry_task(unit, task_delta)
			continue
		if is_worker and (
			task == SkirmishUnitEntity.TASK_GATHER
			or task == SkirmishUnitEntity.TASK_DELIVER
			or task == SkirmishUnitEntity.TASK_BUILD
			or task == SkirmishUnitEntity.TASK_REPAIR
			or task == SkirmishUnitEntity.TASK_PLANT
		):
			_worker_service.tick_worker(unit, task_delta)
			continue
		if task == SkirmishUnitEntity.TASK_MOVE:
			_tick_move_task(unit, task_delta)
		elif task == SkirmishUnitEntity.TASK_ATTACK:
			_tick_attack_task(unit, task_delta)
	# RTS command layer: attack-move/patrol decisions and Shift queue advance
	# run after per-unit task ticks and before auto-attack acquisition so an
	# actively ordered unit never gets hijacked by idle auto-attack.
	_tick_command_orders(units)
	_advance_idle_order_queues(units)
	# Presentation-visible body spacing: soldiers and ships never stack/overlap.
	_resolve_unit_spacing(units)
	# Server-authority safety net: no land unit may remain inside a completed
	# solid building footprint (spawns, hero input, pushes or edits).
	_resolve_units_inside_solid_buildings()
	# Server-authority safety net: no unit, hero, worker, ship or animal may
	# leave the playable bounds, whatever route, chase or push-out moved it.
	enforce_world_bounds()
	# Carried sheep mirror their carrier's final position for this tick.
	_sync_carried_livestock_nodes(units)
	if is_auto_attack_enabled():
		_tick_auto_attack(units)


## Deterministic pairwise separation for living land units and ships. Uses a
## spatial hash so cost scales with nearby neighbours, pushes symmetric halves
## apart on XZ, and respects blockers/bounds so units never clip or tunnel.
## Buffers and grid buckets are reused across ticks to avoid per-tick churn.
func _resolve_unit_spacing(units: Array[SkirmishUnitEntity]) -> void:
	_spacing_land_units.clear()
	_spacing_naval_units.clear()
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit) or not unit.is_alive():
			continue
		if _conversion_service != null and _conversion_service.is_channeling(unit.entity_id):
			continue
		if unit.is_naval():
			_spacing_naval_units.append(unit)
		else:
			_spacing_land_units.append(unit)
	if _spacing_land_units.size() >= 2:
		_resolve_spacing_domain(&"land", _spacing_land_units)
	if _spacing_naval_units.size() >= 2:
		_resolve_spacing_domain(&"naval", _spacing_naval_units)


func _resolve_spacing_domain(domain: StringName, list: Array[SkirmishUnitEntity]) -> void:
	var count: int = list.size()
	var positions: PackedVector2Array = _spacing_positions
	var radii: PackedFloat32Array = _spacing_radii
	var deltas: PackedVector2Array = _spacing_deltas
	var ids: PackedInt32Array = _spacing_ids
	positions.resize(count)
	radii.resize(count)
	deltas.resize(count)
	ids.resize(count)
	var grid: Dictionary = _spacing_grid
	var touched: Array[int] = _spacing_grid_touched
	touched.clear()
	var cell_size: float = (
		UnitSpacingRules.LAND_GRID_CELL_SIZE if domain != &"naval"
		else UnitSpacingRules.NAVAL_GRID_CELL_SIZE
	)
	var ids_ascending: bool = true
	var previous_id: int = -2147483648
	for index: int in range(count):
		var unit: SkirmishUnitEntity = list[index]
		var position: Vector3 = unit.global_position
		var packed_position := Vector2(position.x, position.z)
		positions[index] = packed_position
		radii[index] = UnitSpacingRules.body_radius(
			unit.definition, unit.has_meta(&"is_hero")
		)
		deltas[index] = Vector2.ZERO
		var unit_id: int = unit.entity_id
		ids[index] = unit_id
		if unit_id < previous_id:
			ids_ascending = false
		previous_id = unit_id
		var cell_x: int = floori(packed_position.x / cell_size)
		var cell_z: int = floori(packed_position.y / cell_size)
		var key: int = (
			(cell_x + SPACING_GRID_KEY_OFFSET) * SPACING_GRID_KEY_STRIDE
			+ (cell_z + SPACING_GRID_KEY_OFFSET)
		)
		var bucket_variant: Variant = grid.get(key)
		var bucket: Array
		if bucket_variant is Array:
			bucket = bucket_variant as Array
		else:
			bucket = []
			grid[key] = bucket
		if bucket.is_empty():
			touched.append(key)
		bucket.append(index)
	for index: int in range(count):
		var unit_id: int = ids[index]
		var packed_position: Vector2 = positions[index]
		var radius: float = radii[index]
		var cell_x: int = floori(packed_position.x / cell_size)
		var cell_z: int = floori(packed_position.y / cell_size)
		var base_key: int = (
			(cell_x + SPACING_GRID_KEY_OFFSET) * SPACING_GRID_KEY_STRIDE
			+ (cell_z + SPACING_GRID_KEY_OFFSET)
		)
		for dz: int in range(-1, 2):
			var row_key: int = base_key + dz
			for dx: int in range(-1, 2):
				var other_bucket_variant: Variant = grid.get(
					row_key + dx * SPACING_GRID_KEY_STRIDE
				)
				if not (other_bucket_variant is Array):
					continue
				var other_bucket: Array = other_bucket_variant as Array
				for raw_index: Variant in other_bucket:
					var other_index: int = int(raw_index)
					var other_id: int = ids[other_index]
					if other_id <= unit_id:
						continue
					var other_position: Vector2 = positions[other_index]
					var delta_x: float = other_position.x - packed_position.x
					var delta_z: float = other_position.y - packed_position.y
					var distance_sq: float = delta_x * delta_x + delta_z * delta_z
					var min_dist: float = (
						radius + radii[other_index] + UnitSpacingRules.SEPARATION_GAP
					)
					if distance_sq >= min_dist * min_dist:
						continue
					var distance: float = sqrt(distance_sq)
					var direction: Vector2
					if distance <= 0.0001:
						direction = UnitSpacingRules.fallback_direction(unit_id, other_id)
						distance = 0.0
					else:
						direction = Vector2(delta_x / distance, delta_z / distance)
					var overlap: float = min_dist - distance
					var push: Vector2 = direction * (overlap * 0.5)
					deltas[index] = deltas[index] - push
					deltas[other_index] = deltas[other_index] + push
	var dirty_indices: Array[int] = _spacing_dirty_indices
	dirty_indices.clear()
	for index: int in range(count):
		if deltas[index].length_squared() > 0.0000001:
			dirty_indices.append(index)
	if not dirty_indices.is_empty():
		if not ids_ascending:
			# Defensive fallback: maintained lists are already entity-id ordered.
			for sort_index: int in range(1, dirty_indices.size()):
				var current_index: int = dirty_indices[sort_index]
				var current_id: int = ids[current_index]
				var cursor: int = sort_index - 1
				while cursor >= 0 and ids[dirty_indices[cursor]] > current_id:
					dirty_indices[cursor + 1] = dirty_indices[cursor]
					cursor -= 1
				dirty_indices[cursor + 1] = current_index
		for index: int in dirty_indices:
			var unit: SkirmishUnitEntity = list[index]
			if not is_instance_valid(unit) or not unit.is_alive():
				continue
			_apply_spacing_push(unit, deltas[index], domain)
	for key: int in touched:
		(grid[key] as Array).clear()
	touched.clear()


func _apply_spacing_push(unit: SkirmishUnitEntity, delta: Vector2, domain: StringName) -> void:
	var base := Vector2(unit.global_position.x, unit.global_position.z)
	var full_candidate: Vector2 = base + delta
	for candidate_index: int in range(3):
		var raw: Vector2 = Vector2.ZERO
		if candidate_index == 0:
			raw = full_candidate
		elif candidate_index == 1:
			raw = base + Vector2(delta.x, 0.0)
		else:
			raw = base + Vector2(0.0, delta.y)
		var candidate: Vector2 = _clamp_xz_to_bounds(raw, MOVE_BOUNDS_INSET)
		if candidate.distance_squared_to(base) <= 0.0000001:
			continue
		if is_position_blocked_for_unit(candidate.x, candidate.y, UNIT_BODY_RADIUS, domain):
			continue
		unit.global_position = Vector3(candidate.x, unit.global_position.y, candidate.y)
		# Spacing nudges dozens of packed soldiers every tick. Re-sampling
		# terrain height only after 0.3 m of drift keeps grounding accurate
		# while avoiding a per-push terrain formula evaluation.
		if unit.ground_anchor_drift_sq(candidate.x, candidate.y) >= 0.09:
			snap_unit_to_ground(unit)
		return


## Validates running auto-attacks (drop + return when the target died, became
## hidden or left the leash), then lets idle combat units acquire the nearest
## visible hostile unit inside their own vision range.
func _auto_owner_visibility_cache(owner_id: int) -> Dictionary:
	var cache: Dictionary = _auto_attack_visibility_caches.get(owner_id, {}) as Dictionary
	if not _auto_attack_visibility_caches.has(owner_id):
		_auto_attack_visibility_caches[owner_id] = cache
	return cache


func _tick_auto_attack(units: Array[SkirmishUnitEntity]) -> void:
	var fog_enabled: bool = is_fog_enabled()
	var has_conversion: bool = _conversion_service != null
	for raw_cache: Variant in _auto_attack_visibility_caches.values():
		(raw_cache as Dictionary).clear()
	# Validate running auto-attacks (drop + return when target died, hid or
	# left the leash) using typed state records instead of per-tick dictionaries.
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit):
			continue
		if not unit.is_alive():
			_clear_auto_attack(unit.entity_id)
			continue
		var record: AutoAttackRecord = _auto_attack_state.get(unit.entity_id, null) as AutoAttackRecord
		if record == null:
			continue
		if has_conversion and _conversion_service.is_channeling(unit.entity_id):
			continue
		var target_id: int = record.target_id
		var target: SkirmishUnitEntity = get_unit_by_id(target_id)
		var still_valid: bool = (
			target != null and target.is_alive()
			and _is_enemy_attack_target(target, unit.owner_player_id)
			and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK
			and unit.get_task_target_id() == target_id
			and AutoAttackRules.is_within_leash(record.anchor, target.global_position, record.vision_range)
		)
		if still_valid and fog_enabled:
			var owner_id: int = unit.owner_player_id
			var owner_cache: Dictionary = _auto_owner_visibility_cache(owner_id)
			still_valid = _auto_visibility_cached(owner_id, target, owner_cache)
		if still_valid:
			continue
		_clear_auto_attack(unit.entity_id)
		if AutoAttackRules.should_return_to_anchor(record.anchor, unit.global_position):
			request_move(unit.owner_player_id, [unit.entity_id] as Array[int], record.anchor)
		else:
			unit.order_stop()
	# Collect eligible idle units once; most combat ticks have none and skip
	# the owner-level candidate build entirely.
	var idle_units: Array[SkirmishUnitEntity] = _auto_idle_buffer
	idle_units.clear()
	var acquisition_positions: Dictionary = {}
	var acquisition_max_vision: Dictionary = {}
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		if _auto_attack_state.has(unit.entity_id):
			continue
		if unit.get_task() != SkirmishUnitEntity.TASK_IDLE:
			continue
		var channeling: bool = has_conversion and _conversion_service.is_channeling(unit.entity_id)
		if not AutoAttackRules.can_auto_attack(unit, unit.is_worker(), channeling):
			continue
		var vision: float = unit.get_vision_range()
		if vision <= 0.0:
			continue
		idle_units.append(unit)
		var owner_id: int = unit.owner_player_id
		var positions: Array[Vector2]
		if acquisition_positions.has(owner_id):
			positions = acquisition_positions[owner_id] as Array[Vector2]
		else:
			positions = [] as Array[Vector2]
			acquisition_positions[owner_id] = positions
		positions.append(Vector2(unit.global_position.x, unit.global_position.z))
		acquisition_max_vision[owner_id] = maxf(
			float(acquisition_max_vision.get(owner_id, 0.0)), vision
		)
	if idle_units.is_empty():
		return
	var hostile_cache: Dictionary = {}
	# Per-owner candidate entities avoid allocating one Dictionary per target
	# per owner per tick; selection mirrors AutoAttackRules.select_target.
	var candidates_by_owner: Dictionary = {}
	for unit: SkirmishUnitEntity in idle_units:
		var vision: float = unit.get_vision_range()
		var owner_id: int = unit.owner_player_id
		var candidates: Array[SkirmishUnitEntity]
		if candidates_by_owner.has(owner_id):
			candidates = candidates_by_owner[owner_id] as Array[SkirmishUnitEntity]
		else:
			candidates = [] as Array[SkirmishUnitEntity]
			var owner_cache: Dictionary = _auto_owner_visibility_cache(owner_id)
			var reach: float = float(acquisition_max_vision.get(owner_id, vision)) + 0.0001
			var reach_sq: float = reach * reach
			var owner_positions: Array[Vector2] = [] as Array[Vector2]
			var raw_owner_positions: Variant = acquisition_positions.get(owner_id)
			if raw_owner_positions is Array:
				owner_positions = raw_owner_positions as Array[Vector2]
			for other: SkirmishUnitEntity in units:
				var other_owner: int = other.owner_player_id
				if other_owner == 0 or other_owner == owner_id:
					continue
				if not _auto_is_hostile(owner_id, other_owner, hostile_cache):
					continue
				var other_pos: Vector3 = other.global_position
				var near: bool = false
				for position: Vector2 in owner_positions:
					var dx: float = other_pos.x - position.x
					var dz: float = other_pos.z - position.y
					if dx * dx + dz * dz <= reach_sq:
						near = true
						break
				if not near:
					continue
				if fog_enabled and not _auto_visibility_cached(owner_id, other, owner_cache):
					continue
				candidates.append(other)
			candidates_by_owner[owner_id] = candidates
		var acquired_id: int = _auto_select_target(candidates, unit.global_position, vision)
		if acquired_id <= 0:
			continue
		var record := AutoAttackRecord.new()
		record.target_id = acquired_id
		record.anchor = unit.global_position
		record.vision_range = vision
		_auto_attack_state[unit.entity_id] = record
		unit.order_attack(acquired_id)


## Allocation-free equivalent of AutoAttackRules.select_target over the
## prefiltered, visible hostile unit list (same distance epsilon/tie rules).
func _auto_select_target(
	candidate_units: Array[SkirmishUnitEntity], from: Vector3, vision_range: float
) -> int:
	if not from.is_finite() or not is_finite(vision_range) or vision_range <= 0.0:
		return 0
	var best_id: int = 0
	var best_distance: float = INF
	var max_distance: float = vision_range + AutoAttackRules.DISTANCE_EPSILON
	var max_distance_sq: float = max_distance * max_distance + 0.000001
	for other: SkirmishUnitEntity in candidate_units:
		if not is_instance_valid(other) or not other.is_alive():
			continue
		var entity_id: int = other.entity_id
		if entity_id <= 0:
			continue
		var other_position: Vector3 = other.global_position
		if not other_position.is_finite():
			continue
		var dx: float = from.x - other_position.x
		var dz: float = from.z - other_position.z
		var distance_sq: float = dx * dx + dz * dz
		if distance_sq > max_distance_sq:
			continue
		var distance: float = sqrt(distance_sq)
		if distance > max_distance:
			continue
		if best_id == 0 or distance < best_distance - AutoAttackRules.DISTANCE_EPSILON:
			best_id = entity_id
			best_distance = distance
		elif (
			absf(distance - best_distance) <= AutoAttackRules.DISTANCE_EPSILON
			and entity_id < best_id
		):
			best_id = entity_id
	return best_id


## Cached per-(owner, target) visibility check for one auto-attack tick.
## Targets here are always hostile units, so position visibility is exactly
## equivalent to is_entity_visible_to (own/allied shortcuts never apply).
func _auto_visibility_cached(owner_id: int, target: SkirmishUnitEntity, owner_cache: Dictionary) -> bool:
	var target_id: int = target.entity_id
	if owner_cache.has(target_id):
		return bool(owner_cache[target_id])
	var visible: bool = is_position_visible_to(owner_id, target.global_position)
	owner_cache[target_id] = visible
	return visible


## Per-tick hostile-owner lookup cache for auto-attack candidate filtering.
func _auto_is_hostile(owner_id: int, other_owner: int, hostile_cache: Dictionary) -> bool:
	if hostile_cache.has(owner_id):
		return (hostile_cache[owner_id] as Dictionary).has(other_owner)
	var hostile_set: Dictionary = {}
	for hostile_id: int in get_hostile_player_ids(owner_id):
		hostile_set[hostile_id] = true
	hostile_cache[owner_id] = hostile_set
	return hostile_set.has(other_owner)


func _tick_move_task(unit: SkirmishUnitEntity, delta: float) -> void:
	var task_delta: float = _get_formation_task_delta(unit, delta)
	var has_via: bool = unit.has_move_via()
	var goal: Vector3 = unit.peek_move_via() if has_via else unit.get_move_target()
	var before_x: float = unit.global_position.x
	var before_z: float = unit.global_position.z
	var arrived: bool = unit.advance_towards(goal, ARRIVAL_DISTANCE, task_delta)
	_snap_unit_if_moved(unit, before_x, before_z)
	if has_via:
		if arrived:
			unit.pop_move_via()
			_move_stall_time.erase(unit.entity_id)
		elif _update_move_stall(unit, goal, task_delta):
			return
		return
	if arrived:
		_move_stall_time.erase(unit.entity_id)
		if unit.is_carrying_sheep():
			_drop_carried_sheep(unit)
		unit.order_stop()
		return
	_update_move_stall(unit, goal, task_delta)


## Formation move-speed scaling for ordered military movement/chase tasks.
## Workers stay unscaled so gather/build/deliver/repair/plant timings never
## change with formation preference.
func _get_formation_task_delta(unit: SkirmishUnitEntity, delta: float) -> float:
	if unit == null or unit.is_worker():
		return delta
	return FormationEffectsRules.apply_move_speed_multiplier(
		delta, _unit_formation_for(unit)
	)


## Formation-adjusted attack range for one unit. Building attack ranges stay
## unscaled in [_tick_towers].
func _get_unit_effective_attack_range(unit: SkirmishUnitEntity) -> float:
	if unit == null or not is_instance_valid(unit):
		return 0.0
	return FormationEffectsRules.apply_range_multiplier(
		unit.get_attack_range(), _unit_formation_for(unit)
	)


## Direct unit-object formation lookup avoiding the entity-id dictionary lookup
## of the public [method get_unit_formation] in hot per-unit ticks.
func _unit_formation_for(unit: SkirmishUnitEntity) -> StringName:
	if unit == null or not is_instance_valid(unit):
		return FormationRules.DEFAULT_FORMATION
	var raw: Variant = _unit_formations.get(unit.entity_id)
	if raw is StringName:
		return FormationRules.normalize(raw as StringName)
	if unit.definition != null:
		return FormationRules.get_preferred_formation(unit.definition)
	return FormationRules.DEFAULT_FORMATION


func _snap_unit_if_moved(unit: SkirmishUnitEntity, before_x: float, before_z: float) -> void:
	var pos: Vector3 = unit.global_position
	if pos.x != before_x or pos.z != before_z:
		snap_unit_to_ground(unit)


## Blocked-progress bookkeeping for TASK_MOVE: waits a short grace period,
## requests one deterministic replan, then settles the order at the blocker
## edge after a longer stall so units never spin in place forever.
func _update_move_stall(unit: SkirmishUnitEntity, goal: Vector3, delta: float) -> bool:
	if not unit.was_step_blocked():
		_move_stall_time.erase(unit.entity_id)
		return false
	var pos2 := Vector2(unit.global_position.x, unit.global_position.z)
	var record: Dictionary = _move_stall_time.get(unit.entity_id, {}) as Dictionary
	var stall_time: float = float(record.get("time", 0.0))
	var recorded_target: Variant = record.get("target")
	var same_goal: bool = (
		recorded_target is Vector3 and (recorded_target as Vector3).distance_to(goal) <= 0.3
	)
	var anchor: Vector2 = pos2
	var replanned: bool = bool(record.get("replanned", false))
	if same_goal:
		var raw_anchor: Variant = record.get("anchor")
		if raw_anchor is Vector2:
			anchor = raw_anchor as Vector2
		if pos2.distance_to(anchor) >= MOVE_STALL_PROGRESS_DISTANCE:
			stall_time = 0.0
			anchor = pos2
		else:
			stall_time += maxf(delta, 0.0)
	else:
		stall_time = 0.0
		replanned = false
		anchor = pos2
	if stall_time >= MOVE_STALL_REPATH_SECONDS and not replanned:
		replanned = true
		if _replan_unit_route(unit):
			_move_stall_time[unit.entity_id] = {
				"target": unit.get_move_target(), "time": 0.0,
				"anchor": pos2, "replanned": true,
			}
			return false
	if stall_time >= MOVE_STALL_STOP_SECONDS:
		_move_stall_time.erase(unit.entity_id)
		_attack_route_targets.erase(unit.entity_id)
		if unit.is_carrying_sheep():
			_drop_carried_sheep(unit)
		unit.order_stop()
		return true
	_move_stall_time[unit.entity_id] = {
		"target": goal, "time": stall_time, "anchor": anchor, "replanned": replanned,
	}
	return false


## Replans one follow-up route from the unit's current position to its stored
## move target. Returns true when a new order was written.
func _replan_unit_route(unit: SkirmishUnitEntity) -> bool:
	var domain: StringName = &"land"
	if unit.definition != null:
		domain = unit.definition.movement_domain
	var target: Vector3 = unit.get_move_target()
	var radius: float = UNIT_BODY_RADIUS
	var from2 := Vector2(unit.global_position.x, unit.global_position.z)
	var resolved: Vector3 = resolve_reachable_destination(
		from2, Vector2(target.x, target.z), radius, domain
	)
	var route: Dictionary = _find_unit_route(
		from2, Vector2(resolved.x, resolved.z), radius, domain
	)
	var final_target: Vector3 = _route_target_vector(route, resolved)
	final_target.y = (
		get_water_level() if domain == &"naval"
		else _ground_height_at(final_target.x, final_target.z)
	)
	var raw_waypoints: Variant = route.get("waypoints", null)
	var typed: Array[Vector3] = []
	if raw_waypoints is Array:
		for point: Variant in (raw_waypoints as Array):
			typed.append(point as Vector3)
	if typed.is_empty() and final_target.distance_to(target) <= 0.25:
		return false
	unit.order_move(final_target)
	if not typed.is_empty():
		unit.set_move_via(typed)
	return true


func _route_target_vector(route: Dictionary, fallback: Vector3) -> Vector3:
	var raw_target: Variant = route.get("target", fallback)
	if raw_target is Vector3:
		return raw_target as Vector3
	return fallback


func _tick_attack_task(unit: SkirmishUnitEntity, delta: float) -> void:
	if _conversion_service != null and _conversion_service.is_channeling(unit.entity_id):
		return
	if _combat_resolver.is_morale_enabled() and not _combat_resolver.can_unit_act(unit.entity_id):
		unit.order_stop()
		return
	var target: Node3D = get_entity_by_id(unit.get_task_target_id())
	if not _is_enemy_attack_target(target, unit.owner_player_id):
		_blocked_attack_time.erase(unit.entity_id)
		_attack_route_targets.erase(unit.entity_id)
		unit.order_stop()
		return
	if unit.definition == null or unit.get_attack_damage() <= 0.0:
		_blocked_attack_time.erase(unit.entity_id)
		_attack_route_targets.erase(unit.entity_id)
		unit.order_stop()
		return
	if _attack_blocked_by_siege_requirement(unit.definition, target):
		# Target upgraded into a stone+ wall/gate (or the order was forced):
		# non-siege attackers drop the order instead of chipping it forever.
		_blocked_attack_time.erase(unit.entity_id)
		_attack_route_targets.erase(unit.entity_id)
		unit.order_stop()
		_emit_feedback(unit.owner_player_id, SIEGE_REQUIRED_MESSAGE, true)
		return
	var formation: StringName = _unit_formation_for(unit)
	var task_delta: float = delta
	if not unit.is_worker():
		task_delta = FormationEffectsRules.apply_move_speed_multiplier(delta, formation)
	var reach: float = (
		FormationEffectsRules.apply_range_multiplier(unit.get_attack_range(), formation)
		+ _get_target_body_radius(target)
	)
	var target_pos: Vector3 = target.global_position
	var before_pos: Vector3 = unit.global_position
	var planar: float = _planar_distance_xz(before_pos, target_pos)
	var arrived: bool = false
	if planar <= reach:
		if _attack_route_targets.has(unit.entity_id) or unit.has_move_via():
			_clear_attack_route(unit)
		arrived = unit.advance_towards(target_pos, reach, task_delta)
	elif _enemy_wall_blocks_attack_line(unit, target):
		# Keep the classic "blocked attacker turns on the enemy wall" rule.
		if _attack_route_targets.has(unit.entity_id) or unit.has_move_via():
			_clear_attack_route(unit)
		arrived = unit.advance_towards(target_pos, reach, task_delta)
	else:
		_ensure_attack_route(unit, target, reach)
		if unit.has_move_via():
			var waypoint: Vector3 = unit.peek_move_via()
			if unit.advance_towards(waypoint, ARRIVAL_DISTANCE, task_delta):
				unit.pop_move_via()
			if _planar_distance_xz(unit.global_position, target_pos) <= reach:
				_clear_attack_route(unit)
				arrived = unit.advance_towards(target_pos, reach, task_delta)
		else:
			arrived = unit.advance_towards(target_pos, reach, task_delta)
	_snap_unit_if_moved(unit, before_pos.x, before_pos.z)
	# Units blocked by walls for long enough turn on the nearest enemy wall.
	if unit.was_step_blocked():
		var blocked_time: float = float(_blocked_attack_time.get(unit.entity_id, 0.0)) + task_delta
		_blocked_attack_time[unit.entity_id] = blocked_time
		if blocked_time > BLOCKED_ATTACK_SWITCH_SECONDS:
			var wall: BuildingEntity = _find_blocking_enemy_wall(unit, BLOCKED_ATTACK_WALL_SEARCH_RADIUS)
			if wall != null and wall.entity_id != target.entity_id:
				_blocked_attack_time[unit.entity_id] = 0.0
				_clear_attack_route(unit)
				unit.order_attack(wall.entity_id)
				return
	else:
		_blocked_attack_time[unit.entity_id] = 0.0
	if not arrived:
		return
	if unit.is_attack_ready():
		unit.start_attack_cooldown()
		_apply_damage_to_entity(target, unit.get_attack_damage(), unit)


func _clear_attack_route(unit: SkirmishUnitEntity) -> void:
	_attack_route_targets.erase(unit.entity_id)
	if unit.has_move_via():
		unit.set_move_via([] as Array[Vector3])


## Plans (and throttles) a deterministic route toward the target approach
## point so attackers walk around natural obstacles / buildings instead of
## pushing against them forever. Enemy walls keep the auto-switch behavior.
func _ensure_attack_route(unit: SkirmishUnitEntity, target: Node3D, reach: float) -> void:
	var target_pos: Vector3 = target.global_position
	var state: Dictionary = _attack_route_targets.get(unit.entity_id, {}) as Dictionary
	var same_target: bool = (
		int(state.get("target_id", 0)) == target.entity_id
		and int(state.get("version", -1)) == _route_blocker_version
	)
	var last_pos: Variant = state.get("target_pos")
	if (
		same_target and last_pos is Vector3
		and (last_pos as Vector3).distance_to(target_pos) > 0.7
	):
		same_target = false
	if same_target and unit.has_move_via():
		return
	if same_target and _world_sim_time < float(state.get("next_plan_time", 0.0)):
		return
	var from2 := Vector2(unit.global_position.x, unit.global_position.z)
	var approach: Vector2 = _attack_approach_point(unit, target, reach)
	# Ships chase on the naval route graph; land-routing a ship target would
	# resolve to the nearest shore and strand the attacker away from the fight.
	var domain: StringName = &"naval" if unit.is_naval() else &"land"
	var resolved: Vector3 = resolve_reachable_destination(
		from2, approach, UNIT_BODY_RADIUS, domain
	)
	var route: Dictionary = _find_unit_route(
		from2, Vector2(resolved.x, resolved.z), UNIT_BODY_RADIUS, domain
	)
	var raw_waypoints: Variant = route.get("waypoints", null)
	var typed: Array[Vector3] = []
	if raw_waypoints is Array:
		for point: Variant in (raw_waypoints as Array):
			typed.append(point as Vector3)
	if not typed.is_empty():
		unit.set_move_via(typed)
	_attack_route_targets[unit.entity_id] = {
		"target_id": target.entity_id,
		"version": _route_blocker_version,
		"target_pos": target_pos,
		"next_plan_time": _world_sim_time + 0.4,
	}


## Reachable point outside a blocking target's footprint on the side facing
## [param unit] (keeps interaction reach working for buildings/walls).
func _attack_approach_point(unit: SkirmishUnitEntity, target: Node3D, reach: float) -> Vector2:
	var center := Vector2(target.global_position.x, target.global_position.z)
	if not (target is BuildingEntity):
		return center
	var building: BuildingEntity = target as BuildingEntity
	var from2 := Vector2(unit.global_position.x, unit.global_position.z)
	var obb: Dictionary = get_building_obb(building)
	var stand_off: float = UNIT_BODY_RADIUS + 0.2
	if FootprintCollision.point_in_obb(obb, from2, 0.0):
		return FootprintCollision.push_point_out(obb, from2, stand_off)
	# Closest point on the rotated/axis-aligned footprint, then step outward
	# away from the building so the approach hugs the true square OBB edge.
	var closest: Vector2 = FootprintCollision.closest_point(obb, from2)
	var away: Vector2 = from2 - closest
	if away.length_squared() <= 0.0001:
		away = from2 - center
		if away.length_squared() <= 0.0001:
			away = Vector2.RIGHT
	var candidate: Vector2 = closest + away.normalized() * stand_off
	# Keep the stand-off inside interaction reach when the unit has one.
	var blocking_radius: float = maxf(building.get_footprint_half_extents().x, building.get_footprint_half_extents().y)
	var max_offset: float = maxf(reach - 0.1, blocking_radius + 0.05)
	if candidate.distance_to(center) > max_offset:
		var dir_out: Vector2 = candidate - center
		if dir_out.length_squared() <= 0.0001:
			dir_out = away
		candidate = center + dir_out.normalized() * max_offset
	return candidate


## True when an alive enemy movement-blocking wall/building lies across the
## straight segment from [param unit] to [param target] (excluding the target).
func _enemy_wall_blocks_attack_line(unit: SkirmishUnitEntity, target: Node3D) -> bool:
	var from2 := Vector2(unit.global_position.x, unit.global_position.z)
	var to2 := Vector2(target.global_position.x, target.global_position.z)
	if from2.distance_squared_to(to2) <= 0.0001:
		return false
	var target_building_id: int = -1
	if target is BuildingEntity:
		target_building_id = (target as BuildingEntity).entity_id
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building) or building.entity_id == target_building_id:
			continue
		if not building.is_alive() or not building.is_constructed():
			continue
		if not is_hostile(unit.owner_player_id, building.owner_player_id):
			continue
		if building.definition == null or not building.definition.blocks_movement:
			continue
		if not SiegeRules.blocks_movement(
			building.definition, building.get_health(), building.get_max_health()
		):
			continue
		if FootprintCollision.segment_intersects(get_building_obb(building), from2, to2, UNIT_BODY_RADIUS):
			return true
	return false


func _segment_hits_aabb(
	from2: Vector2, to2: Vector2,
	min_x: float, max_x: float, min_z: float, max_z: float
) -> bool:
	var delta: Vector2 = to2 - from2
	var t_min: float = 0.0
	var t_max: float = 1.0
	if absf(delta.x) <= 0.00001:
		if from2.x < min_x or from2.x > max_x:
			return false
	else:
		var tx1: float = (min_x - from2.x) / delta.x
		var tx2: float = (max_x - from2.x) / delta.x
		t_min = maxf(t_min, minf(tx1, tx2))
		t_max = minf(t_max, maxf(tx1, tx2))
		if t_min > t_max:
			return false
	if absf(delta.y) <= 0.00001:
		if from2.y < min_z or from2.y > max_z:
			return false
	else:
		var tz1: float = (min_z - from2.y) / delta.y
		var tz2: float = (max_z - from2.y) / delta.y
		t_min = maxf(t_min, minf(tz1, tz2))
		t_max = minf(t_max, maxf(tz1, tz2))
		if t_min > t_max:
			return false
	if t_max < 0.0 or t_min > 1.0:
		return false
	return t_min > 0.02 or t_max > 0.05


## Nearest alive, completed enemy wall (blocks_movement) within [param max_distance].
func _find_blocking_enemy_wall(unit: SkirmishUnitEntity, max_distance: float) -> BuildingEntity:
	var best: BuildingEntity = null
	var best_distance: float = max_distance + 0.0001
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building):
			continue
		if not building.is_alive() or not building.is_constructed():
			continue
		if not is_hostile(unit.owner_player_id, building.owner_player_id):
			continue
		if building.definition == null:
			continue
		if not SiegeRules.blocks_movement(building.definition, building.get_health(), building.get_max_health()):
			continue
		# Non-siege units cannot hurt stone+ walls/gates, so never auto-switch.
		if (
			SiegeRules.requires_siege_attacker(building.definition)
			and (unit.definition == null or not SiegeRules.is_siege_attacker(unit.definition))
		):
			continue
		var distance: float = _planar_distance_xz(unit.global_position, building.global_position)
		if distance <= best_distance:
			best_distance = distance
			best = building
	return best


## Applies combat damage through DamageMatrix × CounterRules (+ SiegeRules for
## fortified/wall targets). Emits [signal combat_hit_resolved] with the full
## breakdown, wall-breach feedback and optional morale shocks.
func _apply_damage_to_entity(target: Node3D, amount: float, source: Node3D = null) -> void:
	if target == null or not is_instance_valid(target) or not is_finite(amount) or amount <= 0.0:
		return
	if target is BuildingEntity:
		var defending_building: BuildingEntity = target as BuildingEntity
		if defending_building.definition != null and SiegeRules.requires_siege_attacker(defending_building.definition):
			var incoming_def: Variant = null
			if source is SkirmishUnitEntity:
				incoming_def = (source as SkirmishUnitEntity).definition
			elif source is BuildingEntity:
				incoming_def = (source as BuildingEntity).definition
			if not SiegeRules.is_siege_attacker(incoming_def):
				if source is SkirmishUnitEntity:
					_emit_feedback((source as SkirmishUnitEntity).owner_player_id, SIEGE_REQUIRED_MESSAGE, true)
				return
	var attacker_def: Variant = null
	var attacker_id: int = 0
	var attacker_owner: int = 0
	if source is SkirmishUnitEntity:
		var attacker_unit: SkirmishUnitEntity = source as SkirmishUnitEntity
		attacker_def = attacker_unit.definition
		attacker_id = attacker_unit.entity_id
		attacker_owner = attacker_unit.owner_player_id
	elif source is BuildingEntity:
		var attacker_building: BuildingEntity = source as BuildingEntity
		attacker_def = attacker_building.definition
		attacker_id = attacker_building.entity_id
		attacker_owner = attacker_building.owner_player_id
	var final_amount: float = amount
	if source is SkirmishUnitEntity:
		# Formation damage modifier scales outgoing unit damage once per hit.
		final_amount = FormationEffectsRules.apply_damage_multiplier(
			final_amount, get_unit_formation(attacker_id)
		)
	if source is SkirmishUnitEntity and attacker_def is UnitDefinition:
		# Nation melee/ranged damage multipliers scale outgoing unit damage.
		final_amount *= get_nation_unit_damage_multiplier(attacker_owner, attacker_def as UnitDefinition)
	if target is SkirmishUnitEntity and source is SkirmishUnitEntity:
		var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
		var source_unit: SkirmishUnitEntity = source as SkirmishUnitEntity
		if (
			target_unit.definition != null and target_unit.definition.is_naval()
			and source_unit.definition != null
			and source_unit.definition.damage_multiplier_vs_naval > 1.0
		):
			final_amount *= source_unit.definition.damage_multiplier_vs_naval
	if source is SkirmishUnitEntity and attacker_owner > 0:
		final_amount *= _get_hero_command_aura_damage_multiplier(
			attacker_owner, source as SkirmishUnitEntity
		)
	var target_def: Variant = null
	var target_id: int = 0
	var target_kind: StringName = &"entity"
	if target is SkirmishUnitEntity:
		var typed_target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
		target_def = typed_target_unit.definition
		target_id = typed_target_unit.entity_id
		target_kind = &"unit"
	elif target is BuildingEntity:
		var typed_target_building: BuildingEntity = target as BuildingEntity
		target_def = typed_target_building.definition
		target_id = typed_target_building.entity_id
		target_kind = &"building"
	elif target is ResourceNodeEntity:
		target_id = (target as ResourceNodeEntity).entity_id
		target_kind = &"animal"
	var context: Dictionary = {"attacker_id": attacker_id, "target_id": target_id}
	if _combat_resolver.is_morale_enabled() and attacker_id > 0 and attacker_def is UnitDefinition:
		var morale_multiplier: float = _combat_resolver.get_damage_multiplier(attacker_id)
		if is_finite(morale_multiplier) and morale_multiplier > 0.0 and not is_equal_approx(morale_multiplier, 1.0):
			context["bonus_multiplier"] = morale_multiplier
	var resolution: Dictionary = _combat_resolver.resolve_damage(attacker_def, target_def, final_amount, context)
	var applied_amount: float = float(resolution.get("damage", 0.0))
	if target is SkirmishUnitEntity:
		var target_unit_for_armor: SkirmishUnitEntity = target as SkirmishUnitEntity
		if _hero_rpg_service != null and _hero_rpg_service.has_player(target_unit_for_armor.owner_player_id):
			applied_amount = HeroRpgRules.apply_relic_armor(
				applied_amount,
				_hero_rpg_service.get_relic_bonus(target_unit_for_armor.owner_player_id, "armor_multiplier")
			)
		if target_unit_for_armor.get_hero_armor_bonus() > 0.0:
			applied_amount = HeroRpgRules.apply_hero_armor_bonus(
				applied_amount, target_unit_for_armor.get_hero_armor_bonus()
			)
		if target_unit_for_armor.has_method("get_mount_damage_taken_multiplier"):
			var mount_vulnerability: float = float(
				target_unit_for_armor.call("get_mount_damage_taken_multiplier")
			)
			if is_finite(mount_vulnerability) and mount_vulnerability > 0.0:
				applied_amount *= mount_vulnerability
		# Formation armor modifier scales incoming unit damage (< 1.0 reduces it).
		applied_amount = FormationEffectsRules.apply_armor_multiplier(
			applied_amount, get_unit_formation(target_unit_for_armor.entity_id)
		)
	if applied_amount <= 0.0 or not is_finite(applied_amount):
		return
	if target is ResourceNodeEntity:
		# Living game animals take combat damage; the killing hit turns them
		# into a harvestable carcass and stops their attackers.
		var animal: ResourceNodeEntity = target as ResourceNodeEntity
		if source is Node3D and animal.is_live_animal():
			animal.note_threat((source as Node3D).global_position, attacker_id)
		var killed: bool = animal.apply_damage(applied_amount)
		_emit_combat_hit(resolution, applied_amount, attacker_def, target_def, attacker_id, target_id, target_kind, 0, not killed)
		if killed:
			var killer_player_id: int = 0
			if source is SkirmishUnitEntity:
				killer_player_id = (source as SkirmishUnitEntity).owner_player_id
			handle_game_killed(animal, true, killer_player_id)
		return
	var state: UnitState = target.call("get_state") as UnitState
	if state == null:
		return
	var target_owner: int = int(target.get("owner_player_id"))
	var health_before: float = state.get_current_health()
	var max_health: float = state.get_max_health()
	if _combat_resolver.is_morale_enabled():
		if attacker_id > 0:
			_combat_resolver.mark_in_combat(attacker_id)
		if target_kind == &"unit":
			_combat_resolver.mark_in_combat(target_id)
	var target_was_alive: bool = state.is_alive()
	state.apply_damage(applied_amount)
	var still_alive: bool = state.is_alive()
	var health_after: float = state.get_current_health() if still_alive else 0.0
	var hostile_hit: bool = (
		attacker_owner > 0 and target_owner > 0 and attacker_owner != target_owner
		and is_hostile(attacker_owner, target_owner)
	)
	if hostile_hit and source is SkirmishUnitEntity:
		_apply_hero_lifesteal(source as SkirmishUnitEntity, applied_amount)
	if hostile_hit and target_was_alive and not still_alive:
		_award_hero_kill_xp(attacker_owner, target_owner, target_kind)
	_emit_combat_hit(resolution, applied_amount, attacker_def, target_def, attacker_id, target_id, target_kind, target_owner, still_alive)
	if hostile_hit and target_kind == &"building" and still_alive:
		_note_garrison_host_damage(target_id, _world_sim_time)
	if hostile_hit and target_owner > 0 and (target_kind == &"unit" or target_kind == &"building"):
		_maybe_emit_under_attack_alert(target_owner, target_id, target.global_position, target_kind)
	if target_kind == &"building":
		_update_wall_breach_state(target as BuildingEntity, attacker_def)
	if (
		_combat_resolver.is_morale_enabled() and target_kind == &"unit"
		and still_alive and health_before > health_after
	):
		var shock: float = _combat_resolver.compute_damage_shock(health_before, health_after, max_health)
		if not is_zero_approx(shock):
			_apply_morale_delta_and_emit(target_id, shock, &"damage")


func _emit_combat_hit(
	resolution: Dictionary,
	applied_damage: float,
	attacker_def: Variant,
	target_def: Variant,
	attacker_id: int,
	target_id: int,
	target_kind: StringName,
	target_owner: int,
	target_alive: bool
) -> void:
	var payload: Dictionary = DamageMatrix.to_hit_payload(resolution)
	payload["attacker_id"] = attacker_id
	payload["target_id"] = target_id
	payload["damage"] = applied_damage
	payload["raw_damage"] = float(resolution.get("raw_damage", 0.0))
	payload["total_multiplier"] = float(resolution.get("total_multiplier", 1.0))
	payload["bonus_multiplier"] = float(resolution.get("bonus_multiplier", 1.0))
	payload["wall_multiplier"] = float(resolution.get("wall_multiplier", 1.0))
	payload["siege_keyword"] = StringName(resolution.get("siege_keyword", &"none"))
	payload["target_kind"] = target_kind
	payload["target_owner_player_id"] = target_owner
	payload["target_alive"] = target_alive
	payload["attacker_def_id"] = CounterRules.get_definition_id(attacker_def)
	payload["target_def_id"] = CounterRules.get_definition_id(target_def)
	combat_hit_resolved.emit(payload)
	EventBus.publish(&"combat_hit", payload)


# --- Combat tactics helpers (P1-01) -----------------------------------------

## True when (x, z) lies inside any authored ford disc.
func is_ford_at(x: float, z: float) -> bool:
	return AmphibiousRules.is_ford_position(get_map_definition(), x, z)


func _is_unit_in_ford(unit: SkirmishUnitEntity) -> bool:
	if unit == null or unit.definition == null or unit.definition.is_naval():
		return false
	return is_ford_at(unit.global_position.x, unit.global_position.z)


## Owner's fallback rally point while routed (Town Center, else first building,
## else the player's spawn position).
func _get_retreat_point_for(player_id: int) -> Vector3:
	var fallback: BuildingEntity = null
	for building: BuildingEntity in get_buildings(player_id):
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building.global_position
		if fallback == null:
			fallback = building
	if fallback != null:
		return fallback.global_position
	if _map == null:
		return Vector3.INF
	return _spawn_position_for_player(player_id)


func _tick_routed_unit(unit: SkirmishUnitEntity, delta: float) -> void:
	var retreat: Vector3 = _get_retreat_point_for(unit.owner_player_id)
	if not is_finite(retreat.x) or not is_finite(retreat.z):
		unit.order_stop()
		return
	if _planar_distance_xz(unit.global_position, retreat) <= ARRIVAL_DISTANCE:
		unit.order_stop()
		return
	if unit.get_task() != SkirmishUnitEntity.TASK_MOVE or unit.get_move_target().distance_squared_to(retreat) > 0.01:
		unit.order_move(retreat)
	var speed: float = _combat_resolver.get_move_speed_multiplier(unit.entity_id)
	unit.advance_towards(retreat, ARRIVAL_DISTANCE, delta * speed)
	snap_unit_to_ground(unit)


func _on_unit_routed(unit_id: int) -> void:
	var unit: SkirmishUnitEntity = get_unit_by_id(unit_id)
	if unit == null or not unit.is_alive():
		return
	_clear_auto_attack(unit_id)
	unit.order_stop()


func _on_unit_recovered(unit_id: int) -> void:
	var unit: SkirmishUnitEntity = get_unit_by_id(unit_id)
	if unit == null or not unit.is_alive():
		return
	if unit.get_task() != SkirmishUnitEntity.TASK_MOVE:
		return
	var retreat: Vector3 = _get_retreat_point_for(unit.owner_player_id)
	if is_finite(retreat.x) and unit.get_move_target().distance_squared_to(retreat) <= 0.05:
		unit.order_stop()


func _tick_combat_morale(delta: float) -> void:
	if not _combat_resolver.is_morale_enabled():
		return
	var transitions: Array[Dictionary] = _combat_resolver.tick(delta)
	for transition: Dictionary in transitions:
		var changed: bool = bool(transition.get("changed", false))
		var routed: bool = bool(transition.get("became_routed", false))
		var recovered: bool = bool(transition.get("recovered", false))
		if not changed and not routed and not recovered:
			continue
		var unit_id: int = int(transition.get("unit_id", 0))
		var unit: SkirmishUnitEntity = get_unit_by_id(unit_id)
		transition["owner_player_id"] = unit.owner_player_id if unit != null else 0
		_emit_morale_transition(transition)


func _emit_morale_transition(transition: Dictionary) -> void:
	var payload: Dictionary = transition.duplicate()
	var unit_id: int = int(payload.get("unit_id", 0))
	payload["entity_id"] = unit_id
	payload["morale"] = float(payload.get("morale", MoraleRules.DEFAULT_MORALE))
	payload["state"] = payload.get("state", MoraleRules.STATE_STEADY)
	payload["recovered"] = bool(payload.get("recovered", false))
	unit_morale_changed.emit(payload)
	EventBus.publish(&"morale_changed", payload)
	if bool(payload.get("became_routed", false)) or bool(payload.get("recovered", false)):
		EventBus.publish(&"unit_routed", payload)
	if bool(payload.get("became_routed", false)):
		_on_unit_routed(unit_id)
	elif bool(payload.get("recovered", false)):
		_on_unit_recovered(unit_id)


func _apply_morale_delta_and_emit(unit_id: int, delta: float, reason: StringName) -> Dictionary:
	if not _combat_resolver.is_morale_enabled():
		return {"ok": false, "unit_id": unit_id, "reason": &"morale_disabled"}
	var transition: Dictionary = _combat_resolver.apply_morale_delta(unit_id, delta, reason)
	if not bool(transition.get("ok", false)):
		return transition
	var unit: SkirmishUnitEntity = get_unit_by_id(unit_id)
	transition["owner_player_id"] = unit.owner_player_id if unit != null else 0
	_emit_morale_transition(transition)
	return transition


## Applies the table-driven ally/leader loss shock to same-owner units within
## [constant SkirmishCombatResolver.MORALE_SHOCK_RADIUS] (morale enabled only).
func _apply_death_morale_shock(
	owner_player_id: int, world_position: Vector3, dead_entity_id: int, is_hero: bool
) -> void:
	if not _combat_resolver.is_morale_enabled():
		return
	var delta: float = MoraleRules.get_event_delta(&"leader_died" if is_hero else &"ally_died")
	if is_zero_approx(delta):
		return
	for ally: SkirmishUnitEntity in _unit_entities.duplicate():
		if not is_instance_valid(ally) or ally.entity_id == dead_entity_id or not ally.is_alive():
			continue
		if ally.owner_player_id != owner_player_id:
			continue
		if _planar_distance_xz(ally.global_position, world_position) > SkirmishCombatResolver.MORALE_SHOCK_RADIUS:
			continue
		_apply_morale_delta_and_emit(ally.entity_id, delta, &"death_shock")


## Announces and marks the intact -> breached wall transition once per segment.
func _update_wall_breach_state(building: BuildingEntity, attacker_def: Variant = null) -> void:
	if building == null or not is_instance_valid(building):
		return
	if _entities.get(building.entity_id) != building or not building.is_alive():
		return
	var definition: BuildingDefinition = building.definition
	if definition == null or not definition.blocks_movement:
		return
	if _wall_breach_states.has(building.entity_id):
		return
	var breach: Dictionary = SiegeRules.get_breach_state(definition, building.get_health(), building.get_max_health())
	if not bool(breach.get("is_breached", false)):
		return
	_wall_breach_states[building.entity_id] = true
	_invalidate_routes()
	building.set_meta(&"wall_breached", true)
	building.set_meta(&"wall_breach_visual", &"breached")
	if building.has_method("get_damage_visual"):
		var visual: Variant = building.call("get_damage_visual")
		if visual != null and visual.has_method("advance"):
			visual.call("advance", 0.0)
	var payload: Dictionary = breach.duplicate()
	payload["entity_id"] = building.entity_id
	payload["owner_player_id"] = building.owner_player_id
	payload["building_id"] = definition.building_id
	payload["position"] = building.global_position
	payload["health"] = building.get_health()
	payload["max_health"] = building.get_max_health()
	payload["siege_keyword"] = SiegeRules.get_siege_keyword(attacker_def)
	payload["attacker_def_id"] = CounterRules.get_definition_id(attacker_def)
	wall_breached.emit(payload)
	EventBus.publish(&"wall_breached", payload)
	_emit_feedback(building.owner_player_id, "%s breached!" % building.get_display_name(), true)
	for hostile_id: int in get_hostile_player_ids(building.owner_player_id):
		_emit_feedback(hostile_id, "Enemy %s breached!" % building.get_display_name(), false)


# --- Counter hints (P1-01, read-only for AI/UI) ----------------------------

## Resolves a definition, content id or entity id for [CounterRules] helpers.
func _resolve_counter_subject(subject: Variant) -> Variant:
	if subject is StringName or subject is String:
		var content_id: StringName = StringName(subject)
		var unit_definition: UnitDefinition = get_unit_definition(content_id)
		if unit_definition != null:
			return unit_definition
		var building_definition: BuildingDefinition = get_building_definition(content_id)
		if building_definition != null:
			return building_definition
		return subject
	if subject is int or subject is float:
		var entity: Node3D = get_entity_by_id(int(subject))
		if entity == null:
			return subject
		var entity_definition: Variant = entity.get("definition")
		return entity_definition if entity_definition != null else subject
	return subject


## Read-only counter advice for one attacker/target pair using [CounterRules].
## Accepts definition resources, content ids (`&"unit.archer"`) or entity ids.
func get_counter_hint(
	attacker_def: Variant, target_def: Variant, context: Dictionary = {}
) -> Dictionary:
	return CounterRules.get_counter_hint(
		_resolve_counter_subject(attacker_def),
		_resolve_counter_subject(target_def),
		context
	)


## Counter advice for two live world entities (ids default into the payload).
func get_counter_hint_for_entities(
	attacker_entity_id: int, target_entity_id: int, context: Dictionary = {}
) -> Dictionary:
	var attacker: Node3D = get_entity_by_id(attacker_entity_id)
	var target: Node3D = get_entity_by_id(target_entity_id)
	if attacker == null or target == null:
		return {
			"attacker_id": attacker_entity_id,
			"target_id": target_entity_id,
			"attacker_def_id": &"",
			"target_def_id": &"",
			"multiplier": 1.0,
			"matrix_multiplier": 1.0,
			"tag_multiplier": 1.0,
			"advantage": &"even",
			"matched_tags": [] as Array[StringName],
			"damage_type": DamageMatrix.DEFAULT_DAMAGE_TYPE,
			"armor_type": DamageMatrix.DEFAULT_ARMOR_TYPE,
			"text": "",
		}
	var typed_context: Dictionary = context.duplicate()
	if not typed_context.has("attacker_id"):
		typed_context["attacker_id"] = attacker_entity_id
	if not typed_context.has("target_id"):
		typed_context["target_id"] = target_entity_id
	return CounterRules.get_counter_hint(
		attacker.get("definition"), target.get("definition"), typed_context
	)


## Candidate attacker definitions ranked against [param target_def] by
## combined DamageMatrix × CounterRules multiplier (descending, id tie-break).
## Empty [param candidate_defs] ranks the whole unit registry deterministically.
func get_counter_hints_for_target(
	target_def: Variant, candidate_defs: Array = [], context: Dictionary = {}
) -> Array[Dictionary]:
	var resolved_target: Variant = _resolve_counter_subject(target_def)
	var candidates: Array = candidate_defs
	if candidates.is_empty():
		var registry_defs: Array[UnitDefinition] = []
		for raw_id: Variant in _unit_definitions.keys():
			var definition: UnitDefinition = _unit_definitions[raw_id] as UnitDefinition
			if definition != null:
				registry_defs.append(definition)
		registry_defs.sort_custom(func(a: UnitDefinition, b: UnitDefinition) -> bool:
			return String(CounterRules.get_definition_id(a)) < String(CounterRules.get_definition_id(b))
		)
		for definition: UnitDefinition in registry_defs:
			candidates.append(definition)
	return CounterRules.get_counter_units(resolved_target, candidates, context)


## Alias for AI/HUD callers asking for counter advice against a target type/id.
func get_counter_advice_for_target(
	target_type: Variant, candidate_defs: Array = [], context: Dictionary = {}
) -> Array[Dictionary]:
	return get_counter_hints_for_target(target_type, candidate_defs, context)


# --- Amphibious landings & transport (P1-01) --------------------------------

## Deterministic nearest navigable-water point (ship click on land / embark).
## Returns Vector3.INF when the map has no reachable naval water within range.
func find_nearest_naval_water_point(target: Vector3, max_radius: float = 64.0) -> Vector3:
	if not target.is_finite():
		return Vector3.INF
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Vector3.INF
	var center := Vector2(target.x, target.z)
	if bounds.has_point(center) and is_naval_water_position(center.x, center.y, SHIP_WATER_MARGIN):
		return Vector3(center.x, get_water_level(), center.y)
	var ring: float = 0.35
	while ring <= max_radius + 0.0001:
		var steps: int = maxi(16, int(ceil(TAU * ring / 0.8)))
		var best := Vector3.INF
		var best_dist: float = INF
		for step: int in range(steps):
			var angle: float = TAU * float(step) / float(steps)
			var candidate := center + Vector2(cos(angle), sin(angle)) * ring
			if not bounds.has_point(candidate):
				continue
			if not is_naval_water_position(candidate.x, candidate.y, SHIP_WATER_MARGIN):
				continue
			var dist: float = candidate.distance_squared_to(center)
			if best == Vector3.INF or dist < best_dist:
				best = Vector3(candidate.x, get_water_level(), candidate.y)
				best_dist = dist
		if best != Vector3.INF:
			return best
		ring += 0.45
	return Vector3.INF


## Nearest alive dock (any owner) whose interaction radius covers [param position].
func _find_landing_dock_near(position: Vector3) -> BuildingEntity:
	if not position.is_finite():
		return null
	var best: BuildingEntity = null
	var best_distance: float = AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS + 0.0001
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building) or not building.is_alive() or building.definition == null:
			continue
		if building.definition.building_id != &"building.dock":
			continue
		var distance: float = _planar_distance_xz(position, building.global_position)
		if distance < best_distance or (
			is_equal_approx(distance, best_distance) and best != null and building.entity_id < best.entity_id
		):
			best_distance = distance
			best = building
	return best


func _landing_override(context: Dictionary, key: String) -> Variant:
	if context.has(key):
		return context[key]
	var key_name: StringName = StringName(key)
	if context.has(key_name):
		return context[key_name]
	return null


## Validates a ship-to-shore/dock/ford landing through [AmphibiousRules].
## Rejects open water, blocked footprints, invalid docks and distant points.
func validate_ship_landing(
	ship_entity_id: int, target_position: Vector3, context: Dictionary = {}
) -> Dictionary:
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.definition == null or not ship.is_naval():
		return {
			"ok": false,
			"reason": &"invalid_ship",
			"kind": AmphibiousRules.KIND_NONE,
			"distance": 0.0,
			"max_distance": AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE,
			"ship_id": ship_entity_id,
			"position": target_position,
		}
	var landing_context: Dictionary = {}
	if target_position.is_finite():
		landing_context["target_is_water"] = is_water_position(target_position.x, target_position.z)
		landing_context["landing_blocked"] = (
			not get_bounds().has_point(Vector2(target_position.x, target_position.z))
			or is_position_blocked_by_wall(target_position.x, target_position.z, UNIT_BODY_RADIUS)
			or is_position_blocked_by_building(target_position.x, target_position.z, UNIT_BODY_RADIUS)
			or is_position_blocked_by_natural_obstacle(
				target_position.x, target_position.z, UNIT_BODY_RADIUS
			)
		)
		landing_context["is_ford"] = is_ford_at(target_position.x, target_position.z)
	else:
		landing_context["target_is_water"] = false
		landing_context["landing_blocked"] = true
		landing_context["is_ford"] = false
	var dock: BuildingEntity = _find_landing_dock_near(target_position)
	landing_context["near_dock"] = dock != null
	if dock != null:
		landing_context["dock_alive"] = dock.is_alive()
		landing_context["dock_constructed"] = dock.is_constructed()
		landing_context["dock_owned"] = dock.owner_player_id == ship.owner_player_id
		landing_context["max_distance"] = AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS
	else:
		landing_context["max_distance"] = AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE
	var override_keys: Array[String] = [
		"max_distance", "dock_radius", "near_dock", "dock_alive", "dock_constructed",
		"dock_owned", "is_ford", "target_is_water", "landing_blocked",
	]
	for key: String in override_keys:
		var override_value: Variant = _landing_override(context, key)
		if override_value != null:
			landing_context[key] = override_value
	var result: Dictionary = AmphibiousRules.validate_landing(
		ship.global_position, target_position, landing_context
	)
	result["ship_id"] = ship_entity_id
	result["position"] = target_position
	return result


## Picks the nearest valid shore, dock or ford landing point for [param ship_entity_id].
func get_ship_landing_target(ship_entity_id: int, context: Dictionary = {}) -> Dictionary:
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.definition == null or not ship.is_naval():
		return {
			"ok": false,
			"reason": &"invalid_ship",
			"kind": AmphibiousRules.KIND_NONE,
			"position": Vector3.ZERO,
			"distance": 0.0,
			"ship_id": ship_entity_id,
		}
	var resolved_context: Dictionary = context.duplicate()
	var raw_max: Variant = _landing_override(context, "max_distance")
	var max_distance: float = AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE
	if (raw_max is float or raw_max is int) and is_finite(float(raw_max)) and float(raw_max) > 0.0:
		max_distance = float(raw_max)
	else:
		resolved_context["max_distance"] = max_distance
	var ship_position: Vector3 = ship.global_position
	var candidates: Array = []
	var map_definition: MapDefinition = get_map_definition()
	if map_definition != null:
		for ford: Vector2 in map_definition.ford_points:
			var ford_position := Vector3(
				ford.x, _ground_height_at(ford.x, ford.y), ford.y
			)
			if _planar_distance_xz(ship_position, ford_position) > max_distance + 0.0001:
				continue
			candidates.append({"position": ford_position, "kind": AmphibiousRules.KIND_FORD})
	for building: BuildingEntity in get_buildings(ship.owner_player_id):
		if building == null or building.definition == null or not building.is_constructed():
			continue
		if building.definition.building_id != &"building.dock":
			continue
		if _planar_distance_xz(ship_position, building.global_position) > max_distance + 0.0001:
			continue
		candidates.append({"position": building.global_position, "kind": AmphibiousRules.KIND_DOCK})
	var ring_radius: float = 0.45
	while ring_radius <= max_distance + 0.0001:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var x: float = ship_position.x + cos(angle) * ring_radius
			var z: float = ship_position.z + sin(angle) * ring_radius
			if not get_bounds().has_point(Vector2(x, z)):
				continue
			var ground: Vector3 = Vector3(x, _ground_height_at(x, z), z)
			var is_ford: bool = is_ford_at(x, z)
			var water: bool = is_water_position(x, z)
			var blocked: bool = (
				is_position_blocked_by_wall(x, z, UNIT_BODY_RADIUS)
				or is_position_blocked_by_building(x, z, UNIT_BODY_RADIUS)
				or is_position_blocked_by_natural_obstacle(x, z, UNIT_BODY_RADIUS)
			)
			candidates.append({
				"position": ground,
				"kind": AmphibiousRules.KIND_FORD if is_ford else AmphibiousRules.KIND_SHORE,
				"is_water": water,
				"blocked": blocked,
			})
		ring_radius += 0.45
	var result: Dictionary = AmphibiousRules.get_landing_target(
		ship_position, candidates, resolved_context
	)
	result["ship_id"] = ship_entity_id
	return result


## Embarked passengers on [param ship_entity_id] (copy, empty when none).
func get_ship_cargo(ship_entity_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw_cargo: Variant = _ship_passengers.get(ship_entity_id, [])
	if not (raw_cargo is Array):
		return result
	for raw_entry: Variant in (raw_cargo as Array):
		if raw_entry is Dictionary:
			result.append((raw_entry as Dictionary).duplicate(true))
	return result


func get_ship_passenger_count(ship_entity_id: int) -> int:
	var raw_cargo: Variant = _ship_passengers.get(ship_entity_id, [])
	return (raw_cargo as Array).size() if raw_cargo is Array else 0


## Additive transport-capacity bonus from [param player_id]'s researched techs
## (Reinforced Transports +3, Armored Transports +4; hard cap 20).
func get_transport_capacity_bonus(player_id: int) -> int:
	if _technology_service == null:
		return 0
	var researched: Array[StringName] = _technology_service.get_researched(player_id)
	var definitions: Dictionary = {}
	for tech_id: StringName in researched:
		var definition: TechnologyDefinition = _technology_definitions.get(tech_id) as TechnologyDefinition
		if definition != null:
			definitions[tech_id] = definition
	return TransportRules.capacity_bonus_from_technologies(researched, definitions)


## Dynamic capacity for [param ship_entity_id]: authored benefit (Troop Transport 5)
## or legacy 4 for old ships, plus owner's researched tech bonus, clamped to 20.
## Researched upgrades apply immediately to ships already on the water.
func get_ship_transport_capacity(ship_entity_id: int) -> int:
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.definition == null or not ship.definition.is_naval():
		return 0
	return TransportRules.get_ship_capacity(
		ship.definition, get_transport_capacity_bonus(ship.owner_player_id)
	)


## Alias for HUD/inspect callers; same value as [method get_ship_transport_capacity].
func get_ship_max_capacity(ship_entity_id: int) -> int:
	return get_ship_transport_capacity(ship_entity_id)


## Free slots remaining on [param ship_entity_id] (0 for unknown/non-ship ids).
func get_ship_free_transport_slots(ship_entity_id: int) -> int:
	return TransportRules.get_free_slots(
		get_ship_transport_capacity(ship_entity_id), get_ship_passenger_count(ship_entity_id)
	)


## Side-effect-free embark gate used by the local right-click UI and tests:
## own living ship, own living non-hero land unit, not a siege weapon, free slot.
func can_embark_unit_on_ship(player_id: int, ship_entity_id: int, unit_entity_id: int) -> bool:
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		return false
	if ship.definition == null or not ship.definition.is_naval():
		return false
	var unit: SkirmishUnitEntity = get_unit_by_id(unit_entity_id)
	if unit == null or not unit.is_alive() or unit.owner_player_id != player_id:
		return false
	if unit.definition == null or unit.has_meta(&"is_hero"):
		return false
	if not TransportRules.can_embark_unit(unit.definition):
		return false
	var capacity: int = get_ship_transport_capacity(ship_entity_id)
	return capacity > 0 and TransportRules.can_board(get_ship_passenger_count(ship_entity_id), capacity)


## Embarked owned land unit boards an own ship within dock interaction range.
## The unit leaves the battlefield as a saved passenger until disembarked.
func request_embark_unit(
	player_id: int, ship_entity_id: int, unit_entity_id: int
) -> bool:
	if not _is_match_live():
		return false
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		_emit_feedback(player_id, "Select an own ship to embark units.", true)
		return false
	if ship.definition == null or not ship.definition.is_naval():
		_emit_feedback(player_id, "Only ships can transport land units.", true)
		return false
	var unit: SkirmishUnitEntity = get_unit_by_id(unit_entity_id)
	if unit == null or not unit.is_alive() or unit.owner_player_id != player_id:
		_emit_feedback(player_id, "Select an own land unit to embark.", true)
		return false
	if unit.definition == null or unit.has_meta(&"is_hero"):
		_emit_feedback(player_id, "That unit cannot embark on a ship.", true)
		return false
	if unit.definition.is_naval():
		_emit_feedback(player_id, "Only land units can embark on a ship.", true)
		return false
	if TransportRules.is_siege_weapon(unit.definition):
		_emit_feedback(player_id, "Siege weapons cannot board transports.", true)
		return false
	if not TransportRules.can_embark_unit(unit.definition):
		_emit_feedback(player_id, "That unit cannot embark on a ship.", true)
		return false
	var capacity: int = get_ship_transport_capacity(ship_entity_id)
	var passenger_count: int = get_ship_passenger_count(ship_entity_id)
	if capacity <= 0 or not TransportRules.can_board(passenger_count, capacity):
		_emit_feedback(
			player_id, "That ship is already full (%d / %d)." % [passenger_count, capacity], true
		)
		return false
	if _planar_distance_xz(unit.global_position, ship.global_position) > (
		AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS + 0.0001
	):
		return _order_embark_approach(player_id, ship, unit)
	return _complete_embark_unit(player_id, ship, unit)


## Sends both the ship and the land unit toward a shared shore meeting point,
## then boards automatically once they are within dock interaction range.
func _order_embark_approach(
	player_id: int, ship: SkirmishUnitEntity, unit: SkirmishUnitEntity
) -> bool:
	var water_point: Vector3 = find_nearest_naval_water_point(unit.global_position)
	if water_point == Vector3.INF:
		water_point = find_nearest_naval_water_point(ship.global_position)
	if water_point == Vector3.INF:
		_emit_feedback(player_id, "No navigable water near that unit.", true)
		return false
	var land_point: Vector3 = _find_embark_land_point(water_point, unit.global_position)
	if land_point == Vector3.INF:
		_emit_feedback(player_id, "No shore landing spot near that unit.", true)
		return false
	_pending_embarks[unit.entity_id] = {"ship_id": ship.entity_id, "player_id": player_id}
	var ship_goal: Vector3 = Vector3(water_point.x, get_water_level(), water_point.z)
	var unit_goal: Vector3 = Vector3(land_point.x, _ground_height_at(land_point.x, land_point.z), land_point.z)
	if _planar_distance_xz(ship.global_position, ship_goal) > 0.25:
		_order_group_move_unit(ship, ship_goal, ship_goal)
	if _planar_distance_xz(unit.global_position, unit_goal) > 0.25:
		_order_group_move_unit(unit, unit_goal, unit_goal)
	_emit_feedback(
		player_id,
		"%s is moving to board %s." % [unit.get_display_name(), ship.get_display_name()],
		false
	)
	return true


func _find_embark_land_point(water_point: Vector3, unit_position: Vector3) -> Vector3:
	var center := Vector2(water_point.x, water_point.z)
	var unit_xz := Vector2(unit_position.x, unit_position.z)
	var bounds: Rect2 = get_bounds()
	for ring: float in [1.2, 1.6, 2.0, 2.4, 2.8, 3.3, 3.9, 4.6]:
		var best: Vector3 = Vector3.INF
		var best_dist: float = INF
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var candidate := center + Vector2(cos(angle), sin(angle)) * ring
			if not bounds.has_point(candidate):
				continue
			if is_water_position(candidate.x, candidate.y, 0.0):
				continue
			if is_position_blocked_for_unit(candidate.x, candidate.y, UNIT_BODY_RADIUS, &"land"):
				continue
			var ground := Vector3(candidate.x, _ground_height_at(candidate.x, candidate.y), candidate.y)
			var dist: float = candidate.distance_to(unit_xz)
			if best == Vector3.INF or dist < best_dist:
				best = ground
				best_dist = dist
		if best != Vector3.INF:
			return best
	# Fallback: nearest reachable dry point toward the unit from the shore.
	var resolved: Vector3 = resolve_reachable_destination(
		unit_xz, center + (unit_xz - center).normalized() * 2.4, UNIT_BODY_RADIUS, &"land"
	)
	if resolved != Vector3.ZERO and not is_position_blocked_for_unit(resolved.x, resolved.z, UNIT_BODY_RADIUS, &"land"):
		return Vector3(resolved.x, _ground_height_at(resolved.x, resolved.z), resolved.z)
	return Vector3.INF


func _tick_pending_embarks() -> void:
	if _pending_embarks.is_empty():
		return
	var ids: Array = _pending_embarks.keys()
	ids.sort()
	for raw_id: Variant in ids:
		var unit_id: int = int(raw_id)
		var pending: Dictionary = _pending_embarks.get(unit_id, {}) as Dictionary
		var ship_id: int = int(pending.get("ship_id", 0))
		var player_id: int = int(pending.get("player_id", 0))
		var ship: SkirmishUnitEntity = get_unit_by_id(ship_id)
		var unit: SkirmishUnitEntity = get_unit_by_id(unit_id)
		if (
			ship == null or unit == null or not ship.is_alive() or not unit.is_alive()
			or ship.owner_player_id != player_id or unit.owner_player_id != player_id
		):
			_pending_embarks.erase(unit_id)
			continue
		if _planar_distance_xz(unit.global_position, ship.global_position) <= (
			AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS + 0.0001
		):
			_pending_embarks.erase(unit_id)
			_complete_embark_unit(player_id, ship, unit)


func _complete_embark_unit(
	player_id: int, ship: SkirmishUnitEntity, unit: SkirmishUnitEntity
) -> bool:
	var ship_entity_id: int = ship.entity_id
	var unit_entity_id: int = unit.entity_id
	var capacity: int = get_ship_transport_capacity(ship_entity_id)
	var passenger_count: int = get_ship_passenger_count(ship_entity_id)
	if capacity <= 0 or not TransportRules.can_board(passenger_count, capacity):
		_emit_feedback(player_id, "That ship is already full (%d / %d)." % [passenger_count, capacity], true)
		return false
	var passengers: Array = _ship_passengers.get(ship_entity_id, []) as Array
	if not _ship_passengers.has(ship_entity_id):
		passengers = []
	passengers.append({
		"unit_id": unit.definition.unit_id,
		"health": unit.get_health(),
		"owner_player_id": player_id,
	})
	_ship_passengers[ship_entity_id] = passengers
	_cancel_conversion_for_order(unit)
	_clear_auto_attack(unit.entity_id)
	_clear_command_layer(unit.entity_id)
	_clear_attackers_of(unit.entity_id)
	_drop_carried_sheep(unit)
	_blocked_attack_time.erase(unit.entity_id)
	_wall_chain_queues.erase(unit.entity_id)
	_combat_resolver.remove_unit(unit.entity_id)
	unit.set_selected(false)
	_unregister_entity(unit.entity_id, unit)
	entity_removed.emit(unit.entity_id)
	_emit_population_changed(player_id)
	unit.queue_free()
	_emit_feedback(
		player_id, "%s embarked (%d / %d)." % [ship.get_display_name(), passenger_count + 1, capacity], false
	)
	return true


## Age-of-Empires-style "Unload" action: lands every embarked passenger at an
## explicit landing point or the nearest valid shore/dock/ford target.
func request_ship_unload(
	player_id: int, ship_entity_id: int, target_position: Vector3 = Vector3.INF
) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over", "landed": 0, "passengers_remaining": 0}
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		_emit_feedback(player_id, "Select an own ship to unload.", true)
		return {"ok": false, "reason": &"invalid_ship", "landed": 0, "passengers_remaining": 0}
	var remaining: int = get_ship_passenger_count(ship_entity_id)
	if remaining <= 0:
		_emit_feedback(player_id, "No passengers to unload.", true)
		return {"ok": false, "reason": &"empty", "landed": 0, "passengers_remaining": 0}
	var landing_pos: Vector3 = target_position
	if not landing_pos.is_finite():
		var target_info: Dictionary = get_ship_landing_target(ship_entity_id)
		if not bool(target_info.get("ok", false)):
			_emit_feedback(player_id, "No safe landing spot nearby.", true)
			return {
				"ok": false, "reason": &"no_landing", "landed": 0,
				"passengers_remaining": remaining,
			}
		landing_pos = target_info.get("position", Vector3.INF) as Vector3
	var landed: int = 0
	while get_ship_passenger_count(ship_entity_id) > 0 and is_instance_valid(ship) and ship.is_alive():
		var result: Dictionary = request_ship_landing(player_id, ship_entity_id, landing_pos)
		if not bool(result.get("ok", false)):
			break
		landed += 1
	if landed > 0:
		_emit_feedback(player_id, "Unloaded %d unit(s)." % landed, false)
	return {
		"ok": landed > 0, "reason": &"ok" if landed > 0 else &"landing_failed",
		"landed": landed, "passengers_remaining": get_ship_passenger_count(ship_entity_id),
	}


## Occupant snapshots for a garrison host building (empty for non-hosts).
func get_garrison_occupants(building_entity_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw: Variant = _garrison_workers.get(building_entity_id, [])
	if not (raw is Array):
		return result
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			continue
		var snapshot: Dictionary = (entry as Dictionary).duplicate(true)
		var unit_id: StringName = StringName(str(snapshot.get("unit_id", &"")))
		var definition: UnitDefinition = get_unit_definition(unit_id)
		snapshot["display_name"] = definition.display_name if definition != null else String(unit_id)
		result.append(snapshot)
	return result


## Releases every occupant from a garrison host into the battlefield (manual
## "Unload"/"Release" button and AoE-style occupant panel).
func request_release_garrison_occupants(player_id: int, building_entity_id: int) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over", "released": []}
	if not is_active_player(player_id) or _eliminated_players.has(player_id):
		return {"ok": false, "reason": &"invalid_player", "released": []}
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if (
		building == null or not building.is_alive() or building.owner_player_id != player_id
		or not _is_garrison_host_building(building, player_id)
	):
		_emit_feedback(player_id, "Select an own completed garrison building.", true)
		return {"ok": false, "reason": &"no_hosts", "released": []}
	var released: Array[int] = _release_garrison_host(player_id, building_entity_id, &"manual")
	if released.is_empty():
		_emit_feedback(player_id, "No occupants inside this building.", true)
		return {"ok": false, "reason": &"empty", "released": released}
	var states: Dictionary = _ensure_garrison_player_states(player_id)
	var current: Dictionary = states.get(building_entity_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
	if bool(current.get("active", false)):
		states[building_entity_id] = GarrisonAlarmRules.release_alarm(current)
		_garrison_alarm_states[player_id] = states
		garrison_alarm_changed.emit(player_id, [building_entity_id] as Array[int], false)
	_emit_feedback(player_id, "Released %d occupant(s)." % released.size(), false)
	return {"ok": true, "reason": &"ok", "released": released}


## Lands the next embarked passenger (or the ship itself when empty) at a
## validated shore/dock/ford target. Emits [signal amphibious_landing] and the
## EventBus `amphibious_landing` topic with kind, position and passenger info.
func request_ship_landing(
	player_id: int, ship_entity_id: int, target_position: Vector3
) -> Dictionary:
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over", "kind": AmphibiousRules.KIND_NONE}
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		_emit_feedback(player_id, "Select an own ship to land.", true)
		return {
			"ok": false, "reason": &"invalid_ship", "kind": AmphibiousRules.KIND_NONE,
			"ship_id": ship_entity_id, "position": target_position,
		}
	var validation: Dictionary = validate_ship_landing(ship_entity_id, target_position)
	if not bool(validation.get("ok", false)):
		_emit_feedback(player_id, "Cannot land there.", true)
		return validation
	var landing_x: float = target_position.x
	var landing_z: float = target_position.z
	var ground_position := Vector3(
		landing_x, _ground_height_at(landing_x, landing_z), landing_z
	)
	var payload: Dictionary = validation.duplicate()
	payload["ok"] = true
	payload["reason"] = AmphibiousRules.REASON_OK
	payload["ship_id"] = ship_entity_id
	payload["owner_player_id"] = player_id
	payload["position"] = ground_position
	payload["entity_id"] = 0
	payload["unit_id"] = &""
	var passengers: Array = _ship_passengers.get(ship_entity_id, []) as Array
	if not passengers.is_empty():
		var passenger: Dictionary = passengers.pop_front() as Dictionary
		if passengers.is_empty():
			_ship_passengers.erase(ship_entity_id)
		else:
			_ship_passengers[ship_entity_id] = passengers
		var passenger_unit_id: StringName = StringName(
			str(passenger.get("unit_id", &""))
		)
		var spawned: SkirmishUnitEntity = _spawn_unit(player_id, passenger_unit_id, ground_position)
		if spawned != null:
			spawned.global_position = ground_position
			snap_unit_to_ground(spawned)
			var saved_health: float = float(passenger.get("health", spawned.get_health()))
			if is_finite(saved_health) and saved_health > 0.0 and saved_health < spawned.get_max_health():
				spawned.get_state().apply_damage(spawned.get_max_health() - saved_health)
			payload["entity_id"] = spawned.entity_id
			payload["unit_id"] = passenger_unit_id
			payload["health"] = spawned.get_health()
			_emit_feedback(player_id, "%s landed." % spawned.get_display_name(), false)
	payload["passenger_count"] = get_ship_passenger_count(ship_entity_id)
	amphibious_landing.emit(payload)
	EventBus.publish(&"amphibious_landing", payload)
	return payload


## Current wall breach summary for [param building_entity_id] (safe empty-ish
## view for unknown ids). Non-walls report `is_wall=false`, `is_breached=false`.
func get_wall_breach_state(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or building.definition == null:
		return {
			"entity_id": building_entity_id,
			"is_wall": false,
			"is_fortified": false,
			"health_ratio": 0.0,
			"breach_ratio": SiegeRules.BREACH_THRESHOLD_RATIO,
			"breach_threshold": 0.0,
			"is_breached": false,
			"blocks_movement": false,
			"breach_emitted": false,
			"building_id": &"",
			"owner_player_id": 0,
		}
	var state: Dictionary = SiegeRules.get_breach_state(
		building.definition, building.get_health(), building.get_max_health()
	)
	state["entity_id"] = building_entity_id
	state["breach_emitted"] = _wall_breach_states.has(building_entity_id)
	state["building_id"] = building.definition.building_id
	state["owner_player_id"] = building.owner_player_id
	state["health"] = building.get_health()
	state["max_health"] = building.get_max_health()
	return state


func is_wall_breached(building_entity_id: int) -> bool:
	return bool(get_wall_breach_state(building_entity_id).get("is_breached", false))


## True when a wild animal may stand at (x, z): inside the playable bounds and
## clear of water, mountains, natural obstacles, walls/gates and blocking
## building footprints (reuses the cached unit blocker query; no full scans).
func _is_wild_animal_position_walkable(x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if not get_bounds().grow(-0.25).has_point(Vector2(x, z)):
		return false
	return not is_position_blocked_for_unit(x, z, 0.35, &"land")


## Senses nearby living land units for every deer and propagates a *fresh*
## startle (new proximity contact or damage since the previous tick) to herd
## neighbours inside [constant DeerBehavior.HERD_RADIUS] with the same threat
## position. Only fresh startles form a wave, so settled deer are never
## re-panicked by still-fleeing neighbours (no herd ping-pong). Deterministic
## entity-id order; O(deer * herd) only on ticks with a startle.
func _startle_deer_herds(
	nodes: Array[ResourceNodeEntity], units: Array[SkirmishUnitEntity]
) -> void:
	var deer_nodes: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in nodes:
		if (
			is_instance_valid(node) and node.resource_kind == &"deer"
			and node.get_stage() == ResourceNodeEntity.STAGE_ALIVE and node.is_alive()
		):
			deer_nodes.append(node)
	if deer_nodes.is_empty():
		if not _deer_distressed_last.is_empty():
			_deer_distressed_last.clear()
		return
	if _deer_distressed_last.size() > deer_nodes.size():
		var live_ids: Dictionary = {}
		for deer: ResourceNodeEntity in deer_nodes:
			live_ids[deer.entity_id] = true
		for stale_id: Variant in _deer_distressed_last.keys():
			if not live_ids.has(stale_id):
				_deer_distressed_last.erase(stale_id)
	var threats: Dictionary = {}
	for deer: ResourceNodeEntity in deer_nodes:
		var deer_pos: Vector3 = deer.global_position
		var was_distressed: bool = bool(_deer_distressed_last.get(deer.entity_id, false))
		var now_distressed: bool = deer.is_wild_distressed()
		if now_distressed:
			if not was_distressed:
				threats[deer.entity_id] = deer.get_behavior_threat_position()
			continue
		var best_pos: Vector3 = Vector3.ZERO
		var found: bool = false
		var alert_limit: float = DeerBehavior.ALERT_RADIUS + 0.0001
		var best_distance_sq: float = alert_limit * alert_limit
		for unit: SkirmishUnitEntity in units:
			if not unit.is_alive() or unit.is_naval():
				continue
			var unit_pos: Vector3 = unit.global_position
			var dx: float = unit_pos.x - deer_pos.x
			var dz: float = unit_pos.z - deer_pos.z
			var distance_sq: float = dx * dx + dz * dz
			if distance_sq <= best_distance_sq:
				best_distance_sq = distance_sq
				best_pos = unit_pos
				found = true
		if found:
			threats[deer.entity_id] = best_pos
	if threats.is_empty():
		for deer: ResourceNodeEntity in deer_nodes:
			_deer_distressed_last[deer.entity_id] = deer.is_wild_distressed()
		return
	# Propagate one hop at a time to nearby deer (herd startle closure).
	var changed: bool = true
	while changed:
		changed = false
		for deer: ResourceNodeEntity in deer_nodes:
			if threats.has(deer.entity_id):
				continue
			for other: ResourceNodeEntity in deer_nodes:
				if not threats.has(other.entity_id):
					continue
				var other_pos: Vector3 = other.global_position
				var deer_pos: Vector3 = deer.global_position
				var herd_dx: float = other_pos.x - deer_pos.x
				var herd_dz: float = other_pos.z - deer_pos.z
				var herd_limit: float = DeerBehavior.HERD_RADIUS
				if herd_dx * herd_dx + herd_dz * herd_dz <= herd_limit * herd_limit:
					threats[deer.entity_id] = threats[other.entity_id] as Vector3
					changed = true
					break
	for deer: ResourceNodeEntity in deer_nodes:
		if threats.has(deer.entity_id):
			deer.sense_threat(threats[deer.entity_id] as Vector3, 0)
		_deer_distressed_last[deer.entity_id] = deer.is_wild_distressed()


## Deterministic resource-node behavior tick (sheep wander, deer flee, boar
## attacks, berry regrow) running before worker ticks so a boar can interrupt a
## harvester. Also sweeps nodes whose stage transition still needs world work.
func _tick_resource_nodes(delta: float) -> void:
	var nodes: Array[ResourceNodeEntity] = _tick_node_buffer
	var animal_nodes: Array[ResourceNodeEntity] = _tick_animal_node_buffer
	var sheep_nodes: Array[ResourceNodeEntity] = _tick_sheep_node_buffer
	nodes.clear()
	animal_nodes.clear()
	sheep_nodes.clear()
	for resource_entity: ResourceNodeEntity in _resource_node_entities:
		nodes.append(resource_entity)
		var kind: StringName = resource_entity.resource_kind
		if kind == &"sheep" or kind == &"deer" or kind == &"boar":
			animal_nodes.append(resource_entity)
			if kind == &"sheep":
				sheep_nodes.append(resource_entity)
	if nodes.is_empty():
		return
	var units: Array[SkirmishUnitEntity] = _tick_resource_unit_buffer
	units.clear()
	for unit_entity: SkirmishUnitEntity in _unit_entities:
		if is_instance_valid(unit_entity) and unit_entity.is_alive():
			units.append(unit_entity)
	var map_context: Dictionary = _resource_map_context
	if map_context.is_empty():
		_rebuild_resource_map_context()
		map_context = _resource_map_context
	_startle_deer_herds(animal_nodes, units)
	for node: ResourceNodeEntity in nodes:
		if not is_instance_valid(node):
			continue
		var kind: StringName = node.resource_kind
		if kind == &"sapling":
			if node.advance_sapling_growth(delta):
				_mature_sapling_node(node)
			continue
		if kind == &"sheep" or kind == &"deer" or kind == &"boar" or kind == &"berry" or kind == &"tree":
			var stage: StringName = node.get_stage()
			# Static trees/wood/stone/gold/fish and intact berries have no
			# per-tick behavior; only animals and regrowing berries do.
			if kind == &"sheep" or kind == &"deer" or kind == &"boar":
				# The world's herd pass above already performed the per-tick
				# deer proximity scan; skip the duplicate per-deer unit scan.
				node.advance_behavior(delta, units, map_context, kind == &"deer")
			elif kind == &"berry" and stage == ResourceNodeEntity.STAGE_REGROWING:
				node.advance_behavior(delta, units, map_context)
			if kind == &"tree" and stage == ResourceNodeEntity.STAGE_FELLED:
				handle_tree_felled(node)
				continue
			if kind == &"sheep" or kind == &"deer" or kind == &"boar":
				handle_game_killed(node, false, 0)
			if kind == &"berry" and node.consume_regrow_event():
				_on_berry_bush_regrown(node)
	_tick_livestock(delta, sheep_nodes, units)


## Livestock pass: mirrors carried sheep onto their carrier every tick and, on
## the 0.5 s ownership cadence, awards each live free sheep to the nearest
## active nation (with hysteresis; carried sheep stay with the carrier's side).
func _tick_livestock(delta: float, nodes: Array, units: Array) -> void:
	_sync_carried_livestock_nodes(units)
	_tick_livestock_movement(delta, nodes)
	_livestock_tick_accum += maxf(delta, 0.0)
	if _livestock_tick_accum + 0.000001 < LivestockRules.OWNERSHIP_TICK_INTERVAL:
		return
	_livestock_tick_accum = 0.0
	var player_ids: Array[int] = _livestock_player_ids()
	# Snapshot owned alive building/unit positions once per ownership tick
	# instead of rescanning every world entity per (sheep x player) pair
	# (8p ownership spike used to add ~40-50 ms every 0.5 s).
	var owned_positions: Dictionary = {}
	for player_id: int in player_ids:
		owned_positions[player_id] = [] as Array[Vector3]
	for owned_building: BuildingEntity in _building_entities:
		if owned_building == null or not is_instance_valid(owned_building):
			continue
		if owned_building.is_alive() and owned_positions.has(owned_building.owner_player_id):
			(owned_positions[owned_building.owner_player_id] as Array[Vector3]).append(
				owned_building.global_position
			)
	for owned_unit: SkirmishUnitEntity in _unit_entities:
		if owned_unit == null or not is_instance_valid(owned_unit):
			continue
		if owned_unit.is_alive() and owned_positions.has(owned_unit.owner_player_id):
			(owned_positions[owned_unit.owner_player_id] as Array[Vector3]).append(
				owned_unit.global_position
			)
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
		if sheep.has_livestock_move_target():
			# Player-driven sheep keep their owner until the drive order ends.
			continue
		if player_ids.is_empty():
			continue
		var distances: Dictionary = {}
		var sheep_pos: Vector3 = sheep.global_position
		for player_id: int in player_ids:
			var nearest: float = INF
			for owned_pos: Vector3 in (owned_positions[player_id] as Array[Vector3]):
				nearest = minf(nearest, _planar_distance_xz(sheep_pos, owned_pos))
			if is_finite(nearest):
				distances[player_id] = nearest
		var chosen: int = LivestockRules.choose_owner(sheep.get_owner_player_id(), distances)
		if chosen != sheep.get_owner_player_id():
			_apply_livestock_owner(sheep, chosen)


## Steps every player-driven sheep, applies separation between moving sheep and
## clears orders on arrival or after a short fully-blocked stall. O(sheep with
## active orders); no-op when nobody is driving livestock.
func _tick_livestock_movement(delta: float, nodes: Array) -> void:
	var moving: Array[ResourceNodeEntity] = []
	var walkable := func(x: float, z: float) -> bool:
		return (
			_is_resource_position_dry(x, z)
			and not is_position_blocked_by_natural_obstacle(x, z, 0.3)
		)
	var ground: Callable = Callable(self, "_ground_height_at")
	for raw_node: Variant in nodes:
		if not (raw_node is ResourceNodeEntity):
			continue
		var sheep: ResourceNodeEntity = raw_node as ResourceNodeEntity
		if not is_instance_valid(sheep) or not sheep.has_livestock_move_target():
			continue
		var before: Vector3 = sheep.global_position
		var arrived: bool = sheep.advance_livestock_move(
			delta, LivestockRules.MOVE_SPEED, walkable, ground
		)
		if arrived:
			_livestock_stall_time.erase(sheep.entity_id)
			sheep.clear_livestock_move_target()
			var landed: Vector3 = _clamp_to_bounds(sheep.global_position, RESOURCE_BOUNDS_INSET)
			landed.y = _ground_height_at(landed.x, landed.z)
			sheep.global_position = landed
			sheep.set_home_position(landed)
			continue
		if before.distance_squared_to(sheep.global_position) <= 0.000001:
			var stall: float = float(_livestock_stall_time.get(sheep.entity_id, 0.0)) + maxf(delta, 0.0)
			_livestock_stall_time[sheep.entity_id] = stall
			if stall >= 0.75:
				_livestock_stall_time.erase(sheep.entity_id)
				sheep.clear_livestock_move_target()
				sheep.set_home_position(sheep.global_position)
				continue
		else:
			_livestock_stall_time.erase(sheep.entity_id)
		moving.append(sheep)
	# Simple pairwise separation keeps driven sheep from stacking on one spot.
	for first_index: int in range(moving.size()):
		var first: ResourceNodeEntity = moving[first_index]
		for second_index: int in range(first_index + 1, moving.size()):
			var second: ResourceNodeEntity = moving[second_index]
			var delta_x: float = second.global_position.x - first.global_position.x
			var delta_z: float = second.global_position.z - first.global_position.z
			var distance: float = sqrt(delta_x * delta_x + delta_z * delta_z)
			if distance >= LivestockRules.MOVE_SEPARATION:
				continue
			var push_dir := Vector2(1.0, 0.0)
			if distance > 0.0001:
				push_dir = Vector2(delta_x / distance, delta_z / distance)
			var overlap: float = (LivestockRules.MOVE_SEPARATION - distance) * 0.5
			for direction_sign: float in [-1.0, 1.0]:
				var target_sheep: ResourceNodeEntity = first if direction_sign < 0.0 else second
				var candidate_x: float = target_sheep.global_position.x + push_dir.x * overlap * direction_sign
				var candidate_z: float = target_sheep.global_position.z + push_dir.y * overlap * direction_sign
				if not bool(walkable.call(candidate_x, candidate_z)):
					continue
				target_sheep.global_position = Vector3(
					candidate_x, _ground_height_at(candidate_x, candidate_z), candidate_z
				)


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
	for building: BuildingEntity in _building_entities:
		if building == null or not is_instance_valid(building):
			continue
		if building.owner_player_id == player_id and building.is_alive():
			best = minf(best, _planar_distance_xz(from, building.global_position))
	for unit: SkirmishUnitEntity in _unit_entities:
		if unit == null or not is_instance_valid(unit):
			continue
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
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit):
			continue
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
	for unit: SkirmishUnitEntity in _unit_entities:
		if is_instance_valid(unit) and unit.get_carried_sheep_id() > 0:
			_drop_carried_sheep(unit)


func _is_resource_position_dry(x: float, z: float) -> bool:
	if is_water_position(x, z, 0.05):
		return false
	if _is_mountain_blocked(x, z, 0.0):
		return false
	if is_position_blocked_by_wall(x, z, 0.3):
		return false
	return not is_position_blocked_by_building(x, z, 0.3)


func is_naval_unit(unit: Node3D) -> bool:
	if unit is SkirmishUnitEntity:
		return (unit as SkirmishUnitEntity).is_naval()
	return false


func _tick_towers(delta: float) -> void:
	for key: int in _tower_cooldowns.keys():
		_tower_cooldowns[key] = maxf(float(_tower_cooldowns[key]) - delta, 0.0)
	var buildings: Array[BuildingEntity] = _tick_building_buffer
	buildings.clear()
	buildings.append_array(_building_entities)
	var units_by_owner: Dictionary = {}
	var have_units_cache: bool = false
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
		if not have_units_cache:
			have_units_cache = true
			for owned_unit: SkirmishUnitEntity in _unit_entities:
				if not is_instance_valid(owned_unit) or not owned_unit.is_alive():
					continue
				var owner_id: int = owned_unit.owner_player_id
				var owner_units: Array = units_by_owner.get(owner_id, []) as Array
				if not units_by_owner.has(owner_id):
					units_by_owner[owner_id] = owner_units
				owner_units.append(owned_unit)
		var target: SkirmishUnitEntity = _find_nearest_hostile_unit(
			building.owner_player_id, building.global_position, definition.attack_range, units_by_owner
		)
		if target == null:
			continue
		_tower_cooldowns[building.entity_id] = definition.attack_interval
		_apply_damage_to_entity(target, building.get_attack_damage(), building)
		if not _is_match_live():
			return


func _tick_healing(delta: float) -> void:
	var buildings: Array[BuildingEntity] = _tick_building_buffer
	buildings.clear()
	buildings.append_array(_building_entities)
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null or definition.heal_per_second <= 0.0:
			continue
		var amount: float = definition.heal_per_second * delta
		var owner_id: int = building.owner_player_id
		for unit: SkirmishUnitEntity in _unit_entities:
			if (
				not is_instance_valid(unit) or not unit.is_alive()
				or unit.owner_player_id != owner_id
			):
				continue
			if _planar_distance_xz(unit.global_position, building.global_position) > HEAL_RADIUS:
				continue
			if unit.get_health() < unit.get_max_health():
				unit.get_state().heal(amount)


func _find_nearest_hostile_unit(
	player_id: int, from: Vector3, max_range: float, units_by_owner: Dictionary = {}
) -> SkirmishUnitEntity:
	var best: SkirmishUnitEntity = null
	var best_distance: float = max_range + 0.0001
	for hostile_id: int in get_hostile_player_ids(player_id):
		var hostile_units: Array
		if units_by_owner.has(hostile_id):
			hostile_units = units_by_owner[hostile_id] as Array
		else:
			hostile_units = get_units(hostile_id) as Array
		for raw_unit: Variant in hostile_units:
			var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
			if not is_instance_valid(unit) or not unit.is_alive():
				continue
			var distance: float = _planar_distance_xz(unit.global_position, from)
			if distance <= best_distance:
				best_distance = distance
				best = unit
	return best


# --- Internal hooks used by worker service and runtime entities -------------

## True when a unit body of [param radius] centred at (x, z) overlaps a solid
## wall or gate OBB (own and enemy walls both block; open gates let everyone
## pass; unfinished and breached walls do not block). Ordinary buildings are
## handled by is_position_blocked_by_building.
func is_position_blocked_by_wall(x: float, z: float, radius: float = UNIT_BODY_RADIUS) -> bool:
	_ensure_building_blocker_caches()
	return _blocked_by_obb_flat(_wall_blocker_obbs, x, z, radius)


## True when a unit body overlaps a completed solid ordinary land building
## footprint (Town Center, house, barracks, camps, towers, ...; exact OBB incl.
## yaw). Dock/Shipyard, Fields and unfinished construction sites are excluded.
func is_position_blocked_by_building(
	x: float, z: float, radius: float = UNIT_BODY_RADIUS
) -> bool:
	_ensure_building_blocker_caches()
	return _blocked_by_obb_flat(_building_blocker_obbs, x, z, radius)


## Exact circle/point vs flattened OBB cache (stride 8: cx, cz, hx, hz,
## cos, sin, aabb_extent_x, aabb_extent_z); matches FootprintCollision.
func _blocked_by_obb_flat(obbs: PackedFloat32Array, x: float, z: float, radius: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return true
	if obbs.is_empty():
		return false
	var safe_radius: float = maxf(radius, 0.0)
	var total: int = obbs.size()
	var i: int = 0
	while i < total:
		var cx: float = obbs[i]
		var cz: float = obbs[i + 1]
		var ext_x: float = obbs[i + 6]
		var ext_z: float = obbs[i + 7]
		if (
			x >= cx - ext_x - safe_radius and x <= cx + ext_x + safe_radius
			and z >= cz - ext_z - safe_radius and z <= cz + ext_z + safe_radius
		):
			var hx: float = obbs[i + 2]
			var hz: float = obbs[i + 3]
			var c: float = obbs[i + 4]
			var s: float = obbs[i + 5]
			var dx: float = x - cx
			var dz: float = z - cz
			var lx: float = dx * c - dz * s
			var lz: float = dx * s + dz * c
			if safe_radius <= 0.0:
				if absf(lx) <= hx and absf(lz) <= hz:
					return true
			else:
				var qx: float = clampf(lx, -hx, hx)
				var qz: float = clampf(lz, -hz, hz)
				var ox: float = lx - qx
				var oz: float = lz - qz
				if ox * ox + oz * oz < safe_radius * safe_radius - FootprintCollision.EPSILON * 0.001:
					return true
		i += 8
	return false


func _append_building_obb(flat: PackedFloat32Array, building: BuildingEntity) -> void:
	var footprint: Vector2 = building.definition.footprint if building.definition != null else Vector2(2.2, 2.2)
	var yaw: float = building.get_yaw()
	var angle: float = yaw if is_finite(yaw) else 0.0
	var c: float = cos(angle)
	var s: float = sin(angle)
	var half: Vector2 = Vector2(absf(footprint.x), absf(footprint.y)) * 0.5
	var ac: float = absf(c)
	var as_: float = absf(s)
	flat.append(building.global_position.x)
	flat.append(building.global_position.z)
	flat.append(half.x)
	flat.append(half.y)
	flat.append(c)
	flat.append(s)
	flat.append(half.x * ac + half.y * as_)
	flat.append(half.x * as_ + half.y * ac)


func _ensure_building_blocker_caches() -> void:
	if _wall_blocker_cache_version != _route_blocker_version:
		_rebuild_wall_blocker_cache()


## Rebuilds both blocker caches from the live entity list (lazy; versioned).
func _rebuild_wall_blocker_cache() -> void:
	_wall_blocker_cache.clear()
	_building_blocker_cache.clear()
	_wall_blocker_obbs = PackedFloat32Array()
	_building_blocker_obbs = PackedFloat32Array()
	_wall_blocker_cache_version = _route_blocker_version
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null:
			continue
		if definition.blocks_movement:
			# Open gates let every unit pass, including enemies; closed/opening/
			# closing gates block everyone. Breached walls/gates never block.
			if definition.is_gate and is_gate_open(building.entity_id):
				continue
			if not SiegeRules.blocks_movement(
				definition, building.get_health(), building.get_max_health()
			):
				continue
			_wall_blocker_cache.append(building)
			_append_building_obb(_wall_blocker_obbs, building)
		elif _definition_blocks_land_units(definition):
			_building_blocker_cache.append(building)
			_append_building_obb(_building_blocker_obbs, building)
	_all_blocker_obbs = _wall_blocker_obbs.duplicate()
	_all_blocker_obbs.append_array(_building_blocker_obbs)


## Unified movement blocker for [param domain]: land units are blocked by
## walls, natural obstacles (trees/rocks/bushes/wood piles) and water; ships
## are blocked by everything that is not navigable water (lake, pond or ocean;
## fish shoals never block).
func is_position_blocked_for_unit(
	x: float, z: float, radius: float = UNIT_BODY_RADIUS, domain: StringName = &"land"
) -> bool:
	_ensure_building_blocker_caches()
	if _blocked_by_obb_flat(_all_blocker_obbs, x, z, radius):
		return true
	var definition: MapDefinition = get_map_definition()
	if domain == &"naval":
		if definition == null:
			return true
		return not TerrainShape.is_naval_water(definition, x, z, SHIP_WATER_MARGIN)
	if is_position_blocked_by_natural_obstacle(x, z, radius):
		return true
	if definition == null:
		return false
	if TerrainShape.is_water(definition, x, z, -0.25):
		return true
	return TerrainShape.is_terrain_blocked(definition, x, z, -maxf(radius, 0.0))


## True when (x, z) falls inside a mountain core expanded by [param radius].
func _is_mountain_blocked(x: float, z: float, radius: float = 0.0) -> bool:
	var definition: MapDefinition = get_map_definition()
	if definition == null:
		return false
	return TerrainShape.is_terrain_blocked(definition, x, z, -maxf(radius, 0.0))


# --- Natural obstacle spatial grid ------------------------------------------

func _clear_natural_obstacle_grid() -> void:
	_natural_obstacle_grid.clear()
	_natural_obstacle_cells.clear()


## Inserts, updates or removes [param node] in the spatial obstacle grid based
## on its current stage/carried state. O(1) per node; called only on spawn,
## stage change and removal, never per movement step.
func _sync_natural_obstacle_node(node: ResourceNodeEntity) -> void:
	if node == null or not is_instance_valid(node):
		return
	_invalidate_routes()
	var node_id: int = node.entity_id
	if _natural_obstacle_cells.has(node_id):
		var old_cell: Vector2i = _natural_obstacle_cells[node_id] as Vector2i
		var old_bucket: Array = _natural_obstacle_grid.get(old_cell, []) as Array
		old_bucket.erase(node_id)
		if old_bucket.is_empty():
			_natural_obstacle_grid.erase(old_cell)
		_natural_obstacle_cells.erase(node_id)
	if not node.blocks_land_movement():
		return
	var cell: Vector2i = NaturalObstacleRules.cell_for(node.global_position.x, node.global_position.z)
	var bucket: Array = _natural_obstacle_grid.get(cell, []) as Array
	if not _natural_obstacle_grid.has(cell):
		_natural_obstacle_grid[cell] = bucket
	bucket.append(node_id)
	_natural_obstacle_cells[node_id] = cell


func _remove_natural_obstacle_node(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	var node_id: int = node.entity_id
	if not _natural_obstacle_cells.has(node_id):
		return
	_invalidate_routes()
	var old_cell: Vector2i = _natural_obstacle_cells[node_id] as Vector2i
	var bucket: Array = _natural_obstacle_grid.get(old_cell, []) as Array
	bucket.erase(node_id)
	if bucket.is_empty():
		_natural_obstacle_grid.erase(old_cell)
	_natural_obstacle_cells.erase(node_id)


## True when a land-unit circle of [param radius] centred at (x, z) overlaps a
## static natural obstacle. Uses the spatial grid and only touches the cells
## within radius + max obstacle radius (typically 1-4 buckets), never a full scan.
func is_position_blocked_by_natural_obstacle(
	x: float, z: float, radius: float = UNIT_BODY_RADIUS
) -> bool:
	if _natural_obstacle_grid.is_empty():
		return false
	var safe_radius: float = maxf(radius, 0.0)
	var cells: Rect2i = NaturalObstacleRules.cell_range_for(x, z, safe_radius)
	for cell_y: int in range(cells.position.y, cells.end.y):
		for cell_x: int in range(cells.position.x, cells.end.x):
			var bucket: Variant = _natural_obstacle_grid.get(Vector2i(cell_x, cell_y))
			if bucket == null:
				continue
			for raw_id: Variant in bucket as Array:
				var node_id: int = int(raw_id)
				var entity: Node3D = _entities.get(node_id) as Node3D
				if entity == null or not is_instance_valid(entity) or not (entity is ResourceNodeEntity):
					continue
				var node: ResourceNodeEntity = entity as ResourceNodeEntity
				if not node.blocks_land_movement():
					continue
				var obstacle_radius: float = node.get_blocking_radius()
				if obstacle_radius <= 0.0:
					continue
				if NaturalObstacleRules.circle_overlaps(
					x, z, safe_radius, node.global_position.x, node.global_position.z, obstacle_radius
				):
					return true
	return false


## Number of obstacle nodes currently registered in the spatial grid.
func get_natural_obstacle_count() -> int:
	return _natural_obstacle_cells.size()


## Number of occupied spatial grid buckets (used by performance tests).
func get_natural_obstacle_cell_count() -> int:
	return _natural_obstacle_grid.size()


## Resolves [param desired_xz] to the nearest reachable point for a body of
## [param unit_radius] in [param domain]. Inside water/wall/building/natural
## obstacle/mountain/outside bounds is clamped by deterministic ring search
## (0.4 m steps) and, if still blocked, the planner's nearest passable cell.
## [param from_xz] is the request origin (kept for API completeness/telemetry).
func resolve_reachable_destination(
	from_xz: Vector2,
	desired_xz: Vector2,
	unit_radius: float = UNIT_BODY_RADIUS,
	domain: StringName = &"land"
) -> Vector3:
	var radius: float = maxf(unit_radius, 0.0)
	var desired: Vector2 = _clamp_xz_to_bounds(desired_xz, MOVE_BOUNDS_INSET)
	if _is_reachable_point(desired.x, desired.y, radius, domain):
		return Vector3(desired.x, 0.0, desired.y)
	for ring_index: int in range(1, 25):
		var ring_radius: float = float(ring_index) * 0.4
		var steps: int = 12
		for step: int in range(steps):
			var angle: float = TAU * float(step) / float(steps)
			var candidate := Vector2(
				desired.x + cos(angle) * ring_radius,
				desired.y + sin(angle) * ring_radius
			)
			if not _is_reachable_point(candidate.x, candidate.y, radius, domain):
				continue
			return Vector3(candidate.x, 0.0, candidate.y)
	# Bounded grid fallback: nearest passable cell center to the desired point.
	if get_bounds().size.x > 0.0:
		var planner: RoutePlanner = _get_route_planner(radius, domain)
		var cell: Vector2i = planner.nearest_passable_cell(
			planner.world_to_cell(desired), 48
		)
		if cell.x >= 0:
			var cell_point: Vector2 = planner.cell_to_world(cell)
			if _is_reachable_point(cell_point.x, cell_point.y, radius, domain):
				return Vector3(cell_point.x, 0.0, cell_point.y)
	return Vector3(desired.x, 0.0, desired.y)


func _clamp_xz_to_bounds(point: Vector2, inset: float) -> Vector2:
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return point
	var safe_inset: float = clampf(inset, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	return Vector2(
		clampf(point.x, bounds.position.x + safe_inset, bounds.end.x - safe_inset),
		clampf(point.y, bounds.position.y + safe_inset, bounds.end.y - safe_inset)
	)


func _is_reachable_point(x: float, z: float, radius: float, domain: StringName) -> bool:
	var bounds: Rect2 = get_bounds()
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		var safe_inset: float = clampf(
			MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45
		)
		if (
			x < bounds.position.x + safe_inset - 0.001
			or x > bounds.end.x - safe_inset + 0.001
			or z < bounds.position.y + safe_inset - 0.001
			or z > bounds.end.y - safe_inset + 0.001
		):
			return false
	return not is_position_blocked_for_unit(x, z, radius, domain)


## Legacy land-only entry point; delegates to resolve_reachable_destination.
func resolve_land_move_destination(target: Vector3, radius: float = UNIT_BODY_RADIUS) -> Vector3:
	var desired := Vector2(target.x, target.z)
	var resolved: Vector3 = resolve_reachable_destination(
		desired, desired, radius, &"land"
	)
	return Vector3(resolved.x, target.y, resolved.z)


func _is_land_destination_blocked(x: float, z: float, radius: float) -> bool:
	return (
		is_position_blocked_by_wall(x, z, radius)
		or is_position_blocked_by_building(x, z, radius)
		or is_position_blocked_by_natural_obstacle(x, z, radius)
		or is_water_position(x, z, -0.25)
		or _is_mountain_blocked(x, z, radius)
	)


func snap_unit_to_ground(unit: SkirmishUnitEntity) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var bounds: Rect2 = get_bounds()
	var pos: Vector3 = unit.global_position
	var clamped_x: float = pos.x
	var clamped_z: float = pos.z
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		var inset: float = clampf(MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
		clamped_x = clampf(clamped_x, bounds.position.x + inset, bounds.end.x - inset)
		clamped_z = clampf(clamped_z, bounds.position.y + inset, bounds.end.y - inset)
	if unit.is_naval():
		unit.global_position = Vector3(clamped_x, get_water_level(), clamped_z)
	else:
		unit.global_position = Vector3(
			clamped_x, _ground_height_at(clamped_x, clamped_z), clamped_z
		)
	unit.mark_ground_anchor(clamped_x, clamped_z)


func deposit_resource(player_id: int, kind: StringName, amount: int) -> void:
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or amount <= 0:
		return
	inventory.add(kind, amount)


## Banks a genuine worker gather/field/fish delivery and records it in the
## player's cumulative match gather totals. Raw [method deposit_resource]
## grants stay untracked (test/admin stocking).
func deposit_gathered_resource(player_id: int, kind: StringName, amount: int) -> void:
	if amount <= 0:
		return
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null:
		return
	inventory.add(kind, amount)
	_record_resources_gathered(player_id, kind, amount)


## True when [param building] is an alive, completed Market or Bazaar. Trader
## Workers may only deposit cargo at these buildings (ownership is checked by
## the caller/drop-off resolver).
func can_trader_deliver_to(building: BuildingEntity) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not building.is_alive() or not building.is_constructed() or building.definition == null:
		return false
	return TRADER_DROPOFF_BUILDING_IDS.has(building.definition.building_id)


## Entity ids of [param player_id]'s alive completed Markets/Bazaars, in
## deterministic entity order. Used by trader UI/diagnostics and tests.
func get_trader_dropoff_ids(player_id: int) -> Array[int]:
	var ids: Array[int] = []
	for building: BuildingEntity in get_buildings(player_id):
		if can_trader_deliver_to(building):
			ids.append(building.entity_id)
	ids.sort()
	return ids


## Emits the missing-Market/Bazaar hint for [param player_id], throttled per
## player to at most once per [constant TRADER_DROPOFF_FEEDBACK_INTERVAL_SECONDS].
func notify_trader_missing_dropoff(player_id: int, worker_id: int = 0) -> void:
	var now: float = _world_sim_time
	var last: float = float(_trader_dropoff_feedback_times.get(player_id, -INF))
	if last > -INF and now - last < TRADER_DROPOFF_FEEDBACK_INTERVAL_SECONDS:
		return
	_trader_dropoff_feedback_times[player_id] = now
	_emit_feedback(player_id, TRADER_MISSING_DROPOFF_MESSAGE, true)


## Authoritative Trader deposit at a completed own Market/Bazaar. Deposits the
## worker's carried cargo atomically and clears it on success.
## Conversion rule: for wood/stone/food N, gold_base = floor(N * 0.5),
## resource_kept = N - gold_base (odd unit stays resource) and
## gold_added = max(0, roundi(gold_base * trader.trade_bonus_multiplier)).
## Gold cargo is banked 1:1 as gold_amount (no conversion and no trade bonus;
## resource_amount is 0 so resource_amount + gold_amount is the total banked).
## Nation/passive gold-income multipliers are NOT applied to this deposit.
## Returns {ok, reason, resource_kind, resource_amount, gold_amount}.
func deposit_trader_cargo(worker: SkirmishUnitEntity, building: BuildingEntity) -> Dictionary:
	var rejected: Dictionary = {
		"ok": false, "reason": &"trader_requires_market",
		"resource_kind": &"", "resource_amount": 0, "gold_amount": 0,
	}
	if (
		worker == null or not is_instance_valid(worker) or not worker.is_alive()
		or not worker.is_worker() or not worker.is_trader_worker()
	):
		rejected["reason"] = &"not_trader"
		return rejected
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or not building.is_constructed() or building.owner_player_id != worker.owner_player_id
		or not can_trader_deliver_to(building)
	):
		return rejected
	var kind: StringName = worker.get_carried_kind()
	var amount: int = worker.get_carried_amount()
	if amount <= 0 or kind == &"":
		rejected["reason"] = &"nothing_carried"
		return rejected
	if building.definition == null or not building.definition.accepts_dropoff(kind):
		rejected["reason"] = &"incompatible_cargo"
		return rejected
	var inventory: ResourceInventory = _economies.get(worker.owner_player_id) as ResourceInventory
	if inventory == null:
		rejected["reason"] = &"no_economy"
		return rejected
	var kept_kind: StringName = kind
	var kept_amount: int = 0
	var gold_added: int = 0
	if kind == ResourceInventory.GOLD:
		# Gold cargo stays gold 1:1: it is reported entirely as gold_amount so
		# resource_amount + gold_amount always equals the total banked value.
		kept_amount = 0
		gold_added = amount
		inventory.add(ResourceInventory.GOLD, gold_added)
		_record_resources_gathered(worker.owner_player_id, ResourceInventory.GOLD, gold_added)
	else:
		var gold_base: int = int(floor(float(amount) * 0.5))
		kept_amount = amount - gold_base
		var trade_bonus: float = 1.0
		var spec: WorkerSpecializationDefinition = worker.get_specialization_definition()
		if spec != null:
			trade_bonus = SkirmishTechBonuses.get_trade_bonus_multiplier(spec)
		gold_added = maxi(0, roundi(float(gold_base) * trade_bonus))
		if kept_amount > 0:
			inventory.add(kept_kind, kept_amount)
			_record_resources_gathered(worker.owner_player_id, kept_kind, kept_amount)
		if gold_added > 0:
			inventory.add(ResourceInventory.GOLD, gold_added)
			_record_resources_gathered(worker.owner_player_id, ResourceInventory.GOLD, gold_added)
	if gold_added > 0:
		gold_changed.emit(worker.owner_player_id, inventory.get_amount(ResourceInventory.GOLD))
	worker.clear_carried()
	var building_name: String = building.get_display_name()
	if kind == ResourceInventory.GOLD:
		_emit_feedback(
			worker.owner_player_id,
			"Trader delivered %d gold at the %s." % [gold_added, building_name],
			false
		)
	elif gold_added > 0:
		_emit_feedback(
			worker.owner_player_id,
			"Trader delivered %d %s and %d gold at the %s." % [
				kept_amount, _resource_kind_label(kept_kind), gold_added, building_name,
			],
			false
		)
	else:
		_emit_feedback(
			worker.owner_player_id,
			"Trader delivered %d %s at the %s." % [
				kept_amount, _resource_kind_label(kept_kind), building_name,
			],
			false
		)
	trader_cargo_deposited.emit(
		worker.owner_player_id, worker.entity_id, building.entity_id,
		kept_kind, kept_amount, gold_added
	)
	return {
		"ok": true, "reason": &"",
		"resource_kind": kept_kind, "resource_amount": kept_amount,
		"gold_amount": gold_added,
	}


## Grows a mature sapling into a normal standing tree: registers its land
## obstacle, expels overlapping units, refreshes visuals and reports feedback.
func _mature_sapling_node(node: ResourceNodeEntity) -> void:
	if node == null or not is_instance_valid(node) or _entities.get(node.entity_id) != node:
		return
	if not node.mature_sapling():
		return
	var owner_id: int = node.get_owner_player_id()
	var planter_id: int = int(_sapling_planters.get(node.entity_id, 0))
	_sapling_planters.erase(node.entity_id)
	var variant: StringName = node.get_variant()
	var ground_pos: Vector3 = _ground_position(node.global_position)
	var blocking_radius: float = node.get_blocking_radius()
	_sync_natural_obstacle_node(node)
	_push_units_out_of_obstacle(ground_pos.x, ground_pos.z, blocking_radius)
	if planter_id > 0:
		_emit_feedback(planter_id, TreePlantingRules.get_matured_feedback(variant), false)
	sapling_matured.emit(node.entity_id, ground_pos, variant)
	EventBus.publish(&"sapling_matured", {
		"node_id": node.entity_id, "owner_player_id": owner_id,
		"planter_player_id": planter_id,
		"variant": variant, "position": ground_pos,
	})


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
		_sync_natural_obstacle_node(node)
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
	_remove_natural_obstacle_node(node)
	_sapling_planters.erase(node.entity_id)
	_unregister_entity(node.entity_id, node)
	entity_removed.emit(node.entity_id)
	node.queue_free()


## Fells a tree exactly once: emits tree_felled before removal, removes the
## tree, spawns a Log Pile at the same ground position carrying the species
## wood yield, and retargets every gatherer/deliverer of the tree to the pile.
## Returns the spawned log pile (null when the node is not a registered tree).
## Pushes every land unit overlapping a newly created circular natural
## obstacle to the nearest point outside its blocking radius + body radius.
func _push_units_out_of_obstacle(x: float, z: float, obstacle_radius: float) -> void:
	if obstacle_radius <= 0.0:
		return
	var minimum: float = obstacle_radius + UNIT_BODY_RADIUS + 0.05
	var minimum_sq: float = minimum * minimum
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var dx: float = unit.global_position.x - x
		var dz: float = unit.global_position.z - z
		var distance_sq: float = dx * dx + dz * dz
		if distance_sq >= minimum_sq:
			continue
		var distance: float = sqrt(distance_sq)
		var dir_x: float = 1.0
		var dir_z: float = 0.0
		if distance > 0.0001:
			dir_x = dx / distance
			dir_z = dz / distance
		var pushed := Vector3(x + dir_x * minimum, unit.global_position.y, z + dir_z * minimum)
		pushed = _clamp_to_bounds(pushed, MOVE_BOUNDS_INSET)
		unit.global_position = Vector3(pushed.x, _ground_height_at(pushed.x, pushed.z), pushed.z)
		var cleared: Array[Vector3] = []
		unit.set_move_via(cleared)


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
	_remove_natural_obstacle_node(node)
	_unregister_entity(tree_id, node)
	entity_removed.emit(tree_id)
	node.queue_free()
	var log_pile: ResourceNodeEntity = null
	if wood_amount > 0:
		log_pile = _spawn_resource_node(&"logs", wood_amount, Vector2(ground_pos.x, ground_pos.z), variant)
		# The falling tree becomes a wider log pile; never leave its chopper
		# standing inside the new blocking footprint (1x1 tree -> logs radius).
		_push_units_out_of_obstacle(
			ground_pos.x, ground_pos.z, log_pile.get_blocking_radius() if log_pile != null else 0.0
		)
		for unit: SkirmishUnitEntity in _unit_entities:
			if not is_instance_valid(unit):
				continue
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
		for carrier: SkirmishUnitEntity in _unit_entities:
			if is_instance_valid(carrier) and carrier.get_carried_sheep_id() == node.entity_id:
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
func report_harvest_strikes(
	node: ResourceNodeEntity,
	strikes: int,
	source_position: Vector3 = Vector3.INF,
	source_entity_id: int = 0
) -> void:
	if node == null or not is_instance_valid(node) or strikes <= 0:
		return
	if _entities.get(node.entity_id) != node:
		return
	if (
		node.is_live_animal() and node.is_wild() and is_finite(source_position.x)
		and is_finite(source_position.z)
	):
		node.note_threat(source_position, source_entity_id)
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
	_sync_natural_obstacle_node(node)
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
	_invalidate_routes()
	var completion_owner: int = building.owner_player_id
	var chain_builders: Array[SkirmishUnitEntity] = _collect_builders_of(building.entity_id)
	_clear_builders_of(building.entity_id)
	_push_units_out_of_completed_wall(building)
	_continue_wall_chains(chain_builders, building.entity_id)
	if building.definition != null and building.definition.is_bridge:
		# Bridges belong to nobody once finished (neutral, but destructible).
		building.owner_player_id = 0
		building.set_selected(false)
	_emit_population_changed(completion_owner)
	if building.is_field():
		if building.get_field_state() == null:
			building.ensure_field_state(true)
		var field_state: FieldState = building.get_field_state()
		if field_state != null:
			field_state.fill()
			building.apply_field_visual(field_state.get_state())
			_field_depletion_notified.erase(building.entity_id)
	_invalidate_passive_income()
	building_completed.emit(building)
	_emit_feedback(completion_owner, "%s completed." % building.get_display_name(), false)


func _on_unit_died(unit: SkirmishUnitEntity) -> void:
	if unit == null or _entities.get(unit.entity_id) != unit:
		return
	var death_owner_id: int = unit.owner_player_id
	var death_position: Vector3 = unit.global_position
	_clear_auto_attack(unit.entity_id)
	_clear_command_layer(unit.entity_id)
	_blocked_attack_time.erase(unit.entity_id)
	_wall_chain_queues.erase(unit.entity_id)
	_ship_passengers.erase(unit.entity_id)
	_detach_worker_from_repairs(unit.entity_id, &"worker_died")
	_combat_resolver.remove_unit(unit.entity_id)
	_drop_carried_sheep(unit)
	if _conversion_service != null:
		_conversion_service.notify_unit_removed(unit.entity_id)
	_clear_attackers_of(unit.entity_id)
	unit.set_selected(false)
	var was_hero: bool = unit.has_meta(&"is_hero")
	var dead_hero_id: StringName = &""
	var dead_hero_owner: int = unit.owner_player_id
	var dead_hero_name: String = unit.get_display_name()
	if was_hero:
		var raw_hero_id: Variant = unit.get_meta(&"hero_id", &"")
		if raw_hero_id is StringName:
			dead_hero_id = raw_hero_id as StringName
		elif raw_hero_id is String:
			dead_hero_id = StringName(raw_hero_id as String)
		if is_heroes_enabled():
			# No free automatic respawn: the hero waits for a paid Town Center recall.
			_fallen_heroes[dead_hero_owner] = dead_hero_id
			if _hero_rpg_service != null:
				_hero_rpg_service.drop_hero_relics(dead_hero_owner, _ground_position(death_position))
			_emit_feedback(
				dead_hero_owner,
				"%s has fallen — recall at the Town Center." % dead_hero_name,
				false
			)
	_unregister_entity(unit.entity_id, unit)
	entity_removed.emit(unit.entity_id)
	_emit_population_changed(unit.owner_player_id)
	_apply_death_morale_shock(death_owner_id, death_position, unit.entity_id, was_hero)
	unit.queue_free()
	if was_hero and _is_match_live():
		hero_died.emit(dead_hero_owner, dead_hero_id)
		_refresh_eliminations_and_victory()
		return
	_refresh_eliminations_and_victory()


func _on_building_died(building: BuildingEntity) -> void:
	if building == null or _entities.get(building.entity_id) != building:
		return
	var building_owner_id: int = building.owner_player_id
	var building_position: Vector3 = building.global_position
	_invalidate_routes()
	_wall_breach_states.erase(building.entity_id)
	_gate_states.erase(building.entity_id)
	_gate_progress.erase(building.entity_id)
	_clear_attackers_of(building.entity_id)
	_stop_repair_crew_of(building.entity_id, true)
	_building_placement_costs.erase(building.entity_id)
	_upgrade_paid_costs.erase(building.entity_id)
	_production_service.clear(building.entity_id)
	_on_garrison_host_destroyed(building.entity_id)
	if _rally_points.has(building.entity_id):
		_rally_points.erase(building.entity_id)
		rally_point_changed.emit(building.entity_id, Vector3.INF)
	_tower_cooldowns.erase(building.entity_id)
	_field_depletion_notified.erase(building.entity_id)
	building.cancel_upgrade()
	building.set_selected(false)
	_unregister_entity(building.entity_id, building)
	entity_removed.emit(building.entity_id)
	if building.owner_player_id > 0:
		_emit_population_changed(building.owner_player_id)
		_apply_death_morale_shock(building_owner_id, building_position, building.entity_id, false)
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
	for unit: SkirmishUnitEntity in _unit_entities.duplicate():
		if not is_instance_valid(unit):
			continue
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_BUILD and unit.get_task_target_id() == building_entity_id:
			unit.order_stop()


func _consume_worker_for_drill(worker: SkirmishUnitEntity) -> void:
	# No death event: the Worker leaves the roster alive to become a soldier.
	_clear_auto_attack(worker.entity_id)
	_wall_chain_queues.erase(worker.entity_id)
	_detach_worker_from_repairs(worker.entity_id, &"worker_consumed")
	_blocked_attack_time.erase(worker.entity_id)
	_combat_resolver.remove_unit(worker.entity_id)
	if _conversion_service != null:
		_conversion_service.notify_unit_removed(worker.entity_id)
	_clear_attackers_of(worker.entity_id)
	_drop_carried_sheep(worker)
	worker.order_stop()
	worker.set_selected(false)
	_unregister_entity(worker.entity_id, worker)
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
		&"repair_in_progress":
			return "That building is being repaired."
		&"no_upgrade":
			return "That building cannot be upgraded."
		&"age_locked":
			return _age_locked_message(target_id)
		&"not_enough_resources":
			return "Not enough resources to upgrade."
		&"invalid_option":
			return "That upgrade is not available for this building."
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
	for unit: SkirmishUnitEntity in _unit_entities.duplicate():
		if not is_instance_valid(unit):
			continue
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
	_clear_command_layer(unit.entity_id)
	_blocked_attack_time.erase(unit.entity_id)
	_drop_carried_sheep(unit)
	unit.set_owner_player_id(new_owner_player_id)
	_clear_attackers_of(unit.entity_id)
	if previous_owner != new_owner_player_id:
		_invalidate_passive_income()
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
			"elapsed_seconds": get_match_elapsed_seconds(),
			"team_scores": {},
			"sudden_death": false,
		}
	_clear_all_garrisons(&"match_ended")
	_drop_all_carried_sheep()
	match_ended.emit(winner_player_id)


# --- Territory, match clock, score and timer victory (P0-04) ----------------

## Places deterministic capture sites (derived from spawn layout/bounds) when
## territory is enabled. Legacy worlds stay inert: no sites, no timer, no score.
func _setup_territory() -> void:
	var options: Dictionary = get_territory_options()
	_territory_service.configure(self, bool(options[TerritoryService.OPTION_ENABLED]), options)
	_invalidate_passive_income()
	if not _territory_service.is_enabled():
		return
	var spawns: Array[Vector3] = []
	for player_id: int in _active_player_ids:
		spawns.append(_spawn_position_for_player(player_id))
	var occupied: Array[Vector3] = []
	for node_entity: ResourceNodeEntity in _resource_node_entities:
		occupied.append(node_entity.global_position)
	for building_entity: BuildingEntity in _building_entities:
		occupied.append(building_entity.global_position)
	var definitions: Array[CaptureSiteDefinition] = _territory_service.get_definitions()
	var capacity: int = 0
	if _map != null and _map.has_method("get_player_capacity"):
		var raw_capacity: Variant = _map.call("get_player_capacity")
		if raw_capacity is int or raw_capacity is float:
			capacity = int(raw_capacity)
	if capacity <= 0:
		var map_definition: MapDefinition = get_map_definition()
		if map_definition != null:
			capacity = map_definition.player_capacity
	var site_count: int = mini(
		TerritoryPlacement.site_count_for_player_capacity(capacity),
		definitions.size()
	)
	var selected_definitions: Array[CaptureSiteDefinition] = []
	for index: int in range(site_count):
		selected_definitions.append(definitions[index])
	var placed: Array[Dictionary] = TerritoryPlacement.place_sites(
		selected_definitions,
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
	_invalidate_passive_income()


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


## Seconds elapsed since [method start_match] while the match was live. Tracked
## for match duration/statistics in every match (territory on or off); elapsed
## time never ends a match.
func get_match_elapsed_seconds() -> float:
	if _territory_service.is_enabled():
		return _territory_service.get_elapsed_seconds()
	return _match_elapsed_seconds


## Unlimited sentinel: always 0.0 (no match time limit; never means "expired").
func get_match_time_remaining() -> float:
	return TerritoryVictoryRules.UNLIMITED_TIME_LIMIT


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


## Cumulative authoritative resources gathered/banked by [param player_id]
## this match: worker gathers/field/fish deliveries, passive building/trade
## income, Trader conversion proceeds and territory income. Starting grants,
## refunds, carried-cargo returns and raw [method deposit_resource] grants are
## excluded. Returns a fresh copy; unknown players get zeroed totals.
func get_match_resources_gathered(player_id: int) -> Dictionary:
	var stored: Variant = _resources_gathered.get(player_id)
	if stored is Dictionary:
		return (stored as Dictionary).duplicate(true)
	return _zero_gathered_resources()


func _zero_gathered_resources() -> Dictionary:
	var totals: Dictionary = {}
	for kind: StringName in GATHERED_RESOURCE_KINDS:
		totals[String(kind)] = 0
	return totals


## Adds one positive authoritative resource credit to [param player_id]'s
## match totals. Ignores non-positive amounts, unknown players/kinds.
func _record_resources_gathered(player_id: int, kind: StringName, amount: int) -> void:
	if amount <= 0 or not is_active_player(player_id):
		return
	var key: String = String(kind)
	if not GATHERED_RESOURCE_KINDS.has(kind):
		return
	if not _resources_gathered.has(player_id):
		_resources_gathered[player_id] = _zero_gathered_resources()
	var bucket: Dictionary = _resources_gathered[player_id] as Dictionary
	bucket[key] = int(bucket.get(key, 0)) + amount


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
				_record_resources_gathered(player_id, kind, amount)


func _on_capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int) -> void:
	_invalidate_passive_income()
	if (
		_hero_rpg_service != null and is_heroes_enabled()
		and owner_team > 0 and owner_team == capturing_team
		and _is_match_live()
	):
		var team_players: Array[int] = []
		for player_id: int in _active_player_ids:
			if get_player_team(player_id) == owner_team:
				team_players.append(player_id)
		team_players.sort()
		for player_id: int in team_players:
			_hero_rpg_service.award_hero_xp(
				player_id, HeroRpgRules.XP_SITE_CAPTURE, HeroRpgRules.SOURCE_SITE_CAPTURE
			)
	capture_site_owner_changed.emit(site_id, owner_team, capturing_team)


func _on_capture_site_contested_changed(site_id: StringName, contested: bool) -> void:
	_invalidate_passive_income()
	capture_site_contested_changed.emit(site_id, contested)


func _on_territory_score_changed(team_id: int, score: float) -> void:
	match_score_changed.emit(team_id, score)


## Legacy hook kept for signal wiring: unlimited matches never emit a warning.
func _on_territory_time_warning(_seconds_remaining: float) -> void:
	pass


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
		_invalidate_passive_income()
		_fallen_heroes.erase(player_id)
		_clear_garrisons_for_player(player_id, &"owner_eliminated")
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
	for unit: SkirmishUnitEntity in _unit_entities:
		if is_instance_valid(unit) and unit.owner_player_id == player_id and unit.is_alive():
			return true
	for building: BuildingEntity in _building_entities:
		if is_instance_valid(building) and building.owner_player_id == player_id and building.is_alive():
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
	for unit: SkirmishUnitEntity in _unit_entities:
		if unit.owner_player_id != player_id or not unit.is_alive() or not is_hero_unit(unit):
			continue
		if best_id == 0 or unit.entity_id < best_id:
			best_id = unit.entity_id
	return get_unit_by_id(best_id) if best_id > 0 else null


## Deprecated: fallen heroes no longer respawn on a free timer. Kept for
## callers/tests that still query it; always returns 0.0.
func get_hero_respawn_remaining(_player_id: int) -> float:
	return 0.0


## True only when heroes are enabled, the player is active and not eliminated,
## and a previously spawned hero is dead awaiting a paid Town Center recall.
func has_fallen_hero(player_id: int) -> bool:
	if not is_heroes_enabled() or not is_active_player(player_id):
		return false
	if is_player_eliminated(player_id) or not _is_match_live():
		return false
	if not _fallen_heroes.has(player_id):
		return false
	return get_hero_unit(player_id) == null


## Hero id of [param player_id]'s fallen hero (empty when none is fallen).
func get_fallen_hero_id(player_id: int) -> StringName:
	if not has_fallen_hero(player_id):
		return &""
	var raw_id: Variant = _fallen_heroes.get(player_id, &"")
	if raw_id is StringName:
		return raw_id as StringName
	if raw_id is String:
		return StringName(raw_id as String)
	return &""


## Resources required to recall [param player_id]'s fallen hero at the Town
## Center ({"gold": int, "food": int}; positive amounts only, {} without a hero).
func get_hero_recall_cost(player_id: int) -> Dictionary:
	var definition: HeroDefinition = get_player_hero_definition(player_id)
	if definition == null:
		return {}
	return definition.get_recall_cost()


## Side-effect-free Town Center recall gate. See [method request_recall_hero].
func can_recall_hero(player_id: int) -> Dictionary:
	var definition: HeroDefinition = get_player_hero_definition(player_id)
	var result: Dictionary = {
		"ok": false,
		"reason": &"heroes_disabled",
		"cost": get_hero_recall_cost(player_id),
		"missing": {},
		"hero_id": definition.hero_id if definition != null else &"",
		"hero_name": definition.display_name if definition != null else "",
		"town_center_id": 0,
	}
	if not is_heroes_enabled():
		return result
	if not _is_match_live():
		result["reason"] = &"match_over"
		return result
	if not is_active_player(player_id) or is_player_eliminated(player_id):
		result["reason"] = &"eliminated"
		return result
	if get_hero_unit(player_id) != null:
		result["reason"] = &"hero_alive"
		return result
	if definition == null or not _fallen_heroes.has(player_id):
		result["reason"] = &"no_fallen_hero"
		return result
	var fallen_id: StringName = get_fallen_hero_id(player_id)
	if String(fallen_id).is_empty():
		result["reason"] = &"no_fallen_hero"
		return result
	result["hero_id"] = fallen_id
	var town_center: BuildingEntity = _find_completed_town_center(player_id)
	if town_center == null:
		result["reason"] = &"town_center_required"
		return result
	result["town_center_id"] = town_center.entity_id
	var cost: Dictionary = definition.get_recall_cost()
	var missing: Dictionary = {}
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null:
		missing = cost.duplicate()
	else:
		for kind: String in ["gold", "food"]:
			var amount: int = int(cost.get(kind, 0))
			if amount <= 0:
				continue
			var have: int = inventory.get_amount(StringName(kind))
			if have < amount:
				missing[kind] = amount - have
	if not missing.is_empty():
		result["reason"] = &"not_enough_resources"
		result["missing"] = missing
		return result
	if _find_hero_recall_position(town_center) == Vector3.INF:
		result["reason"] = &"no_space"
		return result
	result["ok"] = true
	result["reason"] = &""
	return result


## Recalls [param player_id]'s fallen hero beside their completed Town Center
## for [method get_hero_recall_cost], deducting the price atomically once.
func request_recall_hero(player_id: int) -> Dictionary:
	var validation: Dictionary = can_recall_hero(player_id)
	var result: Dictionary = validation.duplicate(true)
	result["entity_id"] = 0
	result["deducted"] = {}
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation.get("reason", &"") as StringName
		_emit_feedback(player_id, _hero_recall_error_message(reason), true)
		return result
	var town_center: BuildingEntity = _find_completed_town_center(player_id)
	var spot: Vector3 = Vector3.INF
	if town_center != null:
		spot = _find_hero_recall_position(town_center)
	if town_center == null or spot == Vector3.INF:
		result["ok"] = false
		result["reason"] = &"no_space"
		_emit_feedback(player_id, _hero_recall_error_message(&"no_space"), true)
		return result
	var cost: Dictionary = get_hero_recall_cost(player_id)
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.spend_cost(cost):
		result["ok"] = false
		result["reason"] = &"not_enough_resources"
		result["missing"] = cost.duplicate()
		_emit_feedback(player_id, _hero_recall_error_message(&"not_enough_resources"), true)
		return result
	var hero: SkirmishUnitEntity = _spawn_nation_hero_at(player_id, spot)
	if hero == null:
		inventory.refund_cost(cost)
		result["ok"] = false
		result["reason"] = &"no_space"
		_emit_feedback(player_id, _hero_recall_error_message(&"no_space"), true)
		return result
	result["ok"] = true
	result["reason"] = &""
	result["entity_id"] = hero.entity_id
	result["deducted"] = cost.duplicate()
	result["town_center_id"] = town_center.entity_id
	_emit_feedback(player_id, "%s recalled at the Town Center." % hero.get_display_name(), false)
	return result


func _hero_recall_error_message(reason: StringName) -> String:
	match reason:
		&"heroes_disabled":
			return "Heroes are not enabled in this match."
		&"match_over":
			return "The match is over."
		&"eliminated":
			return "Your nation has been eliminated."
		&"hero_alive":
			return "Your hero is still alive."
		&"no_fallen_hero":
			return "Your hero has not fallen."
		&"town_center_required":
			return "A completed Town Center is required to recall your hero."
		&"not_enough_resources":
			return "Not enough resources to recall your hero."
		&"no_space":
			return "No free space beside the Town Center to recall your hero."
	return "Cannot recall your hero right now."


func _find_completed_town_center(player_id: int) -> BuildingEntity:
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building):
			continue
		if building.owner_player_id != player_id or not building.is_alive():
			continue
		if not building.is_constructed() or building.definition == null:
			continue
		if building.definition.building_id != &"building.town_center":
			continue
		return building
	return null


## First walkable, free, in-bounds spot just outside [param town_center]'s
## footprint, or Vector3.INF when none exists.
func _find_hero_recall_position(town_center: BuildingEntity) -> Vector3:
	if town_center == null or not is_instance_valid(town_center):
		return Vector3.INF
	var center: Vector3 = town_center.global_position
	var half: Vector2 = town_center.get_footprint_half_extents()
	var base_distance: float = maxf(half.x, half.y) + 1.1
	for ring: float in [1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var offset_distance: float = base_distance * ring
			var candidate := Vector3(
				center.x + cos(angle) * offset_distance,
				center.y,
				center.z + sin(angle) * offset_distance
			)
			if _is_spawn_candidate_free(candidate):
				return Vector3(candidate.x, _ground_height_at(candidate.x, candidate.z), candidate.z)
	return Vector3.INF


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
	_clear_command_layer(hero.entity_id)
	_blocked_attack_time.erase(hero.entity_id)
	if hero.get_task() != SkirmishUnitEntity.TASK_IDLE:
		hero.order_stop()
	_ensure_building_blocker_caches()
	if not _building_blocker_cache.is_empty() or not _wall_blocker_cache.is_empty():
		if _push_unit_out_of_solid_buildings(hero, _collect_solid_blockers()):
			snap_unit_to_ground(hero)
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
	# Aimed shots must also respect siege-only walls/gates: report needs_siege
	# up-front (no cooldown spent) instead of firing a harmless projectile.
	var hero: SkirmishUnitEntity = get_unit_by_id(hero_entity_id)
	if hero != null and hero.is_alive() and hero.owner_player_id == player_id and is_hero_unit(hero):
		var hero_def: HeroDefinition = get_player_hero_definition(player_id)
		var aim: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(aim_direction)
		if (
			hero_def != null and aim != Vector3.ZERO
			and SkirmishHeroRangedRules.is_ready(
				_hero_ranged_service.get_cooldown_remaining(hero_entity_id)
			)
		):
			var target_id: int = _hero_ranged_service._select_target(
				player_id, hero, hero.global_position, aim, hero_def, aim_distance
			)
			var target: Node3D = get_entity_by_id(target_id)
			if target != null and _attack_blocked_by_siege_requirement(hero.definition, target):
				_emit_feedback(player_id, SIEGE_REQUIRED_MESSAGE, true)
				return HeroRangedAttackService.build_failure_result(&"needs_siege")
	return _hero_ranged_service.request_fire(player_id, hero_entity_id, aim_direction, aim_distance)


func _on_hero_ranged_shot_fired(shot: Dictionary) -> void:
	hero_ranged_shot_fired.emit(shot)


func _on_hero_ranged_shot_resolved(shot: Dictionary) -> void:
	hero_ranged_shot_resolved.emit(shot)


# --- Hero skills (thin delegates to HeroSkillService) -----------------------

func get_hero_skill_service() -> HeroSkillService:
	return _hero_skill_service


## Ordered HUD entries for [param player_id]'s hero skills ([] when unavailable).
func get_hero_skills(player_id: int) -> Array[Dictionary]:
	if _hero_skill_service == null:
		return []
	return _hero_skill_service.get_hero_skill_info(player_id)


func can_use_hero_skill(player_id: int, ability_id: StringName) -> Dictionary:
	if _hero_skill_service == null:
		return {
			"ok": false,
			"reason": HeroSkillRules.REASON_UNKNOWN_SKILL,
			"cooldown_remaining": 0.0,
		}
	return _hero_skill_service.can_use(player_id, ability_id)


func request_hero_skill(
	player_id: int,
	ability_id: StringName,
	target_position: Vector3 = Vector3.ZERO,
	aim_direction: Vector3 = Vector3.ZERO
) -> Dictionary:
	if _hero_skill_service == null:
		return HeroSkillService.build_failure_result(
			ability_id, HeroSkillRules.REASON_UNKNOWN_SKILL
		)
	return _hero_skill_service.request_skill(
		player_id, ability_id, target_position, aim_direction
	)


func is_hero_mounted(player_id: int) -> bool:
	return _hero_skill_service != null and _hero_skill_service.is_hero_mounted(player_id)


## Toggles Warhorse mount for [param player_id]. When [param hero_entity_id] is
## positive it must match the player's current living hero or the request is
## rejected with `no_hero`.
func request_hero_toggle_mount(player_id: int, hero_entity_id: int = 0) -> Dictionary:
	if hero_entity_id > 0:
		var hero: SkirmishUnitEntity = get_hero_unit(player_id)
		if hero == null or hero.entity_id != hero_entity_id:
			return HeroSkillService.build_failure_result(
				HeroSkillRules.ABILITY_WARHORSE, HeroSkillRules.REASON_NO_HERO
			)
	return request_hero_skill(player_id, HeroSkillRules.ABILITY_WARHORSE)


func _on_hero_skill_used(payload: Dictionary) -> void:
	hero_skill_used.emit(payload)


func _on_hero_mount_changed(player_id: int, mounted: bool) -> void:
	hero_mount_changed.emit(player_id, mounted)


# --- Hero RPG progression & relics (server-authoritative) --------------------

func get_hero_rpg_service() -> SkirmishHeroRpgService:
	return _hero_rpg_service


## Authoritative hero progression view for [param player_id] ({} without hero).
func get_hero_progression(player_id: int) -> Dictionary:
	if _hero_rpg_service == null:
		return {}
	return _hero_rpg_service.get_hero_progression(player_id)


func get_hero_level(player_id: int) -> int:
	if _hero_rpg_service == null:
		return 0
	return _hero_rpg_service.get_hero_level(player_id)


## Equipped/owned relic view for [param player_id] ({} without hero).
func get_hero_relic(player_id: int) -> Dictionary:
	if _hero_rpg_service == null:
		return {}
	return _hero_rpg_service.get_hero_relic(player_id)


## Human-readable effect summary for relic [param relic_id] ("" when unknown).
func get_relic_effect_summary(relic_id: StringName) -> String:
	if _hero_rpg_service == null:
		return ""
	return _hero_rpg_service.get_relic_effect_summary(relic_id)


## Human-readable active relic summary for [param player_id]'s hero.
func get_hero_relic_effect_summary(player_id: int) -> String:
	var relic_view: Dictionary = get_hero_relic(player_id)
	return str(relic_view.get("relic_summary", ""))


## Deterministic read-only snapshot of active neutral relic pickups.
func get_relic_pickups() -> Array[Dictionary]:
	if _hero_rpg_service == null:
		return []
	return _hero_rpg_service.get_relic_pickups()


## Validated relic pickup intent. See [SkirmishHeroRpgService.request_pickup_relic].
func request_pickup_relic(player_id: int, entity_id: int, hero_id: int = 0) -> Dictionary:
	if _hero_rpg_service == null:
		return {
			"ok": false, "reason": HeroRpgRules.REASON_HEROES_DISABLED,
			"entity_id": entity_id, "relic_id": &"", "relic_name": "",
			"relic_summary": "", "equipped": false, "slot_index": -1,
			"position": Vector3.ZERO,
		}
	return _hero_rpg_service.request_pickup_relic(player_id, entity_id, hero_id)


## Validated XP award. Only [HeroRpgRules.VALID_SOURCES] and living heroes.
func award_hero_xp(player_id: int, amount: int, source: StringName) -> Dictionary:
	if _hero_rpg_service == null:
		return {
			"ok": false, "reason": HeroRpgRules.REASON_HEROES_DISABLED,
			"player_id": player_id, "hero_id": &"", "source": source,
			"requested": amount, "gained": 0, "previous_level": 0, "level": 0,
			"levels_gained": 0, "xp": 0, "xp_to_next": 0, "total_xp": 0,
			"unlocked_abilities": [] as Array[StringName],
		}
	return _hero_rpg_service.award_hero_xp(player_id, amount, source)


func award_objective_xp(player_id: int, amount: int = -1) -> Dictionary:
	if _hero_rpg_service == null:
		return {
			"ok": false, "reason": HeroRpgRules.REASON_HEROES_DISABLED,
			"player_id": player_id, "hero_id": &"", "source": HeroRpgRules.SOURCE_OBJECTIVE,
			"requested": amount, "gained": 0, "previous_level": 0, "level": 0,
			"levels_gained": 0, "xp": 0, "xp_to_next": 0, "total_xp": 0,
			"unlocked_abilities": [] as Array[StringName],
		}
	return _hero_rpg_service.award_objective_xp(player_id, amount)


## Command-aura view for [param player_id] ({} without a hero); the radius
## already folds the Ancient Crown relic multiplier.
func get_hero_command_aura(player_id: int) -> Dictionary:
	if _hero_rpg_service == null or not _hero_rpg_service.has_player(player_id):
		return {}
	var modifiers: Dictionary = _hero_rpg_service.get_player_modifiers(player_id)
	return {
		"player_id": player_id,
		"radius": float(modifiers.get("command_aura_radius", 0.0)),
		"damage_multiplier": float(modifiers.get("command_aura_damage_multiplier", 1.0)),
		"morale_bonus": float(modifiers.get("command_aura_morale_bonus", 0.0)),
	}


## Effective ranged reach for [param player_id]'s hero definition (authored
## `ranged_range` plus the Storm Feather relic flat bonus in metres).
func get_hero_effective_ranged_range(player_id: int, definition: HeroDefinition) -> float:
	if definition == null:
		return 0.0
	var base_range: float = maxf(definition.ranged_range, 0.0)
	if _hero_rpg_service == null or not _hero_rpg_service.has_player(player_id):
		return base_range
	return maxf(base_range + _hero_rpg_service.get_relic_bonus(player_id, "ranged_range_bonus"), 0.0)


## Authoritative entity id allocator shared with relic pickups (pickups live in
## the same id space as units/buildings but are not scene entities).
func _allocate_pickup_entity_id() -> int:
	var entity_id: int = _next_entity_id
	_next_entity_id += 1
	return entity_id


func _on_hero_rpg_xp_changed(player_id: int, progression: Dictionary) -> void:
	hero_xp_changed.emit(player_id, progression)


func _on_hero_rpg_leveled_up(
	player_id: int, level: int, unlocked_abilities: Array[StringName]
) -> void:
	var hero: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero != null:
		_apply_hero_progression_to_unit(player_id, hero)
	var hero_name: String = "Hero"
	if hero != null:
		hero_name = hero.get_display_name()
	else:
		var definition: HeroDefinition = get_player_hero_definition(player_id)
		if definition != null and not definition.display_name.strip_edges().is_empty():
			hero_name = definition.display_name
	var message: String = "%s reached level %d." % [hero_name, level]
	if not unlocked_abilities.is_empty():
		var ability_names: Array[String] = []
		for ability_id: StringName in unlocked_abilities:
			ability_names.append(_hero_rpg_service.get_ability_display_name(ability_id))
		if not ability_names.is_empty():
			message += " Unlocked: %s." % ", ".join(ability_names)
	_emit_feedback(player_id, message, false)
	hero_leveled_up.emit(player_id, level, unlocked_abilities)


func _on_hero_rpg_relic_picked_up(player_id: int, relic_id: StringName, _entity_id: int) -> void:
	var relic: RelicDefinition = (
		_hero_rpg_service.get_relic_definition(relic_id) if _hero_rpg_service != null else null
	)
	var relic_name: String = relic.display_name if relic != null else String(relic_id)
	var summary: String = HeroRpgRules.summarize_bonuses(relic.get_bonuses()) if relic != null else ""
	var message: String = "Relic equipped: %s." % relic_name
	if not summary.is_empty():
		message += " %s." % summary
	_emit_feedback(player_id, message, false)
	var position: Vector3 = Vector3.ZERO
	var hero: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero != null:
		position = hero.global_position
	_invalidate_passive_income()
	hero_relic_picked_up.emit(player_id, relic_id, position)


func _on_hero_rpg_relic_dropped(
	player_id: int, relic_id: StringName, _entity_id: int, position: Vector3
) -> void:
	var relic: RelicDefinition = (
		_hero_rpg_service.get_relic_definition(relic_id) if _hero_rpg_service != null else null
	)
	var relic_name: String = relic.display_name if relic != null else String(relic_id)
	_emit_feedback(player_id, "Relic dropped: %s." % relic_name, false)
	_invalidate_passive_income()
	hero_relic_dropped.emit(player_id, relic_id, position)


func _on_hero_rpg_relic_effects_changed(player_id: int) -> void:
	_refresh_player_relic_effects(player_id)


func _refresh_player_relic_effects(player_id: int) -> void:
	if _hero_rpg_service == null or not _hero_rpg_service.has_player(player_id):
		return
	_invalidate_passive_income()
	var move_multiplier: float = _hero_rpg_service.get_relic_multiplier(player_id, "move_speed_multiplier")
	for unit: SkirmishUnitEntity in get_units(player_id):
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.has_method("set_relic_move_speed_multiplier"):
			unit.set_relic_move_speed_multiplier(move_multiplier)
	var hero: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero != null:
		_apply_hero_progression_to_unit(player_id, hero)
	for building: BuildingEntity in get_buildings(player_id):
		if building == null or not is_instance_valid(building) or building.definition == null:
			continue
		building.apply_resolved_stats(_resolve_building_stats_for(player_id, building.definition))


func _apply_hero_progression_to_unit(player_id: int, unit: SkirmishUnitEntity) -> void:
	if _hero_rpg_service == null or unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return
	var progression: Dictionary = _hero_rpg_service.get_hero_progression(player_id)
	if progression.is_empty():
		return
	var bonuses: Dictionary = progression.get("stat_bonuses", {}) as Dictionary
	unit.set_hero_level_bonuses(
		float(bonuses.get("max_health_bonus", 0.0)),
		float(bonuses.get("attack_damage_bonus", 0.0)),
		float(bonuses.get("armor_bonus", 0.0))
	)


func _spawn_relic_pickups() -> void:
	if not is_heroes_enabled() or _hero_rpg_service == null:
		return
	var spawn_points: Array[Vector3] = []
	for player_id: int in _active_player_ids:
		var spawn: Vector3 = _spawn_position_for_player(player_id)
		spawn_points.append(spawn)
		spawn_points.append(spawn + HERO_SPAWN_OFFSET)
	var used_positions: Array[Vector3] = []
	var index: int = 0
	for relic_id: StringName in _hero_rpg_service.get_unowned_relic_ids():
		var spot: Vector3 = _find_relic_pickup_position(index, spawn_points, used_positions)
		if spot == Vector3.INF:
			continue
		var pickup_id: int = _hero_rpg_service.spawn_relic_pickup(relic_id, spot)
		if pickup_id > 0:
			used_positions.append(spot)
			index += 1


## Deterministic dry-land relic placement inside the playable bounds, keeping
## clear of spawns, water, static blockers and other pickups.
func _find_relic_pickup_position(
	index: int, spawn_points: Array[Vector3], used_positions: Array[Vector3]
) -> Vector3:
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Vector3.INF
	var center: Vector2 = bounds.get_center()
	var half: Vector2 = bounds.size * 0.5
	var inner: Rect2 = bounds.grow(-1.5)
	var ring_fractions: Array[float] = [0.42, 0.58, 0.28, 0.70, 0.20, 0.50, 0.34, 0.64, 0.76, 0.14]
	for fraction: float in ring_fractions:
		for step: int in range(24):
			var angle: float = TAU * (float(step) / 24.0 + float(index) * 0.137)
			var x: float = center.x + cos(angle) * half.x * fraction
			var z: float = center.y + sin(angle) * half.y * fraction
			if _is_relic_spot_free(Vector2(x, z), inner, spawn_points, used_positions):
				return Vector3(x, _ground_height_at(x, z), z)
	for attempt: int in range(160):
		var grid_index: int = (attempt + index * 17) % 160
		var gx: float = bounds.position.x + (float(grid_index % 16) + 0.5) / 16.0 * bounds.size.x
		var gz: float = bounds.position.y + (float(grid_index / 16) + 0.5) / 10.0 * bounds.size.y
		if _is_relic_spot_free(Vector2(gx, gz), inner, spawn_points, used_positions):
			return Vector3(gx, _ground_height_at(gx, gz), gz)
	return Vector3.INF


func _is_relic_spot_free(
	point: Vector2, inner: Rect2, spawn_points: Array[Vector3], used_positions: Array[Vector3]
) -> bool:
	if not inner.has_point(point):
		return false
	if is_water_position(point.x, point.y, 0.45):
		return false
	if is_position_blocked_for_unit(point.x, point.y, 1.1, &"land"):
		return false
	for spawn: Vector3 in spawn_points:
		if Vector2(spawn.x - point.x, spawn.z - point.y).length() < HeroRpgRules.PICKUP_MIN_SPAWN_DISTANCE:
			return false
	for used: Vector3 in used_positions:
		if Vector2(used.x - point.x, used.z - point.y).length() < HeroRpgRules.PICKUP_MIN_SPACING:
			return false
	return true


func _get_hero_command_aura_damage_multiplier(
	player_id: int, source_unit: SkirmishUnitEntity
) -> float:
	if _hero_rpg_service == null or not _hero_rpg_service.has_player(player_id):
		return 1.0
	if source_unit == null or not is_instance_valid(source_unit):
		return 1.0
	var hero: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero == null or hero.entity_id == source_unit.entity_id:
		return 1.0
	var modifiers: Dictionary = _hero_rpg_service.get_player_modifiers(player_id)
	var radius: float = float(modifiers.get("command_aura_radius", 0.0))
	if radius <= 0.0:
		return 1.0
	if _planar_distance_xz(source_unit.global_position, hero.global_position) > radius:
		return 1.0
	var multiplier: float = float(modifiers.get("command_aura_damage_multiplier", 1.0))
	return multiplier if is_finite(multiplier) and multiplier > 0.0 else 1.0


func _apply_hero_lifesteal(source_unit: SkirmishUnitEntity, applied_damage: float) -> void:
	if source_unit == null or not is_instance_valid(source_unit) or not source_unit.is_alive():
		return
	if not is_hero_unit(source_unit) or _hero_rpg_service == null:
		return
	var owner_id: int = source_unit.owner_player_id
	if not _hero_rpg_service.has_player(owner_id):
		return
	var fraction: float = _hero_rpg_service.get_relic_bonus(owner_id, "lifesteal_fraction")
	if fraction <= 0.0 or not is_finite(fraction):
		return
	var state: UnitState = source_unit.get_state()
	if state != null and state.is_alive():
		state.heal(applied_damage * fraction)


func _award_hero_kill_xp(attacker_owner: int, target_owner: int, target_kind: StringName) -> void:
	if _hero_rpg_service == null or attacker_owner <= 0 or target_owner <= 0:
		return
	if attacker_owner == target_owner or not is_hostile(attacker_owner, target_owner):
		return
	if target_kind == &"unit":
		_hero_rpg_service.award_hero_xp(
			attacker_owner, HeroRpgRules.XP_KILL_UNIT, HeroRpgRules.SOURCE_KILL_UNIT
		)
	elif target_kind == &"building":
		_hero_rpg_service.award_hero_xp(
			attacker_owner, HeroRpgRules.XP_KILL_BUILDING, HeroRpgRules.SOURCE_KILL_BUILDING
		)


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
	if target is BuildingEntity:
		var target_building: BuildingEntity = target as BuildingEntity
		if target_building.definition != null and target_building.definition.is_bridge:
			return target_building.is_alive()
		var building_owner: int = target_building.owner_player_id
		if building_owner == 0 or building_owner == player_id:
			return false
		if not is_hostile(player_id, building_owner):
			return false
		return target_building.is_alive()
	if target is SkirmishUnitEntity:
		var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
		var unit_owner: int = target_unit.owner_player_id
		if unit_owner == 0 or unit_owner == player_id:
			return false
		if not is_hostile(player_id, unit_owner):
			return false
		return target_unit.is_alive()
	return false


func _get_target_body_radius(target: Node3D) -> float:
	if target is BuildingEntity:
		var half: Vector2 = (target as BuildingEntity).get_footprint_half_extents()
		return maxf(half.x, half.y)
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
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return 0
	var unit_inset: float = clampf(MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	var unit_min_x: float = bounds.position.x + unit_inset
	var unit_max_x: float = bounds.end.x - unit_inset
	var unit_min_z: float = bounds.position.y + unit_inset
	var unit_max_z: float = bounds.end.y - unit_inset
	for unit: SkirmishUnitEntity in _unit_entities:
		if unit == null or not is_instance_valid(unit):
			continue
		var pos: Vector3 = unit.global_position
		if not is_finite(pos.x) or not is_finite(pos.z):
			unit.global_position = _clamp_to_bounds(
				Vector3(bounds.position.x + bounds.size.x * 0.5, pos.y, bounds.position.y + bounds.size.y * 0.5),
				unit_inset
			)
			snap_unit_to_ground(unit)
			moved += 1
			continue
		if pos.x >= unit_min_x and pos.x <= unit_max_x and pos.z >= unit_min_z and pos.z <= unit_max_z:
			continue
		unit.global_position = Vector3(
			clampf(pos.x, unit_min_x, unit_max_x), pos.y, clampf(pos.z, unit_min_z, unit_max_z)
		)
		snap_unit_to_ground(unit)
		moved += 1
	var node_inset: float = clampf(RESOURCE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	var node_min_x: float = bounds.position.x + node_inset
	var node_max_x: float = bounds.end.x - node_inset
	var node_min_z: float = bounds.position.y + node_inset
	var node_max_z: float = bounds.end.y - node_inset
	for node: ResourceNodeEntity in _resource_node_entities:
		if node == null or not is_instance_valid(node):
			continue
		if node.is_carried():
			continue
		var node_pos: Vector3 = node.global_position
		if not is_finite(node_pos.x) or not is_finite(node_pos.z):
			node.global_position = _clamp_to_bounds(
				Vector3(bounds.position.x + bounds.size.x * 0.5, node_pos.y, bounds.position.y + bounds.size.y * 0.5),
				node_inset
			)
		elif (
			node_pos.x < node_min_x or node_pos.x > node_max_x
			or node_pos.z < node_min_z or node_pos.z > node_max_z
		):
			node.global_position = Vector3(
				clampf(node_pos.x, node_min_x, node_max_x), node_pos.y, clampf(node_pos.z, node_min_z, node_max_z)
			)
		else:
			continue
		var node_y: float = get_water_level() if node.resource_kind == &"fish" else _ground_height_at(node.global_position.x, node.global_position.z)
		node.global_position = Vector3(node.global_position.x, node_y, node.global_position.z)
		if node.resource_kind == &"sheep":
			node.set_home_position(node.global_position)
		moved += 1
	return moved


func _formation_offsets(count: int, spacing: float = FORMATION_SPACING) -> Array[Vector3]:
	var offsets: Array[Vector3] = [Vector3.ZERO]
	var ring: int = 1
	while offsets.size() < count:
		var slots: int = 6 * ring
		var radius: float = spacing * float(ring)
		for slot: int in range(slots):
			if offsets.size() >= count:
				break
			var angle: float = TAU * float(slot) / float(slots)
			offsets.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
		ring += 1
	return offsets


## World-space XZ offsets of the 8 OBB footprint samples (4 corners + 4 edge
## midpoints) for [param footprint] rotated by [param yaw].
func _footprint_sample_offsets(footprint: Vector2, yaw: float) -> Array[Vector2]:
	var cache_key := Vector3(footprint.x, footprint.y, yaw)
	var cached: Variant = _footprint_offsets_cache.get(cache_key)
	if cached is Array:
		return cached as Array[Vector2]
	var half: Vector2 = footprint * 0.5
	var c: float = cos(yaw)
	var sn: float = sin(yaw)
	var locals: Array[Vector2] = [
		Vector2(-half.x, -half.y), Vector2(0.0, -half.y), Vector2(half.x, -half.y),
		Vector2(-half.x, 0.0), Vector2(half.x, 0.0),
		Vector2(-half.x, half.y), Vector2(0.0, half.y), Vector2(half.x, half.y),
	]
	var offsets: Array[Vector2] = []
	for local: Vector2 in locals:
		offsets.append(Vector2(local.x * c + local.y * sn, -local.x * sn + local.y * c))
	_footprint_offsets_cache[cache_key] = offsets
	return offsets


func _validate_building_terrain(
	definition: BuildingDefinition, position: Vector3, yaw: float = 0.0
) -> StringName:
	if definition == null:
		return &""
	var map_definition: MapDefinition = get_map_definition()
	if _building_terrain_cache_map != map_definition:
		_building_terrain_cache.clear()
		_building_terrain_cache_map = map_definition
	var flags: int = (1 if definition.is_bridge else 0) | (2 if definition.requires_water else 0)
	var cache_key: String = "%.2f|%.2f|%.2f|%.2f|%.2f|%d" % [
		definition.footprint.x, definition.footprint.y,
		position.x, position.z, yaw, flags,
	]
	var cached: Variant = _building_terrain_cache.get(cache_key)
	if cached is StringName:
		return cached as StringName
	var result: StringName = _validate_building_terrain_uncached(definition, position, yaw, map_definition)
	_building_terrain_cache[cache_key] = result
	return result


func _validate_building_terrain_uncached(
	definition: BuildingDefinition, position: Vector3, yaw: float,
	map_definition: MapDefinition
) -> StringName:
	var x: float = position.x
	var z: float = position.z
	var offsets: Array[Vector2] = _footprint_sample_offsets(definition.footprint, yaw)
	if definition.is_bridge:
		# Wooden pier bridges are placed on navigable still water only.
		if map_definition == null or not _map_has_navigable_water(map_definition):
			return &"no_water"
		if not TerrainShape.is_naval_water(map_definition, x, z, 0.05):
			return &"invalid_terrain"
		for offset: Vector2 in offsets:
			if not TerrainShape.is_naval_water(map_definition, x + offset.x, z + offset.y, 0.05):
				return &"invalid_terrain"
		return &""
	if definition.requires_water:
		if map_definition == null or not map_definition.has_water():
			return &"no_water"
		if TerrainShape.is_water(map_definition, x, z, -0.4):
			return &"needs_shore"
		if TerrainShape.water_distance(map_definition, x, z) > DOCK_MAX_SHORE_DISTANCE:
			return &"needs_shore"
		if TerrainShape.water_distance(map_definition, x, z) < 0.1:
			return &"needs_shore"
		for offset: Vector2 in offsets:
			var sx: float = x + offset.x
			var sz: float = z + offset.y
			# The whole footprint must sit on the bank of any still water body
			# (lake, ponds, ocean coast), never overlap it; rivers are rejected
			# because ships cannot navigate them.
			if TerrainShape.water_distance(map_definition, sx, sz) < 0.1:
				return &"needs_shore"
			if TerrainShape.is_river(map_definition, sx, sz, 0.1):
				return &"needs_shore"
		return &""
	var has_water: bool = map_definition != null and map_definition.has_water()
	var has_features: bool = map_definition != null and map_definition.has_terrain_features()
	if not has_water and not has_features:
		return &""
	if map_definition == null:
		return &""
	if _terrain_sample_cache_map != map_definition:
		_terrain_sample_cache.clear()
		_terrain_sample_cache_map = map_definition
	var sample_count: int = offsets.size() + 1
	var samples: Array[Vector3] = []
	samples.resize(sample_count)
	samples[0] = _placement_terrain_sample(map_definition, x, z, has_water, has_features)
	for index: int in range(offsets.size()):
		var offset: Vector2 = offsets[index]
		samples[index + 1] = _placement_terrain_sample(
			map_definition, x + offset.x, z + offset.y, has_water, has_features
		)
	if has_water:
		for sample: Vector3 in samples:
			if sample.x > 0.5:
				return &"invalid_terrain"
	if has_features:
		# Negative margin expands the mountain core by the wall/skirt clearance;
		# sample.y stores that blocked flag, sample.z stores slope degrees.
		for sample: Vector3 in samples:
			if sample.y > 0.5:
				return &"mountain"
		for sample: Vector3 in samples:
			if sample.z > MAX_BUILDING_SLOPE_DEGREES:
				return &"steep_slope"
	return &""


func _placement_terrain_sample(
	map_definition: MapDefinition, x: float, z: float,
	has_water: bool, has_features: bool
) -> Vector3:
	var key := Vector2i(roundi(x * 1000.0), roundi(z * 1000.0))
	var cached: Variant = _terrain_sample_cache.get(key)
	if cached is Vector3:
		return cached as Vector3
	var water_flag: float = 0.0
	var mountain_flag: float = 0.0
	var slope: float = 0.0
	if has_water and TerrainShape.is_water(map_definition, x, z, -0.3):
		water_flag = 1.0
	if has_features:
		if TerrainShape.is_terrain_blocked(map_definition, x, z, -MOUNTAIN_BUILDING_CLEARANCE):
			mountain_flag = 1.0
		slope = TerrainShape.get_slope_degrees(map_definition, x, z)
	var result := Vector3(water_flag, mountain_flag, slope)
	_terrain_sample_cache[key] = result
	return result

## True when the map defines at least one still water body ships can use.
func _map_has_navigable_water(map_definition: MapDefinition) -> bool:
	if map_definition == null:
		return false
	return (
		map_definition.water_radius > 0.0
		or map_definition.has_ponds()
		or map_definition.has_ocean()
	)


## Finds the nearest deterministic free navigable water point around a Dock
## for ship spawning. Works for every still water body: a lake, any pond of a
## ponds/oasis map and the ocean coast of an island/sea map. Candidate rings
## start toward the nearest shoreline and expand until a point inside navigable
## water (with ship margin) lies on the same connected water body as the Dock.
func _find_naval_spawn_near_building(building: BuildingEntity) -> Vector3:
	if building == null or not is_instance_valid(building):
		return Vector3.INF
	var map_definition: MapDefinition = get_map_definition()
	if not _map_has_navigable_water(map_definition):
		return Vector3.INF
	var center: Vector3 = building.global_position
	var center_xz := Vector2(center.x, center.z)
	var shore: Vector2 = TerrainShape.nearest_water_point(map_definition, center_xz)
	var to_shore: Vector2 = shore - center_xz
	var base_angle: float = (
		0.0 if to_shore.length_squared() <= 0.0001 else atan2(to_shore.y, to_shore.x)
	)
	var water_y: float = get_water_level()
	for ring: float in NAVAL_SPAWN_RING_RADII:
		var primary: Vector3 = _find_naval_spawn_in_ring(
			center.x, center.z, ring, base_angle, shore, water_y, NAVAL_SPAWN_ANGLE_STEPS
		)
		if primary != Vector3.INF:
			return primary
	var last_ring: float = NAVAL_SPAWN_RING_RADII[NAVAL_SPAWN_RING_RADII.size() - 1]
	var radius: float = last_ring + NAVAL_SPAWN_FALLBACK_STEP
	while radius <= NAVAL_SPAWN_FALLBACK_MAX_RADIUS:
		var fallback: Vector3 = _find_naval_spawn_in_ring(
			center.x, center.z, radius, base_angle, shore, water_y,
			NAVAL_SPAWN_FALLBACK_ANGLE_STEPS
		)
		if fallback != Vector3.INF:
			return fallback
		radius += NAVAL_SPAWN_FALLBACK_STEP
	return Vector3.INF


## Scans one ring around (center_x, center_z) in deterministic outward spiral
## order from [param base_angle] and returns the first valid free spawn point,
## or Vector3.INF.
func _find_naval_spawn_in_ring(
	center_x: float,
	center_z: float,
	ring: float,
	base_angle: float,
	shore: Vector2,
	water_y: float,
	angle_steps: int
) -> Vector3:
	for step: int in range(angle_steps):
		var half_step: int = (step + 1) / 2
		var signed_step: int = half_step if step % 2 == 1 else -half_step
		var angle: float = base_angle + TAU * float(signed_step) / float(angle_steps)
		var candidate := Vector3(
			center_x + cos(angle) * ring, water_y, center_z + sin(angle) * ring
		)
		if not is_naval_water_position(candidate.x, candidate.z, NAVAL_SPAWN_WATER_MARGIN):
			continue
		if not _naval_water_path_clear(candidate, shore):
			continue
		if not _is_naval_spawn_free(candidate):
			continue
		return candidate
	return Vector3.INF


## True when the straight segment from [param candidate] to the Dock's adjacent
## shoreline stays on navigable water (no land barrier or separate pond in
## between), ignoring the shoreline endpoint itself.
func _naval_water_path_clear(candidate: Vector3, shore: Vector2) -> bool:
	var start := Vector2(candidate.x, candidate.z)
	var delta: Vector2 = shore - start
	var distance: float = delta.length()
	if distance <= 0.05:
		return true
	var steps: int = maxi(int(ceil(distance / 0.3)), 1)
	for index: int in range(1, steps):
		var point: Vector2 = start + delta * (float(index) / float(steps))
		if not is_naval_water_position(point.x, point.y, 0.0):
			return false
	return true


func _is_naval_spawn_free(candidate: Vector3) -> bool:
	if not get_bounds().grow(-0.5).has_point(Vector2(candidate.x, candidate.z)):
		return false
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit):
			continue
		if _planar_distance_xz(candidate, unit.position) < NAVAL_SPAWN_FREE_DISTANCE:
			return false
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building):
			continue
		if _circle_overlaps_building(building, Vector2(candidate.x, candidate.z), 0.8):
			return false
	# Resource nodes (fish shoals) are static water dressing and never block a
	# ship spawn; only real mobile entities and buildings require clearance.
	return true


func _find_spawn_position(building: BuildingEntity) -> Vector3:
	var center: Vector3 = building.global_position
	var half: Vector2 = building.get_footprint_half_extents()
	var base_distance: float = maxf(half.x, half.y) + 1.1
	var best_candidate: Vector3 = _clamp_to_bounds(center + Vector3(base_distance, 0.0, 0.0), 0.6)
	var building_clear_fallback: Vector3 = Vector3.INF
	for ring: float in [1.0, 1.25, 1.5, 2.0, 2.5]:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var offset_distance: float = base_distance * ring
			var candidate := Vector3(
				center.x + cos(angle) * offset_distance,
				center.y,
				center.z + sin(angle) * offset_distance
			)
			if _is_spawn_candidate_free(candidate):
				return Vector3(candidate.x, _ground_height_at(candidate.x, candidate.z), candidate.z)
			if not is_finite(building_clear_fallback.x):
				var clamped_candidate: Vector3 = _clamp_to_bounds(candidate, 0.6)
				if _is_spawn_candidate_building_clear(clamped_candidate):
					building_clear_fallback = clamped_candidate
	if is_finite(building_clear_fallback.x):
		return Vector3(
			building_clear_fallback.x,
			_ground_height_at(building_clear_fallback.x, building_clear_fallback.z),
			building_clear_fallback.z
		)
	# Last resort: walk outward in wider rings until the body clears every
	# solid building footprint (never spawn inside a completed building).
	for ring_index: int in range(3, 25):
		var offset_distance: float = base_distance * float(ring_index) * 0.5
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var candidate: Vector3 = _clamp_to_bounds(Vector3(
				center.x + cos(angle) * offset_distance,
				center.y,
				center.z + sin(angle) * offset_distance
			), 0.6)
			if _is_spawn_candidate_building_clear(candidate):
				return Vector3(
					candidate.x, _ground_height_at(candidate.x, candidate.z), candidate.z
				)
	return Vector3(best_candidate.x, _ground_height_at(best_candidate.x, best_candidate.z), best_candidate.z)


## True when a spawn point is inside dry playable bounds and clear of every
## solid wall/gate/building footprint (ignores units/resources as a fallback).
func _is_spawn_candidate_building_clear(candidate: Vector3) -> bool:
	var bounds: Rect2 = get_bounds().grow(-0.6)
	if bounds.size.x <= 0.0 or not bounds.has_point(Vector2(candidate.x, candidate.z)):
		return false
	if is_position_blocked_by_wall(candidate.x, candidate.z, 0.55):
		return false
	if is_position_blocked_by_building(candidate.x, candidate.z, 0.55):
		return false
	if is_water_position(candidate.x, candidate.z, 0.0):
		return false
	return not _is_mountain_blocked(candidate.x, candidate.z, 0.5)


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
	if is_position_blocked_by_building(candidate.x, candidate.z, 0.55):
		return false
	if is_position_blocked_by_natural_obstacle(candidate.x, candidate.z, 0.55):
		return false
	if is_water_position(candidate.x, candidate.z, 0.0):
		return false
	if _is_mountain_blocked(candidate.x, candidate.z, 0.5):
		return false
	for b: BuildingEntity in _building_entities:
		if not is_instance_valid(b) or not b.is_alive():
			continue
		# Rect/OBB clearance so units never spawn inside a footprint corner.
		if _circle_overlaps_building(b, xz, 0.55):
			return false
	for n: ResourceNodeEntity in _resource_node_entities:
		if not is_instance_valid(n):
			continue
		if not n.is_carried() and _planar_distance_xz(candidate, n.position) < n.get_selection_radius() + 0.5:
			return false
	for entity: SkirmishUnitEntity in _unit_entities:
		if is_instance_valid(entity) and _planar_distance_xz(candidate, entity.position) < 0.85:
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
		&"mountain":
			return "Cannot build on a mountain."
		&"steep_slope":
			return "Cannot build on steep ground."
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


# --- Garrison alarm (city raid: call workers into TC / defensive towers) ----

## Toggles or forces the garrison alarm for [param player_id].
## building_ids empty -> all own valid hosts; otherwise only own alive created
## host buildings among ids. force: -1 toggle, 0 release, 1 activate.
## Returns {ok, active, hosts, garrisoned, released, reason, message}.
func request_garrison_alarm(
	player_id: int, building_ids: Array[int] = [], force: int = -1
) -> Dictionary:
	if not _is_match_live():
		_emit_feedback(player_id, "The match is over.", true)
		return _garrison_result(false, false, [], 0, 0, &"match_over", "The match is over.")
	if not is_active_player(player_id) or _eliminated_players.has(player_id):
		_emit_feedback(player_id, "Only an active match player can call the garrison alarm.", true)
		return _garrison_result(false, false, [], 0, 0, &"invalid_player", "Only an active match player can call the garrison alarm.")
	var targets: Array[int] = _resolve_garrison_targets(player_id, building_ids)
	if targets.is_empty():
		var no_host_message: String = "Select your own completed Town Center or defensive tower."
		_emit_feedback(player_id, no_host_message, true)
		return _garrison_result(false, false, [], 0, 0, &"no_hosts", no_host_message)
	var states: Dictionary = _ensure_garrison_player_states(player_id)
	var should_activate: bool = false
	if force == 1:
		should_activate = true
	elif force == 0:
		should_activate = false
	else:
		var live_targets: Array[int] = []
		for host_id: int in targets:
			if _is_garrison_host_live(host_id, player_id):
				live_targets.append(host_id)
		should_activate = false
		for host_id: int in live_targets:
			var state: Dictionary = states.get(host_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
			if not bool(state.get("active", false)):
				should_activate = true
				break
		if live_targets.is_empty():
			should_activate = false
	var garrisoned_total: int = 0
	var released_total: int = 0
	if should_activate:
		for host_id: int in targets:
			if not _is_garrison_host_live(host_id, player_id):
				continue
			var current: Dictionary = states.get(host_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
			if bool(current.get("active", false)):
				continue
			states[host_id] = GarrisonAlarmRules.activate_alarm(current, _world_sim_time)
			garrison_alarm_changed.emit(player_id, [host_id] as Array[int], true)
		_garrison_alarm_states[player_id] = states
		garrisoned_total = _fill_garrison_workers(player_id)
		_tick_garrison_alarm(0.0)
	else:
		for host_id: int in targets:
			var current: Dictionary = states.get(host_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
			if not bool(current.get("active", false)):
				continue
			var released_ids: Array[int] = _release_garrison_host(player_id, host_id, &"manual")
			released_total += released_ids.size()
			states[host_id] = GarrisonAlarmRules.release_alarm(current)
			garrison_alarm_changed.emit(player_id, [host_id] as Array[int], false)
		_garrison_alarm_states[player_id] = states
	var active_hosts: Array[int] = _active_garrison_host_ids(player_id)
	var active_now: bool = not active_hosts.is_empty()
	var message: String = ""
	if should_activate:
		if garrisoned_total > 0:
			message = GarrisonAlarmRules.format_call_message(targets.size(), garrisoned_total, 0)
		else:
			message = "Garrison alarm active: no Workers inside the aura."
	else:
		message = "Garrison alarm dismissed: %d worker(s) released." % released_total
	_emit_feedback(player_id, message, false)
	return _garrison_result(true, active_now, active_hosts, garrisoned_total, released_total, &"", message)


## Side-effect-free gate: live match, active player, at least one own valid host.
func can_call_garrison(player_id: int, building_ids: Array[int] = []) -> bool:
	if not _is_match_live() or not is_active_player(player_id) or _eliminated_players.has(player_id):
		return false
	return not _resolve_garrison_targets(player_id, building_ids).is_empty()


## Sorted own alive constructed host building entity ids.
func get_garrison_hosts(player_id: int) -> Array[int]:
	var hosts: Array[int] = []
	for building: BuildingEntity in get_buildings(player_id):
		if _is_garrison_host_building(building, player_id):
			hosts.append(building.entity_id)
	hosts.sort()
	return hosts


## Effective aura cluster for [param building_entity_id] (empty-ish for invalid).
func get_garrison_effective_aura(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not _is_garrison_host_building(building, building.owner_player_id):
		return {
			"radius": 0.0, "effective_radius": 0.0, "anchor_radius": 0.0,
			"rings": [], "centers": [], "linked_tower_ids": [], "host_ids": [],
		}
	return GarrisonAlarmRules.resolve_aura_cluster(
		building, get_buildings(building.owner_player_id)
	)


## Full alarm state for one host building (safe defaults for non-hosts).
func get_garrison_state(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	var workers: Array[int] = get_garrisoned_worker_ids(building_entity_id)
	var capacity: int = 0
	var building_id: StringName = &""
	var owner_id: int = 0
	if building != null and building.definition != null:
		building_id = building.definition.building_id
		owner_id = building.owner_player_id
		capacity = GarrisonCatalog.get_capacity(building_id)
	var state: Dictionary = {}
	if owner_id > 0:
		var states: Dictionary = _garrison_alarm_states.get(owner_id, {}) as Dictionary
		state = states.get(building_entity_id, {}) as Dictionary
	var active: bool = bool(state.get("active", false))
	var danger: bool = bool(state.get("danger", false))
	var calm_remaining: float = float(state.get("calm_remaining", 0.0)) if active else 0.0
	var linked: Array[int] = []
	var effective_radius: float = 0.0
	if capacity > 0:
		var cluster: Dictionary = get_garrison_effective_aura(building_entity_id)
		effective_radius = float(cluster.get("radius", 0.0))
		var raw_linked: Variant = cluster.get("linked_tower_ids", [])
		if raw_linked is Array:
			for raw_id: Variant in raw_linked as Array:
				linked.append(int(raw_id))
	return {
		"host": building_entity_id,
		"host_entity_id": building_entity_id,
		"building_id": building_id,
		"owner_player_id": owner_id,
		"active": active,
		"danger": danger,
		"calm_remaining": calm_remaining,
		"capacity": capacity,
		"worker_count": workers.size(),
		"workers": workers,
		"linked_tower_ids": linked,
		"effective_aura_radius": effective_radius,
		"danger_radius": GarrisonAlarmRules.get_danger_radius(effective_radius),
	}


## Sorted original entity ids of workers currently sheltered in the host.
func get_garrisoned_worker_ids(building_entity_id: int) -> Array[int]:
	var ids: Array[int] = []
	var raw: Variant = _garrison_workers.get(building_entity_id, [])
	if not (raw is Array):
		return ids
	for entry: Variant in raw as Array:
		if entry is Dictionary:
			var worker_id: int = int((entry as Dictionary).get("entity_id", 0))
			if worker_id > 0:
				ids.append(worker_id)
	ids.sort()
	return ids


## Host building entity id currently sheltering [param worker_id], or 0.
func get_worker_garrison_host(worker_id: int) -> int:
	return int(_garrison_worker_hosts.get(worker_id, 0))


func _garrison_result(
	ok: bool, active: bool, hosts: Array[int], garrisoned: int, released: int,
	reason: StringName, message: String
) -> Dictionary:
	return {
		"ok": ok, "active": active, "hosts": hosts, "garrisoned": garrisoned,
		"released": released, "reason": reason, "message": message,
	}


func _ensure_garrison_player_states(player_id: int) -> Dictionary:
	if not _garrison_alarm_states.has(player_id):
		_garrison_alarm_states[player_id] = {}
	return _garrison_alarm_states[player_id] as Dictionary


func _is_garrison_host_building(building: BuildingEntity, player_id: int) -> bool:
	if building == null or not is_instance_valid(building) or building.definition == null:
		return false
	if building.owner_player_id != player_id or not building.is_alive() or not building.is_constructed():
		return false
	return GarrisonCatalog.is_host(building.definition.building_id)


func _is_garrison_host_live(building_entity_id: int, player_id: int) -> bool:
	return _is_garrison_host_building(get_building_by_id(building_entity_id), player_id)


func _resolve_garrison_targets(player_id: int, building_ids: Array[int]) -> Array[int]:
	var targets: Array[int] = []
	if building_ids.is_empty():
		return get_garrison_hosts(player_id)
	var seen: Dictionary = {}
	for raw_id: Variant in building_ids:
		var host_id: int = int(raw_id)
		if host_id <= 0 or seen.has(host_id):
			continue
		if not _is_garrison_host_live(host_id, player_id):
			continue
		seen[host_id] = true
		targets.append(host_id)
	targets.sort()
	return targets


func _active_garrison_host_ids(player_id: int) -> Array[int]:
	var result: Array[int] = []
	var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
	for raw_host_id: Variant in states.keys():
		var host_id: int = int(raw_host_id)
		var state: Dictionary = states[raw_host_id] as Dictionary
		if not bool(state.get("active", false)):
			continue
		if _is_garrison_host_live(host_id, player_id):
			result.append(host_id)
	result.sort()
	return result


func _garrison_hostile_threats_for(player_id: int) -> Array:
	var threats: Array = []
	for unit: SkirmishUnitEntity in _unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		var unit_owner: int = unit.owner_player_id
		if unit_owner <= 0 or unit_owner == player_id or not is_hostile(player_id, unit_owner):
			continue
		threats.append(unit)
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building) or not building.is_alive():
			continue
		var building_owner: int = building.owner_player_id
		if building_owner <= 0 or building_owner == player_id or not is_hostile(player_id, building_owner):
			continue
		threats.append(building)
	return threats


func _fill_garrison_workers(player_id: int) -> int:
	var active_ids: Array[int] = _active_garrison_host_ids(player_id)
	if active_ids.is_empty():
		return 0
	var host_entities: Array = []
	var occupied: Dictionary = {}
	for host_id: int in active_ids:
		var host: BuildingEntity = get_building_by_id(host_id)
		if host == null:
			continue
		host_entities.append(host)
		var existing: Variant = _garrison_workers.get(host_id, [])
		occupied[host_id] = (existing as Array).size() if existing is Array else 0
	if host_entities.is_empty():
		return 0
	var buildings: Array = get_buildings(player_id)
	var plan: Dictionary = GarrisonAlarmRules.plan_garrison_fill(
		host_entities, get_units(player_id), buildings, occupied
	)
	var by_host: Dictionary = plan.get("by_host", {}) as Dictionary
	var total: int = 0
	var host_keys: Array[int] = []
	for raw_key: Variant in by_host.keys():
		host_keys.append(int(raw_key))
	host_keys.sort()
	for host_id: int in host_keys:
		var raw_ids: Variant = by_host.get(host_id, [])
		if not (raw_ids is Array):
			continue
		var added: Array[int] = []
		for raw_worker_id: Variant in raw_ids as Array:
			var worker: SkirmishUnitEntity = get_unit_by_id(int(raw_worker_id))
			if worker == null or not worker.is_alive() or not worker.is_worker():
				continue
			if worker.owner_player_id != player_id or _garrison_worker_hosts.has(worker.entity_id):
				continue
			var snapshot: Dictionary = _capture_garrison_snapshot(worker)
			_remove_worker_for_garrison(worker)
			var stored: Array = _garrison_workers.get(host_id, []) as Array
			if not _garrison_workers.has(host_id):
				stored = []
			stored.append(snapshot)
			_garrison_workers[host_id] = stored
			_garrison_worker_hosts[int(snapshot["entity_id"])] = host_id
			added.append(int(snapshot["entity_id"]))
		if added.is_empty():
			continue
		total += added.size()
		workers_garrisoned.emit(player_id, host_id, added)
	return total


func _capture_garrison_snapshot(worker: SkirmishUnitEntity) -> Dictionary:
	return {
		"entity_id": worker.entity_id,
		"unit_id": worker.definition.unit_id if worker.definition != null else &"",
		"health": worker.get_health(),
		"carried_kind": worker.get_carried_kind(),
		"carried_amount": worker.get_carried_amount(),
		"specialization_id": worker.get_specialization(),
		"task": worker.get_worker_task(),
		"task_target_id": worker.get_task_target_id(),
		"gather_phase": worker.get_gather_phase(),
		"dropoff_id": worker.get_dropoff_id(),
		"move_target": worker.get_move_target(),
		"position": worker.global_position,
	}


func _remove_worker_for_garrison(worker: SkirmishUnitEntity) -> void:
	_cancel_conversion_for_order(worker)
	_clear_auto_attack(worker.entity_id)
	_clear_attackers_of(worker.entity_id)
	_drop_carried_sheep(worker)
	_blocked_attack_time.erase(worker.entity_id)
	_wall_chain_queues.erase(worker.entity_id)
	if _conversion_service != null:
		_conversion_service.notify_unit_removed(worker.entity_id)
	_combat_resolver.remove_unit(worker.entity_id)
	worker.set_selected(false)
	_unregister_entity(worker.entity_id, worker)
	entity_removed.emit(worker.entity_id)
	_emit_population_changed(worker.owner_player_id)
	worker.queue_free()


func _release_garrison_host(player_id: int, host_id: int, reason: StringName) -> Array[int]:
	var raw: Variant = _garrison_workers.get(host_id, [])
	var snapshots: Array = raw as Array if raw is Array else []
	var released_ids: Array[int] = []
	for entry: Variant in snapshots:
		if not (entry is Dictionary):
			continue
		var worker_id: int = int((entry as Dictionary).get("entity_id", 0))
		if worker_id > 0:
			released_ids.append(worker_id)
		_garrison_worker_hosts.erase(worker_id)
	released_ids.sort()
	_garrison_workers.erase(host_id)
	var host: BuildingEntity = get_building_by_id(host_id)
	var is_live_release: bool = reason == &"manual" or reason == &"calm"
	if is_live_release and host != null and host.is_alive() and is_instance_valid(host):
		for entry: Variant in snapshots:
			if not (entry is Dictionary):
				continue
			var snapshot: Dictionary = entry as Dictionary
			var spawn_pos: Vector3 = _find_spawn_position(host)
			if not _restore_garrisoned_worker(player_id, snapshot, spawn_pos):
				continue
	if not released_ids.is_empty():
		workers_released.emit(player_id, host_id, released_ids, reason)
	return released_ids


func _restore_garrisoned_worker(
	player_id: int, snapshot: Dictionary, spawn_position: Vector3
) -> SkirmishUnitEntity:
	var unit_id: StringName = snapshot.get("unit_id", &"") as StringName
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null:
		return null
	var spawned: SkirmishUnitEntity = _spawn_unit(player_id, unit_id, spawn_position)
	if spawned == null:
		return null
	var saved_health: float = float(snapshot.get("health", spawned.get_health()))
	if is_finite(saved_health) and saved_health > 0.0 and saved_health < spawned.get_max_health():
		spawned.get_state().apply_damage(spawned.get_max_health() - saved_health)
	var saved_kind: StringName = snapshot.get("carried_kind", &"") as StringName
	var saved_amount: int = int(snapshot.get("carried_amount", 0))
	if saved_amount > 0 and not String(saved_kind).is_empty():
		spawned.set_carried(saved_kind, saved_amount)
	var spec_id: StringName = snapshot.get("specialization_id", &"") as StringName
	if spec_id != &"":
		var spec_def: WorkerSpecializationDefinition = get_worker_specialization_definition(spec_id)
		if spec_def != null:
			spawned.apply_specialization(spec_def)
			_invalidate_passive_income()
	_resume_garrison_worker_task(spawned, snapshot)
	_emit_population_changed(player_id)
	return spawned


func _resume_garrison_worker_task(worker: SkirmishUnitEntity, snapshot: Dictionary) -> void:
	var task: StringName = snapshot.get("task", SkirmishUnitEntity.TASK_IDLE) as StringName
	var target_id: int = int(snapshot.get("task_target_id", 0))
	match task:
		SkirmishUnitEntity.TASK_GATHER:
			var node: ResourceNodeEntity = get_resource_node_by_id(target_id)
			if node != null and node.is_alive():
				worker.order_gather(target_id)
				if (snapshot.get("gather_phase", &"") as StringName) == SkirmishUnitEntity.PHASE_HARVEST:
					worker.set_gather_phase(SkirmishUnitEntity.PHASE_HARVEST)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_DELIVER:
			var deliver_node: ResourceNodeEntity = get_resource_node_by_id(target_id)
			var dropoff: BuildingEntity = get_building_by_id(int(snapshot.get("dropoff_id", 0)))
			if (deliver_node != null and deliver_node.is_alive() and dropoff != null
					and dropoff.is_alive() and dropoff.is_constructed()):
				worker.order_deliver(target_id, dropoff.entity_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_BUILD:
			var site: BuildingEntity = get_building_by_id(target_id)
			if site != null and site.is_alive() and not site.is_constructed():
				worker.order_build(target_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_CARRY:
			var sheep: ResourceNodeEntity = get_resource_node_by_id(target_id)
			if sheep != null and sheep.is_alive() and not sheep.is_carried():
				worker.order_carry_sheep(target_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_ATTACK:
			var target: Node3D = get_entity_by_id(target_id)
			if target is SkirmishUnitEntity:
				var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
				if target_unit.is_alive() and is_hostile(worker.owner_player_id, target_unit.owner_player_id):
					worker.order_attack(target_id)
				else:
					worker.order_stop()
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_MOVE:
			var destination: Variant = snapshot.get("move_target", Vector3.INF)
			if destination is Vector3 and (destination as Vector3).is_finite() and get_bounds().has_point(
				Vector2((destination as Vector3).x, (destination as Vector3).z)
			):
				worker.order_move(_clamp_to_bounds(destination as Vector3, MOVE_BOUNDS_INSET))
			else:
				worker.order_stop()
		_:
			worker.order_stop()


func _note_garrison_host_damage(building_entity_id: int, now_seconds: float) -> void:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not _is_garrison_host_building(building, building.owner_player_id):
		return
	var player_id: int = building.owner_player_id
	var states: Dictionary = _ensure_garrison_player_states(player_id)
	var state: Dictionary = states.get(building_entity_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
	states[building_entity_id] = GarrisonAlarmRules.note_host_damage(state, now_seconds)
	_garrison_alarm_states[player_id] = states


func _tick_garrison_alarm(delta: float) -> void:
	var now_seconds: float = _world_sim_time
	for player_id: int in _active_player_ids:
		var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
		if states.is_empty():
			continue
		var buildings: Array = get_buildings(player_id)
		var threats: Array = []
		var threats_built: bool = false
		var host_keys: Array[int] = []
		for raw_host_id: Variant in states.keys():
			host_keys.append(int(raw_host_id))
		host_keys.sort()
		for host_id: int in host_keys:
			var state: Dictionary = states[host_id] as Dictionary
			if not bool(state.get("active", false)):
				continue
			var host: BuildingEntity = get_building_by_id(host_id)
			if host == null or not _is_garrison_host_building(host, player_id):
				_on_garrison_host_destroyed(host_id)
				continue
			if not threats_built:
				threats = _garrison_hostile_threats_for(player_id)
				threats_built = true
			var was_danger: bool = bool(state.get("danger", false))
			var threatened: bool = GarrisonAlarmRules.host_is_threatened(
				host, buildings, threats, now_seconds, float(state.get("last_damage_time", -1.0))
			)
			var step: Dictionary = GarrisonAlarmRules.step_alarm(state, delta, threatened)
			var next_state: Dictionary = step.get("state", state) as Dictionary
			states[host_id] = next_state
			if bool(next_state.get("danger", false)) != was_danger and bool(next_state.get("active", false)):
				garrison_alarm_changed.emit(player_id, [host_id] as Array[int], true)
			if bool(step.get("auto_released", false)):
				var released_ids: Array[int] = _release_garrison_host(player_id, host_id, &"calm")
				states[host_id] = GarrisonAlarmRules.release_alarm(next_state)
				garrison_alarm_changed.emit(player_id, [host_id] as Array[int], false)
				if not released_ids.is_empty():
					_emit_feedback(
						player_id,
						"Danger passed: %d worker(s) released from the %s." % [
							released_ids.size(), host.get_display_name(),
						],
						false
					)
		_garrison_alarm_states[player_id] = states


func _on_garrison_host_destroyed(host_id: int) -> void:
	var affected_player: int = 0
	for player_id: int in _active_player_ids:
		var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
		if not states.has(host_id):
			continue
		states.erase(host_id)
		_garrison_alarm_states[player_id] = states
		if affected_player == 0:
			affected_player = player_id
	if affected_player > 0:
		# Policy: garrisoned workers are lost with the host building (no respawn).
		_release_garrison_host(affected_player, host_id, &"host_destroyed")
		garrison_alarm_changed.emit(affected_player, [host_id] as Array[int], false)


func _clear_garrisons_for_player(player_id: int, reason: StringName) -> void:
	var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
	var host_ids: Array[int] = []
	for raw_host_id: Variant in states.keys():
		host_ids.append(int(raw_host_id))
	for raw_host_id: Variant in _garrison_workers.keys():
		var host_id: int = int(raw_host_id)
		if not host_ids.has(host_id):
			host_ids.append(host_id)
	host_ids.sort()
	for host_id: int in host_ids:
		_release_garrison_host(player_id, host_id, reason)
	_garrison_alarm_states.erase(player_id)


func _clear_all_garrisons(reason: StringName) -> void:
	for player_id: int in _active_player_ids:
		_clear_garrisons_for_player(player_id, reason)
	_garrison_alarm_states.clear()
	_garrison_workers.clear()
	_garrison_worker_hosts.clear()
