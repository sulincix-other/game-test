class_name AiProductionPlanner
extends RefCounted
## Unit/ship training, drill and conversion planning extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _try_train_workers_early() -> void:
	var workers_count: int = _ai._own_workers().size()
	var town_center: BuildingEntity = _ai._get_own_town_center()
	if town_center == null:
		return
	# Profile target_workers drives the desired land-worker count while keeping
	# the legacy opening/post-outpost floors so default-profile progression and
	# deterministic opening spends stay stable (boomer trains above the floor).
	var profile_target: int = _ai._profile.target_workers if _ai._profile != null else _ai.TARGET_WORKERS
	var worker_goal: int = maxi(_ai.TARGET_WORKERS if workers_count <= _ai.MIN_WORKERS_TO_KEEP else _ai.MIN_WORKERS_FOR_DRILL, profile_target)
	if _ai._is_post_outpost():
		worker_goal = maxi(_ai.MAX_WORKERS, profile_target)
	if workers_count >= worker_goal:
		return
	if _queue_length(town_center) >= _ai.MAX_QUEUE_PER_BUILDING:
		return
	if _ai._is_saving_for_required_building():
		return
	# Extra Workers are affordable while an age advance is already running (its
	# cost is paid) but not while banking the next age advance: food-priced
	# Workers would otherwise eat the age stockpile.
	if _ai._is_saving_for_age() and not _ai._world.is_advancing_age(_ai._player_id):
		return
	var pending_gate_id: StringName = _ai._pending_building_id()
	if (
		(
			pending_gate_id == &"building.barracks"
			or pending_gate_id == &"building.blacksmith"
			or pending_gate_id == &"building.workshop"
		)
		and not _ai._can_afford_building(pending_gate_id)
	):
		return
	var worker_definition: UnitDefinition = _ai._world.get_unit_definition(&"unit.worker")
	if worker_definition == null:
		return
	var worker_cost: Dictionary = _ai._unit_cost(&"unit.worker")
	if not _ai._can_afford_cost(worker_cost, _ai._world.get_player_resources(_ai._player_id)):
		return
	if not _ai._can_spend_preserving_age(worker_cost):
		return
	_ai._world.request_train(_ai._player_id, town_center.entity_id, &"unit.worker")


func _try_train_units() -> void:
	var holding: bool = _ai._is_post_outpost() and _ai._should_hold_for_building()
	var core_pending: bool = _ai._core_economy_building_pending_unaffordable()
	# Build a small strike force before banking for the next planned structure.
	var fighters: int = _count_fighters()
	# While banking an age advance the age cost reserve is mandatory so Castle
	# and Imperial actually complete instead of draining into endless
	# replacement units. During an age advance every unit is affordable again
	# through _can_spend_preserving_age().
	var holding_for_age_or_core: bool = _ai._is_saving_for_age() or _ai._is_saving_for_required_building()
	var saving_for_age: bool = holding_for_age_or_core and not _ai._world.is_advancing_age(_ai._player_id)
	var army_under_goal: bool = (
		fighters < _ai.ARMY_GOAL_DURING_SAVE
		and _ai._is_post_outpost()
		and not holding_for_age_or_core
		and not (_ai._tc_too_tough and _ai._own_age_order() < 4)
	)
	if (_ai._should_save_for_construction() or holding) and fighters >= _ai.ARMY_GOAL_DURING_SAVE:
		# Priests are capped at MAX_PRIESTS, so keep training them while saving.
		_try_train_priest()
		return
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed() or building.definition == null or building.is_upgrading():
			continue
		if building.definition.building_id == &"building.town_center":
			continue
		if (
			building.definition.building_id == &"building.dock"
			or building.definition.building_id == &"building.shipyard"
		):
			continue
		if _queue_length(building) >= _ai.MAX_QUEUE_PER_BUILDING:
			continue
		var candidates: Array[StringName] = []
		for unit_id: StringName in building.definition.trains:
			# Priests are capped and trained separately in _try_train_priest.
			if unit_id == _ai.PRIEST_UNIT_ID:
				continue
			if _ai._world.is_unit_unlocked(_ai._player_id, unit_id):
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
		var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
		var rotation_state: Dictionary = _ai._building_train_rotations.get(building.entity_id, {}) as Dictionary
		var start: int = 0
		if (
			not rotation_state.is_empty()
			and StringName(rotation_state.get("definition_id", &"")) == building.definition.building_id
		):
			start = int(rotation_state.get("index", 0)) % candidates.size()
		else:
			start = _ai._tier_added_start_index(building.definition, candidates) % candidates.size()
		# Counter-production: when hostile military has been observed, the
		# deterministic CounterProduction ranking (profile counter weights +
		# preferred units + observed composition) reorders the trainable pool
		# ahead of the default rotation. Gates below still filter affordability,
		# core-economy wood holds and age reserves, then rotation is fallback.
		# Counter ordering starts once the minimum strike force exists so the
		# cheap opening rotation still grows the first wave on schedule.
		var ordered_candidates: Array[StringName] = []
		if (
			not _ai._observed_enemy_entries.is_empty() and _ai._profile != null
			and fighters >= _ai.MIN_ATTACK_ARMY
		):
			var ranked: Array[Dictionary] = CounterProduction.rank_counters(
				_ai._observed_enemy_entries, candidates, _ai._profile, {"has_water": _ai._world.has_water()}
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
			var candidate_def: UnitDefinition = _ai._world.get_unit_definition(candidate_id)
			var candidate_cost: Dictionary = _ai._unit_cost(candidate_id)
			if candidate_def == null or not _ai._can_afford_cost(candidate_cost, resources):
				continue
			if core_pending and int(candidate_cost.get("wood", 0)) > 0:
				continue
			if saving_for_age:
				continue
			var reserve_ok: bool = _ai._can_spend_preserving_age(candidate_cost)
			if not army_under_goal and not reserve_ok:
				continue
			var result: Dictionary = _ai._world.request_train(_ai._player_id, building.entity_id, candidate_id)
			if bool(result.get("ok", false)):
				_ai._train_rotation += 1
				_ai._building_train_rotations[building.entity_id] = {
					"definition_id": building.definition.building_id,
					"index": (candidates.find(candidate_id) + 1) % candidates.size(),
				}
				break
	_try_train_priest()


func _try_train_priest() -> void:
	if not _ai._world.is_unit_unlocked(_ai._player_id, _ai.PRIEST_UNIT_ID):
		return
	var definition: UnitDefinition = _ai._world.get_unit_definition(_ai.PRIEST_UNIT_ID)
	if definition == null:
		return
	var priest_total: int = 0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit.is_alive() and unit.definition != null and unit.definition.unit_id == _ai.PRIEST_UNIT_ID:
			priest_total += 1
	if priest_total >= _ai.MAX_PRIESTS:
		return
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed() or building.definition == null:
			continue
		if building.definition.building_id != &"building.monastery":
			continue
		if not building.definition.trains.has(_ai.PRIEST_UNIT_ID):
			continue
		if _queue_length(building) >= _ai.MAX_QUEUE_PER_BUILDING:
			continue
		for entry: Dictionary in _ai._world.get_production_queue_entries(building.entity_id):
			if StringName(entry.get("unit_id", &"")) == _ai.PRIEST_UNIT_ID:
				priest_total += 1
		if priest_total >= _ai.MAX_PRIESTS:
			return
		var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
		if not _ai._can_afford_cost(_ai._unit_cost(_ai.PRIEST_UNIT_ID), resources):
			return
		var result: Dictionary = _ai._world.request_train(_ai._player_id, building.entity_id, _ai.PRIEST_UNIT_ID)
		if bool(result.get("ok", false)):
			return


func _run_conversion_step() -> void:
	var service: ConversionService = _ai._world.get_conversion_service()
	if service == null:
		return
	var priests: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _ai._own_units():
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
	for hostile_id: int in _ai._hostile_player_ids():
		candidates.append_array(_ai._hostile_units(hostile_id))
	candidates.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	for priest: SkirmishUnitEntity in priests:
		if service.get_cooldown_remaining(priest.entity_id) > 0.0:
			continue
		if _ai._world.is_priest_channeling(priest.entity_id):
			continue
		var target_id: int = _pick_conversion_target(priest, candidates, service)
		if target_id <= 0:
			continue
		_ai._world.request_convert_unit(_ai._player_id, priest.entity_id, target_id)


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
		if target.owner_player_id == _ai._player_id or target.owner_player_id <= 0:
			continue
		if not _ai._world.is_hostile(_ai._player_id, target.owner_player_id):
			continue
		if not ConversionRules.is_convertible_unit(target.definition):
			continue
		if service.is_converted(target.entity_id):
			continue
		if not ConversionRules.is_within_range(
			priest.global_position, target.global_position, definition.conversion_range
		):
			continue
		var distance: float = _ai._planar_distance(priest.global_position, target.global_position)
		if distance < best_distance - 0.0001:
			best_distance = distance
			best_id = target.entity_id
	return best_id


func _try_train_ships() -> void:
	var dock: BuildingEntity = _constructed_dock_or_shipyard()
	if dock == null or dock.definition == null:
		return
	if _queue_length(dock) >= _ai.MAX_QUEUE_PER_BUILDING:
		return
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var queued: Array[StringName] = _ai._world.get_production_queue(dock.entity_id)
	# Crossing maps train a transport first (profile max_ships=0 still gets one).
	if _ai._naval_crossing_needed and _ai._count_transport_ships() == 0 and not queued.has(_ai.TRANSPORT_SHIP_ID):
		if dock.definition.trains.has(_ai.TRANSPORT_SHIP_ID) and _ai._world.is_unit_unlocked(_ai._player_id, _ai.TRANSPORT_SHIP_ID):
			var transport_def: UnitDefinition = _ai._world.get_unit_definition(_ai.TRANSPORT_SHIP_ID)
			if transport_def != null and _ai._can_afford_cost(_ai._unit_cost(_ai.TRANSPORT_SHIP_ID), resources):
				var transport_result: Dictionary = _ai._world.request_train(_ai._player_id, dock.entity_id, _ai.TRANSPORT_SHIP_ID)
				if bool(transport_result.get("ok", false)):
					return
	if _count_fishing_boats() == 0 and not queued.has(&"unit.fishing_boat"):
		var boat_def: UnitDefinition = _ai._world.get_unit_definition(&"unit.fishing_boat")
		if boat_def == null or _ai._can_afford_cost(boat_def.get_cost(), resources):
			var boat_result: Dictionary = _ai._world.request_train(_ai._player_id, dock.entity_id, &"unit.fishing_boat")
			if bool(boat_result.get("ok", false)):
				return
	# Merchant Cog: armed trade income after the first fishing boat, capped at two,
	# never queued twice; while a cog is pending the AI saves for it before warships.
	var cog_def: UnitDefinition = _pending_merchant_cog_definition()
	if cog_def != null:
		if _ai._can_afford_cost(cog_def.get_cost(), resources):
			var cog_result: Dictionary = _ai._world.request_train(_ai._player_id, dock.entity_id, _ai.MERCHANT_COG_ID)
			if bool(cog_result.get("ok", false)):
				return
		return
	# Merchant cogs are trade vessels and do not consume the warship fleet cap.
	# Fleet cap comes from the AI profile; a crossing map with zero ships still
	# keeps one transport slot (already trained above).
	var fleet_cap: int = _ai._profile.max_ships if _ai._profile != null else _ai.MAX_SHIPS
	if _ai._naval_crossing_needed:
		fleet_cap = maxi(fleet_cap, 1)
	if _count_ships() - _count_merchant_cogs() >= fleet_cap:
		return
	if _ai._count_transport_ships() == 0 and _ai._naval_crossing_needed:
		return
	var candidates: Array[StringName] = []
	for unit_id: StringName in _ai.WARSHIP_IDS:
		if not dock.definition.trains.has(unit_id) or not _ai._world.is_unit_unlocked(_ai._player_id, unit_id):
			continue
		var ship_def: UnitDefinition = _ai._world.get_unit_definition(unit_id)
		if ship_def != null and _ai._can_afford_cost(ship_def.get_cost(), resources):
			candidates.append(unit_id)
	if candidates.is_empty():
		return
	var start: int = _ai._ship_rotation % candidates.size()
	for offset: int in range(candidates.size()):
		var candidate_id: StringName = candidates[(start + offset) % candidates.size()]
		var result: Dictionary = _ai._world.request_train(_ai._player_id, dock.entity_id, candidate_id)
		if bool(result.get("ok", false)):
			_ai._ship_rotation += 1
			return


func _count_ships() -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit.is_alive() and unit.is_naval():
			count += 1
	return count


func _count_fishing_boats() -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit.is_alive() and unit.is_naval() and unit.is_worker():
			count += 1
	return count


func _constructed_dock_or_shipyard() -> BuildingEntity:
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed() or building.definition == null:
			continue
		if (
			building.definition.building_id == &"building.dock"
			or building.definition.building_id == &"building.shipyard"
		):
			return building
	return null


func _pending_merchant_cog_definition() -> UnitDefinition:
	if _count_fishing_boats() == 0 or _count_merchant_cogs() >= _ai.MAX_MERCHANT_COGS:
		return null
	var dock: BuildingEntity = _constructed_dock_or_shipyard()
	if dock == null or dock.definition == null or not dock.definition.trains.has(_ai.MERCHANT_COG_ID):
		return null
	if not _ai._world.is_unit_unlocked(_ai._player_id, _ai.MERCHANT_COG_ID):
		return null
	if _ai._world.get_production_queue(dock.entity_id).has(_ai.MERCHANT_COG_ID):
		return null
	var cog_def: UnitDefinition = _ai._world.get_unit_definition(_ai.MERCHANT_COG_ID)
	if cog_def == null:
		return null
	var population: Dictionary = _ai._world.get_population(_ai._player_id)
	if int(population["used"]) + cog_def.population_cost > int(population["cap"]):
		return null
	return cog_def


func _needs_first_ship() -> bool:
	var dock: BuildingEntity = _constructed_dock_or_shipyard()
	if dock == null or _count_fishing_boats() > 0:
		return false
	if _ai._world.get_production_queue(dock.entity_id).has(&"unit.fishing_boat"):
		return false
	return _ai._world.get_unit_definition(&"unit.fishing_boat") != null


func _is_saving_for_merchant_cog() -> bool:
	var cog_def: UnitDefinition = _pending_merchant_cog_definition()
	if cog_def == null:
		return false
	return not _ai._can_afford_cost(cog_def.get_cost(), _ai._world.get_player_resources(_ai._player_id))


func _count_merchant_cogs() -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit.is_alive() and unit.definition != null and unit.definition.unit_id == _ai.MERCHANT_COG_ID:
			count += 1
	return count


func _try_drill_worker() -> bool:
	var workers: Array[SkirmishUnitEntity] = _ai._own_workers()
	if workers.size() < _ai.MIN_WORKERS_FOR_DRILL:
		return false
	var candidates: Array[Dictionary] = []
	for building: BuildingEntity in _ai._own_buildings():
		if not building.is_constructed() or building.definition == null:
			continue
		if building.definition.requires_water:
			continue
		for unit_id: StringName in building.definition.trains:
			var definition: UnitDefinition = _ai._world.get_unit_definition(unit_id)
			# Never convert Workers into soldiers or ships; only distinct
			# land worker-type targets are legal drill conversions.
			if definition == null or not definition.is_worker() or definition.is_naval() or unit_id == &"unit.worker":
				continue
			if not _ai._world.is_unit_unlocked(_ai._player_id, unit_id):
				continue
			candidates.append({"building": building, "unit_id": unit_id})
	if candidates.is_empty():
		return false
	var worker: SkirmishUnitEntity = _pick_drill_worker(workers)
	if worker == null:
		return false
	var count: int = candidates.size()
	var start: int = _ai._drill_rotation % count
	for offset: int in range(count):
		var candidate: Dictionary = candidates[(start + offset) % count]
		var building: BuildingEntity = candidate["building"] as BuildingEntity
		var unit_id: StringName = candidate["unit_id"] as StringName
		var check: Dictionary = _ai._world.can_drill_worker(_ai._player_id, worker.entity_id, building.entity_id, unit_id)
		if not bool(check.get("ok", false)):
			continue
		var result: Dictionary = _ai._world.request_drill_worker(_ai._player_id, worker.entity_id, building.entity_id, unit_id)
		if bool(result.get("ok", false)):
			_ai._invalidate_world_cache()
			_ai._drill_rotation += 1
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
			_ai.SPECIALIZATION_MINER: miner_count += 1
			_ai.SPECIALIZATION_FARMER: farmer_count += 1
	var builder_candidate: SkirmishUnitEntity = null
	var builder_busy: bool = false
	var spare_farmer: SkirmishUnitEntity = null
	var idle_candidate: SkirmishUnitEntity = null
	var generic_candidate: SkirmishUnitEntity = null
	for worker: SkirmishUnitEntity in workers:
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD:
			if worker.get_specialization() == _ai.SPECIALIZATION_BUILDER:
				builder_busy = true
			continue
		var spec_id: StringName = worker.get_specialization()
		if spec_id == _ai.SPECIALIZATION_BUILDER:
			if builder_candidate == null:
				builder_candidate = worker
			continue
		if spec_id == _ai.SPECIALIZATION_MINER and miner_count <= 1:
			continue
		if spec_id == _ai.SPECIALIZATION_FARMER:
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
	return _ai._world.get_production_queue(building.entity_id).size()


func _count_fighters() -> int:
	# Nation heroes are defenders/escorts, not a substitute for trained army.
	var count: int = 0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if not unit.is_worker() and unit.is_alive() and not _ai._is_hero_unit(unit):
			count += 1
	return count
