class_name World3BuildProductionService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (build_production_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null
## Cached solid building blocker arrays keyed by navigation blocker version.
var _solid_blocker_version: int = -1
var _solid_blockers: Array[BuildingEntity] = []
var _solid_obbs: Array = []
var _solid_obb_bounds: Array = []


func configure(world: SkirmishWorld) -> void:
	_world = world


func request_build(
	player_id: int,
	worker_ids: Array[int],
	building_id: StringName,
	position: Vector3,
	yaw: float = 0.0
) -> Dictionary:
	var validation: Dictionary = _world.can_place_building(player_id, building_id, position, true, yaw)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		var missing: Array[StringName] = []
		if validation.has("missing_prerequisites"):
			missing.assign(validation["missing_prerequisites"])
		_world._emit_feedback(player_id, _world._placement_error_message(reason, building_id, missing), true)
		var rejected: Dictionary = {"ok": false, "reason": reason, "building": null}
		if not missing.is_empty():
			rejected["missing_prerequisites"] = missing
		return rejected
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	var workers: Array[SkirmishUnitEntity] = _world._collect_owned_workers(player_id, worker_ids)
	if workers.is_empty():
		_world._emit_feedback(player_id, "Select at least one worker to build.", true)
		return {"ok": false, "reason": &"no_worker", "building": null}
	for worker: SkirmishUnitEntity in workers:
		if worker.definition != null and worker.definition.is_naval():
			_world._emit_feedback(player_id, "Ships cannot construct buildings.", true)
			return {"ok": false, "reason": &"no_worker", "building": null}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	var placement_cost: Dictionary = _world._cost_snapshot(definition.get_cost())
	if inventory == null or not inventory.spend_cost(placement_cost):
		return {"ok": false, "reason": &"not_enough_resources", "building": null}
	var placed_position: Vector3 = validation.get("position", position) as Vector3
	var placed_yaw: float = float(validation.get("yaw", 0.0))
	var building: BuildingEntity = _world._spawn_building(player_id, building_id, placed_position, false, placed_yaw)
	if building == null:
		inventory.refund_cost(placement_cost)
		return {"ok": false, "reason": &"unknown_building", "building": null}
	_world._building_placement_costs[building.entity_id] = placement_cost.duplicate(true)
	for worker: SkirmishUnitEntity in workers:
		_world._clear_auto_attack(worker.entity_id)
		_world._clear_command_layer(worker.entity_id)
		_world._drop_carried_sheep(worker)
		_world._worker_service.assign_build(worker, building)
	_world._emit_feedback(player_id, "Construction site placed: %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok", "building": building}


func _resolve_wall_line_yaws(
	definition: BuildingDefinition, positions: Array[Vector3], yaws: Array
) -> Array[float]:
	if definition != null and not WallLinePlanner.is_chainable(definition):
		return []
	var resolved: Array[float] = []
	for index: int in range(positions.size()):
		if index < yaws.size():
			var raw_yaw: Variant = yaws[index]
			if raw_yaw is float or raw_yaw is int:
				resolved.append(WallLinePlanner.normalize_free_yaw(float(raw_yaw)))
				continue
		var position: Vector3 = positions[index]
		var line_yaw: float = 0.0
		var has_direction: bool = false
		if index > 0:
			var prev: Vector3 = positions[index - 1]
			var to_current := Vector2(position.x - prev.x, position.z - prev.z)
			if to_current.length_squared() > 0.0001:
				line_yaw = WallLinePlanner.get_free_yaw_for_direction(to_current)
				has_direction = true
		if not has_direction and index + 1 < positions.size():
			var next: Vector3 = positions[index + 1]
			var to_next := Vector2(next.x - position.x, next.z - position.z)
			if to_next.length_squared() > 0.0001:
				line_yaw = WallLinePlanner.get_free_yaw_for_direction(to_next)
		resolved.append(WallLinePlanner.normalize_free_yaw(line_yaw))
	return resolved


func request_build_wall_line(
	player_id: int,
	worker_ids: Array[int],
	building_id: StringName,
	positions: Array[Vector3],
	yaws: Array = []
) -> Dictionary:
	var result: Dictionary = {
		"ok": false, "reason": &"no_positions", "building_id": building_id,
		"placed": [] as Array[BuildingEntity], "placed_count": 0, "skipped": 0, "spent": {},
	}
	if positions.is_empty():
		_world._emit_feedback(player_id, "Drag across the ground to plan a wall line.", true)
		return result
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if definition == null or not WallLinePlanner.is_chainable(definition):
		result.reason = &"not_wall"
		_world._emit_feedback(player_id, "Only walls can be placed as a line.", true)
		return result
	var workers: Array[SkirmishUnitEntity] = _world._collect_owned_workers(player_id, worker_ids)
	if workers.is_empty():
		result.reason = &"no_worker"
		_world._emit_feedback(player_id, "Select at least one worker to build.", true)
		return result
	for worker: SkirmishUnitEntity in workers:
		if worker.definition != null and worker.definition.is_naval():
			result.reason = &"no_worker"
			_world._emit_feedback(player_id, "Ships cannot construct buildings.", true)
			return result
	var early: Dictionary = _world.can_build_building(player_id, building_id, false)
	if not bool(early["ok"]):
		var early_reason: StringName = StringName(early.get("reason", &"blocked"))
		var early_missing: Array[StringName] = []
		if early.has("missing_prerequisites"):
			early_missing.assign(early["missing_prerequisites"])
		result.reason = early_reason
		_world._emit_feedback(player_id, _world._placement_error_message(early_reason, building_id, early_missing), true)
		if not early_missing.is_empty():
			result["missing_prerequisites"] = early_missing
		return result
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	var cost: Dictionary = definition.get_cost()
	var placed_sites: Array[BuildingEntity] = []
	var spent: Dictionary = {}
	var last_reason: StringName = &"blocked"
	var stopped_for_resources: bool = false
	var limit: int = mini(positions.size(), SkirmishWorld.MAX_WALL_LINE_SEGMENTS)
	# Free-angle walls keep their exact requested centers and full yaws; there
	# is no tile snapping or cell-adjacency requirement.
	var free_positions: Array[Vector3] = []
	for raw_position: Vector3 in positions:
		free_positions.append(BuildGrid.snap_for_definition(definition, raw_position))
	var resolved_yaws: Array[float] = _resolve_wall_line_yaws(definition, free_positions, yaws)
	# Snap line endpoints/segments against walls/gates/defensive towers that
	# already existed before this batch (not against sibling segments
	# mid-batch: the planner already spaces those gap-free).
	var snap_descriptors: Array = _world.get_wall_snap_descriptors()
	for index: int in range(limit):
		var position: Vector3 = free_positions[index]
		var segment_yaw: float = resolved_yaws[index] if index < resolved_yaws.size() else 0.0
		var validation: Dictionary = _world.can_place_building(
			player_id, building_id, position, true, segment_yaw, false, snap_descriptors
		)
		if not bool(validation["ok"]):
			last_reason = StringName(validation.get("reason", &"blocked"))
			if last_reason == &"not_enough_resources":
				stopped_for_resources = true
				break
			# Ignore failing wall tiles (blocked/occupied/out-of-bounds/too
			# close) and continue placing every buildable segment in the drag.
			continue
		if inventory == null or not inventory.spend_cost(cost):
			last_reason = &"not_enough_resources"
			stopped_for_resources = true
			break
		var placed_position: Vector3 = validation.get("position", position) as Vector3
		var building: BuildingEntity = _world._spawn_building(
			player_id, building_id, placed_position, false, float(validation.get("yaw", segment_yaw))
		)
		if building == null:
			inventory.refund_cost(cost)
			last_reason = &"unknown_building"
			break
		_world._building_placement_costs[building.entity_id] = _world._cost_snapshot(cost)
		for worker: SkirmishUnitEntity in workers:
			_world._clear_auto_attack(worker.entity_id)
			_world._drop_carried_sheep(worker)
		if placed_sites.size() < workers.size():
			var builder: SkirmishUnitEntity = workers[placed_sites.size() % workers.size()]
			_world._worker_service.assign_build(builder, building)
		placed_sites.append(building)
		_accumulate_spent_cost(spent, cost)
	result["placed"] = placed_sites
	result["placed_count"] = placed_sites.size()
	result["skipped"] = positions.size() - placed_sites.size()
	result["spent"] = spent
	if placed_sites.is_empty():
		result.reason = last_reason
		var failure: String = _world._placement_error_message(last_reason, building_id, [] as Array[StringName])
		if last_reason == &"blocked":
			failure = SkirmishHudFormat.describe_reason(&"blocked")
		_world._emit_feedback(player_id, failure, true)
		return result
	for worker_index: int in range(workers.size()):
		var worker: SkirmishUnitEntity = workers[worker_index]
		var queue: Array[int] = []
		var cursor: int = worker_index
		while cursor < placed_sites.size():
			queue.append(placed_sites[cursor].entity_id)
			cursor += workers.size()
		if queue.size() > 1:
			_world._wall_chain_queues[worker.entity_id] = queue
		else:
			_world._wall_chain_queues.erase(worker.entity_id)
	var summary: String = "Wall line placed: %d segment%s" % [
		placed_sites.size(), "" if placed_sites.size() == 1 else "s",
	]
	var not_placed: int = positions.size() - placed_sites.size()
	if not_placed > 0:
		summary += " (%d not placed)" % not_placed
	if stopped_for_resources:
		summary += " — out of resources"
	_world._emit_feedback(player_id, summary + ".", false)
	result["ok"] = true
	result["reason"] = &"ok"
	return result


func _accumulate_spent_cost(spent: Dictionary, cost: Dictionary) -> void:
	for raw_key: Variant in cost.keys():
		var amount: int = int(cost[raw_key])
		if amount <= 0:
			continue
		spent[raw_key] = int(spent.get(raw_key, 0)) + amount


func _collect_builders_of(building_entity_id: int) -> Array[SkirmishUnitEntity]:
	var builders: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit):
			continue
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_BUILD and unit.get_task_target_id() == building_entity_id:
			builders.append(unit)
	return builders


func _continue_wall_chains(workers: Array[SkirmishUnitEntity], completed_id: int) -> void:
	if workers.is_empty() or _world._wall_chain_queues.is_empty():
		return
	for worker: SkirmishUnitEntity in workers:
		if worker == null or not worker.is_alive():
			continue
		var raw_queue: Variant = _world._wall_chain_queues.get(worker.entity_id)
		if not (raw_queue is Array):
			continue
		var queue: Array = raw_queue as Array
		if not queue.is_empty() and int(queue[0]) == completed_id:
			queue.pop_front()
		var assigned: bool = false
		while not queue.is_empty():
			var next_id: int = int(queue[0])
			var site: BuildingEntity = _world.get_building_by_id(next_id)
			if (
				site != null and site.is_alive() and not site.is_constructed()
				and site.owner_player_id == worker.owner_player_id
			):
				_world._worker_service.assign_build(worker, site)
				assigned = true
				break
			queue.pop_front()
		if not assigned:
			_world._wall_chain_queues.erase(worker.entity_id)


func _definition_blocks_land_units(definition: BuildingDefinition) -> bool:
	if definition == null:
		return false
	# Bridges are walked over by land units; only ships are blocked.
	return not definition.requires_water and not definition.is_field() and not definition.is_bridge


func _building_blocks_land_units(building: BuildingEntity) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not building.is_alive():
		return false
	var definition: BuildingDefinition = building.definition
	if definition == null:
		return false
	if definition.is_ditch:
		# Ditch construction sites and completed earthworks always block land
		# (until a completed bridge deck covers them).
		return true
	if definition.is_bridge:
		# Bridge construction sites block land until completion; completed
		# bridges become walkable decks.
		return not building.is_constructed()
	if not _definition_blocks_land_units(definition):
		return false
	if not building.is_constructed():
		# Fresh ordinary/wall/gate sites are solid immediately.
		return true
	if definition.blocks_movement:
		if definition.is_gate and _world.is_gate_open(building.entity_id):
			return false
		if not SiegeRules.blocks_movement(
			definition, building.get_health(), building.get_max_health()
		):
			return false
	return true


func _push_units_out_of_completed_wall(wall: BuildingEntity) -> void:
	if wall == null or not is_instance_valid(wall) or wall.definition == null:
		return
	if not _building_blocks_land_units(wall):
		return
	_ensure_solid_blocker_cache()
	_push_overlapping_units_out(_solid_blockers, _solid_obbs, _solid_obb_bounds)


func _collect_solid_blockers() -> Array[BuildingEntity]:
	var blockers: Array[BuildingEntity] = []
	for building: BuildingEntity in _world._navigation.building_blockers():
		if is_instance_valid(building):
			blockers.append(building)
	for building: BuildingEntity in _world._navigation.wall_blockers():
		if is_instance_valid(building):
			blockers.append(building)
	for building: BuildingEntity in _world._navigation.ditch_blockers():
		if is_instance_valid(building):
			blockers.append(building)
	return blockers


func _ensure_solid_blocker_cache() -> void:
	_world._ensure_building_blocker_caches()
	var version: int = _world._navigation.blocker_version()
	if _solid_blocker_version == version:
		return
	_solid_blocker_version = version
	_solid_blockers.clear()
	_solid_obbs.clear()
	_solid_obb_bounds.clear()
	var blockers: Array[BuildingEntity] = _collect_solid_blockers()
	var broad_reach: float = SkirmishWorld.UNIT_BODY_RADIUS + 0.06
	for building: BuildingEntity in blockers:
		_solid_blockers.append(building)
		var obb: Dictionary = _world.get_building_obb(building)
		_solid_obbs.append(obb)
		_solid_obb_bounds.append(FootprintCollision.obb_bounds(obb).grow(broad_reach))


func _push_overlapping_units_out(
	blockers: Array[BuildingEntity],
	obbs: Array = [],
	obb_bounds: Array = []
) -> void:
	if blockers.is_empty():
		return
	# Build each blocker OBB/AABB once per tick instead of once per unit pair
	# (8p ~120 units x ~30 blockers used to rebuild OBB dictionaries every tick).
	if obbs.size() != blockers.size() or obb_bounds.size() != blockers.size():
		obbs = []
		obb_bounds = []
		var broad_reach: float = SkirmishWorld.UNIT_BODY_RADIUS + 0.06
		for building: BuildingEntity in blockers:
			var obb: Dictionary = _world.get_building_obb(building)
			obbs.append(obb)
			obb_bounds.append(FootprintCollision.obb_bounds(obb).grow(broad_reach))
	var near_units: Dictionary = {}
	for bound_index: int in range(obb_bounds.size()):
		var bound_rect: Rect2 = obb_bounds[bound_index] as Rect2
		for unit: SkirmishUnitEntity in _world._unit_spacing.collect_land_units_in_rect(bound_rect):
			if is_instance_valid(unit) and unit.is_alive():
				near_units[unit.entity_id] = unit
	if near_units.is_empty():
		return
	for raw_unit: Variant in near_units.values():
		var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
		if _push_unit_out_of_solid_buildings(unit, blockers, obbs, obb_bounds):
			_world.snap_unit_to_ground(unit)


func _resolve_units_inside_solid_buildings() -> void:
	_ensure_solid_blocker_cache()
	if _solid_blockers.is_empty():
		return
	# Fast reject when no living land unit can touch any blocker footprint.
	if _world._unit_spacing.has_land_unit_bounds():
		var unit_bounds: Rect2 = _world._unit_spacing.get_land_bounds().grow(
			SkirmishWorld.UNIT_BODY_RADIUS
		)
		var near_any: bool = false
		for blocker_bounds: Rect2 in _solid_obb_bounds:
			if blocker_bounds.intersects(unit_bounds):
				near_any = true
				break
		if not near_any:
			return
	_push_overlapping_units_out(_solid_blockers, _solid_obbs, _solid_obb_bounds)


func _push_unit_out_of_solid_buildings(
	unit: SkirmishUnitEntity, blockers: Array[BuildingEntity],
	obbs: Array = [], obb_bounds: Array = []
) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	var margin: float = SkirmishWorld.UNIT_BODY_RADIUS + 0.05
	var point := Vector2(unit.global_position.x, unit.global_position.z)
	var current: Vector2 = point
	var moved: bool = false
	var use_cache: bool = obbs.size() == blockers.size() and obb_bounds.size() == blockers.size()
	for _iteration: int in range(3):
		var overlapping: BuildingEntity = null
		for index: int in range(blockers.size()):
			var building: BuildingEntity = blockers[index]
			if not is_instance_valid(building):
				continue
			var obb: Dictionary
			if use_cache:
				if not (obb_bounds[index] as Rect2).has_point(current):
					continue
				obb = obbs[index] as Dictionary
			else:
				obb = _world.get_building_obb(building)
			if (
				building.definition != null and building.definition.is_ditch
				and _world.is_position_on_bridge_deck(current.x, current.y, margin)
			):
				# Completed wooden bridge decks are walkable over ditch blockers;
				# never push a unit off the deck because of the ditch underneath.
				continue
			if FootprintCollision.circle_overlap(obb, current, margin):
				overlapping = building
				break
		if overlapping == null:
			break
		var pushed: Vector2 = _nearest_free_building_exit(
			current, overlapping, blockers, margin
		)
		if pushed.distance_squared_to(current) <= 0.000001:
			break
		current = pushed
		moved = true
	if not moved:
		return false
	unit.global_position.x = current.x
	unit.global_position.z = current.y
	return true


func _nearest_free_building_exit(
	point: Vector2, primary: BuildingEntity, blockers: Array[BuildingEntity], margin: float
) -> Vector2:
	var obb: Dictionary = _world.get_building_obb(primary)
	var bounds: Rect2 = _world.get_bounds().grow(-SkirmishWorld.MOVE_BOUNDS_INSET)
	for candidate: Vector2 in FootprintCollision.push_out_candidates(obb, point, margin):
		if bounds.size.x > 0.0 and not bounds.has_point(candidate):
			continue
		var blocked: bool = false
		for other: BuildingEntity in blockers:
			if other == primary or not is_instance_valid(other):
				continue
			if FootprintCollision.circle_overlap(_world.get_building_obb(other), candidate, margin):
				blocked = true
				break
		if not blocked:
			return candidate
	return FootprintCollision.push_point_out(obb, point, margin)


func _attack_blocked_by_siege_requirement(attacker_def: Variant, target: Node3D) -> bool:
	if not (target is BuildingEntity):
		return false
	var building: BuildingEntity = target as BuildingEntity
	if building.definition == null or not SiegeRules.requires_siege_attacker(building.definition):
		return false
	return not SiegeRules.is_siege_attacker(attacker_def)


func can_attack_target(player_id: int, unit_ids: Array[int], target_entity_id: int) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over", "message": "The match is over.", "unit_ids": [] as Array[int], "skipped": 0}
	var target: Node3D = _world.get_entity_by_id(target_entity_id)
	if not _world._is_enemy_attack_target(target, player_id):
		return {
			"ok": false, "reason": &"invalid_target",
			"message": "Select an enemy unit, building or wild animal to attack.",
			"unit_ids": [] as Array[int], "skipped": 0,
		}
	if _world.is_fog_enabled() and not _world.is_entity_visible_to(player_id, target):
		return {
			"ok": false, "reason": &"hidden", "message": "Target is hidden by fog of war.",
			"unit_ids": [] as Array[int], "skipped": 0,
		}
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, unit_ids)
	if units.is_empty():
		return {"ok": false, "reason": &"no_units", "message": "Select at least one unit.", "unit_ids": [] as Array[int], "skipped": 0}
	var siege_only_target: bool = (
		target is BuildingEntity and (target as BuildingEntity).definition != null
		and SiegeRules.requires_siege_attacker((target as BuildingEntity).definition)
	)
	var allowed_ids: Array[int] = []
	var skipped: int = 0
	for unit: SkirmishUnitEntity in units:
		if unit.definition == null or not SiegeRules.is_siege_attacker(unit.definition):
			if siege_only_target:
				skipped += 1
				continue
		allowed_ids.append(unit.entity_id)
	if allowed_ids.is_empty():
		return {
			"ok": false, "reason": &"needs_siege", "message": SkirmishWorld.SIEGE_REQUIRED_MESSAGE,
			"unit_ids": allowed_ids, "skipped": skipped,
		}
	return {"ok": true, "reason": &"ok", "message": "", "unit_ids": allowed_ids, "skipped": skipped}


func request_attack(
	player_id: int, unit_ids: Array[int], target_entity_id: int, queued: bool = false
) -> bool:
	var check: Dictionary = can_attack_target(player_id, unit_ids, target_entity_id)
	if not bool(check.get("ok", false)):
		_world._emit_feedback(player_id, String(check.get("message", "Cannot attack that target.")), true)
		return false
	var target: Node3D = _world.get_entity_by_id(target_entity_id)
	if target == null:
		return false
	var allowed_ids: Array[int] = []
	allowed_ids.assign(check.get("unit_ids", [] as Array[int]))
	if queued:
		return _world._submit_queued_order(player_id, allowed_ids, {
			"type": OrderQueue.ORDER_ATTACK, "target_id": target_entity_id,
		})
	var units: Array[SkirmishUnitEntity] = _world._collect_owned_units(player_id, allowed_ids)
	if units.is_empty():
		return false
	for unit: SkirmishUnitEntity in units:
		_world._cancel_conversion_for_order(unit)
		_world._clear_auto_attack(unit.entity_id)
		_world._clear_command_layer(unit.entity_id)
		_world._blocked_attack_time.erase(unit.entity_id)
		_world._drop_carried_sheep(unit)
		unit.order_attack(target_entity_id)
	if int(check.get("skipped", 0)) > 0:
		_world._emit_feedback(player_id, SkirmishWorld.SIEGE_REQUIRED_MESSAGE, false)
	return true


func request_train(player_id: int, building_entity_id: int, unit_id: StringName) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_alive() or building.definition == null:
		return {"ok": false, "reason": &"not_constructed"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	var definition: UnitDefinition = _world.get_unit_definition(unit_id)
	if definition == null or not building.definition.trains.has(unit_id):
		return {"ok": false, "reason": &"cannot_train"}
	if not _world.is_unit_unlocked(player_id, unit_id):
		var lock_reason: StringName = _world._nation_lock_reason(player_id, unit_id)
		if lock_reason != &"":
			_world._emit_feedback(player_id, _world._placement_error_message(lock_reason, unit_id), true)
			return {"ok": false, "reason": lock_reason}
		_world._emit_feedback(player_id, _world._age_locked_message(unit_id), true)
		return {"ok": false, "reason": &"age_locked"}
	if definition.is_naval() and _world._find_naval_spawn_near_building(building) == Vector3.INF:
		_world._emit_feedback(player_id, "No space on water near the Dock.", true)
		return {"ok": false, "reason": &"no_spawn_space"}
	if _world._production_service.get_queue_length(building_entity_id) >= SkirmishProductionService.MAX_QUEUE_LENGTH:
		return {"ok": false, "reason": &"queue_full"}
	var population: Dictionary = _world.get_population(player_id)
	if int(population["used"]) + definition.population_cost > int(population["cap"]):
		_world._emit_feedback(player_id, "Population cap reached. Build more structures.", true)
		return {"ok": false, "reason": &"population_cap"}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	var cost: Dictionary = _world.get_unit_cost(player_id, unit_id)
	if inventory == null or not inventory.can_afford_cost(cost):
		_world._emit_feedback(player_id, "Not enough resources to train %s." % definition.display_name, true)
		return {"ok": false, "reason": &"not_enough_resources"}
	if not inventory.spend_cost(cost):
		return {"ok": false, "reason": &"not_enough_resources"}
	var duration: float = SkirmishTechBonuses.apply_train_time_multiplier(
		definition.train_time_seconds, _world.get_effects(player_id)
	)
	_world._production_service.enqueue(building_entity_id, unit_id, duration, false, cost)
	_world._emit_feedback(player_id, "Training %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok"}


func can_drill_worker(
	player_id: int,
	worker_entity_id: int,
	building_entity_id: int,
	unit_id: StringName
) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var worker: SkirmishUnitEntity = _world.get_unit_by_id(worker_entity_id)
	if worker == null or not worker.is_alive() or worker.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not worker.is_worker():
		return {"ok": false, "reason": &"not_worker"}
	if worker.definition != null and worker.definition.is_naval():
		return {"ok": false, "reason": &"not_worker"}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed() or building.definition == null:
		return {"ok": false, "reason": &"not_constructed"}
	var target: UnitDefinition = _world.get_unit_definition(unit_id)
	# Worker drill conversions may only target worker unit types: a Worker
	# must never transform into a soldier, ship or other non-worker unit.
	if target == null or not target.is_worker() or target.is_naval() or not building.definition.trains.has(unit_id):
		return {"ok": false, "reason": &"cannot_train"}
	if not _world.is_unit_unlocked(player_id, unit_id):
		return {"ok": false, "reason": &"age_locked"}
	if _world._production_service.get_queue_length(building_entity_id) >= SkirmishProductionService.MAX_QUEUE_LENGTH:
		return {"ok": false, "reason": &"queue_full"}
	var population: Dictionary = _world.get_population(player_id)
	if int(population["used"]) - 1 + target.population_cost > int(population["cap"]):
		return {"ok": false, "reason": &"population_cap"}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(_world.get_drill_cost(unit_id)):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


func request_drill_worker(
	player_id: int,
	worker_entity_id: int,
	building_entity_id: int,
	unit_id: StringName
) -> Dictionary:
	var validation: Dictionary = can_drill_worker(player_id, worker_entity_id, building_entity_id, unit_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._drill_error_message(reason, unit_id), true)
		return {"ok": false, "reason": reason}
	var worker: SkirmishUnitEntity = _world.get_unit_by_id(worker_entity_id)
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var target: UnitDefinition = _world.get_unit_definition(unit_id)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	var drill_cost: Dictionary = _world._cost_snapshot(_world.get_drill_cost(unit_id))
	if inventory == null or not inventory.spend_cost(drill_cost):
		return {"ok": false, "reason": &"not_enough_resources"}
	var worker_name: String = worker.get_display_name()
	var building_name: String = building.get_display_name()
	# Carried resources are returned to the owner before the Worker leaves.
	var carried_kind: StringName = worker.get_carried_kind()
	var carried_amount: int = worker.get_carried_amount()
	worker.clear_carried()
	if carried_amount > 0 and carried_kind != &"":
		inventory.add(carried_kind, carried_amount)
	_world._consume_worker_for_drill(worker)
	_world._production_service.enqueue(
		building_entity_id, unit_id, _world.get_drill_time_for_player(player_id, unit_id), true, drill_cost
	)
	_world._emit_feedback(
		player_id,
		"%s entered %s for drill: %s." % [worker_name, building_name, target.display_name],
		false
	)
	return {"ok": true, "reason": &"ok"}


func can_specialize_worker(
	player_id: int, worker_entity_id: int, specialization_id: StringName
) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var worker: SkirmishUnitEntity = _world.get_unit_by_id(worker_entity_id)
	if worker == null or not worker.is_alive() or worker.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not worker.is_worker():
		return {"ok": false, "reason": &"not_worker"}
	if worker.definition != null and worker.definition.is_naval():
		return {"ok": false, "reason": &"not_worker"}
	var definition: WorkerSpecializationDefinition = _world.get_worker_specialization_definition(specialization_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_specialization"}
	if not worker.get_specialization().is_empty():
		return {"ok": false, "reason": &"already_specialized"}
	if definition.has_cost():
		var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
		if inventory == null or not inventory.can_afford_cost(definition.get_cost()):
			return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


func request_specialize_worker(
	player_id: int, worker_entity_id: int, specialization_id: StringName
) -> Dictionary:
	var validation: Dictionary = can_specialize_worker(player_id, worker_entity_id, specialization_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._specialization_error_message(reason), true)
		return {"ok": false, "reason": reason}
	var worker: SkirmishUnitEntity = _world.get_unit_by_id(worker_entity_id)
	var definition: WorkerSpecializationDefinition = _world.get_worker_specialization_definition(specialization_id)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if definition.has_cost():
		if inventory == null or not inventory.spend_cost(definition.get_cost()):
			return {"ok": false, "reason": &"not_enough_resources"}
	if not worker.apply_specialization(definition):
		if definition.has_cost() and inventory != null:
			inventory.refund_cost(definition.get_cost())
		return {"ok": false, "reason": &"already_specialized"}
	_world._invalidate_passive_income()
	_world.worker_specialized.emit(worker, specialization_id)
	_world._emit_feedback(player_id, "Worker specialized as %s." % definition.display_name, false)
	return {"ok": true, "reason": &"ok"}


func can_upgrade_building_to(
	player_id: int,
	building_entity_id: int,
	target_id: StringName = &"",
	check_affordability: bool = true
) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	if building.is_upgrading():
		return {"ok": false, "reason": &"already_upgrading"}
	if _world._has_active_repair(building_entity_id):
		return {"ok": false, "reason": &"repair_in_progress"}
	if building.definition == null:
		return {"ok": false, "reason": &"no_upgrade"}
	if _world._wall_gate_upgrade.is_reserved_as_gate_neighbor(building_entity_id) or _world._wall_gate_pairs.has(building_entity_id):
		return {"ok": false, "reason": &"wall_pair_busy"}
	var options: Array[StringName] = building.definition.get_upgrade_target_ids()
	if options.is_empty():
		return {"ok": false, "reason": &"no_upgrade"}
	var wanted: StringName = target_id
	if wanted == &"":
		wanted = options[0]
	elif not options.has(wanted):
		return {"ok": false, "reason": &"invalid_option"}
	var target: BuildingDefinition = _world.get_building_definition(wanted)
	if target == null:
		return {"ok": false, "reason": &"invalid_option"}
	if not _world.is_building_unlocked(player_id, target.building_id):
		return {"ok": false, "reason": &"age_locked", "target_id": wanted}
	var pair_extra: Dictionary = {}
	if target.is_gate and WallLinePlanner.is_wall(building.definition):
		var pair: Dictionary = _world._wall_gate_upgrade.validate_wall_gate_pair(player_id, building, target)
		if not bool(pair.get("ok", false)):
			return {
				"ok": false, "reason": pair.get("reason", &"wall_neighbor_missing") as StringName,
				"target_id": wanted,
			}
		pair_extra = {
			"neighbor_id": int(pair.get("neighbor_id", 0)),
			"pair_center": pair.get("center", Vector3.ZERO) as Vector3,
			"pair_yaw": float(pair.get("yaw", 0.0)),
		}
	if check_affordability:
		var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
		var upgrade_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
			building.definition, target, wanted
		)
		if inventory == null or not inventory.can_afford_cost(upgrade_cost):
			return {"ok": false, "reason": &"not_enough_resources", "target_id": wanted}
	var ok_result: Dictionary = {"ok": true, "reason": &"ok", "target_id": wanted}
	ok_result.merge(pair_extra, true)
	return ok_result


func can_upgrade_building(player_id: int, building_entity_id: int) -> Dictionary:
	return can_upgrade_building_to(player_id, building_entity_id, &"")


func get_upgrade_options(building_entity_id: int, player_id: int = 0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or building.definition == null:
		return result
	var viewer: int = player_id if player_id > 0 else building.owner_player_id
	var target_ids: Array[StringName] = building.definition.get_upgrade_target_ids()
	for target_id: StringName in target_ids:
		var target: BuildingDefinition = _world.get_building_definition(target_id)
		if target == null:
			continue
		var validation: Dictionary = can_upgrade_building_to(viewer, building_entity_id, target_id, true)
		var available: bool = bool(validation.get("ok", false))
		var reason: StringName = &"" if available else StringName(validation.get("reason", &"no_upgrade"))
		var reason_text: String = "" if available else _world._upgrade_error_message(reason, target.building_id)
		var cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
			building.definition, target, target_id
		)
		var duration: float = BuildingUpgradeRules.get_upgrade_time(
			building.definition, target, target_id
		)
		result.append({
			"option_id": target_id,
			"target_id": target_id,
			"name": target.display_name,
			"display_name": target.display_name,
			"cost": cost,
			"time": duration,
			"time_seconds": duration,
			"available": available,
			"reason": reason,
			"reason_text": reason_text,
		})
	return result


func request_upgrade_building(
	player_id: int, building_entity_id: int, target_id: StringName = &""
) -> Dictionary:
	var validation: Dictionary = can_upgrade_building_to(player_id, building_entity_id, target_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		var rejected_target: BuildingDefinition = _world.get_upgrade_target_definition(building_entity_id, target_id)
		var rejected_id: StringName = (
			rejected_target.building_id if rejected_target != null else target_id
		)
		_world._emit_feedback(player_id, _world._upgrade_error_message(reason, rejected_id), true)
		return {"ok": false, "reason": reason}
	var resolved_target_id: StringName = validation.get("target_id", target_id) as StringName
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var target: BuildingDefinition = _world.get_upgrade_target_definition(building_entity_id, resolved_target_id)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	var upgrade_cost: Dictionary = (
		_world._cost_snapshot(BuildingUpgradeRules.get_upgrade_cost(
			building.definition, target, resolved_target_id
		))
		if target != null else {}
	)
	if inventory == null or target == null or not inventory.spend_cost(upgrade_cost):
		return {"ok": false, "reason": &"not_enough_resources"}
	var old_name: String = building.get_display_name()
	if not building.begin_upgrade(target):
		inventory.refund_cost(upgrade_cost)
		return {"ok": false, "reason": &"already_upgrading"}
	_world._upgrade_paid_costs[building_entity_id] = upgrade_cost.duplicate(true)
	if target.is_gate and building.definition != null and WallLinePlanner.is_wall(building.definition):
		var pair: Dictionary = _world._wall_gate_upgrade.validate_wall_gate_pair(player_id, building, target)
		if not bool(pair.get("ok", false)):
			building.cancel_upgrade()
			_world._upgrade_paid_costs.erase(building_entity_id)
			inventory.refund_cost(upgrade_cost)
			return {"ok": false, "reason": pair.get("reason", &"wall_neighbor_missing") as StringName}
		_world._wall_gate_pairs[building_entity_id] = {
			"neighbor_id": int(pair.get("neighbor_id", 0)),
			"center": pair.get("center", building.global_position) as Vector3,
			"yaw": float(pair.get("yaw", building.get_yaw())),
		}
	_world._emit_feedback(player_id, "Upgrading %s to %s." % [old_name, target.display_name], false)
	return {"ok": true, "reason": &"ok"}
