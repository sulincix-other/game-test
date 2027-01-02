class_name AiCombatTacticsActions
extends RefCounted
## Muster/cohesive-advance/assault-slot/local-power-retreat helpers extracted
## from [AiCombatStrategy] to keep the strategy script within the 1000-line budget.

var _ai: SkirmishAiController = null
var _strategy: AiCombatStrategy = null


func configure(ai: SkirmishAiController, strategy: AiCombatStrategy) -> void:
	_ai = ai
	_strategy = strategy


func move_ids_to_assault_slots(
	ids: Array[int], target: Node3D, centroid: Vector3
) -> void:
	if target == null or not _ai._world.get_bounds().has_point(Vector2(target.position.x, target.position.z)):
		move_ids_toward(ids, target.position, 0)
		return
	var entries: Array[Dictionary] = []
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_ATTACK
			and unit.get_task_target_id() == target.entity_id
		):
			continue
		entries.append({
			"entity_id": entity_id,
			"role": unit.definition.role if unit.definition != null else &"infantry",
		})
	if entries.is_empty():
		return
	var facing: Vector3 = target.position - centroid
	var slots: Dictionary = AiTacticsRules.assault_slots(entries, target.position, facing)
	var slot_keys: Array = slots.keys()
	slot_keys.sort()
	for raw_id: Variant in slot_keys:
		var entity_id2: int = int(raw_id)
		var unit2: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id2)
		var point: Vector3 = slots[raw_id] as Vector3
		if unit2 == null or not unit2.is_alive() or not point.is_finite():
			continue
		if unit2.get_task() == SkirmishUnitEntity.TASK_MOVE \
				and _ai._planar_distance(unit2.get_move_target(), point) <= 1.5:
			continue
		_strategy._request_move([entity_id2] as Array[int], point, "assault_slot")


func group_speed_cap(ids: Array[int]) -> float:
	var entries: Array[Dictionary] = []
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		entries.append({"entity_id": entity_id, "move_speed": unit.get_move_speed()})
	return AiTacticsRules.group_speed_cap(entries)


func group_power(ids: Array[int]) -> float:
	var total: float = 0.0
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive() or unit.definition == null:
			continue
		var max_health: float = maxf(unit.get_max_health(), 1.0)
		var health_ratio: float = clampf(unit.get_health() / max_health, 0.0, 1.0)
		total += ThreatAssessor.estimate_definition_value(unit.definition) * health_ratio
	return total


func power_entry(unit: SkirmishUnitEntity) -> Dictionary:
	if unit == null or unit.definition == null:
		return {}
	return {
		"health": unit.get_health(),
		"attack_damage": unit.definition.attack_damage,
		"attack_interval": unit.definition.attack_interval,
	}


func local_power_retreat(
	fighter_ids: Array[int], hero_ids: Array[int], _home_position: Vector3
) -> Dictionary:
	if _ai._world == null or fighter_ids.is_empty():
		return {}
	var config: AiRuntimeConfig = _ai.get_runtime_config()
	if not AiDifficultyRules.retreat_enabled(_ai._profile, config):
		return {}
	var group_ids: Array[int] = fighter_ids.duplicate()
	for hero_id: int in hero_ids:
		if _ai._should_commit_hero_to_attack(fighter_ids):
			group_ids.append(hero_id)
	var centroid: Vector3 = _strategy._fighters_centroid(group_ids)
	if not centroid.is_finite():
		return {}
	# Local retreat requires a friendly tower/Town Center shelter near the
	# centroid; resolve it before scanning every own/enemy unit so open-field
	# 1000v1000 clashes pay no 2,000-unit power-entry allocation on each step.
	var building_snapshots: Array[Dictionary] = []
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or building.definition == null or not building.is_alive():
			continue
		building_snapshots.append({
			"entity_id": building.entity_id,
			"building_id": building.definition.building_id,
			"position": building.position,
			"constructed": building.is_constructed(),
			"alive": building.is_alive(),
		})
	var shelter: Dictionary = AiTacticsRules.pick_retreat_shelter(
		building_snapshots, centroid, AiTacticsRules.RETREAT_TOWER_RADIUS
	)
	if shelter.is_empty():
		return {}
	var own_entries: Array[Dictionary] = []
	for entity_id: int in group_ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		var entry: Dictionary = power_entry(unit)
		if not entry.is_empty():
			own_entries.append(entry)
	if own_entries.is_empty():
		return {}
	var enemy_entries: Array[Dictionary] = []
	for hostile_id: int in _ai._hostile_player_ids():
		for enemy: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if enemy == null or not enemy.is_alive() or enemy.is_worker() or enemy.is_naval():
				continue
			if _ai._planar_distance(enemy.position, centroid) > _ai.RETREAT_CONTACT_RADIUS:
				continue
			var enemy_entry: Dictionary = power_entry(enemy)
			if not enemy_entry.is_empty():
				enemy_entries.append(enemy_entry)
	if enemy_entries.is_empty():
		return {}
	if not AiTacticsRules.should_local_power_retreat(
		own_entries, enemy_entries, true, true
	):
		return {}
	return {
		"position": shelter.get("position", centroid) as Vector3,
		"source": &"power_retreat",
	}


func evaluate_site_crisis(home_position: Vector3) -> Dictionary:
	var info: Dictionary = AiSiteCrisisRules.evaluate_world(
		_ai._world, _ai._player_id, home_position
	)
	var window_state: Dictionary = {
		"active_until": _ai._site_crisis_active_until,
		"cooldown_until": _ai._site_crisis_cooldown_until,
	}
	var active: bool = AiSiteCrisisRules.advance_crisis_window(
		bool(info.get("crisis", false)), _ai._elapsed, window_state
	)
	_ai._site_crisis_active_until = float(window_state["active_until"])
	_ai._site_crisis_cooldown_until = float(window_state["cooldown_until"])
	_ai._site_crisis_mode = active
	if active:
		_ai._site_crisis_site_id = StringName(String(info.get("site_id", &"")))
		_ai._site_crisis_position = info.get("position", Vector3.INF) as Vector3
	else:
		_ai._site_crisis_site_id = &""
		_ai._site_crisis_position = Vector3.INF
	info["crisis"] = active
	return info


## Selects up to [param limit] nearest living, non-channeling land fighters to
## [param position] in deterministic (distance, entity_id) order. O(N * K) for
## small squads instead of sorting hundreds of IDs every attack step.
func select_site_squad(
	fighter_ids: Array[int], position: Vector3, limit: int
) -> Array[int]:
	var selected: Array[int] = []
	var distances: Array[float] = []
	var cap: int = maxi(limit, 0)
	if cap <= 0 or _ai == null or _ai._world == null or not position.is_finite():
		return selected
	for entity_id: int in fighter_ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if (
			unit.definition != null and unit.definition.can_convert
			and _ai._world.is_priest_channeling(entity_id)
		):
			continue
		var distance: float = _ai._planar_distance(unit.position, position)
		var insert_at: int = selected.size()
		for index: int in range(selected.size()):
			if (
				distance < distances[index] - 0.0001
				or (
					absf(distance - distances[index]) <= 0.0001
					and entity_id < selected[index]
				)
			):
				insert_at = index
				break
		if insert_at >= cap:
			continue
		selected.insert(insert_at, entity_id)
		distances.insert(insert_at, distance)
		if selected.size() > cap:
			selected.pop_back()
			distances.pop_back()
	return selected


## Crisis response: send 60% of active fighters to the nearest non-owned site
## (hostile-owned preferred) and re-anchor existing site target bookkeeping.
func execute_site_crisis(attack_group: Array[int], crisis: Dictionary) -> void:
	var site_position: Vector3 = crisis.get("position", Vector3.INF) as Vector3
	if not site_position.is_finite() or attack_group.is_empty():
		return
	var site_id: StringName = StringName(String(crisis.get("site_id", &"")))
	_ai._site_target_site_id = site_id
	_ai._site_target_position = site_position
	var squad_size: int = AiSiteCrisisRules.crisis_squad_size(attack_group.size())
	var squad: Array[int] = select_site_squad(attack_group, site_position, squad_size)
	for entity_id: int in squad:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(unit.get_move_target(), site_position) <= 1.5
		):
			continue
		_strategy._request_move([entity_id] as Array[int], site_position, "site_crisis")
	if not squad.is_empty():
		_strategy._request_combat_stance(squad, CombatStance.AGGRESSIVE)


## Forces long-idle fighters (9:00+, 15 s idle, not defending/retreating) to
## attack the nearest hostile TC/building/unit so late armies cannot sit idle.
func force_idle_fighters(fighter_ids: Array[int]) -> int:
	if _ai == null or _ai._world == null:
		return 0
	if _ai._elapsed < AiAntiStallRules.IDLE_ARMY_MIN_ELAPSED:
		_ai._idle_fighter_since.clear()
		return 0
	if _ai._home_defending or _ai._retreating:
		_ai._idle_fighter_since.clear()
		return 0
	var hostiles: Array[int] = _ai._hostile_player_ids()
	if hostiles.is_empty():
		_ai._idle_fighter_since.clear()
		return 0
	var forced: int = 0
	var seen: Dictionary = {}
	var primary_target: Node3D = null
	var primary_resolved: bool = false
	for entity_id: int in fighter_ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			_ai._idle_fighter_since.erase(entity_id)
			continue
		seen[entity_id] = true
		# Any non-attacking fighter (idle or move/approach/rally that made no
		# attack progress for 15 s) counts as stalled during the 9:00+ window.
		if unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			_ai._idle_fighter_since.erase(entity_id)
			continue
		if (
			unit.definition != null and unit.definition.can_convert
			and _ai._world.is_priest_channeling(entity_id)
		):
			_ai._idle_fighter_since.erase(entity_id)
			continue
		if not _ai._idle_fighter_since.has(entity_id):
			_ai._idle_fighter_since[entity_id] = _ai._elapsed
			continue
		var idle_since: float = float(_ai._idle_fighter_since[entity_id])
		if not AiAntiStallRules.should_force_idle_army(
			_ai._elapsed, idle_since, _ai._home_defending, _ai._retreating
		):
			continue
		if not primary_resolved:
			primary_resolved = true
			primary_target = _strategy._pick_attack_target()
		var target: Node3D = primary_target
		if target == null:
			target = _strategy._nearest_hostile_building(
				hostiles, unit.position, false, true
			)
		if target == null:
			target = _strategy._nearest_hostile_building(hostiles, unit.position, true, false)
		if target == null:
			target = _strategy._nearest_hostile_unit(hostiles, unit.position, false, true)
		if target == null:
			continue
		_ai._idle_fighter_since.erase(entity_id)
		_strategy._request_attack([entity_id] as Array[int], int(target.get("entity_id")))
		forced += 1
	for raw_id: Variant in _ai._idle_fighter_since.keys():
		if not seen.has(int(raw_id)):
			_ai._idle_fighter_since.erase(int(raw_id))
	return forced


func move_ids_toward(ids: Array[int], target_position: Vector3, attack_target_id: int) -> void:
	if not target_position.is_finite():
		return
	var entries: Array[Dictionary] = []
	var candidates: Dictionary = {}
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(unit.get_move_target(), target_position) <= 1.5
		):
			continue
		if (
			attack_target_id > 0
			and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK
			and unit.get_task_target_id() == attack_target_id
		):
			continue
		candidates[entity_id] = true
		entries.append({
			"entity_id": entity_id,
			"position": unit.position,
			"move_speed": unit.get_move_speed(),
		})
	if entries.is_empty():
		return
	# Cohesive advance: hold faster units that outrun the slowest member.
	var allowed: Array[int] = AiTacticsRules.cohesive_marchers(entries, target_position)
	var allowed_set: Dictionary = {}
	for entity_id2: int in allowed:
		allowed_set[entity_id2] = true
	var move_ids: Array[int] = []
	var hold_ids: Array[int] = []
	for entity_id3: int in candidates.keys():
		var id_value: int = int(entity_id3)
		if allowed_set.has(id_value):
			move_ids.append(id_value)
		else:
			var ahead_unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(id_value)
			if ahead_unit != null and ahead_unit.get_task() == SkirmishUnitEntity.TASK_MOVE:
				hold_ids.append(id_value)
	if not hold_ids.is_empty():
		hold_ids.sort()
		_ai._order_gate().request_stop(hold_ids)
	if not move_ids.is_empty():
		move_ids.sort()
		_strategy._request_move(move_ids, target_position, "approach")
