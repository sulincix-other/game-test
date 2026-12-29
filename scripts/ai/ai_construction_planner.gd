class_name AiConstructionPlanner
extends RefCounted
## Build/upgrade planning and prerequisites extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _has_unfinished_own_building() -> bool:
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed():
			return true
	return false


func _assign_builders_to_unfinished() -> void:
	var building: BuildingEntity = null
	for candidate: BuildingEntity in _ai._own_buildings():
		if not candidate.is_constructed():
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
		# Once a dedicated Builder exists, add it to the crew even if a
		# non-specialized Worker already started the site.
		if (
			worker.get_task_target_id() == building.entity_id
			and worker.get_specialization() != _ai.SPECIALIZATION_BUILDER
			and builder.get_specialization() == _ai.SPECIALIZATION_BUILDER
		):
			var crew_ids: Array[int] = [builder.entity_id]
			_ai._world.request_assign_build(_ai._player_id, crew_ids, building.entity_id)
		return
	var ids: Array[int] = [builder.entity_id]
	_ai._world.request_assign_build(_ai._player_id, ids, building.entity_id)


func _try_start_dock_if_feudal() -> bool:
	if not _ai._world.has_water():
		_ai._dock_rush_active = false
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, &"building.dock"):
		_ai._dock_rush_active = false
		return false
	if _ai._count_own_buildings(&"building.dock") > 0:
		_ai._dock_rush_active = false
		return false
	# Explicit crossing policy: when the enemy HQ is on another island, the
	# Dock chain jumps ahead of age-saving/required structures (and overrides
	# max_ships=0) so a transport can be built without stalling behind tech.
	var crossing_priority: bool = _ai._requires_naval_crossing()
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
	if not _can_afford_building(resolved_id):
		if _ai._dock_rush_active and is_finite(_ai._find_placement(resolved_id).x):
			return true
		return false
	if not is_finite(_ai._find_placement(resolved_id).x):
		_ai._dock_rush_active = false
		return false
	if _try_start_building(builder, &"building.dock"):
		_ai._dock_rush_active = resolved_id != &"building.dock"
		return true
	return _ai._dock_rush_active


func _try_build_early_farms() -> bool:
	if _ai._elapsed < _ai.AGE_START_SECONDS:
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, _ai.FARM_BUILDING_ID):
		return false
	# Core age-required structures (Barracks/Blacksmith/Workshop) always come
	# before optional passive-food Farms.
	if _ai._required_building_for_next_age() != &"":
		return false
	# Never start an optional extra Farm ahead of the next planned core entry.
	if _pending_building_id() != &"":
		return false
	var age_definition: AgeDefinition = _ai._world.get_current_age_definition(_ai._player_id)
	var farm_goal: int = 1
	if age_definition != null and age_definition.order >= 3:
		farm_goal = _ai.EARLY_FARMS_BY_AGE_ORDER
	if _ai._count_own_buildings(_ai.FARM_BUILDING_ID) >= farm_goal:
		return false
	# From Castle on, a second Farm only starts once the next age's required
	# structures exist (it never delays the Workshop/Imperial chain).
	if farm_goal > 1 and _ai._required_building_for_next_age() != &"":
		return false
	if _has_unfinished_own_building():
		return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return false
	if not _can_afford_building(_ai.FARM_BUILDING_ID):
		return false
	return _try_start_building(builder, _ai.FARM_BUILDING_ID)


func _try_build_aura_field() -> bool:
	if _ai._elapsed < _ai.AGE_START_SECONDS:
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, _ai.FIELD_BUILDING_ID):
		return false
	if _ai._required_building_for_next_age() != &"":
		return false
	# Ask the world's own passive-income rule which Farm/Mill still has no
	# Field in its 8 m aura, then place one on a validated in-aura ring.
	if _ai._first_uncovered_income_farm() == null:
		return false
	var farm_count: int = _ai._count_own_income_farms()
	if _ai._count_own_buildings(_ai.FIELD_BUILDING_ID) >= _ai.AI_FIELDS_PER_FARM_GOAL * maxi(farm_count, 1):
		return false
	if _has_unfinished_own_building():
		return false
	var builder: SkirmishUnitEntity = _pick_builder_worker()
	if builder == null:
		return false
	if not _can_afford_building(_ai.FIELD_BUILDING_ID):
		return false
	return _try_start_building(builder, _ai.FIELD_BUILDING_ID)


func _try_rebuild_town_center() -> void:
	var camp: BuildingEntity = _ai._get_own_town_center()
	if camp != null:
		if not is_finite(_ai._home_position.x):
			_ai._home_position = camp.global_position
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
	# A nation-unique building whose prerequisites are already complete (e.g.
	# Forgehold after Barracks) is claimed before optional plan entries; its
	# trainable unique unit then comes online early in Feudal.
	if _wants_nation_unique_building():
		if _try_start_building(builder, _nation_unique_building_id()):
			return
	# Age-requirement buildings (Blacksmith for Castle, Workshop for Imperial)
	# jump ahead of the regular plan so the AI can advance as soon as affordable.
	var required_id: StringName = _ai._required_building_for_next_age()
	if (
		required_id != &""
		and _ai._world.is_building_unlocked(_ai._player_id, required_id)
		and _try_start_building(builder, required_id)
	):
		return
	# Near the population cap, add a bounded House before optional plan entries
	# (+10 cap each); an unaffordable attempt falls through so the AI never stalls.
	if _ai_wants_house_now() and _try_start_building(builder, _ai.HOUSE_BUILDING_ID):
		return
	var new_types_started: int = 0
	for entry: Dictionary in _ai.BUILD_PLAN:
		var building_id: StringName = entry["id"] as StringName
		if building_id == _ai.NATION_UNIQUE_PLAN_ANCHOR and _wants_nation_unique_building():
			if _try_start_building(builder, _nation_unique_building_id()):
				return
		var target_count: int = int(entry["count"])
		if _ai._count_own_buildings(building_id) >= target_count:
			continue
		if not _ai._world.is_building_unlocked(_ai._player_id, building_id):
			continue
		if building_id == _ai.FIELD_BUILDING_ID and not _ai._ai_wants_field_now():
			continue
		var is_wave2: bool = _ai.NEW_BUILDING_IDS.has(building_id)
		if is_wave2 and new_types_started >= _ai.MAX_NEW_BUILDING_TYPES_PER_CYCLE:
			continue
		# Bank for the first incomplete plan entry (or its missing prerequisite)
		# instead of skipping ahead to cheaper later entries: keeps the core
		# build order deterministic and lets prerequisites resolve in sequence.
		var resolved_id: StringName = _resolve_prerequisite_building(building_id)
		if resolved_id == &"":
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


func _ai_wants_house_now() -> bool:
	var population: Dictionary = _ai._world.get_population(_ai._player_id)
	if int(population["used"]) + _ai.HOUSE_POPULATION_BUFFER < int(population["cap"]):
		return false
	if _ai._count_own_buildings(_ai.HOUSE_BUILDING_ID) >= _ai.MAX_AI_HOUSES:
		return false
	if not _ai._world.is_building_unlocked(_ai._player_id, _ai.HOUSE_BUILDING_ID):
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(_ai.HOUSE_BUILDING_ID)
	return definition != null and definition.population_bonus > 0


func _try_start_building(builder: SkirmishUnitEntity, building_id: StringName) -> bool:
	var resolved_id: StringName = _resolve_prerequisite_building(building_id)
	if resolved_id == &"":
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(resolved_id)
	if definition == null:
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if not _ai._can_afford_cost(definition.get_cost(), resources):
		return false
	var placement: Vector3 = _ai._find_placement(resolved_id)
	if not is_finite(placement.x):
		return false
	var ids: Array[int] = [builder.entity_id]
	var result: Dictionary = _ai._world.request_build(_ai._player_id, ids, resolved_id, placement)
	var ok: bool = bool(result.get("ok", false))
	if ok:
		# A new construction site was added to the world immediately.
		_ai._invalidate_world_cache()
		_ai._placement_cache.clear()
	else:
		_ai._placement_cache.erase(resolved_id)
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
	if _try_upgrade_towers():
		return
	_try_build_extra_watchtower()


func _try_upgrade_towers() -> bool:
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed() or building.is_upgrading() or building.definition == null:
			continue
		if not _ai.TOWER_TIER_IDS.has(building.definition.building_id):
			continue
		if building.definition.upgrades_to == &"":
			continue
		var check: Dictionary = _ai._world.can_upgrade_building(_ai._player_id, building.entity_id)
		if not bool(check.get("ok", false)):
			continue
		var result: Dictionary = _ai._world.request_upgrade_building(_ai._player_id, building.entity_id)
		if bool(result.get("ok", false)):
			return true
	return false


func _try_upgrade_economy_buildings() -> bool:
	for source_id: StringName in _ai.ECONOMY_UPGRADE_SOURCES:
		for building: BuildingEntity in _ai._own_buildings():
			if not building.is_alive() or not building.is_constructed() or building.is_upgrading():
				continue
			if building.definition == null or building.definition.building_id != source_id:
				continue
			if building.definition.upgrades_to == &"":
				continue
			var target_definition: BuildingDefinition = _ai._world.get_building_definition(building.definition.upgrades_to)
			if target_definition == null or not _ai._can_spend_preserving_age(target_definition.get_cost()):
				continue
			var check: Dictionary = _ai._world.can_upgrade_building(_ai._player_id, building.entity_id)
			if not bool(check.get("ok", false)):
				continue
			var result: Dictionary = _ai._world.request_upgrade_building(_ai._player_id, building.entity_id)
			if bool(result.get("ok", false)):
				return true
	return false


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
			if not _ai._can_spend_preserving_age(target_def.get_cost()):
				continue
			var check: Dictionary = _ai._world.can_upgrade_building(_ai._player_id, building.entity_id)
			if not bool(check.get("ok", false)):
				continue
			var result: Dictionary = _ai._world.request_upgrade_building(_ai._player_id, building.entity_id)
			if bool(result.get("ok", false)):
				return true
	return false


func _try_build_extra_watchtower() -> bool:
	if _count_towers() >= _ai.MAX_TOWERS:
		return false
	if not _has_constructed_military_production():
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if (
		int(resources.get("wood", 0)) < _ai.WATCHTOWER_MIN_WOOD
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
	for entry: Dictionary in _ai.BUILD_PLAN:
		var building_id: StringName = entry["id"] as StringName
		if building_id == _ai.NATION_UNIQUE_PLAN_ANCHOR and _wants_nation_unique_building():
			return _resolve_prerequisite_building(_nation_unique_building_id())
		if _ai._count_own_buildings(building_id) >= int(entry["count"]):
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
	for worker: SkirmishUnitEntity in workers:
		if worker.get_specialization() == _ai.SPECIALIZATION_BUILDER:
			return worker
	return workers[0]
