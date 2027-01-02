class_name AiCrossingCombat
extends RefCounted
## Army command on maps where enemies live on other islands. Each island group
## fights on its own island only: orders across the sea have no land route, so
## they would strand squads on the shore and waste full-map path searches.

const BEACHHEAD_MIN: int = 3
const BEACHHEAD_HOLD_SECONDS: float = 16.0
const DEFENDER_RADIUS: float = 14.0
const TOWN_CENTER_MIN_SQUAD: int = 4

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func run(hero_ids: Array[int], ships: Array[int]) -> void:
	_ai._retreating = false
	_ai._assault_engaged = false
	var previous: Node3D = _ai._world.get_entity_by_id(_ai._attack_last_target_id)
	if previous == null or not bool(previous.call("is_alive")):
		_ai._attack_last_target_id = 0
	if not hero_ids.is_empty():
		_ai._assign_hero_defense(hero_ids)
	var home: int = _ai._naval_crossing.home_island()
	var groups: Dictionary = _ai._naval_crossing.fighters_by_island()
	var islands: Array = groups.keys()
	islands.sort()
	_ai._home_defending = _ai._home_defending and groups.has(home)
	for raw_island: Variant in islands:
		var ids: Array[int] = _available(groups[raw_island] as Array[int])
		if int(raw_island) == home:
			_command_home(ids, home)
		elif not ids.is_empty():
			_command_beachhead(ids, int(raw_island))
	_ai._combat_strategy._handle_attack_ships(ships)


func _available(ids: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for entity_id: int in ids:
		if _ai._naval_crossing.is_boarding(entity_id):
			continue
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if (
			unit.definition != null and unit.definition.can_convert
			and _ai._world.is_priest_channeling(entity_id)
		):
			continue
		result.append(entity_id)
	return result


func _command_home(ids: Array[int], home: int) -> void:
	var strategy: AiCombatStrategy = _ai._combat_strategy
	var home_position: Vector3 = _ai._get_own_town_center_position()
	var hotspot: Dictionary = strategy._pick_home_defend_hotspot(home_position)
	if (
		not hotspot.is_empty()
		and _ai._naval_crossing.island_of(hotspot.get("position", Vector3.INF) as Vector3) != home
	):
		hotspot = {}
	var threat: float = float(hotspot.get("threat", 0.0))
	_ai._home_defending = AiTacticsRules.should_hold_home_defense(
		false, not hotspot.is_empty(), threat,
		_ai._profile.defend_threat_threshold if _ai._profile != null else 0.5, _ai._home_defending
	)
	if ids.is_empty():
		return
	if _ai._own_age_order() < 2:
		# Outpost opening on ocean maps: keep the tiny starting squad at home
		# to protect workers and reach Feudal instead of raiding across a
		# shared island and trading the economy away before Turn 4 naval
		# expansion unlocks.
		if _ai._home_defending and not hotspot.is_empty():
			strategy._execute_home_defense(ids, home_position, hotspot)
		else:
			_ai._army_rally.gather_fighters(ids)
		return
	var shared_home_opening: bool = (
		_ai._colony_planner.is_island_map()
		and _ai._naval_crossing._hostile_islands().has(home)
		and _ai._own_age_order() <= 2
	)
	if _ai._naval_crossing.is_task_force_pending() or shared_home_opening:
		# While the mandatory 4-soldier + worker landing force is assembling
		# (or an early lander's neighbours are still assembling one on the same
		# shared island), hold soldiers at home or defend an actual incursion
		# instead of raiding neighbours and wrecking their task force economy.
		if not hotspot.is_empty():
			strategy._execute_home_defense(ids, home_position, hotspot)
		else:
			_ai._army_rally.gather_fighters(ids)
		return
	if _ai._home_defending:
		strategy._execute_home_defense(ids, home_position, hotspot)
	elif _pick_target(ids, home) != null:
		_command_beachhead(ids, home)
	else:
		strategy._try_contest_capture_site(ids, home_position, threat, home)
		_ai._army_rally.gather_fighters(ids)


## Assaults the enemies on [param island]. A small first landing holds the
## beach briefly so the rest of the convoy can join before it pushes inland.
func _command_beachhead(ids: Array[int], island: int) -> void:
	var strategy: AiCombatStrategy = _ai._combat_strategy
	if (
		ids.size() < BEACHHEAD_MIN
		and _ai._naval_crossing.seconds_since_landing() < BEACHHEAD_HOLD_SECONDS
	):
		strategy._request_combat_stance(ids, CombatStance.DEFEND)
		return
	var target: Node3D = _pick_target(ids, island)
	if target == null:
		var hostile: Dictionary = _ai._naval_crossing._hostile_islands()
		if hostile.has(island):
			# Nothing visible yet: advance on the known settlement to find it.
			strategy._move_ids_toward(ids, hostile[island] as Vector3, 0)
		return
	var target_id: int = int(target.get("entity_id"))
	var health: float = float(target.call("get_health")) / maxf(float(target.call("get_max_health")), 1.0)
	if _ai._action_memory.update_target_progress(target_id, health, _ai._elapsed):
		return
	strategy._request_combat_stance(ids, CombatStance.AGGRESSIVE)
	var near_ids: Array[int] = []
	var far_ids: Array[int] = []
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_ATTACK
			and unit.get_task_target_id() == target_id
		):
			continue
		if _ai._planar_distance(unit.position, target.position) <= _ai.ATTACK_APPROACH_DISTANCE:
			near_ids.append(entity_id)
		else:
			far_ids.append(entity_id)
	if not near_ids.is_empty():
		strategy._request_attack(near_ids, target_id)
	if not far_ids.is_empty():
		strategy._move_ids_toward(far_ids, target.position, 0)
	_ai._attack_last_target_id = target_id


## Best visible target on [param island]: close defenders first, then the
## current wave style decides between workers, production and other buildings.
func _pick_target(ids: Array[int], island: int) -> Node3D:
	var strategy: AiCombatStrategy = _ai._combat_strategy
	var origin: Vector3 = strategy._fighters_centroid(ids)
	var style: StringName = _ai._variety.wave_style
	var best: Node3D = null
	var best_score: float = INF
	for hostile_id: int in _ai._hostile_player_ids():
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if unit == null or not unit.is_alive() or unit.is_naval():
				continue
			if _ai._naval_crossing.island_of(unit.position) != island or not strategy._target_is_usable(unit):
				continue
			var weight: float = 1.0
			if unit.is_worker():
				weight = 0.35 if style == AiVariety.STYLE_RAID else 0.7
			elif _ai._planar_distance(unit.position, origin) <= DEFENDER_RADIUS:
				weight = 0.25
			var score: float = _score(unit, unit.entity_id, hostile_id, origin, weight)
			if score < best_score:
				best_score = score
				best = unit
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or not building.is_alive() or building.definition == null:
				continue
			if (
				_ai._naval_crossing.island_of(building.position) != island
				or not strategy._target_is_usable(building)
			):
				continue
			var weight: float = 1.1
			if building.definition.building_id == &"building.town_center":
				weight = 1.6 if ids.size() >= TOWN_CENTER_MIN_SQUAD else 6.0
			elif strategy._is_military_production(building.definition.building_id):
				weight = 0.45 if style == AiVariety.STYLE_SIEGE else 0.9
			var score: float = _score(building, building.entity_id, hostile_id, origin, weight)
			if score < best_score:
				best_score = score
				best = building
	return best


func _score(target: Node3D, entity_id: int, owner_id: int, origin: Vector3, weight: float) -> float:
	var score: float = (
		(_ai._planar_distance(target.position, origin) + 4.0) * weight
		* _ai._variety.target_bias(entity_id, owner_id)
	)
	# Finishing the current target beats switching to a marginally better one.
	return score * 0.7 if entity_id == _ai._attack_last_target_id else score
