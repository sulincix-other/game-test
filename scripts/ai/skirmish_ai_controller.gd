class_name SkirmishAiController
extends "res://scripts/ai/ai2_controller_state.gd"
## Intent-only skirmish AI controller for one configured player slot.
## The controller never mutates state directly: every order goes through the
## same public SkirmishWorld.request_* intents available to human players, so
## costs, ownership, population and placement rules are enforced equally.
## Decisions run after a short opening delay and then once per second.

const PlacementPlannerScript = preload("res://scripts/ai/ai_placement_planner.gd")
const NavalCrossingScript = preload("res://scripts/ai/ai_naval_crossing.gd")
const CrossingCombatScript = preload("res://scripts/ai/ai_crossing_combat.gd")
const ColonyPlannerScript = preload("res://scripts/ai/ai_colony_planner.gd")
const ForwardBasePlannerScript = preload("res://scripts/ai/ai_forward_base_planner.gd")
const WallPlannerScript = preload("res://scripts/ai/ai_wall_planner.gd")
const HeroBehaviorScript = preload("res://scripts/ai/ai_hero_behavior.gd")
const CombatStrategyScript = preload("res://scripts/ai/ai_combat_strategy.gd")
const EconomyPlannerScript = preload("res://scripts/ai/ai_economy_planner.gd")
const ConstructionPlannerScript = preload("res://scripts/ai/ai_construction_planner.gd")
const ProductionPlannerScript = preload("res://scripts/ai/ai_production_planner.gd")
const QueryCacheScript = preload("res://scripts/ai/ai2_query_cache.gd")
const StrategyDirectorScript = preload("res://scripts/ai/ai2_strategy_director.gd")
const CostRulesScript = preload("res://scripts/ai/ai2_cost_rules.gd")
const AssetMaintenanceScript = preload("res://scripts/ai/ai2_asset_maintenance.gd")
const DecisionSchedulerScript = preload("res://scripts/ai/ai2_decision_scheduler.gd")
const BridgePlannerScript = preload("res://scripts/ai/ai_bridge_planner.gd")
const ArmyRallyScript = preload("res://scripts/ai/ai_army_rally.gd")

## Desired building counts in priority order (first affordable is started).
const BUILD_PLAN: Array[Dictionary] = BUILD_PLAN_DATA

# --- Extracted behavior modules (stateless over controller state) -----------
var _placement_planner: PlacementPlannerScript = null
var _naval_crossing: NavalCrossingScript = null
var _crossing_combat: CrossingCombatScript = null
var _colony_planner: ColonyPlannerScript = null
var _forward_base_planner: ForwardBasePlannerScript = null
var _wall_planner: WallPlannerScript = null
var _hero_behavior: HeroBehaviorScript = null
var _combat_strategy: CombatStrategyScript = null
var _economy_planner: EconomyPlannerScript = null
var _construction_planner: ConstructionPlannerScript = null
var _production_planner: ProductionPlannerScript = null
var _query_cache: QueryCacheScript = null
var _strategy_director: StrategyDirectorScript = null
var _cost_rules: CostRulesScript = null
var _asset_maintenance: AssetMaintenanceScript = null
var _decision_scheduler: DecisionSchedulerScript = null
var _bridge_planner: BridgePlannerScript = null
var _army_rally: ArmyRallyScript = null

func _init() -> void:
	_placement_planner = PlacementPlannerScript.new(self)
	_naval_crossing = NavalCrossingScript.new(self)
	_crossing_combat = CrossingCombatScript.new(self)
	_colony_planner = ColonyPlannerScript.new(self)
	_forward_base_planner = ForwardBasePlannerScript.new(self)
	_wall_planner = WallPlannerScript.new(self)
	_hero_behavior = HeroBehaviorScript.new(self)
	_combat_strategy = CombatStrategyScript.new(self)
	_economy_planner = EconomyPlannerScript.new(self)
	_construction_planner = ConstructionPlannerScript.new(self)
	_production_planner = ProductionPlannerScript.new(self)
	_query_cache = QueryCacheScript.new(self)
	_strategy_director = StrategyDirectorScript.new(self)
	_cost_rules = CostRulesScript.new(self)
	_asset_maintenance = AssetMaintenanceScript.new(self)
	_decision_scheduler = DecisionSchedulerScript.new(self)
	_bridge_planner = BridgePlannerScript.new(self)
	_army_rally = ArmyRallyScript.new(self)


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
	_decision_scheduler.reset_timers()


func advance(delta: float) -> void:
	_decision_scheduler.advance(delta)


## Time-sliced live-tick advance used by [SkirmishAiManager]. Always updates
## timers; executes at most [param stage_budget] decision stages and returns
## how many budget units were consumed.
func advance_budgeted(delta: float, stage_budget: int, route_budget: int = -1) -> int:
	return _decision_scheduler.advance_budgeted(delta, stage_budget, route_budget)


## Runtime performance/difficulty config shared by all AI controllers in the
## world (null-safe fallback to defaults).
func get_runtime_config() -> AiRuntimeConfig:
	if _world != null and _world.has_method("get_ai_runtime_config"):
		return _world.get_ai_runtime_config()
	return null


## Target worker count from the Inspector config override, or the profile value.
func get_target_workers_goal() -> int:
	var config: AiRuntimeConfig = get_runtime_config()
	if config != null and config.target_workers > 0:
		return config.target_workers
	if _profile != null:
		return _profile.target_workers
	return TARGET_WORKERS


## Optional explicit minimum attack-wave fighter threshold (0 = legacy scaling).
func get_attack_army_threshold_override() -> int:
	var config: AiRuntimeConfig = get_runtime_config()
	return config.attack_army_threshold if config != null else 0

func _stagger_fraction() -> float: return _decision_scheduler._stagger_fraction()

func _invalidate_world_cache() -> void: return _query_cache._invalidate_world_cache()

func _ensure_world_cache() -> void: return _query_cache._ensure_world_cache()

func _own_units() -> Array[SkirmishUnitEntity]: return _query_cache._own_units()

func _own_buildings() -> Array[BuildingEntity]: return _query_cache._own_buildings()

func _resource_nodes() -> Array[ResourceNodeEntity]: return _query_cache._resource_nodes()

func _hostile_units(hostile_id: int) -> Array[SkirmishUnitEntity]: return _query_cache._hostile_units(hostile_id)

func _hostile_buildings(hostile_id: int) -> Array[BuildingEntity]: return _query_cache._hostile_buildings(hostile_id)

## Latest strategic planner stance (`attack`/`defend`/`retreat`/`build_up`).
func get_planned_stance() -> StringName:
	return _last_plan.get("stance", &"build_up") as StringName


## Latest assessed home threat level (0..1, ThreatAssessor).
func get_assessed_threat_level() -> float:
	return float(_last_threat_evaluation.get("threat_level", 0.0))

func _ensure_threat_assessor() -> ThreatAssessor: return _strategy_director._ensure_threat_assessor()

func _evaluate_home_threat() -> Dictionary: return _strategy_director._evaluate_home_threat()

func _is_enemy_observed(unit: SkirmishUnitEntity) -> bool: return _query_cache._is_enemy_observed(unit)

func _build_planner_state() -> Dictionary: return _strategy_director._build_planner_state()

func _is_fortification_definition(definition: BuildingDefinition) -> bool: return _strategy_director._is_fortification_definition(definition)

func _refresh_strategic_plan() -> void: return _strategy_director._refresh_strategic_plan()

func _run_economy_step() -> void: return _strategy_director._run_economy_step()

func _is_saving_for_required_building() -> bool: return _strategy_director._is_saving_for_required_building()

func _is_saving_for_age() -> bool: return _strategy_director._is_saving_for_age()

func _should_take_saving_research() -> bool: return _strategy_director._should_take_saving_research()

func _try_age_progression() -> void: return _strategy_director._try_age_progression()

func _try_research() -> void: return _strategy_director._try_research()

func _required_building_for_next_age() -> StringName: return _strategy_director._required_building_for_next_age()

func _has_building_or_site(building_id: StringName) -> bool: return _strategy_director._has_building_or_site(building_id)

func _run_attack_step() -> void:
	return _combat_strategy._run_attack_step()


func _handle_attack_ships(ships: Array[int]) -> void:
	return _combat_strategy._handle_attack_ships(ships)


## True when the tracked attack target was destroyed and the squad should be
## ordered onto the next target immediately (no attack-interval idle gap).
func _should_retarget_after_target_lost() -> bool:
	return _combat_strategy._should_retarget_after_target_lost()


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

func _own_age_order() -> int: return _strategy_director._own_age_order()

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

func _hostile_player_ids() -> Array[int]: return _query_cache._hostile_player_ids()

## True once the AI has an assault force or late-match fallback timer to raze a
## Town Center; before that fighters only fight hostile military units.
func _can_assault_town_center() -> bool:
	return _combat_strategy._can_assault_town_center()


## Warships prefer hostile ships; once the assault gate opens they strike the
## enemy Town Center, then the nearest other hostile building.
func _pick_naval_attack_target(ships: Array[int] = []) -> Node3D:
	return _combat_strategy._pick_naval_attack_target(ships)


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


## Upgrade towers, add Watchtowers up to the profile cap, then run the
## open-flank threat-sector wall planner (central gap keeps units mobile).
func _try_fortifications() -> void:
	_construction_planner._try_fortifications()
	_wall_planner.step()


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


## Feudal seat banking for Castle: from 5:00 until the advance starts, pause
## optional army/tech/building spending so the age bank completes on time.
func _is_castle_bank_sprint() -> bool:
	if _world == null or _world.is_match_over():
		return false
	if _own_age_order() != 2 or _world.is_advancing_age(_player_id):
		return false
	if _get_own_town_center() == null:
		return false
	return _elapsed >= AiProgressionRules.CASTLE_BANK_SPRINT_SECONDS


## Late-match resolution push (12:00+): armies stop waiting/retreating and
## march on Town Centers so combat-only FFA/duels cannot stall to 18:00.
func _is_late_match_escalation() -> bool:
	if _world == null or _world.is_match_over():
		return false
	return _elapsed >= AiAntiStallRules.late_push_seconds(_world.get_active_player_count())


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

func _unit_cost(unit_id: StringName) -> Dictionary: return _cost_rules._unit_cost(unit_id)

func _can_afford_cost(cost: Dictionary, resources: Dictionary) -> bool: return _cost_rules._can_afford_cost(cost, resources)

func _can_spend_preserving_age(cost: Dictionary) -> bool: return _cost_rules._can_spend_preserving_age(cost)

func _try_concede_if_hopeless() -> void: return _strategy_director._try_concede_if_hopeless()

func _is_post_outpost() -> bool: return _strategy_director._is_post_outpost()

func _should_save_for_construction() -> bool:
	return _construction_planner._should_save_for_construction()


## Prefers a Builder-specialized Worker for construction, else the first one.
func _pick_builder_worker() -> SkirmishUnitEntity:
	return _construction_planner._pick_builder_worker()

func _own_workers() -> Array[SkirmishUnitEntity]: return _query_cache._own_workers()

func _get_own_town_center_position() -> Vector3: return _query_cache._get_own_town_center_position()

func _town_center_footprint_radius() -> float: return _query_cache._town_center_footprint_radius()

func _get_own_town_center() -> BuildingEntity: return _query_cache._get_own_town_center()

func _count_own_buildings(building_id: StringName) -> int: return _query_cache._count_own_buildings(building_id)

func _visible_hostile_military_units() -> Array[SkirmishUnitEntity]: return _query_cache._visible_hostile_military_units()

func _count_enemy_military_near_in(
	hostile_units: Array[SkirmishUnitEntity], position: Vector3, radius: float
) -> int:
	return _query_cache._count_enemy_military_near_in(hostile_units, position, radius)

func _try_repair_damaged_building() -> void: return _asset_maintenance._try_repair_damaged_building()

func _pick_repair_worker() -> SkirmishUnitEntity: return _asset_maintenance._pick_repair_worker()

func _try_cancel_unsafe_assets() -> void: return _asset_maintenance._try_cancel_unsafe_assets()

## True when the map's navigable still water is large enough for meaningful
## naval play (small incidental ponds/rivers skip AI Docks and fleets).
func _has_meaningful_naval_water() -> bool:
	if _world == null:
		return false
	if _world.has_method(&"has_meaningful_naval_water"):
		return _world.has_meaningful_naval_water()
	return _world.has_water()


## True when every enemy settlement sits on another island than the AI Town
## Center (land armies need naval transports).
func _requires_naval_crossing() -> bool:
	return _naval_crossing._requires_naval_crossing()


func _update_naval_crossing_target() -> void:
	return _naval_crossing._update_naval_crossing_target()


func _count_transport_ships() -> int:
	return _naval_crossing._count_transport_ships()


## Queues transports for the current army; true while optional spending should
## be held for the first one.
func _ensure_crossing_transport() -> bool:
	return _naval_crossing._ensure_crossing_transport()


func _run_naval_crossing_step() -> void:
	return _naval_crossing._run_naval_crossing_step()


func _planar_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
