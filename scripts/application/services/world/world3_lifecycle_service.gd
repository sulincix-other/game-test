class_name World3LifecycleService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (lifecycle_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


func _cost_snapshot(cost: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw_kind: Variant in cost.keys():
		var key_type: int = typeof(raw_kind)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			continue
		var raw_amount: Variant = cost[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount: int = int(raw_amount)
		if amount > 0:
			result[String(raw_kind)] = amount
	return result


func _construction_refund_for(building: BuildingEntity) -> Dictionary:
	if building == null or not is_instance_valid(building):
		return {}
	var stored: Variant = _world._building_placement_costs.get(building.entity_id)
	if stored is Dictionary and not (stored as Dictionary).is_empty():
		return _cost_snapshot(stored as Dictionary)
	if building.definition != null:
		return _cost_snapshot(building.definition.get_cost())
	return {}


func get_construction_refund(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return {}
	if building.is_constructed():
		return {}
	return _construction_refund_for(building)


func can_cancel_construction(player_id: int, building_entity_id: int) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or building.is_canceled() or building.owner_player_id != player_id
	):
		return {"ok": false, "reason": &"not_owner"}
	if building.is_constructed():
		return {"ok": false, "reason": &"already_constructed"}
	if building.is_upgrading():
		return {"ok": false, "reason": &"already_upgrading"}
	return {
		"ok": true, "reason": &"ok",
		"refund": _construction_refund_for(building),
	}


func request_cancel_construction(player_id: int, building_entity_id: int) -> Dictionary:
	var validation: Dictionary = can_cancel_construction(player_id, building_entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if building == null or inventory == null:
		return {"ok": false, "reason": &"not_owner"}
	var refund: Dictionary = _construction_refund_for(building)
	building.mark_canceled()
	inventory.refund_cost(refund)
	var refund_text: String = SkirmishHudFormat.format_cost(refund)
	_despawn_canceled_building(building)
	_world._building_placement_costs.erase(building_entity_id)
	_world._emit_feedback(player_id, "Construction canceled: refunded %s." % refund_text, false)
	_world.building_construction_canceled.emit(building_entity_id, refund.duplicate(true))
	return {"ok": true, "reason": &"ok", "refund": refund}


func _despawn_canceled_building(building: BuildingEntity) -> void:
	var entity_id: int = building.entity_id
	var owner_id: int = building.owner_player_id
	_world._invalidate_routes_preserve_cache()
	_world._wall_breach_states.erase(entity_id)
	_world._gate_states.erase(entity_id)
	_world._gate_progress.erase(entity_id)
	_world._clear_attackers_of(entity_id)
	_world._clear_builders_of(entity_id)
	_prune_wall_chain_queues_for(entity_id)
	_stop_repair_crew_of(entity_id, true)
	_world._production_service.clear(entity_id)
	if _world._rally_points.has(entity_id):
		_world._rally_points.erase(entity_id)
		_world.rally_point_changed.emit(entity_id, Vector3.INF)
	_world._tower_cooldowns.erase(entity_id)
	_world._field_depletion_notified.erase(entity_id)
	building.cancel_upgrade()
	building.set_selected(false)
	_world._unregister_entity(entity_id, building)
	_world.entity_removed.emit(entity_id)
	_world._emit_population_changed(owner_id)
	building.queue_free()
	_world._wall_gate_upgrade.handle_entity_removed(entity_id)


## Removes a wall absorbed by the adjacent wall's wall->gate conversion.
## No death scoring/morale/refund/victory: the pair simply becomes one wider
## gate entity (selected wall keeps its id/selection/upgrade semantics).
func _absorb_gate_neighbor(building: BuildingEntity) -> void:
	if building == null or not is_instance_valid(building):
		return
	var entity_id: int = building.entity_id
	var owner_id: int = building.owner_player_id
	_world._invalidate_routes()
	_world._wall_breach_states.erase(entity_id)
	_world._gate_states.erase(entity_id)
	_world._gate_progress.erase(entity_id)
	_world._clear_attackers_of(entity_id)
	_world._clear_builders_of(entity_id)
	_prune_wall_chain_queues_for(entity_id)
	_stop_repair_crew_of(entity_id, true)
	_world._production_service.clear(entity_id)
	if _world._rally_points.has(entity_id):
		_world._rally_points.erase(entity_id)
		_world.rally_point_changed.emit(entity_id, Vector3.INF)
	_world._tower_cooldowns.erase(entity_id)
	_world._field_depletion_notified.erase(entity_id)
	_world._building_placement_costs.erase(entity_id)
	_world._upgrade_paid_costs.erase(entity_id)
	_world._wall_gate_pairs.erase(entity_id)
	building.cancel_upgrade()
	building.set_selected(false)
	_world._unregister_entity(entity_id, building)
	_world.entity_removed.emit(entity_id)
	_world._emit_population_changed(owner_id)
	building.queue_free()


func _prune_wall_chain_queues_for(building_entity_id: int) -> void:
	if _world._wall_chain_queues.is_empty():
		return
	for raw_worker_id: Variant in _world._wall_chain_queues.keys():
		var worker_id: int = int(raw_worker_id)
		var raw_queue: Variant = _world._wall_chain_queues.get(worker_id)
		if not (raw_queue is Array):
			_world._wall_chain_queues.erase(worker_id)
			continue
		var queue: Array = raw_queue as Array
		while queue.has(building_entity_id):
			queue.erase(building_entity_id)
		if queue.is_empty():
			_world._wall_chain_queues.erase(worker_id)


func _production_refund_for_entry(
	building: BuildingEntity, unit_id: StringName, is_drill: bool
) -> Dictionary:
	if building == null or unit_id == &"":
		return {}
	if is_drill:
		return _cost_snapshot(_world.get_drill_cost(unit_id))
	return _cost_snapshot(_world.get_unit_cost(building.owner_player_id, unit_id))


func get_production_cancel_preview(building_entity_id: int, index: int = -1) -> Dictionary:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return {"ok": false, "reason": &"not_owner", "cost": {}}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed", "cost": {}}
	var queue_length: int = _world._production_service.get_queue_length(building_entity_id)
	if queue_length <= 0:
		return {"ok": false, "reason": &"empty_queue", "cost": {}, "queue_length": 0}
	var resolved: int = _world._production_service.resolve_index(building_entity_id, index)
	if resolved < 0:
		return {
			"ok": false, "reason": &"invalid_index", "cost": {},
			"queue_length": queue_length, "building_entity_id": building_entity_id,
		}
	var entries: Array[Dictionary] = _world._production_service.get_entries(building_entity_id)
	if resolved >= entries.size():
		return {"ok": false, "reason": &"invalid_index", "cost": {}}
	var entry: Dictionary = entries[resolved]
	var unit_id: StringName = entry.get("unit_id", &"") as StringName
	var is_drill: bool = bool(entry.get("is_drill", false))
	var stored_cost: Dictionary = _world._production_service.get_entry_cost(building_entity_id, resolved)
	var cost: Dictionary = stored_cost if not stored_cost.is_empty() else _production_refund_for_entry(building, unit_id, is_drill)
	var definition: UnitDefinition = _world.get_unit_definition(unit_id)
	var unit_name: String = definition.display_name if definition != null else String(unit_id)
	return {
		"ok": true, "reason": &"ok",
		"building_entity_id": building_entity_id,
		"index": resolved, "queue_length": queue_length, "was_front": resolved == 0,
		"unit_id": unit_id, "unit_name": unit_name, "is_drill": is_drill,
		"cost": _cost_snapshot(cost),
	}


func can_cancel_production(player_id: int, building_entity_id: int, index: int = -1) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or building.owner_player_id != player_id
	):
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	return get_production_cancel_preview(building_entity_id, index)


func request_cancel_production(
	player_id: int, building_entity_id: int, index: int = -1
) -> Dictionary:
	var validation: Dictionary = can_cancel_production(player_id, building_entity_id, index)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null:
		return {"ok": false, "reason": &"not_owner"}
	var canceled: Dictionary = _world._production_service.cancel_entry(building_entity_id, index)
	if not bool(canceled.get("ok", false)):
		var cancel_reason: StringName = canceled.get("reason", &"empty_queue") as StringName
		_world._emit_feedback(player_id, _world._lifecycle_error_message(cancel_reason), true)
		return {"ok": false, "reason": cancel_reason}
	var unit_id: StringName = canceled.get("unit_id", &"") as StringName
	var is_drill: bool = bool(canceled.get("is_drill", false))
	var stored_cost: Dictionary = _cost_snapshot(canceled.get("cost", {}) as Dictionary)
	var refund: Dictionary = stored_cost
	if refund.is_empty():
		var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
		refund = _production_refund_for_entry(building, unit_id, is_drill)
	inventory.refund_cost(refund)
	var definition: UnitDefinition = _world.get_unit_definition(unit_id)
	var unit_name: String = definition.display_name if definition != null else String(unit_id)
	var refund_text: String = SkirmishHudFormat.format_cost(refund)
	var resolved_index: int = int(canceled.get("index", 0))
	_world._emit_feedback(
		player_id,
		"Production canceled: %s — refunded %s." % [unit_name, refund_text],
		false
	)
	_world.production_canceled.emit(building_entity_id, unit_id, refund, resolved_index)
	return {
		"ok": true, "reason": &"ok", "unit_id": unit_id, "index": resolved_index,
		"refund": refund, "queue_length": int(canceled.get("queue_length", 0)),
	}


func _upgrade_refund_for(building: BuildingEntity) -> Dictionary:
	if building == null or not is_instance_valid(building):
		return {}
	var stored: Variant = _world._upgrade_paid_costs.get(building.entity_id)
	if stored is Dictionary and not (stored as Dictionary).is_empty():
		return _cost_snapshot(stored as Dictionary)
	var target: BuildingDefinition = building.get_upgrade_target_definition()
	if target != null:
		return _cost_snapshot(BuildingUpgradeRules.get_upgrade_cost(
			building.definition, target, target.building_id
		))
	return {}


func get_upgrade_cancel_preview(player_id: int, building_entity_id: int) -> Dictionary:
	var validation: Dictionary = can_cancel_upgrade(player_id, building_entity_id)
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var target_name: String = ""
	var target_id: StringName = &""
	if building != null and is_instance_valid(building):
		target_id = building.get_upgrade_target_id()
		var target: BuildingDefinition = building.get_upgrade_target_definition()
		if target != null:
			target_name = target.display_name
		elif building.definition != null:
			target_name = building.definition.display_name
	var result: Dictionary = validation.duplicate(true)
	result["building_entity_id"] = building_entity_id
	result["target_id"] = target_id
	result["target_name"] = target_name
	if not result.has("refund"):
		result["refund"] = {}
	result["cost"] = result["refund"]
	return result


func can_cancel_upgrade(player_id: int, building_entity_id: int) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or building.owner_player_id != player_id
	):
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if not building.is_upgrading():
		return {"ok": false, "reason": &"not_upgrading"}
	return {"ok": true, "reason": &"ok", "refund": _upgrade_refund_for(building)}


func request_cancel_upgrade(player_id: int, building_entity_id: int) -> Dictionary:
	var validation: Dictionary = can_cancel_upgrade(player_id, building_entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if building == null or inventory == null:
		return {"ok": false, "reason": &"not_owner"}
	var refund: Dictionary = _upgrade_refund_for(building)
	var target_id: StringName = building.get_upgrade_target_id()
	var target: BuildingDefinition = building.get_upgrade_target_definition()
	var target_name: String = target.display_name if target != null else String(target_id)
	building.cancel_upgrade()
	_world._upgrade_paid_costs.erase(building_entity_id)
	_world._wall_gate_pairs.erase(building_entity_id)
	inventory.refund_cost(refund)
	_world._emit_feedback(
		player_id,
		"Upgrade canceled: %s — refunded %s." % [target_name, SkirmishHudFormat.format_cost(refund)],
		false
	)
	_world.upgrade_canceled.emit(building_entity_id, target_id, refund.duplicate(true))
	return {"ok": true, "reason": &"ok", "target_id": target_id, "refund": refund}


func _research_refund_for(player_id: int, tech_id: StringName) -> Dictionary:
	var stored: Variant = _world._research_paid_costs.get(player_id)
	if stored is Dictionary:
		var entry: Dictionary = stored as Dictionary
		if StringName(str(entry.get("tech_id", &""))) == tech_id:
			var stored_cost: Variant = entry.get("cost", {})
			if stored_cost is Dictionary and not (stored_cost as Dictionary).is_empty():
				return _cost_snapshot(stored_cost as Dictionary)
	var definition: TechnologyDefinition = _world.get_technology_definition(tech_id)
	if definition != null:
		return _cost_snapshot(definition.get_cost())
	return {}


func can_cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if _world.get_technology_definition(tech_id) == null:
		return {"ok": false, "reason": &"unknown_tech"}
	if _world._technology_service == null:
		return {"ok": false, "reason": &"not_in_progress"}
	var service_check: Dictionary = _world._technology_service.can_cancel_research(player_id, tech_id)
	if not bool(service_check.get("ok", false)):
		var reason: StringName = StringName(service_check.get("reason", &"not_in_progress"))
		return {"ok": false, "reason": reason}
	return {"ok": true, "reason": &"ok", "refund": _research_refund_for(player_id, tech_id)}


func get_research_cancel_preview(player_id: int, tech_id: StringName) -> Dictionary:
	var validation: Dictionary = can_cancel_research(player_id, tech_id)
	var result: Dictionary = {
		"ok": bool(validation.get("ok", false)),
		"reason": validation.get("reason", &"not_in_progress") as StringName,
		"tech_id": tech_id, "name": "", "cost": {}, "refund": {},
	}
	var definition: TechnologyDefinition = _world.get_technology_definition(tech_id)
	if definition != null:
		result["name"] = definition.display_name
	if bool(result["ok"]):
		var refund: Dictionary = _research_refund_for(player_id, tech_id)
		result["refund"] = refund
		result["cost"] = refund.duplicate(true)
	return result


func request_cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	var validation: Dictionary = can_cancel_research(player_id, tech_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null or _world._technology_service == null:
		return {"ok": false, "reason": &"not_owner"}
	var canceled: Dictionary = _world._technology_service.cancel_research(player_id, tech_id)
	if not bool(canceled.get("ok", false)):
		var cancel_reason: StringName = StringName(canceled.get("reason", &"not_in_progress"))
		_world._emit_feedback(player_id, _world._lifecycle_error_message(cancel_reason), true)
		return {"ok": false, "reason": cancel_reason}
	var refund: Dictionary = _research_refund_for(player_id, tech_id)
	_world._research_paid_costs.erase(player_id)
	inventory.refund_cost(refund)
	var definition: TechnologyDefinition = _world.get_technology_definition(tech_id)
	var tech_name: String = definition.display_name if definition != null else String(tech_id)
	_world._emit_feedback(
		player_id,
		"Research canceled: %s — refunded %s." % [tech_name, SkirmishHudFormat.format_cost(refund)],
		false
	)
	_world.research_canceled.emit(player_id, tech_id, refund.duplicate(true))
	return {"ok": true, "reason": &"ok", "tech_id": tech_id, "refund": refund}


func _prune_repair_state(building_entity_id: int) -> Dictionary:
	var raw: Variant = _world._repair_states.get(building_entity_id)
	if not (raw is Dictionary):
		return {}
	var state: Dictionary = raw as Dictionary
	var active: Array[int] = []
	var raw_workers: Variant = state.get("workers", [])
	if raw_workers is Array:
		for raw_id: Variant in raw_workers as Array:
			var worker_id: int = int(raw_id)
			var unit: SkirmishUnitEntity = _world.get_unit_by_id(worker_id)
			if (
				unit != null and unit.is_alive()
				and unit.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR
				and unit.get_task_target_id() == building_entity_id
				and not active.has(worker_id)
			):
				active.append(worker_id)
	if active.is_empty():
		_world._repair_states.erase(building_entity_id)
		return {}
	state["workers"] = active
	return state


func _has_active_repair(building_entity_id: int) -> bool:
	return not _prune_repair_state(building_entity_id).is_empty()


func is_building_being_repaired(building_entity_id: int) -> bool:
	return _has_active_repair(building_entity_id)


func get_repair_remaining_hp(building_entity_id: int) -> float:
	var state: Dictionary = _prune_repair_state(building_entity_id)
	if state.is_empty():
		return 0.0
	return maxf(float(state.get("remaining_hp", 0.0)), 0.0)


func _stop_repair_crew_of(building_entity_id: int, emit_stop: bool) -> void:
	var raw: Variant = _world._repair_states.get(building_entity_id)
	if not (raw is Dictionary):
		return
	var state: Dictionary = raw as Dictionary
	_world._repair_states.erase(building_entity_id)
	var raw_workers: Variant = state.get("workers", [])
	if raw_workers is Array:
		for raw_id: Variant in raw_workers as Array:
			var unit: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_id))
			if (
				unit != null and unit.is_alive()
				and unit.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR
				and unit.get_task_target_id() == building_entity_id
			):
				unit.order_stop()
	if emit_stop:
		_world.repair_stopped.emit(building_entity_id, &"building_removed")


func _detach_worker_from_repairs(
	worker_id: int, reason: StringName, except_building_entity_id: int = 0
) -> void:
	if _world._repair_states.is_empty():
		return
	for raw_building_id: Variant in _world._repair_states.keys():
		var building_entity_id: int = int(raw_building_id)
		if building_entity_id == except_building_entity_id:
			continue
		var state: Dictionary = _world._repair_states[building_entity_id] as Dictionary
		var raw_workers: Variant = state.get("workers", [])
		if not (raw_workers is Array):
			_world._repair_states.erase(building_entity_id)
			continue
		var workers: Array = raw_workers as Array
		if not workers.has(worker_id):
			continue
		while workers.has(worker_id):
			workers.erase(worker_id)
		if workers.is_empty():
			_world._repair_states.erase(building_entity_id)
			_world.repair_stopped.emit(building_entity_id, reason)
			var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
			if building != null and building.is_alive() and building.is_constructed():
				_world._emit_feedback(
					building.owner_player_id,
					"Repair stopped: no Workers remain.",
					true
				)


func can_repair_building(player_id: int, building_entity_id: int) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or building.owner_player_id != player_id
	):
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if building.is_upgrading():
		return {"ok": false, "reason": &"already_upgrading"}
	if not RepairRules.is_damaged(building.get_health(), building.get_max_health()):
		return {"ok": false, "reason": &"full_health"}
	if _has_active_repair(building_entity_id):
		return {"ok": false, "reason": &"repair_in_progress"}
	return {"ok": true, "reason": &"ok"}


func get_repair_info(building_entity_id: int, player_id: int = 0) -> Dictionary:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return {"ok": false, "reason": &"not_owner", "cost": {}, "building_entity_id": building_entity_id}
	var owner_id: int = building.owner_player_id
	var viewer: int = player_id if player_id > 0 else owner_id
	var health: float = building.get_health()
	var max_health: float = building.get_max_health()
	var definition: BuildingDefinition = building.definition
	var missing: float = RepairRules.missing_health(health, max_health)
	var base_cost: Dictionary = definition.get_cost() if definition != null else {}
	var cost: Dictionary = _cost_snapshot(RepairRules.repair_cost(base_cost, health, max_health))
	var time_seconds: float = 0.0
	if definition != null:
		time_seconds = RepairRules.estimate_seconds(max_health, definition.build_time_seconds, missing)
	var validation: Dictionary = can_repair_building(viewer, building_entity_id)
	var repairing: bool = _has_active_repair(building_entity_id)
	return {
		"ok": bool(validation.get("ok", false)),
		"reason": validation.get("reason", &"not_owner") as StringName,
		"building_entity_id": building_entity_id,
		"building_id": definition.building_id if definition != null else &"",
		"name": building.get_display_name(),
		"owner_player_id": owner_id,
		"health": health, "max_health": max_health, "missing_health": missing,
		"cost": cost, "time_seconds": time_seconds, "repairing": repairing,
		"remaining_hp": get_repair_remaining_hp(building_entity_id),
	}


func request_repair(
	player_id: int, worker_ids: Array[int], building_entity_id: int
) -> Dictionary:
	var validation: Dictionary = can_repair_building(player_id, building_entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._lifecycle_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or building.definition == null:
		return {"ok": false, "reason": &"not_owner"}
	var workers: Array[SkirmishUnitEntity] = _world._collect_owned_workers(player_id, worker_ids)
	if workers.is_empty():
		_world._emit_feedback(player_id, "Select at least one Worker to repair.", true)
		return {"ok": false, "reason": &"no_worker"}
	for worker: SkirmishUnitEntity in workers:
		if worker.definition != null and worker.definition.is_naval():
			_world._emit_feedback(player_id, "Ships cannot repair buildings.", true)
			return {"ok": false, "reason": &"no_worker"}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	var health: float = building.get_health()
	var max_health: float = building.get_max_health()
	var missing: float = RepairRules.missing_health(health, max_health)
	var cost: Dictionary = _cost_snapshot(
		RepairRules.repair_cost(building.definition.get_cost(), health, max_health)
	)
	if inventory == null or not inventory.spend_cost(cost):
		_world._emit_feedback(player_id, "Not enough resources to repair %s." % building.get_display_name(), true)
		return {"ok": false, "reason": &"not_enough_resources"}
	var assigned_ids: Array[int] = []
	for worker: SkirmishUnitEntity in workers:
		if assigned_ids.has(worker.entity_id):
			continue
		_detach_worker_from_repairs(worker.entity_id, &"reassigned", building_entity_id)
		_world._clear_auto_attack(worker.entity_id)
		_world._clear_command_layer(worker.entity_id)
		_world._drop_carried_sheep(worker)
		_world._worker_service.assign_repair(worker, building)
		assigned_ids.append(worker.entity_id)
	if assigned_ids.is_empty():
		inventory.refund_cost(cost)
		return {"ok": false, "reason": &"no_worker"}
	_world._repair_states[building_entity_id] = {
		"workers": assigned_ids,
		"remaining_hp": missing,
		"total_hp": missing,
	}
	_world._emit_feedback(
		player_id,
		"Repair started: %s — paid %s." % [building.get_display_name(), SkirmishHudFormat.format_cost(cost)],
		false
	)
	_world.repair_started.emit(building_entity_id, assigned_ids.duplicate())
	return {"ok": true, "reason": &"ok", "cost": cost, "assigned_workers": assigned_ids}


func can_continue_repair(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return false
	if not unit.is_worker() or building == null or not is_instance_valid(building):
		return false
	if unit.get_worker_task() != SkirmishUnitEntity.TASK_REPAIR:
		return false
	if unit.get_task_target_id() != building.entity_id:
		return false
	if not building.is_alive() or not building.is_constructed() or building.is_upgrading():
		return false
	if not RepairRules.is_damaged(building.get_health(), building.get_max_health()):
		return false
	var state: Dictionary = _prune_repair_state(building.entity_id)
	if state.is_empty():
		return false
	var workers: Variant = state.get("workers", [])
	return workers is Array and (workers as Array).has(unit.entity_id)


func apply_repair_work(unit: SkirmishUnitEntity, building: BuildingEntity, delta: float) -> void:
	if not can_continue_repair(unit, building):
		return
	if delta <= 0.0 or not is_finite(delta):
		return
	var raw_state: Variant = _world._repair_states.get(building.entity_id)
	if not (raw_state is Dictionary):
		return
	var state: Dictionary = raw_state as Dictionary
	var definition: BuildingDefinition = building.definition
	if definition == null:
		return
	var remaining: float = maxf(float(state.get("remaining_hp", 0.0)), 0.0)
	if remaining <= RepairRules.DAMAGE_EPSILON:
		_finish_repair(building)
		return
	var total_power: float = unit.get_effective_build_power()
	var heal_amount: float = RepairRules.heal_for_delta(
		building.get_max_health(), definition.build_time_seconds, total_power, delta
	)
	if heal_amount <= 0.0:
		return
	var allowed: float = maxf(building.get_max_health() - building.get_health(), 0.0)
	var applied: float = minf(heal_amount, minf(remaining, allowed))
	if applied > 0.0:
		building.get_state().heal(applied)
		remaining = maxf(remaining - applied, 0.0)
		state["remaining_hp"] = remaining
	if remaining <= RepairRules.DAMAGE_EPSILON:
		_finish_repair(building)


func _finish_repair(building: BuildingEntity) -> void:
	if building == null or not is_instance_valid(building):
		return
	var building_entity_id: int = building.entity_id
	var raw_state: Variant = _world._repair_states.get(building_entity_id)
	_world._repair_states.erase(building_entity_id)
	if raw_state is Dictionary:
		var raw_workers: Variant = (raw_state as Dictionary).get("workers", [])
		if raw_workers is Array:
			for raw_id: Variant in raw_workers as Array:
				var unit: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_id))
				if (
					unit != null and unit.is_alive()
					and unit.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR
					and unit.get_task_target_id() == building_entity_id
				):
					unit.order_stop()
	var owner_id: int = building.owner_player_id
	var building_name: String = building.get_display_name()
	if RepairRules.is_damaged(building.get_health(), building.get_max_health()):
		_world.repair_stopped.emit(building_entity_id, &"exhausted")
		_world._emit_feedback(owner_id, "Repairs on %s halted." % building_name, true)
		return
	_world.repair_completed.emit(building_entity_id)
	_world._emit_feedback(owner_id, "%s repaired." % building_name, false)
