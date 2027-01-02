class_name World3WorkerOrdersService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (worker_orders_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


func request_gather(player_id: int, worker_ids: Array[int], node_entity_id: int) -> bool:
	if not _world._is_match_live():
		return false
	var node: ResourceNodeEntity = _world.get_resource_node_by_id(node_entity_id)
	if node != null and is_instance_valid(node) and node.is_sapling():
		_world._emit_feedback(
			player_id,
			"Saplings cannot be harvested yet. They grow into trees in %s." % TreePlantingRules.format_duration(node.get_growth_remaining_seconds()),
			true
		)
		return false
	if node == null or not node.is_alive() or node.get_remaining() <= 0 or node.is_carried():
		_world._emit_feedback(player_id, "That resource node is no longer available.", true)
		return false
	if not ResourceAgeRules.is_unlocked(_world, player_id, node.get_gathered_kind()):
		_world._emit_feedback(
			player_id, ResourceAgeRules.locked_feedback(node.get_gathered_kind()), true
		)
		return false
	if node.resource_kind == &"sheep" and node.get_stage() == ResourceNodeEntity.STAGE_ALIVE:
		var sheep_owner: int = node.get_owner_player_id()
		var friendly_owner: bool = sheep_owner == 0 or not _world._livestock_is_hostile(player_id, sheep_owner)
		if not LivestockRules.can_slaughter_gather(player_id, sheep_owner, friendly_owner):
			_world._emit_feedback(player_id, "That sheep belongs to another nation.", true)
			return false
	var workers: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, worker_ids)
	if workers.is_empty():
		return false
	for worker: SkirmishUnitEntity in workers:
		if not worker.is_worker():
			_world._emit_feedback(player_id, "Only workers can gather resources.", true)
			return false
		var worker_naval: bool = worker.definition != null and worker.definition.is_naval()
		if node.is_naval_kind() and not worker_naval:
			_world._emit_feedback(player_id, "Only fishing boats can gather fish.", true)
			return false
		if worker_naval and not node.is_naval_kind():
			_world._emit_feedback(player_id, "Fishing boats can only gather fish.", true)
			return false
		if worker_naval:
			# Reject shoals in another disconnected pond/lake so a boat never
			# runs into the bank and stalls trying to reach unreachable water.
			var boat_point := Vector2(worker.position.x, worker.position.z)
			var fish_point := Vector2(node.position.x, node.position.z)
			if not _world.can_naval_reach(boat_point, fish_point):
				_world._emit_feedback(player_id, "No water route to that fish shoal.", true)
				return false
	var assigned_workers: Array[SkirmishUnitEntity] = workers
	if node.resource_kind == &"tree":
		var requested_ids: Array[int] = []
		for worker: SkirmishUnitEntity in workers:
			requested_ids.append(worker.entity_id)
		if _tree_worker_occupant_id(node.entity_id, requested_ids) != 0:
			_world._emit_feedback(player_id, "A worker is already chopping this tree.", true)
			return false
		if workers.size() > 1:
			# One tree = one chopper: keep the closest worker (or the one
			# already assigned to this tree) and leave the others unchanged.
			var chosen: SkirmishUnitEntity = null
			for worker: SkirmishUnitEntity in workers:
				if worker.get_task_target_id() == node.entity_id \
						and (worker.get_worker_task() == SkirmishUnitEntity.TASK_GATHER \
						or worker.get_worker_task() == SkirmishUnitEntity.TASK_DELIVER):
					chosen = worker
					break
			if chosen == null:
				var best_distance: float = INF
				for worker: SkirmishUnitEntity in workers:
					var distance: float = _world._planar_distance_xz(worker.position, node.position)
					if chosen == null or distance < best_distance - 0.0001 \
							or (absf(distance - best_distance) <= 0.0001 and worker.entity_id < chosen.entity_id):
						chosen = worker
						best_distance = distance
			assigned_workers = [chosen] as Array[SkirmishUnitEntity]
			_world._emit_feedback(player_id, "Only one worker can chop each tree.", false)
	for worker: SkirmishUnitEntity in assigned_workers:
		_world._cancel_conversion_for_order(worker)
		_world._clear_auto_attack(worker.entity_id)
		_world._clear_command_layer(worker.entity_id)
		_world._drop_carried_sheep(worker)
		_world._worker_service.assign_gather(worker, node)
	return true


## Per-world-tick tree gatherer occupancy index (target id -> worker id or -1
## for multiple). Rebuilt once per _tick_units; invalidated before AI/order
## mutations so request-time queries fall back to the exact unit scan.
var _tick_tree_occupants: Dictionary = {}
var _tick_tree_occupants_valid: bool = false


func rebuild_tick_tree_occupants(units: Array[SkirmishUnitEntity]) -> void:
	_tick_tree_occupants.clear()
	_tick_tree_occupants_valid = true
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit):
			continue
		var state: UnitState = unit._state
		if state == null or not state._is_alive or not unit._is_worker_cached:
			continue
		var task: StringName = unit._task
		if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
			continue
		var target_id: int = unit._task_target_id
		if target_id <= 0:
			continue
		var existing: Variant = _tick_tree_occupants.get(target_id)
		if existing == null:
			_tick_tree_occupants[target_id] = unit.entity_id
		elif int(existing) != unit.entity_id:
			_tick_tree_occupants[target_id] = -1


func clear_tick_tree_occupants() -> void:
	_tick_tree_occupants_valid = false
	_tick_tree_occupants.clear()


func is_tree_work_occupied(node_entity_id: int, excluding_worker_id: int = 0) -> bool:
	if node_entity_id <= 0:
		return false
	if _tick_tree_occupants_valid and _tick_tree_occupants.has(node_entity_id):
		var occupant: int = int(_tick_tree_occupants[node_entity_id])
		if occupant > 0:
			if occupant == excluding_worker_id:
				return false
			var occ_unit: SkirmishUnitEntity = _world._entities.get(occupant) as SkirmishUnitEntity
			if (
				occ_unit != null and is_instance_valid(occ_unit)
				and occ_unit._state != null and occ_unit._state._is_alive
				and occ_unit._task_target_id == node_entity_id
				and (occ_unit._task == SkirmishUnitEntity.TASK_GATHER
					or occ_unit._task == SkirmishUnitEntity.TASK_DELIVER)
			):
				return true
		else:
			var ignored: Array[int] = []
			if excluding_worker_id > 0:
				ignored.append(excluding_worker_id)
			return _tree_worker_occupant_id(node_entity_id, ignored) != 0
	var ignored_list: Array[int] = []
	if excluding_worker_id > 0:
		ignored_list.append(excluding_worker_id)
	return _tree_worker_occupant_id(node_entity_id, ignored_list) != 0


func _tree_worker_occupant_id(node_entity_id: int, ignored_ids: Array[int]) -> int:
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if unit == null or not is_instance_valid(unit):
			continue
		var state: UnitState = unit._state
		if state == null or not state._is_alive or not unit._is_worker_cached:
			continue
		var task: StringName = unit._task
		if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
			continue
		if unit._task_target_id != node_entity_id:
			continue
		if not ignored_ids.is_empty() and ignored_ids.has(unit.entity_id):
			continue
		return unit.entity_id
	return 0


func can_plant_sapling(player_id: int, position: Vector3, ignored_worker_id: int = 0) -> Dictionary:
	var cost: Dictionary = TreePlantingRules.get_cost()
	if not _world._is_match_live():
		return {"ok": false, "reason": TreePlantingRules.REASON_MATCH_OVER, "message": "The match is over.", "cost": cost}
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_PLAYER, "message": "Unknown player.", "cost": cost}
	if not is_finite(position.x) or not is_finite(position.z):
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION, "cost": cost}
	var x: float = position.x
	var z: float = position.z
	var bounds: Rect2 = _world.get_bounds()
	var inset: float = TreePlantingRules.MIN_BOUNDS_INSET
	if bounds.size.x <= 0.0 or x < bounds.position.x + inset or x > bounds.end.x - inset or z < bounds.position.y + inset or z > bounds.end.y - inset:
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION, "cost": cost}
	if _world.is_water_position(x, z, 0.5) or _world._is_mountain_blocked(x, z, 0.6) or not _world._is_resource_position_dry(x, z):
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION, "cost": cost}
	var clearance: float = TreePlantingRules.MIN_ENTITY_CLEARANCE
	if _world.is_position_blocked_by_building(x, z, clearance) or _world.is_position_blocked_by_wall(x, z, clearance) or _world.is_position_blocked_by_natural_obstacle(x, z, 0.75):
		return {"ok": false, "reason": TreePlantingRules.REASON_POSITION_BLOCKED, "message": TreePlantingRules.FEEDBACK_POSITION_BLOCKED, "cost": cost}
	var too_close_result: Dictionary = {"ok": false, "reason": TreePlantingRules.REASON_TOO_CLOSE, "message": TreePlantingRules.FEEDBACK_TOO_CLOSE, "cost": cost}
	var sapling_count: int = 0
	for node: ResourceNodeEntity in _world.get_resource_nodes():
		if node == null or not is_instance_valid(node):
			continue
		if node.is_sapling() and int(_world._sapling_planters.get(node.entity_id, 0)) == player_id:
			sapling_count += 1
		var node_dist: float = Vector2(x - node.position.x, z - node.position.z).length()
		var required: float = TreePlantingRules.MIN_SAPLING_SPACING if node.is_sapling() else clearance + maxf(node.get_blocking_radius(), 0.0)
		if node_dist < required:
			return too_close_result
	if sapling_count >= TreePlantingRules.MAX_SAPLINGS_PER_PLAYER:
		return {"ok": false, "reason": TreePlantingRules.REASON_SAPLING_LIMIT, "message": TreePlantingRules.get_limit_feedback(), "cost": cost}
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit):
			continue
		if ignored_worker_id > 0 and unit.entity_id == ignored_worker_id:
			continue
		if unit.is_alive() and not unit.is_naval() and Vector2(x - unit.position.x, z - unit.position.z).length() < clearance:
			return too_close_result
	for building: BuildingEntity in _world._building_entities:
		if not is_instance_valid(building):
			continue
		if building.is_alive():
			var footprint: Vector2 = building.definition.footprint if building.definition != null else Vector2(2.2, 2.2)
			if Vector2(x - building.position.x, z - building.position.z).length() < footprint.length() * 0.5 + clearance:
				return too_close_result
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(cost):
		return {"ok": false, "reason": TreePlantingRules.REASON_NOT_ENOUGH_RESOURCES, "message": TreePlantingRules.get_not_enough_feedback(), "cost": cost}
	var species: StringName = TreePlantingRules.species_for_position(Vector3(x, 0.0, z))
	return {"ok": true, "reason": &"ok", "message": "Ready to plant.", "cost": cost, "variant": species, "position": Vector3(x, _world._ground_height_at(x, z), z)}


func request_plant_sapling(player_id: int, position: Vector3, worker_ids: Array[int] = []) -> Dictionary:
	var cost: Dictionary = TreePlantingRules.get_cost()
	if not _world._is_match_live():
		return {"ok": false, "reason": TreePlantingRules.REASON_MATCH_OVER, "message": "The match is over.", "cost": cost}
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_PLAYER, "message": "Unknown player.", "cost": cost}
	var workers: Array[SkirmishUnitEntity] = _world._collect_owned_workers(player_id, worker_ids)
	if workers.is_empty():
		var no_worker_msg: String = TreePlantingRules.get_no_worker_feedback()
		_world._emit_feedback(player_id, no_worker_msg, true)
		return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": no_worker_msg, "cost": cost}
	for worker: SkirmishUnitEntity in workers:
		if worker.is_naval():
			var naval_msg: String = TreePlantingRules.get_no_land_worker_feedback()
			_world._emit_feedback(player_id, naval_msg, true)
			return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": naval_msg, "cost": cost}
	var ground_target := Vector3(position.x, 0.0, position.z)
	var chosen: SkirmishUnitEntity = _world._nearest_unit_to_position(workers, ground_target)
	if chosen == null:
		var missing_msg: String = TreePlantingRules.get_no_worker_feedback()
		_world._emit_feedback(player_id, missing_msg, true)
		return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": missing_msg, "cost": cost}
	var validation: Dictionary = can_plant_sapling(player_id, position, chosen.entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation.get("reason", &"") as StringName
		var message: String = str(validation.get("message", TreePlantingRules.FEEDBACK_INVALID_POSITION))
		if reason != TreePlantingRules.REASON_MATCH_OVER and reason != TreePlantingRules.REASON_INVALID_PLAYER:
			_world._emit_feedback(player_id, message, true)
		return validation.duplicate(true)
	var planting_pos: Vector3 = validation.get("position", position) as Vector3
	var species: StringName = validation.get("variant", &"pine") as StringName
	_world._cancel_conversion_for_order(chosen)
	_world._clear_auto_attack(chosen.entity_id)
	_world._clear_command_layer(chosen.entity_id)
	_world._drop_carried_sheep(chosen)
	_world._worker_service.assign_plant(chosen, planting_pos)
	var heading_text: String = TreePlantingRules.get_heading_feedback()
	_world._emit_feedback(player_id, heading_text, false)
	return {
		"ok": true, "reason": &"ok", "message": heading_text, "cost": validation.get("cost", cost),
		"variant": species, "position": planting_pos, "worker_id": chosen.entity_id, "pending": true,
	}


func complete_sapling_planting(unit: SkirmishUnitEntity, position: Vector3) -> Dictionary:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": TreePlantingRules.get_no_worker_feedback()}
	var player_id: int = unit.owner_player_id
	if not _world._is_match_live():
		return {"ok": false, "reason": TreePlantingRules.REASON_MATCH_OVER, "message": "The match is over."}
	if not unit.is_worker() or unit.is_naval() or not _world.is_active_player(player_id):
		return {"ok": false, "reason": TreePlantingRules.REASON_NO_WORKER, "message": TreePlantingRules.get_no_worker_feedback()}
	if not position.is_finite() or _world._planar_distance_xz(unit.position, position) > TreePlantingRules.WORKER_REACH + 0.2:
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION}
	var cost: Dictionary = TreePlantingRules.get_cost()
	var validation: Dictionary = can_plant_sapling(player_id, position, unit.entity_id)
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation.get("reason", &"") as StringName
		var message: String = str(validation.get("message", TreePlantingRules.FEEDBACK_INVALID_POSITION))
		if reason != TreePlantingRules.REASON_MATCH_OVER and reason != TreePlantingRules.REASON_INVALID_PLAYER:
			_world._emit_feedback(player_id, message, true)
		return validation.duplicate(true)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.spend_cost(cost):
		_world._emit_feedback(player_id, TreePlantingRules.get_not_enough_feedback(), true)
		return {"ok": false, "reason": TreePlantingRules.REASON_NOT_ENOUGH_RESOURCES, "message": TreePlantingRules.get_not_enough_feedback(), "cost": cost}
	var ground_position: Vector3 = validation.get("position", position) as Vector3
	var species: StringName = validation.get("variant", &"pine") as StringName
	var sapling: ResourceNodeEntity = _world._spawn_resource_node(&"sapling", 0, Vector2(ground_position.x, ground_position.z), species)
	if sapling == null:
		inventory.refund_cost(cost)
		return {"ok": false, "reason": TreePlantingRules.REASON_INVALID_POSITION, "message": TreePlantingRules.FEEDBACK_INVALID_POSITION, "cost": cost}
	sapling.set_owner_player_id(0)
	_world._sapling_planters[sapling.entity_id] = player_id
	var feedback_text: String = TreePlantingRules.get_planted_feedback(TreePlantingRules.FOOD_COST)
	_world._emit_feedback(player_id, feedback_text, false)
	_world.sapling_planted.emit(sapling.entity_id, sapling.position, species)
	EventBus.publish(&"sapling_planted", {
		"node_id": sapling.entity_id, "owner_player_id": sapling.get_owner_player_id(),
		"planter_player_id": player_id,
		"variant": species, "position": sapling.position,
	})
	return {
		"ok": true, "reason": &"ok", "message": feedback_text, "cost": cost,
		"entity_id": sapling.entity_id, "variant": species,
		"position": sapling.position, "owner_player_id": 0, "planter_player_id": player_id,
	}


func request_assign_build(player_id: int, worker_ids: Array[int], building_entity_id: int) -> bool:
	if not _world._is_match_live():
		return false
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return false
	if building.is_constructed():
		_world._emit_feedback(player_id, "That building is already complete.", true)
		return false
	var workers: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, worker_ids)
	if workers.is_empty():
		return false
	for worker: SkirmishUnitEntity in workers:
		if not worker.is_worker():
			_world._emit_feedback(player_id, "Only workers can construct buildings.", true)
			return false
		if worker.definition != null and worker.definition.is_naval():
			_world._emit_feedback(player_id, "Ships cannot construct buildings.", true)
			return false
	for worker: SkirmishUnitEntity in workers:
		_world._cancel_conversion_for_order(worker)
		_world._clear_auto_attack(worker.entity_id)
		_world._clear_command_layer(worker.entity_id)
		_world._drop_carried_sheep(worker)
		_world._worker_service.assign_build(worker, building)
	return true


func request_work_field(player_id: int, worker_ids: Array[int], building_entity_id: int) -> bool:
	if not _world._is_match_live():
		return false
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return false
	if not building.is_constructed() or not building.is_field():
		return false
	var field_state: FieldState = building.get_field_state()
	if field_state == null:
		return false
	if field_state.is_renewing():
		_world._emit_feedback(player_id, "The field is being replanted.", true)
		return false
	if not field_state.is_ready():
		_world._emit_feedback(player_id, "The field is exhausted: %d wood is needed to replant it." % field_state.get_renew_wood_cost(), true)
		return false
	var workers: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, worker_ids)
	if workers.is_empty():
		return false
	for worker: SkirmishUnitEntity in workers:
		if not worker.is_worker():
			_world._emit_feedback(player_id, "Only workers can tend fields.", true)
			return false
		if worker.definition != null and worker.definition.is_naval():
			_world._emit_feedback(player_id, "Ships cannot tend fields.", true)
			return false
	for worker: SkirmishUnitEntity in workers:
		_world._cancel_conversion_for_order(worker)
		_world._clear_auto_attack(worker.entity_id)
		_world._clear_command_layer(worker.entity_id)
		_world._drop_carried_sheep(worker)
		_world._worker_service.assign_field(worker, building)
	return true


func request_set_rally_point(
	player_id: int, building_ids: Array[int], position: Vector3
) -> Dictionary:
	if not _world._is_match_live():
		return SkirmishWorld._request_result(false, &"match_inactive", "The match is not running.")
	if building_ids.is_empty():
		return SkirmishWorld._request_result(false, &"no_buildings", "Select a production building first.")
	if not position.is_finite():
		return SkirmishWorld._request_result(false, &"invalid_position", "Cannot set a rally point there.")
	var bounds: Rect2 = _world.get_bounds()
	if not bounds.has_point(Vector2(position.x, position.z)):
		return SkirmishWorld._request_result(false, &"out_of_bounds", "Rally point is outside the battlefield.")
	var buildings: Array[BuildingEntity] = []
	var naval_producer: bool = false
	for building_id: int in building_ids:
		var building: BuildingEntity = _world.get_building_by_id(building_id)
		if building == null or not is_instance_valid(building) or not building.is_alive():
			return SkirmishWorld._request_result(false, &"invalid_building", "That building is no longer available.")
		if building.owner_player_id != player_id:
			return SkirmishWorld._request_result(false, &"not_owned", "You can only set rally points for your own buildings.")
		if not building.is_constructed():
			return SkirmishWorld._request_result(false, &"not_constructed", "Finish construction before setting a rally point.")
		if building.definition == null or building.definition.trains.is_empty():
			return SkirmishWorld._request_result(
				false, &"not_production", "%s does not train units." % building.get_display_name()
			)
		if buildings.is_empty():
			naval_producer = _is_naval_producer(building.definition)
		elif _is_naval_producer(building.definition) != naval_producer:
			return SkirmishWorld._request_result(
				false, &"mixed_producers", "Select land or naval production buildings, not both."
			)
		buildings.append(building)
	var resolved: Vector3 = Vector3.INF
	if naval_producer:
		if not _world.is_naval_water_position(position.x, position.z, SkirmishWorld.SHIP_WATER_MARGIN):
			return SkirmishWorld._request_result(false, &"naval_rally_needs_water", "Ships need a rally point on open water.")
		resolved = Vector3(position.x, _world.get_water_level(), position.z)
	else:
		var land_x: float = clampf(
			position.x, bounds.position.x + SkirmishWorld.MOVE_BOUNDS_INSET, bounds.end.x - SkirmishWorld.MOVE_BOUNDS_INSET
		)
		var land_z: float = clampf(
			position.z, bounds.position.y + SkirmishWorld.MOVE_BOUNDS_INSET, bounds.end.y - SkirmishWorld.MOVE_BOUNDS_INSET
		)
		resolved = Vector3(land_x, _world._ground_height_at(land_x, land_z), land_z)
	var stored_ids: Array[int] = []
	for building: BuildingEntity in buildings:
		_world._rally_points[building.entity_id] = resolved
		stored_ids.append(building.entity_id)
		_world.rally_point_changed.emit(building.entity_id, resolved)
	var message: String = "Rally point set."
	if stored_ids.size() > 1:
		message = "Rally point set for %d buildings." % stored_ids.size()
	elif naval_producer:
		message = "Rally point set on water."
	return {
		"ok": true,
		"reason": &"",
		"message": message,
		"building_ids": stored_ids,
		"position": resolved,
		"naval": naval_producer,
	}


func has_rally_point(building_id: int) -> bool:
	return _world._rally_points.has(building_id)


func get_rally_point(building_id: int) -> Vector3:
	var raw: Variant = _world._rally_points.get(building_id)
	if raw is Vector3:
		return raw as Vector3
	return Vector3.INF


func clear_rally_point(building_id: int) -> void:
	if not _world._rally_points.has(building_id):
		return
	_world._rally_points.erase(building_id)
	_world.rally_point_changed.emit(building_id, Vector3.INF)


func request_deliver_resources(
	player_id: int, worker_ids: Array[int], building_id: int
) -> Dictionary:
	if not _world._is_match_live():
		return SkirmishWorld._request_result(false, &"match_inactive", "The match is not running.")
	var building: BuildingEntity = _world.get_building_by_id(building_id)
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return SkirmishWorld._request_result(false, &"invalid_building", "That drop-off building is no longer available.")
	if building.owner_player_id != player_id:
		return SkirmishWorld._request_result(false, &"not_owned", "You can only deliver to your own buildings.")
	if not building.is_constructed():
		return SkirmishWorld._request_result(false, &"not_constructed", "Finish construction before delivering there.")
	if worker_ids.is_empty():
		return SkirmishWorld._request_result(false, &"no_workers", "Select your own Workers first.")
	var workers: Array[SkirmishUnitEntity] = []
	for worker_id: int in worker_ids:
		var worker: SkirmishUnitEntity = _world.get_unit_by_id(worker_id)
		if worker == null or not is_instance_valid(worker) or not worker.is_alive():
			return SkirmishWorld._request_result(false, &"invalid_worker", "That Worker is no longer available.")
		if worker.owner_player_id != player_id:
			return SkirmishWorld._request_result(false, &"not_owned", "You can only command your own Workers.")
		if not worker.is_worker():
			return SkirmishWorld._request_result(false, &"not_worker", "Only Workers can deliver resources.")
		workers.append(worker)
	var carrying: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in workers:
		if worker.get_carried_amount() <= 0:
			continue
		if worker.is_trader_worker() and not _world.can_trader_deliver_to(building):
			return SkirmishWorld._request_result(
				false, &"trader_requires_market", SkirmishWorld.TRADER_REQUIRES_MARKET_MESSAGE
			)
		carrying.append(worker)
	if carrying.is_empty():
		if building.definition == null or building.definition.dropoff_kinds.is_empty():
			return SkirmishWorld._request_result(
				false, &"not_dropoff", "%s does not accept resources." % building.get_display_name()
			)
		return SkirmishWorld._request_result(false, &"nothing_carried", "Those Workers are not carrying any resources.")
	if building.definition == null or building.definition.dropoff_kinds.is_empty():
		return SkirmishWorld._request_result(
			false, &"not_dropoff", "%s does not accept resources." % building.get_display_name()
		)
	var cargo: Dictionary = {}
	for worker: SkirmishUnitEntity in carrying:
		var amount: int = worker.get_carried_amount()
		var kind: StringName = worker.get_carried_kind()
		if not building.definition.accepts_dropoff(kind):
			return SkirmishWorld._request_result(
				false, &"incompatible_cargo",
				"%s does not accept %s." % [building.get_display_name(), _resource_kind_label(kind)]
			)
		cargo[kind] = int(cargo.get(kind, 0)) + amount
	var commanded_ids: Array[int] = []
	var total: int = 0
	for worker: SkirmishUnitEntity in carrying:
		var resume_target_id: int = 0
		var task: StringName = worker.get_worker_task()
		if (
			task == SkirmishUnitEntity.TASK_GATHER
			or task == SkirmishUnitEntity.TASK_DELIVER
			or task == SkirmishUnitEntity.TASK_BUILD
		):
			resume_target_id = worker.get_task_target_id()
		_world._cancel_conversion_for_order(worker)
		_world._clear_auto_attack(worker.entity_id)
		_world._clear_command_layer(worker.entity_id)
		_world._drop_carried_sheep(worker)
		_world._worker_service.assign_deliver(worker, building, resume_target_id)
		commanded_ids.append(worker.entity_id)
		total += worker.get_carried_amount()
	var message: String = "Workers delivering %d resources to %s." % [total, building.get_display_name()]
	if cargo.size() == 1:
		var only_kind: StringName = StringName(str(cargo.keys()[0]))
		message = "Workers delivering %d %s to %s." % [
			total, _resource_kind_label(only_kind), building.get_display_name()
		]
	return {
		"ok": true,
		"reason": &"",
		"message": message,
		"worker_ids": commanded_ids,
		"cargo": cargo,
		"dropoff_id": building.entity_id,
		"delivered": 0,
	}


func _is_naval_producer(definition: BuildingDefinition) -> bool:
	if definition == null or definition.trains.is_empty():
		return false
	for unit_id: StringName in definition.trains:
		var unit_definition: UnitDefinition = _world.get_unit_definition(unit_id)
		if unit_definition == null or not unit_definition.is_naval():
			return false
	return true


func _resource_kind_label(kind: StringName) -> String:
	return String(SkirmishWorld.RESOURCE_KIND_LABELS.get(kind, String(kind)))


func _apply_rally_point_to_unit(unit: SkirmishUnitEntity, building: BuildingEntity) -> bool:
	if unit == null or building == null or not unit.is_alive():
		return false
	if not _world._rally_points.has(building.entity_id):
		return false
	var point: Vector3 = _world._rally_points[building.entity_id] as Vector3
	if not point.is_finite() or not _world.get_bounds().has_point(Vector2(point.x, point.z)):
		return false
	if unit.definition != null and unit.definition.is_naval():
		if not _world.is_naval_water_position(point.x, point.z, SkirmishWorld.SHIP_WATER_MARGIN):
			return false
		var ship_target := Vector3(point.x, _world.get_water_level(), point.z)
		_world._order_unit_move_with_route(unit, ship_target, &"naval")
		return true
	var land_target := Vector3(point.x, _world._ground_height_at(point.x, point.z), point.z)
	_world._order_unit_move_with_route(unit, land_target, &"land")
	return true
