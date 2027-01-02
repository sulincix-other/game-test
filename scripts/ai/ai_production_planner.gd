class_name AiProductionPlanner
extends RefCounted
## Unit/ship training, drill and conversion planning extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _try_train_workers_early() -> void:
	var task_force_pending: bool = (
		_ai._colony_planner.is_island_map()
		and _ai._naval_crossing.is_task_force_pending()
	)
	# Settlers abroad count toward the worker goal, otherwise losing home
	# workers to colonies would train endless replacements.
	var workers_count: int = _ai._query_cache._own_worker_total()
	var town_center: BuildingEntity = _ai._get_own_town_center()
	if town_center == null:
		return
	var profile_target: int = _ai.get_target_workers_goal()
	var worker_goal: int = AiProgressionRules.worker_goal(
		profile_target, _ai._own_age_order(), _ai._elapsed, workers_count
	)
	# On naval-priority maps keep the Outpost opening at 4 Workers so mixed
	# wood/food Worker costs do not drain the Feudal food bank or Dock wood;
	# the population grows again once Feudal + dock expansion is under way.
	if _ai._own_age_order() < 2 and _ai._colony_planner.is_naval_priority_map():
		worker_goal = mini(worker_goal, 4)
	# While the amphibious task force is pending, keep enough gatherers alive
	# to fund Dock/transport/Barracks instead of freezing at a single worker
	# (one lost gatherer used to deadlock the whole naval chain).
	if task_force_pending:
		worker_goal = mini(worker_goal, 4)
	var queued_workers: int = 0
	for queued_id: StringName in _ai._world.get_production_queue(town_center.entity_id):
		if queued_id == &"unit.worker":
			queued_workers += 1
	if workers_count + queued_workers >= worker_goal:
		return
	if _queue_length(town_center) >= _ai.MAX_QUEUE_PER_BUILDING:
		return
	var worker_definition: UnitDefinition = _ai._world.get_unit_definition(&"unit.worker")
	if worker_definition == null:
		return
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var worker_cost: Dictionary = _ai._unit_cost(&"unit.worker")
	if not _ai._can_afford_cost(worker_cost, resources):
		return
	var pending_cost: Dictionary = _pending_required_or_gate_cost()
	if not pending_cost.is_empty() and not AiProgressionRules.cost_preserves_pending_building(
		worker_cost, resources, pending_cost
	):
		# A pending task force still needs a working economy; allow replacing
		# lost gatherers up to the 4-worker cap even while banking a structure.
		if not (task_force_pending and workers_count < 4):
			return
	var population: Dictionary = _ai._world.get_population(_ai._player_id)
	var queued_pop: int = _total_queued_population()
	if int(population["used"]) + queued_pop + worker_definition.population_cost > int(population["cap"]):
		return
	var key: String = "train_worker"
	if _ai._action_memory.is_blocked(key, _ai._elapsed):
		return
	var result: Dictionary = _ai._world.request_train(_ai._player_id, town_center.entity_id, &"unit.worker")
	if bool(result.get("ok", false)):
		_ai._action_memory.record_success(key)
	else:
		_ai._action_memory.record_failure(key, _ai._elapsed, String(result.get("reason", "")))


## Cost of the next pending building that is still unaffordable (empty when
## none is pending). Used to protect core building banks from other spending.
func _pending_required_or_gate_cost() -> Dictionary:
	var cost: Dictionary = {}
	if _ai._is_saving_for_required_building() or _ai._is_post_outpost():
		var pending_id: StringName = _ai._pending_building_id()
		if pending_id != &"" and not _ai._can_afford_building(pending_id):
			var definition: BuildingDefinition = _ai._world.get_building_definition(pending_id)
			if definition != null:
				cost = definition.get_cost().duplicate()
	# A landed settler party waiting for its overseas depot gets the same
	# protection as a core building so the camp wood is never spent elsewhere.
	var depot_cost: Dictionary = _ai._colony_planner.pending_depot_cost()
	for raw_kind: Variant in depot_cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		cost[kind] = maxi(int(cost.get(kind, 0)), int(depot_cost[raw_kind]))
	var forward_cost: Dictionary = _ai._forward_base_planner.pending_camp_cost()
	for raw_kind: Variant in forward_cost.keys():
		var forward_kind: StringName = StringName(String(raw_kind))
		cost[forward_kind] = maxi(
			int(cost.get(forward_kind, 0)), int(forward_cost[raw_kind])
		)
	return cost


func _total_queued_population() -> int:
	var total: int = 0
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or not building.is_constructed():
			continue
		for entry: Dictionary in _ai._world.get_production_queue_entries(building.entity_id):
			var unit_id: StringName = StringName(entry.get("unit_id", &""))
			var definition: UnitDefinition = _ai._world.get_unit_definition(unit_id)
			if definition != null:
				total += definition.population_cost
	return total


func _total_queued_military_count() -> int:
	var total: int = 0
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or not building.is_constructed():
			continue
		for entry: Dictionary in _ai._world.get_production_queue_entries(building.entity_id):
			var unit_id: StringName = StringName(entry.get("unit_id", &""))
			if unit_id == _ai.PRIEST_UNIT_ID:
				continue
			var definition: UnitDefinition = _ai._world.get_unit_definition(unit_id)
			if definition != null and not definition.is_worker() and not definition.is_naval():
				total += 1
	return total


func _has_affordable_candidate(definition: BuildingDefinition, resources: Dictionary) -> bool:
	if definition == null:
		return false
	for unit_id: StringName in definition.trains:
		if unit_id == _ai.PRIEST_UNIT_ID:
			continue
		if _ai._can_afford_cost(_ai._unit_cost(unit_id), resources):
			return true
	return false


func _queued_population_and_military() -> Vector2i:
	var pop: int = 0
	var military: int = 0
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or not building.is_constructed():
			continue
		for entry: Dictionary in _ai._world.get_production_queue_entries(building.entity_id):
			var unit_id: StringName = StringName(entry.get("unit_id", &""))
			var definition: UnitDefinition = _ai._world.get_unit_definition(unit_id)
			if definition == null:
				continue
			pop += definition.population_cost
			if unit_id != _ai.PRIEST_UNIT_ID and not definition.is_worker() and not definition.is_naval():
				military += 1
	return Vector2i(pop, military)


func _try_train_units() -> void:
	var fighters: int = _count_fighters()
	var age_order: int = _ai._own_age_order()
	var aggression: float = _ai._profile.aggression if _ai._profile != null else 0.5
	var economy: float = _ai._profile.economy if _ai._profile != null else 0.5
	var advancing_age: bool = _ai._world.is_advancing_age(_ai._player_id)
	var saving: bool = (
		_ai._is_saving_for_age() or _ai._is_saving_for_required_building()
	) and not advancing_age
	var goal: int = AiProgressionRules.army_goal(age_order, _ai._elapsed, aggression, economy)
	var save_floor: int = AiProgressionRules.save_army_floor(age_order, _ai._elapsed, aggression)
	# Naval maps keep only the starting Outpost guard while banking Feudal:
	# extra militia food/gold spending (and retraining losses) delays the
	# Feudal -> Dock -> transport task-force chain past the 7-minute target.
	if age_order < 2 and _ai._colony_planner.is_naval_priority_map():
		save_floor = mini(save_floor, 1)
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var total_resources: int = 0
	for kind: StringName in _ai.RESOURCE_KIND_ORDER:
		total_resources += maxi(int(resources.get(kind, 0)), 0)
	var task_force_short: bool = (
		_ai._colony_planner.is_island_map()
		and _ai._naval_crossing.is_task_force_pending()
		and fighters < AiNavalPriorityRules.TASK_FORCE_FIGHTERS
	)
	var late_push: bool = _ai._is_late_match_escalation()
	# Age-Up Reserve Lock (5:30+ Feudal): once >=85% of the Castle cost is
	# banked and home is not under heavy attack, pause normal soldiers so the
	# final 15% cannot be eaten by an endless production loop. The mandatory
	# amphibious task force's 4-soldier quota takes priority until filled.
	if not advancing_age and not task_force_short and not late_push:
		var next_age_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
		var next_age_cost: Dictionary = (
			_ai._world.get_age_advance_cost(_ai._player_id)
			if next_age_definition != null else {}
		)
		if AiProgressionRules.should_lock_age_reserve(
			age_order, _ai._elapsed, resources, next_age_cost, _ai._home_defending
		):
			_try_train_priest()
			return
	if task_force_short:
		saving = false
		goal = maxi(goal, AiNavalPriorityRules.TASK_FORCE_FIGHTERS)
	# Count queued land fighters/population in one building pass so multiple
	# buildings cannot overfill the queue past the save floor/age bank.
	var queued_counts: Vector2i = _queued_population_and_military()
	var effective_fighters: int = fighters + queued_counts.y
	var task_force_pending: bool = (
		_ai._colony_planner.is_island_map()
		and _ai._naval_crossing.is_task_force_pending()
	)
	if task_force_pending:
		if effective_fighters >= AiNavalPriorityRules.TASK_FORCE_FIGHTERS:
			_try_train_priest()
			return
		saving = false
		goal = AiNavalPriorityRules.TASK_FORCE_FIGHTERS
		save_floor = 0
	if _ai._is_castle_bank_sprint() and not task_force_pending and not late_push:
		saving = true
		save_floor = mini(save_floor, AiProgressionRules.CASTLE_BANK_GUARD_FLOOR)
		goal = maxi(goal, save_floor)
	if late_push:
		saving = false
		save_floor = 0
	if not AiProgressionRules.should_train_army(
		effective_fighters, goal, save_floor, saving, total_resources,
		false if task_force_pending else _ai._assault_engaged
	):
		_try_train_priest()
		return
	# The mandatory amphibious task force must not be starved by a pending
	# Castle-age structure bank (Blacksmith etc.); construction is already
	# frozen, so clear the reserve while task-force soldiers are missing.
	var pending_cost: Dictionary = (
		{} if task_force_pending else _pending_required_or_gate_cost()
	)
	var transport_reserve: Dictionary = _task_force_transport_reserve(
		task_force_pending, resources
	)
	var population: Dictionary = _ai._world.get_population(_ai._player_id)
	var used_pop: int = int(population["used"])
	var cap_pop: int = int(population["cap"])
	var queued_pop: int = queued_counts.x
	_ai._refresh_army_composition()
	var preference_cycle: Array[StringName] = _ai._training_preference_cycle()
	var unlocked_cache: Dictionary = {}
	var ordered_candidate_cache: Dictionary = {}
	var unit_def_cache: Dictionary = {}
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
		# Skip expensive counter-ranking when no trainable soldier is affordable
		# (late-game food-starved AIs used to rank every producer every decision).
		if not _has_affordable_candidate(building.definition, resources):
			continue
		var ordered_candidates: Array[StringName] = []
		var def_id: StringName = building.definition.building_id
		if ordered_candidate_cache.has(def_id):
			ordered_candidates = (ordered_candidate_cache[def_id] as Array[StringName]).duplicate()
		else:
			var candidates: Array[StringName] = []
			for unit_id: StringName in building.definition.trains:
				if unit_id == _ai.PRIEST_UNIT_ID:
					continue
				var unlocked: Variant = unlocked_cache.get(unit_id)
				if unlocked == null:
					unlocked = _ai._world.is_unit_unlocked(_ai._player_id, unit_id)
					unlocked_cache[unit_id] = unlocked
				if not bool(unlocked):
					continue
				# Siege weapons cannot board transports: on crossing maps they would
				# garrison the home island forever and drain the invasion budget.
				if _ai._naval_crossing_needed:
					var siege_def: UnitDefinition = _ai._world.get_unit_definition(unit_id)
					if siege_def != null and TransportRules.is_siege_weapon(siege_def):
						continue
				candidates.append(unit_id)
			if candidates.is_empty():
				continue
			var base_start: int = _ai._tier_added_start_index(building.definition, candidates) % candidates.size()
			var threat_vector: Dictionary = _ai._threat_vector_ratios
			var dominant_threat: bool = CounterProduction.threat_vector_dominant(threat_vector, 0.5)
			if dominant_threat:
				# Enemy roster is dominated (>50%) by one class: rank every
				# trainable unit with Base_Weight * (1 + 1.5 * Counter_Match_Ratio)
				# and always train the top affordable counter instead of rotating.
				var ranked_all: Array[Dictionary] = CounterProduction.rank_counters(
					_ai._observed_enemy_entries, candidates, _ai._profile,
					{
						"has_water": _ai._has_meaningful_naval_water(),
						"threat_vector": threat_vector,
					}
				)
				for entry: Dictionary in ranked_all:
					var ranked_all_id: StringName = entry.get("unit_id", &"") as StringName
					if candidates.has(ranked_all_id) and not ordered_candidates.has(ranked_all_id):
						ordered_candidates.append(ranked_all_id)
				for candidate_left: StringName in candidates:
					if not ordered_candidates.has(candidate_left):
						ordered_candidates.append(candidate_left)
			else:
				# Stable ordered list: seeded combined-arms cycle members first, then
				# remaining trainable units (counter-ranked when enemy intel exists).
				for cycle_id: StringName in preference_cycle:
					if candidates.has(cycle_id) and not ordered_candidates.has(cycle_id):
						ordered_candidates.append(cycle_id)
				var remaining: Array[StringName] = []
				for offset: int in range(candidates.size()):
					var candidate_id: StringName = candidates[(base_start + offset) % candidates.size()]
					if not ordered_candidates.has(candidate_id) and not remaining.has(candidate_id):
						remaining.append(candidate_id)
				if not _ai._observed_enemy_entries.is_empty() and _ai._profile != null and not remaining.is_empty():
					var ranked: Array[Dictionary] = CounterProduction.rank_counters(
						_ai._observed_enemy_entries, remaining, _ai._profile,
						{
							"has_water": _ai._has_meaningful_naval_water(),
							"threat_vector": threat_vector,
						}
					)
					var counter_order: Array[StringName] = []
					for entry: Dictionary in ranked:
						var ranked_id: StringName = entry.get("unit_id", &"") as StringName
						if remaining.has(ranked_id) and not counter_order.has(ranked_id):
							counter_order.append(ranked_id)
					for remaining_id: StringName in remaining:
						if not counter_order.has(remaining_id):
							counter_order.append(remaining_id)
					remaining = counter_order
				ordered_candidates.append_array(remaining)
			if ordered_candidates.is_empty():
				continue
			ordered_candidate_cache[def_id] = ordered_candidates.duplicate()
		var rotation_state: Dictionary = _ai._building_train_rotations.get(building.entity_id, {}) as Dictionary
		# Combat-only late-game siege escalation: after 12:00 siege production
		# weight is 1.8x via a smooth deterministic weighted cycle.
		var siege_weight: float = AiProgressionRules.siege_weight_multiplier(_ai._elapsed, true)
		var weighted_mode: bool = siege_weight > 1.0001
		var production_cycle: Array[StringName] = ordered_candidates
		if weighted_mode:
			var candidate_weights: Dictionary = {}
			for candidate_id: StringName in ordered_candidates:
				var weight_def: UnitDefinition = unit_def_cache.get(candidate_id) as UnitDefinition
				if weight_def == null:
					weight_def = _ai._world.get_unit_definition(candidate_id)
					if weight_def != null:
						unit_def_cache[candidate_id] = weight_def
				var is_siege: bool = weight_def != null and weight_def.role == &"siege"
				candidate_weights[candidate_id] = siege_weight if is_siege else 1.0
			production_cycle = AiProgressionRules.weighted_production_cycle(
				ordered_candidates, candidate_weights
			)
		# Resume after the last trained unit so every composition member (and
		# fallback candidate) cycles in turn instead of re-queuing one top pick.
		var start: int = 0
		var dominant_threat_building: bool = CounterProduction.threat_vector_dominant(
			_ai._threat_vector_ratios, 0.5
		)
		if (
			not rotation_state.is_empty()
			and StringName(rotation_state.get("definition_id", &"")) == building.definition.building_id
		):
			if weighted_mode:
				if bool(rotation_state.get("weighted", false)):
					start = int(rotation_state.get("index", 0)) % production_cycle.size()
			elif not dominant_threat_building and not bool(rotation_state.get("weighted", false)):
				var last_id: StringName = StringName(rotation_state.get("last_unit_id", &""))
				var last_index: int = production_cycle.find(last_id)
				if last_index >= 0:
					start = (last_index + 1) % production_cycle.size()
				else:
					start = int(rotation_state.get("index", 0)) % production_cycle.size()
		var rotated_candidates: Array[StringName] = []
		for offset: int in range(production_cycle.size()):
			rotated_candidates.append(
				production_cycle[(start + offset) % production_cycle.size()]
			)
		for slot_offset: int in range(rotated_candidates.size()):
			var candidate_id: StringName = rotated_candidates[slot_offset]
			var key: String = "train:%s:%s" % [String(building.definition.building_id), String(candidate_id)]
			if _ai._action_memory.is_blocked(key, _ai._elapsed):
				continue
			var candidate_def: UnitDefinition = unit_def_cache.get(candidate_id) as UnitDefinition
			if candidate_def == null:
				candidate_def = _ai._world.get_unit_definition(candidate_id)
				if candidate_def != null:
					unit_def_cache[candidate_id] = candidate_def
			var candidate_cost: Dictionary = _ai._unit_cost(candidate_id)
			if candidate_def == null or not _ai._can_afford_cost(candidate_cost, resources):
				continue
			if not pending_cost.is_empty() and not AiProgressionRules.cost_preserves_pending_building(
				candidate_cost, resources, pending_cost
			):
				continue
			if not transport_reserve.is_empty() and not _spend_preserves_transport_reserve(
				candidate_cost, resources, transport_reserve
			):
				continue
			if used_pop + queued_pop + candidate_def.population_cost > cap_pop:
				# Pop capped: stop probing other buildings/units and let
				# construction add a House instead of spamming failures.
				_try_train_priest()
				return
			var result: Dictionary = _ai._world.request_train(_ai._player_id, building.entity_id, candidate_id)
			if bool(result.get("ok", false)):
				_ai._action_memory.record_success(key)
				_ai._train_rotation += 1
				var next_index: int = (start + slot_offset + 1) % maxi(production_cycle.size(), 1)
				if not weighted_mode and dominant_threat_building:
					next_index = (ordered_candidates.find(candidate_id) + 1) % maxi(ordered_candidates.size(), 1)
				_ai._building_train_rotations[building.entity_id] = {
					"definition_id": building.definition.building_id,
					"last_unit_id": candidate_id,
					"index": next_index,
					"weighted": weighted_mode,
				}
				used_pop += candidate_def.population_cost
				resources = _ai._world.get_player_resources(_ai._player_id)
				break
			_ai._action_memory.record_failure(key, _ai._elapsed, String(result.get("reason", "")))
	_try_train_priest()


## Wood/gold still reserved for the missing task-force transport once the Dock
## stands. Prevents extra soldiers from spending the transport's gold/wood so
## the crossing ship queues immediately instead of waiting on another unit.
func _task_force_transport_reserve(
	task_force_pending: bool, resources: Dictionary
) -> Dictionary:
	if not task_force_pending:
		return {}
	if _ai._naval_crossing.has_transport_or_queued():
		return {}
	if _ai._constructed_dock_or_shipyard() == null:
		return {}
	var cost: Dictionary = _ai._unit_cost(_ai.TRANSPORT_SHIP_ID)
	var reserve: Dictionary = {}
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		if kind != &"wood" and kind != &"gold":
			continue
		var needed: int = maxi(int(cost[raw_kind]), 0)
		if needed <= 0:
			continue
		var stock: int = int(resources.get(kind, 0))
		# Only protect the reserve once we can see it: if the stock is below
		# the requirement, training a wood/gold-free unit must still proceed.
		if stock >= needed:
			reserve[kind] = needed
	return reserve


func _spend_preserves_transport_reserve(
	candidate_cost: Dictionary, resources: Dictionary, reserve: Dictionary
) -> bool:
	for raw_kind: Variant in reserve.keys():
		var kind: StringName = StringName(String(raw_kind))
		var spent: int = maxi(int(candidate_cost.get(kind, 0)), 0)
		if spent <= 0:
			continue
		var needed: int = int(reserve[raw_kind])
		if int(resources.get(kind, 0)) - spent < needed:
			return false
	return true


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
			priest.position, target.position, definition.conversion_range
		):
			continue
		var distance: float = _ai._planar_distance(priest.position, target.position)
		if distance < best_distance - 0.0001:
			best_distance = distance
			best_id = target.entity_id
	return best_id


func _try_train_ships() -> void:
	if not _ai._has_meaningful_naval_water():
		return
	var dock: BuildingEntity = _constructed_dock_or_shipyard()
	if dock == null or dock.definition == null:
		return
	if _queue_length(dock) >= _ai.MAX_QUEUE_PER_BUILDING:
		return
	# Fishing boats, cogs and warships wait while a core building or colony
	# depot is being banked so ship wood can never starve it forever.
	var protected_cost: Dictionary = _pending_required_or_gate_cost()
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var queued: Array[StringName] = _ai._world.get_production_queue(dock.entity_id)
	# Crossing maps train a transport first (profile max_ships=0 still gets one).
	if _ai._ensure_crossing_transport():
		return
	# While the mandatory task force still lacks its transport/landing, never
	# queue optional fishing boats/cogs/warships ahead of army funding.
	if _ai._naval_crossing.is_task_force_pending():
		return
	if _count_fishing_boats() == 0 and not queued.has(&"unit.fishing_boat"):
		var boat_def: UnitDefinition = _ai._world.get_unit_definition(&"unit.fishing_boat")
		if boat_def == null or (_ai._can_afford_cost(boat_def.get_cost(), resources) and (
			protected_cost.is_empty() or AiProgressionRules.cost_preserves_pending_building(
				boat_def.get_cost(), resources, protected_cost
			)
		)):
			var boat_result: Dictionary = _ai._world.request_train(_ai._player_id, dock.entity_id, &"unit.fishing_boat")
			if bool(boat_result.get("ok", false)):
				return
	# Merchant Cog: armed trade income after the first fishing boat, capped at two,
	# never queued twice; while a cog is pending the AI saves for it before warships.
	var cog_def: UnitDefinition = _pending_merchant_cog_definition()
	if cog_def != null:
		if not protected_cost.is_empty() and not AiProgressionRules.cost_preserves_pending_building(
			cog_def.get_cost(), resources, protected_cost
		):
			return
		if _ai._can_afford_cost(cog_def.get_cost(), resources):
			var cog_result: Dictionary = _ai._world.request_train(_ai._player_id, dock.entity_id, _ai.MERCHANT_COG_ID)
			if bool(cog_result.get("ok", false)):
				return
		return
	# Merchant cogs are trade vessels and do not consume the warship fleet cap.
	# Transports have their own goal, so a crossing fleet still gets escorts.
	var fleet_cap: int = _ai._profile.max_ships if _ai._profile != null else _ai.MAX_SHIPS
	if _ai._naval_crossing_needed:
		fleet_cap = maxi(fleet_cap, 2)
	if _count_ships() - _count_merchant_cogs() - _ai._count_transport_ships() >= fleet_cap:
		return
	if _ai._count_transport_ships() == 0 and _ai._naval_crossing_needed:
		return
	var candidates: Array[StringName] = []
	for unit_id: StringName in _ai.WARSHIP_IDS:
		if not dock.definition.trains.has(unit_id) or not _ai._world.is_unit_unlocked(_ai._player_id, unit_id):
			continue
		var ship_def: UnitDefinition = _ai._world.get_unit_definition(unit_id)
		if ship_def != null and _ai._can_afford_cost(ship_def.get_cost(), resources) and (
			protected_cost.is_empty() or AiProgressionRules.cost_preserves_pending_building(
				ship_def.get_cost(), resources, protected_cost
			)
		):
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
	return (
		_ai._query_cache._own_ship_units().size()
		+ _ai._query_cache._own_boat_units().size()
	)


func _count_fishing_boats() -> int:
	return _ai._query_cache._own_boat_units().size()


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
	if not _ai._has_meaningful_naval_water():
		return null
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
	if not _ai._has_meaningful_naval_water():
		return false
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
		if _ai._forward_base_planner.is_locked_worker(worker.entity_id):
			continue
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
		if (
			unit.is_alive() and not unit.is_worker() and not unit.is_naval()
			and not _ai._is_hero_unit(unit)
		):
			count += 1
	return count
