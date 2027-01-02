class_name SkirmishWorld
extends Node3D

class AttackRouteState:
	extends RefCounted
	var target_id: int = 0
	var version: int = -1
	var target_pos: Vector3 = Vector3.ZERO
	var next_plan_time: float = 0.0
	var direct_chase: bool = false

## Authoritative local skirmish simulation facade (Age of Empires-style).
##
## Owns every runtime entity, player economy, production queue, worker task,
## combat tick and win condition. Presentation code only calls the public
## intents/getters and listens to signals; all rules run headless.

signal match_ended(winner_player_id: int)
## Emitted once when an active player owns no alive units or buildings.
signal player_eliminated(player_id: int)
## Emitted once when a player loses their last Town Center (natural collapse).
signal player_exposed(player_id: int)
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
## Worker demolition lifecycle for neutral completed bridges/ditches.
signal building_demolish_started(building_entity_id: int, worker_ids: Array[int])
signal building_demolish_progress(building_entity_id: int, progress: float)
signal building_demolish_completed(building_entity_id: int)
signal building_demolish_stopped(building_entity_id: int, reason: StringName)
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
## Emitted when a paid Town Center hero recall cast starts (server-authoritative).
signal hero_recall_started(player_id: int, hero_id: StringName, seconds: float, position: Vector3)
signal hero_ranged_shot_fired(shot: Dictionary)
signal hero_ranged_shot_resolved(shot: Dictionary)
signal hero_skill_used(payload: Dictionary)
signal hero_mount_changed(player_id: int, mounted: bool)
signal hero_xp_changed(player_id: int, progression: Dictionary)
signal hero_leveled_up(player_id: int, level: int, unlocked_abilities: Array[StringName])
signal hero_relic_picked_up(player_id: int, relic_id: StringName, position: Vector3)
signal hero_relic_dropped(player_id: int, relic_id: StringName, position: Vector3)
## Emitted 15 s after a dropped relic remains unclaimed (all-player minimap ping).
signal relic_drop_ping(player_id: int, relic_id: StringName, position: Vector3)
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
## Upper bound for any single starting resource stack after multiplier scaling.
const MAX_STARTING_RESOURCE_AMOUNT: int = 2000000000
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
## Moving units re-snap terrain height after 0.3 m of XZ drift (0.3^2); spacing
## pushes use the same drift budget.
const UNIT_GROUND_SNAP_DRIFT_SQ: float = 0.09
## Resource nodes and animals (sheep/deer/boar) keep this far inside bounds.
const RESOURCE_BOUNDS_INSET: float = 0.15
const HEAL_RADIUS: float = 6.0
const TARGET_UNIT_RADIUS: float = 0.35
const FORMATION_SPACING: float = 1.15
const NEUTRAL_FORMATION_MULTIPLIER: Vector4 = Vector4(1.0, 1.0, 1.0, 1.0)
## RTS command layer: pending queue depth per unit (current order is separate).
const ORDER_QUEUE_LIMIT: int = 8
## Under-attack alerts: per (player, area cell) suppression window in seconds.
const RouteBlockMask = preload("res://scripts/domain/world/route_block_mask.gd")
const TerrainHeightCacheRuntime = preload("res://scripts/domain/world/terrain_height_cache.gd")
const UnitSpacingRuntime = preload("res://scripts/application/services/world/skirmish_unit_spacing.gd")
const AutoAttackRuntime = preload("res://scripts/application/services/world/skirmish_auto_attack_runtime.gd")
const PlacementService = preload("res://scripts/application/services/world/skirmish_placement_service.gd")
const NavigationService = preload("res://scripts/application/services/world/skirmish_world_navigation.gd")
const TransportService = preload("res://scripts/application/services/world/skirmish_transport_service.gd")
const GarrisonService = preload("res://scripts/application/services/world/skirmish_garrison_service.gd")
const WildlifeService = preload("res://scripts/application/services/world/skirmish_wildlife_service.gd")
const VisibilityRuntime = preload("res://scripts/application/services/world/skirmish_visibility_runtime.gd")
const ErrorMessageService = preload("res://scripts/application/services/world/skirmish_error_message_service.gd")
const World3QueryServiceRuntime = preload("res://scripts/application/services/world/world3_query_service.gd")
const World3EntityHooksServiceRuntime = preload("res://scripts/application/services/world/world3_entity_hooks_service.gd")
const World3CombatServiceRuntime = preload("res://scripts/application/services/world/world3_combat_service.gd")
const World3MatchServiceRuntime = preload("res://scripts/application/services/world/world3_match_service.gd")
const World3HeroServiceRuntime = preload("res://scripts/application/services/world/world3_hero_service.gd")
const World3NationTechServiceRuntime = preload("res://scripts/application/services/world/world3_nation_tech_service.gd")
const World3TickServiceRuntime = preload("res://scripts/application/services/world/world3_tick_service.gd")
const World3EconomyServiceRuntime = preload("res://scripts/application/services/world/world3_economy_service.gd")
const World3LifecycleServiceRuntime = preload("res://scripts/application/services/world/world3_lifecycle_service.gd")
const World3DemolitionServiceRuntime = preload("res://scripts/application/services/world/world3_demolition_service.gd")
const World3BuildProductionServiceRuntime = preload("res://scripts/application/services/world/world3_build_production_service.gd")
const WallGateUpgradeServiceRuntime = preload("res://scripts/application/services/world/wall_gate_upgrade_service.gd")
const World3WorkerOrdersServiceRuntime = preload("res://scripts/application/services/world/world3_worker_orders_service.gd")
const World3CommandServiceRuntime = preload("res://scripts/application/services/world/world3_command_service.gd")
const UNDER_ATTACK_ALERT_COOLDOWN: float = 6.0
const UNDER_ATTACK_ALERT_CELL_SIZE: float = 10.0
## Battle Realms-style drill: converting an existing Worker is cheaper/faster.
const DRILL_COST_MULTIPLIER: float = 0.6
const DRILL_TIME_MULTIPLIER: float = 0.7
## Wall movement checks use this body radius around the unit's centre.
const UNIT_BODY_RADIUS: float = 0.38
## Workers hammer a neutral bridge/ditch from this far outside its footprint edge.
const DEMOLISH_REACH_MARGIN: float = 1.2
## Blocked attackers switch to an adjacent enemy wall after this long.
const BLOCKED_ATTACK_SWITCH_SECONDS: float = 0.8
const BLOCKED_ATTACK_WALL_SEARCH_RADIUS: float = 2.2
## Attack-route replan cadence with a deterministic per-entity stagger so
## hundreds of attackers do not replan on the same simulation tick.
const ATTACK_ROUTE_REPLAN_INTERVAL: float = 0.4
const ATTACK_ROUTE_REPLAN_JITTER_STEPS: int = 6
## Deterministic per-tick cap on fresh attack path plans so a blocker-version
## bump cannot force dozens of chasing units to plan A* routes in one tick.
const MAX_ATTACK_ROUTE_PLANS_PER_TICK: int = 1
## Bounded A* budget for attack chase routes; partial paths retry on the
## existing jittered attack-route replan interval.
const MAX_ATTACK_ROUTE_EXPANSIONS: int = 256
const MAX_MOVE_REPLAN_ROUTE_PLANS_PER_TICK: int = 1
const MAX_MOVE_REPLAN_EXPANSIONS: int = 256
## Deterministic per-tick cap on fresh worker path plans (new gather/deliver/
## build legs) so retarget/build waves cannot stack multiple A* searches in
## one tick; builders still route on the next 30 Hz tick.
const MAX_WORKER_ROUTE_PLANS_PER_TICK: int = 1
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
const ROUTE_CELL_SIZE: float = 0.45
## Building placement may not sit on mountain skirts/slopes steeper than this.
const MAX_BUILDING_SLOPE_DEGREES: float = 22.0
const MOUNTAIN_BUILDING_CLEARANCE: float = 0.75
## Free-placed walls/gates may overlap water/cliff edges to seal gaps, but the
## center must stay out of deep water and deep inside a mountain core.
const WALL_CENTER_WATER_INSET: float = 0.15
const WALL_CENTER_MOUNTAIN_INSET: float = 0.25
const MOVE_STALL_REPATH_SECONDS: float = 0.5
const MOVE_STALL_STOP_SECONDS: float = 1.6
const MOVE_STALL_PROGRESS_DISTANCE: float = 0.35
## Fog-of-war grid cell size in metres (matches overlay/minimap resolution).
const FOG_CELL_SIZE: float = 2.0
## Above this living-unit count, unit deaths defer fog refreshes to the 5 Hz
## cadence (large battles dirty every tick); small worlds refresh immediately.
const FOG_DEFER_DEATH_MIN_UNITS: int = 64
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
const MATCH_REASON_COLLAPSE: StringName = &"collapse"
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
## Cached map definition / playable bounds / water level for hot queries.
## Refreshed lazily whenever the map node swaps its MapDefinition.
var _cached_map_definition: MapDefinition = null
var _cached_bounds: Rect2 = Rect2()
var _cached_water_level: float = 0.0
var _unit_definitions: Dictionary = {}
var _building_definitions: Dictionary = {}
var _worker_specializations: Dictionary = {}
var _economies: Dictionary = {}
var _entities: Dictionary = {}
## Maintained per-kind entity lists kept in sync by _register_entity /
## _unregister_entity so per-tick passes skip scanning unrelated entity kinds.
var _unit_entities: Array[SkirmishUnitEntity] = []
## Per-owner alive unit lists maintained incrementally on spawn, death/removal
## and conversion ownership transfer. Avoids scanning every unit on get_units.
var _live_units_by_owner: Dictionary = {}
var _live_unit_cache_ready: bool = false
var _building_entities: Array[BuildingEntity] = []
## entity_id -> {pos/yaw/footprint key, obb}; avoids per-tick OBB dict rebuilds.
var _building_obb_cache: Dictionary = {}
var _resource_node_entities: Array[ResourceNodeEntity] = []
## Reused per-tick snapshot buffers to avoid fresh array churn every tick.
var _tick_unit_buffer: Array[SkirmishUnitEntity] = []
var _tick_resource_unit_buffer: Array[SkirmishUnitEntity] = []
var _tick_building_buffer: Array[BuildingEntity] = []
var _tick_node_buffer: Array[ResourceNodeEntity] = []
var _tick_animal_node_buffer: Array[ResourceNodeEntity] = []
var _tick_sheep_node_buffer: Array[ResourceNodeEntity] = []
## Simulation tick counter for large-battle presentation/safety cadences.
var _unit_tick_count: int = 0
var _roster: MatchRoster = null
var _active_player_ids: Array[int] = [PLAYER_ID, ENEMY_ID]
## Bitmask of active player ids (ids 1..61) for O(1) is_active_player/is_hostile.
const PLAYER_MASK_LIMIT: int = 62
const HOSTILITY_CACHE_SENTINEL: int = 1 << 62
var _active_player_mask: int = (1 << PLAYER_ID) | (1 << ENEMY_ID)
## Bitmask of roster AI seats (ids 1..61); refreshed by set_roster().
var _ai_player_mask: int = 0
## Cached sorted hostile/allied id lists; cleared on roster changes.
var _hostile_ids_cache: Dictionary = {}
var _allied_ids_cache: Dictionary = {}
## player_id -> sentinel | bitmask of hostile active player ids (lazy, reset on roster change).
var _hostility_mask_table: PackedInt64Array = PackedInt64Array()
var _ai_controllers: Dictionary = {}
## Central time-slicing AI scheduler (one per world, owns no gameplay state).
var _ai_manager: SkirmishAiManager = null
## Optional Inspector-authored runtime config override (null = load default.tres).
var _ai_runtime_config: AiRuntimeConfig = null
var _eliminated_players: Dictionary = {}
## Players whose last Town Center was destroyed (natural collapse: exposed buildings).
var _exposed_players: Dictionary = {}
## player_id -> simulation deadline when the exposed realm collapses.
var _collapse_deadlines: Dictionary = {}
## True while a resignation is tearing down the resigner's entities so death
## handlers do not end/refresh the match prematurely.
var _resign_elimination_in_progress: bool = false
var _winner_team_id: int = 0
var _worker_service: SkirmishWorkerService = null
var _production_service: SkirmishProductionService = null
var _conversion_service: ConversionService = null
var _hero_ranged_service: HeroRangedAttackService = null
var _hero_skill_service: HeroSkillService = null
var _hero_rpg_service: SkirmishHeroRpgService = null
## Fog-of-war service wrapper, cadence countdown and dirty flag.
var _visibility: VisibilityRuntime = null
## Centralized player-facing rejection/feedback text formatters.
var _messages: ErrorMessageService = null
## Reused wild-animal map context dictionary (rebuilt per match).
var _resource_map_context: Dictionary = {}
var _ford_points_available: bool = false
var _ford_bounds_valid: bool = false
var _ford_min_x: float = 0.0
var _ford_max_x: float = 0.0
var _ford_min_z: float = 0.0
var _ford_max_z: float = 0.0
## Cached age/nation unlock lists keyed by player, key, age order and nation.
var _unlocked_list_cache: Dictionary = {}
## Static per-map placement caches, terrain validation and spawn point search.
var _placement_service: PlacementService = null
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
## Ship transport passenger manifests, landing validation and embark orders.
var _transport: TransportService = null
## Ghost spawn anchors where neutral resource bases were spawned in empty areas.
var _ghost_resource_anchors: Array[Vector3] = []
## Garrison alarm (city raid) runtime: states, worker snapshots and host maps.
var _garrison: GarrisonService = null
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
	"starting_resources_multiplier": 1.0,
	"player_hero_id": "",
}
## Idle auto-attack runtime (typed records, visibility caches, idle buffer).
var _auto_attack_runtime: AutoAttackRuntime = null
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
## Pending wall->gate pair upgrades: selected wall id -> {neighbor_id, center, yaw}.
var _wall_gate_pairs: Dictionary = {}
## Blockers, natural-obstacle grid and grid route planners/caches.
var _navigation: NavigationService = null
## unit entity_id -> cached attack-route approach state.
var _attack_route_targets: Dictionary = {}
var _attack_route_plans_this_tick: int = 0
var _worker_route_plans_this_tick: int = 0
var _move_replan_plans_this_tick: int = 0
## RTS command layer: unit entity_id -> OrderQueue of pending Shift orders.
var _order_queues: Dictionary = {}
## unit entity_id -> active attack-move/patrol state (destination, anchor...).
var _command_orders: Dictionary = {}
## unit entity_id -> explicit formation preference override (StringName).
var _unit_formations: Dictionary = {}
## normalized formation id -> Vector4(move_speed, range, damage, armor) sanitized
## multipliers matching FormationEffectsRules (avoids repeated rule lookups).
var _formation_multipliers: Dictionary = {}
## unit entity_id -> cached Vector4 formation multipliers (invalidated on formation change).
var _unit_formation_multiplier_cache: Dictionary = {}
## True while ConversionService has any active channel; refreshed once per unit tick.
var _has_channeling_channels: bool = false
## Combat morale enabled flag refreshed once per unit tick.
var _morale_enabled_active: bool = false
## Wall/gate buildings (definition.blocks_movement) refreshed once per tick so
## attack-line blocking queries skip all non-wall buildings.
var _wall_attack_blockers: Array[BuildingEntity] = []
## "player_id:cell_x:cell_z" -> next allowed _world_sim_time for an alert.
var _under_attack_alert_cooldowns: Dictionary = {}
## Authoritative match simulation clock (advanced only by advance(delta)).
var _world_sim_time: float = 0.0
## Livestock drive/carry state and deer-herd startle tracking.
var _wildlife: WildlifeService = null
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
## building entity_id -> {"workers": Array[int], "progress": float, "required": float, "last_player_id": int}.
var _demolish_states: Dictionary = {}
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
var _unit_spacing: UnitSpacingRuntime = null
var _terrain_height_cache: TerrainHeightCacheRuntime = TerrainHeightCacheRuntime.new()
var _world3_query: World3QueryServiceRuntime = null
var _world3_entity_hooks: World3EntityHooksServiceRuntime = null
var _world3_combat: World3CombatServiceRuntime = null
var _world3_match: World3MatchServiceRuntime = null
var _world3_hero: World3HeroServiceRuntime = null
var _world3_nation_tech: World3NationTechServiceRuntime = null
var _world3_ticks: World3TickServiceRuntime = null
var _world3_economy: World3EconomyServiceRuntime = null
var _world3_lifecycle: World3LifecycleServiceRuntime = null
var _world3_demolition: World3DemolitionServiceRuntime = null
var _world3_build_production: World3BuildProductionServiceRuntime = null
var _wall_gate_upgrade: WallGateUpgradeServiceRuntime = null
var _world3_worker_orders: World3WorkerOrdersServiceRuntime = null
var _world3_command: World3CommandServiceRuntime = null
## Passive-income breakdown cache per player, versioned for safe invalidation.
var _passive_income_cache: Dictionary = {}
var _passive_income_version: int = 0
## Bumped whenever a resource node registers/unregisters or changes dynamic
## category (e.g. sapling matures) so wildlife tick buffers rebuild lazily.
var _resource_node_revision: int = 0
## Bumped whenever the building layout (member/count/footprint/yaw) changes.
var _building_layout_revision: int = 0
## Reusable scratch for hover-pick broadphase resource queries.
var _pick_resource_scratch: Array[ResourceNodeEntity] = []
## Bounds-check cache: static resource nodes are validated once on registration
## while only living animals are rechecked each simulation tick.
var _bounds_new_resource_nodes: Array[ResourceNodeEntity] = []
var _bounds_dynamic_resource_nodes: Array[ResourceNodeEntity] = []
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
	_world3_query = World3QueryServiceRuntime.new()
	_world3_query.configure(self)
	_world3_entity_hooks = World3EntityHooksServiceRuntime.new()
	_world3_entity_hooks.configure(self)
	_world3_combat = World3CombatServiceRuntime.new()
	_world3_combat.configure(self)
	_world3_match = World3MatchServiceRuntime.new()
	_world3_match.configure(self)
	_world3_hero = World3HeroServiceRuntime.new()
	_world3_hero.configure(self)
	_world3_nation_tech = World3NationTechServiceRuntime.new()
	_world3_nation_tech.configure(self)
	_world3_ticks = World3TickServiceRuntime.new()
	_world3_ticks.configure(self)
	_world3_economy = World3EconomyServiceRuntime.new()
	_world3_economy.configure(self)
	_world3_lifecycle = World3LifecycleServiceRuntime.new()
	_world3_lifecycle.configure(self)
	_world3_demolition = World3DemolitionServiceRuntime.new()
	_world3_demolition.configure(self)
	_world3_build_production = World3BuildProductionServiceRuntime.new()
	_world3_build_production.configure(self)
	_wall_gate_upgrade = WallGateUpgradeServiceRuntime.new()
	_wall_gate_upgrade.configure(self)
	_world3_worker_orders = World3WorkerOrdersServiceRuntime.new()
	_world3_worker_orders.configure(self)
	_world3_command = World3CommandServiceRuntime.new()
	_world3_command.configure(self)
	_unit_definitions = SkirmishContentRegistry.get_unit_definitions()
	_building_definitions = SkirmishContentRegistry.get_building_definitions()
	_worker_specializations = SkirmishContentRegistry.get_worker_specialization_definitions().duplicate()
	_worker_service = SkirmishWorkerService.new()
	_worker_service.configure(self)
	_unit_spacing = UnitSpacingRuntime.new()
	_unit_spacing.configure(self)
	_auto_attack_runtime = AutoAttackRuntime.new()
	_auto_attack_runtime.configure(self)
	_placement_service = PlacementService.new()
	_placement_service.configure(self)
	_navigation = NavigationService.new()
	_navigation.configure(self)
	_transport = TransportService.new()
	_transport.configure(self)
	_garrison = GarrisonService.new()
	_garrison.configure(self)
	_wildlife = WildlifeService.new()
	_wildlife.configure(self)
	_visibility = VisibilityRuntime.new()
	_visibility.configure(self)
	_messages = ErrorMessageService.new()
	_messages.configure(self)
	_production_service = SkirmishProductionService.new()
	_production_service.configure(_unit_definitions)
	_conversion_service = ConversionService.new()
	_conversion_service.configure(self)
	_conversion_service.conversion_started.connect(_on_conversion_started)
	_conversion_service.conversion_completed.connect(_on_conversion_completed)
	_conversion_service.conversion_cancelled.connect(_on_conversion_cancelled)
	_conversion_service.conversion_reverted.connect(_on_conversion_reverted)
	for formation_id: StringName in FormationRules.FORMATIONS:
		_formation_multipliers[formation_id] = Vector4(
			_sanitize_formation_multiplier(FormationRules.get_move_speed_multiplier(formation_id)),
			_sanitize_formation_multiplier(FormationRules.get_range_multiplier(formation_id)),
			_sanitize_formation_multiplier(FormationRules.get_damage_multiplier(formation_id)),
			_sanitize_formation_multiplier(FormationRules.get_armor_multiplier(formation_id))
		)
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
	_hero_rpg_service.relic_drop_ping.connect(_on_hero_rpg_relic_drop_ping)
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
	_refresh_map_cache()
	if not String(ai_profile_id).is_empty():
		_ai_profile_id = MatchSetupState.sanitize_ai_profile(ai_profile_id)
	else:
		_ai_profile_id = MatchSetupState.get_ai_profile_id()
	_navigation.reset_for_configure()
	_invalidate_live_unit_cache()
	_passive_income_cache.clear()
	_passive_income_version += 1
	_unit_spacing.reset()
	_resource_map_context.clear()
	_placement_service.reset()
	_unlocked_list_cache.clear()
	_visibility.reset_configure()
	_territory_options.clear()
	_combat_options.clear()
	_resources_gathered.clear()
	_combat_resolver.set_morale_enabled(false)
	_transport.reset()
	_ghost_resource_anchors.clear()
	_garrison.reset()
	if _technology_service != null:
		# New match/configure starts with fresh research state (no leaked transport bonuses).
		_technology_service.configure(TechnologyTree.new(_technology_definitions))
	_wall_breach_states.clear()
	_wall_gate_pairs.clear()
	_fallen_heroes.clear()
	_sapling_planters.clear()
	_demolish_states.clear()
	if _world3_hero != null:
		_world3_hero.reset()
	if _hero_rpg_service != null:
		_hero_rpg_service.reset()
	_match_options["starting_resources_multiplier"] = GameSettings.STARTING_RESOURCES_DEFAULT_MULTIPLIER
	_match_options["player_hero_id"] = ""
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
	_refresh_ai_player_mask()
	if _is_match_live() and _visibility != null and _visibility.is_enabled():
		_visibility.sync_viewer_ids()
		if _auto_attack_runtime != null:
			_auto_attack_runtime.invalidate_visibility_caches()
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
	_active_player_mask = 0
	for player_id: int in normalized:
		if player_id > 0 and player_id < PLAYER_MASK_LIMIT:
			_active_player_mask |= 1 << player_id
	_hostile_ids_cache.clear()
	_allied_ids_cache.clear()
	if _hostility_mask_table.size() != PLAYER_MASK_LIMIT:
		_hostility_mask_table.resize(PLAYER_MASK_LIMIT)
	_hostility_mask_table.fill(0)
	_invalidate_passive_income()


func _refresh_ai_player_mask() -> void:
	_ai_player_mask = 0
	if _roster == null:
		return
	for ai_id: int in _roster.get_ai_player_ids():
		if ai_id > 0 and ai_id < PLAYER_MASK_LIMIT:
			_ai_player_mask |= 1 << ai_id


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


## Active seat count without allocating the id array (AI budget/planner queries).
func get_active_player_count() -> int:
	return _active_player_ids.size()


## True for FFA/legacy free-for-all matches (each active seat is its own team).
func is_ffa_match() -> bool:
	var count: int = _active_player_ids.size()
	if _roster == null:
		return count >= 3
	return MatchRoster.resolve_effective_team_mode(
		_roster.team_mode, maxi(count, 2)
	) == MatchRoster.TEAM_MODE_FFA


func is_active_player(player_id: int) -> bool:
	if player_id > 0 and player_id < PLAYER_MASK_LIMIT:
		return ((_active_player_mask >> player_id) & 1) != 0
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
## Uses a lazily built per-player bitmask so hot combat/auto-attack checks avoid
## repeated roster/team lookups.
func is_hostile(first_player_id: int, second_player_id: int) -> bool:
	if first_player_id <= 0 or second_player_id <= 0:
		return false
	if first_player_id < PLAYER_MASK_LIMIT and second_player_id < PLAYER_MASK_LIMIT:
		if _hostility_mask_table.size() != PLAYER_MASK_LIMIT:
			_hostility_mask_table.resize(PLAYER_MASK_LIMIT)
			_hostility_mask_table.fill(0)
		var raw_mask: int = _hostility_mask_table[first_player_id]
		if (raw_mask & HOSTILITY_CACHE_SENTINEL) == 0:
			raw_mask = _build_hostility_mask(first_player_id)
		return ((raw_mask >> second_player_id) & 1) != 0
	if not is_active_player(first_player_id) or not is_active_player(second_player_id):
		return false
	if _roster != null:
		return _roster.is_hostile(first_player_id, second_player_id)
	return first_player_id != second_player_id


func _build_hostility_mask(player_id: int) -> int:
	var mask: int = HOSTILITY_CACHE_SENTINEL
	if is_active_player(player_id):
		for other_id: int in _active_player_ids:
			if other_id == player_id or other_id <= 0 or other_id >= PLAYER_MASK_LIMIT:
				continue
			var hostile: bool = (
				_roster.is_hostile(player_id, other_id) if _roster != null
				else true
			)
			if hostile:
				mask |= 1 << other_id
	_hostility_mask_table[player_id] = mask
	return mask


func get_hostile_player_ids(player_id: int) -> Array[int]:
	if not is_active_player(player_id):
		return [] as Array[int]
	var cached: Variant = _hostile_ids_cache.get(player_id)
	if cached is Array:
		return cached as Array[int]
	var result: Array[int] = []
	for other_id: int in _active_player_ids:
		if other_id != player_id and is_hostile(player_id, other_id):
			result.append(other_id)
	result.sort()
	_hostile_ids_cache[player_id] = result
	return result


func get_allied_player_ids(player_id: int) -> Array[int]:
	if not is_active_player(player_id):
		return [] as Array[int]
	var cached: Variant = _allied_ids_cache.get(player_id)
	if cached is Array:
		return cached as Array[int]
	var result: Array[int] = []
	for other_id: int in _active_player_ids:
		if other_id != player_id and not is_hostile(player_id, other_id):
			result.append(other_id)
	result.sort()
	_allied_ids_cache[player_id] = result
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
	if _ai_manager == null:
		_ai_manager = SkirmishAiManager.new()
	_ai_manager.configure(self, _ai_controllers, get_ai_runtime_config())


func is_ai_player(player_id: int) -> bool:
	if _roster != null:
		if player_id > 0 and player_id < PLAYER_MASK_LIMIT:
			return ((_ai_player_mask >> player_id) & 1) != 0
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
	if _has_option(options, "starting_resources_multiplier"):
		_match_options["starting_resources_multiplier"] = GameSettings.normalize_starting_resources_multiplier(
			_option_value(options, "starting_resources_multiplier")
		)
	if _has_option(options, "player_hero_id"):
		_match_options["player_hero_id"] = String(NationHeroCatalog.sanitize_hero_id(
			_option_value(options, "player_hero_id")
		))
	_invalidate_passive_income()


## Configured starting-resources multiplier (always an allowed value; 1.0 when
## unset/legacy options were passed).
func get_starting_resources_multiplier() -> float:
	return GameSettings.normalize_starting_resources_multiplier(
		_match_options.get("starting_resources_multiplier", GameSettings.STARTING_RESOURCES_DEFAULT_MULTIPLIER)
	)


## Deterministic starting-grant scaling for one resource stack: rounds half
## away from zero (`roundi`) and clamps to 0..[constant MAX_STARTING_RESOURCE_AMOUNT].
static func scale_starting_resource_amount(base_amount: int, multiplier: float) -> int:
	var factor: float = GameSettings.normalize_starting_resources_multiplier(multiplier)
	var scaled: float = float(maxi(base_amount, 0)) * factor
	if not is_finite(scaled):
		return 0
	return clampi(roundi(scaled), 0, MAX_STARTING_RESOURCE_AMOUNT)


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
	if not _begin_start_match():
		return
	_spawn_resource_layout()
	_finish_start_match()


## Cooperative loading-screen variant of [method start_match]: authoritative
## reset is identical, resource-node spawning is time-sliced (<=8 ms per frame)
## while physics is paused, then the finish phase runs atomically. The final
## world state/spawn order is identical to [method start_match].
func start_match_staged(progress: Callable = Callable()) -> void:
	if not _begin_start_match():
		return
	var was_physics_processing: bool = is_physics_processing()
	set_physics_process(false)
	await _spawn_resource_layout_staged(progress)
	if not is_inside_tree():
		set_physics_process(was_physics_processing)
		return
	_finish_start_match()
	set_physics_process(was_physics_processing)


func _begin_start_match() -> bool:
	if _match_started:
		return false
	if _map == null:
		push_error("SkirmishWorld.start_match requires configure(map) first.")
		return false
	_refresh_map_cache()
	_match_started = true
	_match_over = false
	_winner_player_id = 0
	_winner_team_id = 0
	_match_result = {}
	_resources_gathered.clear()
	for active_id: int in _active_player_ids:
		_resources_gathered[active_id] = _zero_gathered_resources()
	_eliminated_players.clear()
	_exposed_players.clear()
	_collapse_deadlines.clear()
	_resign_elimination_in_progress = false
	_next_entity_id = 1
	_invalidate_live_unit_cache()
	_unit_spacing.reset()
	_wildlife.reset_match()
	_clear_natural_obstacle_grid()
	_fallen_heroes.clear()
	_move_stall_time.clear()
	_attack_route_targets.clear()
	_order_queues.clear()
	_command_orders.clear()
	_unit_formations.clear()
	_unit_formation_multiplier_cache.clear()
	_has_channeling_channels = false
	_unit_tick_count = 0
	_under_attack_alert_cooldowns.clear()
	_world_sim_time = 0.0
	_match_elapsed_seconds = 0.0
	_passive_income_cache.clear()
	_passive_income_version += 1
	_invalidate_routes()
	_wall_chain_queues.clear()
	_wall_gate_pairs.clear()
	_wall_breach_states.clear()
	_sapling_planters.clear()
	_demolish_states.clear()
	_transport.reset()
	_ghost_resource_anchors.clear()
	_garrison.reset()
	_combat_resolver.reset()
	_combat_resolver.set_morale_enabled(is_combat_morale_enabled())
	if _conversion_service != null:
		_conversion_service.reset()
	if _hero_ranged_service != null:
		_hero_ranged_service.reset()
	if _hero_skill_service != null:
		_hero_skill_service.reset()
	if _world3_hero != null:
		_world3_hero.reset()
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
	var starting_multiplier: float = get_starting_resources_multiplier()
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
		# The multiplier scales the full grant (base + nation bonus) so 0x is
		# always zero and 1x reproduces the legacy totals exactly.
		var inventory := ResourceInventory.new(
			scale_starting_resource_amount(STARTING_WOOD + bonus_wood, starting_multiplier),
			scale_starting_resource_amount(STARTING_STONE + bonus_stone, starting_multiplier),
			scale_starting_resource_amount(STARTING_GOLD + bonus_gold, starting_multiplier),
			scale_starting_resource_amount(STARTING_FOOD + bonus_food, starting_multiplier)
		)
		inventory.changed.connect(_on_inventory_changed.bind(player_id))
		_economies[player_id] = inventory
		_technology_service.configure_player(player_id)
		_age_service.configure_player(player_id)
	return true


func _finish_start_match() -> void:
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
	if _ai_manager != null:
		_ai_manager.set_runtime_config(get_ai_runtime_config())
		_ai_manager.reset()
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


func get_ai_controller_count() -> int:
	return _ai_controllers.size()


## A* cells expanded by the latest route search (deterministic work measure).
func get_last_route_expansions() -> int:
	return _navigation.last_route_expansions


func get_ai_controllers() -> Dictionary:
	return _ai_controllers.duplicate()


## Central AI scheduler that time-slices every AI nation across live ticks.
func get_ai_manager() -> SkirmishAiManager:
	return _ai_manager


## Shared Inspector-editable AI performance/difficulty config for this world.
## Lazily loads data/ai_runtime/default.tres when no explicit override was set.
func get_ai_runtime_config() -> AiRuntimeConfig:
	if _ai_runtime_config == null:
		_ai_runtime_config = AiRuntimeConfig.load_default()
	return _ai_runtime_config


## Installs a per-world AI runtime config override (validated copy) and updates
## the central scheduler. Controllers read it live through the world getter.
func set_ai_runtime_config(config: AiRuntimeConfig) -> void:
	if config == null:
		_ai_runtime_config = AiRuntimeConfig.load_default()
	else:
		_ai_runtime_config = config.sanitized_copy()
	if _ai_manager != null:
		_ai_manager.set_runtime_config(_ai_runtime_config)
		_ai_manager.reset()


# --- Vision, fog of war & auto-attack ---------------------------------------

func get_visibility_service() -> VisibilityService:
	return _visibility.service()


## Deterministic forced fog refresh ignoring cadence/dirty state (returns true
## when any viewer grid revision changed).
func refresh_visibility() -> bool:
	return _visibility.force_refresh()


func is_fog_enabled() -> bool:
	return bool(_match_options["fog_of_war_enabled"])


## Active viewer ids that need fog grids: human seats only. AI players do not
## use HUD/minimap/fog views, so their grids are never built or rasterised.
func get_fog_viewer_ids() -> Array[int]:
	var viewer_ids: Array[int] = []
	if _roster != null:
		for player_id: int in _roster.get_human_player_ids():
			if is_active_player(player_id) and not viewer_ids.has(player_id):
				viewer_ids.append(player_id)
	elif is_active_player(PLAYER_ID):
		viewer_ids.append(PLAYER_ID)
	viewer_ids.sort()
	return viewer_ids


func is_auto_attack_enabled() -> bool:
	return bool(_match_options["auto_attack_enabled"])


func get_auto_attack_target_id(unit_entity_id: int) -> int:
	return _auto_attack_runtime.get_target_id(unit_entity_id)


func is_unit_auto_attacking(unit_entity_id: int) -> bool:
	return _auto_attack_runtime.is_auto_attacking(unit_entity_id)


func get_entity_vision_range(entity: Node3D) -> float:
	if entity == null or not is_instance_valid(entity):
		return 0.0
	if not entity.has_method("get_vision_range"):
		return 0.0
	var value: float = float(entity.call("get_vision_range"))
	return value if is_finite(value) and value > 0.0 else 0.0


func is_position_visible_to(player_id: int, world_position: Vector3) -> bool:
	if not is_fog_enabled() or is_ai_player(player_id):
		return true
	return _visibility.is_position_visible(player_id, world_position)


func is_position_explored_to(player_id: int, world_position: Vector3) -> bool:
	if not is_fog_enabled() or is_ai_player(player_id):
		return true
	return _visibility.is_position_explored(player_id, world_position)


func get_fog_state_at(player_id: int, world_position: Vector3) -> int:
	if not is_fog_enabled() or is_ai_player(player_id):
		return FogGrid.STATE_VISIBLE
	return _visibility.get_state_at(player_id, world_position)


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
	if is_ai_player(player_id):
		return true
	var raw_owner: Variant = entity.get("owner_player_id")
	var owner_id: int = int(raw_owner) if (raw_owner is int or raw_owner is float) else 0
	if owner_id > 0 and owner_id == player_id:
		return true
	if (
		owner_id > 0 and is_active_player(owner_id) and is_active_player(player_id)
		and not is_hostile(player_id, owner_id)
	):
		return true
	return _visibility.is_entity_visible(player_id, owner_id, entity.position)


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
	_auto_attack_runtime.clear_auto_attack(unit_entity_id)


func _rebuild_resource_map_context() -> void:
	_resource_map_context = {
		"bounds": get_bounds(),
		"is_dry": Callable(_world3_entity_hooks, "_is_resource_position_dry"),
		"walkable": Callable(self, "_is_wild_animal_position_walkable"),
		"sheep_walkable": Callable(self, "_is_sheep_position_allowed"),
		"ground_height": Callable(self, "_ground_height_at"),
		"plan_route": Callable(self, "plan_land_route"),
	}


func _in_bounds_exclusive(x: float, z: float, inset: float) -> bool:
	if _map == null:
		return false
	if _map.definition != _cached_map_definition:
		_refresh_map_cache()
	var bounds: Rect2 = _cached_bounds
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return false
	var min_x: float = bounds.position.x + inset
	var max_x: float = bounds.end.x - inset
	var min_z: float = bounds.position.y + inset
	var max_z: float = bounds.end.y - inset
	if max_x <= min_x or max_z <= min_z:
		return false
	return x >= min_x and x < max_x and z >= min_z and z < max_z


## Sheep walk predicate matching [WildAnimalContext.position_allowed]: bounds
## inset plus dry land, without the wild-animal obstacle probe.
func _is_sheep_position_allowed(x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if not _in_bounds_exclusive(x, z, 0.15):
		return false
	return _navigation.is_position_dry_for_resource(x, z)


func _setup_visibility() -> void:
	_auto_attack_runtime.reset()
	_visibility.setup_visibility()


## Rebuilds every active viewer grid (own + allied sources). Returns true when
## any grid revision changed and emits visibility_updated per changed viewer.
func _update_visibility() -> bool:
	return _visibility.update_visibility()


# --- Nations ----------------------------------------------------------------

## Assigns [param nation_id] to an active [param player_id]. Accepts full ids
## ("nation.aurelith") or short names ("aurelith"); random/unknown are rejected.
func set_player_nation(player_id: int, nation_id: StringName) -> bool:
	return _world3_nation_tech.set_player_nation(player_id, nation_id)


## Nation definition for [param player_id]; players 1/2 default to Aurelith and
## Ironvale when none was assigned (null for any other id).
func get_player_nation(player_id: int) -> NationDefinition:
	return _world3_nation_tech.get_player_nation(player_id)


func get_player_nation_id(player_id: int) -> StringName:
	return _world3_nation_tech.get_player_nation_id(player_id)


## Sanitized nation modifiers for [param player_id] (all 13 multipliers plus a
## copy of starting_resources; neutral 1.0 payload for unknown players).
func get_nation_modifiers(player_id: int) -> Dictionary:
	return _world3_nation_tech.get_nation_modifiers(player_id)


func get_nation_unit_max_health(player_id: int, definition: UnitDefinition) -> float:
	return _world3_nation_tech.get_nation_unit_max_health(player_id, definition)


## Outgoing damage multiplier for [param definition] under its owner's nation:
## melee roles (infantry/cavalry/support) use melee_damage_multiplier, ranged
## roles use ranged_damage_multiplier; other roles stay neutral.
func get_nation_unit_damage_multiplier(player_id: int, definition: UnitDefinition) -> float:
	return _world3_nation_tech.get_nation_unit_damage_multiplier(player_id, definition)


func get_nation_unit_speed_multiplier(player_id: int, definition: UnitDefinition) -> float:
	return _world3_nation_tech.get_nation_unit_speed_multiplier(player_id, definition)


func get_nation_gather_multiplier(player_id: int, gathered_kind: StringName) -> float:
	return _world3_nation_tech.get_nation_gather_multiplier(player_id, gathered_kind)


func get_nation_gold_income_multiplier(player_id: int) -> float:
	return _world3_nation_tech.get_nation_gold_income_multiplier(player_id)


func get_nation_food_income_multiplier(player_id: int) -> float:
	return _world3_nation_tech.get_nation_food_income_multiplier(player_id)


func get_nation_research_speed_multiplier(player_id: int) -> float:
	return _world3_nation_tech.get_nation_research_speed_multiplier(player_id)


func get_nation_building_hp_multiplier(player_id: int) -> float:
	return _world3_nation_tech.get_nation_building_hp_multiplier(player_id)


func _is_assignable_nation(definition: NationDefinition) -> bool:
	return _world3_nation_tech._is_assignable_nation(definition)


func _ensure_player_nations() -> void:
	_world3_nation_tech._ensure_player_nations()


func _player_owns_nation(player_id: int, nation: NationDefinition) -> bool:
	return _world3_nation_tech._player_owns_nation(player_id, nation)


## &"nation_locked" when [param item_id] is another nation's unique content,
## &"" when shared or owned by [param player_id]'s nation.
func _nation_lock_reason(player_id: int, item_id: StringName) -> StringName:
	return _world3_nation_tech._nation_lock_reason(player_id, item_id)


func _unit_damage_role(definition: UnitDefinition) -> StringName:
	return _world3_nation_tech._unit_damage_role(definition)


## Tech/age-resolved unit stats with nation max-health and speed modifiers
## folded in (nation damage applies when the unit deals damage).
func _resolve_unit_stats_for(player_id: int, definition: UnitDefinition) -> Dictionary:
	return _world3_nation_tech._resolve_unit_stats_for(player_id, definition)


## Tech/age-resolved building stats with the nation building_hp_multiplier folded in.
func _resolve_building_stats_for(player_id: int, definition: BuildingDefinition) -> Dictionary:
	return _world3_nation_tech._resolve_building_stats_for(player_id, definition)


func _collect_resource_layout() -> Array[Dictionary]:
	var layout: Array[Dictionary] = []
	var definition: MapDefinition = get_map_definition()
	if definition != null:
		layout = MapGenerator.build_resource_layout(definition)
	if layout.is_empty():
		layout = NODE_LAYOUT
	return layout


func _spawn_layout_entry(entry: Dictionary) -> void:
	var kind: StringName = entry["kind"] as StringName
	var raw_pos: Vector2 = entry["pos"] as Vector2
	var adjusted: Vector2 = _animal_spawn_position(kind, raw_pos)
	if not is_finite(adjusted.x) or not is_finite(adjusted.y):
		return
	_spawn_resource_node(
		kind,
		int(entry["amount"]),
		adjusted,
		entry.get("variant", &"") as StringName
	)


func _spawn_resource_layout() -> void:
	for entry: Dictionary in _collect_resource_layout():
		_spawn_layout_entry(entry)
	_spawn_ghost_player_economy()


func _spawn_resource_layout_staged(progress: Callable = Callable()) -> void:
	var layout: Array[Dictionary] = _collect_resource_layout()
	var total: int = maxi(layout.size(), 1)
	var index: int = 0
	var frame_start_usec: int = Time.get_ticks_usec()
	var last_percent: int = -1
	while index < layout.size():
		if not is_inside_tree():
			return
		_spawn_layout_entry(layout[index])
		index += 1
		var percent: int = int((index * 10) / total)
		if progress.is_valid() and percent != last_percent:
			last_percent = percent
			progress.call(float(index) / float(total))
		if Time.get_ticks_usec() - frame_start_usec >= 8000:
			await get_tree().process_frame
			frame_start_usec = Time.get_ticks_usec()
	if progress.is_valid():
		progress.call(1.0)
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
			Vector3(candidate.x, 0.0, candidate.y), other.position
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
		if is_instance_valid(node) and Vector2(node.position.x, node.position.z).distance_to(candidate) < ANIMAL_NODE_CLEARANCE:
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
		var registered_unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		_unit_entities.append(registered_unit)
		if _live_unit_cache_ready:
			var registered_state: UnitState = registered_unit._state
			if registered_state != null and registered_state._is_alive:
				_append_live_unit(registered_unit)
		if _unit_affects_passive_income(registered_unit):
			_invalidate_passive_income()
		_visibility.mark_dirty()
	elif entity is BuildingEntity:
		_building_entities.append(entity as BuildingEntity)
		_building_layout_revision += 1
		_invalidate_passive_income()
		_visibility.mark_dirty()
	elif entity is ResourceNodeEntity:
		var registered_resource: ResourceNodeEntity = entity as ResourceNodeEntity
		_resource_node_entities.append(registered_resource)
		_resource_node_revision += 1
		_world3_entity_hooks.on_resource_node_registered(registered_resource)
		_bounds_new_resource_nodes.append(registered_resource)
	add_child(entity)
	entity_spawned.emit(entity)


## Removes one registered entity from _entities and its maintained kind list.
func _unregister_entity(entity_id: int, entity: Node3D) -> void:
	_entities.erase(entity_id)
	if entity is SkirmishUnitEntity:
		var removed_unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		var defer_refresh: bool = _unit_entities.size() > FOG_DEFER_DEATH_MIN_UNITS
		_unit_entities.erase(removed_unit)
		_remove_unit_from_live_cache(removed_unit)
		if _unit_affects_passive_income(removed_unit):
			_invalidate_passive_income()
		_visibility.mark_dirty(not defer_refresh)
	elif entity is BuildingEntity:
		_building_entities.erase(entity as BuildingEntity)
		_building_obb_cache.erase(entity_id)
		_building_layout_revision += 1
		_invalidate_passive_income()
		_visibility.mark_dirty()
	elif entity is ResourceNodeEntity:
		var removed_resource: ResourceNodeEntity = entity as ResourceNodeEntity
		_resource_node_entities.erase(removed_resource)
		_resource_node_revision += 1
		_world3_entity_hooks.on_resource_node_unregistered(removed_resource)
		_bounds_new_resource_nodes.erase(removed_resource)
		_bounds_dynamic_resource_nodes.erase(removed_resource)


## Marks the cached dynamic resource-node sets stale (call after mutating node
## kinds/stages outside register/unregister).
func mark_resource_nodes_dirty() -> void:
	_resource_node_revision += 1
	_world3_entity_hooks.rebuild_resource_index()


## Reconciles one resource node's shared index membership after a state change
## (carry pickup/drop, depletion/regrow, ownership or kill transition).
func notify_resource_node_state_changed(node: ResourceNodeEntity) -> void:
	_world3_entity_hooks.on_resource_node_state_changed(node)
	_resource_node_revision += 1


## Reconciles one resource node after its resource kind changed in place.
func notify_resource_node_reclassified(node: ResourceNodeEntity, old_kind: StringName) -> void:
	_world3_entity_hooks.on_resource_node_reclassified(node, old_kind)
	_resource_node_revision += 1


func _invalidate_passive_income() -> void:
	_passive_income_version += 1


## True when a unit can influence the passive-income breakdown or gold-income
## multiplier chain (workers/specializations, trade/naval units, heroes).
## Ordinary combat soldiers never contribute; skipping their register/death
## invalidation keeps the breakdown cache warm during large battles.
func _unit_affects_passive_income(unit: SkirmishUnitEntity) -> bool:
	var definition: UnitDefinition = unit.definition if unit != null else null
	if definition == null:
		return true
	if definition.role == &"worker" or definition.role == &"naval":
		return true
	if definition.trade_gold_per_second != 0.0:
		return true
	if unit.has_meta(&"is_hero"):
		return true
	return _hero_unit_definitions.has(definition.unit_id)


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
## Wooden bridges sit at water_level over water, at the terrain anchor on land,
## and at max(water_level, ground samples) when the footprint mixes both so
## the deck always clears the surface below it.
func _footprint_ground_heights(
	map_definition: MapDefinition, position: Vector3, footprint: Vector2, yaw: float
) -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	var half: Vector2 = footprint * 0.5
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	for local_x: float in [-half.x, 0.0, half.x]:
		for local_z: float in [-half.y, 0.0, half.y]:
			var wx: float = position.x + local_x * c + local_z * s
			var wz: float = position.z - local_x * s + local_z * c
			heights.append(TerrainShape.height_at(map_definition, wx, wz))
	return heights


## Wall/gate skirt depth: reaches the lowest footprint terrain below the
## median wall anchor so downhill slopes never show a gap while flat ground
## keeps the standard foundation depth.
func _foundation_skirt_depth_for(
	definition: BuildingDefinition, position: Vector3, yaw: float, anchor_y: float
) -> float:
	if (
		definition == null or definition.is_bridge or definition.is_ditch
		or not definition.blocks_movement
	):
		return BuildingGrounding.SKIRT_DEPTH
	var map_definition: MapDefinition = get_map_definition()
	if map_definition == null:
		return BuildingGrounding.SKIRT_DEPTH
	var heights: PackedFloat32Array = _footprint_ground_heights(
		map_definition, position, definition.footprint, yaw
	)
	var min_ground: float = anchor_y
	for height: float in heights:
		min_ground = minf(min_ground, height)
	return clampf(
		maxf(BuildingGrounding.SKIRT_DEPTH, anchor_y - min_ground + 0.35),
		BuildingGrounding.SKIRT_DEPTH, BuildingGrounding.MAX_SKIRT_DEPTH
	)


func _building_anchor_y(definition: BuildingDefinition, position: Vector3, yaw: float = 0.0) -> float:
	var map_definition: MapDefinition = get_map_definition()
	if definition == null or map_definition == null:
		return _ground_height_at(position.x, position.z)
	var footprint: Vector2 = definition.footprint
	var is_bridge: bool = definition.is_bridge
	if definition.is_ditch:
		# Ditches anchor to the median land sample of their footprint (water
		# samples at the shoreline are ignored) so the trench/banks stay visible
		# and the water surface sits just above the bank-side ground.
		var ditch_heights: PackedFloat32Array = PackedFloat32Array()
		var half_d: Vector2 = footprint * 0.5
		var cd: float = cos(yaw)
		var sd: float = sin(yaw)
		for local_x: float in [-half_d.x, 0.0, half_d.x]:
			for local_z: float in [-half_d.y, 0.0, half_d.y]:
				var wx: float = position.x + local_x * cd + local_z * sd
				var wz: float = position.z - local_x * sd + local_z * cd
				if TerrainShape.is_water(map_definition, wx, wz, 0.0):
					continue
				ditch_heights.append(TerrainShape.height_at(map_definition, wx, wz))
		if ditch_heights.is_empty():
			return TerrainShape.height_at(map_definition, position.x, position.z)
		ditch_heights.sort()
		return ditch_heights[ditch_heights.size() / 2]
	if definition.blocks_movement and not is_bridge:
		# Walls/gates use the median footprint height so uphill terrain embeds
		# the wall into mountain cliffs instead of lifting the whole segment onto
		# a tall plinth; the adaptive foundation skirt seals the downhill side.
		var wall_heights: PackedFloat32Array = _footprint_ground_heights(
			map_definition, position, footprint, yaw
		)
		wall_heights.sort()
		return wall_heights[wall_heights.size() / 2]
	if is_zero_approx(yaw) and not is_bridge:
		return BuildingGrounding.sample_anchor_y(map_definition, position, footprint)
	# Rotated bridges sample their true OBB corners and edge midpoints so the
	# deck clears sloped shores.
	var half: Vector2 = footprint * 0.5
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	var anchor: float = TerrainShape.height_at(map_definition, position.x, position.z)
	var bridge_over_water: bool = is_bridge and TerrainShape.is_water(
		map_definition, position.x, position.z, 0.0
	)
	for local_x: float in [-half.x, 0.0, half.x]:
		for local_z: float in [-half.y, 0.0, half.y]:
			if is_zero_approx(local_x) and is_zero_approx(local_z):
				continue
			var wx: float = position.x + local_x * c + local_z * s
			var wz: float = position.z - local_x * s + local_z * c
			anchor = maxf(anchor, TerrainShape.height_at(map_definition, wx, wz))
			if (
				is_bridge and not bridge_over_water
				and TerrainShape.is_water(map_definition, wx, wz, 0.0)
			):
				bridge_over_water = true
	if is_bridge:
		if bridge_over_water:
			return maxf(get_water_level(), anchor)
		return anchor
	return anchor


## Effective placement yaw: every placed building keeps its full normalized
## rotation.y (free rotation for ordinary buildings, walls, gates, towers,
## bridges and ditches).
func _normalize_building_yaw(definition: BuildingDefinition, yaw: float) -> float:
	if definition == null:
		return 0.0
	return WallLinePlanner.normalize_free_yaw(yaw)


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
	var pos: Vector3 = building.position
	var yaw: float = building.get_yaw()
	var cached_variant: Variant = _building_obb_cache.get(building.entity_id)
	if cached_variant is Dictionary:
		var cached: Dictionary = cached_variant as Dictionary
		if (
			is_equal_approx(float(cached.get("x", 0.0)), pos.x)
			and is_equal_approx(float(cached.get("z", 0.0)), pos.z)
			and is_equal_approx(float(cached.get("yaw", 0.0)), yaw)
			and (cached.get("footprint", Vector2.ZERO) as Vector2).is_equal_approx(footprint)
		):
			return cached.get("obb") as Dictionary
	var obb: Dictionary = FootprintCollision.make_building_obb(pos, footprint, yaw)
	_building_obb_cache[building.entity_id] = {
		"x": pos.x, "z": pos.z, "yaw": yaw, "footprint": footprint, "obb": obb,
	}
	return obb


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
	var anchor_y: float = _building_anchor_y(definition, position, effective_yaw)
	if definition.is_bridge:
		anchor_y = _bridge_anchor_clear_of_filled_ditches(
			definition, position, effective_yaw, anchor_y
		)
	var building := BuildingEntity.new()
	building.foundation_skirt_depth = _foundation_skirt_depth_for(
		definition, position, effective_yaw, anchor_y
	)
	var building_entity_id: int = _next_entity_id
	_next_entity_id += 1
	var stats: Dictionary = _resolve_building_stats_for(player_id, definition)
	building.setup(building_entity_id, definition, player_id, constructed, stats)
	if constructed and (definition.is_bridge or definition.is_ditch):
		building.owner_player_id = 0
		building.mark_natural_feature()
	building.rotation.y = effective_yaw
	building.position = Vector3(position.x, anchor_y, position.z)
	if definition.is_ditch and constructed:
		building.set_ditch_water_filled(false)
	if definition.is_field():
		building.ensure_field_state(constructed)
		building.apply_field_visual(building.get_field_state().get_state())
	building.get_state().died.connect(_on_building_died.bind(building))
	_register_entity(building, building_entity_id)
	_initialize_gate_state(building)
	var blocks_land: bool = _definition_blocks_land_units(definition) or definition.is_bridge or definition.is_ditch
	if blocks_land:
		var corner_radius: float = definition.footprint.length() * 0.5
		var reach: float = corner_radius + UNIT_BODY_RADIUS + 2.0
		_invalidate_routes_in_rect(Rect2(
			position.x - reach, position.z - reach, reach * 2.0, reach * 2.0
		))
		# Fresh sites AND pre-constructed placements (e.g. starting Town Center,
		# tests) push every overlapping living land unit out immediately.
		_push_units_out_of_completed_wall(building)
	if definition.is_ditch:
		_recompute_ditch_water_state()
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
		or task == SkirmishUnitEntity.TASK_DEMOLISH or task == SkirmishUnitEntity.TASK_PLANT
	)


func _replan_moving_land_units_for_open_gate(gate: BuildingEntity) -> void:
	var gate_pos: Vector3 = gate.position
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
		if not unit.has_move_via() and _planar_distance_xz(unit.position, gate_pos) > 16.0:
			continue
		if _planar_distance_xz(unit.position, gate_pos) > 28.0 and not unit.has_move_via():
			continue
		if _move_replan_plans_this_tick >= MAX_MOVE_REPLAN_ROUTE_PLANS_PER_TICK:
			continue
		_move_replan_plans_this_tick += 1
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
		var dx: float = unit.position.x - gate.position.x
		var dz: float = unit.position.z - gate.position.z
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
			obb, Vector2(unit.position.x, unit.position.z),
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
	var spawn_y: float = (
		get_naval_water_y_at(spawn_spot.x, spawn_spot.z) if definition.is_naval()
		else get_land_ground_y(spawn_spot.x, spawn_spot.z)
	)
	unit.position = Vector3(spawn_spot.x, spawn_y, spawn_spot.z)
	# Bind the navigation service directly: identical blocker predicate with no
	# Callable dispatch on every movement step.
	unit.set_navigation_blocker(_navigation, UNIT_BODY_RADIUS, definition.movement_domain)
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


func _refresh_map_cache() -> void:
	if _map == null:
		_cached_map_definition = null
		_cached_bounds = Rect2()
		_cached_water_level = 0.0
		_terrain_height_cache.configure(null, Rect2())
		return
	var definition: MapDefinition = _map.definition
	_cached_map_definition = definition
	_cached_bounds = definition.playable_bounds if definition != null else Rect2()
	_terrain_height_cache.configure(definition, _cached_bounds)
	if definition != null and definition.has_water():
		_cached_water_level = definition.water_level
	else:
		_cached_water_level = 0.0
	_ford_bounds_valid = false
	if definition != null and not definition.ford_points.is_empty() and definition.ford_radius > 0.0:
		var fradius: float = definition.ford_radius
		var fpoints: PackedVector2Array = definition.ford_points
		_ford_min_x = fpoints[0].x - fradius
		_ford_max_x = fpoints[0].x + fradius
		_ford_min_z = fpoints[0].y - fradius
		_ford_max_z = fpoints[0].y + fradius
		for fi: int in range(1, fpoints.size()):
			var fp: Vector2 = fpoints[fi]
			if fp.x - fradius < _ford_min_x: _ford_min_x = fp.x - fradius
			if fp.x + fradius > _ford_max_x: _ford_max_x = fp.x + fradius
			if fp.y - fradius < _ford_min_z: _ford_min_z = fp.y - fradius
			if fp.y + fradius > _ford_max_z: _ford_max_z = fp.y + fradius
		_ford_bounds_valid = true


func _ground_height_at(x: float, z: float) -> float:
	if _map == null:
		return 0.0
	var definition: MapDefinition = _map.definition
	if definition == null:
		return 0.0
	# Equivalent to TerrainShape.snapped_height_at(definition, Vector3(x, 0, z))
	# without building a Vector3 or going through the map node method.
	var cached_y: float = _terrain_height_cache.sample(x, z)
	if not is_nan(cached_y):
		return cached_y
	var half: Vector2 = definition.ground_size * 0.5
	return TerrainShape.height_at(
		definition,
		clampf(x, -half.x, half.x),
		clampf(z, -half.y, half.y)
	)


## World Y of the constructed wooden bridge deck surface under (x, z), or NAN
## when the point is not on a completed alive bridge deck.
func get_bridge_deck_y_at(x: float, z: float) -> float:
	return _navigation.get_bridge_deck_y_at(x, z)


## True when (x, z) lies on a constructed alive wooden bridge deck (optional
## [param margin] expands the deck OBB, e.g. unit radius shoulder checks).
func is_position_on_bridge_deck(x: float, z: float, margin: float = 0.0) -> bool:
	return _navigation.is_position_on_bridge_deck(x, z, margin)


## Raises a bridge anchor so its walkable deck clears the water surface of any
## completed water-filled ditch the bridge spans.
func _bridge_anchor_clear_of_filled_ditches(
	definition: BuildingDefinition, position: Vector3, yaw: float, anchor_y: float
) -> float:
	if definition == null or not definition.is_bridge:
		return anchor_y
	var bridge_obb: Dictionary = _definition_obb(definition, position, yaw)
	var result: float = anchor_y
	for other: BuildingEntity in _building_entities:
		if not is_instance_valid(other) or not other.is_alive() or other.definition == null:
			continue
		if not other.definition.is_ditch or not other.is_constructed():
			continue
		if not other.is_ditch_water_filled():
			continue
		var ditch_obb: Dictionary = get_building_obb(other)
		if not FootprintCollision.obb_overlap(bridge_obb, ditch_obb, 0.0):
			continue
		var ditch_surface: float = DitchRules.water_surface_y(other.position.y)
		result = maxf(
			result, ditch_surface - WoodenBridgeModel.DECK_SURFACE_Y + 0.03
		)
	return result


## Recomputes water fill for all ditch connected components from scratch.
## Completed components touching static navigable water fill; dry components
## stay dry; unfinished sites never fill. Toggles visuals and invalidates
## routes when any ditch changed fill state. Returns true when state changed.
func _recompute_ditch_water_state() -> bool:
	if _map == null or _building_entities.is_empty():
		return false
	var map_definition: MapDefinition = get_map_definition()
	if map_definition == null:
		return false
	var entries: Array[Dictionary] = []
	var ditches: Array[BuildingEntity] = []
	for building: BuildingEntity in _building_entities:
		if not is_instance_valid(building) or not building.is_alive() or building.definition == null:
			continue
		if not building.definition.is_ditch:
			continue
		entries.append({
			"id": building.entity_id,
			"obb": _definition_obb(building.definition, building.position, building.get_yaw()),
			"completed": building.is_constructed(),
		})
		ditches.append(building)
	if ditches.is_empty():
		return false
	var flags: Dictionary = DitchRules.compute_filled_flags(entries, map_definition)
	var changed: bool = false
	for building: BuildingEntity in ditches:
		var filled: bool = bool(flags.get(building.entity_id, false))
		if building.is_ditch_water_filled() != filled:
			building.set_ditch_water_filled(filled)
			changed = true
	if changed:
		_invalidate_routes()
	return changed


## True when (x, z) is inside the ship-navigable channel of a completed
## water-filled ditch (optional [param inset] shrinks the channel test).
func is_position_in_filled_ditch_channel(x: float, z: float, inset: float = 0.0) -> bool:
	return _navigation.is_position_in_filled_ditch_channel(x, z, inset)


## Water surface Y under (x, z) for ships: filled ditch channel surface when
## inside a ditch channel (ditch anchor + DitchRules.WATER_SURFACE_OFFSET),
## otherwise the world water level.
func get_naval_water_y_at(x: float, z: float) -> float:
	var ditch_y: float = _navigation.get_ditch_water_y_at(x, z)
	if is_finite(ditch_y):
		return ditch_y
	return get_water_level()


## Standing Y for a land unit at (x, z): bridge deck top when on a constructed
## bridge, otherwise terrain height. Workers, heroes and land units share this
## snap via [method snap_unit_to_ground].
func get_land_ground_y(x: float, z: float) -> float:
	var deck_y: float = _navigation.get_bridge_deck_y_at(x, z)
	if is_finite(deck_y):
		return deck_y
	return _ground_height_at(x, z)


# --- Water / forest helpers -------------------------------------------------

## Authored [MapDefinition] backing the current map, or null when unavailable.
func get_map_definition() -> MapDefinition:
	if _map == null:
		return null
	if _map.definition != _cached_map_definition:
		_refresh_map_cache()
	return _cached_map_definition


func has_water() -> bool:
	if _map != null:
		if _map.definition != _cached_map_definition:
			_refresh_map_cache()
		return _cached_map_definition != null and _cached_map_definition.has_water()
	var definition: MapDefinition = get_map_definition()
	return definition != null and definition.has_water()


## True when the current map has enough navigable still water for meaningful
## naval play (lake/pond area threshold or any ocean). AI naval construction,
## ship training and island crossing use this gate; small ponds/rivers skip
## Docks and fleets.
func has_meaningful_naval_water() -> bool:
	return MapBiomeProfile.has_meaningful_naval_water(get_map_definition())


## True when (x, z) is any gameplay water (lake, ponds, ocean or river, fords
## excluded) or a completed water-filled ditch channel. Positive [param margin]
## shrinks usable static water; ditch channel margin shrinks the channel too.
func is_water_position(x: float, z: float, margin: float = 0.0) -> bool:
	if _map != null and _navigation.is_position_in_filled_ditch_channel(
		x, z, maxf(margin - SHIP_WATER_MARGIN, 0.0)
	):
		return true
	var definition: MapDefinition = get_map_definition()
	if definition == null:
		return false
	return TerrainShape.is_water(definition, x, z, margin)


## True when (x, z) is navigable ship water (lake, ponds or ocean; rivers are
## too narrow for ships) or a completed water-filled ditch channel connected to
## navigable water. Positive [param margin] shrinks usable water; the ditch
## channel already reflects ship width, so only margin beyond the ship water
## margin shrinks it further.
func is_naval_water_position(x: float, z: float, margin: float = 0.0) -> bool:
	if _map != null and _navigation.is_position_in_filled_ditch_channel(
		x, z, maxf(margin - SHIP_WATER_MARGIN, 0.0)
	):
		return true
	var definition: MapDefinition = get_map_definition()
	if definition == null:
		return false
	return TerrainShape.is_naval_water(definition, x, z, margin)


func get_water_level() -> float:
	if _map != null:
		if _map.definition != _cached_map_definition:
			_refresh_map_cache()
		return _cached_water_level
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
	_world3_nation_tech._on_research_started(player_id, tech_id)


func _on_research_completed(player_id: int, tech_id: StringName) -> void:
	_world3_nation_tech._on_research_completed(player_id, tech_id)


func _on_age_advance_started(player_id: int, target_age_id: StringName) -> void:
	_world3_nation_tech._on_age_advance_started(player_id, target_age_id)


func _on_age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName) -> void:
	_world3_nation_tech._on_age_advanced(player_id, previous_age_id, new_age_id)


## Recomputes combined tech x age effects for [param player_id] and applies them
## to existing units and buildings (health ratio preserved; buildings are never
## killed or revived). Gather/build multipliers stack with worker
## specializations inside the entities.
func refresh_player_effects(player_id: int) -> void:
	_world3_nation_tech.refresh_player_effects(player_id)


# --- Getters ----------------------------------------------------------------

## Returns the per-player wallet map: { player_id: ResourceInventory }.
func get_economy() -> Dictionary:
	return _economies


func get_bounds() -> Rect2:
	if _map == null:
		return Rect2()
	if _map.definition != _cached_map_definition:
		_refresh_map_cache()
	return _cached_bounds


func _invalidate_live_unit_cache() -> void:
	_live_units_by_owner.clear()
	_live_unit_cache_ready = false


func _append_live_unit(unit: SkirmishUnitEntity) -> void:
	var owner_id: int = unit.owner_player_id
	var list_variant: Variant = _live_units_by_owner.get(owner_id)
	var list: Array[SkirmishUnitEntity]
	if list_variant is Array:
		list = list_variant as Array[SkirmishUnitEntity]
	else:
		list = [] as Array[SkirmishUnitEntity]
		_live_units_by_owner[owner_id] = list
	list.append(unit)


func _rebuild_live_unit_cache() -> void:
	_live_units_by_owner.clear()
	for unit: SkirmishUnitEntity in _unit_entities:
		if unit == null or not is_instance_valid(unit):
			continue
		var unit_state: UnitState = unit._state
		if unit_state != null and unit_state._is_alive:
			_append_live_unit(unit)
	_live_unit_cache_ready = true


func _remove_unit_from_live_cache(unit: SkirmishUnitEntity) -> void:
	if not _live_unit_cache_ready or unit == null:
		return
	var list_variant: Variant = _live_units_by_owner.get(unit.owner_player_id)
	if list_variant is Array:
		(list_variant as Array[SkirmishUnitEntity]).erase(unit)


func _rebuild_live_units_for_owner(owner_id: int) -> void:
	var list: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _unit_entities:
		if unit == null or not is_instance_valid(unit) or unit.owner_player_id != owner_id:
			continue
		var unit_state: UnitState = unit._state
		if unit_state != null and unit_state._is_alive:
			list.append(unit)
	_live_units_by_owner[owner_id] = list


func _transfer_live_unit_cache_owner(
	unit: SkirmishUnitEntity, previous_owner: int, new_owner: int
) -> void:
	if not _live_unit_cache_ready or unit == null or previous_owner == new_owner:
		return
	var old_list_variant: Variant = _live_units_by_owner.get(previous_owner)
	if old_list_variant is Array:
		(old_list_variant as Array[SkirmishUnitEntity]).erase(unit)
	_rebuild_live_units_for_owner(new_owner)


func get_units(player_id: int) -> Array[SkirmishUnitEntity]:
	if not _live_unit_cache_ready:
		_rebuild_live_unit_cache()
	var list_variant: Variant = _live_units_by_owner.get(player_id)
	if not (list_variant is Array):
		return [] as Array[SkirmishUnitEntity]
	var result: Array[SkirmishUnitEntity] = []
	result.assign(list_variant as Array[SkirmishUnitEntity])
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
	if not _live_unit_cache_ready:
		_rebuild_live_unit_cache()
	var units_by_owner: Dictionary = {}
	var buildings_by_owner: Dictionary = {}
	for owner_id: Variant in _live_units_by_owner.keys():
		var live_list: Array[SkirmishUnitEntity] = _live_units_by_owner[owner_id] as Array[SkirmishUnitEntity]
		if live_list.is_empty():
			continue
		var copied: Array[SkirmishUnitEntity] = []
		copied.assign(live_list)
		units_by_owner[int(owner_id)] = copied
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
		if not is_instance_valid(entity):
			continue
		if entity is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
			if unit._state != null and unit._state._is_alive:
				result.append(unit)
		elif entity is BuildingEntity:
			var building: BuildingEntity = entity as BuildingEntity
			if building.is_alive() and not building.is_natural_feature():
				result.append(building)
		elif entity is ResourceNodeEntity:
			var node: ResourceNodeEntity = entity as ResourceNodeEntity
			if node.is_alive() and not node.is_carried():
				result.append(node)
		elif entity.has_method("is_selectable") and bool(entity.call("is_selectable")):
			result.append(entity)
	return result


## Presentation-active actors (live units + visible buildings) without the
## ~1,700 resource nodes [method get_selectables] includes for picking. Used by
## VFX/audio reconciliation so periodic safety scans stay bounded.
func get_actor_entities() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for unit: SkirmishUnitEntity in _unit_entities:
		if is_instance_valid(unit) and unit._state != null and unit._state._is_alive:
			result.append(unit)
	for building: BuildingEntity in _building_entities:
		if is_instance_valid(building) and building.is_alive() and not building.is_natural_feature():
			result.append(building)
	return result


## Revisions that change which non-unit selectable entities exist or can be
## picked (visibility/fog revisions are tracked separately by the pick cache).
func get_pick_state_version() -> int:
	return _building_layout_revision * 73856093 ^ _resource_node_revision * 19349663


## Presentation-only hover-pick broadphase: appends selectable entities near
## [param rect] (XZ world rectangle) into [param out_nodes]. Uses the resolved
## unit spacing grid, scans all buildings (few, large pick radii) and the shared
## resource spatial index; callers still run the exact geometric picker on the
## returned candidates. Returns false when no broadphase can be provided.
func collect_pick_candidates_in_rect(rect: Rect2, out_nodes: Array) -> bool:
	if _unit_spacing != null and _unit_spacing.can_query_land_rect() \
			and not _unit_spacing.has_naval_units():
		for unit: SkirmishUnitEntity in _unit_spacing.collect_land_units_in_rect(rect):
			if is_instance_valid(unit) and unit._state != null and unit._state._is_alive:
				out_nodes.append(unit)
	else:
		for unit: SkirmishUnitEntity in _unit_entities:
			if not is_instance_valid(unit) or unit._state == null or not unit._state._is_alive:
				continue
			var unit_pos: Vector3 = unit.position
			if rect.has_point(Vector2(unit_pos.x, unit_pos.z)):
				out_nodes.append(unit)
	for building: BuildingEntity in _building_entities:
		if is_instance_valid(building) and building.is_alive() and not building.is_natural_feature():
			out_nodes.append(building)
	_pick_resource_scratch.clear()
	_world3_entity_hooks.collect_resource_nodes_in_rect(rect, _pick_resource_scratch, true)
	for node: ResourceNodeEntity in _pick_resource_scratch:
		if is_instance_valid(node) and node.is_alive() and not node.is_carried():
			out_nodes.append(node)
	return true


## Selectable entities eligible for right-click/attack target picking.
## Completed natural wooden bridges are excluded so clicks over them resolve to
## ground move orders; construction sites remain selectable/attackable as sites.
func get_attack_targets() -> Array[Node3D]:
	return get_selectables()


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
	return _world3_query.get_building_prerequisites(building_id)


## Prerequisites of [param building_id] not yet completed by [param player_id]
## (own, alive, constructed buildings only; order preserved from the definition).
func get_missing_prerequisites(player_id: int, building_id: StringName) -> Array[StringName]:
	return _world3_query.get_missing_prerequisites(player_id, building_id)


func has_building_prerequisites(player_id: int, building_id: StringName) -> bool:
	return _world3_query.has_building_prerequisites(player_id, building_id)


## Short unique role sentence for tooltips/selection (empty when unknown).
func get_building_role_summary(building_id: StringName) -> String:
	return _world3_query.get_building_role_summary(building_id)


## Side-effect-free construction gate. Reason precedence: match_over,
## unknown_building, not_buildable, nation_locked/age_locked, missing_prerequisite,
## not_enough_resources (only when include_cost). No position/terrain/worker checks.
func can_build_building(player_id: int, building_id: StringName, include_cost: bool = true) -> Dictionary:
	return _world3_query.can_build_building(player_id, building_id, include_cost)


## Buildable building ids in deterministic authored order (never upgrade-only).
func get_buildable_building_ids() -> Array[StringName]:
	return _world3_query.get_buildable_building_ids()


## Buildable building ids offered to [param player_id]'s build menu: every
## shared buildable structure plus that player's own nation-unique building
## (age gating stays with [method is_building_unlocked]/[method can_place_building]).
func get_buildable_building_ids_for_player(player_id: int) -> Array[StringName]:
	return _world3_query.get_buildable_building_ids_for_player(player_id)


## Unit ids [param trainer_building_id] can currently train for [param player_id]
## (age-unlocked shared units plus own nation-unique units only).
func get_trainable_unit_ids_for_player(player_id: int, trainer_building_id: StringName) -> Array[StringName]:
	return _world3_query.get_trainable_unit_ids_for_player(player_id, trainer_building_id)


## Upgrade target definition for an existing building. [param target_id] empty
## selects the primary (first) option; unknown/unsupported ids return null.
func get_upgrade_target_definition(building_entity_id: int, target_id: StringName = &"") -> BuildingDefinition:
	return _world3_query.get_upgrade_target_definition(building_entity_id, target_id)

## Target cost for one upgrade option (primary when [param target_id] empty);
## zeros when there is no such upgrade.
func get_upgrade_cost(building_entity_id: int, target_id: StringName = &"") -> Dictionary:
	return _world3_query.get_upgrade_cost(building_entity_id, target_id)


## Upgrade duration (target build time); 0.0 when there is no upgrade.
## Flat passive gold income per second authored on [param building_id] (0.0 for
## unknown buildings or structures without income).
func get_building_income_gold_per_second(building_id: StringName) -> float:
	return _world3_query.get_building_income_gold_per_second(building_id)


## Flat passive food income per second authored on [param building_id] (0.0 for
## unknown buildings or structures without food income).
func get_building_income_food_per_second(building_id: StringName) -> float:
	return _world3_query.get_building_income_food_per_second(building_id)


## Unit ids [param building_entity_id]'s owner may currently train there,
## filtered by the owner's unlocked age content (definition order).
func get_units_for_building(building_entity_id: int) -> Array[StringName]:
	return _world3_query.get_units_for_building(building_entity_id)


func get_upgrade_time(building_entity_id: int, target_id: StringName = &"") -> float:
	return _world3_query.get_upgrade_time(building_entity_id, target_id)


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
	return _world3_economy.get_player_resources(player_id)


## Extended 6-key wallet view (wood, stone, gold, food, iron, mana).
## get_player_resources keeps its legacy 4-key shape for existing callers/tests.
func get_player_extended_resources(player_id: int) -> Dictionary:
	return _world3_economy.get_player_extended_resources(player_id)


func get_player_iron(player_id: int) -> int:
	return _world3_economy.get_player_iron(player_id)


func get_player_mana(player_id: int) -> int:
	return _world3_economy.get_player_mana(player_id)


## 6-layer economy snapshot: resources (6 kinds), population (used/cap) and
## effective conditional income (all rates include passive conditions, Field
## aura scaling and the owner's active multiplier chain).
func get_economy_layers(player_id: int) -> Dictionary:
	return _world3_economy.get_economy_layers(player_id)


## Effective base building rate after passive condition and Field-aura scaling,
## before nation/trader/relic player multipliers. 0.0 when inactive or invalid.
func get_building_effective_food_income(building: BuildingEntity) -> float:
	return _world3_economy.get_building_effective_food_income(building)


## Effective base building gold rate after the trade-network condition, before
## player multipliers. 0.0 when inactive or invalid.
func get_building_effective_gold_income(building: BuildingEntity) -> float:
	return _world3_economy.get_building_effective_gold_income(building)


## Number of own completed living Fields inside [param building]'s Field aura
## (0 when not built/alive or when the building has no Field-aura income).
func get_farm_field_count(building: BuildingEntity) -> int:
	return _world3_economy.get_farm_field_count(building)


func _get_effective_building_income(building: BuildingEntity, resource_kind: StringName) -> float:
	return _world3_economy._get_effective_building_income(building, resource_kind)


## Full conditional passive-income breakdown for [param player_id]:
## {player_id, rows, food_per_second, gold_per_second, trade_gold_per_second,
##  mana_per_second, site_*_per_second, gold_income_multiplier,
##  food_income_multiplier, active_source_count, inactive_source_count}.
## Totals equal the matching get_player_*_income_per_second() getters; rows are
## deterministically sorted by PassiveIncomeRules. Returns the shared cached
## snapshot: callers must treat it as read-only.
func get_passive_income_breakdown(player_id: int) -> Dictionary:
	return _world3_economy.get_passive_income_breakdown(player_id)


## Shared cached breakdown for hot tick/query paths. The returned dictionary
## must be treated as read-only; every relevant entity/economy/territory
## change bumps [_passive_income_version] so the cache rebuilds lazily.
func _get_passive_income_breakdown_cached(player_id: int) -> Dictionary:
	return _world3_economy._get_passive_income_breakdown_cached(player_id)


func _is_team_alive_for_passive_income(team_id: int) -> bool:
	return _world3_economy._is_team_alive_for_passive_income(team_id)


## Effective passive food income per second: sum of condition-active building
## food rates (Field aura included; 0 without an own Field in aura), scaled by
## the nation food income multiplier.
func get_player_food_income_per_second(player_id: int) -> float:
	return _world3_economy.get_player_food_income_per_second(player_id)


## Effective passive gold income per second from buildings: Market/Bazaar/
## Caravanserai pay only with an active trade network (own living Trader or
## Merchant Cog); scaled by the gold-income multiplier chain when active.
func get_player_gold_income_per_second(player_id: int) -> float:
	return _world3_economy.get_player_gold_income_per_second(player_id)


## Effective passive trade gold per second: Merchant Cog pays only with an own
## completed Market/Bazaar/Caravanserai trade hub; scaled by the same gold chain.
func get_player_trade_gold_per_second(player_id: int) -> float:
	return _world3_economy.get_player_trade_gold_per_second(player_id)


## Sanitized authored passive trade gold per second for a single unit definition
## (before the trade-hub condition and income multipliers).
func get_unit_trade_gold_per_second(definition: UnitDefinition) -> float:
	return _world3_economy.get_unit_trade_gold_per_second(definition)


func _get_player_gold_income_multiplier(player_id: int) -> float:
	return _world3_economy._get_player_gold_income_multiplier(player_id)


func get_population(player_id: int) -> Dictionary:
	return _world3_economy.get_population(player_id)


# --- Age and technology getters ---------------------------------------------

func get_age_service() -> AgeService:
	return _world3_nation_tech.get_age_service()


func get_technology_service() -> TechnologyService:
	return _world3_nation_tech.get_technology_service()


func get_technology_definition(tech_id: StringName) -> TechnologyDefinition:
	return _world3_nation_tech.get_technology_definition(tech_id)


## All authored technology ids in deterministic registry order.
func get_technology_ids() -> Array[StringName]:
	return _world3_nation_tech.get_technology_ids()


## Technologies hosted by [param building_id], sorted by unlocking age order,
## then tier, then id. Unknown/empty building ids yield an empty list.
func get_technologies_for_building(building_id: StringName) -> Array[StringName]:
	return _world3_nation_tech.get_technologies_for_building(building_id)


## Host building id of a known technology, or &"" when unknown/unhosted.
func get_technology_host_building_id(tech_id: StringName) -> StringName:
	return _world3_nation_tech.get_technology_host_building_id(tech_id)


## Combined effects for [param player_id]: researched technologies multiplied
## with the current age's perks (all 10 canonical keys present).
func get_effects(player_id: int) -> Dictionary:
	return _world3_nation_tech.get_effects(player_id)


func get_researched_technologies(player_id: int) -> Array[StringName]:
	return _world3_nation_tech.get_researched_technologies(player_id)


func get_active_research(player_id: int) -> StringName:
	return _world3_nation_tech.get_active_research(player_id)


## Active research progress in [0.0, 1.0]; 0.0 when idle.
func get_research_progress(player_id: int) -> float:
	return _world3_nation_tech.get_research_progress(player_id)


## Seconds remaining on the active research; 0.0 when idle.
func get_research_remaining(player_id: int) -> float:
	return _world3_nation_tech.get_research_remaining(player_id)


## Technologies whose prerequisites/building are satisfied and whose age is
## unlocked, excluding already researched ones (sorted). Affordability is
## intentionally not considered; use [method can_research] for the full gate.
func get_available_research_ids(player_id: int) -> Array[StringName]:
	return _world3_nation_tech.get_available_research_ids(player_id)


func get_current_age(player_id: int) -> StringName:
	return _world3_nation_tech.get_current_age(player_id)


func get_current_age_definition(player_id: int) -> AgeDefinition:
	return _world3_nation_tech.get_current_age_definition(player_id)


func get_next_age_definition(player_id: int) -> AgeDefinition:
	return _world3_nation_tech.get_next_age_definition(player_id)


## Host building id required to advance to [param player_id]'s next age, or &""
## at max age / when no next age exists.
func get_age_host_building_id(player_id: int) -> StringName:
	return _world3_nation_tech.get_age_host_building_id(player_id)


func is_advancing_age(player_id: int) -> bool:
	return _world3_nation_tech.is_advancing_age(player_id)


func get_age_advance_progress(player_id: int) -> float:
	return _world3_nation_tech.get_age_advance_progress(player_id)


func get_age_advance_remaining(player_id: int) -> float:
	return _world3_nation_tech.get_age_advance_remaining(player_id)


## Cost of advancing to the next age; zeros when already at the final age.
func get_age_advance_cost(player_id: int) -> Dictionary:
	return _world3_nation_tech.get_age_advance_cost(player_id)


## Active age perks only (not combined with technologies; see [method get_effects]).
func get_age_perk_effects(player_id: int) -> Dictionary:
	return _world3_nation_tech.get_age_perk_effects(player_id)


func get_age_population_bonus(player_id: int) -> int:
	return _world3_nation_tech.get_age_population_bonus(player_id)


## Cumulative unlocked unit ids up to the player's current age.
func get_unlocked_unit_ids(player_id: int) -> Array[StringName]:
	return _world3_nation_tech.get_unlocked_unit_ids(player_id)


## Cumulative unlocked building ids up to the player's current age.
func get_unlocked_building_ids(player_id: int) -> Array[StringName]:
	return _world3_nation_tech.get_unlocked_building_ids(player_id)


## Cumulative unlocked technology ids up to the player's current age.
func get_unlocked_technology_ids(player_id: int) -> Array[StringName]:
	return _world3_nation_tech.get_unlocked_technology_ids(player_id)


func is_unit_unlocked(player_id: int, unit_id: StringName) -> bool:
	return _world3_nation_tech.is_unit_unlocked(player_id, unit_id)


func is_building_unlocked(player_id: int, building_id: StringName) -> bool:
	return _world3_nation_tech.is_building_unlocked(player_id, building_id)


func is_technology_unlocked(player_id: int, tech_id: StringName) -> bool:
	return _world3_nation_tech.is_technology_unlocked(player_id, tech_id)


## Age whose unlock list contains [param item_id], or null (for "Requires X").
func get_unlocking_age_definition(item_id: StringName) -> AgeDefinition:
	return _world3_nation_tech.get_unlocking_age_definition(item_id)


func _unlocked_list(player_id: int, key: String) -> Array[StringName]:
	return _world3_nation_tech._unlocked_list(player_id, key)


func _is_unlocked_item(player_id: int, item_id: StringName, key: String) -> bool:
	return _world3_nation_tech._is_unlocked_item(player_id, item_id, key)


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


## True after the player's last Town Center was destroyed (natural collapse).
func is_player_exposed(player_id: int) -> bool:
	return _exposed_players.has(player_id)


## Pure-combat (territory disabled) closure: 13:00+ reveals all buildings.
func is_pure_combat_reveal_active() -> bool:
	return PureCombatRevealRules.is_active(
		_territory_service.is_enabled(), _match_elapsed_seconds
	)


func is_match_started() -> bool:
	return _match_started


# --- Player intents ---------------------------------------------------------

func _is_match_live() -> bool:
	return _match_started and not _match_over


## Server-authoritative surrender intent. Accepts only an active, non-eliminated
## player in a live match; duplicate/ended/invalid requests return false.
## Only the resigning player is eliminated (team-continue in 2v2; FFA continues
## while other players remain). Their remaining entities are removed and the
## match ends with reason `resign` only when a single living team remains.
func request_resign(player_id: int) -> bool:
	return _world3_match.request_resign(player_id)


## Deterministic opposing winner helper retained for legacy callers/tests;
## the live resign path eliminates only the resigner and checks last-team
## standing through [method World3MatchService.request_resign].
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
	formation: StringName = &"", queued: bool = false,
	max_route_expansions: int = 0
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
	var units: Array[SkirmishUnitEntity] = []
	if entity_ids.size() == 1:
		var single_unit: SkirmishUnitEntity = _entities.get(entity_ids[0]) as SkirmishUnitEntity
		if (
			single_unit == null or not is_instance_valid(single_unit)
			or not single_unit.is_alive() or single_unit.owner_player_id != player_id
		):
			return false
		units.append(single_unit)
	else:
		units = _collect_owned_units(player_id, entity_ids)
	if units.is_empty():
		return false
	var has_land: bool = false
	var has_naval: bool = false
	for unit: SkirmishUnitEntity in units:
		if unit.definition != null and unit.definition.is_naval():
			has_naval = true
		else:
			has_land = true
	var destination_is_water: bool = false
	if has_naval:
		destination_is_water = is_naval_water_position(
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
	var chosen_formation: StringName
	if units.size() == 1 and formation == &"":
		chosen_formation = _unit_formation_for(units[0])
	else:
		chosen_formation = _resolve_order_formation(player_id, formation, units)
	if chosen_formation == &"":
		return false
	var no_path_warned: bool = false
	if units.size() == 1:
		# Single-unit formation slot is always the destination itself (zero
		# local offset), so skip group centroid/slot planning.
		var only_unit: SkirmishUnitEntity = units[0]
		_clear_command_layer(only_unit.entity_id)
		if _order_group_move_unit(
			only_unit, destination, destination, max_route_expansions
		):
			no_path_warned = true
	else:
		var slots: Dictionary = _plan_group_slots(units, destination, chosen_formation)
		for unit: SkirmishUnitEntity in units:
			_clear_command_layer(unit.entity_id)
			var target: Vector3 = slots.get(unit.entity_id, destination) as Vector3
			if _order_group_move_unit(
				unit, target, destination, max_route_expansions
			) and not no_path_warned:
				no_path_warned = true
	if no_path_warned:
		_emit_feedback(player_id, "No path to destination.", true)
	return true


## Shared per-unit move dispatch for group orders (slots + naval fallback).
## Returns true when no complete path exists (warning flag for the caller).
func _order_group_move_unit(
	unit: SkirmishUnitEntity, target: Vector3, destination: Vector3,
	max_route_expansions: int = 0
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
		return _order_unit_move_with_route(
			unit, target, &"naval", max_route_expansions
		)
	return _order_unit_move_with_route(
		unit, target, &"land", max_route_expansions
	)


## Resolves [param target_world] to a reachable point, plans a deterministic
## route for [param unit] and writes both move target and via waypoints.
## Returns true when no complete path exists (partial route to nearest cell).
func _order_unit_move_with_route(
	unit: SkirmishUnitEntity, target_world: Vector3, domain: StringName,
	max_route_expansions: int = 0
) -> bool:
	var radius: float = UNIT_BODY_RADIUS
	var from2 := Vector2(unit.position.x, unit.position.z)
	var clamped: Vector3 = _clamp_to_bounds(target_world, MOVE_BOUNDS_INSET)
	var desired2 := Vector2(clamped.x, clamped.z)
	var resolved: Vector3 = resolve_reachable_destination(from2, desired2, radius, domain)
	var goal2 := Vector2(resolved.x, resolved.z)
	var route: Dictionary = _navigation.find_move_route_cached(
		from2, goal2, radius, domain, max_route_expansions
	)
	var no_path: bool = bool(route.get("no_path", false))
	# Budget-capped partial routes keep the resolved destination as move target
	# so the unit walks the planned prefix and continues/replans toward the
	# real goal instead of stopping at the frontier cell.
	var final_target: Vector3 = (
		resolved if max_route_expansions > 0
		else _route_target_vector(route, resolved)
	)
	final_target.y = (
		get_naval_water_y_at(final_target.x, final_target.z) if domain == &"naval"
		else get_land_ground_y(final_target.x, final_target.z)
	)
	unit.order_move(final_target)
	var raw_waypoints: Variant = route.get("waypoints", null)
	if raw_waypoints is Array and not (raw_waypoints as Array).is_empty():
		var typed: Array[Vector3] = []
		for point: Variant in (raw_waypoints as Array):
			typed.append(point as Vector3)
		unit.set_move_via(typed)
	return no_path and max_route_expansions <= 0


## Bumps the dynamic route-blocker version and clears cached land paths.
func _invalidate_routes() -> void:
	_building_layout_revision += 1
	_navigation.invalidate_routes()


## Removal-only route topology change: keeps cached detour paths warm.
func _invalidate_routes_preserve_cache() -> void:
	_building_layout_revision += 1
	_navigation.invalidate_routes_preserve_cache()


## Localized blocking change: evicts only routes crossing the dirty rect.
func _invalidate_routes_in_rect(rect: Rect2) -> void:
	_building_layout_revision += 1
	_navigation.invalidate_routes_in_rect(rect)


## Builds static terrain masks and the initial dynamic blocker grid at match
## start so the first AI/order route never pays grid construction in a tick.
func _prewarm_route_blockers() -> void:
	_navigation.prewarm_route_blockers()


## Plans a route for one body radius and movement domain. Never mutates state.
## Returns RoutePlanner.find_path()'s dictionary: {ok, no_path, adjusted,
## target: Vector3, waypoints: Array[Vector3]}.
func _find_unit_route(
	from: Vector2, to: Vector2, radius: float = UNIT_BODY_RADIUS, domain: StringName = &"land"
) -> Dictionary:
	return _navigation.find_unit_route(from, to, radius, domain)


## Legacy dry-land route helper (worker service + carry orders): returns the
## planned waypoints from [param from] to [param to], empty when the straight
## line is clear. Routes around every land blocker (water, walls, buildings,
## natural obstacles, mountains). Cached per blocker version and endpoints.
func plan_land_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _navigation.plan_land_route(from, to)


## Naval route helper (fishing boats and ship worker legs): returns the planned
## water waypoints from [param from] to [param to], empty when the straight
## line is clear. Routes around islands and pond banks with the same grid
## planner as land units; never crosses land or dry river beds.
func plan_naval_route(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _navigation.plan_naval_route(from, to)


## True when a ship can reach [param to] from [param from] on navigable water
## (connected lake/pond/ocean); used to reject orders to fish shoals in a
## different pond before a boat gets stranded on a bank.
func can_naval_reach(from: Vector2, to: Vector2) -> bool:
	return _navigation.can_naval_reach(from, to)


## True when land units can walk between both points; only island maps can
## separate them (bridges count as land).
func can_land_reach(from: Vector2, to: Vector2) -> bool:
	return _navigation.can_land_reach(from, to)


## Legacy wrapper kept for internal callers.
func _ford_via_points(from: Vector2, to: Vector2) -> Array[Vector3]:
	return _navigation.plan_land_route(from, to)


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
	return _world3_command.get_unit_formation(unit_id)


## Read-only copy of the live [FormationRules] modifiers for [param unit_id],
## normalized through the unit's current formation preference.
func get_unit_formation_effects(unit_id: int) -> Dictionary:
	return _world3_command.get_unit_formation_effects(unit_id)


## Group formation used when an order does not name one (majority of units,
## ties -> lowest selected id's formation).
func get_formation_for_units(unit_ids: Array[int]) -> StringName:
	return _world3_command.get_formation_for_units(unit_ids)


## Sets the per-unit formation preference used by subsequent group orders.
func set_formation_preference(player_id: int, unit_ids: Array[int], formation: StringName) -> bool:
	return _world3_command.set_formation_preference(player_id, unit_ids, formation)


## Pending (Shift-queued) orders of [param unit_id], execution order.
func get_order_queue(unit_id: int) -> Array[Dictionary]:
	return _world3_command.get_order_queue(unit_id)


## All non-empty pending queues of [param player_id]: `{unit_id: [orders]}`.
func get_order_queues(player_id: int) -> Dictionary:
	return _world3_command.get_order_queues(player_id)


## Active command-layer order of [param unit_id] ({type, destination, ...} or {}).
func get_active_command_order(unit_id: int) -> Dictionary:
	return _world3_command.get_active_command_order(unit_id)


func get_under_attack_alert_cooldown_seconds() -> float:
	return _world3_command.get_under_attack_alert_cooldown_seconds()


## Server-authoritative attack-move (R): advance toward [param destination] in
## formation, engaging visible hostiles inside each unit's vision along the way.
func request_attack_move(
	player_id: int, unit_ids: Array[int], destination: Vector3,
	formation: StringName = &"", queued: bool = false
) -> bool:
	return _world3_command.request_attack_move(player_id, unit_ids, destination, formation, queued)


## Server-authoritative patrol (P): alternate between the unit's start point and
## [param target_point] in formation, engaging hostiles encountered on the way.
func request_patrol(
	player_id: int, unit_ids: Array[int], target_point: Vector3,
	formation: StringName = &"", queued: bool = false
) -> bool:
	return _world3_command.request_patrol(player_id, unit_ids, target_point, formation, queued)


## Generic queue submission (HUD/network): order is one canonical order dict
## (move/attack/attack_move/patrol). shift_append=true appends behind pending
## orders; false replaces the queue and starts immediately.
func request_queue_order(
	player_id: int, unit_ids: Array[int], order: Dictionary, shift_append: bool = true
) -> bool:
	return _world3_command.request_queue_order(player_id, unit_ids, order, shift_append)


## Cancels one pending queued order per selected unit (index -1 = newest).
func cancel_queued_order(player_id: int, unit_ids: Array[int], index: int = -1) -> bool:
	return _world3_command.cancel_queued_order(player_id, unit_ids, index)


## Clears pending queued orders (current active order keeps running).
func clear_order_queue(player_id: int, unit_ids: Array[int]) -> bool:
	return _world3_command.clear_order_queue(player_id, unit_ids)


## True when hostile damage qualifies for a new alert (per player + 10 m cell
## cooldown). Exposed for deterministic tests without emitting signals.
func _maybe_emit_under_attack_alert(
	player_id: int, entity_id: int, position: Vector3, severity: StringName
) -> void:
	_world3_command._maybe_emit_under_attack_alert(player_id, entity_id, position, severity)


func _queue_for(unit_id: int) -> OrderQueue:
	return _world3_command._queue_for(unit_id)


## Drops active command-layer state and pending queue for [param unit_id].
func _clear_command_layer(unit_id: int) -> void:
	_world3_command._clear_command_layer(unit_id)


func _clear_command_state(unit_id: int) -> void:
	_world3_command._clear_command_state(unit_id)


func _resolve_order_formation(
	player_id: int, formation: StringName, units: Array[SkirmishUnitEntity]
) -> StringName:
	return _world3_command._resolve_order_formation(player_id, formation, units)


func _unit_facing(unit: SkirmishUnitEntity) -> Vector3:
	return _world3_command._unit_facing(unit)


## Deterministic world slots around [param destination], facing travel direction
## from the group's centroid (falls back to the first unit's facing at zero
## distance or for a single unit).
func _plan_group_slots(
	units: Array[SkirmishUnitEntity], destination: Vector3, formation: StringName
) -> Dictionary:
	return _world3_command._plan_group_slots(units, destination, formation)


## Canonicalizes one world-valid command order (supported queue types only).
func _normalize_world_order(player_id: int, raw: Dictionary) -> Dictionary:
	return _world3_command._normalize_world_order(player_id, raw)


func _submit_queued_order(player_id: int, entity_ids: Array[int], raw: Dictionary) -> bool:
	return _world3_command._submit_queued_order(player_id, entity_ids, raw)


func _is_unit_ready_for_next_order(unit: SkirmishUnitEntity) -> bool:
	return _world3_command._is_unit_ready_for_next_order(unit)


func _advance_order_queue(unit: SkirmishUnitEntity) -> bool:
	return _world3_command._advance_order_queue(unit)


## Executes one canonical order entry for a single unit. Returns true when the
## unit started executing it; false for stale/invalid entries (caller pops next).
func _execute_order_entry(unit: SkirmishUnitEntity, entry: Dictionary) -> bool:
	return _world3_command._execute_order_entry(unit, entry)


func _command_acquisition_radius(unit: SkirmishUnitEntity) -> float:
	return _world3_command._command_acquisition_radius(unit)


func _start_attack_move(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3,
	formation: StringName
) -> void:
	_world3_command._start_attack_move(unit, destination, raw_destination, formation)


func _start_patrol(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3,
	formation: StringName, return_facing: Vector3 = Vector3.ZERO
) -> void:
	_world3_command._start_patrol(unit, destination, raw_destination, formation, return_facing)


func _issue_command_move(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3
) -> bool:
	return _world3_command._issue_command_move(unit, destination, raw_destination)


func _execute_next_queued_order(unit: SkirmishUnitEntity) -> bool:
	return _world3_command._execute_next_queued_order(unit)


func _advance_idle_order_queues(units: Array[SkirmishUnitEntity]) -> void:
	_world3_command._advance_idle_order_queues(units)


## Builds visible hostile candidates for attack-move/patrol acquisition. Cached
## per owner and siege capability for the current tick.
func _command_candidates_for(unit: SkirmishUnitEntity, cache: Dictionary) -> Array[Dictionary]:
	return _world3_command._command_candidates_for(unit, cache)


func _tick_command_orders(units: Array[SkirmishUnitEntity]) -> void:
	_world3_command._tick_command_orders(units)


func _tick_command_order_unit(unit: SkirmishUnitEntity, candidates_by_owner: Dictionary) -> void:
	_world3_command._tick_command_order_unit(unit, candidates_by_owner)


func _finish_command_order(unit: SkirmishUnitEntity, _order_type: StringName) -> void:
	_world3_command._finish_command_order(unit, _order_type)


func request_gather(player_id: int, worker_ids: Array[int], node_entity_id: int) -> bool:
	return _world3_worker_orders.request_gather(player_id, worker_ids, node_entity_id)


## True when another living Worker is already assigned to chop [param node_entity_id].
func is_tree_work_occupied(node_entity_id: int, excluding_worker_id: int = 0) -> bool:
	return _world3_worker_orders.is_tree_work_occupied(node_entity_id, excluding_worker_id)


func _tree_worker_occupant_id(node_entity_id: int, ignored_ids: Array[int]) -> int:
	return _world3_worker_orders._tree_worker_occupant_id(node_entity_id, ignored_ids)


## Validates whether [param player_id] may plant a sapling at [param position].
## Returns `{ok, reason, message, cost, variant, position}` (never mutates).
## [param ignored_worker_id] lets a Worker arriving at the spot ignore its own
## body in the clearance check (other units/buildings still block).
func can_plant_sapling(player_id: int, position: Vector3, ignored_worker_id: int = 0) -> Dictionary:
	return _world3_worker_orders.can_plant_sapling(player_id, position, ignored_worker_id)


## Sends the nearest selected own land Worker to walk to [param position] and
## plant a sapling there. No food is spent and no entity spawns until the
## Worker arrives ([method complete_sapling_planting]). The planted sapling and
## its mature tree stay neutral (owner 0) like map trees; the planter id is
## tracked separately for the per-player sapling cap and feedback.
func request_plant_sapling(player_id: int, position: Vector3, worker_ids: Array[int] = []) -> Dictionary:
	return _world3_worker_orders.request_plant_sapling(player_id, position, worker_ids)


## Completes a Worker's pending planting order once it reaches [param position].
## Re-validates ground/spacing/cap/cost on arrival (ignoring the planting Worker
## itself), spends food atomically and spawns a neutral sapling tracked to the
## Worker owner for the per-player cap and maturity feedback.
func complete_sapling_planting(unit: SkirmishUnitEntity, position: Vector3) -> Dictionary:
	return _world3_worker_orders.complete_sapling_planting(unit, position)


func request_assign_build(player_id: int, worker_ids: Array[int], building_entity_id: int) -> bool:
	return _world3_worker_orders.request_assign_build(player_id, worker_ids, building_entity_id)


## Sends own Workers to tend a completed, ready Field. Rejects unconstructed,
## non-field, enemy, renewing or exhausted fields with player feedback.
func request_work_field(player_id: int, worker_ids: Array[int], building_entity_id: int) -> bool:
	return _world3_worker_orders.request_work_field(player_id, worker_ids, building_entity_id)


## Field state snapshot plus entity_id/player_id, or empty for non-field ids.
func get_field_state(building_entity_id: int) -> Dictionary:
	return _world3_economy.get_field_state(building_entity_id)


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
	return _world3_worker_orders.request_set_rally_point(player_id, building_ids, position)


## True when [param building_id] currently has a stored rally point.
func has_rally_point(building_id: int) -> bool:
	return _world3_worker_orders.has_rally_point(building_id)


## Stored rally point for [param building_id], or Vector3.INF when unset.
func get_rally_point(building_id: int) -> Vector3:
	return _world3_worker_orders.get_rally_point(building_id)


## Removes the stored rally point of one building (no-op when unset).
func clear_rally_point(building_id: int) -> void:
	_world3_worker_orders.clear_rally_point(building_id)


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
	return _world3_worker_orders.request_deliver_resources(player_id, worker_ids, building_id)


## Shared `{ok, reason, message}` shape for the request_*_ point/delivery APIs.
static func _request_result(ok: bool, reason: StringName, message: String) -> Dictionary:
	return {"ok": ok, "reason": reason, "message": message}


## True when every unit trained by [param definition] is naval (Dock/Shipyard).
func _is_naval_producer(definition: BuildingDefinition) -> bool:
	return _world3_worker_orders._is_naval_producer(definition)


func _resource_kind_label(kind: StringName) -> String:
	return _world3_worker_orders._resource_kind_label(kind)


## Sends a freshly produced unit to its building's stored rally point using the
## same domain rules as request_move (ships stay on navigable water, land units
## route over fords). Returns true when a move order was issued.
func _apply_rally_point_to_unit(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	return _world3_worker_orders._apply_rally_point_to_unit(unit, building)


## True while [param obb]'s axis-aligned bounds sit fully inside the world bounds.
func _circle_overlaps_building(building: BuildingEntity, xz: Vector2, radius: float, clearance: float = 0.0) -> bool:
	return _placement_service.circle_overlaps_building(building, xz, radius, clearance)


## Side-effect-free placement validation. Every building keeps the exact
## position and full normalized yaw (no tile grid); walls, gates and defensive
## towers snap flush to nearby fortifications. Returns {ok, reason,
## missing_prerequisites, position, yaw}; [code]position[/code]/[code]yaw[/code]
## are the authoritative values.
func can_place_building(
	player_id: int,
	building_id: StringName,
	position: Vector3,
	include_cost: bool = true,
	yaw: float = 0.0,
	skip_capability_check: bool = false,
	wall_snap_descriptors: Array = []
) -> Dictionary:
	return _placement_service.can_place_building(
		player_id, building_id, position, include_cost, yaw,
		skip_capability_check, wall_snap_descriptors
	)


## Descriptors of every alive wall/gate/defensive tower (any owner; construction
## sites included, bridges/ditches/ordinary buildings excluded) for
## WallLinePlanner.find_wall_snap / local-network snapping mirrors.
func get_wall_snap_descriptors(exclude_building_id: int = 0) -> Array[Dictionary]:
	return _placement_service.collect_wall_snap_descriptors(exclude_building_id)


## Pure authoritative wall/tower snap query for a building definition id. When
## [param wall_descriptors] is empty the world's alive walls/gates/towers are used.
func find_wall_snap(
	building_id: StringName,
	position: Vector3,
	yaw: float = 0.0,
	wall_descriptors: Array = []
) -> Dictionary:
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return {
			"snapped": false, "position": position,
			"yaw": WallLinePlanner.normalize_free_yaw(yaw)
		}
	return _placement_service.find_wall_snap_for_definition(
		definition, position, yaw, wall_descriptors
	)


func request_build(
	player_id: int,
	worker_ids: Array[int],
	building_id: StringName,
	position: Vector3,
	yaw: float = 0.0
) -> Dictionary:
	return _world3_build_production.request_build(player_id, worker_ids, building_id, position, yaw)

## Per-segment wall yaws for a free-angle wall line batch: explicit [param yaws]
## entries keep their full normalized rotation.y; otherwise each segment follows
## the line direction (previous -> current when available, else current -> next).
func _resolve_wall_line_yaws(
	definition: BuildingDefinition, positions: Array[Vector3], yaws: Array
) -> Array[float]:
	return _world3_build_production._resolve_wall_line_yaws(definition, positions, yaws)


## Places a line of free-angle wall construction sites at their exact requested
## positions/yaws (no tile snap or cell-adjacency requirement). Each segment is
## validated/paid in order; failing segments are skipped while valid ones build
## and resource exhaustion stops the tail. Selected workers start on the first
## sites and keep building their share via _wall_chain_queues as each segment
## completes. Returns {"ok", "reason", "placed", "placed_count", "skipped",
## "spent"}.
func request_build_wall_line(
	player_id: int,
	worker_ids: Array[int],
	building_id: StringName,
	positions: Array[Vector3],
	yaws: Array = []
) -> Dictionary:
	return _world3_build_production.request_build_wall_line(player_id, worker_ids, building_id, positions, yaws)


func _accumulate_spent_cost(spent: Dictionary, cost: Dictionary) -> void:
	_world3_build_production._accumulate_spent_cost(spent, cost)


func _collect_builders_of(building_entity_id: int) -> Array[SkirmishUnitEntity]:
	return _world3_build_production._collect_builders_of(building_entity_id)


## Moves each worker whose wall finished on to the next pending site of its
## chained line (pruning sites that were destroyed or already completed).
func _continue_wall_chains(workers: Array[SkirmishUnitEntity], completed_id: int) -> void:
	_world3_build_production._continue_wall_chains(workers, completed_id)


## True for building definitions whose completed footprint is a solid land
## obstacle: ordinary land buildings plus walls/gates. Dock/Shipyard
## (requires_water) and Fields never block land units.
func _definition_blocks_land_units(definition: BuildingDefinition) -> bool:
	return _world3_build_production._definition_blocks_land_units(definition)


## True when [param building] is currently a solid land obstacle: alive,
## non-water/non-field; fresh construction sites block immediately, and for
## completed walls/gates neither open nor breached. Completed bridges are
## walkable decks (not land obstacles).
func _building_blocks_land_units(building: BuildingEntity) -> bool:
	return _world3_build_production._building_blocks_land_units(building)


## Pushes land units standing inside a newly completed solid building (wall,
## gate, house, barracks, ...) to the nearest free edge so completion never
## traps builders or nearby units. Deterministic; avoids adjacent footprints.
func _push_units_out_of_completed_wall(wall: BuildingEntity) -> void:
	_world3_build_production._push_units_out_of_completed_wall(wall)


## Ordinary completed land buildings currently blocking movement (no walls).
func _collect_solid_blockers() -> Array[BuildingEntity]:
	return _world3_build_production._collect_solid_blockers()


func _push_overlapping_units_out(blockers: Array[BuildingEntity]) -> void:
	_world3_build_production._push_overlapping_units_out(blockers)


## Server-authority safety net run once per simulation tick: any land unit
## whose body overlaps a solid building footprint is moved to the nearest free
## footprint edge (never naval units, never teleports across the map).
func _resolve_units_inside_solid_buildings() -> void:
	_world3_build_production._resolve_units_inside_solid_buildings()


## Pushes [param unit] out of any solid building it overlaps. Returns true when
## its XZ position changed. Uses the closest exit that is itself clear of every
## other solid footprint and inside the playable bounds, so adjacent walls or
## dense bases cannot ping-pong a unit between neighbours.
func _push_unit_out_of_solid_buildings(
	unit: SkirmishUnitEntity, blockers: Array[BuildingEntity],
	obbs: Array = [], obb_bounds: Array = []
) -> bool:
	return _world3_build_production._push_unit_out_of_solid_buildings(unit, blockers, obbs, obb_bounds)


func _nearest_free_building_exit(
	point: Vector2, primary: BuildingEntity, blockers: Array[BuildingEntity], margin: float
) -> Vector2:
	return _world3_build_production._nearest_free_building_exit(point, primary, blockers, margin)

## Feedback text shown when a non-siege attacker is ordered onto a stone+ wall/gate.
const SIEGE_REQUIRED_MESSAGE: String = "Siege weapons are required to attack stone fortifications."


## True when [param attacker_def] may damage [param target]: stone+ walls and
## gates authored with [member BuildingDefinition.siege_only_attack] only accept
## siege-capable attackers (role siege or ram/bombard/artillery/sunder tags).
func _attack_blocked_by_siege_requirement(attacker_def: Variant, target: Node3D) -> bool:
	return _world3_build_production._attack_blocked_by_siege_requirement(attacker_def, target)


## Side-effect-free validation shared by every player attack order. Returns
## {ok, reason, message, unit_ids, skipped}: [code]reason[/code] is &"needs_siege"
## when none of the selected units can hurt a siege-only wall/gate, and
## [code]unit_ids[/code] holds the units that may legally receive the order
## (non-siege units are filtered out of a mixed selection).
func can_attack_target(player_id: int, unit_ids: Array[int], target_entity_id: int) -> Dictionary:
	return _world3_build_production.can_attack_target(player_id, unit_ids, target_entity_id)


func request_attack(
	player_id: int, unit_ids: Array[int], target_entity_id: int, queued: bool = false
) -> bool:
	return _world3_build_production.request_attack(player_id, unit_ids, target_entity_id, queued)

func request_train(player_id: int, building_entity_id: int, unit_id: StringName) -> Dictionary:
	return _world3_build_production.request_train(player_id, building_entity_id, unit_id)


## Side-effect-free validation for a Worker -> worker-type drill conversion,
## using the exact same order and reasons as [method request_drill_worker].
func can_drill_worker(
	player_id: int,
	worker_entity_id: int,
	building_entity_id: int,
	unit_id: StringName
) -> Dictionary:
	return _world3_build_production.can_drill_worker(player_id, worker_entity_id, building_entity_id, unit_id)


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
	return _world3_build_production.request_drill_worker(player_id, worker_entity_id, building_entity_id, unit_id)


## Side-effect-free validation for an instant, one-time Worker specialization.
## Order: match live, owner/worker entity, worker role, known spec, not already
## specialized, optional cost affordability.
func can_specialize_worker(
	player_id: int, worker_entity_id: int, specialization_id: StringName
) -> Dictionary:
	return _world3_build_production.can_specialize_worker(player_id, worker_entity_id, specialization_id)


## Specializes an owned generic Worker in place (instant, no population change).
## Specialization persists for the Worker's lifetime and through all orders.
func request_specialize_worker(
	player_id: int, worker_entity_id: int, specialization_id: StringName
) -> Dictionary:
	return _world3_build_production.request_specialize_worker(player_id, worker_entity_id, specialization_id)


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
	return _world3_build_production.can_upgrade_building_to(player_id, building_entity_id, target_id, check_affordability)


## Legacy primary-option validation (first upgrade target).
func can_upgrade_building(player_id: int, building_entity_id: int) -> Dictionary:
	return _world3_build_production.can_upgrade_building(player_id, building_entity_id)


## Ordered upgrade options for [param building_entity_id] as HUD-ready
## dictionaries: {option_id, target_id, name, display_name, cost, time,
## time_seconds, available, reason, reason_text}. [param player_id] 0 falls
## back to the building owner for read-only callers.
func get_upgrade_options(building_entity_id: int, player_id: int = 0) -> Array[Dictionary]:
	return _world3_build_production.get_upgrade_options(building_entity_id, player_id)


## Detailed wall->gate pair preview for HUD/UX (paired neighbor id, merged
## gate center/yaw, cost and rejection reason when invalid).
func get_wall_gate_upgrade_preview(
	player_id: int, building_entity_id: int, check_affordability: bool = true
) -> Dictionary:
	return _wall_gate_upgrade.get_wall_gate_upgrade_preview(
		player_id, building_entity_id, check_affordability
	)


## Gate-pair validation helper (same verdict as upgrade validation).
func can_upgrade_wall_to_gate(
	player_id: int, building_entity_id: int, check_affordability: bool = true
) -> Dictionary:
	return _wall_gate_upgrade.can_upgrade_wall_to_gate(
		player_id, building_entity_id, check_affordability
	)


## Starts an in-place upgrade to [param target_id] (empty = primary/first
## option): spends that target's cost atomically and lets the simulation tick
## the upgrade to completion (no worker needed).
func request_upgrade_building(
	player_id: int, building_entity_id: int, target_id: StringName = &""
) -> Dictionary:
	return _world3_build_production.request_upgrade_building(player_id, building_entity_id, target_id)

# --- Cancel / refund lifecycle (server-authoritative) ------------------------

## Copies positive integer cost entries into a normalized String-key snapshot.
func _cost_snapshot(cost: Dictionary) -> Dictionary:
	return _world3_lifecycle._cost_snapshot(cost)


func _construction_refund_for(building: BuildingEntity) -> Dictionary:
	return _world3_lifecycle._construction_refund_for(building)


## Exact placement cost a cancel would refund for an own construction site
## (empty when the building is missing/invalid). Read-only HUD preview.
func get_construction_refund(building_entity_id: int) -> Dictionary:
	return _world3_lifecycle.get_construction_refund(building_entity_id)


## Side-effect-free validation for canceling an unfinished construction site.
## Only the owner's alive, incomplete, non-canceled site is eligible.
func can_cancel_construction(player_id: int, building_entity_id: int) -> Dictionary:
	return _world3_lifecycle.can_cancel_construction(player_id, building_entity_id)


## Cancels an own incomplete construction site: refunds the original placement
## cost exactly once, frees builders/wall chains, clears collision/routes and
## removes the site. Subsequent calls reject because the entity is gone.
func request_cancel_construction(player_id: int, building_entity_id: int) -> Dictionary:
	return _world3_lifecycle.request_cancel_construction(player_id, building_entity_id)


## Removes a canceled construction site without death morale, victory checks or
## elimination refresh. Frees assigned builders, prunes wall chain queues and
## clears every per-building cache before removing the entity.
func _despawn_canceled_building(building: BuildingEntity) -> void:
	_world3_lifecycle._despawn_canceled_building(building)


func _prune_wall_chain_queues_for(building_entity_id: int) -> void:
	_world3_lifecycle._prune_wall_chain_queues_for(building_entity_id)


func _production_refund_for_entry(
	building: BuildingEntity, unit_id: StringName, is_drill: bool
) -> Dictionary:
	return _world3_lifecycle._production_refund_for_entry(building, unit_id, is_drill)


## Read-only HUD preview for canceling production at [param index] (-1 = last).
## Cost comes from the stored paid snapshot (falls back to current rules only
## for legacy entries enqueued without one).
func get_production_cancel_preview(building_entity_id: int, index: int = -1) -> Dictionary:
	return _world3_lifecycle.get_production_cancel_preview(building_entity_id, index)


## Side-effect-free validation for canceling one production queue entry.
func can_cancel_production(player_id: int, building_entity_id: int, index: int = -1) -> Dictionary:
	return _world3_lifecycle.can_cancel_production(player_id, building_entity_id, index)


## Cancels a paid production queue entry: refunds its stored paid cost once,
## resets progress when the front entry is canceled and advances cleanly to the
## next entry. Population is counted from live units only (queues never reserve
## population), so no cap bookkeeping changes here.
func request_cancel_production(
	player_id: int, building_entity_id: int, index: int = -1
) -> Dictionary:
	return _world3_lifecycle.request_cancel_production(player_id, building_entity_id, index)


func _upgrade_refund_for(building: BuildingEntity) -> Dictionary:
	return _world3_lifecycle._upgrade_refund_for(building)


## Read-only HUD preview for canceling an active in-place upgrade.
func get_upgrade_cancel_preview(player_id: int, building_entity_id: int) -> Dictionary:
	return _world3_lifecycle.get_upgrade_cancel_preview(player_id, building_entity_id)


## Side-effect-free validation for canceling an active in-place upgrade. Only
## the owner's alive, completed, currently-upgrading building qualifies.
func can_cancel_upgrade(player_id: int, building_entity_id: int) -> Dictionary:
	return _world3_lifecycle.can_cancel_upgrade(player_id, building_entity_id)


## Cancels an active upgrade: refunds the paid target-definition cost once,
## clears progress/target state and keeps the previous definition, stats and
## visuals (nothing was swapped yet). Completion rejects as not_upgrading.
func request_cancel_upgrade(player_id: int, building_entity_id: int) -> Dictionary:
	return _world3_lifecycle.request_cancel_upgrade(player_id, building_entity_id)


# --- Technology and age intents ---------------------------------------------

## Ids of the player's alive, constructed buildings (their definitions' ids).
func _completed_building_ids(player_id: int) -> Array[StringName]:
	return _world3_nation_tech._completed_building_ids(player_id)


## True when [param player_id] owns an alive, constructed [param building_id]
## or any primary-upgrade tier in its building family.
func _has_completed_building(player_id: int, building_id: StringName) -> bool:
	return _world3_nation_tech._has_completed_building(player_id, building_id)


## Side-effect-free research gate. Order: valid player id (not_owner), match
## live (match_over), known tech (unknown_tech), age unlock (age_locked), tree
## and single-research checks (unknown_tech, already_researched,
## missing_prerequisite, missing_building, research_in_progress), affordability
## (not_enough_resources).
func can_research(player_id: int, tech_id: StringName) -> Dictionary:
	return _world3_nation_tech.can_research(player_id, tech_id)


## Requests one technology research. Spends [method TechnologyDefinition.get_cost]
## atomically once and starts it; no worker/building busy state is involved.
func request_research(player_id: int, tech_id: StringName) -> Dictionary:
	return _world3_nation_tech.request_research(player_id, tech_id)


## Side-effect-free age advance gate. Order: valid player id (not_owner), match
## live (match_over), AgeService checks (max_age, advancing, missing_building
## from own alive constructed buildings), affordability (not_enough_resources).
func can_advance_age(player_id: int) -> Dictionary:
	return _world3_nation_tech.can_advance_age(player_id)


## Starts advancing to the next age: spends the age's advance cost atomically,
## then starts the deterministic [AgeService] timer. Only one advance per player
## at a time; no cancel or refund once started.
func request_advance_age(player_id: int) -> Dictionary:
	return _world3_nation_tech.request_advance_age(player_id)


## Convenience: reason of [method can_advance_age] (`&"ok"` when advanceable).
func get_age_advance_block_reason(player_id: int) -> StringName:
	return _world3_nation_tech.get_age_advance_block_reason(player_id)


## True when [param player_id] has reached the age required to gather [param kind]
## (Iron -> Feudal, Mana -> Castle; all other kinds always true).
func is_resource_kind_unlocked_for_player(player_id: int, kind: StringName) -> bool:
	return ResourceAgeRules.is_unlocked(self, player_id, kind)


# --- Cancel research / repair lifecycle -------------------------------------

func _research_refund_for(player_id: int, tech_id: StringName) -> Dictionary:
	return _world3_lifecycle._research_refund_for(player_id, tech_id)


## Side-effect-free validation for canceling the player's active research. Only
## the exact tech currently being researched qualifies; completed, idle and
## other-tech requests reject without mutation.
func can_cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	return _world3_lifecycle.can_cancel_research(player_id, tech_id)


## Read-only HUD preview for canceling active research.
func get_research_cancel_preview(player_id: int, tech_id: StringName) -> Dictionary:
	return _world3_lifecycle.get_research_cancel_preview(player_id, tech_id)


## Cancels the active research of [param player_id] when it matches [param
## tech_id]: stops the timer, keeps the tech unresearched/restartable, applies
## no effects and refunds the paid cost exactly once.
func request_cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	return _world3_lifecycle.request_cancel_research(player_id, tech_id)


## Active repair crew state for [param building_entity_id], pruning workers
## whose task no longer targets this building. Empty when nobody is repairing.
func _prune_repair_state(building_entity_id: int) -> Dictionary:
	return _world3_lifecycle._prune_repair_state(building_entity_id)


func _has_active_repair(building_entity_id: int) -> bool:
	return _world3_lifecycle._has_active_repair(building_entity_id)


## True while a live crew is assigned to repair [param building_entity_id].
func is_building_being_repaired(building_entity_id: int) -> bool:
	return _world3_lifecycle.is_building_being_repaired(building_entity_id)


## Remaining prepaid repair health for [param building_entity_id] (0 idle).
func get_repair_remaining_hp(building_entity_id: int) -> float:
	return _world3_lifecycle.get_repair_remaining_hp(building_entity_id)


func _stop_repair_crew_of(building_entity_id: int, emit_stop: bool) -> void:
	_world3_lifecycle._stop_repair_crew_of(building_entity_id, emit_stop)


func _detach_worker_from_repairs(
	worker_id: int, reason: StringName, except_building_entity_id: int = 0
) -> void:
	_world3_lifecycle._detach_worker_from_repairs(worker_id, reason, except_building_entity_id)


## Side-effect-free validation for repairing [param building_entity_id] as
## [param player_id]. Rejects enemy/missing, unfinished, upgrading, full-health
## and already-being-repaired buildings.
func can_repair_building(player_id: int, building_entity_id: int) -> Dictionary:
	return _world3_lifecycle.can_repair_building(player_id, building_entity_id)


## HUD/read-only repair estimate for [param building_entity_id]: health,
## up-front cost, estimated seconds for one generic worker and eligibility.
func get_repair_info(building_entity_id: int, player_id: int = 0) -> Dictionary:
	return _world3_lifecycle.get_repair_info(building_entity_id, player_id)


## Starts a repair order: validates the own constructed damaged building and
## owned land Workers, charges the up-front missing-health cost once, assigns
## every Worker to TASK_REPAIR and stores the prepaid repair ceiling.
func request_repair(
	player_id: int, worker_ids: Array[int], building_entity_id: int
) -> Dictionary:
	return _world3_lifecycle.request_repair(player_id, worker_ids, building_entity_id)


## True while [param unit] may keep repairing [param building]: still on
## TASK_REPAIR for that building, part of the active crew, building alive,
## constructed, not upgrading and still damaged.
func can_continue_repair(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	return _world3_lifecycle.can_continue_repair(unit, building)


## Applies authoritative repair work for one tick of [param unit]'s repair.
## Heals at most the prepaid remaining HP and never above max health; finishes
## and frees the crew when the prepaid work is exhausted.
func apply_repair_work(unit: SkirmishUnitEntity, building: BuildingEntity, delta: float) -> void:
	_world3_lifecycle.apply_repair_work(unit, building, delta)


func _finish_repair(building: BuildingEntity) -> void:
	_world3_lifecycle._finish_repair(building)


# --- Worker demolition of neutral bridges/ditches ---------------------------

## Side-effect-free validation for dismantling [param building_entity_id] as
## [param player_id]: alive, completed, neutral, natural bridge/ditch, live match.
func can_demolish_building(player_id: int, building_entity_id: int) -> Dictionary:
	return _world3_demolition.can_demolish_building(player_id, building_entity_id)


## HUD/read-only demolition snapshot for [param building_entity_id].
func get_demolish_info(building_entity_id: int, player_id: int = 0) -> Dictionary:
	return _world3_demolition.get_demolish_info(building_entity_id, player_id)


## Starts/joins a Worker demolition order on a completed neutral bridge/ditch.
## Validates target, own living land Workers, match state and dedupes workers
## without resetting existing progress. Returns `{ok, reason, ...}`.
func request_demolish(
	player_id: int, worker_ids: Array[int], building_entity_id: int
) -> Dictionary:
	return _world3_demolition.request_demolish(player_id, worker_ids, building_entity_id)


## True while [param unit] may keep dismantling [param building]: own land
## Worker, still on TASK_DEMOLISH for it, alive target, crew membership and
## outside-edge reach.
func can_continue_demolish(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	return _world3_demolition.can_continue_demolish(unit, building)


## Applies authoritative demolition work for one tick of [param unit].
func apply_demolish_work(unit: SkirmishUnitEntity, building: BuildingEntity, delta: float) -> void:
	_world3_demolition.apply_demolish_work(unit, building, delta)


func _finish_demolish(building: BuildingEntity) -> void:
	_world3_demolition._finish_demolish(building)


func _prune_demolition_states() -> void:
	_world3_demolition.prune_demolition_states()


func _stop_demolish_crew_of(
	building_entity_id: int, emit_stop: bool, reason: StringName = &"building_removed"
) -> void:
	_world3_demolition._stop_demolish_crew_of(building_entity_id, emit_stop, reason)


func _detach_worker_from_demolitions(
	worker_id: int, reason: StringName, except_building_entity_id: int = 0
) -> void:
	_world3_demolition._detach_worker_from_demolitions(worker_id, reason, except_building_entity_id)


func is_building_being_demolished(building_entity_id: int) -> bool:
	return _world3_demolition.is_building_being_demolished(building_entity_id)


func get_demolish_progress(building_entity_id: int) -> float:
	return _world3_demolition.get_demolish_progress(building_entity_id)


func get_demolish_workers(building_entity_id: int) -> Array[int]:
	return _world3_demolition.get_demolish_workers(building_entity_id)


func get_demolish_summary(player_id: int) -> Dictionary:
	return _world3_demolition.get_demolish_summary(player_id)


func get_demolishable_building_ids() -> Array[int]:
	return _world3_demolition.get_demolishable_building_ids()


func has_demolishable_buildings() -> bool:
	return _world3_demolition.has_demolishable_buildings()


func get_demolish_targets() -> Array[BuildingEntity]:
	return _world3_demolition.get_demolish_targets()


# --- Simulation ticks -------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _is_match_live() and delta > 0.0 and is_finite(delta):
		advance(delta)


## Advances the whole simulation deterministically by [param delta] seconds.
## Public so tests can drive gameplay without waiting real physics frames.
func advance(delta: float) -> void:
	if not _is_match_live() or delta <= 0.0 or not is_finite(delta):
		return
	if _map != null and _map.definition != _cached_map_definition:
		_refresh_map_cache()
	# Research and age timers tick first so their completion handlers refresh
	# unit/building effects before production, combat and AI run this step.
	_world_sim_time += delta
	_match_elapsed_seconds += delta
	_world3_ticks._tick_realm_collapse()
	if not _is_match_live():
		return
	_prune_demolition_states()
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
	if _world3_hero != null:
		_world3_hero.tick(delta)
	if _conversion_service != null:
		_conversion_service.advance(delta)
	if not _is_match_live():
		return
	if _ai_enabled and _is_match_live():
		if _ai_manager != null:
			_ai_manager.advance(delta)
		else:
			for ai_id: int in _sorted_ai_player_ids():
				if not _is_match_live():
					break
				var ai_controller: SkirmishAiController = _ai_controllers.get(ai_id) as SkirmishAiController
				if ai_controller != null:
					ai_controller.advance(delta)
	if _is_match_live() and _visibility.is_enabled():
		_visibility.tick_cadence()


func _tick_research(delta: float) -> void:
	_world3_ticks._tick_research(delta)


func _tick_age_advance(delta: float) -> void:
	_world3_ticks._tick_age_advance(delta)


func _tick_production(delta: float) -> void:
	_world3_ticks._tick_production(delta)


func _tick_upgrades(delta: float) -> void:
	_world3_ticks._tick_upgrades(delta)


## Accumulates fractional passive gold and food income from the condition-aware
## breakdown (already includes Field aura scaling and active player multipliers)
## and banks whole units through the inventory. Inactive sources pay nothing and
## leave accumulators untouched (no payout, no fractional drift).
func _tick_income(delta: float) -> void:
	_world3_ticks._tick_income(delta)


## Advances every constructed, alive Field: depleted fields auto-spend wood to
## start replanting as soon as the owner can afford it (silent while broke);
## renewing fields count down and refill on completion.
func _tick_fields(delta: float) -> void:
	_world3_ticks._tick_fields(delta)


## Atomically spends the field's replant wood and starts its regrow timer.
## Returns false (without spending or feedback) when not depleted/unaffordable.
func _try_start_field_renew(building: BuildingEntity, field_state: FieldState) -> bool:
	return _world3_ticks._try_start_field_renew(building, field_state)


## Accumulates passive trade gold from living owned Merchant Cogs (0.35/s each
## with an own completed Market/Bazaar/Caravanserai hub; 0 otherwise), scaled by
## the gold-income multiplier chain and banked as whole coins.
func _tick_trade_income(delta: float) -> void:
	_world3_ticks._tick_trade_income(delta)


## Banks any whole gold and food pending in [param player_id]'s fractional
## income accumulators (also replayed on resource reads).
func _flush_income(player_id: int) -> void:
	_world3_ticks._flush_income(player_id)


func _tick_units(delta: float) -> void:
	_tick_pending_embarks()
	var units: Array[SkirmishUnitEntity] = _tick_unit_buffer
	units.clear()
	units.append_array(_unit_entities)
	var has_conversion: bool = (
		_conversion_service != null and not _conversion_service._channels.is_empty()
	)
	_has_channeling_channels = has_conversion
	var morale_enabled: bool = _combat_resolver.is_morale_enabled()
	_morale_enabled_active = morale_enabled
	var has_fords: bool = _ford_points_available
	_attack_route_plans_this_tick = 0
	_worker_route_plans_this_tick = 0
	_move_replan_plans_this_tick = 0
	_wall_attack_blockers.clear()
	for building: BuildingEntity in _building_entities:
		if (
			is_instance_valid(building) and building.definition != null
			and building.definition.blocks_movement
		):
			_wall_attack_blockers.append(building)
	_unit_tick_count += 1
	_world3_worker_orders.rebuild_tick_tree_occupants(units)
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit):
			continue
		var loop_state: UnitState = unit._state
		if loop_state == null or not loop_state._is_alive:
			continue
		if unit._attack_cooldown > 0.0:
			unit._attack_cooldown = maxf(unit._attack_cooldown - delta, 0.0)
		# Channeling Priests stand still and never run move/attack/auto-acquire
		# ticks; they still count for population and other world queries.
		if has_conversion and _conversion_service.is_channeling(unit.entity_id):
			continue
		var task: StringName = unit._task
		var morale_speed: float = 1.0
		if morale_enabled:
			if _combat_resolver.is_routed(unit.entity_id):
				_tick_routed_unit(unit, delta)
				continue
			if task == SkirmishUnitEntity.TASK_IDLE:
				continue
			morale_speed = _combat_resolver.get_move_speed_multiplier(unit.entity_id)
		elif task == SkirmishUnitEntity.TASK_IDLE:
			continue
		var task_delta: float = delta * morale_speed
		if has_fords and not unit._is_naval_cached:
			var unit_pos: Vector3 = unit.position
			if (
				_ford_bounds_valid
				and unit_pos.x >= _ford_min_x and unit_pos.x <= _ford_max_x
				and unit_pos.z >= _ford_min_z and unit_pos.z <= _ford_max_z
				and _is_unit_in_ford(unit)
			):
				task_delta *= AmphibiousRules.get_ford_speed_multiplier(true)
		var is_worker: bool = unit._is_worker_cached
		if is_worker and task == SkirmishUnitEntity.TASK_CARRY:
			_tick_carry_task(unit, task_delta)
			continue
		if is_worker and (
			task == SkirmishUnitEntity.TASK_GATHER
			or task == SkirmishUnitEntity.TASK_DELIVER
			or task == SkirmishUnitEntity.TASK_BUILD
			or task == SkirmishUnitEntity.TASK_REPAIR
			or task == SkirmishUnitEntity.TASK_DEMOLISH
			or task == SkirmishUnitEntity.TASK_PLANT
		):
			_worker_service.tick_worker(unit, task_delta)
			continue
		if task == SkirmishUnitEntity.TASK_MOVE:
			_tick_move_task(unit, task_delta)
		elif task == SkirmishUnitEntity.TASK_ATTACK:
			_tick_attack_task(unit, task_delta)
	_world3_worker_orders.clear_tick_tree_occupants()
	# RTS command layer: attack-move/patrol decisions and Shift queue advance
	# run after per-unit task ticks and before auto-attack acquisition so an
	# actively ordered unit never gets hijacked by idle auto-attack.
	_tick_command_orders(units)
	_advance_idle_order_queues(units)
	# Presentation-visible body spacing: soldiers and ships never stack/overlap.
	_resolve_unit_spacing(units)
	# Server-authority safety net: no land unit may remain inside a completed
	# solid building footprint (spawns, hero input, pushes or edits). Crowded
	# matches (64+ live units) run the scan on alternating ticks to bound
	# late-game per-tick work; smaller worlds stay strict every tick.
	if (_unit_tick_count & 1) == 0 or _unit_entities.size() < 64:
		_resolve_units_inside_solid_buildings()
	# Server-authority safety net: no unit, hero, worker, ship or animal may
	# leave the playable bounds, whatever route, chase or push-out moved it.
	enforce_world_bounds(true)
	# Carried sheep mirror their carrier's final position for this tick.
	_sync_carried_livestock_nodes(units)
	if is_auto_attack_enabled():
		_tick_auto_attack(units)


## Deterministic pairwise separation for living land units and ships.
func _resolve_unit_spacing(units: Array[SkirmishUnitEntity]) -> void:
	_unit_spacing.resolve_unit_spacing(units)


## Validates running auto-attacks and acquires targets for idle combat units.
func _tick_auto_attack(units: Array[SkirmishUnitEntity]) -> void:
	_auto_attack_runtime.tick(units)


## Deterministic per-tick worker route-plan allowance (see const cap).
func _consume_worker_route_plan() -> bool:
	if _worker_route_plans_this_tick >= MAX_WORKER_ROUTE_PLANS_PER_TICK:
		return false
	_worker_route_plans_this_tick += 1
	return true


func _tick_move_task(unit: SkirmishUnitEntity, delta: float) -> void:
	var task_delta: float = _get_formation_task_delta(unit, delta)
	var via: Array[Vector3] = unit._move_via
	var has_via: bool = not via.is_empty()
	var goal: Vector3 = via[0] if has_via else unit._move_target
	var before_x: float = unit.position.x
	var before_z: float = unit.position.z
	var arrived: bool = unit.advance_towards(goal, ARRIVAL_DISTANCE, task_delta)
	_snap_unit_if_moved(unit, before_x, before_z, arrived)
	if has_via:
		if arrived:
			via.remove_at(0)
			_move_stall_time.erase(unit.entity_id)
		elif _update_move_stall(unit, goal, delta):
			return
		return
	if arrived:
		_move_stall_time.erase(unit.entity_id)
		if unit.is_carrying_sheep():
			_drop_carried_sheep(unit)
		unit.order_stop()
		return
	_update_move_stall(unit, goal, delta)


## Formation move-speed scaling for ordered military movement/chase tasks.
## Workers stay unscaled so gather/build/deliver/repair/plant timings never
## change with formation preference.
func _get_formation_task_delta(unit: SkirmishUnitEntity, delta: float) -> float:
	if unit == null or unit.is_worker():
		return delta
	return _formation_scaled_value(delta, unit._formation_move_multiplier)


## Direct per-unit formation multipliers (stored on the unit; refreshed by
## set_formation_preference and initialized from the definition's preferred
## formation at spawn so hot ticks avoid dictionary lookups).
func _formation_multipliers_for(unit: SkirmishUnitEntity) -> Vector4:
	return Vector4(
		unit._formation_move_multiplier, unit._formation_range_multiplier,
		unit._formation_damage_multiplier, unit._formation_armor_multiplier
	)


func _sanitize_formation_multiplier(value: float) -> float:
	if not is_finite(value) or value <= 0.0:
		return 1.0
	return value


func _formation_scaled_value(base_value: float, multiplier: float) -> float:
	if not is_finite(base_value) or base_value <= 0.0:
		return 0.0
	var scaled: float = base_value * multiplier
	return scaled if is_finite(scaled) else 0.0


func _normalize_formation_fast(formation: StringName) -> StringName:
	match formation:
		&"line", &"column", &"wedge", &"shield_wall", &"loose":
			return formation
	return FormationRules.DEFAULT_FORMATION


## Direct unit-object formation lookup avoiding the entity-id dictionary lookup
## of the public [method get_unit_formation] in hot per-unit ticks.
func _unit_formation_for(unit: SkirmishUnitEntity) -> StringName:
	if unit == null or not is_instance_valid(unit):
		return FormationRules.DEFAULT_FORMATION
	var raw: Variant = _unit_formations.get(unit.entity_id)
	if raw is StringName:
		return _normalize_formation_fast(raw as StringName)
	if unit.definition != null:
		return _normalize_formation_fast(unit.definition.preferred_formation)
	return FormationRules.DEFAULT_FORMATION


func _snap_unit_if_moved(
	unit: SkirmishUnitEntity, before_x: float, before_z: float, force_snap: bool = false
) -> void:
	var pos: Vector3 = unit.position
	if pos.x == before_x and pos.z == before_z:
		return
	if not force_snap:
		var anchor_x: float = unit._ground_anchor_x
		var anchor_z: float = unit._ground_anchor_z
		if is_finite(anchor_x) and is_finite(anchor_z):
			var drift_x: float = pos.x - anchor_x
			var drift_z: float = pos.z - anchor_z
			if drift_x * drift_x + drift_z * drift_z < UNIT_GROUND_SNAP_DRIFT_SQ:
				return
	_snap_unit_to_ground_at(unit, pos)


## Blocked-progress bookkeeping for TASK_MOVE: waits a short grace period,
## requests one deterministic replan, then settles the order at the blocker
## edge after a longer stall so units never spin in place forever.
func _update_move_stall(unit: SkirmishUnitEntity, goal: Vector3, delta: float) -> bool:
	if not unit._step_blocked:
		if not _move_stall_time.is_empty():
			_move_stall_time.erase(unit.entity_id)
		return false
	var pos2 := Vector2(unit.position.x, unit.position.z)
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
	if (
		stall_time >= MOVE_STALL_REPATH_SECONDS and not replanned
		and _move_replan_plans_this_tick < MAX_MOVE_REPLAN_ROUTE_PLANS_PER_TICK
	):
		_move_replan_plans_this_tick += 1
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
	var from2 := Vector2(unit.position.x, unit.position.z)
	var resolved: Vector3 = resolve_reachable_destination(
		from2, Vector2(target.x, target.z), radius, domain
	)
	var route: Dictionary = _navigation.find_unit_route(
		from2, Vector2(resolved.x, resolved.z), radius, domain,
		MAX_MOVE_REPLAN_EXPANSIONS
	)
	var final_target: Vector3 = _route_target_vector(route, resolved)
	final_target.y = (
		get_naval_water_y_at(final_target.x, final_target.z) if domain == &"naval"
		else get_land_ground_y(final_target.x, final_target.z)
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
	if _has_channeling_channels and _conversion_service.is_channeling(unit.entity_id):
		return
	if _morale_enabled_active and not _combat_resolver.can_unit_act(unit.entity_id):
		unit.order_stop()
		return
	var unit_id: int = unit.entity_id
	var unit_owner_id: int = unit.owner_player_id
	var target_id: int = unit._task_target_id
	var target: Node3D = unit._attack_target_ref
	if (
		target == null or unit._attack_target_ref_id != target_id
		or not is_instance_valid(target)
	):
		target = _entities.get(target_id) as Node3D
		unit._attack_target_ref = target
		unit._attack_target_ref_id = target_id
	var target_is_unit: bool = target is SkirmishUnitEntity
	var target_valid: bool = false
	if target_is_unit:
		var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
		if is_instance_valid(target_unit):
			var target_owner: int = target_unit.owner_player_id
			var target_state: UnitState = target_unit._state
			if (
				target_state != null and target_state._is_alive
				and target_owner > 0 and target_owner != unit_owner_id
			):
				if (
					_hostility_mask_table.size() == PLAYER_MASK_LIMIT
					and unit_owner_id < PLAYER_MASK_LIMIT and target_owner < PLAYER_MASK_LIMIT
				):
					var hm: int = _hostility_mask_table[unit_owner_id]
					if (hm & HOSTILITY_CACHE_SENTINEL) == 0:
						hm = _build_hostility_mask(unit_owner_id)
					target_valid = ((hm >> target_owner) & 1) != 0
				else:
					target_valid = is_hostile(unit_owner_id, target_owner)
	else:
		target_valid = _is_enemy_attack_target(target, unit_owner_id)
	if not target_valid:
		_blocked_attack_time.erase(unit_id)
		_attack_route_targets.erase(unit_id)
		unit.order_stop()
		return
	var attack_damage: float = unit._base_attack_damage + unit._hero_level_attack_damage_bonus
	if unit.definition == null or not is_finite(attack_damage) or attack_damage <= 0.0:
		_blocked_attack_time.erase(unit_id)
		_attack_route_targets.erase(unit_id)
		unit.order_stop()
		return
	if target is BuildingEntity and _attack_blocked_by_siege_requirement(unit.definition, target):
		# Target upgraded into a stone+ wall/gate (or the order was forced):
		# non-siege attackers drop the order instead of chipping it forever.
		_blocked_attack_time.erase(unit_id)
		_attack_route_targets.erase(unit_id)
		unit.order_stop()
		_emit_feedback(unit_owner_id, SIEGE_REQUIRED_MESSAGE, true)
		return
	var task_delta: float = delta
	if not unit._is_worker_cached:
		if delta > 0.0:
			task_delta = delta * unit._formation_move_multiplier
			if not is_finite(task_delta):
				task_delta = 0.0
		else:
			task_delta = 0.0
	var reach: float = unit._scaled_attack_range + (
		TARGET_UNIT_RADIUS if target_is_unit else _get_target_body_radius(target)
	)
	var target_pos: Vector3 = target.position
	var before_pos: Vector3 = unit.position
	var diff_x: float = before_pos.x - target_pos.x
	var diff_z: float = before_pos.z - target_pos.z
	# Squared reach test avoids a sqrt for every attacking unit every tick.
	var planar_sq: float = diff_x * diff_x + diff_z * diff_z
	var arrived: bool = false
	var in_reach: bool = planar_sq <= reach * reach
	if in_reach:
		if not _attack_route_targets.is_empty() or not unit._move_via.is_empty():
			_clear_attack_route(unit)
		# advance_towards() would immediately stop at stop_distance == reach;
		# apply its stop-state side effects directly to skip redundant work.
		unit._step_blocked = false
		unit._is_moving = false
		unit._movement_blocked = false
		if unit._attack_cooldown > 0.0:
			# Cooldown ticks for ~29/30 attack frames in a melee: stop here
			# instead of running the arrival/tail bookkeeping every tick.
			if not _blocked_attack_time.is_empty() and _blocked_attack_time.has(unit_id):
				_blocked_attack_time.erase(unit_id)
			return
		arrived = true
	elif (
		unit.was_step_blocked() and not _wall_attack_blockers.is_empty()
		and _enemy_wall_blocks_attack_line(unit, target)
	):
		# Keep the classic "blocked attacker turns on the enemy wall" rule;
		# only scan wall blockers once the chase actually stopped at an obstacle.
		if _attack_route_targets.has(unit_id) or unit.has_move_via():
			_clear_attack_route(unit)
		arrived = unit.advance_towards(target_pos, reach, task_delta)
	else:
		_ensure_attack_route(unit, target, reach)
		if unit.has_move_via():
			var waypoint: Vector3 = unit.peek_move_via()
			if unit.advance_towards(waypoint, ARRIVAL_DISTANCE, task_delta):
				unit.pop_move_via()
			if _planar_distance_xz(unit.position, target_pos) <= reach:
				_clear_attack_route(unit)
				arrived = unit.advance_towards(target_pos, reach, task_delta)
		else:
			arrived = unit.advance_towards(target_pos, reach, task_delta)
	if not in_reach:
		_snap_unit_if_moved(unit, before_pos.x, before_pos.z, arrived)
	# Units blocked by walls for long enough turn on the nearest enemy wall.
	if unit._step_blocked:
		# Wall-switch timer uses unscaled simulated seconds, not formation speed.
		var blocked_time: float = float(_blocked_attack_time.get(unit_id, 0.0)) + delta
		_blocked_attack_time[unit_id] = blocked_time
		if blocked_time > BLOCKED_ATTACK_SWITCH_SECONDS:
			var wall: BuildingEntity = _find_blocking_enemy_wall(unit, BLOCKED_ATTACK_WALL_SEARCH_RADIUS)
			if wall != null and wall.entity_id != target.entity_id:
				_blocked_attack_time[unit_id] = 0.0
				_clear_attack_route(unit)
				unit.order_attack(wall.entity_id)
				return
	elif not _blocked_attack_time.is_empty() and _blocked_attack_time.has(unit_id):
		_blocked_attack_time.erase(unit_id)
	if not arrived:
		return
	if unit._attack_cooldown <= 0.0:
		unit._attack_cooldown = unit.definition.attack_interval
		_apply_damage_to_entity(target, attack_damage, unit)


func _clear_attack_route(unit: SkirmishUnitEntity) -> void:
	_attack_route_targets.erase(unit.entity_id)
	if not unit._move_via.is_empty():
		unit.set_move_via([] as Array[Vector3])


## Plans (and throttles) a deterministic route toward the target approach
## point so attackers walk around natural obstacles / buildings instead of
## pushing against them forever. Enemy walls keep the auto-switch behavior.
func _ensure_attack_route(unit: SkirmishUnitEntity, target: Node3D, reach: float) -> void:
	var target_pos: Vector3 = target.position
	var unit_id: int = unit.entity_id
	if _attack_route_targets.has(unit_id):
		var state: AttackRouteState = _attack_route_targets[unit_id] as AttackRouteState
		var same_target: bool = (
			state.target_id == target.entity_id
			and state.version == _navigation.blocker_version()
		)
		if same_target and state.direct_chase:
			# Direct open-field chase: no pathfinding until a movement step is
			# actually blocked (or the target changes), avoiding per-chase A*.
			if not unit.was_step_blocked():
				if state.target_pos.distance_to(target_pos) > 0.7:
					state.target_pos = target_pos
				return
		elif same_target:
			if state.target_pos.distance_to(target_pos) > 0.7:
				same_target = false
			if same_target and unit.has_move_via():
				return
			if same_target and _world_sim_time < state.next_plan_time:
				return
		elif state.direct_chase and not unit.was_step_blocked():
			_set_direct_attack_state(unit_id, target, target_pos)
			return
	else:
		# First tick on a new target: walk straight and only pay for route
		# planning if terrain/buildings actually block the approach.
		_set_direct_attack_state(unit_id, target, target_pos)
		return
	if _attack_route_plans_this_tick >= MAX_ATTACK_ROUTE_PLANS_PER_TICK:
		return
	_attack_route_plans_this_tick += 1
	var from2 := Vector2(unit.position.x, unit.position.z)
	var approach: Vector2 = _attack_approach_point(unit, target, reach)
	# Ships chase on the naval route graph; land-routing a ship target would
	# resolve to the nearest shore and strand the attacker away from the fight.
	var domain: StringName = &"naval" if unit.is_naval() else &"land"
	var resolved: Vector3 = resolve_reachable_destination(
		from2, approach, UNIT_BODY_RADIUS, domain
	)
	var route: Dictionary = _navigation.find_move_route_cached(
		from2, Vector2(resolved.x, resolved.z), UNIT_BODY_RADIUS, domain,
		MAX_ATTACK_ROUTE_EXPANSIONS
	)
	var raw_waypoints: Variant = route.get("waypoints", null)
	var typed: Array[Vector3] = []
	if raw_waypoints is Array:
		for point: Variant in (raw_waypoints as Array):
			typed.append(point as Vector3)
	if not typed.is_empty():
		unit.set_move_via(typed)
	var jitter: float = (
		float(unit_id % ATTACK_ROUTE_REPLAN_JITTER_STEPS)
		* (ATTACK_ROUTE_REPLAN_INTERVAL / float(ATTACK_ROUTE_REPLAN_JITTER_STEPS))
	)
	var new_state := AttackRouteState.new()
	new_state.target_id = target.entity_id
	new_state.version = _navigation.blocker_version()
	new_state.target_pos = target_pos
	new_state.direct_chase = typed.is_empty() and not unit.was_step_blocked()
	new_state.next_plan_time = _world_sim_time + ATTACK_ROUTE_REPLAN_INTERVAL + jitter
	_attack_route_targets[unit_id] = new_state


func _set_direct_attack_state(
	unit_id: int, target: Node3D, target_pos: Vector3
) -> void:
	var state := AttackRouteState.new()
	state.target_id = target.entity_id
	state.version = _navigation.blocker_version()
	state.target_pos = target_pos
	state.direct_chase = true
	state.next_plan_time = _world_sim_time + ATTACK_ROUTE_REPLAN_INTERVAL
	_attack_route_targets[unit_id] = state


## Reachable point outside a blocking target's footprint on the side facing
## [param unit] (keeps interaction reach working for buildings/walls).
func _attack_approach_point(unit: SkirmishUnitEntity, target: Node3D, reach: float) -> Vector2:
	var center := Vector2(target.position.x, target.position.z)
	if not (target is BuildingEntity):
		return center
	var building: BuildingEntity = target as BuildingEntity
	var from2 := Vector2(unit.position.x, unit.position.z)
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
	var from2 := Vector2(unit.position.x, unit.position.z)
	var to2 := Vector2(target.position.x, target.position.z)
	if from2.distance_squared_to(to2) <= 0.0001:
		return false
	var target_building_id: int = -1
	if target is BuildingEntity:
		target_building_id = (target as BuildingEntity).entity_id
	for building: BuildingEntity in _wall_attack_blockers:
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
		if not FootprintCollision.segment_intersects(get_building_obb(building), from2, to2, UNIT_BODY_RADIUS):
			continue
		# Non-siege attackers cannot hurt stone+ walls/gates: let the route
		# planner guide them around the fortification (gap/open flank) instead
		# of pushing into an unbreakable wall forever.
		if (
			SiegeRules.requires_siege_attacker(building.definition)
			and (unit.definition == null or not SiegeRules.is_siege_attacker(unit.definition))
		):
			continue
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
		var distance: float = _planar_distance_xz(unit.position, building.position)
		if distance <= best_distance:
			best_distance = distance
			best = building
	return best


## Applies combat damage through DamageMatrix × CounterRules (+ SiegeRules for
## fortified/wall targets). Emits [signal combat_hit_resolved] with the full
## breakdown, wall-breach feedback and optional morale shocks.
func _apply_damage_to_entity(target: Node3D, amount: float, source: Node3D = null) -> void:
	_world3_combat._apply_damage_to_entity(target, amount, source)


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
	_world3_combat._emit_combat_hit(resolution, applied_damage, attacker_def, target_def, attacker_id, target_id, target_kind, target_owner, target_alive)


# --- Combat tactics helpers (P1-01) -----------------------------------------

## True when (x, z) lies inside any authored ford disc.
func is_ford_at(x: float, z: float) -> bool:
	return _world3_combat.is_ford_at(x, z)


func _is_unit_in_ford(unit: SkirmishUnitEntity) -> bool:
	return _world3_combat._is_unit_in_ford(unit)


## Owner's fallback rally point while routed (Town Center, else first building,
## else the player's spawn position).
func _get_retreat_point_for(player_id: int) -> Vector3:
	return _world3_combat._get_retreat_point_for(player_id)


func _tick_routed_unit(unit: SkirmishUnitEntity, delta: float) -> void:
	_world3_combat._tick_routed_unit(unit, delta)


func _on_unit_routed(unit_id: int) -> void:
	_world3_combat._on_unit_routed(unit_id)


func _on_unit_recovered(unit_id: int) -> void:
	_world3_combat._on_unit_recovered(unit_id)


func _tick_combat_morale(delta: float) -> void:
	_world3_combat._tick_combat_morale(delta)


func _emit_morale_transition(transition: Dictionary) -> void:
	_world3_combat._emit_morale_transition(transition)


func _apply_morale_delta_and_emit(unit_id: int, delta: float, reason: StringName) -> Dictionary:
	return _world3_combat._apply_morale_delta_and_emit(unit_id, delta, reason)


## Applies the table-driven ally/leader loss shock to same-owner units within
## [constant SkirmishCombatResolver.MORALE_SHOCK_RADIUS] (morale enabled only).
func _apply_death_morale_shock(
	owner_player_id: int, world_position: Vector3, dead_entity_id: int, is_hero: bool
) -> void:
	_world3_combat._apply_death_morale_shock(owner_player_id, world_position, dead_entity_id, is_hero)


## Announces and marks the intact -> breached wall transition once per segment.
func _update_wall_breach_state(building: BuildingEntity, attacker_def: Variant = null) -> void:
	_world3_combat._update_wall_breach_state(building, attacker_def)


# --- Counter hints (P1-01, read-only for AI/UI) ----------------------------

## Resolves a definition, content id or entity id for [CounterRules] helpers.
func _resolve_counter_subject(subject: Variant) -> Variant:
	return _world3_combat._resolve_counter_subject(subject)


## Read-only counter advice for one attacker/target pair using [CounterRules].
## Accepts definition resources, content ids (`&"unit.archer"`) or entity ids.
func get_counter_hint(
	attacker_def: Variant, target_def: Variant, context: Dictionary = {}
) -> Dictionary:
	return _world3_combat.get_counter_hint(attacker_def, target_def, context)


## Counter advice for two live world entities (ids default into the payload).
func get_counter_hint_for_entities(
	attacker_entity_id: int, target_entity_id: int, context: Dictionary = {}
) -> Dictionary:
	return _world3_combat.get_counter_hint_for_entities(attacker_entity_id, target_entity_id, context)


## Candidate attacker definitions ranked against [param target_def] by
## combined DamageMatrix × CounterRules multiplier (descending, id tie-break).
## Empty [param candidate_defs] ranks the whole unit registry deterministically.
func get_counter_hints_for_target(
	target_def: Variant, candidate_defs: Array = [], context: Dictionary = {}
) -> Array[Dictionary]:
	return _world3_combat.get_counter_hints_for_target(target_def, candidate_defs, context)


## Alias for AI/HUD callers asking for counter advice against a target type/id.
func get_counter_advice_for_target(
	target_type: Variant, candidate_defs: Array = [], context: Dictionary = {}
) -> Array[Dictionary]:
	return _world3_combat.get_counter_advice_for_target(target_type, candidate_defs, context)


# --- Amphibious landings & transport (P1-01) --------------------------------


## Deterministic nearest navigable-water point (ship click on land / embark).
func find_nearest_naval_water_point(target: Vector3, max_radius: float = 64.0) -> Vector3:
	return _transport.find_nearest_naval_water_point(target, max_radius)


## Validates a ship-to-shore/dock/ford landing through [AmphibiousRules].
func validate_ship_landing(
	ship_entity_id: int, target_position: Vector3, context: Dictionary = {}
) -> Dictionary:
	return _transport.validate_ship_landing(ship_entity_id, target_position, context)


## Picks the nearest valid shore, dock or ford landing point for [param ship_entity_id].
func get_ship_landing_target(ship_entity_id: int, context: Dictionary = {}) -> Dictionary:
	return _transport.get_ship_landing_target(ship_entity_id, context)


## Embarked passengers on [param ship_entity_id] (copy, empty when none).
func get_ship_cargo(ship_entity_id: int) -> Array[Dictionary]:
	return _transport.get_ship_cargo(ship_entity_id)


func get_ship_passenger_count(ship_entity_id: int) -> int:
	return _transport.get_ship_passenger_count(ship_entity_id)


## Additive transport-capacity bonus from [param player_id]'s researched techs.
func get_transport_capacity_bonus(player_id: int) -> int:
	return _transport.get_transport_capacity_bonus(player_id)


## Dynamic capacity for [param ship_entity_id] including researched tech bonuses.
func get_ship_transport_capacity(ship_entity_id: int) -> int:
	return _transport.get_ship_transport_capacity(ship_entity_id)


## Alias for HUD/inspect callers; same value as [method get_ship_transport_capacity].
func get_ship_max_capacity(ship_entity_id: int) -> int:
	return _transport.get_ship_max_capacity(ship_entity_id)


## Free slots remaining on [param ship_entity_id] (0 for unknown/non-ship ids).
func get_ship_free_transport_slots(ship_entity_id: int) -> int:
	return _transport.get_ship_free_transport_slots(ship_entity_id)


## Side-effect-free embark gate used by the local right-click UI and tests.
func can_embark_unit_on_ship(player_id: int, ship_entity_id: int, unit_entity_id: int) -> bool:
	return _transport.can_embark_unit_on_ship(player_id, ship_entity_id, unit_entity_id)


## Embarked owned land unit boards an own ship within dock interaction range.
func request_embark_unit(
	player_id: int, ship_entity_id: int, unit_entity_id: int
) -> bool:
	return _transport.request_embark_unit(player_id, ship_entity_id, unit_entity_id)


func _tick_pending_embarks() -> void:
	_transport._tick_pending_embarks()


## Age-of-Empires-style "Unload" action: lands every embarked passenger.
func request_ship_unload(
	player_id: int, ship_entity_id: int, target_position: Vector3 = Vector3.INF
) -> Dictionary:
	return _transport.request_ship_unload(player_id, ship_entity_id, target_position)


## Lands the next embarked passenger (or the ship itself when empty) at a
## validated shore/dock/ford target.
func request_ship_landing(
	player_id: int, ship_entity_id: int, target_position: Vector3
) -> Dictionary:
	return _transport.request_ship_landing(player_id, ship_entity_id, target_position)


## Toggles or forces the garrison alarm for [param player_id].
## Returns {ok, active, hosts, garrisoned, released, reason, message}.
func request_garrison_alarm(
	player_id: int, building_ids: Array[int] = [], force: int = -1
) -> Dictionary:
	return _garrison.request_garrison_alarm(player_id, building_ids, force)


## Side-effect-free gate: live match, active player, at least one own valid host.
func can_call_garrison(player_id: int, building_ids: Array[int] = []) -> bool:
	return _garrison.can_call_garrison(player_id, building_ids)


## Sorted own alive constructed host building entity ids.
func get_garrison_hosts(player_id: int) -> Array[int]:
	return _garrison.get_garrison_hosts(player_id)


## Effective aura cluster for [param building_entity_id] (empty-ish for invalid).
func get_garrison_effective_aura(building_entity_id: int) -> Dictionary:
	return _garrison.get_garrison_effective_aura(building_entity_id)


## Full alarm state for one host building (safe defaults for non-hosts).
func get_garrison_state(building_entity_id: int) -> Dictionary:
	return _garrison.get_garrison_state(building_entity_id)


## Sorted original entity ids of workers currently sheltered in the host.
func get_garrisoned_worker_ids(building_entity_id: int) -> Array[int]:
	return _garrison.get_garrisoned_worker_ids(building_entity_id)


## Host building entity id currently sheltering [param worker_id], or 0.
func get_worker_garrison_host(worker_id: int) -> int:
	return _garrison.get_worker_garrison_host(worker_id)


## Occupant snapshots for a garrison host building (empty for non-hosts).
func get_garrison_occupants(building_entity_id: int) -> Array[Dictionary]:
	return _garrison.get_garrison_occupants(building_entity_id)


## Releases every occupant from a garrison host into the battlefield.
func request_release_garrison_occupants(
	player_id: int, building_entity_id: int
) -> Dictionary:
	return _garrison.request_release_garrison_occupants(player_id, building_entity_id)


func _note_garrison_host_damage(building_entity_id: int, now_seconds: float) -> void:
	_garrison._note_garrison_host_damage(building_entity_id, now_seconds)


func _tick_garrison_alarm(delta: float) -> void:
	_garrison._tick_garrison_alarm(delta)


func _on_garrison_host_destroyed(host_id: int) -> void:
	_garrison._on_garrison_host_destroyed(host_id)


func _clear_garrisons_for_player(player_id: int, reason: StringName) -> void:
	_garrison._clear_garrisons_for_player(player_id, reason)


func _clear_all_garrisons(reason: StringName) -> void:
	_garrison._clear_all_garrisons(reason)


## Always rejected: sheep cannot be herded by hand (Workers carry them).
func request_move_livestock(
	player_id: int, sheep_ids: Array[int], target: Vector3
) -> bool:
	return _wildlife.request_move_livestock(player_id, sheep_ids, target)


## Always rejected: sheep cannot be ordered directly.
func request_stop_livestock(player_id: int, sheep_ids: Array[int]) -> bool:
	return _wildlife.request_stop_livestock(player_id, sheep_ids)


func is_livestock_moving(sheep_entity_id: int) -> bool:
	return _wildlife.is_livestock_moving(sheep_entity_id)


## Orders owned workers to pick up and carry a live sheep.
func request_carry_sheep(
	player_id: int, worker_ids: Array[int], sheep_entity_id: int
) -> bool:
	return _wildlife.request_carry_sheep(player_id, worker_ids, sheep_entity_id)


func _startle_deer_herds(
	nodes: Array[ResourceNodeEntity], units: Array[SkirmishUnitEntity],
	unit_bounds: Rect2 = Rect2(), has_unit_bounds: bool = false
) -> void:
	_wildlife._startle_deer_herds(nodes, units, unit_bounds, has_unit_bounds)


func _tick_livestock(delta: float, nodes: Array, units: Array) -> void:
	_wildlife._tick_livestock(delta, nodes, units)


func _livestock_is_hostile(first_player_id: int, second_player_id: int) -> bool:
	return _wildlife._livestock_is_hostile(first_player_id, second_player_id)


func _nearest_unit_to_position(
	units: Array[SkirmishUnitEntity], from: Vector3
) -> SkirmishUnitEntity:
	return _wildlife._nearest_unit_to_position(units, from)


func _tick_carry_task(unit: SkirmishUnitEntity, delta: float) -> void:
	_wildlife._tick_carry_task(unit, delta)


func _sync_carried_livestock_nodes(units: Array) -> void:
	_wildlife._sync_carried_livestock_nodes(units)


## Sets a carried sheep down just in front of [param unit] and re-homes it.
func _drop_carried_sheep(unit: SkirmishUnitEntity) -> ResourceNodeEntity:
	return _wildlife._drop_carried_sheep(unit)


func _drop_all_carried_sheep() -> void:
	_wildlife._drop_all_carried_sheep()


## Public placement failure text for UI/placer feedback.
func get_placement_error_message(
	reason: StringName,
	building_id: StringName = &"",
	missing_prerequisites: Array[StringName] = []
) -> String:
	return _messages.get_placement_error_message(reason, building_id, missing_prerequisites)


func _age_locked_message(item_id: StringName) -> String:
	return _messages._age_locked_message(item_id)


func _research_error_message(reason: StringName, tech_id: StringName) -> String:
	return _messages._research_error_message(reason, tech_id)


func _age_error_message(reason: StringName, player_id: int) -> String:
	return _messages._age_error_message(reason, player_id)


func _placement_error_message(
	reason: StringName,
	building_id: StringName = &"",
	missing_prerequisites: Array[StringName] = []
) -> String:
	return _messages._placement_error_message(reason, building_id, missing_prerequisites)


func _lifecycle_error_message(reason: StringName) -> String:
	return _messages._lifecycle_error_message(reason)


func _upgrade_error_message(reason: StringName, target_id: StringName = &"") -> String:
	return _messages._upgrade_error_message(reason, target_id)


func _specialization_error_message(reason: StringName) -> String:
	return _messages._specialization_error_message(reason)


func _drill_error_message(reason: StringName, unit_id: StringName = &"") -> String:
	return _messages._drill_error_message(reason, unit_id)


func _conversion_failure_message(reason: StringName) -> String:
	return _messages._conversion_failure_message(reason)


func _conversion_cancel_message(reason: StringName) -> String:
	return _messages._conversion_cancel_message(reason)


func _hero_recall_error_message(reason: StringName) -> String:
	return _messages._hero_recall_error_message(reason)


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
	if not _in_bounds_exclusive(x, z, 0.25):
		return false
	return not _navigation.is_position_blocked_for_unit(x, z, 0.35, &"land")


## Deterministic resource-node behavior tick (sheep wander, deer flee, boar
## attacks, berry regrow) running before worker ticks so a boar can interrupt a
## harvester. Also sweeps nodes whose stage transition still needs world work.
func _tick_resource_nodes(delta: float) -> void:
	_world3_entity_hooks._tick_resource_nodes(delta)


## Live boar resource nodes (dynamic category cache; used by AI danger grid).
func get_boar_resource_nodes() -> Array[ResourceNodeEntity]:
	return _world3_entity_hooks.get_boar_resource_nodes()


## Read-only shared list of eligible resource nodes (alive, remaining > 0, not
## carried). Callers must not mutate the returned array.
func get_ai_resource_nodes() -> Array[ResourceNodeEntity]:
	return _world3_entity_hooks.get_alive_resource_nodes()


## Read-only shared list of eligible resource nodes for one gathered category.
func get_resource_nodes_by_category(category: StringName) -> Array[ResourceNodeEntity]:
	return _world3_entity_hooks.get_resource_nodes_by_category(category)


## Collects eligible resource nodes whose local XZ position lies inside [param rect].
func collect_resource_nodes_in_rect(
	rect: Rect2, out_nodes: Array[ResourceNodeEntity], include_saplings: bool = false
) -> void:
	_world3_entity_hooks.collect_resource_nodes_in_rect(rect, out_nodes, include_saplings)


func _is_resource_position_dry(x: float, z: float) -> bool:
	return _world3_entity_hooks._is_resource_position_dry(x, z)


func is_naval_unit(unit: Node3D) -> bool:
	if unit is SkirmishUnitEntity:
		return (unit as SkirmishUnitEntity).is_naval()
	return false


func _tick_towers(delta: float) -> void:
	_world3_ticks._tick_towers(delta)


func _tick_healing(delta: float) -> void:
	_world3_ticks._tick_healing(delta)


func _find_nearest_hostile_unit(
	player_id: int, from: Vector3, max_range: float, units_by_owner: Dictionary = {}
) -> SkirmishUnitEntity:
	return _world3_ticks._find_nearest_hostile_unit(player_id, from, max_range, units_by_owner)


# --- Internal hooks used by worker service and runtime entities -------------

## True when a unit body of [param radius] centred at (x, z) overlaps a solid
## wall or gate OBB (own and enemy walls and unfinished sites block; open gates
## let everyone pass; breached constructed walls do not block). Ordinary
## buildings are handled by is_position_blocked_by_building.
func is_position_blocked_by_wall(x: float, z: float, radius: float = UNIT_BODY_RADIUS) -> bool:
	return _navigation.is_position_blocked_by_wall(x, z, radius)


## True when a unit body overlaps a solid ordinary land building footprint
## (Town Center, house, barracks, camps, towers, unfinished sites and bridge
## sites; exact OBB incl. yaw). Dock/Shipyard and Fields are excluded.
func is_position_blocked_by_building(
	x: float, z: float, radius: float = UNIT_BODY_RADIUS
) -> bool:
	return _navigation.is_position_blocked_by_building(x, z, radius)


## True when a unit body overlaps a ditch footprint (site or completed).
func is_position_blocked_by_ditch(
	x: float, z: float, radius: float = UNIT_BODY_RADIUS
) -> bool:
	return _navigation.is_position_blocked_by_ditch(x, z, radius)


func _ensure_building_blocker_caches() -> void:
	_navigation.ensure_building_blocker_caches()


## Unified movement blocker for [param domain]: land units are blocked by
## walls, natural obstacles (trees/rocks/bushes/wood piles) and water; ships
## are blocked by everything that is not navigable water (lake, pond or ocean;
## fish shoals never block).
func is_position_blocked_for_unit(
	x: float, z: float, radius: float = UNIT_BODY_RADIUS, domain: StringName = &"land"
) -> bool:
	return _navigation.is_position_blocked_for_unit(x, z, radius, domain)


## True when (x, z) falls inside a mountain core expanded by [param radius].
func _is_mountain_blocked(x: float, z: float, radius: float = 0.0) -> bool:
	return _navigation.is_mountain_blocked(x, z, radius)


func _clear_natural_obstacle_grid() -> void:
	_navigation.clear_natural_obstacle_grid()


## Inserts, updates or removes [param node] in the spatial obstacle grid based
## on its current stage/carried state. O(1) per node; called only on spawn,
## stage change and removal, never per movement step.
func _sync_natural_obstacle_node(node: ResourceNodeEntity) -> void:
	_navigation.sync_natural_obstacle_node(node)


func _remove_natural_obstacle_node(node: ResourceNodeEntity) -> void:
	_navigation.remove_natural_obstacle_node(node)


## True when a land-unit circle of [param radius] centred at (x, z) overlaps a
## static natural obstacle. Uses the spatial grid and only touches the cells
## within radius + max obstacle radius (typically 1-4 buckets), never a full scan.
func is_position_blocked_by_natural_obstacle(
	x: float, z: float, radius: float = UNIT_BODY_RADIUS
) -> bool:
	return _navigation.is_position_blocked_by_natural_obstacle(x, z, radius)


## Number of obstacle nodes currently registered in the spatial grid.
func get_natural_obstacle_count() -> int:
	return _navigation.get_natural_obstacle_count()


## Number of occupied spatial grid buckets (used by performance tests).
func get_natural_obstacle_cell_count() -> int:
	return _navigation.get_natural_obstacle_cell_count()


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
	return _navigation.resolve_reachable_destination(
		from_xz, desired_xz, unit_radius, domain
	)


func _clamp_xz_to_bounds(point: Vector2, inset: float) -> Vector2:
	var bounds: Rect2 = Rect2()
	if _map != null:
		if _map.definition != _cached_map_definition:
			_refresh_map_cache()
		bounds = _cached_bounds
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return point
	var safe_inset: float = clampf(inset, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	return Vector2(
		clampf(point.x, bounds.position.x + safe_inset, bounds.end.x - safe_inset),
		clampf(point.y, bounds.position.y + safe_inset, bounds.end.y - safe_inset)
	)


## Legacy land-only entry point; delegates to resolve_reachable_destination.
func resolve_land_move_destination(target: Vector3, radius: float = UNIT_BODY_RADIUS) -> Vector3:
	return _navigation.resolve_land_move_destination(target, radius)


func _is_land_destination_blocked(x: float, z: float, radius: float) -> bool:
	return _navigation.is_land_destination_blocked(x, z, radius)


func snap_unit_to_ground(unit: SkirmishUnitEntity) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	_snap_unit_to_ground_at(unit, unit.position)


## Inlined terrain-re-snap core using the cached bounds/map definition so hot
## movement paths avoid repeated node/property lookups. Matches the public
## snap_unit_to_ground semantics exactly.
func _snap_unit_to_ground_at(unit: SkirmishUnitEntity, pos: Vector3) -> void:
	var bounds: Rect2 = Rect2()
	if _map != null:
		if _map.definition != _cached_map_definition:
			_refresh_map_cache()
		bounds = _cached_bounds
	var clamped_x: float = pos.x
	var clamped_z: float = pos.z
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		var inset: float = clampf(MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
		clamped_x = clampf(clamped_x, bounds.position.x + inset, bounds.end.x - inset)
		clamped_z = clampf(clamped_z, bounds.position.y + inset, bounds.end.y - inset)
	var unit_definition: UnitDefinition = unit.definition
	var is_naval: bool = unit_definition != null and unit_definition.movement_domain == &"naval"
	if is_naval:
		var water_y: float = (
			get_naval_water_y_at(clamped_x, clamped_z) if _map != null
			else _navigation.get_ditch_water_y_at(clamped_x, clamped_z)
		)
		if not is_finite(water_y):
			water_y = _cached_water_level if _map != null else 0.0
		unit.position = Vector3(clamped_x, water_y, clamped_z)
	else:
		var ground_y: float = NAN
		var navigation: SkirmishWorldNavigation = _navigation
		var has_deck_check: bool = not navigation._bridge_blocker_cache.is_empty()
		if not has_deck_check and navigation._wall_blocker_cache_version != navigation._route_blocker_version:
			navigation.ensure_building_blocker_caches()
			has_deck_check = not navigation._bridge_blocker_cache.is_empty()
		if has_deck_check:
			ground_y = navigation.get_bridge_deck_y_at(clamped_x, clamped_z)
		if not is_finite(ground_y):
			var definition: MapDefinition = _cached_map_definition if _map != null else null
			ground_y = 0.0
			if definition != null:
				ground_y = _terrain_height_cache.sample_clamped(clamped_x, clamped_z)
				if is_nan(ground_y):
					var half: Vector2 = definition.ground_size * 0.5
					ground_y = TerrainShape.height_at(
						definition,
						clampf(clamped_x, -half.x, half.x),
						clampf(clamped_z, -half.y, half.y)
					)
		unit.position = Vector3(clamped_x, ground_y, clamped_z)
	unit.mark_ground_anchor(clamped_x, clamped_z)


func deposit_resource(player_id: int, kind: StringName, amount: int) -> void:
	_world3_economy.deposit_resource(player_id, kind, amount)


## Banks a genuine worker gather/field/fish delivery and records it in the
## player's cumulative match gather totals. Raw [method deposit_resource]
## grants stay untracked (test/admin stocking).
func deposit_gathered_resource(player_id: int, kind: StringName, amount: int) -> void:
	_world3_economy.deposit_gathered_resource(player_id, kind, amount)


## True when [param building] is an alive, completed Market or Bazaar. Trader
## Workers may only deposit cargo at these buildings (ownership is checked by
## the caller/drop-off resolver).
func can_trader_deliver_to(building: BuildingEntity) -> bool:
	return _world3_economy.can_trader_deliver_to(building)


## Entity ids of [param player_id]'s alive completed Markets/Bazaars, in
## deterministic entity order. Used by trader UI/diagnostics and tests.
func get_trader_dropoff_ids(player_id: int) -> Array[int]:
	return _world3_economy.get_trader_dropoff_ids(player_id)


## Emits the missing-Market/Bazaar hint for [param player_id], throttled per
## player to at most once per [constant TRADER_DROPOFF_FEEDBACK_INTERVAL_SECONDS].
func notify_trader_missing_dropoff(player_id: int, worker_id: int = 0) -> void:
	_world3_economy.notify_trader_missing_dropoff(player_id, worker_id)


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
	return _world3_economy.deposit_trader_cargo(worker, building)


## Grows a mature sapling into a normal standing tree: registers its land
## obstacle, expels overlapping units, refreshes visuals and reports feedback.
func _mature_sapling_node(node: ResourceNodeEntity) -> void:
	_world3_entity_hooks._mature_sapling_node(node)


func handle_resource_node_depleted(node: ResourceNodeEntity, player_id: int = 0) -> void:
	_world3_entity_hooks.handle_resource_node_depleted(node, player_id)


## Fells a tree exactly once: emits tree_felled before removal, removes the
## tree, spawns a Log Pile at the same ground position carrying the species
## wood yield, and retargets every gatherer/deliverer of the tree to the pile.
## Returns the spawned log pile (null when the node is not a registered tree).
## Pushes every land unit overlapping a newly created circular natural
## obstacle to the nearest point outside its blocking radius + body radius.
func _push_units_out_of_obstacle(x: float, z: float, obstacle_radius: float) -> void:
	_world3_entity_hooks._push_units_out_of_obstacle(x, z, obstacle_radius)


func handle_tree_felled(node: ResourceNodeEntity) -> ResourceNodeEntity:
	return _world3_entity_hooks.handle_tree_felled(node)


## Reports an animal death (worker slaughter/hunt or combat kill). Emits
## animal_killed once per animal, stops its attackers and sends feedback.
## Returns true when this call handled the kill.
func handle_game_killed(node: ResourceNodeEntity, by_combat: bool, killer_player_id: int = 0) -> bool:
	return _world3_entity_hooks.handle_game_killed(node, by_combat, killer_player_id)


## Emits harvest_strike for chop/slaughter/hunt strike batches (FX/audio hook).
func report_harvest_strikes(
	node: ResourceNodeEntity,
	strikes: int,
	source_position: Vector3 = Vector3.INF,
	source_entity_id: int = 0
) -> void:
	_world3_entity_hooks.report_harvest_strikes(node, strikes, source_position, source_entity_id)


func _on_berry_bush_regrown(node: ResourceNodeEntity) -> void:
	_world3_entity_hooks._on_berry_bush_regrown(node)


func _ground_position(position: Vector3) -> Vector3:
	return _world3_entity_hooks._ground_position(position)


## Handles a Field being harvested clean: emits field_depleted once per cycle,
## publishes the EventBus topic, gives afford/need feedback and immediately
## tries to start the wood-funded replant (which may begin the same tick).
func handle_field_depleted(building: BuildingEntity, _player_id: int) -> void:
	_world3_economy.handle_field_depleted(building, _player_id)


func handle_building_completed(building: BuildingEntity) -> void:
	_world3_entity_hooks.handle_building_completed(building)


func _on_unit_died(unit: SkirmishUnitEntity) -> void:
	_world3_entity_hooks._on_unit_died(unit)


func _on_building_died(building: BuildingEntity) -> void:
	_world3_entity_hooks._on_building_died(building)


func _clear_builders_of(building_entity_id: int) -> void:
	_world3_entity_hooks._clear_builders_of(building_entity_id)


func _consume_worker_for_drill(worker: SkirmishUnitEntity) -> void:
	_world3_entity_hooks._consume_worker_for_drill(worker)


func _clear_attackers_of(target_entity_id: int) -> void:
	_world3_entity_hooks._clear_attackers_of(target_entity_id)


func _on_conversion_started(priest_entity_id: int, target_entity_id: int, owner_player_id: int) -> void:
	_world3_entity_hooks._on_conversion_started(priest_entity_id, target_entity_id, owner_player_id)


func _on_conversion_completed(
	target_entity_id: int, from_player_id: int, to_player_id: int, duration_seconds: float
) -> void:
	_world3_entity_hooks._on_conversion_completed(target_entity_id, from_player_id, to_player_id, duration_seconds)


func _on_conversion_reverted(target_entity_id: int, to_player_id: int) -> void:
	_world3_entity_hooks._on_conversion_reverted(target_entity_id, to_player_id)


func _on_conversion_cancelled(
	priest_entity_id: int, target_entity_id: int, owner_player_id: int, reason: StringName
) -> void:
	_world3_entity_hooks._on_conversion_cancelled(priest_entity_id, target_entity_id, owner_player_id, reason)


## Switches [param unit] to [param new_owner_player_id], clears its orders and
## refreshes both populations. Converted units count for the new owner.
func _transfer_converted_owner(unit: SkirmishUnitEntity, new_owner_player_id: int) -> void:
	_world3_entity_hooks._transfer_converted_owner(unit, new_owner_player_id)


func _end_match(winner_player_id: int, reason: StringName = &"") -> void:
	_world3_match._end_match(winner_player_id, reason)


# --- Territory, match clock, score and timer victory (P0-04) ----------------

## Places deterministic capture sites (derived from spawn layout/bounds) when
## territory is enabled. Legacy worlds stay inert: no sites, no timer, no score.
func _setup_territory() -> void:
	_world3_match._setup_territory()


## Walkability/clearance check used by deterministic site placement: centre and
## cardinal samples must be dry land inside bounds.
func _is_capture_site_spot_valid(x: float, z: float, radius: float) -> bool:
	return _world3_match._is_capture_site_spot_valid(x, z, radius)


## Read-only snapshot of every placed capture site (empty when disabled).
func get_capture_sites() -> Array[Dictionary]:
	return _world3_match.get_capture_sites()


## Read-only snapshot of one site, or {} when unknown/disabled.
func get_capture_site(site_id: StringName) -> Dictionary:
	return _world3_match.get_capture_site(site_id)


func get_site_owner_team(site_id: StringName) -> int:
	return _world3_match.get_site_owner_team(site_id)


func get_site_capture_progress(site_id: StringName) -> float:
	return _world3_match.get_site_capture_progress(site_id)


func get_site_contested(site_id: StringName) -> bool:
	return _world3_match.get_site_contested(site_id)


## Seconds elapsed since [method start_match] while the match was live. Tracked
## for match duration/statistics in every match (territory on or off); elapsed
## time never ends a match.
func get_match_elapsed_seconds() -> float:
	return _world3_match.get_match_elapsed_seconds()


## Unlimited sentinel: always 0.0 (no match time limit; never means "expired").
func get_match_time_remaining() -> float:
	return _world3_match.get_match_time_remaining()


func get_team_score(team_id: int) -> float:
	return _world3_match.get_team_score(team_id)


## Result dictionary: {winner_player_id, winner_team_id, reason,
## elapsed_seconds, team_scores, sudden_death} (winner 0 / reason &"" while the
## match is still running).
func get_match_result() -> Dictionary:
	return _world3_match.get_match_result()


## Cumulative authoritative resources gathered/banked by [param player_id]
## this match: worker gathers/field/fish deliveries, passive building/trade
## income, Trader conversion proceeds and territory income. Starting grants,
## refunds, carried-cargo returns and raw [method deposit_resource] grants are
## excluded. Returns a fresh copy; unknown players get zeroed totals.
func get_match_resources_gathered(player_id: int) -> Dictionary:
	return _world3_match.get_match_resources_gathered(player_id)


func _zero_gathered_resources() -> Dictionary:
	return _world3_match._zero_gathered_resources()


## Adds one positive authoritative resource credit to [param player_id]'s
## match totals. Ignores non-positive amounts, unknown players/kinds.
func _record_resources_gathered(player_id: int, kind: StringName, amount: int) -> void:
	_world3_match._record_resources_gathered(player_id, kind, amount)


## Credits territory income trickle to one player's authoritative inventory.
func grant_territory_income(player_id: int, income: Dictionary) -> void:
	_world3_match.grant_territory_income(player_id, income)


func _on_capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int) -> void:
	_world3_match._on_capture_site_owner_changed(site_id, owner_team, capturing_team)


func _on_capture_site_contested_changed(site_id: StringName, contested: bool) -> void:
	_world3_match._on_capture_site_contested_changed(site_id, contested)


func _on_territory_score_changed(team_id: int, score: float) -> void:
	_world3_match._on_territory_score_changed(team_id, score)


## Legacy hook kept for signal wiring: unlimited matches never emit a warning.
func _on_territory_time_warning(_seconds_remaining: float) -> void:
	_world3_match._on_territory_time_warning(_seconds_remaining)


func _on_territory_victory_decided(winner_team_id: int, reason: StringName) -> void:
	_world3_match._on_territory_victory_decided(winner_team_id, reason)


## Marks any active player with zero alive units/buildings as eliminated and
## emits player_eliminated once per player (sorted id order). Ends the match
## when only one team still owns any entity; winner is the lowest human id of
## that team (else its lowest member id).
func _refresh_eliminations_and_victory(reason: StringName = &"") -> void:
	_world3_match._refresh_eliminations_and_victory(reason)


func _collapse_player(player_id: int) -> bool:
	return _world3_match.collapse_player(player_id)


func _player_has_alive_entity(player_id: int) -> bool:
	return _world3_match._player_has_alive_entity(player_id)


func _winner_player_for_team(team_id: int) -> int:
	return _world3_match._winner_player_for_team(team_id)


# --- Nation heroes (server-authoritative) -----------------------------------

## True when the match was configured to spawn nation heroes at start.
func is_heroes_enabled() -> bool:
	return _world3_hero.is_heroes_enabled()


## True when [param unit] is a spawned nation hero.
func is_hero_unit(unit: SkirmishUnitEntity) -> bool:
	return _world3_hero.is_hero_unit(unit)


## Hero definition for [param player_id]: validated local player-1 pick when
## configured, otherwise the player's nation hero (null when none).
func get_player_hero_definition(player_id: int) -> HeroDefinition:
	return _world3_hero.get_player_hero_definition(player_id)


## Validated player-1 hero override (empty when following the nation hero).
func get_player_hero_choice_id(player_id: int) -> StringName:
	return _world3_hero.get_player_hero_choice_id(player_id)


## Sets the local player's hero choice (server-validated via NationHeroCatalog;
## enemy/AI slots always keep their nation hero).
func set_player_hero_choice(player_id: int, hero_id: StringName) -> bool:
	return _world3_hero.set_player_hero_choice(player_id, hero_id)


## Alive hero unit owned by [param player_id], or null (dead / not spawned).
func get_hero_unit(player_id: int) -> SkirmishUnitEntity:
	return _world3_hero.get_hero_unit(player_id)


## Remaining seconds of an active paid Town Center recall cast (0 when none).
func get_hero_respawn_remaining(player_id: int) -> float:
	return _world3_hero.get_hero_respawn_remaining(player_id)


func get_hero_recall_remaining(player_id: int) -> float:
	return _world3_hero.get_hero_recall_remaining(player_id)


func is_hero_recall_pending(player_id: int) -> bool:
	return _world3_hero.is_hero_recall_pending(player_id)


func get_pending_hero_recall(player_id: int) -> Dictionary:
	return _world3_hero.get_pending_hero_recall(player_id)


func get_hero_recall_level(player_id: int) -> int:
	return _world3_hero.get_hero_recall_level(player_id)


func get_hero_recall_duration(player_id: int) -> float:
	return _world3_hero.get_hero_recall_duration(player_id)


## True only when heroes are enabled, the player is active and not eliminated,
## and a previously spawned hero is dead awaiting a paid Town Center recall.
func has_fallen_hero(player_id: int) -> bool:
	return _world3_hero.has_fallen_hero(player_id)


## Hero id of [param player_id]'s fallen hero (empty when none is fallen).
func get_fallen_hero_id(player_id: int) -> StringName:
	return _world3_hero.get_fallen_hero_id(player_id)


## Resources required to recall [param player_id]'s fallen hero at the Town
## Center ({"gold": int, "food": int}; positive amounts only, {} without a hero).
func get_hero_recall_cost(player_id: int) -> Dictionary:
	return _world3_hero.get_hero_recall_cost(player_id)


## Side-effect-free Town Center recall gate. See [method request_recall_hero].
func can_recall_hero(player_id: int) -> Dictionary:
	return _world3_hero.can_recall_hero(player_id)


## Recalls [param player_id]'s fallen hero beside their completed Town Center
## for [method get_hero_recall_cost], deducting the price atomically once.
func request_recall_hero(player_id: int) -> Dictionary:
	return _world3_hero.request_recall_hero(player_id)


func _find_completed_town_center(player_id: int) -> BuildingEntity:
	return _world3_hero._find_completed_town_center(player_id)


## First walkable, free, in-bounds spot just outside [param town_center]'s
## footprint, or Vector3.INF when none exists.
func _find_hero_recall_position(town_center: BuildingEntity) -> Vector3:
	return _world3_hero._find_hero_recall_position(town_center)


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
	return _world3_hero.request_hero_move_input(player_id, hero_entity_id, move_direction, look_direction, delta, sprint)


## Nearest hostile entity (unit, building or wild animal) in reach of the hero
## for a third-person strike, preferring targets inside the camera aim cone.
## Returns the target entity id or 0 when nothing is in reach/visible.
func find_hero_attack_target(
	player_id: int,
	hero_entity_id: int,
	aim_direction: Vector3,
	max_distance: float = SkirmishHeroRules.HERO_ATTACK_REACH
) -> int:
	return _world3_hero.find_hero_attack_target(player_id, hero_entity_id, aim_direction, max_distance)


## Orders [param player_id]'s hero to attack [param target_entity_id] through
## the same validated attack path as every other unit.
func request_hero_attack(player_id: int, hero_entity_id: int, target_entity_id: int) -> bool:
	return _world3_hero.request_hero_attack(player_id, hero_entity_id, target_entity_id)


func _owned_hero_unit(player_id: int, hero_entity_id: int) -> SkirmishUnitEntity:
	return _world3_hero._owned_hero_unit(player_id, hero_entity_id)


## Public liveness query so services never depend on private world state.
func is_match_live() -> bool:
	return _world3_hero.is_match_live()


func get_hero_ranged_service() -> HeroRangedAttackService:
	return _world3_hero.get_hero_ranged_service()


## Authoritative entry point for the hero-mode aimed ranged attack. The caller
## sends only an aim direction; ownership, cooldown, target pick and damage
## resolution happen in HeroRangedAttackService.
func request_hero_ranged_attack(
	player_id: int,
	hero_entity_id: int,
	aim_direction: Vector3,
	aim_distance: float = -1.0
) -> Dictionary:
	return _world3_hero.request_hero_ranged_attack(player_id, hero_entity_id, aim_direction, aim_distance)


func _on_hero_ranged_shot_fired(shot: Dictionary) -> void:
	_world3_hero._on_hero_ranged_shot_fired(shot)


func _on_hero_ranged_shot_resolved(shot: Dictionary) -> void:
	_world3_hero._on_hero_ranged_shot_resolved(shot)


# --- Hero skills (thin delegates to HeroSkillService) -----------------------

func get_hero_skill_service() -> HeroSkillService:
	return _world3_hero.get_hero_skill_service()


## Ordered HUD entries for [param player_id]'s hero skills ([] when unavailable).
func get_hero_skills(player_id: int) -> Array[Dictionary]:
	return _world3_hero.get_hero_skills(player_id)


func can_use_hero_skill(player_id: int, ability_id: StringName) -> Dictionary:
	return _world3_hero.can_use_hero_skill(player_id, ability_id)


func request_hero_skill(
	player_id: int,
	ability_id: StringName,
	target_position: Vector3 = Vector3.ZERO,
	aim_direction: Vector3 = Vector3.ZERO
) -> Dictionary:
	return _world3_hero.request_hero_skill(player_id, ability_id, target_position, aim_direction)


func is_hero_mounted(player_id: int) -> bool:
	return _world3_hero.is_hero_mounted(player_id)


## Toggles Warhorse mount for [param player_id]. When [param hero_entity_id] is
## positive it must match the player's current living hero or the request is
## rejected with `no_hero`.
func request_hero_toggle_mount(player_id: int, hero_entity_id: int = 0) -> Dictionary:
	return _world3_hero.request_hero_toggle_mount(player_id, hero_entity_id)


func _on_hero_skill_used(payload: Dictionary) -> void:
	_world3_hero._on_hero_skill_used(payload)


func _on_hero_mount_changed(player_id: int, mounted: bool) -> void:
	_world3_hero._on_hero_mount_changed(player_id, mounted)


# --- Hero RPG progression & relics (server-authoritative) --------------------

func get_hero_rpg_service() -> SkirmishHeroRpgService:
	return _world3_hero.get_hero_rpg_service()


## Authoritative hero progression view for [param player_id] ({} without hero).
func get_hero_progression(player_id: int) -> Dictionary:
	return _world3_hero.get_hero_progression(player_id)


func get_hero_level(player_id: int) -> int:
	return _world3_hero.get_hero_level(player_id)


## Equipped/owned relic view for [param player_id] ({} without hero).
func get_hero_relic(player_id: int) -> Dictionary:
	return _world3_hero.get_hero_relic(player_id)


## Human-readable effect summary for relic [param relic_id] ("" when unknown).
func get_relic_effect_summary(relic_id: StringName) -> String:
	return _world3_hero.get_relic_effect_summary(relic_id)


## Human-readable active relic summary for [param player_id]'s hero.
func get_hero_relic_effect_summary(player_id: int) -> String:
	return _world3_hero.get_hero_relic_effect_summary(player_id)


## Deterministic read-only snapshot of active neutral relic pickups.
func get_relic_pickups() -> Array[Dictionary]:
	return _world3_hero.get_relic_pickups()


## Validated relic pickup intent. See [SkirmishHeroRpgService.request_pickup_relic].
func request_pickup_relic(player_id: int, entity_id: int, hero_id: int = 0) -> Dictionary:
	return _world3_hero.request_pickup_relic(player_id, entity_id, hero_id)


## Validated XP award. Only [HeroRpgRules.VALID_SOURCES] and living heroes.
func award_hero_xp(player_id: int, amount: int, source: StringName) -> Dictionary:
	return _world3_hero.award_hero_xp(player_id, amount, source)


func award_objective_xp(player_id: int, amount: int = -1) -> Dictionary:
	return _world3_hero.award_objective_xp(player_id, amount)


## Command-aura view for [param player_id] ({} without a hero); the radius
## already folds the Ancient Crown relic multiplier.
func get_hero_command_aura(player_id: int) -> Dictionary:
	return _world3_hero.get_hero_command_aura(player_id)


## Effective ranged reach for [param player_id]'s hero definition (authored
## `ranged_range` plus the Storm Feather relic flat bonus in metres).
func get_hero_effective_ranged_range(player_id: int, definition: HeroDefinition) -> float:
	return _world3_hero.get_hero_effective_ranged_range(player_id, definition)


## Authoritative entity id allocator shared with relic pickups (pickups live in
## the same id space as units/buildings but are not scene entities).
func _allocate_pickup_entity_id() -> int:
	return _world3_hero._allocate_pickup_entity_id()


func _on_hero_rpg_xp_changed(player_id: int, progression: Dictionary) -> void:
	_world3_hero._on_hero_rpg_xp_changed(player_id, progression)


func _on_hero_rpg_leveled_up(
	player_id: int, level: int, unlocked_abilities: Array[StringName]
) -> void:
	_world3_hero._on_hero_rpg_leveled_up(player_id, level, unlocked_abilities)


func _on_hero_rpg_relic_picked_up(player_id: int, relic_id: StringName, _entity_id: int) -> void:
	_world3_hero._on_hero_rpg_relic_picked_up(player_id, relic_id, _entity_id)


func _on_hero_rpg_relic_dropped(
	player_id: int, relic_id: StringName, _entity_id: int, position: Vector3
) -> void:
	_world3_hero._on_hero_rpg_relic_dropped(player_id, relic_id, _entity_id, position)


func _on_hero_rpg_relic_drop_ping(
	player_id: int, relic_id: StringName, position: Vector3
) -> void:
	_world3_hero._on_hero_rpg_relic_drop_ping(player_id, relic_id, position)


func _on_hero_rpg_relic_effects_changed(player_id: int) -> void:
	_world3_hero._on_hero_rpg_relic_effects_changed(player_id)


func _refresh_player_relic_effects(player_id: int) -> void:
	_world3_hero._refresh_player_relic_effects(player_id)


func _apply_hero_progression_to_unit(player_id: int, unit: SkirmishUnitEntity) -> void:
	_world3_hero._apply_hero_progression_to_unit(player_id, unit)


func _spawn_relic_pickups() -> void:
	_world3_hero._spawn_relic_pickups()


## Deterministic dry-land relic placement inside the playable bounds, keeping
## clear of spawns, water, static blockers and other pickups.
func _find_relic_pickup_position(
	index: int, spawn_points: Array[Vector3], used_positions: Array[Vector3]
) -> Vector3:
	return _world3_hero._find_relic_pickup_position(index, spawn_points, used_positions)


func _is_relic_spot_free(
	point: Vector2, inner: Rect2, spawn_points: Array[Vector3], used_positions: Array[Vector3]
) -> bool:
	return _world3_hero._is_relic_spot_free(point, inner, spawn_points, used_positions)


func _get_hero_command_aura_damage_multiplier(
	player_id: int, source_unit: SkirmishUnitEntity
) -> float:
	return _world3_hero._get_hero_command_aura_damage_multiplier(player_id, source_unit)


func _apply_hero_lifesteal(source_unit: SkirmishUnitEntity, applied_damage: float) -> void:
	_world3_hero._apply_hero_lifesteal(source_unit, applied_damage)


func _award_hero_kill_xp(attacker_owner: int, target_owner: int, target_kind: StringName) -> void:
	_world3_hero._award_hero_kill_xp(attacker_owner, target_owner, target_kind)


# --- Query / math helpers ---------------------------------------------------

func _is_enemy_attack_target(target: Node3D, player_id: int) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target is SkirmishUnitEntity:
		var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
		var unit_owner: int = target_unit.owner_player_id
		if unit_owner == 0 or unit_owner == player_id:
			return false
		if not is_hostile(player_id, unit_owner):
			return false
		return target_unit.is_alive()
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
		if target_building.is_natural_feature():
			# Completed natural bridges are not direct attack targets; they only
			# take non-targeted area/splash damage.
			return false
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
	if target is SkirmishUnitEntity:
		return TARGET_UNIT_RADIUS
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
	var pos: Vector3 = entity.position
	if not is_finite(pos.x) or not is_finite(pos.z):
		var center := Vector3(bounds.position.x + bounds.size.x * 0.5, pos.y, bounds.position.y + bounds.size.y * 0.5)
		entity.position = _clamp_to_bounds(center, inset)
		return true
	var clamped: Vector3 = _clamp_to_bounds(pos, inset)
	if clamped.x == pos.x and clamped.z == pos.z:
		return false
	entity.position = clamped
	return true


## Clamps every living unit, hero, worker, ship and animal resource node back
## inside the playable bounds. Called after every simulation tick so no move
## order, attack chase, worker route, push-out or wander can leave the map.
func enforce_world_bounds(use_spacing_bounds: bool = false) -> int:
	var moved: int = 0
	var bounds: Rect2 = get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return 0
	var unit_inset: float = clampf(MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	var unit_min_x: float = bounds.position.x + unit_inset
	var unit_max_x: float = bounds.end.x - unit_inset
	var unit_min_z: float = bounds.position.y + unit_inset
	var unit_max_z: float = bounds.end.y - unit_inset
	var units_already_inside: bool = false
	if use_spacing_bounds and _unit_spacing.has_unit_bounds():
		var unit_bounds: Rect2 = _unit_spacing.get_all_bounds()
		units_already_inside = (
			unit_bounds.position.x >= unit_min_x and unit_bounds.end.x <= unit_max_x
			and unit_bounds.position.y >= unit_min_z and unit_bounds.end.y <= unit_max_z
		)
	if not units_already_inside:
		for unit: SkirmishUnitEntity in _unit_entities:
			if unit == null or not is_instance_valid(unit):
				continue
			var pos: Vector3 = unit.position
			if not is_finite(pos.x) or not is_finite(pos.z):
				unit.position = _clamp_to_bounds(
					Vector3(bounds.position.x + bounds.size.x * 0.5, pos.y, bounds.position.y + bounds.size.y * 0.5),
					unit_inset
				)
				snap_unit_to_ground(unit)
				moved += 1
				continue
			if pos.x >= unit_min_x and pos.x <= unit_max_x and pos.z >= unit_min_z and pos.z <= unit_max_z:
				continue
			unit.position = Vector3(
				clampf(pos.x, unit_min_x, unit_max_x), pos.y, clampf(pos.z, unit_min_z, unit_max_z)
			)
			snap_unit_to_ground(unit)
			moved += 1
	var node_inset: float = clampf(RESOURCE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45)
	var node_min_x: float = bounds.position.x + node_inset
	var node_max_x: float = bounds.end.x - node_inset
	var node_min_z: float = bounds.position.y + node_inset
	var node_max_z: float = bounds.end.y - node_inset
	if not _bounds_new_resource_nodes.is_empty():
		# Trees/rocks/berry/fish/logs never move: validate each static node once
		# on registration and keep only moving animals for per-tick checks.
		for node: ResourceNodeEntity in _bounds_new_resource_nodes:
			if node == null or not is_instance_valid(node):
				continue
			if _entities.get(node.entity_id) != node:
				continue
			var node_kind: StringName = node.resource_kind
			if node_kind == &"sheep" or node_kind == &"deer" or node_kind == &"boar":
				if not _bounds_dynamic_resource_nodes.has(node):
					_bounds_dynamic_resource_nodes.append(node)
				continue
			if node.has_meta(&"world_bounds_checked"):
				continue
			if _enforce_resource_node_bounds(
				node, bounds, node_kind,
				node_inset, node_min_x, node_max_x, node_min_z, node_max_z
			):
				moved += 1
			node.set_meta(&"world_bounds_checked", true)
		_bounds_new_resource_nodes.clear()
	var dynamic_count: int = _bounds_dynamic_resource_nodes.size()
	for dynamic_index: int in range(dynamic_count):
		var dynamic_node: ResourceNodeEntity = _bounds_dynamic_resource_nodes[dynamic_index]
		if dynamic_node == null or not is_instance_valid(dynamic_node):
			continue
		var dynamic_kind: StringName = dynamic_node.resource_kind
		if dynamic_kind == &"sheep" and dynamic_node.is_carried():
			continue
		if _enforce_resource_node_bounds(
			dynamic_node, bounds, dynamic_kind,
			node_inset, node_min_x, node_max_x, node_min_z, node_max_z
		):
			moved += 1
	return moved


## Clamps one resource node into the playable bounds, re-grounds moved nodes
## and returns true when its position changed.
func _enforce_resource_node_bounds(
	node: ResourceNodeEntity, bounds: Rect2, node_kind: StringName,
	node_inset: float, node_min_x: float, node_max_x: float,
	node_min_z: float, node_max_z: float
) -> bool:
	var node_pos: Vector3 = node.position
	if not is_finite(node_pos.x) or not is_finite(node_pos.z):
		node.position = _clamp_to_bounds(
			Vector3(bounds.position.x + bounds.size.x * 0.5, node_pos.y, bounds.position.y + bounds.size.y * 0.5),
			node_inset
		)
	elif (
		node_pos.x < node_min_x or node_pos.x > node_max_x
		or node_pos.z < node_min_z or node_pos.z > node_max_z
	):
		node.position = Vector3(
			clampf(node_pos.x, node_min_x, node_max_x), node_pos.y, clampf(node_pos.z, node_min_z, node_max_z)
		)
	else:
		return false
	var node_y: float = get_water_level() if node_kind == &"fish" else _ground_height_at(node.position.x, node.position.z)
	node.position = Vector3(node.position.x, node_y, node.position.z)
	if node_kind == &"sheep":
		node.set_home_position(node.position)
	return true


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


func _find_naval_spawn_near_building(building: BuildingEntity) -> Vector3:
	return _placement_service.find_naval_spawn_near_building(building)


func _find_spawn_position(building: BuildingEntity) -> Vector3:
	return _placement_service.find_spawn_position(building)


func _is_spawn_candidate_free(candidate: Vector3) -> bool:
	return _placement_service.is_spawn_candidate_free(candidate)
