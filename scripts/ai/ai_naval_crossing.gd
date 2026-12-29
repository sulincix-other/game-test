class_name AiNavalCrossing
extends RefCounted
## Island/sea crossing state machine extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _reset_crossing_state() -> void:
	_ai._crossing_phase = &""
	_ai._crossing_ship_id = 0
	_ai._crossing_phase_time = 0.0
	_ai._crossing_stuck_time = 0.0
	_ai._crossing_last_ship_position = Vector3.INF
	_ai._crossing_home_water = Vector3.INF
	_ai._crossing_home_land = Vector3.INF
	_ai._crossing_target_water = Vector3.INF
	_ai._crossing_target_land = Vector3.INF
	_ai._crossing_candidates.clear()
	_ai._crossing_candidate_index = 0
	_ai._crossing_target_island = -1


func _enemy_hq_position() -> Vector3:
	if _ai._world == null:
		return Vector3.INF
	var hostiles: Array[int] = _ai._hostile_player_ids()
	for hostile_id: int in hostiles:
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building != null and building.is_alive() and building.definition != null:
				if building.definition.building_id == &"building.town_center":
					return building.global_position
	for hostile_id: int in hostiles:
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building != null and building.is_alive() and building.definition != null:
				return building.global_position
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if unit != null and unit.is_alive():
				return unit.global_position
	return Vector3.INF


func _requires_naval_crossing() -> bool:
	if _ai._world == null or not _ai._world.has_water():
		return false
	var definition: MapDefinition = _ai._world.get_map_definition()
	if definition == null or not definition.has_ocean():
		return false
	var target: Vector3 = _enemy_hq_position()
	if not target.is_finite():
		return false
	var home: Vector3 = _ai._get_own_town_center_position()
	return AiTacticsRules.requires_naval_crossing(definition, home, target)


func _update_naval_crossing_target() -> void:
	var definition: MapDefinition = null
	var target: Vector3 = Vector3.INF
	var needed: bool = false
	if _ai._world != null and _ai._world.has_water():
		definition = _ai._world.get_map_definition()
		if definition != null and definition.has_ocean():
			target = _enemy_hq_position()
			if target.is_finite():
				needed = AiTacticsRules.requires_naval_crossing(
					definition, _ai._get_own_town_center_position(), target
				)
	if not needed:
		if _ai._naval_crossing_needed:
			_reset_crossing_state()
		_ai._naval_crossing_needed = false
		return
	_ai._naval_crossing_needed = true
	var target_island: int = AiTacticsRules.island_index_at(definition, target)
	if target_island != _ai._crossing_target_island:
		_ai._crossing_target_island = target_island
		_ai._crossing_candidates.clear()
		_ai._crossing_candidate_index = 0
		_ai._crossing_target_water = Vector3.INF
		_ai._crossing_target_land = Vector3.INF
		_ai._crossing_phase = &""
		_ai._crossing_phase_time = 0.0
		_ai._crossing_stuck_time = 0.0
		_ai._crossing_last_ship_position = Vector3.INF


func _count_transport_ships() -> int:
	var count: int = 0
	if _ai._world == null:
		return 0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit == null or not unit.is_alive() or unit.definition == null:
			continue
		if unit.definition.unit_id == _ai.TRANSPORT_SHIP_ID:
			count += 1
	return count


func _pick_transport_ship() -> SkirmishUnitEntity:
	if _ai._world == null:
		return null
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit == null or not unit.is_alive() or unit.definition == null:
			continue
		if unit.definition.unit_id == _ai.TRANSPORT_SHIP_ID:
			return unit
	return null


func _ensure_crossing_transport() -> bool:
	if _ai._world == null or not _ai._naval_crossing_needed:
		return false
	var dock: BuildingEntity = _ai._constructed_dock_or_shipyard()
	if dock == null or dock.definition == null:
		return false
	if _count_transport_ships() > 0:
		return false
	var queued: Array[StringName] = _ai._world.get_production_queue(dock.entity_id)
	if queued.has(_ai.TRANSPORT_SHIP_ID):
		return false
	if not dock.definition.trains.has(_ai.TRANSPORT_SHIP_ID):
		return false
	if not _ai._world.is_unit_unlocked(_ai._player_id, _ai.TRANSPORT_SHIP_ID):
		return false
	if _ai._queue_length(dock) >= _ai.MAX_QUEUE_PER_BUILDING:
		return false
	var definition: UnitDefinition = _ai._world.get_unit_definition(_ai.TRANSPORT_SHIP_ID)
	if definition == null:
		return false
	var cost: Dictionary = _ai._unit_cost(_ai.TRANSPORT_SHIP_ID)
	if not _ai._can_afford_cost(cost, _ai._world.get_player_resources(_ai._player_id)):
		return true
	var result: Dictionary = _ai._world.request_train(_ai._player_id, dock.entity_id, _ai.TRANSPORT_SHIP_ID)
	return bool(result.get("ok", false))


func _resolve_domain_point(desired: Vector3, domain: StringName) -> Vector3:
	if _ai._world == null or not desired.is_finite():
		return Vector3.INF
	if not _ai._world.has_method("resolve_reachable_destination"):
		return Vector3.INF
	var resolved: Vector3 = _ai._world.resolve_reachable_destination(
		Vector2(desired.x, desired.z), Vector2(desired.x, desired.z),
		SkirmishWorld.UNIT_BODY_RADIUS, domain
	)
	if not resolved.is_finite():
		return Vector3.INF
	if domain == &"naval":
		if not _ai._world.is_naval_water_position(resolved.x, resolved.z, 0.1):
			return Vector3.INF
		return Vector3(resolved.x, _ai._world.get_water_level(), resolved.z)
	return Vector3(resolved.x, 0.0, resolved.z)


func _build_crossing_candidates(home_water: Vector3) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _ai._world == null:
		return result
	var definition: MapDefinition = _ai._world.get_map_definition()
	if definition == null or not definition.has_ocean():
		return result
	if _ai._crossing_target_island < 0 or _ai._crossing_target_island >= definition.land_centers.size():
		return result
	var center: Vector2 = definition.land_centers[_ai._crossing_target_island]
	if _ai._crossing_target_island >= definition.land_radii.size():
		return result
	var radius: float = definition.land_radii[_ai._crossing_target_island]
	if radius <= 0.0:
		return result
	var own_home: Vector3 = _ai._get_own_town_center_position()
	var base_angle: float = atan2(own_home.z - center.y, own_home.x - center.x)
	if not is_finite(base_angle):
		base_angle = 0.0
	var bounds: Rect2 = _ai._world.get_bounds()
	for step_index: int in range(_ai.CROSSING_LANDING_ANGLE_STEPS):
		var offset: int = 0
		if step_index > 0:
			var half: int = (step_index + 1) / 2
			offset = half if step_index % 2 == 1 else -half
		var angle: float = base_angle + TAU * float(offset) / float(_ai.CROSSING_LANDING_ANGLE_STEPS)
		var ring: float = maxf(radius - _ai.CROSSING_LANDING_INSET, 1.0)
		var lx: float = center.x + cos(angle) * ring
		var lz: float = center.y + sin(angle) * ring
		if not bounds.has_point(Vector2(lx, lz)):
			continue
		if _ai._world.is_water_position(lx, lz, 0.05):
			continue
		var land_desired := Vector3(lx, 0.0, lz)
		var land_point: Vector3 = _resolve_domain_point(land_desired, &"land")
		if not land_point.is_finite() or _ai._planar_distance(land_point, land_desired) > 0.8:
			continue
		var water_point: Vector3 = _resolve_domain_point(land_point, &"naval")
		if not water_point.is_finite():
			continue
		if _ai._planar_distance(water_point, land_point) > AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE - 0.1:
			continue
		if home_water.is_finite() and _ai._world.has_method("can_naval_reach"):
			if not _ai._world.can_naval_reach(
				Vector2(home_water.x, home_water.z), Vector2(water_point.x, water_point.z)
			):
				continue
		result.append({"land": land_point, "water": water_point})
		if result.size() >= _ai.CROSSING_MAX_CANDIDATE_TRIES:
			break
	return result


func _has_landed_attackers() -> bool:
	if _ai._world == null:
		return false
	if not _ai._naval_crossing_needed:
		return true
	var definition: MapDefinition = _ai._world.get_map_definition()
	if definition == null:
		return true
	var target_island: int = AiTacticsRules.island_index_at(definition, _enemy_hq_position())
	if target_island < 0:
		return true
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
			continue
		if _ai._is_hero_unit(unit):
			continue
		if AiTacticsRules.island_index_at(definition, unit.global_position) == target_island:
			return true
	return false


func _apply_crossing_candidate() -> void:
	if _ai._crossing_candidates.is_empty():
		_ai._crossing_target_land = Vector3.INF
		_ai._crossing_target_water = Vector3.INF
		return
	var index: int = clampi(_ai._crossing_candidate_index, 0, _ai._crossing_candidates.size() - 1)
	var candidate: Dictionary = _ai._crossing_candidates[index]
	_ai._crossing_target_land = candidate.get("land", Vector3.INF) as Vector3
	_ai._crossing_target_water = candidate.get("water", Vector3.INF) as Vector3


func _crossing_advance_candidate() -> void:
	if not _ai._crossing_candidates.is_empty():
		_ai._crossing_candidate_index = (_ai._crossing_candidate_index + 1) % _ai._crossing_candidates.size()
		_apply_crossing_candidate()
	_ai._crossing_phase_time = 0.0
	_ai._crossing_stuck_time = 0.0
	_ai._crossing_last_ship_position = Vector3.INF


func _crossing_eligible_fighters(exclude_landed: bool) -> Array[int]:
	var result: Array[int] = []
	if _ai._world == null:
		return result
	var definition_map: MapDefinition = _ai._world.get_map_definition()
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
			continue
		if _ai._is_hero_unit(unit):
			continue
		if unit.definition == null or not TransportRules.can_embark_unit(unit.definition):
			continue
		if unit.definition.can_convert and _ai._world.is_priest_channeling(unit.entity_id):
			continue
		if exclude_landed and definition_map != null and _ai._crossing_target_island >= 0:
			if AiTacticsRules.island_index_at(definition_map, unit.global_position) == _ai._crossing_target_island:
				continue
		result.append(unit.entity_id)
	return result


func _crossing_order_ship_move(ship: SkirmishUnitEntity, target: Vector3) -> void:
	if ship == null or not target.is_finite():
		return
	if (
		ship.get_task() == SkirmishUnitEntity.TASK_MOVE
		and _ai._planar_distance(ship.get_move_target(), target) <= 2.0
	):
		return
	_ai._world.request_move(_ai._player_id, [ship.entity_id], target)


func _track_crossing_ship_progress(ship: SkirmishUnitEntity, active: bool) -> void:
	if ship == null:
		return
	if not active:
		_ai._crossing_stuck_time = 0.0
		_ai._crossing_last_ship_position = ship.global_position
		return
	if _ai._crossing_last_ship_position.is_finite():
		if _ai._planar_distance(ship.global_position, _ai._crossing_last_ship_position) < 0.2:
			_ai._crossing_stuck_time += _ai.DECISION_INTERVAL_SECONDS
		else:
			_ai._crossing_stuck_time = 0.0
	else:
		_ai._crossing_stuck_time = 0.0
	_ai._crossing_last_ship_position = ship.global_position
	if _ai._crossing_stuck_time >= _ai.CROSSING_STUCK_SECONDS:
		var threshold: int = int(_ai.CROSSING_STUCK_SECONDS)
		if threshold > 0 and int(_ai._crossing_stuck_time) % threshold == 0:
			var retry_target: Vector3 = (
				_ai._crossing_target_water if _ai._crossing_phase == &"sail" else _ai._crossing_home_water
			)
			if retry_target.is_finite():
				_ai._world.request_move(_ai._player_id, [ship.entity_id], retry_target)


func _crossing_landing_for_ship(ship: SkirmishUnitEntity, fallback_land: Vector3) -> Vector3:
	if ship == null or _ai._world == null:
		return Vector3.INF
	if _ai._world.has_method("get_ship_landing_target") and _ai._world.has_method("validate_ship_landing"):
		var raw: Variant = _ai._world.call(
			"get_ship_landing_target", ship.entity_id, {"max_distance": 3.0}
		)
		if raw is Dictionary and bool((raw as Dictionary).get("ok", false)):
			var raw_position: Variant = (raw as Dictionary).get("position", null)
			if raw_position is Vector3 and (raw_position as Vector3).is_finite():
				var check: Variant = _ai._world.call("validate_ship_landing", ship.entity_id, raw_position)
				if check is Dictionary and bool((check as Dictionary).get("ok", false)):
					return raw_position as Vector3
		if fallback_land.is_finite():
			var fallback_check: Variant = _ai._world.call("validate_ship_landing", ship.entity_id, fallback_land)
			if fallback_check is Dictionary and bool((fallback_check as Dictionary).get("ok", false)):
				return fallback_land
	return Vector3.INF


func _crossing_begin_sail(ship: SkirmishUnitEntity) -> void:
	_ai._crossing_phase = &"sail"
	_ai._crossing_phase_time = 0.0
	_ai._crossing_stuck_time = 0.0
	_ai._crossing_last_ship_position = ship.global_position if ship != null else Vector3.INF


func _crossing_step_load(ship: SkirmishUnitEntity) -> void:
	var home_water: Vector3 = _ai._crossing_home_water
	if home_water.is_finite() and _ai._planar_distance(ship.global_position, home_water) > 0.7:
		_crossing_order_ship_move(ship, home_water)
		_track_crossing_ship_progress(ship, true)
		if _ai._crossing_stuck_time >= _ai.CROSSING_STUCK_RESET_SECONDS:
			_ai._crossing_home_land = Vector3.INF
			_ai._crossing_home_water = Vector3.INF
			_ai._crossing_candidates.clear()
			_ai._crossing_stuck_time = 0.0
			_ai._crossing_last_ship_position = Vector3.INF
		return
	_track_crossing_ship_progress(ship, false)
	var passenger_count: int = _ai._world.get_ship_passenger_count(ship.entity_id)
	if passenger_count == 0:
		# Travel time to the loading shore does not count against the embark
		# wait timeout; the timer starts once the first passenger is aboard.
		_ai._crossing_phase_time = 0.0
	var capacity: int = _ai._world.get_ship_transport_capacity(ship.entity_id)
	if capacity <= 0:
		capacity = _ai.TRANSPORT_CAPACITY_FALLBACK
	if passenger_count >= capacity:
		_crossing_begin_sail(ship)
		return
	var eligible: Array[int] = _crossing_eligible_fighters(true)
	if eligible.is_empty():
		if passenger_count > 0:
			_crossing_begin_sail(ship)
		return
	var landing_pos: Vector3 = _crossing_landing_for_ship(ship, _ai._crossing_home_land)
	if not landing_pos.is_finite():
		# Ship needs a tighter shoreline anchor before troops can board.
		var fallback_water: Vector3 = _ai._crossing_home_water
		if fallback_water.is_finite() and _ai._planar_distance(ship.global_position, fallback_water) > 0.2:
			_crossing_order_ship_move(ship, fallback_water)
		return
	var origin: Vector3 = landing_pos
	eligible.sort_custom(func(a: int, b: int) -> bool:
		var unit_a: SkirmishUnitEntity = _ai._world.get_unit_by_id(a)
		var unit_b: SkirmishUnitEntity = _ai._world.get_unit_by_id(b)
		var da: float = _ai._planar_distance(unit_a.global_position, origin) if unit_a != null else INF
		var db: float = _ai._planar_distance(unit_b.global_position, origin) if unit_b != null else INF
		if absf(da - db) > 0.0001:
			return da < db
		return a < b)
	var free_slots: int = capacity - passenger_count
	for entity_id: int in eligible:
		if free_slots <= 0:
			break
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if _ai._planar_distance(unit.global_position, ship.global_position) <= AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS - 0.15:
			if _ai._world.request_embark_unit(_ai._player_id, ship.entity_id, entity_id):
				_ai._invalidate_world_cache()
				free_slots -= 1
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(unit.get_move_target(), landing_pos) <= 1.5
		):
			continue
		_ai._world.request_move(_ai._player_id, [entity_id], landing_pos)
	passenger_count = _ai._world.get_ship_passenger_count(ship.entity_id)
	var remaining: Array[int] = _crossing_eligible_fighters(true)
	if passenger_count >= capacity or (
		passenger_count > 0
		and (remaining.is_empty() or _ai._crossing_phase_time >= _ai.CROSSING_LOAD_WAIT_SECONDS)
	):
		_crossing_begin_sail(ship)


func _crossing_finish_or_next(ship: SkirmishUnitEntity) -> void:
	_ai._crossing_phase_time = 0.0
	_ai._crossing_stuck_time = 0.0
	_ai._crossing_last_ship_position = ship.global_position if ship != null else Vector3.INF
	if _enemy_hq_position().is_finite() and not _crossing_eligible_fighters(true).is_empty():
		_ai._crossing_phase = &"load"
	else:
		_ai._crossing_phase = &"done"


func _crossing_try_begin_unload(ship: SkirmishUnitEntity) -> bool:
	if _ai._planar_distance(ship.global_position, _ai._crossing_target_water) <= _ai.CROSSING_ARRIVE_DISTANCE:
		_ai._crossing_phase = &"unload"
		_ai._crossing_phase_time = 0.0
		_ai._crossing_stuck_time = 0.0
		_ai._crossing_last_ship_position = ship.global_position
		return true
	if _ai._crossing_target_land.is_finite():
		var check: Variant = _ai._world.call("validate_ship_landing", ship.entity_id, _ai._crossing_target_land)
		if check is Dictionary and bool((check as Dictionary).get("ok", false)):
			_ai._crossing_phase = &"unload"
			_ai._crossing_phase_time = 0.0
			_ai._crossing_stuck_time = 0.0
			_ai._crossing_last_ship_position = ship.global_position
			return true
	return false


func _crossing_step_sail(ship: SkirmishUnitEntity) -> void:
	if _ai._world.get_ship_passenger_count(ship.entity_id) <= 0:
		_ai._crossing_phase = &"load"
		_ai._crossing_phase_time = 0.0
		_ai._crossing_stuck_time = 0.0
		_ai._crossing_last_ship_position = ship.global_position
		return
	if not _ai._crossing_target_water.is_finite():
		_crossing_advance_candidate()
		return
	if _crossing_try_begin_unload(ship):
		return
	_crossing_order_ship_move(ship, _ai._crossing_target_water)
	_track_crossing_ship_progress(ship, true)
	if _ai._crossing_stuck_time >= _ai.CROSSING_STUCK_RESET_SECONDS:
		_crossing_advance_candidate()


func _crossing_step_unload(ship: SkirmishUnitEntity) -> void:
	if _ai._world.get_ship_passenger_count(ship.entity_id) <= 0:
		_crossing_finish_or_next(ship)
		return
	var landing_pos: Vector3 = _crossing_landing_for_ship(ship, _ai._crossing_target_land)
	if not landing_pos.is_finite():
		if _ai._crossing_phase_time >= _ai.CROSSING_LOAD_WAIT_SECONDS:
			_crossing_advance_candidate()
			_ai._crossing_phase = &"sail"
			_ai._crossing_phase_time = 0.0
			_ai._crossing_last_ship_position = Vector3.INF
		return
	var landed_any: bool = false
	for _attempt: int in range(12):
		if _ai._world.get_ship_passenger_count(ship.entity_id) <= 0:
			break
		var raw: Variant = _ai._world.request_ship_landing(_ai._player_id, ship.entity_id, landing_pos)
		if not (raw is Dictionary) or not bool((raw as Dictionary).get("ok", false)):
			break
		_ai._invalidate_world_cache()
		landed_any = true
	if _ai._world.get_ship_passenger_count(ship.entity_id) <= 0:
		_crossing_finish_or_next(ship)
	elif not landed_any and _ai._crossing_phase_time >= _ai.CROSSING_LOAD_WAIT_SECONDS:
		_crossing_advance_candidate()
		_ai._crossing_phase = &"sail"
		_ai._crossing_phase_time = 0.0
		_ai._crossing_last_ship_position = Vector3.INF


func _run_naval_crossing_step() -> void:
	if _ai._world == null or not _ai._naval_crossing_needed or _ai._crossing_target_island < 0:
		return
	if not _ai._world.has_method("request_embark_unit") or not _ai._world.has_method("request_ship_landing"):
		return
	var ship: SkirmishUnitEntity = _pick_transport_ship()
	if ship == null:
		_ai._crossing_ship_id = 0
		_ai._crossing_phase = &"waiting_ship"
		_ai._crossing_phase_time = 0.0
		_ai._crossing_stuck_time = 0.0
		_ai._crossing_last_ship_position = Vector3.INF
		return
	if ship.entity_id != _ai._crossing_ship_id:
		_ai._crossing_ship_id = ship.entity_id
		_ai._crossing_phase = &"load"
		_ai._crossing_phase_time = 0.0
		_ai._crossing_stuck_time = 0.0
		_ai._crossing_last_ship_position = Vector3.INF
	if _ai._crossing_phase == &"" or _ai._crossing_phase == &"waiting_ship":
		_ai._crossing_phase = &"load"
		_ai._crossing_phase_time = 0.0
		_ai._crossing_stuck_time = 0.0
	var dock: BuildingEntity = _ai._constructed_dock_or_shipyard()
	var anchor_source: Vector3 = dock.global_position if dock != null else ship.global_position
	if _ai._crossing_home_land == Vector3.INF or _ai._crossing_phase == &"load":
		var land_anchor: Vector3 = _resolve_domain_point(anchor_source, &"land")
		if not land_anchor.is_finite():
			land_anchor = _resolve_domain_point(ship.global_position, &"land")
		if land_anchor.is_finite():
			var water_anchor: Vector3 = _resolve_domain_point(land_anchor, &"naval")
			if water_anchor.is_finite():
				_ai._crossing_home_land = land_anchor
				_ai._crossing_home_water = water_anchor
	if _ai._crossing_candidates.is_empty():
		var home_water: Vector3 = _ai._crossing_home_water if _ai._crossing_home_water.is_finite() else ship.global_position
		_ai._crossing_candidates = _build_crossing_candidates(home_water)
		if _ai._crossing_candidates.is_empty():
			return
		_ai._crossing_candidate_index = clampi(_ai._crossing_candidate_index, 0, _ai._crossing_candidates.size() - 1)
		_apply_crossing_candidate()
	_ai._crossing_phase_time += _ai.DECISION_INTERVAL_SECONDS
	match _ai._crossing_phase:
		&"load":
			_crossing_step_load(ship)
		&"sail":
			_crossing_step_sail(ship)
		&"unload":
			_crossing_step_unload(ship)
		&"done":
			if _ai._world.get_ship_passenger_count(ship.entity_id) <= 0 and _enemy_hq_position().is_finite():
				if not _crossing_eligible_fighters(true).is_empty():
					_ai._crossing_phase = &"load"
					_ai._crossing_phase_time = 0.0
					_ai._crossing_stuck_time = 0.0
					_ai._crossing_last_ship_position = Vector3.INF
