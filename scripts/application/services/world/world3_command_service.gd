class_name World3CommandService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (command_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


func get_unit_formation(unit_id: int) -> StringName:
	if _world._unit_formations.has(unit_id):
		return FormationRules.normalize(_world._unit_formations[unit_id] as StringName)
	var unit: SkirmishUnitEntity = _world.get_unit_by_id(unit_id)
	if unit != null and unit.definition != null:
		return FormationRules.get_preferred_formation(unit.definition)
	return FormationRules.DEFAULT_FORMATION


func get_unit_formation_effects(unit_id: int) -> Dictionary:
	return FormationEffectsRules.get_formation_effects(get_unit_formation(unit_id))


func get_formation_for_units(unit_ids: Array[int]) -> StringName:
	var counts: Dictionary = {}
	var best: StringName = FormationRules.DEFAULT_FORMATION
	var best_count: int = 0
	for unit_id: int in unit_ids:
		var formation: StringName = get_unit_formation(unit_id)
		var count: int = int(counts.get(formation, 0)) + 1
		counts[formation] = count
		if count > best_count:
			best = formation
			best_count = count
	return best


func set_formation_preference(player_id: int, unit_ids: Array[int], formation: StringName) -> bool:
	if not _world._is_match_live():
		return false
	if not FormationRules.is_valid(formation):
		_world._emit_feedback(player_id, "Unknown formation.", true)
		return false
	var normalized: StringName = FormationRules.normalize(formation)
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var multipliers: Vector4 = _world._formation_multipliers.get(
		normalized, SkirmishWorld.NEUTRAL_FORMATION_MULTIPLIER
	) as Vector4
	for unit: SkirmishUnitEntity in units:
		_world._unit_formations[unit.entity_id] = normalized
		_world._unit_formation_multiplier_cache.erase(unit.entity_id)
		unit.set_formation_multipliers(multipliers)
	_world._emit_feedback(player_id, "Formation: %s." % FormationRules.get_display_name(normalized), false)
	return true


func get_order_queue(unit_id: int) -> Array[Dictionary]:
	var queue: OrderQueue = _world._order_queues.get(unit_id) as OrderQueue
	if queue == null:
		return []
	return queue.get_entries()


func get_order_queues(player_id: int) -> Dictionary:
	var result: Dictionary = {}
	for unit: SkirmishUnitEntity in _world.get_units(player_id):
		if unit == null or not unit.is_alive():
			continue
		var entries: Array[Dictionary] = get_order_queue(unit.entity_id)
		if not entries.is_empty():
			result[unit.entity_id] = entries
	return result


func get_active_command_order(unit_id: int) -> Dictionary:
	var state: Dictionary = _world._command_orders.get(unit_id, {}) as Dictionary
	return state.duplicate(true)


func get_under_attack_alert_cooldown_seconds() -> float:
	return SkirmishWorld.UNDER_ATTACK_ALERT_COOLDOWN


## Canonical queued position-order payload (formation only when chosen).
func _queued_position_order(
	order_type: StringName, position: Vector3, formation: StringName
) -> Dictionary:
	if formation != &"":
		return {"type": order_type, "position": position, "formation": formation}
	return {"type": order_type, "position": position}


func request_attack_move(
	player_id: int, unit_ids: Array[int], destination: Vector3,
	formation: StringName = &"", queued: bool = false
) -> bool:
	if not _world._is_match_live():
		return false
	if not destination.is_finite() or not _world.get_bounds().has_point(Vector2(destination.x, destination.z)):
		_world._emit_feedback(player_id, "Attack-move destination is outside the battlefield.", true)
		return false
	if queued:
		return _submit_queued_order(
			player_id, unit_ids,
			_queued_position_order(OrderQueue.ORDER_ATTACK_MOVE, destination, formation)
		)
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var chosen_formation: StringName = _resolve_order_formation(player_id, formation, units)
	if chosen_formation == &"":
		return false
	var slots: Dictionary = _plan_group_slots(units, destination, chosen_formation)
	for unit: SkirmishUnitEntity in units:
		_clear_command_layer(unit.entity_id)
		var slot: Vector3 = slots.get(unit.entity_id, destination) as Vector3
		_start_attack_move(unit, slot, destination, chosen_formation)
	return true


func request_patrol(
	player_id: int, unit_ids: Array[int], target_point: Vector3,
	formation: StringName = &"", queued: bool = false
) -> bool:
	if not _world._is_match_live():
		return false
	if not target_point.is_finite() or not _world.get_bounds().has_point(Vector2(target_point.x, target_point.z)):
		_world._emit_feedback(player_id, "Patrol destination is outside the battlefield.", true)
		return false
	if queued:
		return _submit_queued_order(
			player_id, unit_ids,
			_queued_position_order(OrderQueue.ORDER_PATROL, target_point, formation)
		)
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var chosen_formation: StringName = _resolve_order_formation(player_id, formation, units)
	if chosen_formation == &"":
		return false
	var slots: Dictionary = _plan_group_slots(units, target_point, chosen_formation)
	for unit: SkirmishUnitEntity in units:
		_clear_command_layer(unit.entity_id)
		var slot: Vector3 = slots.get(unit.entity_id, target_point) as Vector3
		_start_patrol(unit, slot, target_point, chosen_formation)
	return true


func request_queue_order(
	player_id: int, unit_ids: Array[int], order: Dictionary, shift_append: bool = true
) -> bool:
	if not _world._is_match_live():
		return false
	if shift_append:
		return _submit_queued_order(player_id, unit_ids, order)
	var normalized: Dictionary = _normalize_world_order(player_id, order)
	if normalized.is_empty():
		_world._emit_feedback(player_id, "Invalid order.", true)
		return false
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	for unit: SkirmishUnitEntity in units:
		_clear_command_layer(unit.entity_id)
		_queue_for(unit.entity_id).replace_with(normalized)
		_advance_order_queue(unit)
	return true


func cancel_queued_order(player_id: int, unit_ids: Array[int], index: int = -1) -> bool:
	if not _world._is_match_live():
		return false
	if index < -1 or index >= SkirmishWorld.ORDER_QUEUE_LIMIT:
		return false
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var removed: int = 0
	for unit: SkirmishUnitEntity in units:
		var queue: OrderQueue = _world._order_queues.get(unit.entity_id) as OrderQueue
		if queue == null or queue.is_empty():
			continue
		var ok: bool = queue.cancel_last() if index < 0 else queue.remove_at(index)
		if ok:
			removed += 1
	if removed <= 0:
		_world._emit_feedback(player_id, "No queued order to cancel.", true)
		return false
	return true


func clear_order_queue(player_id: int, unit_ids: Array[int]) -> bool:
	if not _world._is_match_live():
		return false
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return false
	var cleared: bool = false
	for unit: SkirmishUnitEntity in units:
		var queue: OrderQueue = _world._order_queues.get(unit.entity_id) as OrderQueue
		if queue != null and not queue.is_empty():
			queue.clear()
			cleared = true
	if not cleared:
		_world._emit_feedback(player_id, "No queued orders to clear.", true)
		return false
	return true


func _maybe_emit_under_attack_alert(
	player_id: int, entity_id: int, position: Vector3, severity: StringName
) -> void:
	if player_id <= 0 or not position.is_finite():
		return
	var cell_x: int = int(floor(position.x / SkirmishWorld.UNDER_ATTACK_ALERT_CELL_SIZE))
	var cell_z: int = int(floor(position.z / SkirmishWorld.UNDER_ATTACK_ALERT_CELL_SIZE))
	# Packed integer key avoids per-hit String formatting allocations.
	var key: int = (
		(player_id << 40)
		| ((cell_x & 0xfffff) << 20)
		| (cell_z & 0xfffff)
	)
	var next_allowed: float = float(_world._under_attack_alert_cooldowns.get(key, -INF))
	if _world._world_sim_time < next_allowed:
		return
	_world._under_attack_alert_cooldowns[key] = _world._world_sim_time + SkirmishWorld.UNDER_ATTACK_ALERT_COOLDOWN
	_world.under_attack_alert.emit(player_id, entity_id, position, severity)


func _queue_for(unit_id: int) -> OrderQueue:
	var queue: OrderQueue = _world._order_queues.get(unit_id) as OrderQueue
	if queue == null:
		queue = OrderQueue.new(SkirmishWorld.ORDER_QUEUE_LIMIT)
		_world._order_queues[unit_id] = queue
	return queue


func _clear_command_layer(unit_id: int) -> void:
	_world._command_orders.erase(unit_id)
	var queue: OrderQueue = _world._order_queues.get(unit_id) as OrderQueue
	if queue != null:
		queue.clear()


func _clear_command_state(unit_id: int) -> void:
	_world._command_orders.erase(unit_id)


func _resolve_order_formation(
	player_id: int, formation: StringName, units: Array[SkirmishUnitEntity]
) -> StringName:
	if formation != &"":
		if not FormationRules.is_valid(formation):
			_world._emit_feedback(player_id, "Unknown formation.", true)
			return &""
		return FormationRules.normalize(formation)
	var ids: Array[int] = []
	for unit: SkirmishUnitEntity in units:
		ids.append(unit.entity_id)
	return get_formation_for_units(ids)


func _unit_facing(unit: SkirmishUnitEntity) -> Vector3:
	var heading := Vector3(sin(unit.rotation.y), 0.0, cos(unit.rotation.y))
	return heading if heading.length_squared() > 0.0001 else Vector3.FORWARD


func _plan_group_slots(
	units: Array[SkirmishUnitEntity], destination: Vector3, formation: StringName
) -> Dictionary:
	var ids: Array[int] = []
	var centroid := Vector3.ZERO
	for unit: SkirmishUnitEntity in units:
		ids.append(unit.entity_id)
		centroid += unit.global_position
	if units.is_empty():
		return {}
	centroid /= float(units.size())
	var facing := Vector3(destination.x - centroid.x, 0.0, destination.z - centroid.z)
	if facing.length_squared() < 0.0001:
		facing = _unit_facing(units[0])
	else:
		facing = facing.normalized()
	return FormationRules.plan_slots(ids, destination, facing, formation)


func _normalize_world_order(player_id: int, raw: Dictionary) -> Dictionary:
	var normalized: Dictionary = OrderQueue.normalize_order(raw)
	if normalized.is_empty():
		return {}
	var order_type: StringName = normalized.get("type", &"") as StringName
	match order_type:
		OrderQueue.ORDER_MOVE, OrderQueue.ORDER_ATTACK_MOVE, OrderQueue.ORDER_PATROL:
			if not normalized.has("position"):
				return {}
			var position: Vector3 = normalized["position"] as Vector3
			if not position.is_finite() or not _world.get_bounds().has_point(Vector2(position.x, position.z)):
				return {}
		OrderQueue.ORDER_ATTACK:
			if not normalized.has("target_id"):
				return {}
			var target: Node3D = _world.get_entity_by_id(int(normalized["target_id"]))
			if target == null or not is_instance_valid(target) or not _world._is_enemy_attack_target(target, player_id):
				return {}
		_:
			return {}
	if normalized.has("formation"):
		var raw_formation: StringName = normalized["formation"] as StringName
		if not FormationRules.is_valid(raw_formation):
			return {}
		normalized["formation"] = FormationRules.normalize(raw_formation)
	return normalized


func _submit_queued_order(player_id: int, entity_ids: Array[int], raw: Dictionary) -> bool:
	if not _world._is_match_live():
		return false
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, entity_ids)
	if units.is_empty():
		return false
	var normalized: Dictionary = _normalize_world_order(player_id, raw)
	if normalized.is_empty():
		_world._emit_feedback(player_id, "Invalid queued order.", true)
		return false
	var appended: int = 0
	var full: bool = false
	for unit: SkirmishUnitEntity in units:
		var queue: OrderQueue = _queue_for(unit.entity_id)
		if queue.is_full():
			full = true
			continue
		if not queue.append(normalized):
			continue
		appended += 1
		if _is_unit_ready_for_next_order(unit):
			_advance_order_queue(unit)
	if full:
		_world._emit_feedback(player_id, "Order queue is full.", true)
	if appended <= 0:
		if not full:
			_world._emit_feedback(player_id, "Invalid queued order.", true)
		return false
	return true


func _is_unit_ready_for_next_order(unit: SkirmishUnitEntity) -> bool:
	if unit == null or not unit.is_alive():
		return false
	if _world._command_orders.has(unit.entity_id):
		return false
	if _world.is_priest_channeling(unit.entity_id):
		return false
	return unit.get_task() == SkirmishUnitEntity.TASK_IDLE


func _advance_order_queue(unit: SkirmishUnitEntity) -> bool:
	if unit == null or not unit.is_alive():
		return false
	var guard: int = 0
	while guard <= SkirmishWorld.ORDER_QUEUE_LIMIT:
		guard += 1
		var queue: OrderQueue = _world._order_queues.get(unit.entity_id) as OrderQueue
		if queue == null or queue.is_empty():
			return false
		var entry: Dictionary = queue.pop_next()
		if entry.is_empty():
			return false
		if _execute_order_entry(unit, entry):
			return true
	return false


func _execute_order_entry(unit: SkirmishUnitEntity, entry: Dictionary) -> bool:
	var order_type: StringName = entry.get("type", &"") as StringName
	var formation: StringName = entry.get("formation", &"") as StringName
	if order_type == OrderQueue.ORDER_ATTACK:
		var target_id: int = int(entry.get("target_id", 0))
		var target: Node3D = _world.get_entity_by_id(target_id)
		if target == null or not is_instance_valid(target) or not _world._is_enemy_attack_target(target, unit.owner_player_id):
			return false
		_world._cancel_conversion_for_order(unit)
		_world._clear_auto_attack(unit.entity_id)
		_world._drop_carried_sheep(unit)
		_world._blocked_attack_time.erase(unit.entity_id)
		unit.order_attack(target_id)
		return true
	var position: Vector3 = entry.get("position", Vector3.ZERO) as Vector3
	if not position.is_finite() or not _world.get_bounds().has_point(Vector2(position.x, position.z)):
		return false
	var facing: Vector3 = _unit_facing(unit)
	match order_type:
		OrderQueue.ORDER_MOVE:
			_clear_command_state(unit.entity_id)
			_world._order_group_move_unit(unit, position, position)
			return unit.get_task() == SkirmishUnitEntity.TASK_MOVE
		OrderQueue.ORDER_ATTACK_MOVE:
			_clear_command_state(unit.entity_id)
			_start_attack_move(unit, position, position, formation)
			return true
		OrderQueue.ORDER_PATROL:
			_clear_command_state(unit.entity_id)
			_start_patrol(unit, position, position, formation, facing)
			return true
	return false


func _command_acquisition_radius(unit: SkirmishUnitEntity) -> float:
	var vision: float = unit.get_vision_range()
	if not is_finite(vision) or vision <= 0.0:
		return OrderRules.DEFAULT_ACQUISITION_RADIUS
	return maxf(vision, 1.0)


func _start_attack_move(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3,
	formation: StringName
) -> void:
	var start: Vector3 = unit.global_position
	_world._command_orders[unit.entity_id] = {
		"type": &"attack_move",
		"destination": destination,
		"raw_destination": raw_destination,
		"anchor": start,
		"target_id": 0,
		"issued_move": false,
		"acquisition_radius": _command_acquisition_radius(unit),
		"formation": formation,
	}
	_issue_command_move(unit, destination, raw_destination)


func _start_patrol(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3,
	formation: StringName, return_facing: Vector3 = Vector3.ZERO
) -> void:
	var start: Vector3 = unit.global_position
	var facing_to_target := Vector3(destination.x - start.x, 0.0, destination.z - start.z)
	if facing_to_target.length_squared() < 0.0001:
		facing_to_target = return_facing if return_facing.length_squared() > 0.0001 else _unit_facing(unit)
	_world._command_orders[unit.entity_id] = {
		"type": &"patrol",
		"destination": destination,
		"raw_destination": raw_destination,
		"point_a": start,
		"point_b": destination,
		"heading_to_b": true,
		"anchor": start,
		"target_id": 0,
		"issued_move": false,
		"acquisition_radius": _command_acquisition_radius(unit),
		"formation": formation,
	}
	_issue_command_move(unit, destination, raw_destination)


func _issue_command_move(
	unit: SkirmishUnitEntity, destination: Vector3, raw_destination: Vector3
) -> bool:
	var state: Dictionary = _world._command_orders.get(unit.entity_id, {}) as Dictionary
	_world._cancel_conversion_for_order(unit)
	_world._clear_auto_attack(unit.entity_id)
	_world._move_stall_time.erase(unit.entity_id)
	_world._attack_route_targets.erase(unit.entity_id)
	_world._blocked_attack_time.erase(unit.entity_id)
	var no_path: bool = false
	if unit.definition != null and unit.definition.is_naval():
		var target: Vector3 = destination
		if not _world.is_naval_water_position(target.x, target.z, SkirmishWorld.SHIP_WATER_MARGIN):
			target = raw_destination
		if not _world.is_naval_water_position(target.x, target.z, SkirmishWorld.SHIP_WATER_MARGIN):
			unit.order_stop()
			return false
		no_path = _world._order_unit_move_with_route(unit, target, &"naval")
	else:
		no_path = _world._order_unit_move_with_route(unit, destination, &"land")
	if not state.is_empty():
		state["issued_move"] = true
		state["target_id"] = 0
	return not no_path


func _execute_next_queued_order(unit: SkirmishUnitEntity) -> bool:
	return _advance_order_queue(unit)


func _advance_idle_order_queues(units: Array[SkirmishUnitEntity]) -> void:
	if _world._order_queues.is_empty():
		return
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		if _world._command_orders.has(unit.entity_id):
			continue
		if not _is_unit_ready_for_next_order(unit):
			continue
		var queue: OrderQueue = _world._order_queues.get(unit.entity_id) as OrderQueue
		if queue == null or queue.is_empty():
			continue
		_advance_order_queue(unit)


func _command_candidates_for(unit: SkirmishUnitEntity, cache: Dictionary) -> Array[Dictionary]:
	if unit.get_attack_damage() <= 0.0:
		return [] as Array[Dictionary]
	var owner_id: int = unit.owner_player_id
	var is_siege: bool = unit.definition != null and SiegeRules.is_siege_attacker(unit.definition)
	var key: String = "%d:%s" % [owner_id, "siege" if is_siege else "line"]
	if cache.has(key):
		return cache[key] as Array[Dictionary]
	var list: Array[Dictionary] = []
	var hostile_set: Dictionary = {}
	for hostile_id: int in _world.get_hostile_player_ids(owner_id):
		hostile_set[hostile_id] = true
	var fog_enabled: bool = _world.is_fog_enabled()
	if not hostile_set.is_empty():
		for candidate_unit: SkirmishUnitEntity in _world._unit_entities:
			if not is_instance_valid(candidate_unit) or not candidate_unit.is_alive():
				continue
			var candidate_owner: int = candidate_unit.owner_player_id
			if candidate_owner <= 0 or not hostile_set.has(candidate_owner) or candidate_unit.entity_id <= 0:
				continue
			var candidate_position: Vector3 = candidate_unit.global_position
			if fog_enabled and not _world.is_position_visible_to(owner_id, candidate_position):
				continue
			list.append({
				"entity_id": candidate_unit.entity_id,
				"position": candidate_position,
				"hostile": true,
				"visible": true,
				"targetable": true,
				"alive": true,
			})
		for building: BuildingEntity in _world._building_entities:
			if not is_instance_valid(building) or not building.is_alive():
				continue
			var building_owner: int = building.owner_player_id
			if building_owner <= 0 or not hostile_set.has(building_owner) or building.entity_id <= 0:
				continue
			if not is_siege:
				var building_def: BuildingDefinition = building.definition
				if building_def != null and SiegeRules.requires_siege_attacker(building_def):
					continue
			var building_position: Vector3 = building.global_position
			if fog_enabled and not _world.is_position_visible_to(owner_id, building_position):
				continue
			list.append({
				"entity_id": building.entity_id,
				"position": building_position,
				"hostile": true,
				"visible": true,
				"targetable": true,
				"alive": true,
			})
		# Preserve the legacy _entities dictionary order (ascending entity id)
		# across the unit/building split so equidistant target ties are stable.
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["entity_id"]) < int(b["entity_id"])
		)
	cache[key] = list
	return list


func _tick_command_orders(units: Array[SkirmishUnitEntity]) -> void:
	if _world._command_orders.is_empty():
		return
	var candidates_by_owner: Dictionary = {}
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		if not _world._command_orders.has(unit.entity_id):
			continue
		if _world._conversion_service != null and _world._conversion_service.is_channeling(unit.entity_id):
			_clear_command_state(unit.entity_id)
			continue
		_tick_command_order_unit(unit, candidates_by_owner)


func _tick_command_order_unit(unit: SkirmishUnitEntity, candidates_by_owner: Dictionary) -> void:
	var state: Dictionary = _world._command_orders.get(unit.entity_id, {}) as Dictionary
	if state.is_empty():
		return
	var order_type: StringName = state.get("type", &"") as StringName
	var destination: Vector3 = state.get("destination", unit.global_position) as Vector3
	var raw_destination: Vector3 = state.get("raw_destination", destination) as Vector3
	var radius: float = float(state.get("acquisition_radius", OrderRules.DEFAULT_ACQUISITION_RADIUS))
	var task: StringName = unit.get_task()
	if task == SkirmishUnitEntity.TASK_ATTACK:
		var current_target_id: int = unit.get_task_target_id()
		var current_target: Node3D = _world.get_entity_by_id(current_target_id)
		var anchor: Vector3 = state.get("anchor", unit.global_position) as Vector3
		var still_valid: bool = (
			current_target != null and is_instance_valid(current_target)
			and _world._is_enemy_attack_target(current_target, unit.owner_player_id)
			and OrderRules.is_within_leash(anchor, current_target.global_position, radius)
		)
		if still_valid:
			state["target_id"] = current_target_id
			return
		# Target died or left leash: drop the attack and re-decide this tick.
		_world._clear_attack_route(unit)
		unit.order_stop()
		state["target_id"] = 0
		task = unit.get_task()
	elif task != SkirmishUnitEntity.TASK_MOVE and task != SkirmishUnitEntity.TASK_IDLE:
		# Workers doing gather/build/carry keep worker priority; drop stale state.
		_clear_command_state(unit.entity_id)
		return
	var target_id: int = int(state.get("target_id", 0))
	var issued_move: bool = bool(state.get("issued_move", false))
	if task == SkirmishUnitEntity.TASK_IDLE and target_id == 0 and issued_move:
		var distance_to_destination: float = AutoAttackRules.planar_distance(unit.global_position, destination)
		if distance_to_destination > OrderRules.DEFAULT_ARRIVAL_DISTANCE:
			# Move ended early (blocked/stalled): finish this order cleanly.
			_finish_command_order(unit, order_type)
			return
	var candidates: Array[Dictionary] = _command_candidates_for(unit, candidates_by_owner)
	var decision: Dictionary = OrderRules.decide_attack_move(
		unit.global_position, destination, candidates, 0, Vector3.ZERO, false,
		Vector3.INF, radius, OrderRules.DEFAULT_ARRIVAL_DISTANCE
	)
	var action: StringName = decision.get("action", &"idle") as StringName
	if action == &"arrived":
		if order_type == &"patrol":
			var heading_to_b: bool = not bool(state.get("heading_to_b", true))
			state["heading_to_b"] = heading_to_b
			var next_destination: Vector3 = (
				(state["point_b"] as Vector3) if heading_to_b else (state["point_a"] as Vector3)
			)
			state["destination"] = next_destination
			state["raw_destination"] = next_destination
			state["target_id"] = 0
			var target_raw: Vector3 = raw_destination if heading_to_b else next_destination
			_issue_command_move(unit, next_destination, target_raw)
			return
		_finish_command_order(unit, order_type)
		return
	if action == &"attack":
		var acquired_id: int = int(decision.get("target_id", 0))
		if acquired_id > 0:
			if task != SkirmishUnitEntity.TASK_ATTACK:
				state["anchor"] = unit.global_position
				state["issued_move"] = false
				_world._blocked_attack_time.erase(unit.entity_id)
				_world._attack_route_targets.erase(unit.entity_id)
				unit.order_attack(acquired_id)
			state["target_id"] = acquired_id
		return
	if action == &"move":
		if task != SkirmishUnitEntity.TASK_MOVE:
			_issue_command_move(unit, destination, raw_destination)


func _finish_command_order(unit: SkirmishUnitEntity, _order_type: StringName) -> void:
	_clear_command_state(unit.entity_id)
	_advance_order_queue(unit)
