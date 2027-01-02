extends RefCounted
## Target visibility/cooling and hostile target selection helpers extracted
## from [AiCombatStrategy] to keep the strategy facade inside the 1000-line
## maintainability budget. Read-only world queries; ordering stays in the
## derived strategy.

var _ai: SkirmishAiController = null


func _is_target_observable(entity: Node3D) -> bool:
	# AI seats have no fog-of-war view/grid; valid tree entities are observable.
	return entity != null and is_instance_valid(entity) and entity.is_inside_tree()


func _target_is_usable(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not _is_target_observable(target):
		return false
	if _ai._is_late_match_escalation():
		return true
	return not _ai._action_memory.is_target_cooled_down(int(target.get("entity_id")), _ai._elapsed)


func _nearest_hostile_unit(
	hostiles: Array[int], origin: Vector3, workers_only: bool, allow_workers: bool,
	max_distance: float = INF, biased: bool = false
) -> Node3D:
	var best: Node3D = null
	var best_distance: float = maxf(max_distance, 0.0)
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if unit == null or not unit.is_alive() or unit.is_naval():
				continue
			if unit.is_worker():
				if not allow_workers:
					continue
			elif workers_only:
				continue
			if not _target_is_usable(unit):
				continue
			var distance: float = _ai._planar_distance(unit.position, origin)
			if biased:
				distance *= _ai._variety.target_bias(unit.entity_id, hostile_id)
			if distance < best_distance:
				best_distance = distance
				best = unit
	return best


func _nearest_hostile_building(
	hostiles: Array[int], origin: Vector3, include_soft: bool, include_tc: bool
) -> Node3D:
	var best: Node3D = null
	var best_priority: int = 99
	var best_distance: float = INF
	for hostile_id: int in hostiles:
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or not building.is_alive() or building.definition == null:
				continue
			if not _target_is_usable(building):
				continue
			var is_tc: bool = building.definition.building_id == &"building.town_center"
			if is_tc and not include_tc:
				continue
			if not is_tc and not include_soft:
				continue
			var priority: int = 1
			if is_tc:
				priority = 3
			elif _is_military_production(building.definition.building_id):
				priority = 0
			var distance: float = (
				_ai._planar_distance(building.position, origin)
				* _ai._variety.target_bias(building.entity_id, hostile_id)
			)
			if priority < best_priority or (priority == best_priority and distance < best_distance):
				best_priority = priority
				best_distance = distance
				best = building
	return best


## Late-FFA Town Center target selection: from 9:00 onward score candidates by
## distance, enemy army weakness and TC priority instead of pure nearest base.
func _pick_late_town_center(hostiles: Array[int], origin: Vector3) -> Node3D:
	if _ai._elapsed < AiAntiStallRules.FFA_TARGET_SCORING_MIN_ELAPSED:
		return _nearest_hostile_building(hostiles, origin, false, true)
	if AiAntiStallRules.should_keep_reserved_target(
		_ai._elapsed, _ai._ffa_reserved_target_id, _ai._ffa_reserved_target_until
	):
		var reserved: BuildingEntity = _ai._world.get_building_by_id(
			_ai._ffa_reserved_target_id
		)
		if (
			reserved != null and reserved.is_alive() and reserved.definition != null
			and reserved.definition.building_id == &"building.town_center"
			and _target_is_usable(reserved)
		):
			return reserved
		_ai._ffa_reserved_target_id = 0
		_ai._ffa_reserved_target_until = -1.0
	var own_count: int = _ai._count_fighters()
	var best: Node3D = null
	var best_score: float = -INF
	var best_distance: float = INF
	for hostile_id: int in hostiles:
		var enemy_count: int = 0
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if unit != null and unit.is_alive() and not unit.is_worker() and not unit.is_naval():
				enemy_count += 1
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or not building.is_alive() or building.definition == null:
				continue
			if building.definition.building_id != &"building.town_center":
				continue
			if not _target_is_usable(building):
				continue
			var distance: float = _ai._planar_distance(building.position, origin)
			var score: float = AiAntiStallRules.ffa_target_score(
				distance, own_count, enemy_count, true, 0
			)
			if score > best_score + 0.000001 or (
				absf(score - best_score) <= 0.000001 and distance < best_distance - 0.0001
			):
				best_score = score
				best_distance = distance
				best = building
	if best != null:
		_ai._ffa_reserved_target_id = int(best.get("entity_id"))
		_ai._ffa_reserved_target_until = (
			_ai._elapsed + AiAntiStallRules.FFA_TARGET_RESERVATION_SECONDS
		)
	return best


func _is_military_production(building_id: StringName) -> bool:
	var text: String = String(building_id)
	return (
		text.contains("barracks") or text.contains("archery_range")
		or text.contains("stable") or text.contains("siege_foundry")
		or text.contains("command_post")
	)
