extends Node
## Shared constants and mutable state for [SkirmishAiController].
## Kept in a base script so the controller facade retains every field and
## constant while staying under the maintainability size budget.

const ArmyCompositionScript = preload("res://scripts/ai/ai_army_composition.gd")
const OrderGateScript = preload("res://scripts/ai/ai_order_gate.gd")
const ScanGateScript = preload("res://scripts/ai/ai_scan_gate.gd")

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
## A 2-3 Worker opening keeps two flexible gatherers: committing the first
## Miner/Farmer that early starved either food or wood on mixed-cost nations.
const MIN_WORKERS_FOR_SPECIALIZATION: int = 4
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
const BUILD_PLAN_DATA: Array[Dictionary] = [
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
	# Optional Castle Age stronghold (skipped safely when the definition or
	# unlock is absent on legacy content sets).
	{"id": &"building.castle", "count": 1},
	{"id": &"building.university", "count": 1},
	{"id": &"building.tavern", "count": 1},
	{"id": &"building.healing_shrine", "count": 1},
	# Roster wave 2 additions come after the core economy/military plan so they
	# never starve it. Construction starts at most one site per decision cycle,
	# which bounds new building types started per cycle well below two.
	{"id": &"building.hunting_lodge", "count": 1},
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
	&"building.farm", &"building.market", &"building.dock", &"building.stone_wall",
	&"building.reinforced_wall",
]
## Upgrade-only conversions (buildable = false targets reached in place from a
## completed source-family building); see AiConstructionPlanner._try_conversion_upgrades.
const CONVERSION_UPGRADE_PLAN: Array[Dictionary] = [
	{"source": &"building.barracks", "target": &"building.command_post"},
	{"source": &"building.workshop", "target": &"building.siege_foundry"},
	# Earlier entries of the same source win: Ironvale converts its first
	# Blacksmith into Forgehold, then a second Blacksmith into Grand Armory;
	# other nations (Forgehold nation-locked) convert the first into Grand Armory.
	{"source": &"building.blacksmith", "target": &"building.forgehold"},
	{"source": &"building.blacksmith", "target": &"building.grand_armory"},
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
	&"building.farm", &"building.field", &"building.hunting_lodge", &"building.monastery",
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
## Own and enemy units within this distance count as fighting (retreat gate).
const RETREAT_CONTACT_RADIUS: float = 18.0
## Army centroid farther than this from home fights in the field (can retreat).
const RETREAT_FIELD_MIN_DISTANCE: float = 28.0
const SITE_CONTEST_MIN_AGE_ORDER: int = 2
const SITE_CONTEST_MAX_SQUAD: int = 3
const SITE_CONTEST_SAFETY_FACTOR: float = 0.9
const REPAIR_RETRY_SECONDS: float = 2.0
const REPAIR_SAFE_THREAT_FACTOR: float = 0.75
const CANCEL_RETRY_SECONDS: float = 2.0
const ENEMY_MILITARY_NEAR_RADIUS: float = 6.5
const TRANSPORT_SHIP_ID: StringName = &"unit.transport_ship"
const CROSSING_LANDING_INSET: float = 1.4
const CROSSING_LANDING_ANGLE_STEPS: int = 24
const CROSSING_ARRIVE_DISTANCE: float = 1.8
const CROSSING_LOAD_WAIT_SECONDS: float = 10.0
const CROSSING_STUCK_SECONDS: float = 7.0

var _world: SkirmishWorld = null
var _player_id: int = 2
var _enabled: bool = true
var _elapsed: float = 0.0
var _decision_timer: float = 0.0
var _attack_timer: float = ATTACK_INTERVAL_SECONDS
var _attack_last_target_id: int = 0
var _attack_last_target_health: float = -1.0
var _attack_last_centroid: Vector3 = Vector3.INF
## Fighter entity_id -> elapsed timestamp when it first became TASK_IDLE.
var _idle_fighter_since: Dictionary = {}
## Late-FFA Town Center reservation (entity id + expiry simulation time).
var _ffa_reserved_target_id: int = 0
var _ffa_reserved_target_until: float = -1.0
var _drill_timer: float = DRILL_INTERVAL_SECONDS
var _drill_rotation: int = 0
var _train_rotation: int = 0
## Per-building deterministic training rotation keyed by entity id:
## {"definition_id": StringName, "index": int}. Resets to the newest tier's
## first added unit whenever the building's tier definition changes.
var _building_train_rotations: Dictionary = {}
## Seeded production/planning variety per AI player + match + wave.
var _army_selection_seed: int = 0
var _army_pattern_id: StringName = &""
var _army_composition_cycle: Array[StringName] = []
var _wave_composition_index: int = 0
var _wave_composition: Dictionary = {}
var _placement_angle_offset: int = 0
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
## Weighted enemy threat-vector memory/ratios (30 s window) for counter-production.
var _threat_vector_memory: Dictionary = {}
var _threat_vector_ratios: Dictionary = {}
## Current attack wave target power for the 75% muster gate and wait timestamp.
var _wave_target_power: float = 0.0
var _wave_muster_since: float = -1.0
## Nearest friendly tower/TC used as local-power retreat shelter (INF when none).
var _local_retreat_position: Vector3 = Vector3.INF
var _site_target_site_id: StringName = &""
var _site_target_position: Vector3 = Vector3.INF
## Capture-site crisis mode: hostile >=350 score or owns 2+ sites. Optional
## construction is frozen and 60% of fighters are sent to the nearest site.
var _site_crisis_mode: bool = false
var _site_crisis_site_id: StringName = &""
var _site_crisis_position: Vector3 = Vector3.INF
var _site_crisis_active_until: float = -1.0
var _site_crisis_cooldown_until: float = -1.0
## Latched home-defense intent (hysteresis: only released when the home
## hotspot clears or threat drops below the release floor).
var _home_defending: bool = false
var _repair_timer: float = 0.0
var _cancel_prod_timer: float = 0.0
var _last_defend_point: Vector3 = Vector3.INF
## Island/sea crossing state machine (Dock -> transport -> embark -> land).
var _naval_crossing_needed: bool = false
## Seeded timing/target/style variety (see ai_variety.gd).
var _variety: AiVariety = AiVariety.new()
## Off-axis staging point of the current flanking wave (INF when direct).
var _wave_staging: Vector3 = Vector3.INF
var _wave_staging_until: float = 0.0
var _wave_spent: bool = false

# --- Per-tick world query cache (invalidated on tick start and mutations) ---
var _world_cache_valid: bool = false
var _cached_own_units: Array[SkirmishUnitEntity] = []
var _cached_own_buildings: Array[BuildingEntity] = []
var _cached_resource_nodes: Array[ResourceNodeEntity] = []
var _resource_cache_revision: int = -1
var _cached_hostile_ids: Array[int] = []
var _cached_hostile_ids_loaded: bool = false
var _cached_hostile_units: Dictionary = {}
var _cached_hostile_buildings: Dictionary = {}
## Per-tick derived caches built from the snapshot above (invalidated with it).
var _cached_own_workers: Array[SkirmishUnitEntity] = []
var _cached_own_colonists: Array[SkirmishUnitEntity] = []
var _cached_own_heroes: Array[SkirmishUnitEntity] = []
var _cached_own_fighters: Array[SkirmishUnitEntity] = []
var _cached_own_ships: Array[SkirmishUnitEntity] = []
var _cached_own_boats: Array[SkirmishUnitEntity] = []
var _cached_own_town_center: BuildingEntity = null
## True while _last_threat_evaluation matches the current world tick.
var _threat_evaluation_fresh: bool = false
## Placement search results (building_id -> Vector3) so one decision does not
## repeat the same ring scan for plan checks + build; aura/water-dependent
## entries are revalidated against live world context on read.
var _placement_cache: Dictionary = {}
## Anti-repetition/backoff memory for failed or no-progress intents.
var _action_memory: AiActionMemory = AiActionMemory.new()
## Monotonic placement-search rotation offsets per building id.
var _placement_rotation: Dictionary = {}
## Worker stuck detection: worker_id -> {pos, since, node_id}.
var _worker_stuck_state: Dictionary = {}
## Per-worker temporarily blocked resource node ids: worker_id -> {node_id: until}.
var _worker_blocked_nodes: Dictionary = {}
## Miner gold mode hysteresis flag (prevents gold/stone thrash around goal).
var _miner_gold_mode: bool = false
## Attack wave bookkeeping: failed waves raise the next minimum force; a wipe
## sets a regroup cooldown before a new wave may commit.
var _attack_failed_waves: int = 0
var _attack_wave_cooldown: float = 0.0
var _attack_target_since: float = 0.0
var _assault_wave_fighters: int = 0
## Age order for which the one optional saving-age research was already taken.
var _saving_research_age_order: int = -1
## Optional measurement-only decision profiler (ai_decision_profiler.gd);
## null in gameplay. Never influences decisions.
var _profiler: RefCounted = null
## Route-cost gate for move intents (lazy, see _order_gate()).
var _order_gate_instance: OrderGateScript = null
## Minimum-interval gate for repeated scan requests (lazy, see _scan_gate()).
var _scan_gate_instance: ScanGateScript = null
## Home threat re-scan cooldown in simulated seconds; between scans the last
## evaluation result is reused (scans never run more often than this minimum).
const THREAT_SCAN_COOLDOWN_SECONDS: float = 2.0
## Strategic plan refresh cooldown in simulated seconds: the own/enemy army
## snapshot scan + planner tick reuses the last plan between refreshes.
const PLAN_REFRESH_COOLDOWN_SECONDS: float = 2.0


## Shared move-intent gate that skips re-planning an order a unit is still
## executing (see ai_order_gate.gd).
func _order_gate() -> OrderGateScript:
	if _order_gate_instance == null:
		_order_gate_instance = OrderGateScript.new(self as SkirmishAiController)
	return _order_gate_instance


## Shared scan cooldown gate so repeated scan requests cannot rescan more
## often than the action's configured minimum duration (see ai_scan_gate.gd).
func _scan_gate() -> ScanGateScript:
	if _scan_gate_instance == null:
		_scan_gate_instance = ScanGateScript.new()
	return _scan_gate_instance


# --- Seeded planning / production variety -----------------------------------

func _compute_match_planning_seed() -> int:
	var map_seed: int = 0
	var roster_seed: int = 0
	if _world != null:
		var map_definition: MapDefinition = _world.get_map_definition()
		if map_definition != null:
			map_seed = map_definition.terrain_seed
		var roster: MatchRoster = _world.get_roster()
		if roster != null:
			roster_seed = roster.seed
	var profile_key: String = String(_profile.profile_id) if _profile != null else ""
	return hash("wars.zurna.ai.planning.%d.%d.%d.%s" % [map_seed, roster_seed, _player_id, profile_key])


func _reset_planning_variety_state() -> void:
	_army_selection_seed = _compute_match_planning_seed()
	_army_pattern_id = ArmyCompositionScript.choose_pattern(
		_army_selection_seed, ArmyCompositionScript.canonical_entries()
	)
	_army_composition_cycle.clear()
	_wave_composition_index = 0
	_wave_composition = {}
	_placement_angle_offset = posmod(_army_selection_seed, PLACEMENT_ANGLE_STEPS)
	_variety.reset(_army_selection_seed)
	if _planner != null:
		_planner.reset(_army_selection_seed & 0x7fffffff)


func _planning_seed() -> int:
	return _army_selection_seed


func _desired_composition_roles() -> Array[StringName]:
	var roles: Array[StringName] = []
	var pattern: Dictionary = ArmyCompositionScript.pattern_by_id(_army_pattern_id)
	for raw_role: Variant in pattern.get("roles", []) as Array:
		roles.append(raw_role as StringName)
	return roles


## Currently unlocked, constructed-building-trainable combat units for the AI.
func _collect_trainable_army_entries() -> Array[Dictionary]:
	var entries_by_id: Dictionary = {}
	if _world == null:
		return []
	for building: BuildingEntity in _world.get_buildings(_player_id):
		if (
			building == null or not building.is_alive() or not building.is_constructed()
			or building.definition == null or building.is_upgrading()
		):
			continue
		var building_id: StringName = building.definition.building_id
		if (
			building_id == &"building.town_center" or building_id == &"building.dock"
			or building_id == &"building.shipyard" or building.definition.requires_water
		):
			continue
		for unit_id: StringName in building.definition.trains:
			if unit_id == PRIEST_UNIT_ID or entries_by_id.has(unit_id):
				continue
			if not _world.is_unit_unlocked(_player_id, unit_id):
				continue
			var definition: UnitDefinition = _world.get_unit_definition(unit_id)
			if definition == null or definition.is_worker() or definition.is_naval():
				continue
			if not ArmyCompositionScript.COMBAT_ROLES.has(definition.role):
				continue
			entries_by_id[unit_id] = {"unit_id": unit_id, "role": definition.role}
	var ids: Array = entries_by_id.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return String(a) < String(b)
	)
	var entries: Array[Dictionary] = []
	for raw_id: Variant in ids:
		entries.append(entries_by_id[raw_id] as Dictionary)
	return entries


func _enemy_role_shares() -> Dictionary:
	var counts: Dictionary = {}
	var total: int = 0
	for raw_entry: Variant in _observed_enemy_entries:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var role: StringName = StringName(String(entry.get("role", &"")))
		if role == &"":
			var definition: Variant = entry.get("definition", null)
			if definition is Object:
				var raw_role: Variant = (definition as Object).get("role")
				if raw_role != null:
					role = StringName(String(raw_role))
		if role == &"":
			continue
		counts[role] = int(counts.get(role, 0)) + 1
		total += 1
	var shares: Dictionary = {}
	if total <= 0:
		return shares
	for raw_role: Variant in counts.keys():
		shares[StringName(String(raw_role))] = float(counts[raw_role]) / float(total)
	return shares


## Re-resolves the stable per-match combined-arms cycle against current
## buildings/age/unlocks; returns the pure helper result dictionary.
func _refresh_army_composition() -> Dictionary:
	var entries: Array[Dictionary] = _collect_trainable_army_entries()
	if entries.is_empty():
		_army_composition_cycle.clear()
		return {"pattern_id": _army_pattern_id, "roles": [], "cycle": [], "available": []}
	var resolved: Dictionary = ArmyCompositionScript.resolve_cycle(
		_army_selection_seed, entries, _army_pattern_id, 0, _enemy_role_shares()
	)
	_army_composition_cycle.clear()
	for raw_id: Variant in resolved.get("cycle", []) as Array:
		_army_composition_cycle.append(raw_id as StringName)
	return resolved


## Training preference order: active/last wave composition first, else the
## stable per-match army cycle (both entries are filtered by production).
func _training_preference_cycle() -> Array[StringName]:
	var wave_cycle: Array[StringName] = []
	for raw_id: Variant in _wave_composition.get("cycle", []) as Array:
		wave_cycle.append(raw_id as StringName)
	if not wave_cycle.is_empty():
		return wave_cycle
	return _army_composition_cycle.duplicate()


## Rolls a fresh seeded combined-arms composition for the next attack wave,
## weighted by the currently observed enemy roster.
func _begin_attack_wave_composition() -> Dictionary:
	_wave_composition_index += 1
	var entries: Array[Dictionary] = _collect_trainable_army_entries()
	if entries.is_empty():
		_wave_composition = {
			"pattern_id": &"", "roles": [] as Array[StringName],
			"cycle": [] as Array[StringName], "wave_index": _wave_composition_index,
		}
		return _wave_composition
	var resolved: Dictionary = ArmyCompositionScript.resolve_cycle(
		_army_selection_seed, entries, &"", _wave_composition_index, _enemy_role_shares()
	)
	resolved["wave_index"] = _wave_composition_index
	_wave_composition = resolved
	return _wave_composition


func get_ai_planning_variety_snapshot() -> Dictionary:
	return {
		"seed": _army_selection_seed,
		"pattern_id": _army_pattern_id,
		"army_cycle": _army_composition_cycle.duplicate(),
		"wave_index": _wave_composition_index,
		"wave_composition": _wave_composition.duplicate(true),
		"placement_angle_offset": _placement_angle_offset,
	}
