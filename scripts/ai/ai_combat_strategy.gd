class_name AiCombatStrategy
extends RefCounted
## Attack/defense/retreat strategy extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")

const STAGING_MIN_SPEED: float = 2.0
const STAGING_GRACE_SECONDS: float = 6.0
const STAGING_ARRIVE_DISTANCE: float = 7.0
const STAGING_BREAK_DISTANCE: float = 18.0
const ESCORT_ENGAGE_RADIUS: float = 18.0
const ESCORT_LEASH_RADIUS: float = 7.0
## Shore bombardment reach (shortest warship range minus a safety margin).
const COASTAL_REACH: float = 5.5

var _ai: SkirmishAiController = null
## building entity_id -> true when ships can bombard it from the water.
var _coastal_buildings: Dictionary = {}


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _run_attack_step() -> void:
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	var fighters: Array[int] = []
	var hero_ids: Array[int] = []
	var ships: Array[int] = []
	for unit: SkirmishUnitEntity in _ai._query_cache._own_hero_units():
		if unit.is_alive():
			hero_ids.append(unit.entity_id)
	for unit: SkirmishUnitEntity in _ai._query_cache._own_fighter_units():
		# A channeling Priest stays put so attack orders never break its channel.
		if (
			unit.definition != null and unit.definition.can_convert
			and _ai._world.is_priest_channeling(unit.entity_id)
		):
			continue
		fighters.append(unit.entity_id)
	for unit: SkirmishUnitEntity in _ai._query_cache._own_ship_units():
		if unit.is_alive():
			ships.append(unit.entity_id)
	var plan: Dictionary = _ai._last_plan
	if plan.is_empty():
		_ai._refresh_strategic_plan()
		plan = _ai._last_plan
	if prof != null:
		t = prof.lap(&"attack.classify", t)
	if _ai._colony_planner.is_island_map():
		# Island maps always command each island group on its own island; land
		# units (and siege weapons) can never be ordered across open water.
		_ai._crossing_combat.run(hero_ids, ships)
		if prof != null:
			prof.lap(&"attack.crossing", t)
		return
	var home_position: Vector3 = _ai._get_own_town_center_position()
	var threat_level: float = float(plan.get("threat_level", _ai.get_assessed_threat_level()))
	var defend_threshold: float = _ai._profile.defend_threat_threshold if _ai._profile != null else 0.5
	var morale_enabled: bool = _ai._world.is_combat_morale_enabled()
	var morale_retreat: bool = AiTacticsRules.should_morale_retreat(
		_ai._profile, _ai._last_morale_summary, morale_enabled
	)
	var planner_retreat: bool = bool(plan.get("retreat", false)) and _ai._retreat_cooldown <= 0.0
	if planner_retreat or morale_retreat:
		if not _ai._retreating:
			_ai._retreating = true
			_ai._retreat_cooldown = _ai.RETREAT_REGROUP_SECONDS
			if _ai._assault_engaged:
				_ai._attack_failed_waves = mini(_ai._attack_failed_waves + 1, 4)
				_ai._attack_wave_cooldown = maxf(
					_ai._attack_wave_cooldown, 12.0 + 4.0 * float(_ai._attack_failed_waves)
				)
			_ai._assault_engaged = false
			_ai._army_peak_value = _current_army_value()
		_execute_retreat(fighters, hero_ids, plan, home_position)
		_ai._site_target_site_id = &""
		_ai._site_target_position = Vector3.INF
		_ai._home_defending = false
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
	if prof != null:
		t = prof.lap(&"attack.hero", t)
	# Home defense: profile defend threshold / planner defend stance pulls the
	# army to the threatened home hotspot (or the Town Center) instead of
	# feeding an attack wave into an incursion.
	# The planner already resolves defend vs overwhelming attack; defense runs
	# on its defend stance or whenever a hostile hotspot actually threatens
	# home/buildings (never recalls a winning wave because of a far fight).
	var planned_stance: StringName = plan.get("stance", &"build_up") as StringName
	var hotspot: Dictionary = _pick_home_defend_hotspot(home_position)
	var home_threat_level: float = (
		float(hotspot.get("threat", threat_level)) if not hotspot.is_empty() else 0.0
	)
	var home_defend_active: bool = AiTacticsRules.should_hold_home_defense(
		planned_stance == StrategicPlanner.STANCE_DEFEND,
		not hotspot.is_empty(),
		home_threat_level,
		defend_threshold,
		_ai._home_defending
	)
	_ai._home_defending = home_defend_active
	if prof != null:
		t = prof.lap(&"attack.hotspot", t)
	if home_defend_active:
		_execute_home_defense(fighters, home_position, hotspot)
		if prof != null:
			t = prof.lap(&"attack.home_defense", t)
		_handle_attack_ships(ships)
		return
	# Reset wave-failure memory once the previous target is gone (destroyed).
	if _ai._attack_last_target_id > 0:
		var previous: Node3D = _ai._world.get_building_by_id(_ai._attack_last_target_id)
		if previous == null:
			previous = _ai._world.get_unit_by_id(_ai._attack_last_target_id)
		if previous == null or not is_instance_valid(previous) or not previous.is_inside_tree():
			_ai._attack_failed_waves = 0
			_ai._attack_wave_cooldown = 0.0
			_ai._attack_last_target_id = 0
	# A squad reduced to a single survivor still commits when the AI has lost
	# its settlement heart or all workers; heroes never attack alone.
	var endgame_fallback: bool = _ai._get_own_town_center() == null or _ai._own_workers().is_empty()
	var min_force: int = AiProgressionRules.min_attack_force(
		_ai._own_age_order(), _ai._elapsed, _ai.MIN_ATTACK_ARMY, _ai._attack_failed_waves
	)
	var explicit_threshold: int = _ai.get_attack_army_threshold_override()
	if explicit_threshold > 0:
		min_force = maxi(min_force, explicit_threshold)
	# Each wave rolls its own style and force so its size, target and approach
	# cannot be anticipated from the previous one.
	if _ai._wave_spent and not _ai._assault_engaged:
		_ai._wave_spent = false
		_ai._variety.roll_wave()
	min_force = maxi(min_force + _ai._variety.wave_force_offset, 3)
	var commit_fighters: bool = fighters.size() >= min_force
	if not commit_fighters and fighters.size() >= 1:
		commit_fighters = _ai._assault_engaged or endgame_fallback
	if fighters.is_empty():
		if _ai._assault_engaged:
			_ai._attack_failed_waves = mini(_ai._attack_failed_waves + 1, 4)
			_ai._attack_wave_cooldown = maxf(
				_ai._attack_wave_cooldown, 10.0 + 3.0 * float(_ai._attack_failed_waves)
			)
		_ai._assault_engaged = false
	if (
		commit_fighters and not _ai._assault_engaged and not endgame_fallback
		and _ai._attack_wave_cooldown > 0.0
	):
		commit_fighters = false
	# Profile attack timings/advantage gate NEW waves (ongoing assaults keep
	# streaming reinforcements; endgame fallback bypasses the gate).
	if commit_fighters and not _ai._assault_engaged and not endgame_fallback and _ai._profile != null:
		if not bool(plan.get("attack", false)):
			commit_fighters = false
	var attacked_this_step: bool = false
	if commit_fighters:
		var target: Node3D = _pick_attack_target()
		if prof != null:
			t = prof.lap(&"attack.pick_target", t)
		if target == null and _ai._assault_engaged:
			# Target became unreachable/cooled down: regroup instead of
			# reissuing the same failed attack order every cycle.
			_ai._assault_engaged = false
			_ai._attack_wave_cooldown = maxf(_ai._attack_wave_cooldown, 8.0)
		if target != null:
			if not _ai._assault_engaged:
				_ai._begin_attack_wave_composition()
				_ai._wave_spent = true
				_begin_wave_staging(_fighters_centroid(attack_group), target)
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
			if target_id != _ai._attack_last_target_id:
				_ai._attack_target_since = _ai._elapsed
				_ai._assault_wave_fighters = attack_group.size()
			var health_ratio: float = (
				target_health / maxf(target_max_health, 1.0) if target_health >= 0.0 else -1.0
			)
			if health_ratio >= 0.0 and target_id > 0:
				if _ai._action_memory.update_target_progress(target_id, health_ratio, _ai._elapsed):
					# No meaningful damage in the progress window: cool down this
					# target and pick a softer one / regroup for a bigger wave.
					if target is BuildingEntity and target.get("definition") != null \
							and (target.get("definition") as BuildingDefinition).building_id == &"building.town_center":
						_ai._tc_too_tough = true
					_ai._assault_engaged = false
					_ai._attack_wave_cooldown = maxf(_ai._attack_wave_cooldown, 14.0)
					target = null
			if target != null and _hold_for_staging(attack_group, centroid, target):
				attacked_this_step = true
			elif target != null:
				attacked_this_step = true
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
					target is BuildingEntity and target.get("definition") != null
					and (target.get("definition") as BuildingDefinition).building_id == &"building.town_center"
					and same_target and target_max_health > 0.0 and target_health > 0.0
					and _ai._attack_last_target_health > target_health
					and target_health >= target_max_health * 0.97
					and _ai._planar_distance(centroid, target.global_position) <= _ai.ATTACK_APPROACH_DISTANCE
					and _ai._attack_last_centroid.is_finite()
					and _ai._planar_distance(_ai._attack_last_centroid, target.global_position) <= _ai.ATTACK_APPROACH_DISTANCE
					and _ai._attack_last_target_health - target_health < target_max_health * 0.05
				):
					_ai._tc_too_tough = true
					_ai._action_memory.cooldown_target(target_id, _ai._elapsed, 60.0)
				if unmoved and undamaged:
					_move_ids_toward(attack_group, target.global_position, target_id)
				elif target is BuildingEntity:
					var near_ids: Array[int] = []
					var far_ids: Array[int] = []
					for entity_id: int in attack_group:
						var fighter: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
						if fighter == null or not fighter.is_alive():
							continue
						if (
							fighter.get_task() == SkirmishUnitEntity.TASK_ATTACK
							and fighter.get_task_target_id() == target_id
						):
							continue
						if (
							_ai._planar_distance(fighter.global_position, target.global_position)
							<= _ai.ATTACK_APPROACH_DISTANCE
						):
							near_ids.append(entity_id)
						else:
							far_ids.append(entity_id)
					if not near_ids.is_empty():
						_request_attack(near_ids, target_id)
					if not far_ids.is_empty():
						_move_ids_toward(far_ids, target.global_position, 0)
				else:
					var fresh_ids: Array[int] = []
					for entity_id: int in attack_group:
						var fighter: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
						if fighter == null or not fighter.is_alive():
							continue
						if (
							fighter.get_task() == SkirmishUnitEntity.TASK_ATTACK
							and fighter.get_task_target_id() == target_id
						):
							continue
						fresh_ids.append(entity_id)
					if not fresh_ids.is_empty():
						_request_attack(fresh_ids, target_id)
				_ai._attack_last_target_id = target_id
				_ai._attack_last_target_health = target_health
				_ai._attack_last_centroid = centroid
				_ai._assault_wave_fighters = maxi(_ai._assault_wave_fighters, attack_group.size())
		if prof != null:
			t = prof.lap(&"attack.orders", t)
	_handle_attack_ships(ships)
	if prof != null:
		t = prof.lap(&"attack.ships", t)
	if not attacked_this_step:
		_try_contest_capture_site(fighters, home_position, threat_level)
		if prof != null:
			prof.lap(&"attack.contest_site", t)


## True when the tracked attack target was removed/destroyed and the squad is
## free to immediately acquire and order the next hostile target.
func _should_retarget_after_target_lost() -> bool:
	if _ai._world == null:
		return false
	var target_destroyed: bool = false
	if _ai._attack_last_target_id > 0:
		var previous: Node3D = _ai._world.get_entity_by_id(_ai._attack_last_target_id)
		target_destroyed = (
			previous == null or not is_instance_valid(previous) or not previous.is_inside_tree()
			or (previous.has_method("is_alive") and not bool(previous.call("is_alive")))
		)
	return AiTacticsRules.should_retarget_after_target_lost(
		_ai._attack_last_target_id, target_destroyed, _ai._retreating,
		_ai._home_defending, bool(_ai._last_plan.get("retreat", false))
	)


## Off-axis approach of a flanking wave: the squad first gathers at a seeded
## point beside the direct line, then attacks from there.
func _begin_wave_staging(centroid: Vector3, target: Node3D) -> void:
	_ai._wave_staging = Vector3.INF
	var point: Vector3 = _ai._variety.flank_point(centroid, target.global_position)
	if not point.is_finite() or not _ai._world.get_bounds().has_point(Vector2(point.x, point.z)):
		return
	var flat := Vector2(point.x, point.z)
	_ai._wave_staging = _ai._world.resolve_reachable_destination(flat, flat)
	_ai._wave_staging_until = (
		_ai._elapsed + _ai._planar_distance(centroid, point) / STAGING_MIN_SPEED + STAGING_GRACE_SECONDS
	)


func _hold_for_staging(ids: Array[int], centroid: Vector3, target: Node3D) -> bool:
	if not _ai._wave_staging.is_finite():
		return false
	if (
		_ai._elapsed >= _ai._wave_staging_until
		or _ai._planar_distance(centroid, _ai._wave_staging) <= STAGING_ARRIVE_DISTANCE
		or _ai._planar_distance(centroid, target.global_position) <= STAGING_BREAK_DISTANCE
	):
		_ai._wave_staging = Vector3.INF
		return false
	_move_ids_toward(ids, _ai._wave_staging, 0)
	return true


## Orders warships only: transports follow their voyages and Merchant Cogs keep
## trading. Loaded transports get an escort before any other naval target.
func _handle_attack_ships(ships: Array[int]) -> void:
	if ships.is_empty() or _ai._world == null:
		return
	var warships: Array[int] = []
	for ship_id: int in ships:
		var ship: SkirmishUnitEntity = _ai._world.get_unit_by_id(ship_id)
		if ship == null or ship.definition == null:
			continue
		if ship.definition.unit_id in [_ai.TRANSPORT_SHIP_ID, _ai.MERCHANT_COG_ID]:
			continue
		warships.append(ship_id)
	if warships.is_empty():
		return
	var escort: Vector3 = Vector3.INF
	if _ai._naval_crossing_needed:
		escort = _ai._naval_crossing.get_escort_position()
	var naval_target: Node3D = _pick_naval_attack_target(warships)
	if escort.is_finite() and (
		naval_target == null
		or _ai._planar_distance(naval_target.global_position, escort) > ESCORT_ENGAGE_RADIUS
	):
		var late: Array[int] = []
		for ship_id: int in warships:
			var ship: SkirmishUnitEntity = _ai._world.get_unit_by_id(ship_id)
			if _ai._planar_distance(ship.global_position, escort) > ESCORT_LEASH_RADIUS:
				late.append(ship_id)
		if not late.is_empty():
			_request_move(late, escort, "escort")
		return
	if naval_target != null:
		_request_attack(warships, int(naval_target.get("entity_id")))


func _current_army_value() -> float:
	if _ai._world == null:
		return 0.0
	var total: float = 0.0
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit == null:
			continue
		var unit_state: UnitState = unit._state
		if unit_state == null or not unit_state._is_alive:
			continue
		if unit._is_worker_cached or unit._is_naval_cached or unit.definition == null:
			continue
		if _ai._threat_assessor != null:
			total += _ai._threat_assessor._cached_definition_value(unit.definition)
		else:
			total += ThreatAssessor.estimate_definition_value(unit.definition)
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
		_request_move([entity_id], retreat_point, "retreat")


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
	# A hotspot accepted because it threatens an owned building outside the
	# home leash must be defended locally, not converted into a march home.
	if (
		hotspot_position.is_finite()
		and _ai._planar_distance(defend_point, home_position) <= 0.5
		and _ai._planar_distance(hotspot_position, home_position) > 0.5
	):
		defend_point = hotspot_position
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
			_request_attack(attack_ids, target.entity_id)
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
		_request_move([entity_id], defend_point, "defend")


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
	fighter_ids: Array[int], home_position: Vector3, threat_level: float, island: int = -1
) -> void:
	if _ai._world == null or not _ai._world.has_method("get_capture_sites"):
		return
	var raw_sites: Variant = _ai._world.call("get_capture_sites")
	if island >= 0 and raw_sites is Array:
		raw_sites = (raw_sites as Array).filter(func(site: Dictionary) -> bool:
			return _ai._naval_crossing.island_of(site.get("position", Vector3.INF) as Vector3) == island)
	if not (raw_sites is Array) or (raw_sites as Array).is_empty():
		_ai._site_target_site_id = &""
		_ai._site_target_position = Vector3.INF
		return
	var own_team: int = _ai._world.get_player_team(_ai._player_id)
	var safety_threshold: float = (
		(_ai._profile.defend_threat_threshold if _ai._profile != null else 0.5) * _ai.SITE_CONTEST_SAFETY_FACTOR
	)
	# Only a real home-area hotspot blocks site duty: combat around the distant
	# site itself raises global threat but must not pull the squad home.
	var site_home_hotspot: Dictionary = _pick_home_defend_hotspot(home_position)
	var home_threat: float = (
		float(site_home_hotspot.get("threat", threat_level)) if not site_home_hotspot.is_empty() else 0.0
	)
	var selected: Dictionary = AiTacticsRules.select_site_mission(
		raw_sites as Array, own_team, home_position, _ai._own_age_order(), home_threat,
		_ai._retreating, _ai._site_target_site_id, _ai.SITE_CONTEST_MIN_AGE_ORDER,
		safety_threshold, true
	)
	if selected.is_empty():
		_ai._site_target_site_id = &""
		_ai._site_target_position = Vector3.INF
		return
	var site_id: StringName = selected["site_id"] as StringName
	var position: Vector3 = selected["position"] as Vector3
	var mode: StringName = selected.get("mode", &"contest") as StringName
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
	var hold_radius: float = AiTacticsRules.site_hold_radius(capture_radius)
	# Owned/contested site guard: fight visible hostiles near the site post
	# instead of idling or drifting home, without chasing across the map.
	var near_target: Node3D = null
	if mode != &"contest":
		var engage_radius: float = AiTacticsRules.site_guard_engage_radius(capture_radius)
		near_target = _nearest_hostile_unit(
			_ai._hostile_player_ids(), position, false, false, engage_radius
		)
	var target_id: int = int(near_target.get("entity_id")) if near_target != null else 0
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
		if _ai._planar_distance(unit.global_position, position) <= hold_radius:
			# Re-anchor a stale move order (e.g. a cleared home-defense move)
			# instead of letting the guard keep walking away from the site.
			if (
				unit.get_task() == SkirmishUnitEntity.TASK_MOVE
				and _ai._planar_distance(unit.get_move_target(), position) > 1.5
			):
				_request_move([entity_id], position, "site_reanchor")
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_ATTACK
			and target_id > 0 and unit.get_task_target_id() == target_id
		):
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(unit.get_move_target(), position) <= 1.5
		):
			continue
		_request_move([entity_id], position, "site")
	if squad.is_empty():
		return
	_request_combat_stance(squad, CombatStance.DEFEND)
	if target_id <= 0:
		return
	var attack_ids: Array[int] = []
	for entity_id: int in squad:
		var fighter: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if fighter == null or not fighter.is_alive():
			continue
		if (
			fighter.get_task() == SkirmishUnitEntity.TASK_ATTACK
			and fighter.get_task_target_id() == target_id
		):
			continue
		attack_ids.append(entity_id)
	if not attack_ids.is_empty():
		_request_attack(attack_ids, target_id)


func _request_move(ids: Array[int], position: Vector3, tag: String = "") -> void:
	_ai._order_gate().request_move(ids, position, tag)


func _request_attack(ids: Array[int], target_id: int) -> void:
	_ai._order_gate().request_attack(ids, target_id)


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


## True when some navigable water lies within bombardment reach of
## [param building]; ordering ships at inland targets only strands them.
func _is_coastal(building: BuildingEntity, ship_position: Vector3) -> bool:
	if not _coastal_buildings.has(building.entity_id):
		var water: Vector3 = _ai._world.find_nearest_naval_water_point(
			building.global_position, COASTAL_REACH
		)
		_coastal_buildings[building.entity_id] = water != Vector3.INF and _ai._world.can_naval_reach(
			Vector2(ship_position.x, ship_position.z), Vector2(water.x, water.z)
		)
	return bool(_coastal_buildings[building.entity_id])


func _pick_naval_attack_target(ships: Array[int] = []) -> Node3D:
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
	if ships.is_empty():
		return null
	var lead: SkirmishUnitEntity = _ai._world.get_unit_by_id(ships[0])
	if lead == null:
		return null
	var nearest_building: BuildingEntity = null
	var nearest_distance: float = INF
	for hostile_id: int in hostiles:
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building.definition == null or not _is_coastal(building, lead.global_position):
				continue
			var distance: float = (
				_ai._planar_distance(building.global_position, lead.global_position)
				* _ai._variety.target_bias(building.entity_id, hostile_id)
			)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_building = building
	return nearest_building


func _hostiles_defenseless(hostiles: Array[int]) -> bool:
	for hostile_id: int in hostiles:
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if not unit.is_alive() or unit.is_worker():
				continue
			if not _is_target_observable(unit):
				return false
			return false
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building.definition == null:
				continue
			if not _is_target_observable(building):
				return false
			if building.definition.building_id != &"building.town_center":
				return false
	return true


func _move_ids_toward(ids: Array[int], target_position: Vector3, attack_target_id: int) -> void:
	var move_ids: Array[int] = []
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
		move_ids.append(entity_id)
	if not move_ids.is_empty():
		_request_move(move_ids, target_position, "approach")


func _is_target_observable(entity: Node3D) -> bool:
	if entity == null or not is_instance_valid(entity) or not entity.is_inside_tree():
		return false
	if not _ai._world.is_fog_enabled() or not _ai._world.has_method("is_entity_visible_to"):
		return true
	return bool(_ai._world.is_entity_visible_to(_ai._player_id, entity))


func _target_is_usable(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not _is_target_observable(target):
		return false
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
			var distance: float = _ai._planar_distance(unit.global_position, origin)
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
				_ai._planar_distance(building.global_position, origin)
				* _ai._variety.target_bias(building.entity_id, hostile_id)
			)
			if priority < best_priority or (priority == best_priority and distance < best_distance):
				best_priority = priority
				best_distance = distance
				best = building
	return best


func _is_military_production(building_id: StringName) -> bool:
	var text: String = String(building_id)
	return (
		text.contains("barracks") or text.contains("archery_range")
		or text.contains("stable") or text.contains("siege_foundry")
		or text.contains("command_post")
	)


func _pick_attack_target() -> Node3D:
	var hostiles: Array[int] = _ai._hostile_player_ids()
	var assaulting: bool = _can_assault_town_center()
	var defenseless: bool = _hostiles_defenseless(hostiles)
	var origin: Vector3 = _ai._get_own_town_center_position()
	if not assaulting and not defenseless:
		# Pre-gate: fight visible hostile military units only.
		return _nearest_hostile_unit(hostiles, origin, false, false, INF, true)
	# Raiding and siege waves slip past the field army for their objective.
	if assaulting and _ai._variety.wave_style == AiVariety.STYLE_RAID:
		var raid_target: Node3D = _nearest_hostile_unit(hostiles, origin, true, true, INF, true)
		if raid_target != null:
			return raid_target
	elif assaulting and _ai._variety.wave_style == AiVariety.STYLE_SIEGE:
		var siege_target: Node3D = _nearest_hostile_building(hostiles, origin, true, false)
		if siege_target != null:
			return siege_target
	# Clear visible defenders first so workers/buildings are not attacked
	# while the enemy army is still free to hit the wave.
	var defender: Node3D = _nearest_hostile_unit(hostiles, origin, false, false, INF, true)
	if defender != null:
		return defender
	if assaulting:
		# Post-gate: cut economy workers first, then soft production/economy
		# buildings; only hit the Town Center when the wave can actually hurt
		# it (or it is the last remaining target and not on no-progress cooldown).
		var worker_target: Node3D = _nearest_hostile_unit(hostiles, origin, true, true, INF, true)
		if worker_target != null:
			return worker_target
	var soft_building: Node3D = _nearest_hostile_building(hostiles, origin, true, false)
	if soft_building != null:
		return soft_building
	if defenseless:
		var last_unit: Node3D = _nearest_hostile_unit(hostiles, origin, false, true)
		if last_unit != null:
			return last_unit
	var town_center: Node3D = _nearest_hostile_building(hostiles, origin, false, true)
	if town_center == null:
		return null
	var fighter_count: int = _ai._count_fighters()
	var required_force: int = _too_tough_required_force()
	if _ai._tc_too_tough and fighter_count < required_force:
		return null
	return town_center


func _too_tough_required_force() -> int:
	return _ai.TOWN_CENTER_ASSAULT_MIN_FIGHTERS + 4 + mini(_ai._attack_failed_waves, 4) * 2
