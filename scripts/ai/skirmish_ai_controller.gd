class_name SkirmishAiController
extends Node
## Intent-only skirmish AI controller for one configured player slot.
##
## The controller never mutates state directly: every order goes through the
## same public SkirmishWorld.request_* intents available to human players, so
## costs, ownership, population and placement rules are enforced equally.
## Decisions run after a short opening delay and then once per second.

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
## Per-tick placement search results (building_id -> Vector3, INF on no spot)
## so one decision does not repeat the same ring scan for plan checks + build.
var _placement_cache: Dictionary = {}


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
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
			if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
				continue
			if not _is_enemy_observed(unit):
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
			if _world.is_fog_enabled() and _world.has_method("is_entity_visible_to"):
				if not bool(_world.is_entity_visible_to(_player_id, building)):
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
	var fighters: Array[int] = []
	var hero_ids: Array[int] = []
	var ships: Array[int] = []
	for unit: SkirmishUnitEntity in _own_units():
		if not unit.is_alive() or unit.is_worker():
			continue
		# A channeling Priest stays put so attack orders never break its channel.
		if (
			unit.definition != null and unit.definition.can_convert
			and _world.is_priest_channeling(unit.entity_id)
		):
			continue
		if unit.is_naval():
			ships.append(unit.entity_id)
		elif _is_hero_unit(unit):
			hero_ids.append(unit.entity_id)
		else:
			fighters.append(unit.entity_id)
	var plan: Dictionary = _last_plan
	if plan.is_empty():
		_refresh_strategic_plan()
		plan = _last_plan
	var home_position: Vector3 = _get_own_town_center_position()
	var threat_level: float = float(plan.get("threat_level", get_assessed_threat_level()))
	var defend_threshold: float = _profile.defend_threat_threshold if _profile != null else 0.5
	var morale_enabled: bool = _world.is_combat_morale_enabled()
	var morale_retreat: bool = AiTacticsRules.should_morale_retreat(
		_profile, _last_morale_summary, morale_enabled
	)
	var planner_retreat: bool = bool(plan.get("retreat", false))
	if planner_retreat or morale_retreat:
		if not _retreating:
			_retreating = true
			_retreat_cooldown = RETREAT_REGROUP_SECONDS
			_assault_engaged = false
			_army_peak_value = _current_army_value()
		_execute_retreat(fighters, hero_ids, plan, home_position)
		_site_target_site_id = &""
		_site_target_position = Vector3.INF
		_handle_attack_ships(ships)
		return
	_retreating = false
	# The hero never forms part of the regular attack squad until the release
	# rule opens; otherwise it holds/defends the home post.
	var hero_committed: bool = _should_commit_hero_to_attack(fighters)
	var attack_group: Array[int] = fighters.duplicate()
	if not hero_ids.is_empty():
		if hero_committed:
			for hero_id: int in hero_ids:
				if _hero_has_escort(hero_id, fighters):
					attack_group.append(hero_id)
				else:
					_order_hero_regroup(hero_id, fighters)
		else:
			_assign_hero_defense(hero_ids)
	# Ocean/island maps: hold land attacks until a squad has actually landed on
	# the enemy island; the crossing step embarks and ferries them via transport.
	if _naval_crossing_needed and not _has_landed_attackers():
		_handle_attack_ships(ships)
		return
	# Home defense: profile defend threshold / planner defend stance pulls the
	# army to the threatened home hotspot (or the Town Center) instead of
	# feeding an attack wave into an incursion.
	# The planner already resolves defend vs overwhelming attack; defense runs
	# on its defend stance or whenever a hostile hotspot actually threatens
	# home/buildings (never recalls a winning wave because of a far fight).
	var planned_stance: StringName = plan.get("stance", &"build_up") as StringName
	var hotspot: Dictionary = _pick_home_defend_hotspot(home_position)
	if planned_stance == StrategicPlanner.STANCE_DEFEND or (
		not hotspot.is_empty() and threat_level >= defend_threshold
	):
		_execute_home_defense(fighters, home_position, hotspot)
		_handle_attack_ships(ships)
		return
	# A squad reduced to a single survivor still commits when the AI has lost
	# its settlement heart or all workers; otherwise two lone survivors would
	# idle forever in a cleaned-up endgame. Heroes never attack alone.
	var endgame_fallback: bool = _get_own_town_center() == null or _own_workers().is_empty()
	var commit_fighters: bool = fighters.size() >= MIN_ATTACK_ARMY
	if not commit_fighters and fighters.size() >= 1:
		commit_fighters = _assault_engaged or endgame_fallback
	if fighters.is_empty():
		_assault_engaged = false
	# Profile attack timings/advantage gate NEW waves (ongoing assaults keep
	# streaming reinforcements; endgame fallback bypasses the gate).
	if commit_fighters and not _assault_engaged and not endgame_fallback and _profile != null:
		if not bool(plan.get("attack", false)):
			commit_fighters = false
	var attacked_this_step: bool = false
	if commit_fighters:
		var target: Node3D = _pick_attack_target()
		var target_is_town_center: bool = (
			target is BuildingEntity and target.get("definition") != null
			and (target.get("definition") as BuildingDefinition).building_id == &"building.town_center"
		)
		if target_is_town_center and _tc_too_tough and fighters.size() < TOWN_CENTER_ASSAULT_MIN_FIGHTERS:
			target = null
		if target != null:
			attacked_this_step = true
			_assault_engaged = true
			_request_combat_stance(attack_group, CombatStance.AGGRESSIVE)
			var target_id: int = int(target.get("entity_id"))
			var centroid: Vector3 = _fighters_centroid(attack_group)
			var target_health: float = (
				float(target.call("get_health")) if target.has_method("get_health") else -1.0
			)
			var target_max_health: float = (
				float(target.call("get_max_health")) if target.has_method("get_max_health") else 0.0
			)
			var same_target: bool = target_id == _attack_last_target_id
			var unmoved: bool = (
				same_target and _attack_last_centroid.is_finite()
				and _planar_distance(centroid, _attack_last_centroid) < 0.5
			)
			var undamaged: bool = (
				same_target and _attack_last_target_health >= 0.0 and target_health >= 0.0
				and target_health >= _attack_last_target_health - 0.01
			)
			if (
				target_is_town_center and same_target and target_max_health > 0.0
				and target_health > 0.0 and _attack_last_target_health > target_health
				and target_health >= target_max_health * 0.97
				and _planar_distance(centroid, target.global_position) <= ATTACK_APPROACH_DISTANCE
				and _attack_last_centroid.is_finite()
				and _planar_distance(_attack_last_centroid, target.global_position) <= ATTACK_APPROACH_DISTANCE
				and _attack_last_target_health - target_health < target_max_health * 0.05
			):
				_tc_too_tough = true
			# Route only the far part of the squad toward a building while
			# fighters already in range keep their attack order; moving the
			# whole group every cycle used to cancel attacks whenever a new
			# reinforcement spawned at home.
			if (unmoved and undamaged):
				_world.request_move(_player_id, attack_group, target.global_position)
			elif target is BuildingEntity:
				var near_ids: Array[int] = []
				var far_ids: Array[int] = []
				for entity_id: int in attack_group:
					var fighter: SkirmishUnitEntity = _world.get_unit_by_id(entity_id)
					if fighter == null or not fighter.is_alive():
						continue
					if (
						_planar_distance(fighter.global_position, target.global_position)
						<= ATTACK_APPROACH_DISTANCE
					):
						near_ids.append(entity_id)
					else:
						far_ids.append(entity_id)
				if not near_ids.is_empty():
					_world.request_attack(_player_id, near_ids, target_id)
				if not far_ids.is_empty():
					_world.request_move(_player_id, far_ids, target.global_position)
			else:
				_world.request_attack(_player_id, attack_group, target_id)
			_attack_last_target_id = target_id
			_attack_last_target_health = target_health
			_attack_last_centroid = centroid
	_handle_attack_ships(ships)
	if not attacked_this_step:
		_try_contest_capture_site(fighters, home_position, threat_level)


func _handle_attack_ships(ships: Array[int]) -> void:
	if ships.is_empty() or _world == null:
		return
	if _naval_crossing_needed:
		# Transport ships are handled by the crossing state machine and should
		# not be ordered to attack across the map.
		var warships: Array[int] = []
		for ship_id: int in ships:
			var ship: SkirmishUnitEntity = _world.get_unit_by_id(ship_id)
			if ship == null or ship.definition == null:
				continue
			if ship.definition.unit_id == TRANSPORT_SHIP_ID:
				continue
			warships.append(ship_id)
		ships = warships
		if ships.is_empty():
			return
	var naval_target: Node3D = _pick_naval_attack_target()
	if naval_target != null:
		_world.request_attack(_player_id, ships, int(naval_target.get("entity_id")))


## Current summed combat value of living non-worker land fighters/heroes.
func _current_army_value() -> float:
	if _world == null:
		return 0.0
	var total: float = 0.0
	for unit: SkirmishUnitEntity in _own_units():
		if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
			continue
		total += ThreatAssessor.estimate_unit_value({"definition": unit.definition})
	return total


## Sends the land army back toward the home regroup point, ending the assault.
func _execute_retreat(
	fighter_ids: Array[int], hero_ids: Array[int], plan: Dictionary, home_position: Vector3
) -> void:
	var retreat_ids: Array[int] = fighter_ids.duplicate()
	for hero_id: int in hero_ids:
		if _should_commit_hero_to_attack(fighter_ids):
			retreat_ids.append(hero_id)
	if retreat_ids.is_empty():
		return
	var raw_point: Variant = plan.get("retreat_position", null)
	var retreat_point: Vector3 = home_position
	if raw_point is Vector3 and (raw_point as Vector3).is_finite() and (raw_point as Vector3) != Vector3.ZERO:
		retreat_point = raw_point as Vector3
	_request_combat_stance(retreat_ids, CombatStance.DEFEND)
	for entity_id: int in retreat_ids:
		var unit: SkirmishUnitEntity = _world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if _planar_distance(unit.global_position, retreat_point) <= 3.0:
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _planar_distance(unit.get_move_target(), retreat_point) <= 1.5
		):
			continue
		_world.request_move(_player_id, [entity_id], retreat_point)


## Highest-threat enemy hotspot near the home base/buildings (empty when no
## hostile force is threatening home).
func _pick_home_defend_hotspot(home_position: Vector3) -> Dictionary:
	var raw_hotspots: Variant = _last_threat_evaluation.get("hotspots", [])
	if not (raw_hotspots is Array):
		return {}
	var best: Dictionary = {}
	var best_threat: float = -1.0
	var best_distance: float = INF
	var buildings_checked: bool = false
	var own_buildings: Array[BuildingEntity] = []
	for raw: Variant in raw_hotspots as Array:
		if not (raw is Dictionary):
			continue
		var hotspot: Dictionary = raw as Dictionary
		var position: Vector3 = hotspot.get("position", Vector3.INF) as Vector3
		if not position.is_finite():
			continue
		var distance: float = _planar_distance(position, home_position)
		var near_home: bool = distance <= AiTacticsRules.DEFAULT_DEFEND_LEASH_RADIUS
		if not near_home:
			if not buildings_checked:
				buildings_checked = true
				own_buildings = _own_buildings()
			for building: BuildingEntity in own_buildings:
				if building == null or not building.is_alive() or building.definition == null:
					continue
				if _planar_distance(position, building.global_position) <= HERO_DEFENSE_THREAT_RADIUS + 6.0:
					near_home = true
					break
		if not near_home:
			continue
		var threat: float = float(hotspot.get("threat", 0.0))
		if threat > best_threat + 0.0001 or (
			absf(threat - best_threat) <= 0.0001 and distance < best_distance - 0.0001
		):
			best_threat = threat
			best_distance = distance
			best = hotspot
	return best


## Home defense: engages the nearest visible hostile in a home hotspot when it
## is inside the defend leash, otherwise holds/regroups at the defend point.
func _execute_home_defense(
	fighter_ids: Array[int], home_position: Vector3, hotspot: Dictionary
) -> void:
	if fighter_ids.is_empty():
		return
	_request_combat_stance(fighter_ids, CombatStance.DEFEND)
	var hotspot_position: Vector3 = hotspot.get("position", Vector3.INF) as Vector3
	var defend_point: Vector3 = AiTacticsRules.pick_defend_point(home_position, hotspot_position)
	_last_defend_point = defend_point
	var target: SkirmishUnitEntity = _pick_home_defense_target(hotspot)
	if target != null:
		var attack_ids: Array[int] = []
		for entity_id: int in fighter_ids:
			var fighter: SkirmishUnitEntity = _world.get_unit_by_id(entity_id)
			if fighter == null or not fighter.is_alive():
				continue
			if (
				fighter.definition != null and fighter.definition.can_convert
				and _world.is_priest_channeling(fighter.entity_id)
			):
				continue
			attack_ids.append(entity_id)
		if not attack_ids.is_empty():
			_world.request_attack(_player_id, attack_ids, target.entity_id)
			return
	for entity_id: int in fighter_ids:
		var fighter: SkirmishUnitEntity = _world.get_unit_by_id(entity_id)
		if fighter == null or not fighter.is_alive():
			continue
		if _planar_distance(fighter.global_position, defend_point) <= 2.5:
			continue
		if (
			fighter.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _planar_distance(fighter.get_move_target(), defend_point) <= 1.5
		):
			continue
		_world.request_move(_player_id, [entity_id], defend_point)


func _pick_home_defense_target(hotspot: Dictionary) -> SkirmishUnitEntity:
	var raw_ids: Variant = hotspot.get("enemy_ids", [])
	if not (raw_ids is Array):
		return null
	var hostiles: Array[int] = _hostile_player_ids()
	var home_position: Vector3 = _get_own_town_center_position()
	var best: SkirmishUnitEntity = null
	var best_distance: float = INF
	for raw_id: Variant in raw_ids as Array:
		var enemy: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_id))
		if enemy == null or not enemy.is_alive() or enemy.is_naval():
			continue
		if not hostiles.has(enemy.owner_player_id):
			continue
		if not _is_enemy_observed(enemy):
			continue
		var distance: float = _planar_distance(enemy.global_position, home_position)
		if distance > AiTacticsRules.DEFAULT_DEFEND_LEASH_RADIUS + HERO_DEFENSE_THREAT_RADIUS:
			continue
		if (
			best == null or distance < best_distance - 0.0001
			or (absf(distance - best_distance) <= 0.0001 and enemy.entity_id < best.entity_id)
		):
			best = enemy
			best_distance = distance
	return best


## Sends a small fighter squad to contest the highest-priority neutral/hostile/
## contested capture site after Feudal when home is safe. Never runs while an
## attack wave is actively engaging; deterministic nearest-first squad pick.
func _try_contest_capture_site(
	fighter_ids: Array[int], home_position: Vector3, threat_level: float
) -> void:
	if _world == null or not _world.has_method("get_capture_sites"):
		return
	if _naval_crossing_needed and not _has_landed_attackers():
		return
	var raw_sites: Variant = _world.call("get_capture_sites")
	if not (raw_sites is Array) or (raw_sites as Array).is_empty():
		_site_target_site_id = &""
		_site_target_position = Vector3.INF
		return
	var own_team: int = _world.get_player_team(_player_id)
	var safety_threshold: float = (
		(_profile.defend_threat_threshold if _profile != null else 0.5) * SITE_CONTEST_SAFETY_FACTOR
	)
	var selected: Dictionary = AiTacticsRules.select_contest_site(
		raw_sites as Array, own_team, home_position, _own_age_order(), threat_level,
		_retreating, SITE_CONTEST_MIN_AGE_ORDER, safety_threshold
	)
	if selected.is_empty():
		_site_target_site_id = &""
		_site_target_position = Vector3.INF
		return
	var site_id: StringName = selected["site_id"] as StringName
	var position: Vector3 = selected["position"] as Vector3
	_site_target_site_id = site_id
	_site_target_position = position
	var squad_size: int = AiTacticsRules.site_squad_size(fighter_ids.size(), SITE_CONTEST_MAX_SQUAD)
	if squad_size <= 0:
		return
	var sorted_ids: Array[int] = fighter_ids.duplicate()
	sorted_ids.sort_custom(func(a: int, b: int) -> bool:
		var unit_a: SkirmishUnitEntity = _world.get_unit_by_id(a)
		var unit_b: SkirmishUnitEntity = _world.get_unit_by_id(b)
		var da: float = _planar_distance(unit_a.global_position, position) if unit_a != null else INF
		var db: float = _planar_distance(unit_b.global_position, position) if unit_b != null else INF
		if absf(da - db) > 0.0001:
			return da < db
		return a < b)
	var capture_radius: float = 4.5
	var raw_snapshot: Variant = _world.call("get_capture_site", site_id)
	if raw_snapshot is Dictionary:
		var snapshot: Dictionary = raw_snapshot as Dictionary
		var raw_definition: Variant = snapshot.get("definition", null)
		if raw_definition is Object:
			var raw_radius: Variant = (raw_definition as Object).get("capture_radius")
			if raw_radius is float or raw_radius is int:
				capture_radius = maxf(float(raw_radius), 0.5)
	var squad: Array[int] = []
	for index: int in range(mini(squad_size, sorted_ids.size())):
		var entity_id: int = sorted_ids[index]
		var unit: SkirmishUnitEntity = _world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if (
			unit.definition != null and unit.definition.can_convert
			and _world.is_priest_channeling(entity_id)
		):
			continue
		squad.append(entity_id)
		if _planar_distance(unit.global_position, position) <= capture_radius * 0.6:
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _planar_distance(unit.get_move_target(), position) <= 1.5
		):
			continue
		_world.request_move(_player_id, [entity_id], position)
	if not squad.is_empty():
		_request_combat_stance(squad, CombatStance.DEFEND)


## Requests a shared combat stance when the world exposes request_set_stance;
## legacy worlds without the stance API silently ignore the request.
func _request_combat_stance(unit_ids: Array[int], stance: StringName) -> bool:
	if _world == null or unit_ids.is_empty() or not _world.has_method("request_set_stance"):
		return false
	var raw: Variant = _world.call("request_set_stance", _player_id, unit_ids, stance)
	if raw is bool:
		return bool(raw)
	if raw is Dictionary:
		return bool((raw as Dictionary).get("ok", false))
	return true


## Planar centroid of the given living fighter ids (for approach checks).
func _fighters_centroid(fighter_ids: Array[int]) -> Vector3:
	var sum := Vector3.ZERO
	var count: int = 0
	for entity_id: int in fighter_ids:
		var unit: SkirmishUnitEntity = _world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		sum += unit.global_position
		count += 1
	if count <= 0:
		return Vector3.ZERO
	return sum / float(count)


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
	var result: Array[int] = []
	if _world == null:
		return result
	for unit: SkirmishUnitEntity in _own_units():
		if unit.is_alive() and not unit.is_worker() and not unit.is_naval() and _is_hero_unit(unit):
			result.append(unit.entity_id)
	return result


## Living non-hero land fighters available to regular attack waves.
func _army_fighter_ids() -> Array[int]:
	var result: Array[int] = []
	if _world == null:
		return result
	for unit: SkirmishUnitEntity in _own_units():
		if not unit.is_alive() or unit.is_worker() or unit.is_naval():
			continue
		if _is_hero_unit(unit):
			continue
		if (
			unit.definition != null and unit.definition.can_convert
			and _world.is_priest_channeling(unit.entity_id)
		):
			continue
		result.append(unit.entity_id)
	return result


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
	if _world == null or _hero_unit_ids().is_empty():
		return false
	var escorts: int = 0
	if army_ids.is_empty():
		escorts = _army_fighter_ids().size()
	else:
		for entity_id: int in army_ids:
			var unit: SkirmishUnitEntity = _world.get_unit_by_id(entity_id)
			if (
				unit != null and unit.is_alive() and not unit.is_worker()
				and not unit.is_naval() and not _is_hero_unit(unit)
			):
				escorts += 1
	var home_threatened: bool = _find_hero_defense_target(get_hero_defense_post_position()) != null
	return is_hero_release_allowed(_elapsed, _own_age_order(), escorts, home_threatened)


## Defensive post beside the Town Center, else the first constructed military
## building, else any own building, else the recorded home position.
func get_hero_defense_post_position() -> Vector3:
	if _world == null:
		return Vector3.ZERO
	var town_center: BuildingEntity = _get_own_town_center()
	if town_center != null:
		return town_center.global_position + HERO_DEFENSE_POST_OFFSET
	var fallback: BuildingEntity = null
	var own_buildings: Array[BuildingEntity] = _own_buildings()
	for building: BuildingEntity in own_buildings:
		if not building.is_constructed() or building.definition == null:
			continue
		if (
			HERO_DEFENSE_POST_BUILDING_IDS.has(building.definition.building_id)
			or _is_tiered_production_building(building.definition.building_id)
		):
			fallback = building
			break
	if fallback == null:
		for building: BuildingEntity in own_buildings:
			if building.is_constructed() and building.definition != null:
				fallback = building
				break
	if fallback != null:
		return fallback.global_position + HERO_DEFENSE_POST_OFFSET
	return _get_own_town_center_position() + HERO_DEFENSE_POST_OFFSET


func _hero_defended_points(post: Vector3) -> Array[Vector3]:
	var points: Array[Vector3] = [post]
	if _world == null:
		return points
	for building: BuildingEntity in _own_buildings():
		if building.is_constructed() and building.definition != null:
			points.append(building.global_position)
	return points


## Nearest hostile unit inside the home perimeter (via the shared
## [ThreatAssessor] hotspots), restricted to the hero's defensive leash so the
## opening hero never chases across the map.
func _find_hero_defense_target(post: Vector3) -> SkirmishUnitEntity:
	if _world == null:
		return null
	var hero_ids: Array[int] = _hero_unit_ids()
	if hero_ids.is_empty():
		return null
	var hostiles: Array[int] = _hostile_player_ids()
	if hostiles.is_empty():
		return null
	var evaluation: Dictionary = _last_threat_evaluation
	if not _threat_evaluation_fresh:
		var assessor: ThreatAssessor = _ensure_threat_assessor()
		evaluation = assessor.evaluate_world(_world, hostiles)
		_last_threat_evaluation = evaluation
		_threat_evaluation_fresh = true
	var hotspots: Array = evaluation.get("hotspots", []) as Array
	if hotspots.is_empty():
		return null
	var defended_points: Array[Vector3] = _hero_defended_points(post)
	var hero: SkirmishUnitEntity = _world.get_unit_by_id(hero_ids[0])
	var origin: Vector3 = hero.global_position if hero != null else post
	var best: SkirmishUnitEntity = null
	var best_distance: float = INF
	for hotspot_raw: Variant in hotspots:
		if not (hotspot_raw is Dictionary):
			continue
		var hotspot: Dictionary = hotspot_raw as Dictionary
		var enemy_ids: Array = hotspot.get("enemy_ids", []) as Array
		for raw_id: Variant in enemy_ids:
			var enemy: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_id))
			if enemy == null or not enemy.is_alive() or enemy.is_naval():
				continue
			if not hostiles.has(enemy.owner_player_id):
				continue
			if _world.is_fog_enabled() and not _world.is_entity_visible_to(_player_id, enemy):
				continue
			if _planar_distance(enemy.global_position, post) > HERO_DEFENSE_LEASH_RADIUS:
				continue
			var near_home: bool = false
			for point: Vector3 in defended_points:
				if _planar_distance(enemy.global_position, point) <= HERO_DEFENSE_THREAT_RADIUS:
					near_home = true
					break
			if not near_home:
				continue
			var distance: float = _planar_distance(enemy.global_position, origin)
			if (
				best == null or distance < best_distance - 0.0001
				or (absf(distance - best_distance) <= 0.0001 and enemy.entity_id < best.entity_id)
			):
				best = enemy
				best_distance = distance
	return best


## Holds the hero at its defensive post and engages real home incursions within
## the defensive leash. Never chases a target beyond the home perimeter.
func _assign_hero_defense(hero_ids: Array[int] = []) -> void:
	if _world == null:
		return
	if hero_ids.is_empty():
		hero_ids = _hero_unit_ids()
	if hero_ids.is_empty():
		return
	var post: Vector3 = get_hero_defense_post_position()
	var target: SkirmishUnitEntity = _find_hero_defense_target(post)
	var target_id: int = target.entity_id if target != null else 0
	for hero_id: int in hero_ids:
		var hero: SkirmishUnitEntity = _world.get_unit_by_id(hero_id)
		if hero == null or not hero.is_alive() or not _is_hero_unit(hero):
			continue
		var can_engage: bool = (
			target != null
			and _planar_distance(hero.global_position, post) <= HERO_DEFENSE_LEASH_RADIUS
			and _planar_distance(target.global_position, post) <= HERO_DEFENSE_LEASH_RADIUS
		)
		if can_engage:
			if hero.get_task() == SkirmishUnitEntity.TASK_ATTACK and hero.get_task_target_id() == target_id:
				continue
			var attack_ids: Array[int] = [hero_id]
			if _world.request_attack(_player_id, attack_ids, target_id):
				continue
		var distance_to_post: float = _planar_distance(hero.global_position, post)
		if distance_to_post > HERO_DEFENSE_HOLD_RADIUS:
			if (
				hero.get_task() == SkirmishUnitEntity.TASK_MOVE
				and _planar_distance(hero.get_move_target(), post) <= HERO_DEFENSE_HOLD_RADIUS
			):
				continue
			var move_ids: Array[int] = [hero_id]
			_world.request_move(_player_id, move_ids, post)
		elif hero.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			# No live incursion inside the perimeter: drop any stale chase.
			var stop_ids: Array[int] = [hero_id]
			_world.request_stop(_player_id, stop_ids)


## Per-decision hero posture driver: defend home until released, then keep the
## hero glued to the army so it never travels alone or ahead.
func _update_hero_behavior() -> void:
	if _world == null:
		return
	var hero_ids: Array[int] = _hero_unit_ids()
	if hero_ids.is_empty():
		return
	# Safe nearby relic sites take priority for one decision: the hero walks
	# in, channels the relic, then resumes its normal posture next tick.
	if _try_ai_hero_relic_pickup(hero_ids):
		return
	var army_ids: Array[int] = _army_fighter_ids()
	if not _should_commit_hero_to_attack(army_ids):
		_assign_hero_defense(hero_ids)
		return
	for hero_id: int in hero_ids:
		if not _hero_should_stay_with_army(hero_id, army_ids):
			_order_hero_regroup(hero_id, army_ids)


## AI relic policy: if a relic pickup lies within [constant
## HeroRpgRules.AI_RELIC_SEEK_RADIUS] of the hero, no hostile incursion is
## active at home and the hero is not fighting, move toward it (or hold still
## while already in pickup range so the world channel completes). Returns true
## when the relic policy handled the hero this decision.
func _try_ai_hero_relic_pickup(hero_ids: Array[int]) -> bool:
	if _world == null or not _world.has_method("get_relic_pickups"):
		return false
	var raw_pickups: Variant = _world.get_relic_pickups()
	if not (raw_pickups is Array) or (raw_pickups as Array).is_empty():
		return false
	if _find_hero_defense_target(get_hero_defense_post_position()) != null:
		return false
	for hero_id: int in hero_ids:
		var hero: SkirmishUnitEntity = _world.get_unit_by_id(hero_id)
		if hero == null or not hero.is_alive() or not _is_hero_unit(hero):
			continue
		if hero.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			continue
		if _world.has_method("is_unit_auto_attacking") and _world.is_unit_auto_attacking(hero.entity_id):
			continue
		var best_position: Vector3 = Vector3.INF
		var best_distance: float = INF
		var best_id: int = 0
		for raw: Variant in raw_pickups as Array:
			if not (raw is Dictionary):
				continue
			var pickup: Dictionary = raw as Dictionary
			var position: Variant = pickup.get("position", null)
			if not (position is Vector3):
				continue
			var pickup_pos: Vector3 = position as Vector3
			var distance: float = _planar_distance(hero.global_position, pickup_pos)
			if distance > HeroRpgRules.AI_RELIC_SEEK_RADIUS:
				continue
			var pickup_id: int = int(pickup.get("entity_id", 0))
			if best_id == 0 or distance < best_distance - 0.0001 \
					or (absf(distance - best_distance) <= 0.0001 and pickup_id < best_id):
				best_id = pickup_id
				best_distance = distance
				best_position = pickup_pos
		if best_id == 0 or not best_position.is_finite():
			continue
		if best_distance <= HeroRpgRules.PICKUP_RADIUS:
			return true
		if hero.get_task() == SkirmishUnitEntity.TASK_MOVE \
				and _planar_distance(hero.get_move_target(), best_position) <= 1.0:
			return true
		_world.request_move(_player_id, [hero_id], best_position)
		return true
	return false


func _hero_has_escort(hero_id: int, army_ids: Array[int]) -> bool:
	if _world == null or army_ids.is_empty():
		return false
	var hero: SkirmishUnitEntity = _world.get_unit_by_id(hero_id)
	if hero == null or not hero.is_alive():
		return false
	var centroid: Vector3 = _fighters_centroid(army_ids)
	if not centroid.is_finite():
		return false
	if _planar_distance(hero.global_position, centroid) > HERO_ESCORT_JOIN_RADIUS:
		return false
	return not _hero_is_ahead_of_army(hero.global_position, centroid)


func _hero_should_stay_with_army(hero_id: int, army_ids: Array[int]) -> bool:
	if _world == null or army_ids.is_empty():
		return false
	var hero: SkirmishUnitEntity = _world.get_unit_by_id(hero_id)
	if hero == null or not hero.is_alive():
		return false
	var centroid: Vector3 = _fighters_centroid(army_ids)
	if _planar_distance(hero.global_position, centroid) > HERO_ESCORT_LEASH_RADIUS:
		return false
	return not _hero_is_ahead_of_army(hero.global_position, centroid)


func _hero_is_ahead_of_army(hero_position: Vector3, army_centroid: Vector3) -> bool:
	if _world == null or _attack_last_target_id <= 0:
		return false
	var target: Node3D = _world.get_entity_by_id(_attack_last_target_id)
	if target == null or not is_instance_valid(target):
		return false
	var hero_distance: float = _planar_distance(hero_position, target.global_position)
	var army_distance: float = _planar_distance(army_centroid, target.global_position)
	return army_distance - hero_distance > HERO_AHEAD_MARGIN


func _order_hero_regroup(hero_id: int, army_ids: Array[int]) -> void:
	if _world == null:
		return
	var hero: SkirmishUnitEntity = _world.get_unit_by_id(hero_id)
	if hero == null or not hero.is_alive():
		return
	var destination: Vector3 = get_hero_defense_post_position()
	if not army_ids.is_empty():
		var centroid: Vector3 = _fighters_centroid(army_ids)
		if centroid.is_finite() and centroid != Vector3.ZERO:
			destination = centroid
	var move_ids: Array[int] = [hero_id]
	_world.request_move(_player_id, move_ids, destination)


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
	if _elapsed >= TOWN_CENTER_ASSAULT_SECONDS:
		return true
	var fighters: int = 0
	for unit: SkirmishUnitEntity in _own_units():
		if unit.is_alive() and not unit.is_worker() and not unit.is_naval() and not _is_hero_unit(unit):
			fighters += 1
	return fighters >= TOWN_CENTER_ASSAULT_MIN_FIGHTERS


## Warships prefer hostile ships; once the assault gate opens they strike the
## enemy Town Center, then the nearest other hostile building.
func _pick_naval_attack_target() -> Node3D:
	var best: Node3D = null
	var best_distance: float = INF
	var hostiles: Array[int] = _hostile_player_ids()
	var own_naval_positions: Array[Vector3] = []
	for own: SkirmishUnitEntity in _own_units():
		if own.is_alive() and own.is_naval():
			own_naval_positions.append(own.global_position)
	if not own_naval_positions.is_empty():
		for hostile_id: int in hostiles:
			for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
				if not unit.is_alive() or not unit.is_naval():
					continue
				for own_position: Vector3 in own_naval_positions:
					var distance: float = _planar_distance(unit.global_position, own_position)
					if distance < best_distance:
						best_distance = distance
						best = unit
	if best != null:
		return best
	if not _can_assault_town_center():
		return null
	var own_origin: Vector3 = _get_own_town_center_position()
	var nearest_building: BuildingEntity = null
	var nearest_distance: float = INF
	for hostile_id: int in hostiles:
		for building: BuildingEntity in _hostile_buildings(hostile_id):
			if building.definition == null:
				continue
			if building.definition.building_id == &"building.town_center":
				return building
			var building_distance: float = _planar_distance(building.global_position, own_origin)
			if building_distance < nearest_distance:
				nearest_distance = building_distance
				nearest_building = building
	if nearest_building != null:
		return nearest_building
	return _pick_attack_target()


## True when every hostile player has only a Town Center (or nothing) left and
## no military unit: pre-gate armies may then finish a defenseless opponent.
func _hostiles_defenseless(hostiles: Array[int]) -> bool:
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
			if unit.is_alive() and not unit.is_worker():
				return false
		for building: BuildingEntity in _hostile_buildings(hostile_id):
			if building.definition == null:
				continue
			if building.definition.building_id != &"building.town_center":
				return false
	return true


func _pick_attack_target() -> Node3D:
	var hostiles: Array[int] = _hostile_player_ids()
	var assaulting: bool = _can_assault_town_center()
	var defenseless: bool = _hostiles_defenseless(hostiles)
	if assaulting or defenseless:
		for hostile_id: int in hostiles:
			for building: BuildingEntity in _hostile_buildings(hostile_id):
				if building.definition != null and building.definition.building_id == &"building.town_center":
					return building
	var best: Node3D = null
	var best_distance: float = INF
	var origin: Vector3 = _get_own_town_center_position()
	if assaulting:
		# Post-gate: cut the economy first (workers) so a rebuilt Town Center
		# cannot be sustained, then the army, then remaining structures.
		for hostile_id: int in hostiles:
			for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
				if not unit.is_alive() or not unit.is_worker():
					continue
				var worker_distance: float = _planar_distance(unit.global_position, origin)
				if worker_distance < best_distance:
					best_distance = worker_distance
					best = unit
		if best != null:
			return best
		for hostile_id: int in hostiles:
			for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
				if not unit.is_alive():
					continue
				var unit_distance: float = _planar_distance(unit.global_position, origin)
				if unit_distance < best_distance:
					best_distance = unit_distance
					best = unit
		if best != null:
			return best
		for hostile_id: int in hostiles:
			for building: BuildingEntity in _hostile_buildings(hostile_id):
				if building.definition != null and building.definition.building_id == &"building.town_center":
					continue
				var building_distance: float = _planar_distance(building.global_position, origin)
				if building_distance < best_distance:
					best_distance = building_distance
					best = building
		return best
	if defenseless:
		# Only workers remain: hunt them to complete the elimination.
		for hostile_id: int in hostiles:
			for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
				if not unit.is_alive():
					continue
				var unit_distance: float = _planar_distance(unit.global_position, origin)
				if unit_distance < best_distance:
					best_distance = unit_distance
					best = unit
		return best
	# Pre-gate: fight hostile military units only. Workers, production and
	# outlying structures are left alone so both sides can age up before the
	# assault gate opens.
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
			if not unit.is_alive() or unit.is_worker() or unit.is_naval():
				continue
			var unit_distance: float = _planar_distance(unit.global_position, origin)
			if unit_distance < best_distance:
				best_distance = unit_distance
				best = unit
	return best


## Specializes AI Workers deterministically once at least two exist: first the
## Miner, second the Farmer, third the Builder (with 3+ Workers), then
## alternating Farmer/Miner for every further Worker. Free and non-destructive.
func _assign_worker_specializations() -> void:
	var workers: Array[SkirmishUnitEntity] = _own_workers()
	if workers.size() < MIN_WORKERS_FOR_SPECIALIZATION:
		return
	var miner_count: int = 0
	var farmer_count: int = 0
	var builder_count: int = 0
	var unspecialized: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in workers:
		match worker.get_specialization():
			SPECIALIZATION_MINER:
				miner_count += 1
			SPECIALIZATION_FARMER:
				farmer_count += 1
			SPECIALIZATION_BUILDER:
				builder_count += 1
			_:
				unspecialized.append(worker)
	for worker: SkirmishUnitEntity in unspecialized:
		var spec_id: StringName = _next_specialization_id(miner_count, farmer_count, builder_count)
		if _should_defer_specialization_fee(spec_id):
			continue
		var spec_def: WorkerSpecializationDefinition = _world.get_worker_specialization_definition(spec_id)
		if spec_def != null and not _can_afford_cost(spec_def.get_cost(), _world.get_player_resources(_player_id)):
			continue
		var result: Dictionary = _world.request_specialize_worker(_player_id, worker.entity_id, spec_id)
		if not bool(result.get("ok", false)):
			continue
		# Only advance the Farmer/Miner rotation after a successful assignment;
		# unaffordable/deferred attempts must not skip the next role.
		if (
			(spec_id == SPECIALIZATION_FARMER or spec_id == SPECIALIZATION_MINER)
			and miner_count > 0 and farmer_count > 0
			and (builder_count > 0 or farmer_count >= 2)
		):
			_specialize_alternation += 1
		match spec_id:
			SPECIALIZATION_MINER:
				miner_count += 1
			SPECIALIZATION_FARMER:
				farmer_count += 1
			SPECIALIZATION_BUILDER:
				builder_count += 1


## Budget guard: never let a specialization fee eat into a resource total
## that already covers the next age's requirement, and pause new fees while an
## age advance is running (so the new age starts with its stock intact).
func _should_defer_specialization_fee(spec_id: StringName) -> bool:
	var spec_def: WorkerSpecializationDefinition = _world.get_worker_specialization_definition(spec_id)
	if spec_def == null or not spec_def.has_cost():
		return false
	var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
	if next_definition == null:
		return false
	var fee: Dictionary = spec_def.get_cost()
	var age_cost: Dictionary = next_definition.get_advance_cost()
	var resources: Dictionary = _world.get_player_resources(_player_id)
	for raw_kind: Variant in fee.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = maxi(int(age_cost.get(kind, 0)), 0)
		if needed <= 0:
			continue
		var stock: int = int(resources.get(kind, 0))
		# While banking the next age, a fee that consumes an age-cost resource
		# must leave the full age requirement untouched instead of draining a
		# still-incomplete bank.
		if _is_saving_for_age() and not _world.is_advancing_age(_player_id):
			if stock - maxi(int(fee[raw_kind]), 0) < needed:
				return true
		elif stock >= needed and stock - maxi(int(fee[raw_kind]), 0) < needed:
			return true
	return false


func _next_specialization_id(miner_count: int, farmer_count: int, builder_count: int) -> StringName:
	if miner_count == 0:
		return SPECIALIZATION_MINER
	if farmer_count == 0:
		return SPECIALIZATION_FARMER
	# Only the opening third Worker claims the Builder role; if a Builder was
	# later consumed by drill, replacements follow the Farmer/Miner rotation
	# instead of spending another fee to recreate Builder.
	if builder_count == 0 and farmer_count < 2:
		return SPECIALIZATION_BUILDER
	# Keep the AI's Market/Bazaar/Caravanserai gold active: once a trade hub is
	# complete and no living Merchant Cog supplies a trade network yet, the next
	# extra Worker becomes a Trader (+10% passive gold when the network is active).
	if _count_own_trade_hubs() > 0 and _count_own_traders() == 0 and _count_merchant_cogs() == 0:
		return TRADER_SPECIALIZATION_ID
	return (
		SPECIALIZATION_FARMER if _specialize_alternation % 2 == 0 else SPECIALIZATION_MINER
	)


## Naval workers (fishing boats) only ever take fish nodes; fish deliver to any
## food drop-off (Dock/Town Center) through the normal worker service.
func _assign_idle_boats() -> void:
	var fish_nodes: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in _resource_nodes():
		if node.is_alive() and node.get_remaining() > 0 and node.is_naval_kind():
			fish_nodes.append(node)
	if fish_nodes.is_empty():
		return
	for unit: SkirmishUnitEntity in _own_units():
		if not unit.is_alive() or not unit.is_worker() or not unit.is_naval():
			continue
		var task: StringName = unit.get_worker_task()
		if task == SkirmishUnitEntity.TASK_GATHER or task == SkirmishUnitEntity.TASK_DELIVER:
			var current: ResourceNodeEntity = _world.get_resource_node_by_id(unit.get_task_target_id())
			if current != null and current.is_alive() and current.get_remaining() > 0 and current.is_naval_kind():
				continue
		var best: ResourceNodeEntity = null
		var best_distance: float = INF
		var boat_point := Vector2(unit.global_position.x, unit.global_position.z)
		for node: ResourceNodeEntity in fish_nodes:
			var distance: float = _planar_distance(node.global_position, unit.global_position)
			if distance >= best_distance:
				continue
			var fish_point := Vector2(node.global_position.x, node.global_position.z)
			if not _world.can_naval_reach(boat_point, fish_point):
				continue
			best_distance = distance
			best = node
		if best == null:
			continue
		var ids: Array[int] = [unit.entity_id]
		_world.request_gather(_player_id, ids, best.entity_id)


func _assign_idle_workers() -> void:
	var workers: Array[SkirmishUnitEntity] = _own_workers()
	if workers.is_empty():
		return
	var nodes: Array[ResourceNodeEntity] = _resource_nodes()
	if nodes.is_empty():
		return
	var desired: Dictionary = _desired_worker_distribution(workers.size())
	var assigned: Dictionary = {&"wood": 0, &"stone": 0, &"gold": 0}
	var idle_workers: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in workers:
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_GATHER or task == SkirmishUnitEntity.TASK_DELIVER:
			var node: ResourceNodeEntity = _world.get_resource_node_by_id(worker.get_task_target_id())
			if (
				node != null and node.is_alive() and node.get_remaining() > 0
				and not node.is_naval_kind() and not _is_hostile_owned_live_sheep(node)
			):
				var gathered: StringName = _gather_category(node)
				var spec_def: WorkerSpecializationDefinition = worker.get_specialization_definition()
				# A worker specialized while already gathering keeps its old
				# node otherwise; treat unsupported work as idle so it moves to
				# a node matching its specialization.
				if (
					spec_def != null and not spec_def.bonus_resources.is_empty()
					and not _specialty_supports_kind(spec_def, gathered)
				):
					var fallback_kind: StringName = _pick_specialty_kind(spec_def, assigned, desired, nodes)
					if fallback_kind == &"":
						for candidate_kind: StringName in RESOURCE_KIND_ORDER:
							if (
								_specialty_supports_kind(spec_def, candidate_kind)
								and _has_node_of_kind(nodes, candidate_kind)
							):
								fallback_kind = candidate_kind
								break
					if fallback_kind != &"":
						var target_node: ResourceNodeEntity = _pick_node_of_kind(nodes, fallback_kind, worker.global_position)
						if target_node != null:
							var move_ids: Array[int] = [worker.entity_id]
							if _world.request_gather(_player_id, move_ids, target_node.entity_id):
								assigned[fallback_kind] = int(assigned.get(fallback_kind, 0)) + 1
								continue
					idle_workers.append(worker)
					continue
				assigned[gathered] = int(assigned.get(gathered, 0)) + 1
				continue
			if _is_tended_field_target(worker.get_task_target_id()):
				continue
			idle_workers.append(worker)
		elif task == SkirmishUnitEntity.TASK_IDLE or task == SkirmishUnitEntity.TASK_MOVE:
			idle_workers.append(worker)
	var field_slots: Dictionary = _ready_field_slots()
	for worker: SkirmishUnitEntity in idle_workers:
		var kind: StringName = _pick_needed_kind(worker, assigned, desired, nodes)
		if kind != &"":
			var node: ResourceNodeEntity = _pick_node_of_kind(nodes, kind, worker.global_position)
			if node != null:
				var ids: Array[int] = [worker.entity_id]
				if _world.request_gather(_player_id, ids, node.entity_id):
					assigned[kind] = int(assigned.get(kind, 0)) + 1
					continue
		# Field tending only takes workers with no unmet gathering slot so the
		# farm/Field loop cannot starve wood or gold income.
		_assign_worker_to_field(worker, field_slots)
	for kind: StringName in RESOURCE_KIND_ORDER:
		var deficit: int = int(desired.get(kind, 0)) - int(assigned.get(kind, 0))
		if deficit > 0 and _has_node_of_kind(nodes, kind):
			_rebalance_gatherer(kind, assigned, desired, nodes)


## Field need: every own Farm/Mill needs at least one own completed Field in its
## 8 m aura to pay passive food at all, so one is started as soon as affordable.
## Beyond that, Fields stay an optional Outpost+ economy add-on (post-Outpost,
## one research done, wood surplus) capped per income farm.
func _ai_wants_field_now() -> bool:
	if _first_uncovered_income_farm() != null:
		return _can_afford_building(FIELD_BUILDING_ID)
	if not _is_post_outpost():
		return false
	if _world.get_researched_technologies(_player_id).is_empty():
		return false
	var field_goal: int = AI_FIELDS_PER_FARM_GOAL * maxi(_count_own_income_farms(), 1)
	if _count_own_buildings(FIELD_BUILDING_ID) >= field_goal:
		return false
	var resources: Dictionary = _world.get_player_resources(_player_id)
	return int(resources.get("wood", 0)) >= 110


func _count_own_trade_hubs() -> int:
	var count: int = 0
	for building: BuildingEntity in _own_buildings():
		if building == null or not building.is_alive() or not building.is_constructed() or building.definition == null:
			continue
		if TRADE_HUB_BUILDING_IDS.has(building.definition.building_id):
			count += 1
	return count


func _count_own_traders() -> int:
	var count: int = 0
	for worker: SkirmishUnitEntity in _own_workers():
		if worker.is_alive() and worker.get_specialization() == TRADER_SPECIALIZATION_ID:
			count += 1
	return count


func _count_own_income_farms() -> int:
	return _count_own_buildings(FARM_BUILDING_ID) + _count_own_buildings(&"building.mill")


func _own_field_snapshots() -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	for building: BuildingEntity in _own_buildings():
		if building == null or building.definition == null:
			continue
		if not building.definition.is_field() or not building.is_alive() or not building.is_constructed():
			continue
		fields.append({
			"owner_id": _player_id,
			"position": Vector2(building.global_position.x, building.global_position.z),
			"constructed": true, "alive": true, "definition": building.definition,
		})
	return fields


## First completed own Farm/Mill with zero own Fields in its aura per the
## world's authoritative passive condition query (null when all are covered).
func _first_uncovered_income_farm() -> BuildingEntity:
	for building: BuildingEntity in _own_buildings():
		if (
			building == null or not building.is_alive() or not building.is_constructed()
			or building.definition == null or not building.definition.requires_field_aura()
		):
			continue
		if _world.get_farm_field_count(building) <= 0:
			return building
	return null


func _count_own_fields_in_income_auras() -> int:
	var fields: Array[Dictionary] = _own_field_snapshots()
	var count: int = 0
	for building: BuildingEntity in _own_buildings():
		if building == null or not building.is_alive() or not building.is_constructed() or building.definition == null:
			continue
		if not building.definition.requires_field_aura():
			continue
		count += PassiveIncomeRules.count_aura_fields(
			_player_id, Vector2(building.global_position.x, building.global_position.z),
			building.definition.income_field_aura_radius, fields
		)
	return count


## True when [param target_id] is a living constructed own Field (a worker whose
## gather/deliver target is a field is employed, not idle).
func _is_tended_field_target(target_id: int) -> bool:
	var building: BuildingEntity = _world.get_building_by_id(target_id)
	return (
		building != null and building.is_alive() and building.is_constructed()
		and building.is_field() and building.owner_player_id == _player_id
	)


## Remaining tending slots per ready own Field entity_id (max 2 each).
func _ready_field_slots() -> Dictionary:
	var slots: Dictionary = {}
	for building: BuildingEntity in _own_buildings():
		if not _is_tended_field_target(building.entity_id):
			continue
		var state: FieldState = building.get_field_state()
		if state == null or not state.is_ready() or state.get_remaining() <= 0:
			continue
		slots[building.entity_id] = MAX_FIELD_TENDING_WORKERS
	for worker: SkirmishUnitEntity in _own_workers():
		var task: StringName = worker.get_worker_task()
		if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
			continue
		var target_id: int = worker.get_task_target_id()
		if slots.has(target_id):
			slots[target_id] = maxi(int(slots[target_id]) - 1, 0)
	return slots


func _assign_worker_to_field(worker: SkirmishUnitEntity, field_slots: Dictionary) -> bool:
	for field_id: int in field_slots.keys():
		if int(field_slots[field_id]) <= 0:
			continue
		var ids: Array[int] = [worker.entity_id]
		if _world.request_work_field(_player_id, ids, field_id):
			field_slots[field_id] = int(field_slots[field_id]) - 1
			return true
	return false


## Moves one gatherer off an over-staffed kind onto [param kind] when its
## specialization permits it, so stone/gold keep flowing as the plan advances.
func _rebalance_gatherer(
	kind: StringName, assigned: Dictionary, desired: Dictionary, nodes: Array[ResourceNodeEntity]
) -> bool:
	for worker: SkirmishUnitEntity in _own_workers():
		var task: StringName = worker.get_worker_task()
		if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
			continue
		var node: ResourceNodeEntity = _world.get_resource_node_by_id(worker.get_task_target_id())
		if node == null or not node.is_alive() or node.get_remaining() <= 0:
			continue
		if node.is_naval_kind():
			continue
		var current_kind: StringName = _gather_category(node)
		if current_kind == kind:
			continue
		if int(assigned.get(current_kind, 0)) <= int(desired.get(current_kind, 0)):
			continue
		var spec_def: WorkerSpecializationDefinition = worker.get_specialization_definition()
		if (
			spec_def != null and not spec_def.bonus_resources.is_empty()
			and not _specialty_supports_kind(spec_def, kind)
			and not _specialty_saturated(spec_def)
		):
			continue
		var target_node: ResourceNodeEntity = _pick_node_of_kind(nodes, kind, worker.global_position)
		if target_node == null:
			continue
		var ids: Array[int] = [worker.entity_id]
		if _world.request_gather(_player_id, ids, target_node.entity_id):
			assigned[current_kind] = int(assigned.get(current_kind, 0)) - 1
			assigned[kind] = int(assigned.get(kind, 0)) + 1
			return true
	return false


func _desired_worker_distribution(worker_count: int) -> Dictionary:
	# Miners can only gather stone/gold; Farmers/Builder/generic Workers feed
	# wood and food. Allocate Miner slots separately so a single Miner never
	# eats a wood/food slot and stone/gold stay purposeful (gold first for the
	# next age, stone for upgrades). Wood always keeps at least one gatherer
	# because every structure and expansion needs it.
	var resources: Dictionary = _world.get_player_resources(_player_id)
	var wants_food: bool = int(resources.get("food", 0)) < _food_stock_goal()
	var miner_count: int = 0
	for worker: SkirmishUnitEntity in _own_workers():
		if worker.get_specialization() == SPECIALIZATION_MINER:
			miner_count += 1
	miner_count = mini(miner_count, worker_count)
	var gold_slots: int = 0
	var stone_slots: int = 0
	if miner_count > 0:
		var gold_goal: int = _gold_stock_goal()
		# Put every Miner on gold while the gold age bank is still short; stone
		# stock is already abundant for tier upgrades, so a second Miner on
		# stone would only slow Castle/Imperial gold accumulation.
		gold_slots = miner_count if int(resources.get("gold", 0)) < gold_goal else 0
		gold_slots = clampi(gold_slots, 0, miner_count)
		stone_slots = miner_count - gold_slots
		if gold_slots == 0 and int(resources.get("stone", 0)) >= STONE_STOCK_GOAL:
			stone_slots = 0
	var flex_count: int = worker_count - gold_slots - stone_slots
	var desired: Dictionary = {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}
	if worker_count <= 1:
		desired[&"wood"] = maxi(worker_count, 1)
	elif flex_count <= 1:
		# Two-worker opening (one Miner + one Farmer/generic): keep one wood
		# target and one food target pending the next trained Worker.
		desired[&"wood"] = 1
		if wants_food:
			desired[&"food"] = 1
	elif flex_count == 2:
		if wants_food:
			var food_left: int = _food_stock_goal() - int(resources.get("food", 0))
			if worker_count >= 3 and (
				(
					food_left > 0 and food_left <= 60
					and int(resources.get("wood", 0)) >= 15
				) or (
					# Too-tough-target economy mode banks food for the next age as
					# soon as a small wood cushion (research/worker) exists.
					_tc_too_tough and int(resources.get("wood", 0)) >= 20
				)
			):
				desired[&"wood"] = 0
				desired[&"food"] = 2
			else:
				desired[&"wood"] = 1
				desired[&"food"] = 1
		else:
			desired[&"wood"] = 2
	elif flex_count == 3:
		if wants_food:
			var wood_slots: int = 2
			if _is_saving_for_age() or _is_post_outpost():
				# While banking a food-priced age advance keep two food
				# gatherers; wood-only structures still finish from the one
				# wood gatherer and construction bank.
				wood_slots = 1
			else:
				var wood_need: int = _pending_wood_need()
				if int(resources.get("wood", 0)) >= wood_need:
					wood_slots = 1
			desired[&"wood"] = wood_slots
			desired[&"food"] = flex_count - wood_slots
		else:
			desired[&"wood"] = 3
	else:
		if wants_food:
			var food_slots: int = 3 if flex_count >= 5 else 2
			desired[&"food"] = mini(food_slots, flex_count - 2)
			desired[&"wood"] = maxi(flex_count - int(desired[&"food"]), 2)
		else:
			desired[&"wood"] = flex_count
	if miner_count > 0:
		desired[&"gold"] = gold_slots
		desired[&"stone"] = stone_slots
	return _prioritize_worker_cost_gatherer(desired, worker_count, resources)


## True while the next planned core economy building (Workshop/Farm/Field) is
## still unaffordable, so optional Workers/army do not consume its wood budget.
func _core_economy_building_pending_unaffordable() -> bool:
	var pending_id: StringName = _pending_building_id()
	if pending_id == &"" or not CORE_ECONOMY_GATE_IDS.has(pending_id):
		return false
	return not _can_afford_building(pending_id)


## Wood stock needed for the next pending building (or a small farm/worker
## cushion when no site is pending) so extra food gatherers only appear once
## wood construction is covered.
func _pending_wood_need() -> int:
	var pending_id: StringName = _pending_building_id()
	if pending_id != &"":
		var definition: BuildingDefinition = _world.get_building_definition(pending_id)
		if definition != null:
			return maxi(int(definition.get_cost().get("wood", 0)), 1)
	return 80


## Gold stock the AI gathers towards: enough for the next age's gold cost, or
## a Castle-era reserve while still in the early ages (Castle needs 70 gold).
func _gold_stock_goal() -> int:
	var goal: int = 80
	var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
	if next_definition == null:
		return 250
	var cost: Dictionary = _world.get_age_advance_cost(_player_id)
	return maxi(goal, int(cost.get("gold", 0)) + AGE_RESERVE_GOLD)


## Ensures gatherers target every low Worker-cost resource (wood and/or food
## for the nation mix) while the AI grows toward its worker target. Shifts
## slots from overstaffed donors without taking the last gatherer of another
## needed cost resource; no-op for legacy worlds, covered resources, or maps
## without that node kind.
func _prioritize_worker_cost_gatherer(
	desired: Dictionary, worker_count: int, resources: Dictionary
) -> Dictionary:
	if worker_count > TARGET_WORKERS:
		return desired
	var cost: Dictionary = _unit_cost(&"unit.worker")
	var needed: Array[StringName] = []
	for kind: StringName in RESOURCE_KIND_ORDER:
		var amount: int = int(cost.get(kind, 0))
		if amount <= 0 or int(desired.get(kind, 0)) > 0:
			continue
		if int(resources.get(kind, 0)) >= amount * 2:
			continue
		if not _has_node_of_kind(_resource_nodes(), kind):
			continue
		needed.append(kind)
	if needed.is_empty():
		return desired
	if worker_count <= 1:
		var best_kind: StringName = needed[0]
		for kind: StringName in needed:
			if int(cost.get(kind, 0)) > int(cost.get(best_kind, 0)):
				best_kind = kind
		if int(desired.get(best_kind, 0)) <= 0:
			return {best_kind: 1}
		return desired
	for kind: StringName in needed:
		if int(desired.get(kind, 0)) > 0:
			continue
		var assigned_total: int = 0
		for slot_kind: StringName in RESOURCE_KIND_ORDER:
			assigned_total += int(desired.get(slot_kind, 0))
		if assigned_total < worker_count:
			desired[kind] = int(desired.get(kind, 0)) + 1
			continue
		var donor: StringName = _pick_worker_cost_donor(desired, cost, resources, kind)
		if donor != &"":
			desired[donor] = int(desired.get(donor, 0)) - 1
			desired[kind] = int(desired.get(kind, 0)) + 1
	return desired


## Picks a donor slot for [param target_kind]: prefers a kind with spare
## gatherers, then any gatherer that is not the last one covering a low cost
## resource; empty when every slot is already essential.
func _pick_worker_cost_donor(
	desired: Dictionary, cost: Dictionary, resources: Dictionary, target_kind: StringName
) -> StringName:
	for donor: StringName in RESOURCE_KIND_ORDER:
		if donor != target_kind and int(desired.get(donor, 0)) > 1:
			return donor
	for donor: StringName in RESOURCE_KIND_ORDER:
		if donor == target_kind or int(desired.get(donor, 0)) <= 0:
			continue
		var donor_cost: int = int(cost.get(donor, 0))
		if donor_cost > 0 and int(resources.get(donor, 0)) < donor_cost * 2:
			continue
		return donor
	return &""


## Food stock the AI gathers towards: the base threshold, raised to the next
## age's food cost while an advance is ahead (food-priced ages).
func _food_stock_goal() -> int:
	var goal: int = FOOD_GATHER_THRESHOLD
	if _world.is_advancing_age(_player_id):
		return goal
	var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
	if next_definition == null:
		return goal
	var cost: Dictionary = _world.get_age_advance_cost(_player_id)
	return maxi(goal, int(cost.get("food", 0)) + AGE_RESERVE_FOOD)


## True while the next age costs food and the required buildings exist or are
## under construction, so only the stockpile itself is still missing.
func _is_saving_for_next_age_food() -> bool:
	if _elapsed < AGE_START_SECONDS:
		return false
	var next_definition: AgeDefinition = _world.get_next_age_definition(_player_id)
	if next_definition == null:
		return false
	var cost: Dictionary = _world.get_age_advance_cost(_player_id)
	if int(cost.get("food", 0)) <= 0:
		return false
	for required_id: StringName in next_definition.required_buildings:
		if not _has_building_or_site(required_id):
			return false
	return true


## True when a Miner's supported resources (gold/stone) are both at or above
## their stock goals, so the Miner may help with off-role wood/food gathering.
func _specialty_saturated(spec_def: WorkerSpecializationDefinition) -> bool:
	if spec_def == null or spec_def.bonus_resources.is_empty():
		return false
	if not (spec_def.bonus_resources.has(&"gold") or spec_def.bonus_resources.has(&"stone")):
		return false
	var resources: Dictionary = _world.get_player_resources(_player_id)
	return (
		int(resources.get("gold", 0)) >= _gold_stock_goal()
		and int(resources.get("stone", 0)) >= STONE_STOCK_GOAL
	)


func _specialty_supports_kind(spec_def: WorkerSpecializationDefinition, kind: StringName) -> bool:
	if spec_def.bonus_resources.has(kind):
		return true
	if kind == &"wood":
		return spec_def.bonus_resources.has(&"tree")
	if kind == &"food":
		for food_kind: StringName in [&"berry", &"sheep", &"deer", &"boar"]:
			if spec_def.bonus_resources.has(food_kind):
				return true
	return false


func _pick_needed_kind(
	worker: SkirmishUnitEntity,
	assigned: Dictionary,
	desired: Dictionary,
	nodes: Array[ResourceNodeEntity]
) -> StringName:
	var carried: StringName = worker.get_carried_kind()
	if worker.get_carried_amount() > 0 and carried != &"" and _has_node_of_kind(nodes, carried):
		return carried
	var spec_def: WorkerSpecializationDefinition = worker.get_specialization_definition()
	if spec_def != null:
		var specialty_kind: StringName = _pick_specialty_kind(spec_def, assigned, desired, nodes)
		if specialty_kind != &"":
			return specialty_kind
		if not spec_def.bonus_resources.is_empty() and not _specialty_saturated(spec_def):
			# Specialists never take unsupported work just to fill a deficit;
			# gatherers without a matching slot stay idle for the next rebalance.
			return &""
	var best_kind: StringName = &""
	var best_deficit: int = 0
	for kind: StringName in RESOURCE_KIND_ORDER:
		var deficit: int = int(desired.get(kind, 0)) - int(assigned.get(kind, 0))
		if deficit > best_deficit and _has_node_of_kind(nodes, kind):
			best_deficit = deficit
			best_kind = kind
	return best_kind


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
	if spec_def.bonus_resources.is_empty():
		return &""
	var best_kind: StringName = &""
	var best_deficit: int = 0
	for kind: StringName in RESOURCE_KIND_ORDER:
		if not _specialty_supports_kind(spec_def, kind) or not _has_node_of_kind(nodes, kind):
			continue
		var deficit: int = int(desired.get(kind, 0)) - int(assigned.get(kind, 0))
		if deficit <= 0:
			continue
		var fewer_assigned: bool = (
			best_kind != &"" and int(assigned.get(kind, 0)) < int(assigned.get(best_kind, 0))
		)
		if deficit > best_deficit or (deficit == best_deficit and fewer_assigned):
			best_deficit = deficit
			best_kind = kind
	return best_kind


## Resource category used for AI worker planning: trees map to their gathered
## kind (wood) and all food-yielding nodes collapse into `food`.
func _gather_category(node: ResourceNodeEntity) -> StringName:
	if node.is_naval_kind():
		return &"fish"
	var gathered: StringName = node.get_gathered_kind()
	match gathered:
		&"berry", &"sheep", &"deer", &"boar":
			return &"food"
	return gathered


func _node_matches_kind(node: ResourceNodeEntity, kind: StringName) -> bool:
	if kind == &"fish":
		return node.is_naval_kind()
	if node.is_naval_kind():
		return false
	if _is_hostile_owned_live_sheep(node):
		return false
	return _gather_category(node) == kind


## True when [param node] is a live sheep owned by a player hostile to the AI.
## Neutral/own/allied live sheep and every carcass stay valid gather targets.
func _is_hostile_owned_live_sheep(node: ResourceNodeEntity) -> bool:
	if node == null or node.resource_kind != &"sheep":
		return false
	if node.get_stage() != ResourceNodeEntity.STAGE_ALIVE:
		return false
	var owner_id: int = node.get_owner_player_id()
	if owner_id == 0 or owner_id == _player_id:
		return false
	if _world != null and _world.has_method("is_hostile"):
		return bool(_world.call("is_hostile", _player_id, owner_id))
	return owner_id != _player_id


func _has_node_of_kind(nodes: Array[ResourceNodeEntity], kind: StringName) -> bool:
	for node: ResourceNodeEntity in nodes:
		if _node_matches_kind(node, kind) and node.get_remaining() > 0 and node.is_alive():
			return true
	return false


func _pick_node_of_kind(
	nodes: Array[ResourceNodeEntity], kind: StringName, from: Vector3
) -> ResourceNodeEntity:
	# Food-gatherers prefer docile sheep/berry bushes, then deer, then boar.
	if kind == &"food":
		for allowed: Array[StringName] in [
			[&"sheep", &"berry"] as Array[StringName],
			[&"deer"] as Array[StringName],
			[&"boar"] as Array[StringName],
		]:
			var pick: ResourceNodeEntity = _nearest_node_matching(nodes, allowed, from)
			if pick != null:
				return pick
		return null
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in nodes:
		if not _node_matches_kind(node, kind) or not node.is_alive() or node.get_remaining() <= 0:
			continue
		var distance: float = _planar_distance(node.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _nearest_node_matching(
	nodes: Array[ResourceNodeEntity], kinds: Array[StringName], from: Vector3
) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in nodes:
		if not node.is_alive() or node.get_remaining() <= 0 or node.is_naval_kind():
			continue
		if _is_hostile_owned_live_sheep(node):
			continue
		if not kinds.has(node.resource_kind):
			continue
		var distance: float = _planar_distance(node.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _assign_builders_to_unfinished() -> void:
	var unfinished: Array[BuildingEntity] = []
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed():
			unfinished.append(building)
	if unfinished.is_empty():
		return
	var building: BuildingEntity = unfinished[0]
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return
	for worker: SkirmishUnitEntity in _own_workers():
		if worker.get_worker_task() != SkirmishUnitEntity.TASK_BUILD:
			continue
		# Once a dedicated Builder exists, add it to the crew even if a
		# non-specialized Worker already started the site.
		if (
			worker.get_task_target_id() == building.entity_id
			and worker.get_specialization() != SPECIALIZATION_BUILDER
			and builder.get_specialization() == SPECIALIZATION_BUILDER
		):
			var crew_ids: Array[int] = [builder.entity_id]
			_world.request_assign_build(_player_id, crew_ids, building.entity_id)
		return
	var ids: Array[int] = [builder.entity_id]
	_world.request_assign_build(_player_id, ids, building.entity_id)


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
	if not _world.has_water():
		_dock_rush_active = false
		return false
	if not _world.is_building_unlocked(_player_id, &"building.dock"):
		_dock_rush_active = false
		return false
	if _count_own_buildings(&"building.dock") > 0:
		_dock_rush_active = false
		return false
	# Explicit crossing policy: when the enemy HQ is on another island, the
	# Dock chain jumps ahead of age-saving/required structures (and overrides
	# max_ships=0) so a transport can be built without stalling behind tech.
	var crossing_priority: bool = _requires_naval_crossing()
	if crossing_priority:
		_dock_rush_active = true
	if _is_saving_for_age() and not crossing_priority:
		_dock_rush_active = false
		return false
	# Age-required structures (Barracks/Blacksmith/Workshop) always come first so
	# the dock chain never starves the next age advance.
	if _required_building_for_next_age() != &"" and not crossing_priority:
		_dock_rush_active = false
		return false
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed():
			return _dock_rush_active
	var resolved_id: StringName = _resolve_prerequisite_building(&"building.dock")
	if resolved_id == &"":
		_dock_rush_active = false
		return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return _dock_rush_active
	if not _can_afford_building(resolved_id):
		if _dock_rush_active and is_finite(_find_placement(resolved_id).x):
			return true
		return false
	if not is_finite(_find_placement(resolved_id).x):
		_dock_rush_active = false
		return false
	if _try_start_building(builder, &"building.dock"):
		_dock_rush_active = resolved_id != &"building.dock"
		return true
	return _dock_rush_active


## Feudal farm economy: once Farms unlock, starts passive-food Farms (one in
## Feudal, a second from Castle on, derived from the current age order) while
## no site is unfinished, even while food for the next age is being banked.
## Returns true only when a new Farm site was actually started.
func _try_build_early_farms() -> bool:
	if _elapsed < AGE_START_SECONDS:
		return false
	if not _world.is_building_unlocked(_player_id, FARM_BUILDING_ID):
		return false
	# Core age-required structures (Barracks/Blacksmith/Workshop) always come
	# before optional passive-food Farms.
	if _required_building_for_next_age() != &"":
		return false
	# Never start an optional extra Farm ahead of the next planned core entry.
	if _pending_building_id() != &"":
		return false
	var age_definition: AgeDefinition = _world.get_current_age_definition(_player_id)
	var farm_goal: int = 1
	if age_definition != null and age_definition.order >= 3:
		farm_goal = EARLY_FARMS_BY_AGE_ORDER
	if _count_own_buildings(FARM_BUILDING_ID) >= farm_goal:
		return false
	# From Castle on, a second Farm only starts once the next age's required
	# structures exist (it never delays the Workshop/Imperial chain).
	if farm_goal > 1 and _required_building_for_next_age() != &"":
		return false
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed():
			return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return false
	if not _can_afford_building(FARM_BUILDING_ID):
		return false
	return _try_start_building(builder, FARM_BUILDING_ID)


## Ensures every completed Farm/Mill has an own completed Field inside its
## 8 m Field aura so its passive food is active. Same "no unfinished site"
## pacing guard as early Farms; placement prefers the aura ring.
func _try_build_aura_field() -> bool:
	if _elapsed < AGE_START_SECONDS:
		return false
	if not _world.is_building_unlocked(_player_id, FIELD_BUILDING_ID):
		return false
	if _required_building_for_next_age() != &"":
		return false
	# Ask the world's own passive-income rule which Farm/Mill still has no
	# Field in its 8 m aura, then place one on a validated in-aura ring.
	if _first_uncovered_income_farm() == null:
		return false
	var farm_count: int = _count_own_income_farms()
	if _count_own_buildings(FIELD_BUILDING_ID) >= AI_FIELDS_PER_FARM_GOAL * maxi(farm_count, 1):
		return false
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed():
			return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return false
	if not _can_afford_building(FIELD_BUILDING_ID):
		return false
	return _try_start_building(builder, FIELD_BUILDING_ID)


## Rebuilds a destroyed Town Center at the recorded home position (age advances,
## worker training and drop-off require it). Called before age-saving returns so
## the AI can recover even while it was banking for an age.
func _try_rebuild_town_center() -> void:
	var camp: BuildingEntity = _get_own_town_center()
	if camp != null:
		if not is_finite(_home_position.x):
			_home_position = camp.global_position
		return
	if not is_finite(_home_position.x):
		return
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return
	_try_start_building(builder, &"building.town_center")


func _try_start_construction() -> void:
	if _get_own_town_center() == null:
		return
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed():
			return
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return
	# A nation-unique building whose prerequisites are already complete (e.g.
	# Forgehold after Barracks) is claimed before optional plan entries; its
	# trainable unique unit then comes online early in Feudal.
	if _wants_nation_unique_building():
		if _try_start_building(builder, _nation_unique_building_id()):
			return
	# Age-requirement buildings (Blacksmith for Castle, Workshop for Imperial)
	# jump ahead of the regular plan so the AI can advance as soon as affordable.
	var required_id: StringName = _required_building_for_next_age()
	if (
		required_id != &""
		and _world.is_building_unlocked(_player_id, required_id)
		and _try_start_building(builder, required_id)
	):
		return
	# Near the population cap, add a bounded House before optional plan entries
	# (+10 cap each); an unaffordable attempt falls through so the AI never stalls.
	if _ai_wants_house_now() and _try_start_building(builder, HOUSE_BUILDING_ID):
		return
	var new_types_started: int = 0
	for entry: Dictionary in BUILD_PLAN:
		var building_id: StringName = entry["id"] as StringName
		if building_id == NATION_UNIQUE_PLAN_ANCHOR and _wants_nation_unique_building():
			if _try_start_building(builder, _nation_unique_building_id()):
				return
		var target_count: int = int(entry["count"])
		if _count_own_buildings(building_id) >= target_count:
			continue
		if not _world.is_building_unlocked(_player_id, building_id):
			continue
		if building_id == FIELD_BUILDING_ID and not _ai_wants_field_now():
			continue
		var is_wave2: bool = NEW_BUILDING_IDS.has(building_id)
		if is_wave2 and new_types_started >= MAX_NEW_BUILDING_TYPES_PER_CYCLE:
			continue
		# Bank for the first incomplete plan entry (or its missing prerequisite)
		# instead of skipping ahead to cheaper later entries: keeps the core
		# build order deterministic and lets prerequisites resolve in sequence.
		var resolved_id: StringName = _resolve_prerequisite_building(building_id)
		if resolved_id == &"":
			continue
		if not _can_afford_building(resolved_id):
			if is_finite(_find_placement(resolved_id).x):
				return
			continue
		var plan_definition: BuildingDefinition = _world.get_building_definition(resolved_id)
		if (
			plan_definition != null
			and not _can_spend_preserving_age(plan_definition.get_cost())
		):
			return
		if _try_start_building(builder, resolved_id):
			return
		if is_wave2:
			new_types_started += 1


## True when the AI is within [constant HOUSE_POPULATION_BUFFER] of its
## population cap, has not reached [constant MAX_AI_HOUSES] Houses/sites and
## can build the data-driven +population_bonus House. Deterministic.
func _ai_wants_house_now() -> bool:
	var population: Dictionary = _world.get_population(_player_id)
	if int(population["used"]) + HOUSE_POPULATION_BUFFER < int(population["cap"]):
		return false
	if _count_own_buildings(HOUSE_BUILDING_ID) >= MAX_AI_HOUSES:
		return false
	if not _world.is_building_unlocked(_player_id, HOUSE_BUILDING_ID):
		return false
	var definition: BuildingDefinition = _world.get_building_definition(HOUSE_BUILDING_ID)
	return definition != null and definition.population_bonus > 0


func _try_start_building(builder: SkirmishUnitEntity, building_id: StringName) -> bool:
	var resolved_id: StringName = _resolve_prerequisite_building(building_id)
	if resolved_id == &"":
		return false
	var definition: BuildingDefinition = _world.get_building_definition(resolved_id)
	if definition == null:
		return false
	var resources: Dictionary = _world.get_player_resources(_player_id)
	if not _can_afford_cost(definition.get_cost(), resources):
		return false
	var placement: Vector3 = _find_placement(resolved_id)
	if not is_finite(placement.x):
		return false
	var ids: Array[int] = [builder.entity_id]
	var result: Dictionary = _world.request_build(_player_id, ids, resolved_id, placement)
	var ok: bool = bool(result.get("ok", false))
	if ok:
		# A new construction site was added to the world immediately.
		_invalidate_world_cache()
		_placement_cache.clear()
	else:
		_placement_cache.erase(resolved_id)
	return ok


## True when the AI's current resources afford [param building_id]'s cost.
func _can_afford_building(building_id: StringName) -> bool:
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if definition == null:
		return false
	return _can_afford_cost(definition.get_cost(), _world.get_player_resources(_player_id))


## Resolves [param building_id] to the first missing prerequisite (recursively,
## definition order) so the AI completes prerequisites before their dependent,
## or [param building_id] itself when every prerequisite is already completed.
## Returns &"" while a needed prerequisite is not yet age/nation unlocked or
## the world does not expose prerequisite queries (pre-enforcement worlds).
func _resolve_prerequisite_building(building_id: StringName) -> StringName:
	if (
		_world == null
		or building_id == &""
		or not _world.has_method("get_missing_prerequisites")
	):
		return building_id
	var current_id: StringName = building_id
	for _step: int in range(12):
		var raw_missing: Variant = _world.call("get_missing_prerequisites", _player_id, current_id)
		if not (raw_missing is Array):
			return current_id
		var missing: Array[StringName] = []
		for raw_id: Variant in raw_missing as Array:
			missing.append(StringName(raw_id))
		if missing.is_empty():
			return current_id
		var next_id: StringName = missing[0]
		if next_id == &"" or not _world.is_building_unlocked(_player_id, next_id):
			return &""
		current_id = next_id
	return &""


## Fortification priorities after economy/military: upgrade own Watchtowers /
## Guard Towers in place when affordable, then add a Watchtower (max 2) once a
## constructed Barracks or Archery Range exists and resources are plentiful.
## The AI never builds walls, so it can never wall in its own units.
func _try_fortifications() -> void:
	if _try_upgrade_towers():
		return
	_try_build_extra_watchtower()


func _try_upgrade_towers() -> bool:
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed() or building.is_upgrading() or building.definition == null:
			continue
		if not TOWER_TIER_IDS.has(building.definition.building_id):
			continue
		if building.definition.upgrades_to == &"":
			continue
		var check: Dictionary = _world.can_upgrade_building(_player_id, building.entity_id)
		if not bool(check.get("ok", false)):
			continue
		var result: Dictionary = _world.request_upgrade_building(_player_id, building.entity_id)
		if bool(result.get("ok", false)):
			return true
	return false


## Upgrades completed economy buildings through their authored chain
## (farm->mill, market->bazaar, dock->shipyard, reinforced_wall->great_wall)
## when the target age is unlocked and resources are affordable. One upgrade
## per decision cycle keeps spending deterministic and bounded.
func _try_upgrade_economy_buildings() -> bool:
	for source_id: StringName in ECONOMY_UPGRADE_SOURCES:
		for building: BuildingEntity in _own_buildings():
			if not building.is_alive() or not building.is_constructed() or building.is_upgrading():
				continue
			if building.definition == null or building.definition.building_id != source_id:
				continue
			if building.definition.upgrades_to == &"":
				continue
			var target_definition: BuildingDefinition = _world.get_building_definition(building.definition.upgrades_to)
			if target_definition == null or not _can_spend_preserving_age(target_definition.get_cost()):
				continue
			var check: Dictionary = _world.can_upgrade_building(_player_id, building.entity_id)
			if not bool(check.get("ok", false)):
				continue
			var result: Dictionary = _world.request_upgrade_building(_player_id, building.entity_id)
			if bool(result.get("ok", false)):
				return true
	return false


## True when [param building_id] belongs to one of the tiered production
## building families (base, Veteran or Elite tier).
func _is_tiered_production_building(building_id: StringName) -> bool:
	for base_id: StringName in PRODUCTION_TIER_BASE_IDS:
		var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(base_id)
		if family.has(building_id) or base_id == building_id:
			return true
	return false


## True when [param target_def] unlocks at least one unit for the AI's current
## age that [param current_def] cannot train yet, so the upgrade is worthwhile.
func _upgrade_unlocks_trainable_unit(
	current_def: BuildingDefinition, target_def: BuildingDefinition
) -> bool:
	for unit_id: StringName in target_def.trains:
		if current_def.trains.has(unit_id):
			continue
		if unit_id == PRIEST_UNIT_ID:
			continue
		if _world.get_unit_definition(unit_id) == null:
			continue
		if _world.is_unit_unlocked(_player_id, unit_id):
			return true
	return false


## First candidate index unlocked by the building's current tier (relative to
## the previous tier's trains); base tier (or missing previous tier) starts at 0.
func _tier_added_start_index(
	definition: BuildingDefinition, candidates: Array[StringName]
) -> int:
	if definition == null or definition.tier_level <= BuildingDefinition.MIN_TIER_LEVEL:
		return 0
	for raw_family_id: StringName in SkirmishContentRegistry.get_building_family_ids(definition.building_id):
		var member: BuildingDefinition = SkirmishContentRegistry.get_building_definition(raw_family_id)
		if member == null or member.tier_level != definition.tier_level - 1:
			continue
		for index: int in range(candidates.size()):
			if not member.trains.has(candidates[index]):
				return index
		break
	return 0


## Upgrades one constructed Barracks / Archery Range / Stable in place to its
## next tier (Veteran/Elite) when the target is age-unlocked and affordable,
## unlocks a currently trainable unit, and the building's production queue is
## empty. Each building instance follows its own tier chain; one upgrade per
## decision cycle keeps spending deterministic and bounded (mirrors
## [method _try_upgrade_economy_buildings]).
func _try_upgrade_production_buildings() -> bool:
	for base_id: StringName in PRODUCTION_TIER_BASE_IDS:
		var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(base_id)
		for building: BuildingEntity in _own_buildings():
			if not building.is_alive() or not building.is_constructed() or building.is_upgrading():
				continue
			if building.definition == null or not family.has(building.definition.building_id):
				continue
			if building.definition.upgrades_to == &"":
				continue
			var target_def: BuildingDefinition = _world.get_building_definition(building.definition.upgrades_to)
			if target_def == null or not _upgrade_unlocks_trainable_unit(building.definition, target_def):
				continue
			if not _can_spend_preserving_age(target_def.get_cost()):
				continue
			var check: Dictionary = _world.can_upgrade_building(_player_id, building.entity_id)
			if not bool(check.get("ok", false)):
				continue
			var result: Dictionary = _world.request_upgrade_building(_player_id, building.entity_id)
			if bool(result.get("ok", false)):
				return true
	return false


func _try_build_extra_watchtower() -> bool:
	if _count_towers() >= MAX_TOWERS:
		return false
	if not _has_constructed_military_production():
		return false
	var resources: Dictionary = _world.get_player_resources(_player_id)
	if (
		int(resources.get("wood", 0)) < WATCHTOWER_MIN_WOOD
		or int(resources.get("stone", 0)) < WATCHTOWER_MIN_STONE
	):
		return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return false
	return _try_start_building(builder, &"building.watchtower")


func _count_towers() -> int:
	var count: int = 0
	for building: BuildingEntity in _own_buildings():
		if building.is_alive() and building.definition != null and TOWER_TIER_IDS.has(building.definition.building_id):
			count += 1
	return count


func _has_constructed_military_production() -> bool:
	var production_family: Array[StringName] = []
	for base_id: StringName in [&"building.barracks", &"building.archery_range"]:
		var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(base_id)
		if family.is_empty():
			production_family.append(base_id)
		else:
			production_family.append_array(family)
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed() or building.definition == null:
			continue
		if production_family.has(building.definition.building_id):
			return true
	return false


func _find_placement(building_id: StringName) -> Vector3:
	if _placement_cache.has(building_id):
		return _placement_cache[building_id] as Vector3
	var found: Vector3 = _find_placement_uncached(building_id)
	# Cache valid spots across decisions; impossible spots are re-probed so
	# later map/resource changes can open space. Failed request_build retries
	# erase stale finite entries.
	if is_finite(found.x):
		_placement_cache[building_id] = found
	return found


func _find_placement_uncached(building_id: StringName) -> Vector3:
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	var camp: BuildingEntity = _get_own_town_center()
	if definition == null:
		return Vector3(INF, 0.0, 0.0)
	if camp == null and not is_finite(_home_position.x):
		return Vector3(INF, 0.0, 0.0)
	# One capability check per search; final request_build revalidates fully.
	var capability: Dictionary = _world.can_build_building(_player_id, building_id, false)
	if not bool(capability.get("ok", false)):
		return Vector3(INF, 0.0, 0.0)
	if definition.requires_water:
		return _find_dock_placement(definition)
	if building_id == FIELD_BUILDING_ID:
		# Fields only pay Farm/Mill food inside an own Field aura: never fall
		# back to an out-of-aura ring (it would waste wood and retry forever).
		for aura_building: BuildingEntity in _own_buildings():
			if (
				aura_building == null or not aura_building.is_alive()
				or not aura_building.is_constructed() or aura_building.definition == null
				or not aura_building.definition.requires_field_aura()
			):
				continue
			var field_spot: Vector3 = _find_placement_in_aura(
				aura_building.global_position, definition,
				aura_building.definition.income_field_aura_radius
			)
			if is_finite(field_spot.x):
				return field_spot
		if _first_own_field_aura_building() != null:
			return Vector3(INF, 0.0, 0.0)
	if definition.requires_field_aura():
		for field_building: BuildingEntity in _own_buildings():
			if (
				field_building != null and field_building.is_alive() and field_building.is_constructed()
				and field_building.definition != null and field_building.definition.is_field()
			):
				var farm_spot: Vector3 = _find_placement_in_aura(
					field_building.global_position, definition, definition.income_field_aura_radius
				)
				if is_finite(farm_spot.x):
					return farm_spot
	var bounds: Rect2 = _world.get_bounds()
	var center: Vector3 = camp.global_position if camp != null else _home_position
	var center_radius: float = camp.get_footprint_radius() if camp != null else _town_center_footprint_radius()
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	for ring_extra: float in PLACEMENT_RADII:
		var radius: float = center_radius + definition.get_footprint_radius() + ring_extra
		for step: int in range(PLACEMENT_ANGLE_STEPS):
			var angle: float = TAU * float(step) / float(PLACEMENT_ANGLE_STEPS)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if not bounds.has_point(Vector2(candidate.x, candidate.z)):
				continue
			var check: Dictionary = _world.can_place_building(
				_player_id, building_id, candidate, false, 0.0, true
			)
			if not bool(check.get("ok", false)):
				continue
			if not _ai_placement_has_spacing(building_id, candidate, definition, spacing_obbs):
				continue
			return candidate
	return Vector3(INF, 0.0, 0.0)


## Precomputes the OBBs of every own building once per placement search so the
## ring search does not re-query/re-build them for each candidate angle.
func _own_building_spacing_obbs() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for other: BuildingEntity in _own_buildings():
		if other == null or not is_instance_valid(other) or not other.is_alive():
			continue
		if other.definition == null:
			continue
		result.append(FootprintCollision.make_building_obb(
			other.global_position, other.definition.footprint, other.get_yaw()
		))
	return result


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
	if definition == null or _world == null:
		return true
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, candidate)
	var candidate_obb: Dictionary = FootprintCollision.make_obb(
		Vector2(snapped.x, snapped.z), definition.footprint, 0.0
	)
	for other_obb: Dictionary in other_obbs:
		if FootprintCollision.obb_overlap(candidate_obb, other_obb, AI_BUILDING_SPACING_GAP):
			# Logging is unnecessary; deterministic rejection lets the ring search
			# try the next angle/radius.
			return false
	return true


## First completed own building whose passive income depends on a Field aura.
func _first_own_field_aura_building() -> BuildingEntity:
	for building: BuildingEntity in _own_buildings():
		if (
			building != null and building.is_alive() and building.is_constructed()
			and building.definition != null and building.definition.requires_field_aura()
		):
			return building
	return null


## Deterministic ring search around [param anchor] that stays inside
## [param aura_radius] (with footprint margin) and passes server placement checks.
func _find_placement_in_aura(anchor: Vector3, definition: BuildingDefinition, aura_radius: float) -> Vector3:
	if definition == null or not is_finite(aura_radius):
		return Vector3(INF, 0.0, 0.0)
	var bounds: Rect2 = _world.get_bounds()
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	# Center distance is what PassiveIncomeRules measures; keep a grid-snap
	# safety margin inside the aura while searching wider rings.
	var max_distance: float = aura_radius - FARM_FIELD_AURA_MARGIN
	for ring_distance: float in [2.5, 3.2, 3.9, 4.6, 5.3, 6.0, 6.7]:
		if ring_distance > max_distance:
			continue
		for step: int in range(PLACEMENT_ANGLE_STEPS):
			var angle: float = TAU * float(step) / float(PLACEMENT_ANGLE_STEPS)
			var candidate := Vector3(
				anchor.x + cos(angle) * ring_distance, 0.0, anchor.z + sin(angle) * ring_distance
			)
			if not bounds.has_point(Vector2(candidate.x, candidate.z)):
				continue
			var check: Dictionary = _world.can_place_building(
				_player_id, definition.building_id, candidate, false, 0.0, true
			)
			if not bool(check.get("ok", false)):
				continue
			if not _ai_placement_has_spacing(definition.building_id, candidate, definition, spacing_obbs):
				continue
			var snapped: Vector3 = check.get("position", candidate) as Vector3
			if Vector2(snapped.x - anchor.x, snapped.z - anchor.z).length() > aura_radius - 0.1:
				continue
			return candidate
	return Vector3(INF, 0.0, 0.0)


## Samples shoreline rings around every still water body (main lake, each
## pond/oasis pool and every island coast on ocean/sea maps) and returns the
## nearest spot to the AI Town Center passing full placement validation.
func _find_dock_placement(definition: BuildingDefinition) -> Vector3:
	if not _world.has_water() or definition == null:
		return Vector3(INF, 0.0, 0.0)
	var map_definition: MapDefinition = _world.get_map_definition()
	if map_definition == null:
		return Vector3(INF, 0.0, 0.0)
	var anchor := Vector2(_home_position.x, _home_position.z)
	var camp: BuildingEntity = _get_own_town_center()
	if camp != null:
		anchor = Vector2(camp.global_position.x, camp.global_position.z)
	var candidates: Array[Vector2] = _dock_shore_candidates(map_definition)
	if candidates.is_empty():
		return Vector3(INF, 0.0, 0.0)
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		var da: float = a.distance_squared_to(anchor)
		var db: float = b.distance_squared_to(anchor)
		if not is_equal_approx(da, db):
			return da < db
		return a.x < b.x if not is_equal_approx(a.x, b.x) else a.y < b.y)
	var bounds: Rect2 = _world.get_bounds()
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	for candidate_vec: Vector2 in candidates:
		if not bounds.has_point(candidate_vec):
			continue
		var candidate := Vector3(candidate_vec.x, 0.0, candidate_vec.y)
		var check: Dictionary = _world.can_place_building(
			_player_id, definition.building_id, candidate, false, 0.0, true
		)
		if not bool(check.get("ok", false)):
			continue
		if not _ai_placement_has_spacing(definition.building_id, candidate, definition, spacing_obbs):
			continue
		return candidate
	return Vector3(INF, 0.0, 0.0)


## Deterministic shoreline candidate points for every still water body: land
## points just outside the lake/pond edge, or just inside each island coast on
## ocean maps. The server still performs full placement validation.
func _dock_shore_candidates(map_definition: MapDefinition) -> Array[Vector2]:
	var candidates: Array[Vector2] = []
	for offset: float in DOCK_SHORE_RING_OFFSETS:
		if map_definition.water_radius > 0.0:
			for step: int in range(DOCK_SHORE_ANGLE_STEPS):
				var angle: float = TAU * float(step) / float(DOCK_SHORE_ANGLE_STEPS)
				var radius: float = TerrainShape.water_edge_radius(map_definition, angle) + offset
				candidates.append(
					map_definition.water_center + Vector2(cos(angle), sin(angle)) * radius
				)
		if map_definition.has_ponds():
			for pond_index: int in range(map_definition.extra_water_centers.size()):
				for step: int in range(DOCK_SHORE_ANGLE_STEPS):
					var angle: float = TAU * float(step) / float(DOCK_SHORE_ANGLE_STEPS)
					var radius: float = (
						TerrainShape.pond_edge_radius(map_definition, pond_index, angle) + offset
					)
					candidates.append(
						map_definition.extra_water_centers[pond_index]
						+ Vector2(cos(angle), sin(angle)) * radius
					)
		if map_definition.has_ocean():
			for land_index: int in range(map_definition.land_centers.size()):
				for step: int in range(DOCK_SHORE_ANGLE_STEPS):
					var angle: float = TAU * float(step) / float(DOCK_SHORE_ANGLE_STEPS)
					var coast: float = TerrainShape.land_edge_radius(map_definition, land_index, angle)
					var radius: float = coast - offset
					if radius <= 0.0:
						continue
					candidates.append(
						map_definition.land_centers[land_index]
						+ Vector2(cos(angle), sin(angle)) * radius
					)
	return candidates


## Queues additional Workers before construction spends the wood stockpile.
## Opening behaviour is unchanged (same Worker queue order/costs).
func _try_train_workers_early() -> void:
	var workers_count: int = _own_workers().size()
	var town_center: BuildingEntity = _get_own_town_center()
	if town_center == null:
		return
	# Profile target_workers drives the desired land-worker count while keeping
	# the legacy opening/post-outpost floors so default-profile progression and
	# deterministic opening spends stay stable (boomer trains above the floor).
	var profile_target: int = _profile.target_workers if _profile != null else TARGET_WORKERS
	var worker_goal: int = maxi(TARGET_WORKERS if workers_count <= MIN_WORKERS_TO_KEEP else MIN_WORKERS_FOR_DRILL, profile_target)
	if _is_post_outpost():
		worker_goal = maxi(MAX_WORKERS, profile_target)
	if workers_count >= worker_goal:
		return
	if _queue_length(town_center) >= MAX_QUEUE_PER_BUILDING:
		return
	if _is_saving_for_required_building():
		return
	# Extra Workers are affordable while an age advance is already running (its
	# cost is paid) but not while banking the next age advance: food-priced
	# Workers would otherwise eat the age stockpile.
	if _is_saving_for_age() and not _world.is_advancing_age(_player_id):
		return
	var pending_gate_id: StringName = _pending_building_id()
	if (
		(
			pending_gate_id == &"building.barracks"
			or pending_gate_id == &"building.blacksmith"
			or pending_gate_id == &"building.workshop"
		)
		and not _can_afford_building(pending_gate_id)
	):
		return
	var worker_definition: UnitDefinition = _world.get_unit_definition(&"unit.worker")
	if worker_definition == null:
		return
	var worker_cost: Dictionary = _unit_cost(&"unit.worker")
	if not _can_afford_cost(worker_cost, _world.get_player_resources(_player_id)):
		return
	if not _can_spend_preserving_age(worker_cost):
		return
	_world.request_train(_player_id, town_center.entity_id, &"unit.worker")


func _try_train_units() -> void:
	var holding: bool = _is_post_outpost() and _should_hold_for_building()
	var core_pending: bool = _core_economy_building_pending_unaffordable()
	# Build a small strike force before banking for the next planned structure.
	var fighters: int = _count_fighters()
	# While banking an age advance the age cost reserve is mandatory so Castle
	# and Imperial actually complete instead of draining into endless
	# replacement units. During an age advance every unit is affordable again
	# through _can_spend_preserving_age().
	var holding_for_age_or_core: bool = _is_saving_for_age() or _is_saving_for_required_building()
	var saving_for_age: bool = holding_for_age_or_core and not _world.is_advancing_age(_player_id)
	var army_under_goal: bool = (
		fighters < ARMY_GOAL_DURING_SAVE
		and _is_post_outpost()
		and not holding_for_age_or_core
		and not (_tc_too_tough and _own_age_order() < 4)
	)
	if (_should_save_for_construction() or holding) and fighters >= ARMY_GOAL_DURING_SAVE:
		# Priests are capped at MAX_PRIESTS, so keep training them while saving.
		_try_train_priest()
		return
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed() or building.definition == null or building.is_upgrading():
			continue
		if building.definition.building_id == &"building.town_center":
			continue
		if (
			building.definition.building_id == &"building.dock"
			or building.definition.building_id == &"building.shipyard"
		):
			continue
		if _queue_length(building) >= MAX_QUEUE_PER_BUILDING:
			continue
		var candidates: Array[StringName] = []
		for unit_id: StringName in building.definition.trains:
			# Priests are capped and trained separately in _try_train_priest.
			if unit_id == PRIEST_UNIT_ID:
				continue
			if _world.is_unit_unlocked(_player_id, unit_id):
				candidates.append(unit_id)
		if candidates.is_empty():
			continue
		# Rotate through every trainable unit so the AI fields a diverse army
		# while still falling back to whatever it can currently afford. Food
		# (and every other resource) is checked up front so the rotation skips
		# unaffordable wave-2 units deterministically instead of stalling.
		# Each building keeps its own rotation index; after an in-place tier
		# upgrade the index resets to the newest tier's first added unit so
		# strong units (Swordsman, Crossbowman, Lancer, Man-at-Arms, ...) are
		# trained immediately instead of waiting for a full lower-tier cycle.
		var resources: Dictionary = _world.get_player_resources(_player_id)
		var rotation_state: Dictionary = _building_train_rotations.get(building.entity_id, {}) as Dictionary
		var start: int = 0
		if (
			not rotation_state.is_empty()
			and StringName(rotation_state.get("definition_id", &"")) == building.definition.building_id
		):
			start = int(rotation_state.get("index", 0)) % candidates.size()
		else:
			start = _tier_added_start_index(building.definition, candidates) % candidates.size()
		# Counter-production: when hostile military has been observed, the
		# deterministic CounterProduction ranking (profile counter weights +
		# preferred units + observed composition) reorders the trainable pool
		# ahead of the default rotation. Gates below still filter affordability,
		# core-economy wood holds and age reserves, then rotation is fallback.
		# Counter ordering starts once the minimum strike force exists so the
		# cheap opening rotation still grows the first wave on schedule.
		var ordered_candidates: Array[StringName] = []
		if (
			not _observed_enemy_entries.is_empty() and _profile != null
			and fighters >= MIN_ATTACK_ARMY
		):
			var ranked: Array[Dictionary] = CounterProduction.rank_counters(
				_observed_enemy_entries, candidates, _profile, {"has_water": _world.has_water()}
			)
			for entry: Dictionary in ranked:
				var ranked_id: StringName = entry.get("unit_id", &"") as StringName
				if candidates.has(ranked_id) and not ordered_candidates.has(ranked_id):
					ordered_candidates.append(ranked_id)
		for offset: int in range(candidates.size()):
			var rotation_id: StringName = candidates[(start + offset) % candidates.size()]
			if not ordered_candidates.has(rotation_id):
				ordered_candidates.append(rotation_id)
		for candidate_id: StringName in ordered_candidates:
			var candidate_def: UnitDefinition = _world.get_unit_definition(candidate_id)
			var candidate_cost: Dictionary = _unit_cost(candidate_id)
			if candidate_def == null or not _can_afford_cost(candidate_cost, resources):
				continue
			if core_pending and int(candidate_cost.get("wood", 0)) > 0:
				continue
			if saving_for_age:
				continue
			var reserve_ok: bool = _can_spend_preserving_age(candidate_cost)
			if not army_under_goal and not reserve_ok:
				continue
			var result: Dictionary = _world.request_train(_player_id, building.entity_id, candidate_id)
			if bool(result.get("ok", false)):
				_train_rotation += 1
				_building_train_rotations[building.entity_id] = {
					"definition_id": building.definition.building_id,
					"index": (candidates.find(candidate_id) + 1) % candidates.size(),
				}
				break
	_try_train_priest()


## Trains Priests from a constructed Monastery (Castle age unlock) until the
## AI owns [constant MAX_PRIESTS] living or queued Priests and can afford one.
func _try_train_priest() -> void:
	if not _world.is_unit_unlocked(_player_id, PRIEST_UNIT_ID):
		return
	var definition: UnitDefinition = _world.get_unit_definition(PRIEST_UNIT_ID)
	if definition == null:
		return
	var priest_total: int = 0
	for unit: SkirmishUnitEntity in _own_units():
		if unit.is_alive() and unit.definition != null and unit.definition.unit_id == PRIEST_UNIT_ID:
			priest_total += 1
	if priest_total >= MAX_PRIESTS:
		return
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed() or building.definition == null:
			continue
		if building.definition.building_id != &"building.monastery":
			continue
		if not building.definition.trains.has(PRIEST_UNIT_ID):
			continue
		if _queue_length(building) >= MAX_QUEUE_PER_BUILDING:
			continue
		for entry: Dictionary in _world.get_production_queue_entries(building.entity_id):
			if StringName(entry.get("unit_id", &"")) == PRIEST_UNIT_ID:
				priest_total += 1
		if priest_total >= MAX_PRIESTS:
			return
		var resources: Dictionary = _world.get_player_resources(_player_id)
		if not _can_afford_cost(_unit_cost(PRIEST_UNIT_ID), resources):
			return
		var result: Dictionary = _world.request_train(_player_id, building.entity_id, PRIEST_UNIT_ID)
		if bool(result.get("ok", false)):
			return


## Deterministic conversion tick (~1 s simulated): every living, ready AI Priest
## converts the nearest eligible enemy unit in range (ties: lowest entity id).
func _run_conversion_step() -> void:
	var service: ConversionService = _world.get_conversion_service()
	if service == null:
		return
	var priests: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _own_units():
		if unit == null or not unit.is_alive() or unit.definition == null:
			continue
		if not unit.definition.can_convert or service.is_channeling(unit.entity_id):
			continue
		priests.append(unit)
	if priests.is_empty():
		return
	priests.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	var candidates: Array[SkirmishUnitEntity] = []
	for hostile_id: int in _hostile_player_ids():
		candidates.append_array(_hostile_units(hostile_id))
	candidates.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	for priest: SkirmishUnitEntity in priests:
		if service.get_cooldown_remaining(priest.entity_id) > 0.0:
			continue
		if _world.is_priest_channeling(priest.entity_id):
			continue
		var target_id: int = _pick_conversion_target(priest, candidates, service)
		if target_id <= 0:
			continue
		_world.request_convert_unit(_player_id, priest.entity_id, target_id)


func _pick_conversion_target(
	priest: SkirmishUnitEntity,
	candidates: Array[SkirmishUnitEntity],
	service: ConversionService
) -> int:
	var definition: UnitDefinition = priest.definition
	if definition == null:
		return 0
	var best_id: int = 0
	var best_distance: float = INF
	for target: SkirmishUnitEntity in candidates:
		if target == null or not target.is_alive():
			continue
		if target.owner_player_id == _player_id or target.owner_player_id <= 0:
			continue
		if not _world.is_hostile(_player_id, target.owner_player_id):
			continue
		if not ConversionRules.is_convertible_unit(target.definition):
			continue
		if service.is_converted(target.entity_id):
			continue
		if not ConversionRules.is_within_range(
			priest.global_position, target.global_position, definition.conversion_range
		):
			continue
		var distance: float = _planar_distance(priest.global_position, target.global_position)
		if distance < best_distance - 0.0001:
			best_distance = distance
			best_id = target.entity_id
	return best_id


## Trains one fishing boat first, then rotates affordable warships from a
## constructed Dock until the fleet cap is reached.
func _try_train_ships() -> void:
	var dock: BuildingEntity = null
	for building: BuildingEntity in _own_buildings():
		if (
			building.is_constructed() and building.definition != null
			and (
				building.definition.building_id == &"building.dock"
				or building.definition.building_id == &"building.shipyard"
			)
		):
			dock = building
			break
	if dock == null or dock.definition == null:
		return
	if _queue_length(dock) >= MAX_QUEUE_PER_BUILDING:
		return
	var resources: Dictionary = _world.get_player_resources(_player_id)
	var queued: Array[StringName] = _world.get_production_queue(dock.entity_id)
	# Crossing maps train a transport first (profile max_ships=0 still gets one).
	if _naval_crossing_needed and _count_transport_ships() == 0 and not queued.has(TRANSPORT_SHIP_ID):
		if dock.definition.trains.has(TRANSPORT_SHIP_ID) and _world.is_unit_unlocked(_player_id, TRANSPORT_SHIP_ID):
			var transport_def: UnitDefinition = _world.get_unit_definition(TRANSPORT_SHIP_ID)
			if transport_def != null and _can_afford_cost(_unit_cost(TRANSPORT_SHIP_ID), resources):
				var transport_result: Dictionary = _world.request_train(_player_id, dock.entity_id, TRANSPORT_SHIP_ID)
				if bool(transport_result.get("ok", false)):
					return
	if _count_fishing_boats() == 0 and not queued.has(&"unit.fishing_boat"):
		var boat_def: UnitDefinition = _world.get_unit_definition(&"unit.fishing_boat")
		if boat_def == null or _can_afford_cost(boat_def.get_cost(), resources):
			var boat_result: Dictionary = _world.request_train(_player_id, dock.entity_id, &"unit.fishing_boat")
			if bool(boat_result.get("ok", false)):
				return
	# Merchant Cog: armed trade income after the first fishing boat, capped at two,
	# never queued twice; while a cog is pending the AI saves for it before warships.
	var cog_def: UnitDefinition = _pending_merchant_cog_definition()
	if cog_def != null:
		if _can_afford_cost(cog_def.get_cost(), resources):
			var cog_result: Dictionary = _world.request_train(_player_id, dock.entity_id, MERCHANT_COG_ID)
			if bool(cog_result.get("ok", false)):
				return
		return
	# Merchant cogs are trade vessels and do not consume the warship fleet cap.
	# Fleet cap comes from the AI profile; a crossing map with zero ships still
	# keeps one transport slot (already trained above).
	var fleet_cap: int = _profile.max_ships if _profile != null else MAX_SHIPS
	if _naval_crossing_needed:
		fleet_cap = maxi(fleet_cap, 1)
	if _count_ships() - _count_merchant_cogs() >= fleet_cap:
		return
	if _count_transport_ships() == 0 and _naval_crossing_needed:
		return
	var candidates: Array[StringName] = []
	for unit_id: StringName in WARSHIP_IDS:
		if not dock.definition.trains.has(unit_id) or not _world.is_unit_unlocked(_player_id, unit_id):
			continue
		var ship_def: UnitDefinition = _world.get_unit_definition(unit_id)
		if ship_def != null and _can_afford_cost(ship_def.get_cost(), resources):
			candidates.append(unit_id)
	if candidates.is_empty():
		return
	var start: int = _ship_rotation % candidates.size()
	for offset: int in range(candidates.size()):
		var candidate_id: StringName = candidates[(start + offset) % candidates.size()]
		var result: Dictionary = _world.request_train(_player_id, dock.entity_id, candidate_id)
		if bool(result.get("ok", false)):
			_ship_rotation += 1
			return


func _count_ships() -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in _own_units():
		if unit.is_alive() and unit.is_naval():
			count += 1
	return count


func _count_fishing_boats() -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in _own_units():
		if unit.is_alive() and unit.is_naval() and unit.is_worker():
			count += 1
	return count


## First constructed Dock/Shipyard owned by the AI (null when none exists yet).
func _constructed_dock_or_shipyard() -> BuildingEntity:
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed() or building.definition == null:
			continue
		if (
			building.definition.building_id == &"building.dock"
			or building.definition.building_id == &"building.shipyard"
		):
			return building
	return null


## Merchant Cog definition when the AI still wants one (fishing boat afloat,
## trainer lists the cog, unit unlocked, fewer than two cogs, none queued, pop room).
func _pending_merchant_cog_definition() -> UnitDefinition:
	if _count_fishing_boats() == 0 or _count_merchant_cogs() >= MAX_MERCHANT_COGS:
		return null
	var dock: BuildingEntity = _constructed_dock_or_shipyard()
	if dock == null or dock.definition == null or not dock.definition.trains.has(MERCHANT_COG_ID):
		return null
	if not _world.is_unit_unlocked(_player_id, MERCHANT_COG_ID):
		return null
	if _world.get_production_queue(dock.entity_id).has(MERCHANT_COG_ID):
		return null
	var cog_def: UnitDefinition = _world.get_unit_definition(MERCHANT_COG_ID)
	if cog_def == null:
		return null
	var population: Dictionary = _world.get_population(_player_id)
	if int(population["used"]) + cog_def.population_cost > int(population["cap"]):
		return null
	return cog_def


## First ship priority: once a Dock is up and no Fishing Boat exists or is
## queued, hold optional spending until that first ship is started so barracks
## and tech costs cannot starve the naval opening.
func _needs_first_ship() -> bool:
	var dock: BuildingEntity = _constructed_dock_or_shipyard()
	if dock == null or _count_fishing_boats() > 0:
		return false
	if _world.get_production_queue(dock.entity_id).has(&"unit.fishing_boat"):
		return false
	return _world.get_unit_definition(&"unit.fishing_boat") != null


## True while optional AI spending is paused so the next Merchant Cog can be
## afforded (workers keep gathering, so core economy is not starved).
func _is_saving_for_merchant_cog() -> bool:
	var cog_def: UnitDefinition = _pending_merchant_cog_definition()
	if cog_def == null:
		return false
	return not _can_afford_cost(cog_def.get_cost(), _world.get_player_resources(_player_id))


func _count_merchant_cogs() -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in _own_units():
		if unit.is_alive() and unit.definition != null and unit.definition.unit_id == MERCHANT_COG_ID:
			count += 1
	return count


func _try_drill_worker() -> bool:
	var workers: Array[SkirmishUnitEntity] = _own_workers()
	if workers.size() < MIN_WORKERS_FOR_DRILL:
		return false
	var candidates: Array[Dictionary] = []
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed() or building.definition == null:
			continue
		if building.definition.requires_water:
			continue
		for unit_id: StringName in building.definition.trains:
			var definition: UnitDefinition = _world.get_unit_definition(unit_id)
			# Never convert Workers into soldiers or ships; only distinct
			# land worker-type targets are legal drill conversions.
			if definition == null or not definition.is_worker() or definition.is_naval() or unit_id == &"unit.worker":
				continue
			if not _world.is_unit_unlocked(_player_id, unit_id):
				continue
			candidates.append({"building": building, "unit_id": unit_id})
	if candidates.is_empty():
		return false
	var worker: SkirmishUnitEntity = _pick_drill_worker(workers)
	if worker == null:
		return false
	var count: int = candidates.size()
	var start: int = _drill_rotation % count
	for offset: int in range(count):
		var candidate: Dictionary = candidates[(start + offset) % count]
		var building: BuildingEntity = candidate["building"] as BuildingEntity
		var unit_id: StringName = candidate["unit_id"] as StringName
		var check: Dictionary = _world.can_drill_worker(_player_id, worker.entity_id, building.entity_id, unit_id)
		if not bool(check.get("ok", false)):
			continue
		var result: Dictionary = _world.request_drill_worker(_player_id, worker.entity_id, building.entity_id, unit_id)
		if bool(result.get("ok", false)):
			_invalidate_world_cache()
			_drill_rotation += 1
			return true
	return false


func _pick_drill_worker(workers: Array[SkirmishUnitEntity]) -> SkirmishUnitEntity:
	# Prefer the Builder (keeps Miner/Farmer specialties alive for the economy
	# coverage checks), then a spare Farmer when two exist, never an active
	# construction crew, and never the sole Miner.
	var miner_count: int = 0
	var farmer_count: int = 0
	for worker: SkirmishUnitEntity in workers:
		match worker.get_specialization():
			SPECIALIZATION_MINER: miner_count += 1
			SPECIALIZATION_FARMER: farmer_count += 1
	var builder_candidate: SkirmishUnitEntity = null
	var builder_busy: bool = false
	var spare_farmer: SkirmishUnitEntity = null
	var idle_candidate: SkirmishUnitEntity = null
	var generic_candidate: SkirmishUnitEntity = null
	for worker: SkirmishUnitEntity in workers:
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD:
			if worker.get_specialization() == SPECIALIZATION_BUILDER:
				builder_busy = true
			continue
		var spec_id: StringName = worker.get_specialization()
		if spec_id == SPECIALIZATION_BUILDER:
			if builder_candidate == null:
				builder_candidate = worker
			continue
		if spec_id == SPECIALIZATION_MINER and miner_count <= 1:
			continue
		if spec_id == SPECIALIZATION_FARMER:
			if farmer_count >= 2 and spare_farmer == null:
				spare_farmer = worker
			continue
		if task == SkirmishUnitEntity.TASK_IDLE or task == SkirmishUnitEntity.TASK_MOVE:
			if idle_candidate == null:
				idle_candidate = worker
		elif generic_candidate == null:
			generic_candidate = worker
	if builder_candidate != null:
		return builder_candidate
	if builder_busy:
		# Wait for the Builder to finish the active site instead of drilling a
		# Farmer and slowing both food/wood income and construction.
		return null
	if spare_farmer != null:
		return spare_farmer
	if idle_candidate != null:
		return idle_candidate
	if generic_candidate != null:
		return generic_candidate
	for worker: SkirmishUnitEntity in workers:
		if worker.get_worker_task() != SkirmishUnitEntity.TASK_BUILD:
			return worker
	return null


func _queue_length(building: BuildingEntity) -> int:
	return _world.get_production_queue(building.entity_id).size()


func _count_fighters() -> int:
	# Nation heroes are defenders/escorts, not a substitute for trained army.
	var count: int = 0
	for unit: SkirmishUnitEntity in _own_units():
		if not unit.is_worker() and unit.is_alive() and not _is_hero_unit(unit):
			count += 1
	return count


## Nation-unique building owned by the AI's assigned nation (first entry), or
## &"" when the nation has none / no nation is active on the world.
func _nation_unique_building_id() -> StringName:
	var nation: NationDefinition = _world.get_player_nation(_player_id)
	if nation == null or nation.unique_buildings.is_empty():
		return &""
	return nation.unique_buildings[0]


## True while the AI still wants one copy of its nation-unique building and its
## unlock age has been reached (unconfigured worlds never unlock nation items).
func _wants_nation_unique_building() -> bool:
	var unique_id: StringName = _nation_unique_building_id()
	if unique_id == &"" or _count_own_buildings(unique_id) >= 1:
		return false
	if not _world.is_building_unlocked(_player_id, unique_id):
		return false
	# Only claim the unique slot when its prerequisites are already done; never
	# detour the core Barracks/Blacksmith age plan into an optional unique chain.
	if _world.has_method("get_missing_prerequisites"):
		var raw_missing: Variant = _world.call("get_missing_prerequisites", _player_id, unique_id)
		if raw_missing is Array and not (raw_missing as Array).is_empty():
			return false
	return true


func _next_planned_building_id() -> StringName:
	for entry: Dictionary in BUILD_PLAN:
		var building_id: StringName = entry["id"] as StringName
		if building_id == NATION_UNIQUE_PLAN_ANCHOR and _wants_nation_unique_building():
			return _resolve_prerequisite_building(_nation_unique_building_id())
		if _count_own_buildings(building_id) >= int(entry["count"]):
			continue
		if not _world.is_building_unlocked(_player_id, building_id):
			continue
		if building_id == FIELD_BUILDING_ID and not _ai_wants_field_now():
			continue
		return _resolve_prerequisite_building(building_id)
	if _wants_nation_unique_building():
		return _resolve_prerequisite_building(_nation_unique_building_id())
	return &""


## Next building the construction step would try (age-required first, then the
## first incomplete unlocked plan entry), or &"" when nothing is pending.
func _pending_building_id() -> StringName:
	if _get_own_town_center() == null:
		return &""
	for building: BuildingEntity in _own_buildings():
		if not building.is_constructed():
			return &""
	var required_id: StringName = _required_building_for_next_age()
	if required_id != &"" and _world.is_building_unlocked(_player_id, required_id):
		return _resolve_prerequisite_building(required_id)
	return _next_planned_building_id()


## True when the AI is banking resources toward an age-unlocked pending
## building; optional workers/drills/training are held so it can be afforded.
func _should_hold_for_building() -> bool:
	# Nothing left to bank for at the final age or without a Town Center: the
	# AI fields its army instead of hoarding for optional construction.
	if _get_own_town_center() == null or _world.get_next_age_definition(_player_id) == null:
		return false
	var pending_id: StringName = _pending_building_id()
	if pending_id == &"":
		return false
	var definition: BuildingDefinition = _world.get_building_definition(pending_id)
	if definition == null or not is_finite(_find_placement(pending_id).x):
		return false
	var resources: Dictionary = _world.get_player_resources(_player_id)
	return not _can_afford_cost(definition.get_cost(), resources)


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
	# Final age or lost Town Center: optional construction no longer holds troops.
	if _get_own_town_center() == null or _world.get_next_age_definition(_player_id) == null:
		return false
	var next_id: StringName = _next_planned_building_id()
	if next_id == &"":
		return false
	var definition: BuildingDefinition = _world.get_building_definition(next_id)
	if definition == null or not is_finite(_find_placement(next_id).x):
		return false
	var resources: Dictionary = _world.get_player_resources(_player_id)
	return not _can_afford_cost(definition.get_cost(), resources)


## Prefers a Builder-specialized Worker for construction, else the first one.
func _pick_builder_worker() -> SkirmishUnitEntity:
	var workers: Array[SkirmishUnitEntity] = _own_workers()
	if workers.is_empty():
		return null
	for worker: SkirmishUnitEntity in workers:
		if worker.get_specialization() == SPECIALIZATION_BUILDER:
			return worker
	return workers[0]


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
	_crossing_phase = &""
	_crossing_ship_id = 0
	_crossing_phase_time = 0.0
	_crossing_stuck_time = 0.0
	_crossing_last_ship_position = Vector3.INF
	_crossing_home_water = Vector3.INF
	_crossing_home_land = Vector3.INF
	_crossing_target_water = Vector3.INF
	_crossing_target_land = Vector3.INF
	_crossing_candidates.clear()
	_crossing_candidate_index = 0
	_crossing_target_island = -1


## Primary hostile HQ position (Town Center first, then any building/unit).
func _enemy_hq_position() -> Vector3:
	if _world == null:
		return Vector3.INF
	var hostiles: Array[int] = _hostile_player_ids()
	for hostile_id: int in hostiles:
		for building: BuildingEntity in _hostile_buildings(hostile_id):
			if building != null and building.is_alive() and building.definition != null:
				if building.definition.building_id == &"building.town_center":
					return building.global_position
	for hostile_id: int in hostiles:
		for building: BuildingEntity in _hostile_buildings(hostile_id):
			if building != null and building.is_alive() and building.definition != null:
				return building.global_position
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _hostile_units(hostile_id):
			if unit != null and unit.is_alive():
				return unit.global_position
	return Vector3.INF


## True when the map has ocean islands and the enemy HQ sits on a different
## island than the AI Town Center (land armies need a naval transport).
func _requires_naval_crossing() -> bool:
	if _world == null or not _world.has_water():
		return false
	var definition: MapDefinition = _world.get_map_definition()
	if definition == null or not definition.has_ocean():
		return false
	var target: Vector3 = _enemy_hq_position()
	if not target.is_finite():
		return false
	var home: Vector3 = _get_own_town_center_position()
	return AiTacticsRules.requires_naval_crossing(definition, home, target)


func _update_naval_crossing_target() -> void:
	var needed: bool = _requires_naval_crossing()
	if not needed:
		if _naval_crossing_needed:
			_reset_crossing_state()
		_naval_crossing_needed = false
		return
	_naval_crossing_needed = true
	var definition: MapDefinition = _world.get_map_definition()
	var target_island: int = AiTacticsRules.island_index_at(definition, _enemy_hq_position())
	if target_island != _crossing_target_island:
		_crossing_target_island = target_island
		_crossing_candidates.clear()
		_crossing_candidate_index = 0
		_crossing_target_water = Vector3.INF
		_crossing_target_land = Vector3.INF
		_crossing_phase = &""
		_crossing_phase_time = 0.0
		_crossing_stuck_time = 0.0
		_crossing_last_ship_position = Vector3.INF


func _count_transport_ships() -> int:
	var count: int = 0
	if _world == null:
		return 0
	for unit: SkirmishUnitEntity in _own_units():
		if unit == null or not unit.is_alive() or unit.definition == null:
			continue
		if unit.definition.unit_id == TRANSPORT_SHIP_ID:
			count += 1
	return count


func _pick_transport_ship() -> SkirmishUnitEntity:
	if _world == null:
		return null
	for unit: SkirmishUnitEntity in _own_units():
		if unit == null or not unit.is_alive() or unit.definition == null:
			continue
		if unit.definition.unit_id == TRANSPORT_SHIP_ID:
			return unit
	return null


## Crossing transport policy: queues/saves for one transport ship regardless
## of profile max_ships. Returns true while optional spending should be held.
func _ensure_crossing_transport() -> bool:
	if _world == null or not _naval_crossing_needed:
		return false
	var dock: BuildingEntity = _constructed_dock_or_shipyard()
	if dock == null or dock.definition == null:
		return false
	if _count_transport_ships() > 0:
		return false
	var queued: Array[StringName] = _world.get_production_queue(dock.entity_id)
	if queued.has(TRANSPORT_SHIP_ID):
		return false
	if not dock.definition.trains.has(TRANSPORT_SHIP_ID):
		return false
	if not _world.is_unit_unlocked(_player_id, TRANSPORT_SHIP_ID):
		return false
	if _queue_length(dock) >= MAX_QUEUE_PER_BUILDING:
		return false
	var definition: UnitDefinition = _world.get_unit_definition(TRANSPORT_SHIP_ID)
	if definition == null:
		return false
	var cost: Dictionary = _unit_cost(TRANSPORT_SHIP_ID)
	if not _can_afford_cost(cost, _world.get_player_resources(_player_id)):
		return true
	var result: Dictionary = _world.request_train(_player_id, dock.entity_id, TRANSPORT_SHIP_ID)
	return bool(result.get("ok", false))


## Resolves a reachable point in [param domain] nearest to [param desired].
func _resolve_domain_point(desired: Vector3, domain: StringName) -> Vector3:
	if _world == null or not desired.is_finite():
		return Vector3.INF
	if not _world.has_method("resolve_reachable_destination"):
		return Vector3.INF
	var resolved: Vector3 = _world.resolve_reachable_destination(
		Vector2(desired.x, desired.z), Vector2(desired.x, desired.z),
		SkirmishWorld.UNIT_BODY_RADIUS, domain
	)
	if not resolved.is_finite():
		return Vector3.INF
	if domain == &"naval":
		if not _world.is_naval_water_position(resolved.x, resolved.z, 0.1):
			return Vector3.INF
		return Vector3(resolved.x, _world.get_water_level(), resolved.z)
	return Vector3(resolved.x, 0.0, resolved.z)


## Deterministic shore landing candidates on the enemy island facing home.
func _build_crossing_candidates(home_water: Vector3) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _world == null:
		return result
	var definition: MapDefinition = _world.get_map_definition()
	if definition == null or not definition.has_ocean():
		return result
	if _crossing_target_island < 0 or _crossing_target_island >= definition.land_centers.size():
		return result
	var center: Vector2 = definition.land_centers[_crossing_target_island]
	if _crossing_target_island >= definition.land_radii.size():
		return result
	var radius: float = definition.land_radii[_crossing_target_island]
	if radius <= 0.0:
		return result
	var own_home: Vector3 = _get_own_town_center_position()
	var base_angle: float = atan2(own_home.z - center.y, own_home.x - center.x)
	if not is_finite(base_angle):
		base_angle = 0.0
	var bounds: Rect2 = _world.get_bounds()
	for step_index: int in range(CROSSING_LANDING_ANGLE_STEPS):
		var offset: int = 0
		if step_index > 0:
			var half: int = (step_index + 1) / 2
			offset = half if step_index % 2 == 1 else -half
		var angle: float = base_angle + TAU * float(offset) / float(CROSSING_LANDING_ANGLE_STEPS)
		var ring: float = maxf(radius - CROSSING_LANDING_INSET, 1.0)
		var lx: float = center.x + cos(angle) * ring
		var lz: float = center.y + sin(angle) * ring
		if not bounds.has_point(Vector2(lx, lz)):
			continue
		if _world.is_water_position(lx, lz, 0.05):
			continue
		var land_desired := Vector3(lx, 0.0, lz)
		var land_point: Vector3 = _resolve_domain_point(land_desired, &"land")
		if not land_point.is_finite() or _planar_distance(land_point, land_desired) > 0.8:
			continue
		var water_point: Vector3 = _resolve_domain_point(land_point, &"naval")
		if not water_point.is_finite():
			continue
		if _planar_distance(water_point, land_point) > AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE - 0.1:
			continue
		if home_water.is_finite() and _world.has_method("can_naval_reach"):
			if not _world.can_naval_reach(
				Vector2(home_water.x, home_water.z), Vector2(water_point.x, water_point.z)
			):
				continue
		result.append({"land": land_point, "water": water_point})
		if result.size() >= CROSSING_MAX_CANDIDATE_TRIES:
			break
	return result


func _has_landed_attackers() -> bool:
	if _world == null:
		return false
	if not _naval_crossing_needed:
		return true
	var definition: MapDefinition = _world.get_map_definition()
	if definition == null:
		return true
	var target_island: int = AiTacticsRules.island_index_at(definition, _enemy_hq_position())
	if target_island < 0:
		return true
	for unit: SkirmishUnitEntity in _own_units():
		if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
			continue
		if _is_hero_unit(unit):
			continue
		if AiTacticsRules.island_index_at(definition, unit.global_position) == target_island:
			return true
	return false


func _apply_crossing_candidate() -> void:
	if _crossing_candidates.is_empty():
		_crossing_target_land = Vector3.INF
		_crossing_target_water = Vector3.INF
		return
	var index: int = clampi(_crossing_candidate_index, 0, _crossing_candidates.size() - 1)
	var candidate: Dictionary = _crossing_candidates[index]
	_crossing_target_land = candidate.get("land", Vector3.INF) as Vector3
	_crossing_target_water = candidate.get("water", Vector3.INF) as Vector3


func _crossing_advance_candidate() -> void:
	if not _crossing_candidates.is_empty():
		_crossing_candidate_index = (_crossing_candidate_index + 1) % _crossing_candidates.size()
		_apply_crossing_candidate()
	_crossing_phase_time = 0.0
	_crossing_stuck_time = 0.0
	_crossing_last_ship_position = Vector3.INF


func _crossing_eligible_fighters(exclude_landed: bool) -> Array[int]:
	var result: Array[int] = []
	if _world == null:
		return result
	var definition_map: MapDefinition = _world.get_map_definition()
	for unit: SkirmishUnitEntity in _own_units():
		if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
			continue
		if _is_hero_unit(unit):
			continue
		if unit.definition == null or not TransportRules.can_embark_unit(unit.definition):
			continue
		if unit.definition.can_convert and _world.is_priest_channeling(unit.entity_id):
			continue
		if exclude_landed and definition_map != null and _crossing_target_island >= 0:
			if AiTacticsRules.island_index_at(definition_map, unit.global_position) == _crossing_target_island:
				continue
		result.append(unit.entity_id)
	return result


func _crossing_order_ship_move(ship: SkirmishUnitEntity, target: Vector3) -> void:
	if ship == null or not target.is_finite():
		return
	if (
		ship.get_task() == SkirmishUnitEntity.TASK_MOVE
		and _planar_distance(ship.get_move_target(), target) <= 2.0
	):
		return
	_world.request_move(_player_id, [ship.entity_id], target)


func _track_crossing_ship_progress(ship: SkirmishUnitEntity, active: bool) -> void:
	if ship == null:
		return
	if not active:
		_crossing_stuck_time = 0.0
		_crossing_last_ship_position = ship.global_position
		return
	if _crossing_last_ship_position.is_finite():
		if _planar_distance(ship.global_position, _crossing_last_ship_position) < 0.2:
			_crossing_stuck_time += DECISION_INTERVAL_SECONDS
		else:
			_crossing_stuck_time = 0.0
	else:
		_crossing_stuck_time = 0.0
	_crossing_last_ship_position = ship.global_position
	if _crossing_stuck_time >= CROSSING_STUCK_SECONDS:
		var threshold: int = int(CROSSING_STUCK_SECONDS)
		if threshold > 0 and int(_crossing_stuck_time) % threshold == 0:
			var retry_target: Vector3 = (
				_crossing_target_water if _crossing_phase == &"sail" else _crossing_home_water
			)
			if retry_target.is_finite():
				_world.request_move(_player_id, [ship.entity_id], retry_target)


func _crossing_landing_for_ship(ship: SkirmishUnitEntity, fallback_land: Vector3) -> Vector3:
	if ship == null or _world == null:
		return Vector3.INF
	if _world.has_method("get_ship_landing_target") and _world.has_method("validate_ship_landing"):
		var raw: Variant = _world.call(
			"get_ship_landing_target", ship.entity_id, {"max_distance": 3.0}
		)
		if raw is Dictionary and bool((raw as Dictionary).get("ok", false)):
			var raw_position: Variant = (raw as Dictionary).get("position", null)
			if raw_position is Vector3 and (raw_position as Vector3).is_finite():
				var check: Variant = _world.call("validate_ship_landing", ship.entity_id, raw_position)
				if check is Dictionary and bool((check as Dictionary).get("ok", false)):
					return raw_position as Vector3
		if fallback_land.is_finite():
			var fallback_check: Variant = _world.call("validate_ship_landing", ship.entity_id, fallback_land)
			if fallback_check is Dictionary and bool((fallback_check as Dictionary).get("ok", false)):
				return fallback_land
	return Vector3.INF


func _crossing_begin_sail(ship: SkirmishUnitEntity) -> void:
	_crossing_phase = &"sail"
	_crossing_phase_time = 0.0
	_crossing_stuck_time = 0.0
	_crossing_last_ship_position = ship.global_position if ship != null else Vector3.INF


func _crossing_step_load(ship: SkirmishUnitEntity) -> void:
	var home_water: Vector3 = _crossing_home_water
	if home_water.is_finite() and _planar_distance(ship.global_position, home_water) > 0.7:
		_crossing_order_ship_move(ship, home_water)
		_track_crossing_ship_progress(ship, true)
		if _crossing_stuck_time >= CROSSING_STUCK_RESET_SECONDS:
			_crossing_home_land = Vector3.INF
			_crossing_home_water = Vector3.INF
			_crossing_candidates.clear()
			_crossing_stuck_time = 0.0
			_crossing_last_ship_position = Vector3.INF
		return
	_track_crossing_ship_progress(ship, false)
	var passenger_count: int = _world.get_ship_passenger_count(ship.entity_id)
	if passenger_count == 0:
		# Travel time to the loading shore does not count against the embark
		# wait timeout; the timer starts once the first passenger is aboard.
		_crossing_phase_time = 0.0
	var capacity: int = _world.get_ship_transport_capacity(ship.entity_id)
	if capacity <= 0:
		capacity = TRANSPORT_CAPACITY_FALLBACK
	if passenger_count >= capacity:
		_crossing_begin_sail(ship)
		return
	var eligible: Array[int] = _crossing_eligible_fighters(true)
	if eligible.is_empty():
		if passenger_count > 0:
			_crossing_begin_sail(ship)
		return
	var landing_pos: Vector3 = _crossing_landing_for_ship(ship, _crossing_home_land)
	if not landing_pos.is_finite():
		# Ship needs a tighter shoreline anchor before troops can board.
		var fallback_water: Vector3 = _crossing_home_water
		if fallback_water.is_finite() and _planar_distance(ship.global_position, fallback_water) > 0.2:
			_crossing_order_ship_move(ship, fallback_water)
		return
	var origin: Vector3 = landing_pos
	eligible.sort_custom(func(a: int, b: int) -> bool:
		var unit_a: SkirmishUnitEntity = _world.get_unit_by_id(a)
		var unit_b: SkirmishUnitEntity = _world.get_unit_by_id(b)
		var da: float = _planar_distance(unit_a.global_position, origin) if unit_a != null else INF
		var db: float = _planar_distance(unit_b.global_position, origin) if unit_b != null else INF
		if absf(da - db) > 0.0001:
			return da < db
		return a < b)
	var free_slots: int = capacity - passenger_count
	for entity_id: int in eligible:
		if free_slots <= 0:
			break
		var unit: SkirmishUnitEntity = _world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if _planar_distance(unit.global_position, ship.global_position) <= AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS - 0.15:
			if _world.request_embark_unit(_player_id, ship.entity_id, entity_id):
				_invalidate_world_cache()
				free_slots -= 1
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _planar_distance(unit.get_move_target(), landing_pos) <= 1.5
		):
			continue
		_world.request_move(_player_id, [entity_id], landing_pos)
	passenger_count = _world.get_ship_passenger_count(ship.entity_id)
	var remaining: Array[int] = _crossing_eligible_fighters(true)
	if passenger_count >= capacity or (
		passenger_count > 0
		and (remaining.is_empty() or _crossing_phase_time >= CROSSING_LOAD_WAIT_SECONDS)
	):
		_crossing_begin_sail(ship)


func _crossing_finish_or_next(ship: SkirmishUnitEntity) -> void:
	_crossing_phase_time = 0.0
	_crossing_stuck_time = 0.0
	_crossing_last_ship_position = ship.global_position if ship != null else Vector3.INF
	if _enemy_hq_position().is_finite() and not _crossing_eligible_fighters(true).is_empty():
		_crossing_phase = &"load"
	else:
		_crossing_phase = &"done"


func _crossing_try_begin_unload(ship: SkirmishUnitEntity) -> bool:
	if _planar_distance(ship.global_position, _crossing_target_water) <= CROSSING_ARRIVE_DISTANCE:
		_crossing_phase = &"unload"
		_crossing_phase_time = 0.0
		_crossing_stuck_time = 0.0
		_crossing_last_ship_position = ship.global_position
		return true
	if _crossing_target_land.is_finite():
		var check: Variant = _world.call("validate_ship_landing", ship.entity_id, _crossing_target_land)
		if check is Dictionary and bool((check as Dictionary).get("ok", false)):
			_crossing_phase = &"unload"
			_crossing_phase_time = 0.0
			_crossing_stuck_time = 0.0
			_crossing_last_ship_position = ship.global_position
			return true
	return false


func _crossing_step_sail(ship: SkirmishUnitEntity) -> void:
	if _world.get_ship_passenger_count(ship.entity_id) <= 0:
		_crossing_phase = &"load"
		_crossing_phase_time = 0.0
		_crossing_stuck_time = 0.0
		_crossing_last_ship_position = ship.global_position
		return
	if not _crossing_target_water.is_finite():
		_crossing_advance_candidate()
		return
	if _crossing_try_begin_unload(ship):
		return
	_crossing_order_ship_move(ship, _crossing_target_water)
	_track_crossing_ship_progress(ship, true)
	if _crossing_stuck_time >= CROSSING_STUCK_RESET_SECONDS:
		_crossing_advance_candidate()


func _crossing_step_unload(ship: SkirmishUnitEntity) -> void:
	if _world.get_ship_passenger_count(ship.entity_id) <= 0:
		_crossing_finish_or_next(ship)
		return
	var landing_pos: Vector3 = _crossing_landing_for_ship(ship, _crossing_target_land)
	if not landing_pos.is_finite():
		if _crossing_phase_time >= CROSSING_LOAD_WAIT_SECONDS:
			_crossing_advance_candidate()
			_crossing_phase = &"sail"
			_crossing_phase_time = 0.0
			_crossing_last_ship_position = Vector3.INF
		return
	var landed_any: bool = false
	for _attempt: int in range(12):
		if _world.get_ship_passenger_count(ship.entity_id) <= 0:
			break
		var raw: Variant = _world.request_ship_landing(_player_id, ship.entity_id, landing_pos)
		if not (raw is Dictionary) or not bool((raw as Dictionary).get("ok", false)):
			break
		_invalidate_world_cache()
		landed_any = true
	if _world.get_ship_passenger_count(ship.entity_id) <= 0:
		_crossing_finish_or_next(ship)
	elif not landed_any and _crossing_phase_time >= CROSSING_LOAD_WAIT_SECONDS:
		_crossing_advance_candidate()
		_crossing_phase = &"sail"
		_crossing_phase_time = 0.0
		_crossing_last_ship_position = Vector3.INF


func _run_naval_crossing_step() -> void:
	if _world == null or not _naval_crossing_needed or _crossing_target_island < 0:
		return
	if not _world.has_method("request_embark_unit") or not _world.has_method("request_ship_landing"):
		return
	var ship: SkirmishUnitEntity = _pick_transport_ship()
	if ship == null:
		_crossing_ship_id = 0
		_crossing_phase = &"waiting_ship"
		_crossing_phase_time = 0.0
		_crossing_stuck_time = 0.0
		_crossing_last_ship_position = Vector3.INF
		return
	if ship.entity_id != _crossing_ship_id:
		_crossing_ship_id = ship.entity_id
		_crossing_phase = &"load"
		_crossing_phase_time = 0.0
		_crossing_stuck_time = 0.0
		_crossing_last_ship_position = Vector3.INF
	if _crossing_phase == &"" or _crossing_phase == &"waiting_ship":
		_crossing_phase = &"load"
		_crossing_phase_time = 0.0
		_crossing_stuck_time = 0.0
	var dock: BuildingEntity = _constructed_dock_or_shipyard()
	var anchor_source: Vector3 = dock.global_position if dock != null else ship.global_position
	if _crossing_home_land == Vector3.INF or _crossing_phase == &"load":
		var land_anchor: Vector3 = _resolve_domain_point(anchor_source, &"land")
		if not land_anchor.is_finite():
			land_anchor = _resolve_domain_point(ship.global_position, &"land")
		if land_anchor.is_finite():
			var water_anchor: Vector3 = _resolve_domain_point(land_anchor, &"naval")
			if water_anchor.is_finite():
				_crossing_home_land = land_anchor
				_crossing_home_water = water_anchor
	if _crossing_candidates.is_empty():
		var home_water: Vector3 = _crossing_home_water if _crossing_home_water.is_finite() else ship.global_position
		_crossing_candidates = _build_crossing_candidates(home_water)
		if _crossing_candidates.is_empty():
			return
		_crossing_candidate_index = clampi(_crossing_candidate_index, 0, _crossing_candidates.size() - 1)
		_apply_crossing_candidate()
	_crossing_phase_time += DECISION_INTERVAL_SECONDS
	match _crossing_phase:
		&"load":
			_crossing_step_load(ship)
		&"sail":
			_crossing_step_sail(ship)
		&"unload":
			_crossing_step_unload(ship)
		&"done":
			if _world.get_ship_passenger_count(ship.entity_id) <= 0 and _enemy_hq_position().is_finite():
				if not _crossing_eligible_fighters(true).is_empty():
					_crossing_phase = &"load"
					_crossing_phase_time = 0.0
					_crossing_stuck_time = 0.0
					_crossing_last_ship_position = Vector3.INF


func _planar_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
