class_name AiCombatStrategy
extends RefCounted
## Attack/defense/retreat strategy extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _run_attack_step() -> void:
	var fighters: Array[int] = []
	var hero_ids: Array[int] = []
	var ships: Array[int] = []
	for unit: SkirmishUnitEntity in _ai._own_units():
		if not unit.is_alive() or unit.is_worker():
			continue
		# A channeling Priest stays put so attack orders never break its channel.
		if (
			unit.definition != null and unit.definition.can_convert
			and _ai._world.is_priest_channeling(unit.entity_id)
		):
			continue
		if unit.is_naval():
			ships.append(unit.entity_id)
		elif _ai._is_hero_unit(unit):
			hero_ids.append(unit.entity_id)
		else:
			fighters.append(unit.entity_id)
	var plan: Dictionary = _ai._last_plan
	if plan.is_empty():
		_ai._refresh_strategic_plan()
		plan = _ai._last_plan
	var home_position: Vector3 = _ai._get_own_town_center_position()
	var threat_level: float = float(plan.get("threat_level", _ai.get_assessed_threat_level()))
	var defend_threshold: float = _ai._profile.defend_threat_threshold if _ai._profile != null else 0.5
	var morale_enabled: bool = _ai._world.is_combat_morale_enabled()
	var morale_retreat: bool = AiTacticsRules.should_morale_retreat(
		_ai._profile, _ai._last_morale_summary, morale_enabled
	)
	var planner_retreat: bool = bool(plan.get("retreat", false))
	if planner_retreat or morale_retreat:
		if not _ai._retreating:
			_ai._retreating = true
			_ai._retreat_cooldown = _ai.RETREAT_REGROUP_SECONDS
			_ai._assault_engaged = false
			_ai._army_peak_value = _current_army_value()
		_execute_retreat(fighters, hero_ids, plan, home_position)
		_ai._site_target_site_id = &""
		_ai._site_target_position = Vector3.INF
		_handle_attack_ships(ships)
		return
	_ai._retreating = false
	# The hero never forms part of the regular attack squad until the release
	# rule opens; otherwise it holds/defends the home post.
	var hero_committed: bool = _ai._should_commit_hero_to_attack(fighters)
	var attack_group: Array[int] = fighters.duplicate()
	if not hero_ids.is_empty():
		if hero_committed:
			for hero_id: int in hero_ids:
				if _ai._hero_has_escort(hero_id, fighters):
					attack_group.append(hero_id)
				else:
					_ai._order_hero_regroup(hero_id, fighters)
		else:
			_ai._assign_hero_defense(hero_ids)
	# Ocean/island maps: hold land attacks until a squad has actually landed on
	# the enemy island; the crossing step embarks and ferries them via transport.
	if _ai._naval_crossing_needed and not _ai._has_landed_attackers():
		_handle_attack_ships(ships)
		return
	# Home defense: profile defend threshold / planner defend stance pulls the
	# army to the threatened home hotspot (or the Town Center) instead of
	# feeding an attack wave into an incursion.
	# The planner already resolves defend vs overwhelming attack; defense runs
	# on its defend stance or whenever a hostile hotspot actually threatens
	# home/buildings (never recalls a winning wave because of a far fight).
	var planned_stance: StringName = plan.get("stance", &"build_up") as StringName
	var hotspot: Dictionary = _pick_home_defend_hotspot(home_position)
	if planned_stance == StrategicPlanner.STANCE_DEFEND or (
		not hotspot.is_empty() and threat_level >= defend_threshold
	):
		_execute_home_defense(fighters, home_position, hotspot)
		_handle_attack_ships(ships)
		return
	# A squad reduced to a single survivor still commits when the AI has lost
	# its settlement heart or all workers; otherwise two lone survivors would
	# idle forever in a cleaned-up endgame. Heroes never attack alone.
	var endgame_fallback: bool = _ai._get_own_town_center() == null or _ai._own_workers().is_empty()
	var commit_fighters: bool = fighters.size() >= _ai.MIN_ATTACK_ARMY
	if not commit_fighters and fighters.size() >= 1:
		commit_fighters = _ai._assault_engaged or endgame_fallback
	if fighters.is_empty():
		_ai._assault_engaged = false
	# Profile attack timings/advantage gate NEW waves (ongoing assaults keep
	# streaming reinforcements; endgame fallback bypasses the gate).
	if commit_fighters and not _ai._assault_engaged and not endgame_fallback and _ai._profile != null:
		if not bool(plan.get("attack", false)):
			commit_fighters = false
	var attacked_this_step: bool = false
	if commit_fighters:
		var target: Node3D = _pick_attack_target()
		var target_is_town_center: bool = (
			target is BuildingEntity and target.get("definition") != null
			and (target.get("definition") as BuildingDefinition).building_id == &"building.town_center"
		)
		if target_is_town_center and _ai._tc_too_tough and fighters.size() < _ai.TOWN_CENTER_ASSAULT_MIN_FIGHTERS:
			target = null
		if target != null:
			attacked_this_step = true
			_ai._assault_engaged = true
			_request_combat_stance(attack_group, CombatStance.AGGRESSIVE)
			var target_id: int = int(target.get("entity_id"))
			var centroid: Vector3 = _fighters_centroid(attack_group)
			var target_health: float = (
				float(target.call("get_health")) if target.has_method("get_health") else -1.0
			)
			var target_max_health: float = (
				float(target.call("get_max_health")) if target.has_method("get_max_health") else 0.0
			)
			var same_target: bool = target_id == _ai._attack_last_target_id
			var unmoved: bool = (
				same_target and _ai._attack_last_centroid.is_finite()
				and _ai._planar_distance(centroid, _ai._attack_last_centroid) < 0.5
			)
			var undamaged: bool = (
				same_target and _ai._attack_last_target_health >= 0.0 and target_health >= 0.0
				and target_health >= _ai._attack_last_target_health - 0.01
			)
			if (
				target_is_town_center and same_target and target_max_health > 0.0
				and target_health > 0.0 and _ai._attack_last_target_health > target_health
				and target_health >= target_max_health * 0.97
				and _ai._planar_distance(centroid, target.global_position) <= _ai.ATTACK_APPROACH_DISTANCE
				and _ai._attack_last_centroid.is_finite()
				and _ai._planar_distance(_ai._attack_last_centroid, target.global_position) <= _ai.ATTACK_APPROACH_DISTANCE
				and _ai._attack_last_target_health - target_health < target_max_health * 0.05
			):
				_ai._tc_too_tough = true
			# Route only the far part of the squad toward a building while
			# fighters already in range keep their attack order; moving the
			# whole group every cycle used to cancel attacks whenever a new
			# reinforcement spawned at home.
			if (unmoved and undamaged):
				_ai._world.request_move(_ai._player_id, attack_group, target.global_position)
			elif target is BuildingEntity:
				var near_ids: Array[int] = []
				var far_ids: Array[int] = []
				for entity_id: int in attack_group:
					var fighter: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
					if fighter == null or not fighter.is_alive():
						continue
					if (
						_ai._planar_distance(fighter.global_position, target.global_position)
						<= _ai.ATTACK_APPROACH_DISTANCE
					):
						near_ids.append(entity_id)
					else:
						far_ids.append(entity_id)
				if not near_ids.is_empty():
					_ai._world.request_attack(_ai._player_id, near_ids, target_id)
				if not far_ids.is_empty():
					_ai._world.request_move(_ai._player_id, far_ids, target.global_position)
			else:
				_ai._world.request_attack(_ai._player_id, attack_group, target_id)
			_ai._attack_last_target_id = target_id
			_ai._attack_last_target_health = target_health
			_ai._attack_last_centroid = centroid
	_handle_attack_ships(ships)
	if not attacked_this_step:
		_try_contest_capture_site(fighters, home_position, threat_level)


func _handle_attack_ships(ships: Array[int]) -> void:
	if ships.is_empty() or _ai._world == null:
		return
	if _ai._naval_crossing_needed:
		# Transport ships are handled by the crossing state machine and should
		# not be ordered to attack across the map.
		var warships: Array[int] = []
		for ship_id: int in ships:
			var ship: SkirmishUnitEntity = _ai._world.get_unit_by_id(ship_id)
			if ship == null or ship.definition == null:
				continue
			if ship.definition.unit_id == _ai.TRANSPORT_SHIP_ID:
				continue
			warships.append(ship_id)
		ships = warships
		if ships.is_empty():
			return
	var naval_target: Node3D = _pick_naval_attack_target()
	if naval_target != null:
		_ai._world.request_attack(_ai._player_id, ships, int(naval_target.get("entity_id")))


func _current_army_value() -> float:
	if _ai._world == null:
		return 0.0
	var total: float = 0.0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit == null or not unit.is_alive() or unit.is_worker() or unit.is_naval():
			continue
		total += ThreatAssessor.estimate_unit_value({"definition": unit.definition})
	return total


func _execute_retreat(
	fighter_ids: Array[int], hero_ids: Array[int], plan: Dictionary, home_position: Vector3
) -> void:
	var retreat_ids: Array[int] = fighter_ids.duplicate()
	for hero_id: int in hero_ids:
		if _ai._should_commit_hero_to_attack(fighter_ids):
			retreat_ids.append(hero_id)
	if retreat_ids.is_empty():
		return
	var raw_point: Variant = plan.get("retreat_position", null)
	var retreat_point: Vector3 = home_position
	if raw_point is Vector3 and (raw_point as Vector3).is_finite() and (raw_point as Vector3) != Vector3.ZERO:
		retreat_point = raw_point as Vector3
	_request_combat_stance(retreat_ids, CombatStance.DEFEND)
	for entity_id: int in retreat_ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if _ai._planar_distance(unit.global_position, retreat_point) <= 3.0:
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(unit.get_move_target(), retreat_point) <= 1.5
		):
			continue
		_ai._world.request_move(_ai._player_id, [entity_id], retreat_point)


func _pick_home_defend_hotspot(home_position: Vector3) -> Dictionary:
	var raw_hotspots: Variant = _ai._last_threat_evaluation.get("hotspots", [])
	if not (raw_hotspots is Array):
		return {}
	var best: Dictionary = {}
	var best_threat: float = -1.0
	var best_distance: float = INF
	var buildings_checked: bool = false
	var own_buildings: Array[BuildingEntity] = []
	for raw: Variant in raw_hotspots as Array:
		if not (raw is Dictionary):
			continue
		var hotspot: Dictionary = raw as Dictionary
		var position: Vector3 = hotspot.get("position", Vector3.INF) as Vector3
		if not position.is_finite():
			continue
		var distance: float = _ai._planar_distance(position, home_position)
		var near_home: bool = distance <= AiTacticsRules.DEFAULT_DEFEND_LEASH_RADIUS
		if not near_home:
			if not buildings_checked:
				buildings_checked = true
				own_buildings = _ai._own_buildings()
			for building: BuildingEntity in own_buildings:
				if building == null or not building.is_alive() or building.definition == null:
					continue
				if _ai._planar_distance(position, building.global_position) <= _ai.HERO_DEFENSE_THREAT_RADIUS + 6.0:
					near_home = true
					break
		if not near_home:
			continue
		var threat: float = float(hotspot.get("threat", 0.0))
		if threat > best_threat + 0.0001 or (
			absf(threat - best_threat) <= 0.0001 and distance < best_distance - 0.0001
		):
			best_threat = threat
			best_distance = distance
			best = hotspot
	return best


func _execute_home_defense(
	fighter_ids: Array[int], home_position: Vector3, hotspot: Dictionary
) -> void:
	if fighter_ids.is_empty():
		return
	_request_combat_stance(fighter_ids, CombatStance.DEFEND)
	var hotspot_position: Vector3 = hotspot.get("position", Vector3.INF) as Vector3
	var defend_point: Vector3 = AiTacticsRules.pick_defend_point(home_position, hotspot_position)
	_ai._last_defend_point = defend_point
	var target: SkirmishUnitEntity = _pick_home_defense_target(hotspot)
	if target != null:
		var attack_ids: Array[int] = []
		for entity_id: int in fighter_ids:
			var fighter: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
			if fighter == null or not fighter.is_alive():
				continue
			if (
				fighter.definition != null and fighter.definition.can_convert
				and _ai._world.is_priest_channeling(fighter.entity_id)
			):
				continue
			attack_ids.append(entity_id)
		if not attack_ids.is_empty():
			_ai._world.request_attack(_ai._player_id, attack_ids, target.entity_id)
			return
	for entity_id: int in fighter_ids:
		var fighter: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if fighter == null or not fighter.is_alive():
			continue
		if _ai._planar_distance(fighter.global_position, defend_point) <= 2.5:
			continue
		if (
			fighter.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(fighter.get_move_target(), defend_point) <= 1.5
		):
			continue
		_ai._world.request_move(_ai._player_id, [entity_id], defend_point)


func _pick_home_defense_target(hotspot: Dictionary) -> SkirmishUnitEntity:
	var raw_ids: Variant = hotspot.get("enemy_ids", [])
	if not (raw_ids is Array):
		return null
	var hostiles: Array[int] = _ai._hostile_player_ids()
	var home_position: Vector3 = _ai._get_own_town_center_position()
	var best: SkirmishUnitEntity = null
	var best_distance: float = INF
	for raw_id: Variant in raw_ids as Array:
		var enemy: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
		if enemy == null or not enemy.is_alive() or enemy.is_naval():
			continue
		if not hostiles.has(enemy.owner_player_id):
			continue
		if not _ai._is_enemy_observed(enemy):
			continue
		var distance: float = _ai._planar_distance(enemy.global_position, home_position)
		if distance > AiTacticsRules.DEFAULT_DEFEND_LEASH_RADIUS + _ai.HERO_DEFENSE_THREAT_RADIUS:
			continue
		if (
			best == null or distance < best_distance - 0.0001
			or (absf(distance - best_distance) <= 0.0001 and enemy.entity_id < best.entity_id)
		):
			best = enemy
			best_distance = distance
	return best


func _try_contest_capture_site(
	fighter_ids: Array[int], home_position: Vector3, threat_level: float
) -> void:
	if _ai._world == null or not _ai._world.has_method("get_capture_sites"):
		return
	if _ai._naval_crossing_needed and not _ai._has_landed_attackers():
		return
	var raw_sites: Variant = _ai._world.call("get_capture_sites")
	if not (raw_sites is Array) or (raw_sites as Array).is_empty():
		_ai._site_target_site_id = &""
		_ai._site_target_position = Vector3.INF
		return
	var own_team: int = _ai._world.get_player_team(_ai._player_id)
	var safety_threshold: float = (
		(_ai._profile.defend_threat_threshold if _ai._profile != null else 0.5) * _ai.SITE_CONTEST_SAFETY_FACTOR
	)
	var selected: Dictionary = AiTacticsRules.select_contest_site(
		raw_sites as Array, own_team, home_position, _ai._own_age_order(), threat_level,
		_ai._retreating, _ai.SITE_CONTEST_MIN_AGE_ORDER, safety_threshold
	)
	if selected.is_empty():
		_ai._site_target_site_id = &""
		_ai._site_target_position = Vector3.INF
		return
	var site_id: StringName = selected["site_id"] as StringName
	var position: Vector3 = selected["position"] as Vector3
	_ai._site_target_site_id = site_id
	_ai._site_target_position = position
	var squad_size: int = AiTacticsRules.site_squad_size(fighter_ids.size(), _ai.SITE_CONTEST_MAX_SQUAD)
	if squad_size <= 0:
		return
	var sorted_ids: Array[int] = fighter_ids.duplicate()
	sorted_ids.sort_custom(func(a: int, b: int) -> bool:
		var unit_a: SkirmishUnitEntity = _ai._world.get_unit_by_id(a)
		var unit_b: SkirmishUnitEntity = _ai._world.get_unit_by_id(b)
		var da: float = _ai._planar_distance(unit_a.global_position, position) if unit_a != null else INF
		var db: float = _ai._planar_distance(unit_b.global_position, position) if unit_b != null else INF
		if absf(da - db) > 0.0001:
			return da < db
		return a < b)
	var capture_radius: float = 4.5
	var raw_snapshot: Variant = _ai._world.call("get_capture_site", site_id)
	if raw_snapshot is Dictionary:
		var snapshot: Dictionary = raw_snapshot as Dictionary
		var raw_definition: Variant = snapshot.get("definition", null)
		if raw_definition is Object:
			var raw_radius: Variant = (raw_definition as Object).get("capture_radius")
			if raw_radius is float or raw_radius is int:
				capture_radius = maxf(float(raw_radius), 0.5)
	var squad: Array[int] = []
	for index: int in range(mini(squad_size, sorted_ids.size())):
		var entity_id: int = sorted_ids[index]
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if (
			unit.definition != null and unit.definition.can_convert
			and _ai._world.is_priest_channeling(entity_id)
		):
			continue
		squad.append(entity_id)
		if _ai._planar_distance(unit.global_position, position) <= capture_radius * 0.6:
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(unit.get_move_target(), position) <= 1.5
		):
			continue
		_ai._world.request_move(_ai._player_id, [entity_id], position)
	if not squad.is_empty():
		_request_combat_stance(squad, CombatStance.DEFEND)


func _request_combat_stance(unit_ids: Array[int], stance: StringName) -> bool:
	if _ai._world == null or unit_ids.is_empty() or not _ai._world.has_method("request_set_stance"):
		return false
	var raw: Variant = _ai._world.call("request_set_stance", _ai._player_id, unit_ids, stance)
	if raw is bool:
		return bool(raw)
	if raw is Dictionary:
		return bool((raw as Dictionary).get("ok", false))
	return true


func _fighters_centroid(fighter_ids: Array[int]) -> Vector3:
	var sum := Vector3.ZERO
	var count: int = 0
	for entity_id: int in fighter_ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		sum += unit.global_position
		count += 1
	if count <= 0:
		return Vector3.ZERO
	return sum / float(count)


func _can_assault_town_center() -> bool:
	if _ai._elapsed >= _ai.TOWN_CENTER_ASSAULT_SECONDS:
		return true
	var fighters: int = 0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit.is_alive() and not unit.is_worker() and not unit.is_naval() and not _ai._is_hero_unit(unit):
			fighters += 1
	return fighters >= _ai.TOWN_CENTER_ASSAULT_MIN_FIGHTERS


func _pick_naval_attack_target() -> Node3D:
	var best: Node3D = null
	var best_distance: float = INF
	var hostiles: Array[int] = _ai._hostile_player_ids()
	var own_naval_positions: Array[Vector3] = []
	for own: SkirmishUnitEntity in _ai._own_units():
		if own.is_alive() and own.is_naval():
			own_naval_positions.append(own.global_position)
	if not own_naval_positions.is_empty():
		for hostile_id: int in hostiles:
			for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
				if not unit.is_alive() or not unit.is_naval():
					continue
				for own_position: Vector3 in own_naval_positions:
					var distance: float = _ai._planar_distance(unit.global_position, own_position)
					if distance < best_distance:
						best_distance = distance
						best = unit
	if best != null:
		return best
	if not _can_assault_town_center():
		return null
	var own_origin: Vector3 = _ai._get_own_town_center_position()
	var nearest_building: BuildingEntity = null
	var nearest_distance: float = INF
	for hostile_id: int in hostiles:
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building.definition == null:
				continue
			if building.definition.building_id == &"building.town_center":
				return building
			var building_distance: float = _ai._planar_distance(building.global_position, own_origin)
			if building_distance < nearest_distance:
				nearest_distance = building_distance
				nearest_building = building
	if nearest_building != null:
		return nearest_building
	return _pick_attack_target()


func _hostiles_defenseless(hostiles: Array[int]) -> bool:
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if unit.is_alive() and not unit.is_worker():
				return false
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building.definition == null:
				continue
			if building.definition.building_id != &"building.town_center":
				return false
	return true


func _pick_attack_target() -> Node3D:
	var hostiles: Array[int] = _ai._hostile_player_ids()
	var assaulting: bool = _can_assault_town_center()
	var defenseless: bool = _hostiles_defenseless(hostiles)
	if assaulting or defenseless:
		for hostile_id: int in hostiles:
			for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
				if building.definition != null and building.definition.building_id == &"building.town_center":
					return building
	var best: Node3D = null
	var best_distance: float = INF
	var origin: Vector3 = _ai._get_own_town_center_position()
	if assaulting:
		# Post-gate: cut the economy first (workers) so a rebuilt Town Center
		# cannot be sustained, then the army, then remaining structures.
		for hostile_id: int in hostiles:
			for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
				if not unit.is_alive() or not unit.is_worker():
					continue
				var worker_distance: float = _ai._planar_distance(unit.global_position, origin)
				if worker_distance < best_distance:
					best_distance = worker_distance
					best = unit
		if best != null:
			return best
		for hostile_id: int in hostiles:
			for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
				if not unit.is_alive():
					continue
				var unit_distance: float = _ai._planar_distance(unit.global_position, origin)
				if unit_distance < best_distance:
					best_distance = unit_distance
					best = unit
		if best != null:
			return best
		for hostile_id: int in hostiles:
			for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
				if building.definition != null and building.definition.building_id == &"building.town_center":
					continue
				var building_distance: float = _ai._planar_distance(building.global_position, origin)
				if building_distance < best_distance:
					best_distance = building_distance
					best = building
		return best
	if defenseless:
		# Only workers remain: hunt them to complete the elimination.
		for hostile_id: int in hostiles:
			for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
				if not unit.is_alive():
					continue
				var unit_distance: float = _ai._planar_distance(unit.global_position, origin)
				if unit_distance < best_distance:
					best_distance = unit_distance
					best = unit
		return best
	# Pre-gate: fight hostile military units only. Workers, production and
	# outlying structures are left alone so both sides can age up before the
	# assault gate opens.
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if not unit.is_alive() or unit.is_worker() or unit.is_naval():
				continue
			var unit_distance: float = _ai._planar_distance(unit.global_position, origin)
			if unit_distance < best_distance:
				best_distance = unit_distance
				best = unit
	return best
