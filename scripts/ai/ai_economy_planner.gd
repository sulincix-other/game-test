class_name AiEconomyPlanner
extends RefCounted
## Worker gathering/tending/specialization planning extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")
const STUCK_DETECT_SECONDS: float = 6.0
const STUCK_MOVE_EPSILON: float = 0.25
const NODE_BLOCK_SECONDS: float = 45.0
const BOAR_DANGER_RADIUS: float = 8.0

var _ai: SkirmishAiController = null
var _selection: AiResourceSelection = null
var _boar_positions_time: float = -1.0
var _boar_positions_cache: Array[Vector3] = []
## Spatial hash of live boars for allocation-free danger queries.
var _boar_grid: AiSpatialGrid = AiSpatialGrid.new()


func _init(ai: SkirmishAiController) -> void:
	_ai = ai
	_selection = AiResourceSelection.new(ai)


func _assign_worker_specializations() -> void:
	var workers: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if worker == null or not worker.is_alive():
			continue
		if _ai._forward_base_planner.is_locked_worker(worker.entity_id):
			continue
		workers.append(worker)
	if workers.size() < _ai.MIN_WORKERS_FOR_SPECIALIZATION:
		return
	var miner_count: int = 0
	var farmer_count: int = 0
	var builder_count: int = 0
	var unspecialized: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in workers:
		match worker.get_specialization():
			_ai.SPECIALIZATION_MINER:
				miner_count += 1
			_ai.SPECIALIZATION_FARMER:
				farmer_count += 1
			_ai.SPECIALIZATION_BUILDER:
				builder_count += 1
			_:
				unspecialized.append(worker)
	for worker: SkirmishUnitEntity in unspecialized:
		var spec_id: StringName = _next_specialization_id(miner_count, farmer_count, builder_count)
		if _should_defer_specialization_fee(spec_id):
			continue
		var spec_def: WorkerSpecializationDefinition = _ai._world.get_worker_specialization_definition(spec_id)
		if spec_def != null and not _ai._can_afford_cost(spec_def.get_cost(), _ai._world.get_player_resources(_ai._player_id)):
			continue
		var result: Dictionary = _ai._world.request_specialize_worker(_ai._player_id, worker.entity_id, spec_id)
		if not bool(result.get("ok", false)):
			continue
		# Only advance the Farmer/Miner rotation after a successful assignment;
		# unaffordable/deferred attempts must not skip the next role.
		if (
			(spec_id == _ai.SPECIALIZATION_FARMER or spec_id == _ai.SPECIALIZATION_MINER)
			and miner_count > 0 and farmer_count > 0
			and (builder_count > 0 or farmer_count >= 2)
		):
			_ai._specialize_alternation += 1
		match spec_id:
			_ai.SPECIALIZATION_MINER:
				miner_count += 1
			_ai.SPECIALIZATION_FARMER:
				farmer_count += 1
			_ai.SPECIALIZATION_BUILDER:
				builder_count += 1


func _should_defer_specialization_fee(spec_id: StringName) -> bool:
	var spec_def: WorkerSpecializationDefinition = _ai._world.get_worker_specialization_definition(spec_id)
	if spec_def == null or not spec_def.has_cost():
		return false
	var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	if next_definition == null:
		return false
	var fee: Dictionary = spec_def.get_cost()
	var age_cost: Dictionary = next_definition.get_advance_cost()
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	for raw_kind: Variant in fee.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = maxi(int(age_cost.get(kind, 0)), 0)
		if needed <= 0:
			continue
		var stock: int = int(resources.get(kind, 0))
		# While banking the next age, a fee that consumes an age-cost resource
		# must leave the full age requirement untouched instead of draining a
		# still-incomplete bank.
		if _ai._is_saving_for_age() and not _ai._world.is_advancing_age(_ai._player_id):
			if stock - maxi(int(fee[raw_kind]), 0) < needed:
				return true
		elif stock >= needed and stock - maxi(int(fee[raw_kind]), 0) < needed:
			return true
	return false


func _next_specialization_id(miner_count: int, farmer_count: int, builder_count: int) -> StringName:
	if miner_count == 0:
		return _ai.SPECIALIZATION_MINER
	if farmer_count == 0:
		return _ai.SPECIALIZATION_FARMER
	# Only the opening third Worker claims the Builder role; if a Builder was
	# later consumed by drill, replacements follow the Farmer/Miner rotation
	# instead of spending another fee to recreate Builder.
	if builder_count == 0 and farmer_count < 2:
		return _ai.SPECIALIZATION_BUILDER
	# Keep the AI's Market/Bazaar/Caravanserai gold active: once a trade hub is
	# complete and no living Merchant Cog supplies a trade network yet, the next
	# extra Worker becomes a Trader (+10% passive gold when the network is active).
	if _count_own_trade_hubs() > 0 and _count_own_traders() == 0 and _ai._count_merchant_cogs() == 0:
		return _ai.TRADER_SPECIALIZATION_ID
	# Early game keeps a single Miner and specializes the rest as Farmers
	# (wood + food +1.6x, fast sheep/berry/farm growth); a second Miner joins
	# only from Castle when stone/gold demand rises.
	if _ai._own_age_order() >= 3 and miner_count < 2:
		return _ai.SPECIALIZATION_MINER
	if _ai._own_age_order() < 3:
		return _ai.SPECIALIZATION_FARMER
	return (
		_ai.SPECIALIZATION_FARMER if _ai._specialize_alternation % 2 == 0 else _ai.SPECIALIZATION_MINER
	)


func _assign_idle_boats() -> void:
	var boats: Array[SkirmishUnitEntity] = _ai._query_cache._own_boat_units()
	if boats.is_empty():
		return
	var fish_nodes: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in _ai._resource_nodes():
		if node.is_alive() and not node.is_carried() and node.get_remaining() > 0 and node.is_naval_kind():
			fish_nodes.append(node)
	if fish_nodes.is_empty():
		return
	for unit: SkirmishUnitEntity in boats:
		if not unit.is_alive() or not unit.is_worker() or not unit.is_naval():
			continue
		var task: StringName = unit.get_worker_task()
		if task == SkirmishUnitEntity.TASK_GATHER or task == SkirmishUnitEntity.TASK_DELIVER:
			var current: ResourceNodeEntity = _ai._world.get_resource_node_by_id(unit.get_task_target_id())
			if current != null and current.is_alive() and current.get_remaining() > 0 and current.is_naval_kind():
				continue
		var best: ResourceNodeEntity = null
		var best_distance: float = INF
		var boat_point := Vector2(unit.position.x, unit.position.z)
		for node: ResourceNodeEntity in fish_nodes:
			var distance: float = _ai._planar_distance(node.position, unit.position)
			if distance >= best_distance:
				continue
			var fish_point := Vector2(node.position.x, node.position.z)
			if not _ai._world.can_naval_reach(boat_point, fish_point):
				continue
			best_distance = distance
			best = node
		if best == null:
			continue
		var ids: Array[int] = [unit.entity_id]
		_ai._world.request_gather(_ai._player_id, ids, best.entity_id)


func _assign_idle_workers() -> void:
	_boar_positions_time = -1.0
	_boar_positions_cache.clear()
	_boar_grid.clear()
	var workers: Array[SkirmishUnitEntity] = []
	for candidate: SkirmishUnitEntity in _ai._own_workers():
		if candidate == null or not candidate.is_alive():
			continue
		if _ai._forward_base_planner.is_locked_worker(candidate.entity_id):
			continue
		workers.append(candidate)
	if workers.is_empty():
		return
	var nodes: Array[ResourceNodeEntity] = _ai._resource_nodes()
	if nodes.is_empty():
		return
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	var desired: Dictionary = _desired_worker_distribution(workers.size())
	t = prof.lap(&"workers.dist", t) if prof != null else t
	var assigned: Dictionary = {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}
	var occupied: Dictionary = _gather_node_occupancy(workers, 0)
	var boar_positions: Array[Vector3] = _live_boar_positions(nodes)
	t = prof.lap(&"workers.boars", t) if prof != null else t
	var idle_workers: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in workers:
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_GATHER or task == SkirmishUnitEntity.TASK_DELIVER:
			if _worker_is_stuck_en_route(worker, task, nodes):
				# Node blacklisted for this worker; fall through to reassign.
				idle_workers.append(worker)
				continue
			var node: ResourceNodeEntity = _ai._world.get_resource_node_by_id(worker.get_task_target_id())
			if (
				node != null and node.is_alive() and node.get_remaining() > 0
				and not node.is_naval_kind() and not _is_hostile_owned_live_sheep(node)
			):
				var gathered: StringName = _gather_category(node)
				var spec_def: WorkerSpecializationDefinition = worker.get_specialization_definition()
				if (
					spec_def != null and not spec_def.bonus_resources.is_empty()
					and not _specialty_supports_kind(spec_def, gathered)
				):
					# Only pull an off-role specialist back to its supported
					# specialty when that slot has a real deficit and the current
					# category has spare workers; otherwise keep it productive
					# (prevents the Miner stone<->food ping-pong loop).
					var fallback_kind: StringName = _pick_specialty_kind(spec_def, assigned, desired, nodes)
					var specialty_behind: bool = (
						fallback_kind != &""
						and int(desired.get(fallback_kind, 0)) > int(assigned.get(fallback_kind, 0))
						and int(assigned.get(gathered, 0)) >= int(desired.get(gathered, 0))
					)
					if specialty_behind:
						var move_ids: Array[int] = [worker.entity_id]
						var target_node: ResourceNodeEntity = _pick_safe_node_of_kind(
							nodes, fallback_kind, worker.position, occupied,
							boar_positions, worker.entity_id
						)
						if target_node != null and _request_gather_with_memory(worker, target_node):
							occupied[target_node.entity_id] = int(occupied.get(target_node.entity_id, 0)) + 1
							assigned[fallback_kind] = int(assigned.get(fallback_kind, 0)) + 1
							continue
					assigned[gathered] = int(assigned.get(gathered, 0)) + 1
					continue
				assigned[gathered] = int(assigned.get(gathered, 0)) + 1
				continue
			if _is_tended_field_target(worker.get_task_target_id()):
				continue
			idle_workers.append(worker)
		elif task == SkirmishUnitEntity.TASK_IDLE or task == SkirmishUnitEntity.TASK_MOVE:
			idle_workers.append(worker)
	t = prof.lap(&"workers.scan", t) if prof != null else t
	var field_slots: Dictionary = {}
	var field_slots_loaded: bool = false
	var config: AiRuntimeConfig = _ai.get_runtime_config() if _ai.has_method("get_runtime_config") else null
	var balance_efficiency: float = AiDifficultyRules.worker_balance_efficiency(_ai._profile, config)
	var idle_budget: int = maxi(
		1, int(ceil(float(idle_workers.size()) * clampf(balance_efficiency, 0.0, 1.0)))
	)
	var idle_assigned: int = 0
	for worker: SkirmishUnitEntity in idle_workers:
		if idle_assigned >= idle_budget:
			break
		idle_assigned += 1
		var kind: StringName = _pick_needed_kind(worker, assigned, desired, nodes)
		if kind != &"":
			var node: ResourceNodeEntity = _pick_safe_node_of_kind(
				nodes, kind, worker.position, occupied, boar_positions, worker.entity_id
			)
			if node != null and _request_gather_with_memory(worker, node):
				occupied[node.entity_id] = int(occupied.get(node.entity_id, 0)) + 1
				assigned[kind] = int(assigned.get(kind, 0)) + 1
				continue
		# Field tending only takes workers with no unmet gathering slot so the
		# farm/Field loop cannot starve wood or gold income.
		if not field_slots_loaded:
			field_slots = _ready_field_slots()
			field_slots_loaded = true
		_assign_worker_to_field(worker, field_slots)
	t = prof.lap(&"workers.idleloop", t) if prof != null else t
	for kind: StringName in _ai.RESOURCE_KIND_ORDER:
		var deficit: int = int(desired.get(kind, 0)) - int(assigned.get(kind, 0))
		if deficit > 0 and _has_node_of_kind(nodes, kind):
			_rebalance_gatherer(kind, assigned, desired, nodes, occupied, boar_positions)
	if prof != null:
		prof.lap(&"workers.rebalance", t)


func _ai_wants_field_now() -> bool:
	if _first_uncovered_income_farm() != null:
		return _ai._can_afford_building(_ai.FIELD_BUILDING_ID)
	if not _ai._is_post_outpost():
		return false
	if _ai._world.get_researched_technologies(_ai._player_id).is_empty():
		return false
	var field_goal: int = _ai.AI_FIELDS_PER_FARM_GOAL * maxi(_count_own_income_farms(), 1)
	if _ai._count_own_buildings(_ai.FIELD_BUILDING_ID) >= field_goal:
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	return int(resources.get("wood", 0)) >= 110


func _count_own_trade_hubs() -> int:
	var count: int = 0
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or not building.is_constructed() or building.definition == null:
			continue
		if _ai.TRADE_HUB_BUILDING_IDS.has(building.definition.building_id):
			count += 1
	return count


func _count_own_traders() -> int:
	var count: int = 0
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if worker.is_alive() and worker.get_specialization() == _ai.TRADER_SPECIALIZATION_ID:
			count += 1
	return count


func _count_own_income_farms() -> int:
	return _ai._count_own_buildings(_ai.FARM_BUILDING_ID) + _ai._count_own_buildings(&"building.mill")


func _own_field_snapshots() -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or building.definition == null:
			continue
		if not building.definition.is_field() or not building.is_alive() or not building.is_constructed():
			continue
		fields.append({
			"owner_id": _ai._player_id,
			"position": Vector2(building.position.x, building.position.z),
			"constructed": true, "alive": true, "definition": building.definition,
		})
	return fields


func _first_uncovered_income_farm() -> BuildingEntity:
	for building: BuildingEntity in _ai._own_buildings():
		if (
			building == null or not building.is_alive() or not building.is_constructed()
			or building.definition == null or not building.definition.requires_field_aura()
		):
			continue
		if _ai._world.get_farm_field_count(building) <= 0:
			return building
	return null


func _count_own_fields_in_income_auras() -> int:
	var fields: Array[Dictionary] = _own_field_snapshots()
	var count: int = 0
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or not building.is_constructed() or building.definition == null:
			continue
		if not building.definition.requires_field_aura():
			continue
		count += PassiveIncomeRules.count_aura_fields(
			_ai._player_id, Vector2(building.position.x, building.position.z),
			building.definition.income_field_aura_radius, fields
		)
	return count


func _is_tended_field_target(target_id: int) -> bool:
	var building: BuildingEntity = _ai._world.get_building_by_id(target_id)
	return (
		building != null and building.is_alive() and building.is_constructed()
		and building.is_field() and building.owner_player_id == _ai._player_id
	)


func _ready_field_slots() -> Dictionary:
	var slots: Dictionary = {}
	for building: BuildingEntity in _ai._own_buildings():
		if (
			building == null or not building.is_alive() or not building.is_constructed()
			or not building.is_field() or building.owner_player_id != _ai._player_id
		):
			continue
		var state: FieldState = building.get_field_state()
		if state == null or not state.is_ready() or state.get_remaining() <= 0:
			continue
		slots[building.entity_id] = _ai.MAX_FIELD_TENDING_WORKERS
	for worker: SkirmishUnitEntity in _ai._own_workers():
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
		if _ai._world.request_work_field(_ai._player_id, ids, field_id):
			field_slots[field_id] = int(field_slots[field_id]) - 1
			return true
	return false


func _rebalance_gatherer(
	kind: StringName, assigned: Dictionary, desired: Dictionary, nodes: Array[ResourceNodeEntity],
	occupied: Dictionary = {}, boar_positions: Array[Vector3] = []
) -> bool:
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if _ai._forward_base_planner.is_locked_worker(worker.entity_id):
			continue
		var task: StringName = worker.get_worker_task()
		if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
			continue
		var node: ResourceNodeEntity = _ai._world.get_resource_node_by_id(worker.get_task_target_id())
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
			and not _task_force_active()
			and not _naval_opening_active()
		):
			continue
		var target_node: ResourceNodeEntity = _pick_safe_node_of_kind(
			nodes, kind, worker.position, occupied, boar_positions, worker.entity_id
		)
		if target_node == null:
			continue
		if _request_gather_with_memory(worker, target_node):
			occupied[target_node.entity_id] = int(occupied.get(target_node.entity_id, 0)) + 1
			assigned[current_kind] = int(assigned.get(current_kind, 0)) - 1
			assigned[kind] = int(assigned.get(kind, 0)) + 1
			return true
	return false


func _gather_node_occupancy(
	workers: Array[SkirmishUnitEntity], exclude_worker_id: int
) -> Dictionary:
	var occupied: Dictionary = {}
	for worker: SkirmishUnitEntity in workers:
		if worker == null or worker.entity_id == exclude_worker_id:
			continue
		var task: StringName = worker.get_worker_task()
		if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
			continue
		var target_id: int = worker.get_task_target_id()
		if target_id > 0:
			occupied[target_id] = int(occupied.get(target_id, 0)) + 1
	return occupied


func _live_boar_positions(nodes: Array[ResourceNodeEntity]) -> Array[Vector3]:
	if _boar_positions_time == _ai._elapsed:
		return _boar_positions_cache
	_boar_positions_time = _ai._elapsed
	_boar_positions_cache.clear()
	_boar_grid.clear()
	var boar_nodes: Array[ResourceNodeEntity] = nodes
	if _ai._world != null and _ai._world.has_method("get_boar_resource_nodes"):
		boar_nodes = _ai._world.get_boar_resource_nodes()
	for node: ResourceNodeEntity in boar_nodes:
		if node == null or node.resource_kind != &"boar":
			continue
		if not node.is_alive() or node.get_remaining() <= 0:
			continue
		var position: Vector3 = node.position
		_boar_positions_cache.append(position)
		_boar_grid.upsert(node.entity_id, position)
	return _boar_positions_cache


func _is_near_boar(position: Vector3, boar_positions: Array[Vector3]) -> bool:
	if boar_positions.is_empty():
		return false
	return _boar_grid.has_within(position, BOAR_DANGER_RADIUS)


func _worker_is_stuck_en_route(
	worker: SkirmishUnitEntity, task: StringName, _nodes: Array[ResourceNodeEntity]
) -> bool:
	if task != SkirmishUnitEntity.TASK_GATHER:
		_ai._worker_stuck_state.erase(worker.entity_id)
		return false
	if worker.get_gather_phase() != SkirmishUnitEntity.PHASE_TO_NODE:
		_ai._worker_stuck_state.erase(worker.entity_id)
		return false
	var position: Vector3 = worker.position
	var target_id: int = worker.get_task_target_id()
	var entry: Variant = _ai._worker_stuck_state.get(worker.entity_id)
	if not (entry is Dictionary):
		_ai._worker_stuck_state[worker.entity_id] = {
			"position": position, "since": _ai._elapsed, "target_id": target_id,
		}
		return false
	var data: Dictionary = entry as Dictionary
	if int(data.get("target_id", 0)) != target_id:
		data["target_id"] = target_id
		data["position"] = position
		data["since"] = _ai._elapsed
		return false
	var last_position: Vector3 = data.get("position", position) as Vector3
	if _ai._planar_distance(position, last_position) > STUCK_MOVE_EPSILON:
		data["position"] = position
		data["since"] = _ai._elapsed
		return false
	if _ai._elapsed - float(data.get("since", _ai._elapsed)) < STUCK_DETECT_SECONDS:
		return false
	_ai._worker_stuck_state.erase(worker.entity_id)
	_block_worker_node(worker.entity_id, target_id)
	return true


func _block_worker_node(worker_id: int, node_id: int) -> void:
	if node_id <= 0:
		return
	if not _ai._worker_blocked_nodes.has(worker_id):
		_ai._worker_blocked_nodes[worker_id] = {}
	(_ai._worker_blocked_nodes[worker_id] as Dictionary)[node_id] = _ai._elapsed + NODE_BLOCK_SECONDS


func _is_worker_node_blocked(worker_id: int, node_id: int) -> bool:
	var raw: Variant = _ai._worker_blocked_nodes.get(worker_id)
	if not (raw is Dictionary):
		return false
	var until: float = float((raw as Dictionary).get(node_id, -1.0))
	return _ai._elapsed < until


func _request_gather_with_memory(worker: SkirmishUnitEntity, node: ResourceNodeEntity) -> bool:
	if worker == null or node == null:
		return false
	var key: String = "gather:%d:%d" % [worker.entity_id, node.entity_id]
	if _ai._action_memory.is_blocked(key, _ai._elapsed):
		return false
	if _ai._world.request_gather(_ai._player_id, [worker.entity_id], node.entity_id):
		_ai._action_memory.record_success(key)
		_ai._worker_stuck_state.erase(worker.entity_id)
		return true
	_block_worker_node(worker.entity_id, node.entity_id)
	_ai._action_memory.record_failure(key, _ai._elapsed, "gather_rejected")
	return false


func _pick_safe_node_of_kind(
	nodes: Array[ResourceNodeEntity], kind: StringName, from: Vector3, occupied: Dictionary,
	boar_positions: Array[Vector3], worker_id: int, allow_danger_fallback: bool = false
) -> ResourceNodeEntity:
	return _selection.pick_safe_node_of_kind(
		nodes, kind, from, occupied, boar_positions, worker_id, allow_danger_fallback
	)


func _desired_worker_distribution(worker_count: int) -> Dictionary:
	# Miners can only gather stone/gold; Farmers/Builder/generic Workers feed
	# wood and food. Allocate Miner slots separately so a single Miner never
	# eats a wood/food slot and stone/gold stay purposeful (gold first for the
	# next age, stone for upgrades). Wood always keeps at least one gatherer
	# because every structure and expansion needs it.
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if _task_force_active():
		return _task_force_worker_distribution(worker_count, resources)
	if _naval_opening_active():
		return _naval_opening_worker_distribution(worker_count, resources)
	var wants_food: bool = int(resources.get("food", 0)) < _food_stock_goal()
	var miner_count: int = 0
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if _ai._forward_base_planner.is_locked_worker(worker.entity_id):
			continue
		if worker.get_specialization() == _ai.SPECIALIZATION_MINER:
			miner_count += 1
	miner_count = mini(miner_count, worker_count)
	var gold_slots: int = 0
	var stone_slots: int = 0
	if miner_count > 0:
		var gold_goal: int = _gold_stock_goal()
		var gold_stock: int = int(resources.get("gold", 0))
		_ai._miner_gold_mode = AiProgressionRules.next_miner_gold_mode(
			_ai._miner_gold_mode, gold_stock, gold_goal
		)
		if _ai._miner_gold_mode:
			gold_slots = miner_count
		elif miner_count >= 2 and gold_stock < gold_goal * 2:
			gold_slots = 1
		else:
			gold_slots = 0
		gold_slots = clampi(gold_slots, 0, miner_count)
		stone_slots = miner_count - gold_slots
		var stone_stock: int = int(resources.get("stone", 0))
		if stone_stock >= _ai.STONE_STOCK_GOAL:
			stone_slots = 0
		elif _ai._is_saving_for_next_age_food() and stone_stock >= 80:
			# While banking a food-priced age, a small stone cushion is enough:
			# put Miners on food/wood instead of topping stone to 150 first.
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
					_ai._tc_too_tough and int(resources.get("wood", 0)) >= 20
				)
			):
				desired[&"wood"] = 0
				desired[&"food"] = 2
			else:
				desired[&"wood"] = 1
				desired[&"food"] = 1
		else:
			desired[&"wood"] = 2
	else:
		var split: Dictionary = AiProgressionRules.worker_food_wood_split(
			flex_count, wants_food, _ai._is_saving_for_age(), _ai._is_post_outpost(),
			int(resources.get("wood", 0)), _pending_wood_need(), _ai._is_saving_for_next_age_food()
		)
		desired[&"wood"] = int(split[&"wood"])
		desired[&"food"] = int(split[&"food"])
	if miner_count > 0:
		desired[&"gold"] = gold_slots
		desired[&"stone"] = stone_slots
	else:
		# Without a Miner nobody mines stone/gold, and specializing the first
		# Miner costs gold: a generic worker keeps one gold slot so the fee
		# can always be earned instead of deadlocking at zero gold.
		var gold_goal: int = _gold_stock_goal()
		var needs_gold: bool = (
			worker_count >= 2 and int(resources.get("gold", 0)) < gold_goal
			and _has_node_of_kind(_ai._resource_nodes(), &"gold")
		)
		if needs_gold:
			for donor: StringName in [&"wood", &"food"]:
				if int(desired[donor]) > 1:
					desired[donor] = int(desired[donor]) - 1
					desired[&"gold"] = 1
					break
	return _prioritize_worker_cost_gatherer(desired, worker_count, resources)


## True while the mandatory amphibious task force (Dock/Barracks/Transport +
## 4 soldiers + worker) is still pending on an island map.
func _task_force_active() -> bool:
	return (
		_ai != null
		and _ai._colony_planner.is_island_map()
		and _ai._naval_crossing.is_task_force_pending()
	)


## Pre-Feudal opening on naval maps: 4 Workers go 2 wood / 2 food so the first
## Barracks (80 wood) is already standing before Feudal and the 250-food age
## bank still completes on time; once the age advance starts all gather wood.
func _naval_opening_active() -> bool:
	if _ai == null or not _ai._colony_planner.is_island_map():
		return false
	if _task_force_active():
		return false
	return _ai._own_age_order() < 2 and not _ai._naval_crossing.is_task_force_launched()


func _naval_opening_worker_distribution(worker_count: int, resources: Dictionary) -> Dictionary:
	var desired: Dictionary = {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}
	if worker_count <= 0:
		return desired
	var food_stock: int = int(resources.get("food", 0))
	var advancing: bool = _ai._world.is_advancing_age(_ai._player_id)
	if worker_count == 1:
		desired[&"wood"] = 1
	elif worker_count == 2:
		desired[&"wood"] = 1
		desired[&"food"] = 1
	elif worker_count == 3:
		if advancing:
			desired[&"wood"] = 3
		else:
			desired[&"wood"] = 1
			desired[&"food"] = 2
	else:
		if advancing:
			desired[&"wood"] = worker_count
		else:
			desired[&"wood"] = 2
			desired[&"food"] = worker_count - 2
	return desired


## Worker split while the naval task force is assembling: wood buys Dock (100),
## Barracks (if missing, 80) and Transport (55), so wood must outrank Castle
## food banking; keep one food worker only while food is short of 4 soldiers
## (160) and one gold worker while gold is short of ~80, then send everyone
## else to wood. Stone is not needed for the task force.
func _task_force_worker_distribution(worker_count: int, resources: Dictionary) -> Dictionary:
	var desired: Dictionary = {&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0}
	if worker_count <= 0:
		return desired
	var wood_stock: int = int(resources.get("wood", 0))
	var food_stock: int = int(resources.get("food", 0))
	var gold_stock: int = int(resources.get("gold", 0))
	var missing_fighters: int = _ai._naval_crossing.task_force_remaining_fighters()
	var wood_deficit: int = maxi(
		_ai._naval_crossing.task_force_missing_wood_cost() - wood_stock, 0
	)
	var food_deficit: int = maxi(missing_fighters * 40 - food_stock, 0)
	var transport_gold: int = (
		0 if _ai._naval_crossing.has_transport_or_queued() else 20
	)
	var gold_deficit: int = maxi(
		missing_fighters * 15 + transport_gold - gold_stock, 0
	)
	if worker_count == 1:
		if wood_deficit > 0:
			desired[&"wood"] = 1
		elif food_deficit > 0:
			desired[&"food"] = 1
		elif gold_deficit > 0:
			desired[&"gold"] = 1
		else:
			desired[&"wood"] = 1
		return desired
	# Reserve at most 2 wood workers when wood is short (Dock/Barracks/Transport),
	# 1 gold worker when gold is short, then send every remaining slot to food
	# while soldiers are still missing so the 4-soldier quota finishes fast;
	# once the quotas are met the freed slots return to wood.
	var wood_slots: int = 0
	if wood_deficit > 0:
		wood_slots = 2 if worker_count >= 4 and (wood_deficit > 30 or worker_count == 4) else 1
	var gold_slots: int = 1 if gold_deficit > 0 and worker_count >= 3 else 0
	if wood_slots + gold_slots > worker_count:
		gold_slots = maxi(worker_count - wood_slots, 0)
	var open_slots: int = worker_count - wood_slots - gold_slots
	var food_slots: int = 0
	if food_deficit > 0 and open_slots > 0:
		food_slots = open_slots
		open_slots = 0
	desired[&"wood"] = wood_slots + open_slots
	desired[&"food"] = food_slots
	desired[&"gold"] = gold_slots
	if worker_count == 2 and wood_slots == 2 and food_deficit > 0 and gold_deficit <= 0:
		desired[&"wood"] = 1
		desired[&"food"] = 1
	return desired


func _core_economy_building_pending_unaffordable() -> bool:
	var pending_id: StringName = _ai._pending_building_id()
	if pending_id == &"" or not _ai.CORE_ECONOMY_GATE_IDS.has(pending_id):
		return false
	return not _ai._can_afford_building(pending_id)


func _pending_wood_need() -> int:
	var pending_id: StringName = _ai._pending_building_id()
	if pending_id != &"":
		var definition: BuildingDefinition = _ai._world.get_building_definition(pending_id)
		if definition != null:
			return maxi(int(definition.get_cost().get("wood", 0)), 1)
	return 80


func _gold_stock_goal() -> int:
	var goal: int = 80
	var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	if next_definition == null:
		return 250
	var cost: Dictionary = _ai._world.get_age_advance_cost(_ai._player_id)
	return maxi(goal, int(cost.get("gold", 0)) + _ai.AGE_RESERVE_GOLD)


func _prioritize_worker_cost_gatherer(
	desired: Dictionary, worker_count: int, resources: Dictionary
) -> Dictionary:
	var profile_target: int = _ai.get_target_workers_goal()
	var goal: int = AiProgressionRules.worker_goal(
		profile_target, _ai._own_age_order(), _ai._elapsed, worker_count
	)
	if worker_count >= goal:
		return desired
	var cost: Dictionary = _ai._unit_cost(&"unit.worker")
	var needed: Array[StringName] = []
	for kind: StringName in _ai.RESOURCE_KIND_ORDER:
		var amount: int = int(cost.get(kind, 0))
		if amount <= 0 or int(desired.get(kind, 0)) > 0:
			continue
		if int(resources.get(kind, 0)) >= amount * 2:
			continue
		if not _has_node_of_kind(_ai._resource_nodes(), kind):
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
		for slot_kind: StringName in _ai.RESOURCE_KIND_ORDER:
			assigned_total += int(desired.get(slot_kind, 0))
		if assigned_total < worker_count:
			desired[kind] = int(desired.get(kind, 0)) + 1
			continue
		var donor: StringName = _pick_worker_cost_donor(desired, cost, resources, kind)
		if donor != &"":
			desired[donor] = int(desired.get(donor, 0)) - 1
			desired[kind] = int(desired.get(kind, 0)) + 1
	return desired


func _pick_worker_cost_donor(
	desired: Dictionary, cost: Dictionary, resources: Dictionary, target_kind: StringName
) -> StringName:
	for donor: StringName in _ai.RESOURCE_KIND_ORDER:
		if donor != target_kind and int(desired.get(donor, 0)) > 1:
			return donor
	for donor: StringName in _ai.RESOURCE_KIND_ORDER:
		if donor == target_kind or int(desired.get(donor, 0)) <= 0:
			continue
		var donor_cost: int = int(cost.get(donor, 0))
		if donor_cost > 0 and int(resources.get(donor, 0)) < donor_cost * 2:
			continue
		return donor
	return &""


func _food_stock_goal() -> int:
	var goal: int = _ai.FOOD_GATHER_THRESHOLD
	if _ai._world.is_advancing_age(_ai._player_id):
		return goal
	var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	if next_definition == null:
		return goal
	var cost: Dictionary = _ai._world.get_age_advance_cost(_ai._player_id)
	return maxi(goal, int(cost.get("food", 0)) + _ai.AGE_RESERVE_FOOD)


func _is_saving_for_next_age_food() -> bool:
	if _ai._elapsed < _ai.AGE_START_SECONDS:
		return false
	var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	if next_definition == null:
		return false
	var cost: Dictionary = _ai._world.get_age_advance_cost(_ai._player_id)
	if int(cost.get("food", 0)) <= 0:
		return false
	for required_id: StringName in next_definition.required_buildings:
		if not _ai._has_building_or_site(required_id):
			return false
	return true


func _specialty_saturated(spec_def: WorkerSpecializationDefinition) -> bool:
	if spec_def == null or spec_def.bonus_resources.is_empty():
		return false
	if not (spec_def.bonus_resources.has(&"gold") or spec_def.bonus_resources.has(&"stone")):
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	return (
		int(resources.get("gold", 0)) >= _gold_stock_goal()
		and int(resources.get("stone", 0)) >= _ai.STONE_STOCK_GOAL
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
		# No matching slot right now: an idle specialist is worse than an
		# off-role gatherer, so it falls through to the shared deficits.
	var best_kind: StringName = &""
	var best_deficit: int = 0
	for kind: StringName in _ai.RESOURCE_KIND_ORDER:
		var deficit: int = int(desired.get(kind, 0)) - int(assigned.get(kind, 0))
		if deficit > best_deficit and _has_node_of_kind(nodes, kind):
			best_deficit = deficit
			best_kind = kind
	return best_kind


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
	for kind: StringName in _ai.RESOURCE_KIND_ORDER:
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


func _is_hostile_owned_live_sheep(node: ResourceNodeEntity) -> bool:
	if node == null or node.resource_kind != &"sheep":
		return false
	if node.get_stage() != ResourceNodeEntity.STAGE_ALIVE:
		return false
	var owner_id: int = node.get_owner_player_id()
	if owner_id == 0 or owner_id == _ai._player_id:
		return false
	if _ai._world != null:
		return _ai._world.is_hostile(_ai._player_id, owner_id)
	return owner_id != _ai._player_id


func _nodes_of_kind(
	nodes: Array[ResourceNodeEntity], kind: StringName
) -> Array[ResourceNodeEntity]:
	return _selection.nodes_of_kind(nodes, kind)


func _has_node_of_kind(nodes: Array[ResourceNodeEntity], kind: StringName) -> bool:
	return _selection.has_node_of_kind(nodes, kind)


func _pick_node_of_kind(
	nodes: Array[ResourceNodeEntity], kind: StringName, from: Vector3
) -> ResourceNodeEntity:
	return _selection.pick_node_of_kind(nodes, kind, from)


func _nearest_node_matching(
	nodes: Array[ResourceNodeEntity], kinds: Array[StringName], from: Vector3
) -> ResourceNodeEntity:
	return _selection.nearest_node_matching(nodes, kinds, from)
