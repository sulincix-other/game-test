class_name AiConstructionPlanner
extends RefCounted
## Build/upgrade planning and prerequisites extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")
const BUILD_ORDER_CORE: Array[StringName] = [&"building.resource_camp", &"building.barracks"]
const ROLE_NEED_BUILDINGS: Dictionary = {
	&"ranged": [&"building.archery_range"],
	&"cavalry": [&"building.stable"],
	# Siege Foundry is reached by converting a Workshop (upgrade-only), see
	# CONVERSION_UPGRADE_PLAN / _try_conversion_upgrades.
	&"siege": [&"building.workshop"],
	&"support": [&"building.healing_shrine", &"building.monastery"],
}

var _ai: SkirmishAiController = null
var _queued_build: Dictionary = {}
## Seed/profile/water-ordered BUILD_PLAN cache; rebuilt on controller reset.
var _ordered_plan_cache: Array[Dictionary] = []
var _ordered_plan_valid: bool = false


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset() -> void:
	_queued_build = {}
	_ordered_plan_cache.clear()
	_ordered_plan_valid = false

## Pure seeded build-order permutation: keeps core economy/military anchors
## first, boosts production buildings matching the AI's combined-arms pattern,
## boosts Dock on water maps, then deterministically shuffles the rest by
## match/player seed + profile so different AIs do not copy one build order.
static func ordered_build_plan_ids(
	seed_value: int,
	profile_id: StringName,
	role_needs: Array[StringName],
	has_water: bool,
	plan_ids: Array[StringName],
	preferred_ids: Array[StringName] = []
) -> Array[StringName]:
	return AiDoctrineRules.order_build_plan_ids(
		seed_value, profile_id, role_needs, has_water, plan_ids, preferred_ids,
		ROLE_NEED_BUILDINGS
	)


func _ordered_build_plan() -> Array[Dictionary]:
	if _ordered_plan_valid:
		return _ordered_plan_cache
	var plan_ids: Array[StringName] = []
	var entries_by_id: Dictionary = {}
	for entry: Dictionary in _ai.BUILD_PLAN:
		var building_id: StringName = entry["id"] as StringName
		plan_ids.append(building_id)
		entries_by_id[building_id] = entry
	var preferred_ids: Array[StringName] = []
	# Rush keeps its legacy seeded role-boost order; other doctrines apply
	# authored build priorities after their opening signature.
	if _ai._profile != null and _ai.get_profile_id() != AiDoctrineRules.PROFILE_RUSH:
		for raw_id: StringName in _ai._profile.build_priorities:
			if not preferred_ids.has(raw_id):
				preferred_ids.append(raw_id)
		for raw_id: StringName in _ai._profile.preferred_buildings:
			if not preferred_ids.has(raw_id):
				preferred_ids.append(raw_id)
	var ordered_ids: Array[StringName] = ordered_build_plan_ids(
		_ai._planning_seed(), _ai.get_profile_id(), _ai._desired_composition_roles(),
		_ai._has_meaningful_naval_water(), plan_ids, preferred_ids
	)
	_ordered_plan_cache.clear()
	for building_id: StringName in ordered_ids:
		_ordered_plan_cache.append(entries_by_id[building_id] as Dictionary)
	_ordered_plan_valid = true
	return _ordered_plan_cache


func _has_unfinished_own_building() -> bool:
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed() and _ai._query_cache._on_home_island(building.position):
			if _ai._forward_base_planner.owns_position(building.position):
				continue
			return true
	return false


func _assign_builders_to_unfinished() -> void:
	var building: BuildingEntity = null
	for candidate: BuildingEntity in _ai._own_buildings():
		if not candidate.is_constructed() and _ai._query_cache._on_home_island(candidate.position):
			if _ai._forward_base_planner.owns_position(candidate.position):
				continue
			building = candidate
			break
	if building == null:
		return
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if worker.get_worker_task() != SkirmishUnitEntity.TASK_BUILD:
			continue
		if worker.get_task_target_id() != building.entity_id:
			continue
		# Already building this site: only request once to add a dedicated
		# Builder to a non-specialized crew, never reissue every decision.
		if (
			worker.get_specialization() != _ai.SPECIALIZATION_BUILDER
			and builder.get_specialization() == _ai.SPECIALIZATION_BUILDER
		):
			var crew_ids: Array[int] = [builder.entity_id]
			var crew_key: String = "assign_crew:%d:%d" % [building.entity_id, builder.entity_id]
			if not _ai._action_memory.is_blocked(crew_key, _ai._elapsed):
				if _ai._world.request_assign_build(_ai._player_id, crew_ids, building.entity_id):
					_ai._action_memory.record_success(crew_key)
				else:
					_ai._action_memory.record_failure(crew_key, _ai._elapsed, "assign_failed")
		return
	var ids: Array[int] = [builder.entity_id]
	var key: String = "assign_build:%d" % building.entity_id
	if _ai._action_memory.is_blocked(key, _ai._elapsed):
		return
	if _ai._world.request_assign_build(_ai._player_id, ids, building.entity_id):
		_ai._action_memory.record_success(key)
	else:
		_ai._action_memory.record_failure(key, _ai._elapsed, "assign_failed")


func _task_force_pending() -> bool:
	return _ai._colony_planner.is_island_map() and _ai._naval_crossing.is_task_force_pending()

## Island/sea task-force freeze: only Resource Camp, first Barracks, Dock and
## emergency Houses may start until the mandatory task force has landed.
func is_naval_task_force_freeze() -> bool:
	return (
		_ai != null
		and _ai._colony_planner.is_island_map()
		and _ai._get_own_town_center() != null
		and not _ai._naval_crossing.is_task_force_launched()
	)


func _naval_freeze_blocks(building_id: StringName, barracks_count: int) -> bool:
	if not is_naval_task_force_freeze():
		return false
	match building_id:
		&"building.resource_camp":
			return _ai._count_own_buildings(&"building.resource_camp") >= 1
		&"building.barracks":
			return barracks_count >= 1
		&"building.dock":
			return false
		&"building.house":
			# Cramped island openings must put Dock + Transport first; the Town
			# Center alone covers the 9-pop opening (4 workers + 4 soldiers + hero).
			return true
		_:
			return true


func _try_start_dock_if_feudal() -> bool:
	if not _ai._has_meaningful_naval_water():
		_ai._dock_rush_active = false
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, &"building.dock"):
		_ai._dock_rush_active = false
		return false
	if _ai._count_own_buildings(&"building.dock") > 0:
		_ai._dock_rush_active = false
		return false
	# Tur 4 naval priority: island/archipelago/sea maps (or a home island with
	# <50% resource share) put the Dock chain 2.0x ahead of land build order;
	# the mandatory amphibious task force also requires it even when enemies
	# share the home island.
	var naval_priority: bool = _ai._colony_planner.is_naval_priority_map()
	var crossing_priority: bool = _ai._requires_naval_crossing() or naval_priority or _task_force_pending()
	if crossing_priority:
		_ai._dock_rush_active = true
	if _ai._is_saving_for_age() and not crossing_priority:
		_ai._dock_rush_active = false
		return false
	# Age-required structures (Barracks/Blacksmith/Workshop) always come first so
	# the dock chain never starves the next age advance.
	if _ai._required_building_for_next_age() != &"" and not crossing_priority:
		_ai._dock_rush_active = false
		return false
	if _has_unfinished_own_building():
		return _ai._dock_rush_active
	var resolved_id: StringName = _resolve_prerequisite_building(&"building.dock")
	if resolved_id == &"":
		_ai._dock_rush_active = false
		return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return _ai._dock_rush_active
	var spot: Vector3 = _ai._find_placement(resolved_id)
	if not _can_afford_building(resolved_id):
		if _ai._dock_rush_active and is_finite(spot.x):
			return true
		return _ai._dock_rush_active
	if not is_finite(spot.x):
		# A partial 28-candidate coast scan resumes on the next decision; keep
		# the rush flag so optional land spending does not steal the dock wood.
		return _ai._dock_rush_active
	if _try_start_building(builder, &"building.dock"):
		_ai._dock_rush_active = resolved_id != &"building.dock"
		return true
	return _ai._dock_rush_active


func _try_build_early_farms() -> bool:
	if _ai._elapsed < _ai.AGE_START_SECONDS or _ai._colony_planner.is_saving_for_depot() \
			or _ai._forward_base_planner.is_saving_for_camp():
		return false
	if is_naval_task_force_freeze() or _ai._is_castle_bank_sprint() or _ai._is_late_match_escalation():
		return false
	if _task_force_pending() and not _ai._naval_crossing.has_transport_or_queued():
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, _ai.FARM_BUILDING_ID):
		return false
	if _ai._required_building_for_next_age() != &"":
		return false
	var farm_goal: int = AiProgressionRules.farm_goal(_ai._own_age_order())
	if _ai._count_own_buildings(_ai.FARM_BUILDING_ID) >= farm_goal:
		return false
	if _has_unfinished_own_building():
		return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return false
	if not _can_afford_building(_ai.FARM_BUILDING_ID):
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(_ai.FARM_BUILDING_ID)
	if definition != null and not _can_spend_preserving_pending(definition.get_cost()):
		return false
	return _try_start_building(builder, _ai.FARM_BUILDING_ID)


## True when [param cost] preserves an unaffordable pending required building.
func _can_spend_preserving_pending(cost: Dictionary) -> bool:
	if not _ai._is_saving_for_required_building():
		return true
	var pending_id: StringName = _pending_building_id()
	if pending_id == &"" or _can_afford_building(pending_id):
		return true
	var definition: BuildingDefinition = _ai._world.get_building_definition(pending_id)
	if definition == null:
		return true
	return AiProgressionRules.cost_preserves_pending_building(
		cost, _ai._world.get_player_resources(_ai._player_id), definition.get_cost()
	)


func _try_build_aura_field() -> bool:
	if _ai._elapsed < _ai.AGE_START_SECONDS or _ai._colony_planner.is_saving_for_depot() \
			or _ai._forward_base_planner.is_saving_for_camp():
		return false
	if is_naval_task_force_freeze() or _ai._is_castle_bank_sprint() or _ai._is_late_match_escalation():
		return false
	if _task_force_pending() and not _ai._naval_crossing.has_transport_or_queued():
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, _ai.FIELD_BUILDING_ID):
		return false
	if _ai._required_building_for_next_age() != &"":
		return false
	var farm_count: int = _ai._count_own_income_farms()
	if farm_count <= 0:
		return false
	var field_goal: int = AiProgressionRules.fields_per_farm_goal(_ai._own_age_order()) * farm_count
	if _ai._count_own_buildings(_ai.FIELD_BUILDING_ID) >= field_goal:
		return false
	if _has_unfinished_own_building():
		return false
	var uncovered: BuildingEntity = _ai._first_uncovered_income_farm()
	if uncovered == null:
		# Extra fields only with a wood cushion so military/core building is
		# not starved; every uncovered farm is still covered urgently.
		var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
		if int(resources.get("wood", 0)) < 80:
			return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return false
	if not _can_afford_building(_ai.FIELD_BUILDING_ID):
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(_ai.FIELD_BUILDING_ID)
	if definition == null:
		return false
	if not _can_spend_preserving_pending(definition.get_cost()):
		return false
	var placement: Vector3 = Vector3(INF, 0.0, 0.0)
	if uncovered != null and uncovered.definition != null:
		placement = _ai._find_placement_in_aura(
			uncovered.position, definition, uncovered.definition.income_field_aura_radius
		)
	if not is_finite(placement.x):
		placement = _ai._find_placement(_ai.FIELD_BUILDING_ID)
	if not is_finite(placement.x):
		return false
	return _try_start_building(builder, _ai.FIELD_BUILDING_ID, placement)


func _try_rebuild_town_center() -> void:
	var camp: BuildingEntity = _ai._get_own_town_center()
	if camp != null:
		if not is_finite(_ai._home_position.x):
			_ai._home_position = camp.position
		return
	if _ai._world.is_player_exposed(_ai._player_id):
		return
	if not is_finite(_ai._home_position.x):
		return
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return
	_try_start_building(builder, &"building.town_center")


func _try_start_construction() -> void:
	if _ai._get_own_town_center() == null:
		return
	if _has_unfinished_own_building():
		return
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return
	var task_force_pending: bool = _task_force_pending()
	var naval_freeze: bool = is_naval_task_force_freeze()
	var barracks_count: int = _ai._count_own_buildings(&"building.barracks")
	if task_force_pending and barracks_count <= 0 \
			and _ai._world.is_building_unlocked(_ai._player_id, &"building.barracks"):
		# First Barracks is the only land military structure allowed while the
		# mandatory amphibious task force is pending; save wood for it before
		# spending on optional economy structures.
		if _try_start_building(builder, &"building.barracks"):
			return
		return
	if task_force_pending and not _ai._naval_crossing.has_transport_or_queued():
		# Bank wood/gold for the first transport before optional land buildings;
		# training the 4-soldier task force continues in stage_train.
		return
	if (
		not naval_freeze and not _ai._is_castle_bank_sprint()
		and not _ai._is_late_match_escalation()
		and _wants_nation_unique_building()
	):
		if _try_start_building(builder, _nation_unique_building_id()):
			return
	var required_id: StringName = _ai._required_building_for_next_age()
	if required_id != &"" and _ai._world.is_building_unlocked(_ai._player_id, required_id):
		var required_blocked: bool = task_force_pending and AiNavalPriorityRules.blocks_land_building(
			required_id, barracks_count
		)
		var resolved_required: StringName = _resolve_prerequisite_building(required_id)
		if not required_blocked and resolved_required != &"" and is_finite(_ai._find_placement(resolved_required).x):
			if not _can_afford_building(resolved_required):
				return
			if _try_start_building(builder, required_id):
				return
	if _ai_wants_house_now() and _try_start_building(builder, _ai.HOUSE_BUILDING_ID):
		return
	# Landed settlers / a forward party waiting for camp wood pause optional buildings.
	if _ai._colony_planner.is_saving_for_depot() or _ai._forward_base_planner.is_saving_for_camp():
		return
	if _ai._is_castle_bank_sprint() or _ai._is_late_match_escalation():
		# Keep Workers gathering for the Castle bank / late army instead of
		# starting optional construction after the required age structures.
		if _ai_wants_house_now():
			_try_start_building(builder, _ai.HOUSE_BUILDING_ID)
		return
	# Extra production buildings scale in once the core build order is done.
	if not naval_freeze and _core_plan_satisfied() and _try_start_extra_production(builder):
		return
	var new_types_started: int = 0
	for entry: Dictionary in _ordered_build_plan():
		var building_id: StringName = entry["id"] as StringName
		if building_id == &"building.dock" and not _ai._has_meaningful_naval_water():
			continue
		if task_force_pending and AiNavalPriorityRules.blocks_land_building(building_id, barracks_count):
			continue
		if _naval_freeze_blocks(building_id, barracks_count):
			continue
		if building_id == _ai.NATION_UNIQUE_PLAN_ANCHOR and _wants_nation_unique_building():
			if not naval_freeze and _try_start_building(builder, _nation_unique_building_id()):
				return
		var target_count: int = _plan_target_count(entry)
		if _ai._count_own_buildings(building_id) >= target_count:
			continue
		if _ai._world.get_building_definition(building_id) == null:
			continue
		if not _ai._world.is_building_unlocked(_ai._player_id, building_id):
			continue
		if building_id == _ai.FIELD_BUILDING_ID and not _ai._ai_wants_field_now():
			continue
		var is_wave2: bool = _ai.NEW_BUILDING_IDS.has(building_id)
		if is_wave2 and new_types_started >= _ai.MAX_NEW_BUILDING_TYPES_PER_CYCLE:
			continue
		var resolved_id: StringName = _resolve_prerequisite_building(building_id)
		if resolved_id == &"":
			continue
		if task_force_pending and AiNavalPriorityRules.blocks_land_building(resolved_id, barracks_count):
			continue
		if not _can_afford_building(resolved_id):
			if is_finite(_ai._find_placement(resolved_id).x):
				return
			continue
		var plan_definition: BuildingDefinition = _ai._world.get_building_definition(resolved_id)
		if (
			plan_definition != null
			and not _ai._can_spend_preserving_age(plan_definition.get_cost())
		):
			return
		if _try_start_building(builder, resolved_id):
			return
		if is_wave2:
			new_types_started += 1
	if not naval_freeze and _core_plan_satisfied() and _try_start_extra_production(builder):
		return


func _core_plan_satisfied() -> bool:
	for required_core: StringName in [
		&"building.resource_camp", &"building.barracks", &"building.archery_range",
		&"building.stable", &"building.blacksmith",
	]:
		if not _ai._world.is_building_unlocked(_ai._player_id, required_core):
			continue
		if _ai._count_own_buildings(required_core) < 1:
			return false
	return true


## Scales military production building counts with age once the core plan is
## established (e.g. second Barracks/Archery Range at Castle). Wood/stone-only
## costs keep the food/gold age bank intact.
func _try_start_extra_production(builder: SkirmishUnitEntity) -> bool:
	var age_order: int = _ai._own_age_order()
	for base_id: StringName in _ai.PRODUCTION_TIER_BASE_IDS:
		var target: int = AiProgressionRules.production_building_target(base_id, 1, age_order)
		if target <= 1:
			continue
		if _ai._count_own_buildings(base_id) >= target:
			continue
		if not _ai._world.is_building_unlocked(_ai._player_id, base_id):
			continue
		var resolved: StringName = _resolve_prerequisite_building(base_id)
		if resolved == &"":
			continue
		if not _can_afford_building(resolved):
			continue
		var definition: BuildingDefinition = _ai._world.get_building_definition(resolved)
		if definition == null or not _ai._can_spend_preserving_age(definition.get_cost()):
			continue
		if _try_start_building(builder, base_id):
			return true
	return false


func _ai_wants_house_now() -> bool:
	var population: Dictionary = _ai._world.get_population(_ai._player_id)
	var queued_pop: int = _ai._production_planner._total_queued_population()
	var used_with_queue: int = int(population["used"]) + queued_pop
	if used_with_queue + _ai.HOUSE_POPULATION_BUFFER < int(population["cap"]):
		return false
	var house_goal: int = AiProgressionRules.house_goal(_ai._own_age_order())
	if _ai._count_own_buildings(_ai.HOUSE_BUILDING_ID) >= house_goal:
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, _ai.HOUSE_BUILDING_ID):
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(_ai.HOUSE_BUILDING_ID)
	if definition == null or definition.population_bonus <= 0:
		return false
	if used_with_queue >= int(population["cap"]):
		return true
	return _can_spend_preserving_pending(definition.get_cost())


func _try_start_building(
	builder: SkirmishUnitEntity, building_id: StringName, preferred_position: Vector3 = Vector3.INF
) -> bool:
	var resolved_id: StringName = _resolve_prerequisite_building(building_id)
	if resolved_id == &"" or has_queued_building():
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(resolved_id)
	if definition == null:
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if not _ai._can_afford_cost(definition.get_cost(), resources):
		return false
	var memory_key: String = "build:%s" % String(resolved_id)
	if _ai._action_memory.is_blocked(memory_key, _ai._elapsed):
		return false
	var placement: Vector3 = preferred_position
	if not is_finite(placement.x):
		placement = _ai._find_placement(resolved_id)
	if not is_finite(placement.x):
		return false
	if _ai._order_gate().is_live_tick():
		# Searching a spot and raising the site are both expensive: live ticks
		# place the building on the next tick (see place_queued_building).
		_queued_build = {
			"builder_id": builder.entity_id, "building_id": resolved_id, "placement": placement,
		}
		return true
	return _place_building(builder.entity_id, resolved_id, placement)


func has_queued_building() -> bool:
	return not _queued_build.is_empty()


## Places the site chosen on the previous live tick; the world re-validates it.
func place_queued_building() -> void:
	var order: Dictionary = _queued_build
	_queued_build = {}
	if not order.is_empty():
		_place_building(
			int(order["builder_id"]), order["building_id"] as StringName, order["placement"] as Vector3
		)


func _place_building(builder_id: int, resolved_id: StringName, placement: Vector3) -> bool:
	var definition: BuildingDefinition = _ai._world.get_building_definition(resolved_id)
	var memory_key: String = "build:%s" % String(resolved_id)
	var ids: Array[int] = [builder_id]
	_ai._action_memory.record_attempt(memory_key)
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	var result: Dictionary = _ai._world.request_build(_ai._player_id, ids, resolved_id, placement)
	t = prof.lap(&"build.request_build", t) if prof != null else t
	var ok: bool = bool(result.get("ok", false))
	if ok:
		_ai._action_memory.record_success(memory_key)
		_ai._action_memory.clear_rejected_placements(resolved_id)
		_ai._invalidate_world_cache()
		_ai._placement_cache.clear()
		_ai._placement_planner._failed_until.clear()
	else:
		var reason: String = String(result.get("reason", ""))
		_ai._action_memory.record_failure(memory_key, _ai._elapsed, reason)
		var snapped: Vector3 = BuildGrid.snap_for_definition(definition, placement)
		_ai._action_memory.record_placement_rejected(resolved_id, snapped, _ai._elapsed)
		_ai._placement_rotation[resolved_id] = int(_ai._placement_rotation.get(resolved_id, 0)) + 3
		_ai._placement_cache.erase(resolved_id)
		_ai._invalidate_world_cache()
	if prof != null:
		prof.lap(&"build.post", t)
	return ok


func _can_afford_building(building_id: StringName) -> bool:
	var definition: BuildingDefinition = _ai._world.get_building_definition(building_id)
	if definition == null:
		return false
	return _ai._can_afford_cost(definition.get_cost(), _ai._world.get_player_resources(_ai._player_id))


func _resolve_prerequisite_building(building_id: StringName) -> StringName:
	if (
		_ai._world == null
		or building_id == &""
		or not _ai._world.has_method("get_missing_prerequisites")
	):
		return building_id
	var current_id: StringName = building_id
	for _step: int in range(12):
		var raw_missing: Variant = _ai._world.call("get_missing_prerequisites", _ai._player_id, current_id)
		if not (raw_missing is Array):
			return current_id
		var missing: Array[StringName] = []
		for raw_id: Variant in raw_missing as Array:
			missing.append(StringName(raw_id))
		if missing.is_empty():
			return current_id
		var next_id: StringName = missing[0]
		if next_id == &"" or not _ai._world.is_building_unlocked(_ai._player_id, next_id):
			return &""
		current_id = next_id
	return &""


func _try_fortifications() -> void:
	if _ai._colony_planner.is_saving_for_depot() or is_naval_task_force_freeze():
		return
	var preferred_towers: int = 2 if AiDoctrineRules.max_towers(_ai.get_profile_id(), _ai._profile) > _ai.MAX_TOWERS else 0
	if _count_towers() < preferred_towers and _try_build_extra_watchtower():
		return
	if _try_upgrade_towers():
		return
	_try_build_extra_watchtower()


func _try_upgrade_towers() -> bool:
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed() or building.is_upgrading() or building.definition == null:
			continue
		if (
			not _ai.TOWER_TIER_IDS.has(building.definition.building_id)
			and building.definition.building_id != &"building.castle"
		):
			continue
		if building.definition.upgrades_to == &"":
			continue
		var target_def: BuildingDefinition = _ai._world.get_building_definition(building.definition.upgrades_to)
		if target_def == null:
			continue
		var upgrade_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
			building.definition, target_def, building.definition.upgrades_to
		)
		if not _ai._can_spend_preserving_age(upgrade_cost):
			continue
		var key: String = "upgrade:%d:%s" % [building.entity_id, String(building.definition.upgrades_to)]
		if _ai._action_memory.is_blocked(key, _ai._elapsed):
			continue
		var check: Dictionary = _ai._world.can_upgrade_building(_ai._player_id, building.entity_id)
		if not bool(check.get("ok", false)):
			continue
		var result: Dictionary = _ai._world.request_upgrade_building(_ai._player_id, building.entity_id)
		if bool(result.get("ok", false)):
			_ai._action_memory.record_success(key)
			return true
		_ai._action_memory.record_failure(key, _ai._elapsed, String(result.get("reason", "")))
	return false


func _try_upgrade_economy_buildings() -> bool:
	if is_naval_task_force_freeze():
		return false
	for source_id: StringName in _ai.ECONOMY_UPGRADE_SOURCES:
		for building: BuildingEntity in _ai._own_buildings():
			if not building.is_alive() or not building.is_constructed() or building.is_upgrading():
				continue
			if building.definition == null or building.definition.building_id != source_id:
				continue
			if building.definition.upgrades_to == &"":
				continue
			var target_definition: BuildingDefinition = _ai._world.get_building_definition(building.definition.upgrades_to)
			if target_definition == null:
				continue
			var upgrade_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
				building.definition, target_definition, building.definition.upgrades_to
			)
			if not _ai._can_spend_preserving_age(upgrade_cost):
				continue
			var key: String = "upgrade:%d:%s" % [building.entity_id, String(building.definition.upgrades_to)]
			if _ai._action_memory.is_blocked(key, _ai._elapsed):
				continue
			var check: Dictionary = _ai._world.can_upgrade_building(_ai._player_id, building.entity_id)
			if not bool(check.get("ok", false)):
				continue
			var result: Dictionary = _ai._world.request_upgrade_building(_ai._player_id, building.entity_id)
			if bool(result.get("ok", false)):
				_ai._action_memory.record_success(key)
				return true
			_ai._action_memory.record_failure(key, _ai._elapsed, String(result.get("reason", "")))
	return false


## Converts one completed own source-family building in place into an
## upgrade-only target (Barracks -> Command Post, Workshop -> Siege Foundry,
## Blacksmith -> Forgehold) per [constant CONVERSION_UPGRADE_PLAN] once the
## target is unlocked, unlocks a currently trainable unit, is affordable while
## preserving the age bank and the world validates it. Prefers converting a
## second copy (highest entity id) so a base producer remains; converts the
## only copy when no second exists. At most one world validation and one
## request per decision (bounded cost); one conversion per target id.
func _try_conversion_upgrades() -> bool:
	if is_naval_task_force_freeze():
		return false
	var pending_sources: Array[StringName] = []
	for entry: Dictionary in _ai.CONVERSION_UPGRADE_PLAN:
		var target_id: StringName = entry["target"] as StringName
		var source_id: StringName = entry["source"] as StringName
		if _count_exact_own_buildings(target_id) > 0:
			continue
		var target_def: BuildingDefinition = _ai._world.get_building_definition(target_id)
		if target_def == null or not _ai._world.is_building_unlocked(_ai._player_id, target_id):
			continue
		# An earlier still-wanted conversion of the same source keeps priority.
		if pending_sources.has(source_id):
			continue
		pending_sources.append(source_id)
		var building: BuildingEntity = _pick_conversion_source(source_id, target_id)
		if building == null:
			continue
		if not target_def.trains.is_empty() and not _upgrade_unlocks_trainable_unit(building.definition, target_def):
			continue
		var cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(building.definition, target_def, target_id)
		if not _ai._can_spend_preserving_age(cost):
			continue
		var key: String = "convert:%d:%s" % [building.entity_id, String(target_id)]
		if _ai._action_memory.is_blocked(key, _ai._elapsed):
			continue
		var check: Dictionary = _ai._world.can_upgrade_building_to(_ai._player_id, building.entity_id, target_id)
		if not bool(check.get("ok", false)):
			_ai._action_memory.record_failure(key, _ai._elapsed, String(check.get("reason", "")))
			return false
		var result: Dictionary = _ai._world.request_upgrade_building(_ai._player_id, building.entity_id, target_id)
		if bool(result.get("ok", false)):
			_ai._action_memory.record_success(key)
			_ai._invalidate_world_cache()
			return true
		_ai._action_memory.record_failure(key, _ai._elapsed, String(result.get("reason", "")))
		return false
	return false


## Own buildings of exactly [param building_id], including in-progress
## upgrades toward it (family counts would include the conversion source).
## Plan count, raised by one per completed/in-progress conversion that
## consumed a source copy while a later conversion of the same source is still
## wanted and unlocked (Ironvale: Blacksmith -> Forgehold, then a second
## Blacksmith for Grand Armory). Family counts include converted copies.
func _plan_target_count(entry: Dictionary) -> int:
	var building_id: StringName = entry["id"] as StringName
	var count: int = int(entry["count"])
	var consumed: int = 0
	var still_wanted: bool = false
	for conversion: Dictionary in _ai.CONVERSION_UPGRADE_PLAN:
		if conversion["source"] as StringName != building_id:
			continue
		var target_id: StringName = conversion["target"] as StringName
		if _count_exact_own_buildings(target_id) > 0:
			consumed += 1
		elif _ai._world.is_building_unlocked(_ai._player_id, target_id):
			still_wanted = true
	return count + consumed if still_wanted else count


func _count_exact_own_buildings(building_id: StringName) -> int:
	var count: int = 0
	for building: BuildingEntity in _ai._own_buildings():
		if building.definition != null and building.definition.building_id == building_id:
			count += 1
		elif building.is_upgrading() and building.get_upgrade_target_id() == building_id:
			count += 1
	return count


## Completed, not-upgrading own source-family building whose definition
## offers [param target_id]. With two or more copies the lowest-id (primary)
## producer is kept and the remaining copy with the shortest queue (ties:
## highest id) converts; a single copy converts itself.
func _pick_conversion_source(source_id: StringName, target_id: StringName) -> BuildingEntity:
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(source_id)
	if family.is_empty():
		family = [source_id] as Array[StringName]
	var candidates: Array[BuildingEntity] = []
	for building: BuildingEntity in _ai._own_buildings():
		if (
			building == null or not building.is_alive() or not building.is_constructed()
			or building.is_upgrading() or building.definition == null
			or building.definition.building_id == target_id
			or not family.has(building.definition.building_id)
		):
			continue
		if building.definition.get_upgrade_target_ids().has(target_id):
			candidates.append(building)
	if candidates.size() <= 1:
		return candidates[0] if not candidates.is_empty() else null
	var primary: BuildingEntity = candidates[0]
	for building: BuildingEntity in candidates:
		if building.entity_id < primary.entity_id:
			primary = building
	var best: BuildingEntity = null
	var best_queue: int = 0
	for building: BuildingEntity in candidates:
		if building == primary:
			continue
		var queue: int = _ai._queue_length(building) if not building.definition.trains.is_empty() else 0
		if best == null or queue < best_queue or (queue == best_queue and building.entity_id > best.entity_id):
			best = building
			best_queue = queue
	return best


func _is_tiered_production_building(building_id: StringName) -> bool:
	for base_id: StringName in _ai.PRODUCTION_TIER_BASE_IDS:
		var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(base_id)
		if family.has(building_id) or base_id == building_id:
			return true
	return false


func _upgrade_unlocks_trainable_unit(
	current_def: BuildingDefinition, target_def: BuildingDefinition
) -> bool:
	for unit_id: StringName in target_def.trains:
		if current_def.trains.has(unit_id):
			continue
		if unit_id == _ai.PRIEST_UNIT_ID:
			continue
		if _ai._world.get_unit_definition(unit_id) == null:
			continue
		if _ai._world.is_unit_unlocked(_ai._player_id, unit_id):
			return true
	return false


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


func _try_upgrade_production_buildings() -> bool:
	if is_naval_task_force_freeze():
		return false
	for base_id: StringName in _ai.PRODUCTION_TIER_BASE_IDS:
		var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(base_id)
		for building: BuildingEntity in _ai._own_buildings():
			if not building.is_alive() or not building.is_constructed() or building.is_upgrading():
				continue
			if building.definition == null or not family.has(building.definition.building_id):
				continue
			if building.definition.upgrades_to == &"":
				continue
			var target_def: BuildingDefinition = _ai._world.get_building_definition(building.definition.upgrades_to)
			if target_def == null or not _upgrade_unlocks_trainable_unit(building.definition, target_def):
				continue
			var upgrade_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
				building.definition, target_def, building.definition.upgrades_to
			)
			if not _ai._can_spend_preserving_age(upgrade_cost):
				continue
			var key: String = "upgrade:%d:%s" % [building.entity_id, String(building.definition.upgrades_to)]
			if _ai._action_memory.is_blocked(key, _ai._elapsed):
				continue
			var check: Dictionary = _ai._world.can_upgrade_building(_ai._player_id, building.entity_id)
			if not bool(check.get("ok", false)):
				continue
			var result: Dictionary = _ai._world.request_upgrade_building(_ai._player_id, building.entity_id)
			if bool(result.get("ok", false)):
				_ai._action_memory.record_success(key)
				return true
			_ai._action_memory.record_failure(key, _ai._elapsed, String(result.get("reason", "")))
	return false


func _try_build_extra_watchtower() -> bool:
	var tower_cap: int = AiDoctrineRules.max_towers(_ai.get_profile_id(), _ai._profile)
	if _count_towers() >= tower_cap:
		return false
	if not _has_constructed_military_production():
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var min_wood: int = AiDoctrineRules.tower_min_wood(_ai.get_profile_id(), _ai._profile)
	if (
		int(resources.get("wood", 0)) < min_wood
		or int(resources.get("stone", 0)) < _ai.WATCHTOWER_MIN_STONE
	):
		return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return false
	return _try_start_building(builder, &"building.watchtower")


func _count_towers() -> int:
	var count: int = 0
	for building: BuildingEntity in _ai._own_buildings():
		if building.is_alive() and building.definition != null and _ai.TOWER_TIER_IDS.has(building.definition.building_id):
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
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed() or building.definition == null:
			continue
		if production_family.has(building.definition.building_id):
			return true
	return false


func _nation_unique_building_id() -> StringName:
	var nation: NationDefinition = _ai._world.get_player_nation(_ai._player_id)
	if nation == null or nation.unique_buildings.is_empty():
		return &""
	return nation.unique_buildings[0]


func _wants_nation_unique_building() -> bool:
	var unique_id: StringName = _nation_unique_building_id()
	if unique_id == &"" or _ai._count_own_buildings(unique_id) >= 1:
		return false
	# Upgrade-only uniques (Forgehold) arrive through _try_conversion_upgrades.
	var unique_def: BuildingDefinition = _ai._world.get_building_definition(unique_id)
	if unique_def == null or not unique_def.buildable:
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, unique_id):
		return false
	# Only claim the unique slot when its prerequisites are already done; never
	# detour the core Barracks/Blacksmith age plan into an optional unique chain.
	if _ai._world.has_method("get_missing_prerequisites"):
		var raw_missing: Variant = _ai._world.call("get_missing_prerequisites", _ai._player_id, unique_id)
		if raw_missing is Array and not (raw_missing as Array).is_empty():
			return false
	return true


func _next_planned_building_id() -> StringName:
	for entry: Dictionary in _ordered_build_plan():
		var building_id: StringName = entry["id"] as StringName
		if building_id == &"building.dock" and not _ai._has_meaningful_naval_water():
			continue
		if building_id == _ai.NATION_UNIQUE_PLAN_ANCHOR and _wants_nation_unique_building():
			return _resolve_prerequisite_building(_nation_unique_building_id())
		if _ai._count_own_buildings(building_id) >= _plan_target_count(entry):
			continue
		if _ai._world.get_building_definition(building_id) == null:
			continue
		if not _ai._world.is_building_unlocked(_ai._player_id, building_id):
			continue
		if building_id == _ai.FIELD_BUILDING_ID and not _ai._ai_wants_field_now():
			continue
		return _resolve_prerequisite_building(building_id)
	if _wants_nation_unique_building():
		return _resolve_prerequisite_building(_nation_unique_building_id())
	return &""


func _pending_building_id() -> StringName:
	if _ai._get_own_town_center() == null:
		return &""
	if _has_unfinished_own_building():
		return &""
	var required_id: StringName = _ai._required_building_for_next_age()
	if required_id != &"" and _ai._world.is_building_unlocked(_ai._player_id, required_id):
		return _resolve_prerequisite_building(required_id)
	return _next_planned_building_id()


func _should_hold_for_building() -> bool:
	# Nothing left to bank for at the final age or without a Town Center: the
	# AI fields its army instead of hoarding for optional construction.
	if _ai._get_own_town_center() == null or _ai._world.get_next_age_definition(_ai._player_id) == null:
		return false
	var pending_id: StringName = _pending_building_id()
	if pending_id == &"":
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(pending_id)
	if definition == null or not is_finite(_ai._find_placement(pending_id).x):
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	return not _ai._can_afford_cost(definition.get_cost(), resources)


func _should_save_for_construction() -> bool:
	# Final age or lost Town Center: optional construction no longer holds troops.
	if _ai._get_own_town_center() == null or _ai._world.get_next_age_definition(_ai._player_id) == null:
		return false
	var next_id: StringName = _next_planned_building_id()
	if next_id == &"":
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(next_id)
	if definition == null or not is_finite(_ai._find_placement(next_id).x):
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	return not _ai._can_afford_cost(definition.get_cost(), resources)


func _pick_builder_worker() -> SkirmishUnitEntity:
	var workers: Array[SkirmishUnitEntity] = _ai._own_workers()
	if workers.is_empty():
		return null
	var fallback: SkirmishUnitEntity = null
	for worker: SkirmishUnitEntity in workers:
		if worker == null or not worker.is_alive():
			continue
		if _ai._forward_base_planner.is_locked_worker(worker.entity_id):
			continue
		if fallback == null:
			fallback = worker
		if worker.get_specialization() == _ai.SPECIALIZATION_BUILDER:
			return worker
	return fallback
