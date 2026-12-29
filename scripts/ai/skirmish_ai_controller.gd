class_name SkirmishAiController
extends Node
## Intent-only skirmish AI controller for one configured player slot.
##
## The controller never mutates state directly: every order goes through the
## same public SkirmishWorld.request_* intents available to human players, so
## costs, ownership, population and placement rules are enforced equally.
## Decisions run after a short opening delay and then once per second.

const PlacementPlannerScript = preload("res://scripts/ai/ai_placement_planner.gd")
const NavalCrossingScript = preload("res://scripts/ai/ai_naval_crossing.gd")
const HeroBehaviorScript = preload("res://scripts/ai/ai_hero_behavior.gd")
const CombatStrategyScript = preload("res://scripts/ai/ai_combat_strategy.gd")
const EconomyPlannerScript = preload("res://scripts/ai/ai_economy_planner.gd")
const ConstructionPlannerScript = preload("res://scripts/ai/ai_construction_planner.gd")
const ProductionPlannerScript = preload("res://scripts/ai/ai_production_planner.gd")
const INITIAL_DELAY_SECONDS: float = 2.0
const DECISION_INTERVAL_SECONDS: float = 1.0
const ATTACK_INTERVAL_SECONDS: float = 4.0
## Upper bound on decision steps replayed in one advance() call after a hitch.
const MAX_CATCHUP_DECISIONS: int = 2
## Deterministic phase slots so multiple AIs do not decide/attack/convert on
## the same simulation tick. The default AI slot (player 2) stays at phase 0.
const STAGGER_SLOTS: int = 8
const STAGGER_BASE_PLAYER_ID: int = 2
const MAX_WORKERS: int = 6
const TARGET_WORKERS: int = 4
const MIN_ATTACK_ARMY: int = 5
const MIN_ARMY_BEFORE_SAVING: int = 2
## Field army the AI keeps training even while banking resources for the next
## age/structure so it can threaten an idle opponent instead of hoarding.
const ARMY_GOAL_DURING_SAVE: int = 6
const MAX_QUEUE_PER_BUILDING: int = 2
const PLACEMENT_RADII: Array[float] = [1.5, 4.0, 6.5, 9.5, 13.0, 17.0, 21.0, 26.0]
const PLACEMENT_ANGLE_STEPS: int = 24
## Extra clear metres the AI leaves between its building footprints. World
## placement allows a 0.4 m gap; two tiles of breathing room keeps the AI base
## readable and leaves walkable aisles between structures.
const AI_BUILDING_SPACING_GAP: float = 2.2
const DRILL_INTERVAL_SECONDS: float = 12.0
const DRILL_RETRY_SECONDS: float = 1.0
## Keep the opening Builder farming/constructing for a while before the first
## drill consumes it; still well before the 250 s drill coverage window.
const DRILL_OPENING_DELAY_SECONDS: float = 140.0
## Core economy structures that must not be starved by optional Workers/army.
const CORE_ECONOMY_GATE_IDS: Array[StringName] = [
	&"building.resource_camp", &"building.barracks", &"building.blacksmith",
	&"building.workshop", &"building.farm", &"building.field",
]
const MIN_WORKERS_FOR_DRILL: int = 3
const MIN_WORKERS_TO_KEEP: int = 2
const MIN_WORKERS_FOR_SPECIALIZATION: int = 2
const SPECIALIZATION_MINER: StringName = &"worker.miner"
const SPECIALIZATION_FARMER: StringName = &"worker.farmer"
const SPECIALIZATION_BUILDER: StringName = &"worker.builder"
const MAX_PRIESTS: int = 2
const CONVERSION_INTERVAL_SECONDS: float = 1.0
const PRIEST_UNIT_ID: StringName = &"unit.priest"
const MAX_TOWERS: int = 2
const WATCHTOWER_MIN_WOOD: int = 120
const WATCHTOWER_MIN_STONE: int = 80
## Technology/age decisions start after the opening economy is established so
## early scouting/specialization behaviour stays deterministic.
const RESEARCH_START_SECONDS: float = 14.0
const AGE_START_SECONDS: float = 14.0
## Small reserves the AI keeps when spending on research or an age advance.
const AGE_RESERVE_WOOD: int = 5
const AGE_RESERVE_GOLD: int = 5
## Food cushion kept above the next age's food cost (food-priced age advances).
const AGE_RESERVE_FOOD: int = 0
const RESEARCH_RESERVE_WOOD: int = 0
const RESEARCH_RESERVE_GOLD: int = 0
const RESEARCH_RESERVE_FOOD: int = 0
## Deterministic research priority; unavailable/locked techs are skipped.
const RESEARCH_PRIORITY: Array[StringName] = [
	&"tech.agriculture", &"tech.bronze_weapons", &"tech.toolmaking", &"tech.iron_weapons",
	&"tech.fletching", &"tech.bodkin_arrow", &"tech.masonry", &"tech.husbandry",
	&"tech.conscription", &"tech.scale_armor", &"tech.chain_mail", &"tech.hunting_tactics",
	&"tech.veteran_arms", &"tech.volley_tactics", &"tech.arms_mastery", &"tech.castle_engineering",
	&"tech.engineering_corps", &"tech.reinforced_transports", &"tech.armored_transports",
	&"tech.imperial_guard", &"tech.imperial_logistics", &"tech.imperial_administration",
]
const TOWER_TIER_IDS: Array[StringName] = [
	&"building.watchtower", &"building.guard_tower", &"building.ballista_tower",
	&"building.grand_bastion",
]

## Desired building counts in priority order (first affordable is started).
const BUILD_PLAN: Array[Dictionary] = [
	{"id": &"building.resource_camp", "count": 1},
	{"id": &"building.barracks", "count": 1},
	{"id": &"building.blacksmith", "count": 1},
	# Feudal passive-food core comes right after the age-required core and before
	# optional market/naval/military expansion so Farms/Fields are not starved.
	{"id": &"building.farm", "count": 1},
	{"id": &"building.field", "count": 1},
	{"id": &"building.market", "count": 1},
	{"id": &"building.archery_range", "count": 1},
	{"id": &"building.stable", "count": 1},
	# Workshop is required for Imperial and is also built on demand by the
	# age-required path once Castle is reached; keep it out of the early wood
	# race so Feudal Workers/army/Farm are not starved.
	{"id": &"building.workshop", "count": 1},
	{"id": &"building.dock", "count": 1},
	{"id": &"building.siege_foundry", "count": 1},
	{"id": &"building.command_post", "count": 1},
	{"id": &"building.university", "count": 1},
	{"id": &"building.tavern", "count": 1},
	{"id": &"building.healing_shrine", "count": 1},
	# Roster wave 2 additions come after the core economy/military plan so they
	# never starve it. Construction starts at most one site per decision cycle,
	# which bounds new building types started per cycle well below two.
	{"id": &"building.hunting_lodge", "count": 1},
	{"id": &"building.grand_armory", "count": 1},
	{"id": &"building.monastery", "count": 1},
	# Late optional forward rest fire (prerequisite Town Center): cheap healing
	# and vision post only started after the core economy/military plan.
	{"id": &"building.campfire", "count": 1},
]

const RESOURCE_KIND_ORDER: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
const FOOD_GATHER_THRESHOLD: int = 150
## Stone stock at which Miners may switch to off-role wood/food gathering.
const STONE_STOCK_GOAL: int = 150
const MAX_SHIPS: int = 4
## Deterministic economy upgrade preference (target age and cost validated by world).
const ECONOMY_UPGRADE_SOURCES: Array[StringName] = [
	&"building.farm", &"building.market", &"building.dock", &"building.reinforced_wall",
]
const MAX_NEW_BUILDING_TYPES_PER_CYCLE: int = 2
## Base ids of the tiered production buildings (Tier I -> Veteran -> Elite).
## The AI upgrades each constructed instance in place via the public
## request_upgrade_building intent when the next tier is age-unlocked,
## affordable, unlocks a currently trainable unit, and its queue is empty.
const PRODUCTION_TIER_BASE_IDS: Array[StringName] = [
	&"building.barracks", &"building.archery_range", &"building.stable",
]
## Roster wave 2 structures (bounded per decision cycle in construction).
const NEW_BUILDING_IDS: Array[StringName] = [
	&"building.farm", &"building.field", &"building.hunting_lodge", &"building.grand_armory",
	&"building.monastery",
]
## Passive-food Farms the AI starts as soon as they unlock (Feudal), before
## banking for food-priced age advances. AoE2-style farm economy: one farm in
## Feudal, a second once the Castle Age is reached.
const EARLY_FARMS_BY_AGE_ORDER: int = 2
const FARM_BUILDING_ID: StringName = &"building.farm"
## Worker-tended Field: one per AI base, tended by up to two idle workers.
const FIELD_BUILDING_ID: StringName = &"building.field"
const MAX_FIELD_TENDING_WORKERS: int = 2
## Passive-income conditions: Farms/Mills need own Fields in an 8 m aura and
## trade hubs need a living Trader or Merchant Cog trade network.
const TRADE_HUB_BUILDING_IDS: Array[StringName] = [
	&"building.market", &"building.bazaar", &"building.caravanserai",
]
const TRADER_SPECIALIZATION_ID: StringName = &"worker.trader"
const FARM_FIELD_AURA_MARGIN: float = 1.2
const AI_FIELDS_PER_FARM_GOAL: int = 4
## Population building "House" (+10 cap): added only near the pop cap, bounded.
const HOUSE_BUILDING_ID: StringName = &"building.house"
const MAX_AI_HOUSES: int = 4
const HOUSE_POPULATION_BUFFER: int = 4
## Nation-unique building slots in after the first core plan entries
## (Barracks, Resource Camp, Market, Dock) once its unlock age is reached and
## it is affordable, before optional late-plan and wave-2 structures.
const NATION_UNIQUE_PLAN_ANCHOR: StringName = &"building.blacksmith"
const DOCK_SHORE_RING_OFFSETS: Array[float] = [1.3, 1.8, 2.3, 2.8]
const DOCK_SHORE_ANGLE_STEPS: int = 16
const WARSHIP_IDS: Array[StringName] = [
	&"unit.war_galley", &"unit.scout_skiff", &"unit.ram_ship", &"unit.fire_ship",
	&"unit.ballista_galley", &"unit.turtle_ship", &"unit.flagship", &"unit.bombard_galleon",
]
## Armed trade ships the AI keeps afloat (trained only when the dock/shipyard lists them).
const MERCHANT_COG_ID: StringName = &"unit.merchant_cog"
const MAX_MERCHANT_COGS: int = 2
## Town Center assault gate: fighters pressure hostile armies first. They only
## switch to the enemy Town Center once a real assault force exists or the match
## has run long enough to force a conclusion (prevents 5-minute razes that leave
## both sides stuck in Feudal without a settlement heart to age from).
const TOWN_CENTER_ASSAULT_MIN_FIGHTERS: int = 8
const TOWN_CENTER_ASSAULT_SECONDS: float = 360.0
## Minimum match time before a permanently beaten AI (no Town Center, no
## Workers and at most one fighter) may concede to an Imperial opponent.
const CONCESSION_MIN_SECONDS: float = 480.0
## Land fighters farther than this from a building target first receive a
## routed move order (land-route planner), then attack once close; direct
## attack steering can stall at lakes/rivers between them and the structure.
const ATTACK_APPROACH_DISTANCE: float = 8.0
## Hero opening behavior (profile/stance independent). The nation hero holds a
## defensive post beside the Town Center (or first military/camp building) and
## only engages real incursions inside the home perimeter. It joins an attack
## wave only once ALL release conditions hold:
##   - match elapsed >= HERO_RELEASE_MIN_SECONDS
##   - own age order >= HERO_RELEASE_MIN_AGE_ORDER (2 = Feudal)
##   - at least HERO_RELEASE_MIN_ESCORTS living non-hero land fighters
##   - no hostile incursion inside the home perimeter
## Once released the hero travels with the army and is recalled to defend the
## base whenever the wave shrinks below escort strength or home is threatened.
const HERO_RELEASE_MIN_SECONDS: float = 180.0
const HERO_RELEASE_MIN_AGE_ORDER: int = 2
const HERO_RELEASE_MIN_ESCORTS: int = 3
const HERO_DEFENSE_POST_OFFSET: Vector3 = Vector3(-4.4, 0.0, -3.2)
const HERO_DEFENSE_HOLD_RADIUS: float = 2.0
const HERO_DEFENSE_THREAT_RADIUS: float = 12.0
const HERO_DEFENSE_LEASH_RADIUS: float = 18.0
const HERO_ESCORT_LEASH_RADIUS: float = 8.0
const HERO_ESCORT_JOIN_RADIUS: float = 10.0
const HERO_AHEAD_MARGIN: float = 3.0
const HERO_DEFENSE_POST_BUILDING_IDS: Array[StringName] = [
	&"building.barracks", &"building.archery_range", &"building.stable",
	&"building.workshop", &"building.siege_foundry", &"building.command_post",
]
## Tactical integration tuning (pure policy thresholds; profile supplies the
## strategic weights/timings/retreat thresholds).
const RETREAT_REGROUP_SECONDS: float = 6.0
const SITE_CONTEST_MIN_AGE_ORDER: int = 2
const SITE_CONTEST_MAX_SQUAD: int = 3
const SITE_CONTEST_SAFETY_FACTOR: float = 0.9
const REPAIR_RETRY_SECONDS: float = 2.0
const REPAIR_SAFE_THREAT_FACTOR: float = 0.75
const CANCEL_RETRY_SECONDS: float = 2.0
const ENEMY_MILITARY_NEAR_RADIUS: float = 6.5
const TRANSPORT_SHIP_ID: StringName = &"unit.transport_ship"
const TRANSPORT_CAPACITY_FALLBACK: int = 5
const CROSSING_LANDING_INSET: float = 1.4
const CROSSING_LANDING_ANGLE_STEPS: int = 24
const CROSSING_ARRIVE_DISTANCE: float = 1.8
const CROSSING_LOAD_WAIT_SECONDS: float = 10.0
const CROSSING_STUCK_SECONDS: float = 7.0
const CROSSING_STUCK_RESET_SECONDS: float = 18.0
const CROSSING_MAX_CANDIDATE_TRIES: int = 6

var _world: SkirmishWorld = null
var _player_id: int = 2
var _enabled: bool = true
var _elapsed: float = 0.0
var _decision_timer: float = 0.0
var _attack_timer: float = ATTACK_INTERVAL_SECONDS
var _attack_last_target_id: int = 0
var _attack_last_target_health: float = -1.0
var _attack_last_centroid: Vector3 = Vector3.INF
var _drill_timer: float = DRILL_INTERVAL_SECONDS
var _drill_rotation: int = 0
var _train_rotation: int = 0
## Per-building deterministic training rotation keyed by entity id:
## {"definition_id": StringName, "index": int}. Resets to the newest tier's
## first added unit whenever the building's tier definition changes.
var _building_train_rotations: Dictionary = {}
var _specialize_alternation: int = 0
var _ship_rotation: int = 0
var _dock_rush_active: bool = false
var _conversion_timer: float = CONVERSION_INTERVAL_SECONDS
var _home_position: Vector3 = Vector3.INF
var _threat_assessor: ThreatAssessor = null
## Set when a Town Center assault barely scratches the target's health; the AI
## stops feeding squads into a fortified settlement and banks for the next age.
var _tc_too_tough: bool = false
## True after the first attack wave commits; surviving/reinforcing fighters
## keep streaming to the same hostile target instead of idling below the wave
## size threshold.
var _assault_engaged: bool = false

# --- Profile-driven tactical brain (StrategicPlanner/ThreatAssessor/Counters) --
var _profile: AiProfileDefinition = null
var _planner: StrategicPlanner = null
var _last_plan: Dictionary = {}
var _last_threat_evaluation: Dictionary = {}
var _army_peak_value: float = 0.0
var _retreating: bool = false
var _retreat_cooldown: float = 0.0
var _last_morale_summary: Dictionary = {}
var _observed_enemy_entries: Array = []
var _site_target_site_id: StringName = &""
var _site_target_position: Vector3 = Vector3.INF
var _repair_timer: float = 0.0
var _cancel_prod_timer: float = 0.0
var _last_defend_point: Vector3 = Vector3.INF
## Island/sea crossing state machine (Dock -> transport -> embark -> land).
var _naval_crossing_needed: bool = false
var _crossing_phase: StringName = &""
var _crossing_ship_id: int = 0
var _crossing_phase_time: float = 0.0
var _crossing_stuck_time: float = 0.0
var _crossing_last_ship_position: Vector3 = Vector3.INF
var _crossing_home_water: Vector3 = Vector3.INF
var _crossing_home_land: Vector3 = Vector3.INF
var _crossing_target_water: Vector3 = Vector3.INF
var _crossing_target_land: Vector3 = Vector3.INF
var _crossing_candidate_index: int = 0
var _crossing_target_island: int = -1
var _crossing_candidates: Array[Dictionary] = []

# --- Per-tick world query cache (invalidated on tick start and mutations) ---
var _world_cache_valid: bool = false
var _cached_own_units: Array[SkirmishUnitEntity] = []
var _cached_own_buildings: Array[BuildingEntity] = []
var _cached_resource_nodes: Array[ResourceNodeEntity] = []
var _cached_hostile_ids: Array[int] = []
var _cached_hostile_units: Dictionary = {}
var _cached_hostile_buildings: Dictionary = {}
## True while _last_threat_evaluation matches the current world tick.
var _threat_evaluation_fresh: bool = false
## Placement search results (building_id -> Vector3) so one decision does not
## repeat the same ring scan for plan checks + build; aura/water-dependent
## entries are revalidated against live world context on read.
var _placement_cache: Dictionary = {}

# --- Extracted behavior modules (stateless over controller state) -----------
var _placement_planner: PlacementPlannerScript = null
var _naval_crossing: NavalCrossingScript = null
var _hero_behavior: HeroBehaviorScript = null
var _combat_strategy: CombatStrategyScript = null
var _economy_planner: EconomyPlannerScript = null
var _construction_planner: ConstructionPlannerScript = null
var _production_planner: ProductionPlannerScript = null


func _init() -> void:
	_placement_planner = PlacementPlannerScript.new(self)
	_naval_crossing = NavalCrossingScript.new(self)
	_hero_behavior = HeroBehaviorScript.new(self)
	_combat_strategy = CombatStrategyScript.new(self)
	_economy_planner = EconomyPlannerScript.new(self)
	_construction_planner = ConstructionPlannerScript.new(self)
	_production_planner = ProductionPlannerScript.new(self)




func configure(world: SkirmishWorld, player_id: int = 2, profile_id: StringName = &"") -> void:
	_world = world
	_player_id = player_id if player_id > 0 else 2
	var requested: StringName = profile_id
	if String(requested).is_empty() and _world != null and _world.has_method("get_ai_profile_id"):
		var raw_profile: Variant = _world.call("get_ai_profile_id")
		if raw_profile is StringName:
			requested = raw_profile as StringName
		elif raw_profile is String:
			requested = StringName(String(raw_profile))
	_profile = AiProfileCatalog.get_profile(requested)
	_planner = StrategicPlanner.new()
	_planner.configure(_profile, _player_id * 7919 + StrategicPlanner.DEFAULT_SEED)
	_last_plan = {}
	reset_timers()
	EventBus.publish(&"ai_profile_selected", {"player_id": _player_id, "profile_id": _planner.get_profile_id()})


func get_player_id() -> int:
	return _player_id


## Profile definition configured for this AI controller (never null after configure).
func get_profile() -> AiProfileDefinition:
	return _profile


## Configured profile id (e.g. &"ai_profile.turtle_defender").
func get_profile_id() -> StringName:
	return _profile.profile_id if _profile != null else &""


## Underlying deterministic strategic planner (profile/seed/plan state).
func get_planner() -> StrategicPlanner:
	return _planner


## Latest StrategicPlanner decision packet (empty before the first decision).
## Shallow copy: the controller only reads top-level keys, so nested rankings
## cannot corrupt its state, and polling avoids deep-copying every tick.
func get_last_plan() -> Dictionary:
	return _last_plan.duplicate()


func set_enabled(enabled: bool) -> void:
	_enabled = enabled


func is_enabled() -> bool:
	return _enabled


func reset_timers() -> void:
	_invalidate_world_cache()
	_placement_cache.clear()
	_threat_evaluation_fresh = false
	_elapsed = 0.0
	var stagger: float = _stagger_fraction()
	_decision_timer = DECISION_INTERVAL_SECONDS * stagger
	_attack_timer = ATTACK_INTERVAL_SECONDS + stagger
	_attack_last_target_id = 0
	_attack_last_target_health = -1.0
	_attack_last_centroid = Vector3.INF
	_drill_timer = DRILL_INTERVAL_SECONDS
	_drill_rotation = 0
	_train_rotation = 0
	_building_train_rotations.clear()
	_specialize_alternation = 0
	_ship_rotation = 0
	_dock_rush_active = false
	_conversion_timer = CONVERSION_INTERVAL_SECONDS + stagger
	_home_position = Vector3.INF
	_threat_assessor = null
	_tc_too_tough = false
	_assault_engaged = false
	_last_plan = {}
	_last_threat_evaluation = {}
	_army_peak_value = 0.0
	_retreating = false
	_retreat_cooldown = 0.0
	_last_morale_summary = {}
	_observed_enemy_entries = []
	_site_target_site_id = &""
	_site_target_position = Vector3.INF
	_repair_timer = 0.0
	_cancel_prod_timer = 0.0
	_last_defend_point = Vector3.INF
	_reset_crossing_state()
	var camp: BuildingEntity = _get_own_town_center()
	if camp != null:
		_home_position = camp.global_position


## Advances AI timers/decisions by [param delta] seconds. Called by the world
## tick and directly by tests for deterministic stepping.
func advance(delta: float) -> void:
	if not _enabled or _world == null or delta <= 0.0 or not is_finite(delta):
		return
	if not _world.is_match_started() or _world.is_match_over():
		return
	_elapsed += delta
	if _elapsed <= INITIAL_DELAY_SECONDS:
		return
	# The world may have spawned/removed entities since the last AI tick; the
	# per-tick snapshot cache must never leak across ticks.
	_invalidate_world_cache()
	_threat_evaluation_fresh = false
	var active_delta: float = delta
	if _elapsed - delta < INITIAL_DELAY_SECONDS:
		active_delta = _elapsed - INITIAL_DELAY_SECONDS
	_decision_timer -= active_delta
	_attack_timer -= active_delta
	_drill_timer -= active_delta
	_retreat_cooldown = maxf(_retreat_cooldown - active_delta, 0.0)
	_repair_timer = maxf(_repair_timer - active_delta, 0.0)
	_cancel_prod_timer = maxf(_cancel_prod_timer - active_delta, 0.0)
	var iterations: int = 0
	while _decision_timer <= 0.0 and iterations < MAX_CATCHUP_DECISIONS:
		iterations += 1
		_decision_timer += DECISION_INTERVAL_SECONDS
		_run_economy_step()
		if _world.is_match_over():
			return
		_update_hero_behavior()
		if _world.is_match_over():
			return
		var saving_for_age: bool = _is_saving_for_age()
		var holding_building: bool = (
			not saving_for_age and _is_post_outpost() and _should_hold_for_building()
		)
		var holding_drill: bool = saving_for_age or holding_building
		if _drill_timer <= 0.0:
			if holding_drill:
				# Never convert a Worker away from an economy that is banking an
				# age advance or a core structure: the lost gatherer and drill
				# cost would delay the age bank.
				_drill_timer = DRILL_RETRY_SECONDS
			elif (
				not _is_post_outpost()
				and _elapsed < DRILL_OPENING_DELAY_SECONDS
			):
				_drill_timer = DRILL_RETRY_SECONDS
			elif _try_drill_worker():
				_drill_timer = DRILL_INTERVAL_SECONDS
			else:
				_drill_timer = DRILL_RETRY_SECONDS
		if _attack_timer <= 0.0:
			_attack_timer = maxf(_attack_timer + ATTACK_INTERVAL_SECONDS, ATTACK_INTERVAL_SECONDS)
			_run_attack_step()
			if _world.is_match_over():
				return
	if _decision_timer <= 0.0:
		# The catch-up cap was reached (long hitch): drop the remaining backlog
		# and resume the regular cadence on the next interval instead of
		# replaying stale decisions across subsequent ticks.
		_decision_timer = DECISION_INTERVAL_SECONDS
	_conversion_timer -= active_delta
	if _conversion_timer <= 0.0:
		_conversion_timer = CONVERSION_INTERVAL_SECONDS
		_run_conversion_step()


## Deterministic phase fraction in [0, 1) derived from the player id so
## multiple AI controllers spread their decision/attack/conversion work across
## ticks. The default AI player id (2) has phase 0 to preserve legacy timing.
func _stagger_fraction() -> float:
	var slot: int = posmod(_player_id - STAGGER_BASE_PLAYER_ID, STAGGER_SLOTS)
	return float(slot) / float(STAGGER_SLOTS)


## Drops the per-tick snapshot cache (called at tick start, on reset and after
## any request that can add/remove own units or buildings).
func _invalidate_world_cache() -> void:
	_world_cache_valid = false
	_cached_own_units.clear()
	_cached_own_buildings.clear()
	_cached_resource_nodes.clear()
	_cached_hostile_ids.clear()
	_cached_hostile_units.clear()
	_cached_hostile_buildings.clear()


func _ensure_world_cache() -> void:
	if _world_cache_valid or _world == null:
		return
	_world_cache_valid = true
	_cached_own_units = _world.get_units(_player_id)
	_cached_own_buildings = _world.get_buildings(_player_id)
	_cached_resource_nodes = _world.get_resource_nodes()
	var hostiles: Array[int] = _world.get_hostile_player_ids(_player_id)
	hostiles.sort()
	_cached_hostile_ids = hostiles
	for hostile_id: int in _cached_hostile_ids:
		_cached_hostile_units[hostile_id] = _world.get_units(hostile_id)
		_cached_hostile_buildings[hostile_id] = _world.get_buildings(hostile_id)


## Per-tick cached own alive units (do not mutate the returned array).
func _own_units() -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	return _cached_own_units


## Per-tick cached own alive buildings (do not mutate the returned array).
func _own_buildings() -> Array[BuildingEntity]:
	_ensure_world_cache()
	return _cached_own_buildings


## Per-tick cached alive resource nodes (do not mutate the returned array).
func _resource_nodes() -> Array[ResourceNodeEntity]:
	_ensure_world_cache()
	return _cached_resource_nodes


## Per-tick cached alive units of a hostile player (do not mutate).
func _hostile_units(hostile_id: int) -> Array[SkirmishUnitEntity]:
	_ensure_world_cache()
	var cached: Variant = _cached_hostile_units.get(hostile_id)
	if cached is Array:
		return cached as Array[SkirmishUnitEntity]
	var empty: Array[SkirmishUnitEntity] = []
	return empty


## Per-tick cached alive buildings of a hostile player (do not mutate).
func _hostile_buildings(hostile_id: int) -> Array[BuildingEntity]:
	_ensure_world_cache()
	var cached: Variant = _cached_hostile_buildings.get(hostile_id)
	if cached is Array:
		return cached as Array[BuildingEntity]
	var empty: Array[BuildingEntity] = []
	return empty


## Latest strategic planner stance (`attack`/`defend`/`retreat`/`build_up`).
func get_planned_stance() -> StringName:
	return _last_plan.get("stance", &"build_up") as StringName


## Latest assessed home threat level (0..1, ThreatAssessor).
func get_assessed_threat_level() -> float:
	return float(_last_threat_evaluation.get("threat_level", 0.0))


func _ensure_threat_assessor() -> ThreatAssessor:
	if _threat_assessor == null:
		_threat_assessor = ThreatAssessor.new()
		_threat_assessor.configure(_player_id, {
			"smoothing": 1.0,
			"publish_enabled": false,
			"threat_radius": HERO_DEFENSE_LEASH_RADIUS + HERO_DEFENSE_THREAT_RADIUS,
			"hotspot_radius": HERO_DEFENSE_THREAT_RADIUS,
		})
	return _threat_assessor


## Evaluates home threat via the shared ThreatAssessor and caches hotspots.
func _evaluate_home_threat() -> Dictionary:
	if _world == null:
		return {}
	var assessor: ThreatAssessor = _ensure_threat_assessor()
	_last_threat_evaluation = assessor.evaluate_world(_world, _hostile_player_ids())
	_threat_evaluation_fresh = true
	return _last_threat_evaluation


func _is_enemy_observed(unit: SkirmishUnitEntity) -> bool:
	if unit == null or not unit.is_alive():
		return false
	if _world == null:
		return false
	if _world.is_fog_enabled() and _world.has_method("is_entity_visible_to"):
		return bool(_world.is_entity_visible_to(_player_id, unit))
	return true


## Builds the deterministic StrategicPlanner state snapshot from public world
## queries. Enemy entries fed to counter-production are restricted to observed
## (fog-visible) hostile units; own army includes resolved morale/health.
func _build_planner_state() -> Dictionary:
	# get_player_resources returns a fresh snapshot dictionary we may extend.
	var resources: Dictionary = _world.get_player_resources(_player_id)
	if _world.has_method("get_player_extended_resources"):
		var extended: Dictionary = _world.get_player_extended_resources(_player_id)
		for raw_kind: Variant in extended.keys():
			resources[raw_kind] = extended[raw_kind]
	var morale_enabled: bool = _world.is_combat_morale_enabled()
	var resolver: SkirmishCombatResolver = _world.get_combat_resolver()
	var own_army: Array = []
	var own_value: float = 0.0
	var own_worker_count: int = 0
	for unit: SkirmishUnitEntity in _own_units():
		if unit == null or not unit.is_alive():
			continue
		if unit.is_worker():
			if not unit.is_naval():
				own_worker_count += 1
			continue
		if unit.is_naval():
			continue
		var definition: UnitDefinition = unit.definition
		var unit_id: StringName = definition.unit_id if definition != null else &""
		var morale_value: float = 100.0
		var morale_state: StringName = MoraleRules.STATE_STEADY
		if morale_enabled and resolver != null:
			morale_value = resolver.get_morale(unit.entity_id)
			morale_state = resolver.get_morale_state(unit.entity_id)
		var entry: Dictionary = {
			"unit_id": unit_id,
			"role": definition.role if definition != null else &"",
			"value": ThreatAssessor.estimate_unit_value({"definition": definition}),
			"health_ratio": unit.get_health() / maxf(unit.get_max_health(), 1.0),
			"morale": morale_value, "state": morale_state,
			"position": unit.global_position,
			"is_siege": definition != null and definition.role == &"siege",
		}
		own_army.append(entry)
		own_value += float(entry["value"])
	_army_peak_value = maxf(_army_peak_value, own_value)
	_last_morale_summary = AiTacticsRules.summarize_army(own_army, morale_enabled)
	var enemy_units: Array = []
	var enemy_army: Array = []
	var enemy_buildings: Array = []
	var hostiles: Array[int] = _hostile_player_ids()
	var fog_visibility: bool = (
		_world.is_fog_enabled() and _world.has_method("is_entity_visible_to")
	)
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
			if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
				continue
			if fog_visibility and not bool(_world.is_entity_visible_to(_player_id, unit)):
				continue
			var definition: UnitDefinition = unit.definition
			var value: float = ThreatAssessor.estimate_unit_value({"definition": definition})
			var entry: Dictionary = {
				"unit_id": definition.unit_id if definition != null else &"",
				"definition": definition,
				"position": unit.global_position,
				"value": value,
			}
			enemy_units.append(entry)
			enemy_army.append({
				"unit_id": entry["unit_id"], "value": value, "position": unit.global_position,
			})
		for building: BuildingEntity in _hostile_buildings(hostile_id):
			if building == null or not building.is_alive() or building.definition == null:
				continue
			if fog_visibility and not bool(_world.is_entity_visible_to(_player_id, building)):
				continue
			enemy_buildings.append({
				"building_id": building.definition.building_id,
				"position": building.global_position,
				"is_fortification": _is_fortification_definition(building.definition),
			})
	# Read-only snapshot shared with CounterProduction; the planner never mutates it.
	_observed_enemy_entries = enemy_units
	var available_units: Array = []
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed() or building.definition == null or building.is_upgrading():
			continue
		for unit_id: StringName in building.definition.trains:
			if available_units.has(unit_id) or unit_id == PRIEST_UNIT_ID:
				continue
			if _world.is_unit_unlocked(_player_id, unit_id):
				available_units.append(unit_id)
	var next_age: AgeDefinition = _world.get_next_age_definition(_player_id)
	var required_buildings: Array = []
	if next_age != null:
		for required_id: StringName in next_age.required_buildings:
			required_buildings.append(required_id)
	var usable_resources: Dictionary = {}
	for kind: StringName in AiProfileDefinition.RESOURCE_KINDS:
		usable_resources[kind] = float(resources.get(kind, resources.get(String(kind), 0)))
	return {
		"time": _elapsed,
		"age_order": _own_age_order(),
		"resources": usable_resources,
		"can_advance_age": bool(_world.can_advance_age(_player_id).get("ok", false)),
		"advancing_age": _world.is_advancing_age(_player_id),
		"own_army": own_army,
		"enemy_units": enemy_units,
		"enemy_army": enemy_army,
		"enemy_buildings": enemy_buildings,
		"available_units": available_units,
		"available_buildings": _world.get_buildable_building_ids_for_player(_player_id),
		"age_required_buildings": required_buildings,
		"has_water": _world.has_water(),
		"threat": {
			"threat_level": float(_last_threat_evaluation.get("threat_level", 0.0)),
			"threats": _last_threat_evaluation.get("hotspots", []) as Array,
		},
		"own_base_position": _get_own_town_center_position(),
		"worker_count": own_worker_count,
		"army_start_value": _army_peak_value,
		"enemy_fortifications": 0,
	}


func _is_fortification_definition(definition: BuildingDefinition) -> bool:
	if definition == null:
		return false
	for token: String in ["tower", "wall", "bastion", "fort", "keep", "gate"]:
		if String(definition.building_id).contains(token):
			return true
	return false


## Re-evaluates home threat, builds the state snapshot and refreshes the
## deterministic planner decision packet (called once per AI decision).
func _refresh_strategic_plan() -> void:
	if _world == null or _planner == null or _profile == null:
		return
	_evaluate_home_threat()
	_last_plan = _planner.plan_tick(_build_planner_state())


func _run_economy_step() -> void:
	_refresh_strategic_plan()
	_update_naval_crossing_target()
	_run_naval_crossing_step()
	_assign_idle_workers()
	_assign_idle_boats()
	_assign_builders_to_unfinished()
	_try_rebuild_town_center()
	_try_concede_if_hopeless()
	_try_repair_damaged_building()
	_try_cancel_unsafe_assets()
	# Without a Town Center (and before a rebuild site exists) pause every optional
	# spend so resources accumulate for the rebuild instead of leaking into
	# ships/units/research.
	if _get_own_town_center() == null:
		return
	_try_age_progression()
	_assign_worker_specializations()
	if _try_start_dock_if_feudal():
		return
	# Extra Workers are queued before construction spends the wood pile so the
	# economy reaches its 5-6 Worker target before optional buildings.
	_try_train_workers_early()
	# Ocean/island maps with the enemy HQ on another island: hold optional
	# spending until a transport ship is queued/alive at the constructed Dock.
	if _naval_crossing_needed and _ensure_crossing_transport():
		return
	# Construction stays active while banking for an age advance: age costs are
	# food/gold while core structures are wood/stone, so blocking building here
	# deadlocked the military/age chain. Optional plan entries still preserve
	# the next age's cost reserve through _can_spend_preserving_age.
	_try_start_construction()
	_try_build_early_farms()
	_try_build_aura_field()
	if _needs_first_ship():
		_try_train_ships()
		return
	if _is_saving_for_merchant_cog():
		_try_train_ships()
		return
	var saving_required: bool = _is_saving_for_required_building()
	# _try_research preserves the next age's cost reserve internally; a too-tough
	# target also switches to economy/tech mode while a required structure is
	# pending. Otherwise required structures keep priority on the wood bank.
	if not saving_required or _tc_too_tough:
		_try_research()
	if not saving_required:
		_try_upgrade_production_buildings()
	# Units/workers keep training while banking for a required building: its
	# internal holding logic stops extra fighters once a small guard exists.
	_try_train_units()
	if not saving_required:
		_try_train_ships()
		_try_fortifications()
		_try_upgrade_economy_buildings()


## Holds optional spending while the first missing age-required building
## (Barracks/Blacksmith/Workshop chain) is still unaffordable so techs, towers
## and units cannot steal its wood/stone/gold.
func _is_saving_for_required_building() -> bool:
	var required_id: StringName = _required_building_for_next_age()
	if required_id == &"" or not _world.is_building_unlocked(_player_id, required_id):
		return false
	var resolved_id: StringName = _resolve_prerequisite_building(required_id)
	if resolved_id == &"":
		return false
	var definition: BuildingDefinition = _world.get_building_definition(resolved_id)
	if definition == null or not is_finite(_find_placement(resolved_id).x):
		return false
	return not _can_afford_cost(definition.get_cost(), _world.get_player_resources(_player_id))


## True while the AI should hold optional spending to afford the next age
## advance (once the economy is running and required buildings exist or are
## already under construction). Workers keep gathering/building in the meantime.
func _is_saving_for_age() -> bool:
	if _elapsed < AGE_START_SECONDS:
		return false
	var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
	if next_definition == null:
		return false
	# While an advance is already running, hold optional spending so the new age
	# starts with resources available for its first research/units.
	if _world.is_advancing_age(_player_id):
		return true
	for required_id: StringName in next_definition.required_buildings:
		if not _has_building_or_site(required_id):
			return false
	return true


## Allows at most one Castle-or-later research while the AI is saving for the
## next age, so late-age hoarding does not leave the technology tree untouched.
func _should_take_saving_research() -> bool:
	var age_definition: AgeDefinition = _world.get_current_age_definition(_player_id)
	if age_definition == null or age_definition.order < 3:
		return false
	return _world.get_researched_technologies(_player_id).is_empty()


## Starts an age advance once the next age is unlocked/affordable while keeping
## a small army reserve. Missing required buildings are handled by
## [method _required_building_for_next_age] via the construction plan.
func _try_age_progression() -> void:
	if _elapsed < AGE_START_SECONDS:
		return
	if _world.is_advancing_age(_player_id):
		return
	var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
	if next_definition == null:
		return
	for required_id: StringName in next_definition.required_buildings:
		if not _has_building_or_site(required_id):
			return
	var check: Dictionary = _world.can_advance_age(_player_id)
	if not bool(check.get("ok", false)):
		return
	var cost: Dictionary = _world.get_age_advance_cost(_player_id)
	var resources: Dictionary = _world.get_player_resources(_player_id)
	# Reserves only apply to resources the age actually charges, so a food-only
	# advance never stalls on a few missing gold/wood coins.
	if int(cost.get("wood", 0)) > 0 and int(resources.get("wood", 0)) - int(cost.get("wood", 0)) < AGE_RESERVE_WOOD:
		return
	if int(cost.get("gold", 0)) > 0 and int(resources.get("gold", 0)) - int(cost.get("gold", 0)) < AGE_RESERVE_GOLD:
		return
	if int(resources.get("stone", 0)) < int(cost.get("stone", 0)):
		return
	if int(cost.get("food", 0)) > 0 and int(resources.get("food", 0)) - int(cost.get("food", 0)) < AGE_RESERVE_FOOD:
		return
	_world.request_advance_age(_player_id)


## Starts the highest-priority available research the AI can afford while
## keeping a small reserve. Deterministic: fixed priority list, no randomness.
func _try_research() -> void:
	if _elapsed < RESEARCH_START_SECONDS:
		return
	if _world.get_active_research(_player_id) != &"":
		return
	var available: Array[StringName] = _world.get_available_research_ids(_player_id)
	if available.is_empty():
		return
	for tech_id: StringName in RESEARCH_PRIORITY:
		if not available.has(tech_id):
			continue
		var definition: TechnologyDefinition = _world.get_technology_definition(tech_id)
		if definition == null:
			continue
		var cost: Dictionary = definition.get_cost()
		var resources: Dictionary = _world.get_player_resources(_player_id)
		if int(resources.get("wood", 0)) - int(cost.get("wood", 0)) < RESEARCH_RESERVE_WOOD:
			continue
		if int(resources.get("stone", 0)) < int(cost.get("stone", 0)):
			continue
		if int(resources.get("gold", 0)) - int(cost.get("gold", 0)) < RESEARCH_RESERVE_GOLD:
			continue
		if int(resources.get("food", 0)) - int(cost.get("food", 0)) < RESEARCH_RESERVE_FOOD:
			continue
		if not _can_spend_preserving_age(cost):
			# A heavily fortified target switches the AI to economy/tech mode:
			# its first research may dip into the age bank, then the age reserve
			# applies again so repeated techs never stall the Castle/Imperial bank.
			# Castle-or-later saving allows at most one fallback research when
			# no technology has completed yet (no idle hoarding tech tree).
			var fallback_research: bool = (
				(_tc_too_tough and _world.get_researched_technologies(_player_id).is_empty())
				or _should_take_saving_research()
			)
			if not fallback_research:
				continue
		if bool(_world.request_research(_player_id, tech_id).get("ok", false)):
			return


## First required building of the next age that has neither a completed
## building nor a construction site yet, or &"" when none is missing.
func _required_building_for_next_age() -> StringName:
	var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
	if next_definition == null:
		return &""
	for required_id: StringName in next_definition.required_buildings:
		if not _has_building_or_site(required_id):
			return required_id
	return &""


func _has_building_or_site(building_id: StringName) -> bool:
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if family.is_empty():
		family.append(building_id)
	for building: BuildingEntity in _own_buildings():
		if building.definition != null and family.has(building.definition.building_id):
			return true
	return false


func _run_attack_step() -> void:
	return _combat_strategy._run_attack_step()


func _handle_attack_ships(ships: Array[int]) -> void:
	return _combat_strategy._handle_attack_ships(ships)


## Current summed combat value of living non-worker land fighters/heroes.
func _current_army_value() -> float:
	return _combat_strategy._current_army_value()


## Sends the land army back toward the home regroup point, ending the assault.
func _execute_retreat(
	fighter_ids: Array[int], hero_ids: Array[int], plan: Dictionary, home_position: Vector3
) -> void:
	return _combat_strategy._execute_retreat(fighter_ids, hero_ids, plan, home_position)


## Highest-threat enemy hotspot near the home base/buildings (empty when no
## hostile force is threatening home).
func _pick_home_defend_hotspot(home_position: Vector3) -> Dictionary:
	return _combat_strategy._pick_home_defend_hotspot(home_position)


## Home defense: engages the nearest visible hostile in a home hotspot when it
## is inside the defend leash, otherwise holds/regroups at the defend point.
func _execute_home_defense(
	fighter_ids: Array[int], home_position: Vector3, hotspot: Dictionary
) -> void:
	return _combat_strategy._execute_home_defense(fighter_ids, home_position, hotspot)


func _pick_home_defense_target(hotspot: Dictionary) -> SkirmishUnitEntity:
	return _combat_strategy._pick_home_defense_target(hotspot)


## Sends a small fighter squad to contest the highest-priority neutral/hostile/
## contested capture site after Feudal when home is safe. Never runs while an
## attack wave is actively engaging; deterministic nearest-first squad pick.
func _try_contest_capture_site(
	fighter_ids: Array[int], home_position: Vector3, threat_level: float
) -> void:
	return _combat_strategy._try_contest_capture_site(fighter_ids, home_position, threat_level)


## Requests a shared combat stance when the world exposes request_set_stance;
## legacy worlds without the stance API silently ignore the request.
func _request_combat_stance(unit_ids: Array[int], stance: StringName) -> bool:
	return _combat_strategy._request_combat_stance(unit_ids, stance)


## Planar centroid of the given living fighter ids (for approach checks).
func _fighters_centroid(fighter_ids: Array[int]) -> Vector3:
	return _combat_strategy._fighters_centroid(fighter_ids)


# --- Nation hero opening posture (defend home, release with an escort) ------

func _is_hero_unit(unit: SkirmishUnitEntity) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if _world != null and _world.has_method("is_hero_unit"):
		return bool(_world.is_hero_unit(unit))
	return bool(unit.get_meta(&"is_hero", false))


## Entity ids of this AI's living nation hero (empty when heroes are disabled,
## the hero is dead, or it has not spawned).
func _hero_unit_ids() -> Array[int]:
	return _hero_behavior._hero_unit_ids()


## Living non-hero land fighters available to regular attack waves.
func _army_fighter_ids() -> Array[int]:
	return _hero_behavior._army_fighter_ids()


## Pure release-rule predicate (profile/stance independent): the hero may join
## an attack wave only after the time threshold, the required age, enough
## non-hero escorts, and never while the home perimeter is under incursion.
static func is_hero_release_allowed(
	elapsed_seconds: float,
	own_age_order: int,
	escort_count: int,
	home_threatened: bool
) -> bool:
	if home_threatened:
		return false
	if elapsed_seconds < HERO_RELEASE_MIN_SECONDS:
		return false
	if own_age_order < HERO_RELEASE_MIN_AGE_ORDER:
		return false
	return escort_count >= HERO_RELEASE_MIN_ESCORTS


func _own_age_order() -> int:
	if _world == null:
		return 0
	var age_service: AgeService = _world.get_age_service()
	if age_service != null:
		return age_service.get_current_age_order(_player_id)
	var definition: AgeDefinition = _world.get_current_age_definition(_player_id)
	return definition.order if definition != null else 0


## True when the hero may currently join the regular attack squad with escorts.
func _should_commit_hero_to_attack(army_ids: Array[int] = []) -> bool:
	return _hero_behavior._should_commit_hero_to_attack(army_ids)


## Defensive post beside the Town Center, else the first constructed military
## building, else any own building, else the recorded home position.
func get_hero_defense_post_position() -> Vector3:
	return _hero_behavior.get_hero_defense_post_position()


func _hero_defended_points(post: Vector3) -> Array[Vector3]:
	return _hero_behavior._hero_defended_points(post)


## Nearest hostile unit inside the home perimeter (via the shared
## [ThreatAssessor] hotspots), restricted to the hero's defensive leash so the
## opening hero never chases across the map.
func _find_hero_defense_target(post: Vector3) -> SkirmishUnitEntity:
	return _hero_behavior._find_hero_defense_target(post)


## Holds the hero at its defensive post and engages real home incursions within
## the defensive leash. Never chases a target beyond the home perimeter.
func _assign_hero_defense(hero_ids: Array[int] = []) -> void:
	return _hero_behavior._assign_hero_defense(hero_ids)


## Per-decision hero posture driver: defend home until released, then keep the
## hero glued to the army so it never travels alone or ahead.
func _update_hero_behavior() -> void:
	return _hero_behavior._update_hero_behavior()


## AI relic policy: if a relic pickup lies within [constant
## HeroRpgRules.AI_RELIC_SEEK_RADIUS] of the hero, no hostile incursion is
## active at home and the hero is not fighting, move toward it (or hold still
## while already in pickup range so the world channel completes). Returns true
## when the relic policy handled the hero this decision.
func _try_ai_hero_relic_pickup(hero_ids: Array[int]) -> bool:
	return _hero_behavior._try_ai_hero_relic_pickup(hero_ids)


func _hero_has_escort(hero_id: int, army_ids: Array[int]) -> bool:
	return _hero_behavior._hero_has_escort(hero_id, army_ids)


func _hero_should_stay_with_army(hero_id: int, army_ids: Array[int]) -> bool:
	return _hero_behavior._hero_should_stay_with_army(hero_id, army_ids)


func _hero_is_ahead_of_army(hero_position: Vector3, army_centroid: Vector3) -> bool:
	return _hero_behavior._hero_is_ahead_of_army(hero_position, army_centroid)


func _order_hero_regroup(hero_id: int, army_ids: Array[int]) -> void:
	return _hero_behavior._order_hero_regroup(hero_id, army_ids)


## Sorted active hostile ids for this AI (empty when none remain), cached for
## the current AI tick.
func _hostile_player_ids() -> Array[int]:
	if _world == null:
		return []
	_ensure_world_cache()
	return _cached_hostile_ids


## True once the AI has an assault force or late-match fallback timer to raze a
## Town Center; before that fighters only fight hostile military units.
func _can_assault_town_center() -> bool:
	return _combat_strategy._can_assault_town_center()


## Warships prefer hostile ships; once the assault gate opens they strike the
## enemy Town Center, then the nearest other hostile building.
func _pick_naval_attack_target() -> Node3D:
	return _combat_strategy._pick_naval_attack_target()


## True when every hostile player has only a Town Center (or nothing) left and
## no military unit: pre-gate armies may then finish a defenseless opponent.
func _hostiles_defenseless(hostiles: Array[int]) -> bool:
	return _combat_strategy._hostiles_defenseless(hostiles)


func _pick_attack_target() -> Node3D:
	return _combat_strategy._pick_attack_target()


## Specializes AI Workers deterministically once at least two exist: first the
## Miner, second the Farmer, third the Builder (with 3+ Workers), then
## alternating Farmer/Miner for every further Worker. Free and non-destructive.
func _assign_worker_specializations() -> void:
	return _economy_planner._assign_worker_specializations()


## Budget guard: never let a specialization fee eat into a resource total
## that already covers the next age's requirement, and pause new fees while an
## age advance is running (so the new age starts with its stock intact).
func _should_defer_specialization_fee(spec_id: StringName) -> bool:
	return _economy_planner._should_defer_specialization_fee(spec_id)


func _next_specialization_id(miner_count: int, farmer_count: int, builder_count: int) -> StringName:
	return _economy_planner._next_specialization_id(miner_count, farmer_count, builder_count)


## Naval workers (fishing boats) only ever take fish nodes; fish deliver to any
## food drop-off (Dock/Town Center) through the normal worker service.
func _assign_idle_boats() -> void:
	return _economy_planner._assign_idle_boats()


func _assign_idle_workers() -> void:
	return _economy_planner._assign_idle_workers()


## Field need: every own Farm/Mill needs at least one own completed Field in its
## 8 m aura to pay passive food at all, so one is started as soon as affordable.
## Beyond that, Fields stay an optional Outpost+ economy add-on (post-Outpost,
## one research done, wood surplus) capped per income farm.
func _ai_wants_field_now() -> bool:
	return _economy_planner._ai_wants_field_now()


func _count_own_trade_hubs() -> int:
	return _economy_planner._count_own_trade_hubs()


func _count_own_traders() -> int:
	return _economy_planner._count_own_traders()


func _count_own_income_farms() -> int:
	return _economy_planner._count_own_income_farms()


func _own_field_snapshots() -> Array[Dictionary]:
	return _economy_planner._own_field_snapshots()


## First completed own Farm/Mill with zero own Fields in its aura per the
## world's authoritative passive condition query (null when all are covered).
func _first_uncovered_income_farm() -> BuildingEntity:
	return _economy_planner._first_uncovered_income_farm()


func _count_own_fields_in_income_auras() -> int:
	return _economy_planner._count_own_fields_in_income_auras()


## True when [param target_id] is a living constructed own Field (a worker whose
## gather/deliver target is a field is employed, not idle).
func _is_tended_field_target(target_id: int) -> bool:
	return _economy_planner._is_tended_field_target(target_id)


## Remaining tending slots per ready own Field entity_id (max 2 each).
func _ready_field_slots() -> Dictionary:
	return _economy_planner._ready_field_slots()


func _assign_worker_to_field(worker: SkirmishUnitEntity, field_slots: Dictionary) -> bool:
	return _economy_planner._assign_worker_to_field(worker, field_slots)


## Moves one gatherer off an over-staffed kind onto [param kind] when its
## specialization permits it, so stone/gold keep flowing as the plan advances.
func _rebalance_gatherer(
	kind: StringName, assigned: Dictionary, desired: Dictionary, nodes: Array[ResourceNodeEntity]
) -> bool:
	return _economy_planner._rebalance_gatherer(kind, assigned, desired, nodes)


func _desired_worker_distribution(worker_count: int) -> Dictionary:
	return _economy_planner._desired_worker_distribution(worker_count)


## True while the next planned core economy building (Workshop/Farm/Field) is
## still unaffordable, so optional Workers/army do not consume its wood budget.
func _core_economy_building_pending_unaffordable() -> bool:
	return _economy_planner._core_economy_building_pending_unaffordable()


## Wood stock needed for the next pending building (or a small farm/worker
## cushion when no site is pending) so extra food gatherers only appear once
## wood construction is covered.
func _pending_wood_need() -> int:
	return _economy_planner._pending_wood_need()


## Gold stock the AI gathers towards: enough for the next age's gold cost, or
## a Castle-era reserve while still in the early ages (Castle needs 70 gold).
func _gold_stock_goal() -> int:
	return _economy_planner._gold_stock_goal()


## Ensures gatherers target every low Worker-cost resource (wood and/or food
## for the nation mix) while the AI grows toward its worker target. Shifts
## slots from overstaffed donors without taking the last gatherer of another
## needed cost resource; no-op for legacy worlds, covered resources, or maps
## without that node kind.
func _prioritize_worker_cost_gatherer(
	desired: Dictionary, worker_count: int, resources: Dictionary
) -> Dictionary:
	return _economy_planner._prioritize_worker_cost_gatherer(desired, worker_count, resources)


## Picks a donor slot for [param target_kind]: prefers a kind with spare
## gatherers, then any gatherer that is not the last one covering a low cost
## resource; empty when every slot is already essential.
func _pick_worker_cost_donor(
	desired: Dictionary, cost: Dictionary, resources: Dictionary, target_kind: StringName
) -> StringName:
	return _economy_planner._pick_worker_cost_donor(desired, cost, resources, target_kind)


## Food stock the AI gathers towards: the base threshold, raised to the next
## age's food cost while an advance is ahead (food-priced ages).
func _food_stock_goal() -> int:
	return _economy_planner._food_stock_goal()


## True while the next age costs food and the required buildings exist or are
## under construction, so only the stockpile itself is still missing.
func _is_saving_for_next_age_food() -> bool:
	return _economy_planner._is_saving_for_next_age_food()


## True when a Miner's supported resources (gold/stone) are both at or above
## their stock goals, so the Miner may help with off-role wood/food gathering.
func _specialty_saturated(spec_def: WorkerSpecializationDefinition) -> bool:
	return _economy_planner._specialty_saturated(spec_def)


func _specialty_supports_kind(spec_def: WorkerSpecializationDefinition, kind: StringName) -> bool:
	return _economy_planner._specialty_supports_kind(spec_def, kind)


func _pick_needed_kind(
	worker: SkirmishUnitEntity,
	assigned: Dictionary,
	desired: Dictionary,
	nodes: Array[ResourceNodeEntity]
) -> StringName:
	return _economy_planner._pick_needed_kind(worker, assigned, desired, nodes)


## Specialty-matched node preference: picks the supported kind (Farmers: wood
## or food; Miners: stone/gold; Builders: none) that is most behind target.
## Returns &"" when no supported kind has a deficit so general deficit logic
## can still fill other slots with the worker.
func _pick_specialty_kind(
	spec_def: WorkerSpecializationDefinition,
	assigned: Dictionary,
	desired: Dictionary,
	nodes: Array[ResourceNodeEntity]
) -> StringName:
	return _economy_planner._pick_specialty_kind(spec_def, assigned, desired, nodes)


## Resource category used for AI worker planning: trees map to their gathered
## kind (wood) and all food-yielding nodes collapse into `food`.
func _gather_category(node: ResourceNodeEntity) -> StringName:
	return _economy_planner._gather_category(node)


func _node_matches_kind(node: ResourceNodeEntity, kind: StringName) -> bool:
	return _economy_planner._node_matches_kind(node, kind)


## True when [param node] is a live sheep owned by a player hostile to the AI.
## Neutral/own/allied live sheep and every carcass stay valid gather targets.
func _is_hostile_owned_live_sheep(node: ResourceNodeEntity) -> bool:
	return _economy_planner._is_hostile_owned_live_sheep(node)


func _has_node_of_kind(nodes: Array[ResourceNodeEntity], kind: StringName) -> bool:
	return _economy_planner._has_node_of_kind(nodes, kind)


func _pick_node_of_kind(
	nodes: Array[ResourceNodeEntity], kind: StringName, from: Vector3
) -> ResourceNodeEntity:
	return _economy_planner._pick_node_of_kind(nodes, kind, from)


func _nearest_node_matching(
	nodes: Array[ResourceNodeEntity], kinds: Array[StringName], from: Vector3
) -> ResourceNodeEntity:
	return _economy_planner._nearest_node_matching(nodes, kinds, from)


func _assign_builders_to_unfinished() -> void:
	return _construction_planner._assign_builders_to_unfinished()


## Feudal naval milestone: once a Dock is unlocked and the map has a lake with
## a valid shoreline spot, start one Dock before optional saving/plans. Returns
## true while the AI is actively rushing its Dock chain (prerequisite + Dock)
## so optional spending does not starve the reserved resources.
## Opportunistic Feudal dock: starts only when no other site is unfinished,
## never while an age is being banked/advanced, and never ahead of age-required
## Barracks/Blacksmith once those exist. If the Dock's own prerequisite
## (Resource Camp) had to be started first, the AI holds optional
## spending until the Dock exists so the naval opening is not starved.
func _try_start_dock_if_feudal() -> bool:
	return _construction_planner._try_start_dock_if_feudal()


## Feudal farm economy: once Farms unlock, starts passive-food Farms (one in
## Feudal, a second from Castle on, derived from the current age order) while
## no site is unfinished, even while food for the next age is being banked.
## Returns true only when a new Farm site was actually started.
func _try_build_early_farms() -> bool:
	return _construction_planner._try_build_early_farms()


## Ensures every completed Farm/Mill has an own completed Field inside its
## 8 m Field aura so its passive food is active. Same "no unfinished site"
## pacing guard as early Farms; placement prefers the aura ring.
func _try_build_aura_field() -> bool:
	return _construction_planner._try_build_aura_field()


## Rebuilds a destroyed Town Center at the recorded home position (age advances,
## worker training and drop-off require it). Called before age-saving returns so
## the AI can recover even while it was banking for an age.
func _try_rebuild_town_center() -> void:
	return _construction_planner._try_rebuild_town_center()


func _try_start_construction() -> void:
	return _construction_planner._try_start_construction()


## True when the AI is within [constant HOUSE_POPULATION_BUFFER] of its
## population cap, has not reached [constant MAX_AI_HOUSES] Houses/sites and
## can build the data-driven +population_bonus House. Deterministic.
func _ai_wants_house_now() -> bool:
	return _construction_planner._ai_wants_house_now()


func _try_start_building(builder: SkirmishUnitEntity, building_id: StringName) -> bool:
	return _construction_planner._try_start_building(builder, building_id)


## True when the AI's current resources afford [param building_id]'s cost.
func _can_afford_building(building_id: StringName) -> bool:
	return _construction_planner._can_afford_building(building_id)


## Resolves [param building_id] to the first missing prerequisite (recursively,
## definition order) so the AI completes prerequisites before their dependent,
## or [param building_id] itself when every prerequisite is already completed.
## Returns &"" while a needed prerequisite is not yet age/nation unlocked or
## the world does not expose prerequisite queries (pre-enforcement worlds).
func _resolve_prerequisite_building(building_id: StringName) -> StringName:
	return _construction_planner._resolve_prerequisite_building(building_id)


## Fortification priorities after economy/military: upgrade own Watchtowers /
## Guard Towers in place when affordable, then add a Watchtower (max 2) once a
## constructed Barracks or Archery Range exists and resources are plentiful.
## The AI never builds walls, so it can never wall in its own units.
func _try_fortifications() -> void:
	return _construction_planner._try_fortifications()


func _try_upgrade_towers() -> bool:
	return _construction_planner._try_upgrade_towers()


## Upgrades completed economy buildings through their authored chain
## (farm->mill, market->bazaar, dock->shipyard, reinforced_wall->great_wall)
## when the target age is unlocked and resources are affordable. One upgrade
## per decision cycle keeps spending deterministic and bounded.
func _try_upgrade_economy_buildings() -> bool:
	return _construction_planner._try_upgrade_economy_buildings()


## True when [param building_id] belongs to one of the tiered production
## building families (base, Veteran or Elite tier).
func _is_tiered_production_building(building_id: StringName) -> bool:
	return _construction_planner._is_tiered_production_building(building_id)


## True when [param target_def] unlocks at least one unit for the AI's current
## age that [param current_def] cannot train yet, so the upgrade is worthwhile.
func _upgrade_unlocks_trainable_unit(
	current_def: BuildingDefinition, target_def: BuildingDefinition
) -> bool:
	return _construction_planner._upgrade_unlocks_trainable_unit(current_def, target_def)


## First candidate index unlocked by the building's current tier (relative to
## the previous tier's trains); base tier (or missing previous tier) starts at 0.
func _tier_added_start_index(
	definition: BuildingDefinition, candidates: Array[StringName]
) -> int:
	return _construction_planner._tier_added_start_index(definition, candidates)


## Upgrades one constructed Barracks / Archery Range / Stable in place to its
## next tier (Veteran/Elite) when the target is age-unlocked and affordable,
## unlocks a currently trainable unit, and the building's production queue is
## empty. Each building instance follows its own tier chain; one upgrade per
## decision cycle keeps spending deterministic and bounded (mirrors
## [method _try_upgrade_economy_buildings]).
func _try_upgrade_production_buildings() -> bool:
	return _construction_planner._try_upgrade_production_buildings()


func _try_build_extra_watchtower() -> bool:
	return _construction_planner._try_build_extra_watchtower()


func _count_towers() -> int:
	return _construction_planner._count_towers()


func _has_constructed_military_production() -> bool:
	return _construction_planner._has_constructed_military_production()


func _find_placement(building_id: StringName) -> Vector3:
	return _placement_planner._find_placement(building_id)


func _find_placement_uncached(building_id: StringName) -> Vector3:
	return _placement_planner._find_placement_uncached(building_id)


## Precomputes the OBBs of every own building once per placement search so the
## ring search does not re-query/re-build them for each candidate angle.
func _own_building_spacing_obbs() -> Array[Dictionary]:
	return _placement_planner._own_building_spacing_obbs()


## True when [param candidate] keeps at least [constant AI_BUILDING_SPACING_GAP]
## clear metres between its snapped footprint and every existing own building
## (including construction sites and the Town Center). Rotated walls/gates use
## their real OBB; ordinary buildings are axis-aligned at yaw 0.
func _ai_placement_has_spacing(
	building_id: StringName,
	candidate: Vector3,
	definition: BuildingDefinition,
	other_obbs: Array[Dictionary]
) -> bool:
	return _placement_planner._ai_placement_has_spacing(building_id, candidate, definition, other_obbs)


## First completed own building whose passive income depends on a Field aura.
func _first_own_field_aura_building() -> BuildingEntity:
	return _placement_planner._first_own_field_aura_building()


## Deterministic ring search around [param anchor] that stays inside
## [param aura_radius] (with footprint margin) and passes server placement checks.
func _find_placement_in_aura(anchor: Vector3, definition: BuildingDefinition, aura_radius: float) -> Vector3:
	return _placement_planner._find_placement_in_aura(anchor, definition, aura_radius)


## Samples shoreline rings around every still water body (main lake, each
## pond/oasis pool and every island coast on ocean/sea maps) and returns the
## nearest spot to the AI Town Center passing full placement validation.
func _find_dock_placement(definition: BuildingDefinition) -> Vector3:
	return _placement_planner._find_dock_placement(definition)


## Deterministic shoreline candidate points for every still water body: land
## points just outside the lake/pond edge, or just inside each island coast on
## ocean maps. The server still performs full placement validation.
func _dock_shore_candidates(map_definition: MapDefinition) -> Array[Vector2]:
	return _placement_planner._dock_shore_candidates(map_definition)


## Queues additional Workers before construction spends the wood stockpile.
## Opening behaviour is unchanged (same Worker queue order/costs).
func _try_train_workers_early() -> void:
	return _production_planner._try_train_workers_early()


func _try_train_units() -> void:
	return _production_planner._try_train_units()


## Trains Priests from a constructed Monastery (Castle age unlock) until the
## AI owns [constant MAX_PRIESTS] living or queued Priests and can afford one.
func _try_train_priest() -> void:
	return _production_planner._try_train_priest()


## Deterministic conversion tick (~1 s simulated): every living, ready AI Priest
## converts the nearest eligible enemy unit in range (ties: lowest entity id).
func _run_conversion_step() -> void:
	return _production_planner._run_conversion_step()


func _pick_conversion_target(
	priest: SkirmishUnitEntity,
	candidates: Array[SkirmishUnitEntity],
	service: ConversionService
) -> int:
	return _production_planner._pick_conversion_target(priest, candidates, service)


## Trains one fishing boat first, then rotates affordable warships from a
## constructed Dock until the fleet cap is reached.
func _try_train_ships() -> void:
	return _production_planner._try_train_ships()


func _count_ships() -> int:
	return _production_planner._count_ships()


func _count_fishing_boats() -> int:
	return _production_planner._count_fishing_boats()


## First constructed Dock/Shipyard owned by the AI (null when none exists yet).
func _constructed_dock_or_shipyard() -> BuildingEntity:
	return _production_planner._constructed_dock_or_shipyard()


## Merchant Cog definition when the AI still wants one (fishing boat afloat,
## trainer lists the cog, unit unlocked, fewer than two cogs, none queued, pop room).
func _pending_merchant_cog_definition() -> UnitDefinition:
	return _production_planner._pending_merchant_cog_definition()


## First ship priority: once a Dock is up and no Fishing Boat exists or is
## queued, hold optional spending until that first ship is started so barracks
## and tech costs cannot starve the naval opening.
func _needs_first_ship() -> bool:
	return _production_planner._needs_first_ship()


## True while optional AI spending is paused so the next Merchant Cog can be
## afforded (workers keep gathering, so core economy is not starved).
func _is_saving_for_merchant_cog() -> bool:
	return _production_planner._is_saving_for_merchant_cog()


func _count_merchant_cogs() -> int:
	return _production_planner._count_merchant_cogs()


func _try_drill_worker() -> bool:
	return _production_planner._try_drill_worker()


func _pick_drill_worker(workers: Array[SkirmishUnitEntity]) -> SkirmishUnitEntity:
	return _production_planner._pick_drill_worker(workers)


func _queue_length(building: BuildingEntity) -> int:
	return _production_planner._queue_length(building)


func _count_fighters() -> int:
	return _production_planner._count_fighters()


## Nation-unique building owned by the AI's assigned nation (first entry), or
## &"" when the nation has none / no nation is active on the world.
func _nation_unique_building_id() -> StringName:
	return _construction_planner._nation_unique_building_id()


## True while the AI still wants one copy of its nation-unique building and its
## unlock age has been reached (unconfigured worlds never unlock nation items).
func _wants_nation_unique_building() -> bool:
	return _construction_planner._wants_nation_unique_building()


func _next_planned_building_id() -> StringName:
	return _construction_planner._next_planned_building_id()


## Next building the construction step would try (age-required first, then the
## first incomplete unlocked plan entry), or &"" when nothing is pending.
func _pending_building_id() -> StringName:
	return _construction_planner._pending_building_id()


## True when the AI is banking resources toward an age-unlocked pending
## building; optional workers/drills/training are held so it can be afforded.
func _should_hold_for_building() -> bool:
	return _construction_planner._should_hold_for_building()


## Effective training cost for [param unit_id] paid by this AI player. Uses
## the authoritative world's nation-aware get_unit_cost when available (for
## example the nation wood/food Worker mix) and falls back to the authored
## definition cost for unknown ids or legacy worlds.
func _unit_cost(unit_id: StringName) -> Dictionary:
	if _world == null:
		return {}
	var definition: UnitDefinition = _world.get_unit_definition(unit_id)
	if definition == null:
		return {}
	if _world.has_method("get_unit_cost"):
		var raw: Variant = _world.call("get_unit_cost", _player_id, unit_id)
		if raw is Dictionary:
			# Callers only read costs; avoid an allocation per candidate check.
			return raw as Dictionary
	return definition.get_cost()


## Generic resource-cost check covering wood/stone/gold/food (missing keys = 0).
func _can_afford_cost(cost: Dictionary, resources: Dictionary) -> bool:
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = maxi(int(cost[raw_kind]), 0)
		if int(resources.get(kind, 0)) < needed:
			return false
	return true


## True when [param cost] is affordable without dipping into the next age's
## required resources (while that age is being saved and not yet started).
## While an age advance is already running its cost is paid, so spending is
## only checked for plain affordability.
func _can_spend_preserving_age(cost: Dictionary) -> bool:
	var resources: Dictionary = _world.get_player_resources(_player_id)
	if not _can_afford_cost(cost, resources):
		return false
	if not _is_saving_for_age() or _world.is_advancing_age(_player_id):
		return true
	var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
	if next_definition == null:
		return true
	var age_cost: Dictionary = _world.get_age_advance_cost(_player_id)
	for raw_kind: Variant in age_cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var required_amount: int = maxi(int(age_cost[raw_kind]), 0)
		if required_amount <= 0:
			continue
		var cushion: int = 0
		match kind:
			&"wood": cushion = AGE_RESERVE_WOOD
			&"gold": cushion = AGE_RESERVE_GOLD
			&"food": cushion = AGE_RESERVE_FOOD
		var spent: int = maxi(int(cost.get(kind, 0)), 0)
		# Only spending that actually consumes an age-cost resource can dip
		# into its reserve; wood-only buildings remain allowed while gold or
		# food is being banked for the next age.
		if spent <= 0:
			continue
		if int(resources.get(kind, 0)) - spent < required_amount + cushion:
			return false
	return true


## Concedes through the public surrender intent once recovery is impossible:
## no Town Center, no Workers to rebuild it, at most one fighter, an opponent
## already reached the Imperial Age and the match has passed the 8:00 mark.
func _try_concede_if_hopeless() -> void:
	if _world == null or _world.is_match_over() or _elapsed < CONCESSION_MIN_SECONDS:
		return
	if _get_own_town_center() != null or not _own_workers().is_empty():
		return
	if _count_fighters() > 1:
		return
	for hostile_id: int in _hostile_player_ids():
		var hostile_age: AgeDefinition = _world.get_current_age_definition(hostile_id)
		if hostile_age != null and hostile_age.order >= 4:
			_world.request_resign(_player_id)
			return


func _is_post_outpost() -> bool:
	var age_definition: AgeDefinition = _world.get_current_age_definition(_player_id)
	if age_definition != null and age_definition.order >= 2:
		return true
	# During the Outpost -> Feudal advance treat the AI as Feudal-capable so
	# Workers/army can be trained while the 45 s advance runs.
	if _world.is_advancing_age(_player_id):
		var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
		if next_definition != null and next_definition.order >= 2:
			return true
	return false


func _should_save_for_construction() -> bool:
	return _construction_planner._should_save_for_construction()


## Prefers a Builder-specialized Worker for construction, else the first one.
func _pick_builder_worker() -> SkirmishUnitEntity:
	return _construction_planner._pick_builder_worker()


func _own_workers() -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _own_units():
		if unit.is_alive() and unit.is_worker() and not unit.is_naval():
			result.append(unit)
	return result


func _get_own_town_center_position() -> Vector3:
	var camp: BuildingEntity = _get_own_town_center()
	if camp != null:
		return camp.global_position
	return _home_position if is_finite(_home_position.x) else Vector3.ZERO


func _town_center_footprint_radius() -> float:
	var definition: BuildingDefinition = _world.get_building_definition(&"building.town_center")
	return definition.get_footprint_radius() if definition != null else 2.4


func _get_own_town_center() -> BuildingEntity:
	for building: BuildingEntity in _own_buildings():
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _count_own_buildings(building_id: StringName) -> int:
	# Any tower tier satisfies the single planned Watchtower (never rebuild it
	# after it upgrades); _try_build_extra_watchtower caps the total at two.
	if building_id == &"building.watchtower":
		return _count_towers()
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if family.is_empty():
		family.append(building_id)
	var count: int = 0
	for building: BuildingEntity in _own_buildings():
		if building.definition == null:
			continue
		var current_id: StringName = building.definition.building_id
		if family.has(current_id):
			count += 1
		elif building_id == &"building.dock" and current_id == &"building.shipyard":
			count += 1
		elif building_id == &"building.farm" and current_id == &"building.mill":
			count += 1
	return count


## Visible hostile land military units collected once per scan so callers with
## many query points (e.g. per-building threat checks) do not re-walk hostiles.
func _visible_hostile_military_units() -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	if _world == null:
		return result
	for hostile_id: int in _hostile_player_ids():
		for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
			if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
				continue
			if _is_enemy_observed(unit):
				result.append(unit)
	return result


## Counts [param hostile_units] within [param radius] of [param position].
func _count_enemy_military_near_in(
	hostile_units: Array[SkirmishUnitEntity], position: Vector3, radius: float
) -> int:
	if not position.is_finite():
		return 0
	var count: int = 0
	for unit: SkirmishUnitEntity in hostile_units:
		if _planar_distance(unit.global_position, position) <= radius:
			count += 1
	return count


## Repairs one damaged key own building with a spare Worker through the public
## request_repair intent when home is quiet and resources afford the cost.
func _try_repair_damaged_building() -> void:
	if _world == null or _repair_timer > 0.0 or not _world.has_method("can_repair_building"):
		return
	if _get_own_town_center() == null:
		return
	var buildings: Array[BuildingEntity] = _own_buildings()
	for building: BuildingEntity in buildings:
		if (
			_world.has_method("is_building_being_repaired")
			and bool(_world.call("is_building_being_repaired", building.entity_id))
		):
			return
	var threat: float = get_assessed_threat_level()
	var threshold: float = (
		(_profile.defend_threat_threshold if _profile != null else 0.5) * REPAIR_SAFE_THREAT_FACTOR
	)
	if threat >= threshold:
		return
	var candidates: Array = []
	for building: BuildingEntity in buildings:
		if building == null or not building.is_alive() or building.definition == null:
			continue
		if not building.is_constructed() or building.is_upgrading():
			continue
		var max_health: float = building.get_max_health()
		if max_health <= 0.0:
			continue
		var health_ratio: float = building.get_health() / max_health
		if health_ratio <= 0.0 or health_ratio >= AiTacticsRules.REPAIR_HEALTH_THRESHOLD:
			continue
		var raw_info: Variant = _world.call("get_repair_info", building.entity_id, _player_id)
		if not (raw_info is Dictionary):
			continue
		var info: Dictionary = raw_info as Dictionary
		if not bool(info.get("ok", false)) or bool(info.get("repairing", false)):
			continue
		candidates.append({
			"entity_id": building.entity_id,
			"building_id": building.definition.building_id,
			"health_ratio": health_ratio,
			"repairing": false,
			"cost": info.get("cost", {}) as Dictionary,
		})
	if candidates.is_empty():
		return
	var resources: Dictionary = _world.get_player_resources(_player_id)
	var target: Dictionary = AiTacticsRules.pick_repair_target(candidates, resources, true)
	if target.is_empty():
		return
	var worker: SkirmishUnitEntity = _pick_repair_worker()
	if worker == null:
		return
	_repair_timer = REPAIR_RETRY_SECONDS
	var worker_ids: Array[int] = [worker.entity_id]
	var result: Dictionary = _world.request_repair(
		_player_id, worker_ids, int(target.get("entity_id", 0))
	)
	if bool(result.get("ok", false)):
		_repair_timer = REPAIR_RETRY_SECONDS


## Prefers a wood-gathering spare Worker, then the Builder, then the first
## Worker that is not currently constructing or repairing.
func _pick_repair_worker() -> SkirmishUnitEntity:
	var workers: Array[SkirmishUnitEntity] = _own_workers()
	if workers.is_empty():
		return null
	var wood_worker: SkirmishUnitEntity = null
	var builder_worker: SkirmishUnitEntity = null
	var fallback: SkirmishUnitEntity = null
	for worker: SkirmishUnitEntity in workers:
		if worker == null or not worker.is_alive():
			continue
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD or task == SkirmishUnitEntity.TASK_REPAIR:
			continue
		if worker.get_specialization() == SPECIALIZATION_BUILDER and builder_worker == null:
			builder_worker = worker
		var node: ResourceNodeEntity = _world.get_resource_node_by_id(worker.get_task_target_id())
		if node != null and node.is_alive() and _gather_category(node) == &"wood" and wood_worker == null:
			wood_worker = worker
		if fallback == null:
			fallback = worker
	if wood_worker != null:
		return wood_worker
	if builder_worker != null:
		return builder_worker
	return fallback


## Cancels unsafe construction sites / endangered production queue entries via
## the public cancel intents so their full refund is preserved before loss.
func _try_cancel_unsafe_assets() -> void:
	if _world == null or _cancel_prod_timer > 0.0:
		return
	if not _world.has_method("request_cancel_construction"):
		return
	var hostile_units: Array[SkirmishUnitEntity] = _visible_hostile_military_units()
	if hostile_units.is_empty():
		return
	for building: BuildingEntity in _own_buildings():
		if building == null or not building.is_alive() or building.definition == null:
			continue
		var max_health: float = building.get_max_health()
		var health_ratio: float = building.get_health() / max_health if max_health > 0.0 else 0.0
		var near: int = _count_enemy_military_near_in(
			hostile_units, building.global_position, ENEMY_MILITARY_NEAR_RADIUS
		)
		if near <= 0:
			continue
		if not building.is_constructed():
			if AiTacticsRules.should_cancel_construction(
				building.definition.building_id, false, health_ratio, near, building.is_upgrading()
			):
				var cancel_result: Dictionary = _world.request_cancel_construction(
					_player_id, building.entity_id
				)
				if bool(cancel_result.get("ok", false)):
					_invalidate_world_cache()
				_cancel_prod_timer = CANCEL_RETRY_SECONDS
				return
			continue
		if not _world.has_method("request_cancel_production"):
			continue
		var queue: Array[StringName] = _world.get_production_queue(building.entity_id)
		if AiTacticsRules.should_cancel_production(true, health_ratio, near, queue.size()):
			_world.request_cancel_production(_player_id, building.entity_id, -1)
			_cancel_prod_timer = CANCEL_RETRY_SECONDS
			return


# --- Island / sea crossing (Dock -> transport -> embark -> sail -> land) -----

func _reset_crossing_state() -> void:
	return _naval_crossing._reset_crossing_state()


## Primary hostile HQ position (Town Center first, then any building/unit).
func _enemy_hq_position() -> Vector3:
	return _naval_crossing._enemy_hq_position()


## True when the map has ocean islands and the enemy HQ sits on a different
## island than the AI Town Center (land armies need a naval transport).
func _requires_naval_crossing() -> bool:
	return _naval_crossing._requires_naval_crossing()


func _update_naval_crossing_target() -> void:
	return _naval_crossing._update_naval_crossing_target()


func _count_transport_ships() -> int:
	return _naval_crossing._count_transport_ships()


func _pick_transport_ship() -> SkirmishUnitEntity:
	return _naval_crossing._pick_transport_ship()


## Crossing transport policy: queues/saves for one transport ship regardless
## of profile max_ships. Returns true while optional spending should be held.
func _ensure_crossing_transport() -> bool:
	return _naval_crossing._ensure_crossing_transport()


## Resolves a reachable point in [param domain] nearest to [param desired].
func _resolve_domain_point(desired: Vector3, domain: StringName) -> Vector3:
	return _naval_crossing._resolve_domain_point(desired, domain)


## Deterministic shore landing candidates on the enemy island facing home.
func _build_crossing_candidates(home_water: Vector3) -> Array[Dictionary]:
	return _naval_crossing._build_crossing_candidates(home_water)


func _has_landed_attackers() -> bool:
	return _naval_crossing._has_landed_attackers()


func _apply_crossing_candidate() -> void:
	return _naval_crossing._apply_crossing_candidate()


func _crossing_advance_candidate() -> void:
	return _naval_crossing._crossing_advance_candidate()


func _crossing_eligible_fighters(exclude_landed: bool) -> Array[int]:
	return _naval_crossing._crossing_eligible_fighters(exclude_landed)


func _crossing_order_ship_move(ship: SkirmishUnitEntity, target: Vector3) -> void:
	return _naval_crossing._crossing_order_ship_move(ship, target)


func _track_crossing_ship_progress(ship: SkirmishUnitEntity, active: bool) -> void:
	return _naval_crossing._track_crossing_ship_progress(ship, active)


func _crossing_landing_for_ship(ship: SkirmishUnitEntity, fallback_land: Vector3) -> Vector3:
	return _naval_crossing._crossing_landing_for_ship(ship, fallback_land)


func _crossing_begin_sail(ship: SkirmishUnitEntity) -> void:
	return _naval_crossing._crossing_begin_sail(ship)


func _crossing_step_load(ship: SkirmishUnitEntity) -> void:
	return _naval_crossing._crossing_step_load(ship)


func _crossing_finish_or_next(ship: SkirmishUnitEntity) -> void:
	return _naval_crossing._crossing_finish_or_next(ship)


func _crossing_try_begin_unload(ship: SkirmishUnitEntity) -> bool:
	return _naval_crossing._crossing_try_begin_unload(ship)


func _crossing_step_sail(ship: SkirmishUnitEntity) -> void:
	return _naval_crossing._crossing_step_sail(ship)


func _crossing_step_unload(ship: SkirmishUnitEntity) -> void:
	return _naval_crossing._crossing_step_unload(ship)


func _run_naval_crossing_step() -> void:
	return _naval_crossing._run_naval_crossing_step()


func _planar_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
