class_name AiHeroBehavior
extends RefCounted
## Nation hero posture/escort behavior extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _hero_unit_ids() -> Array[int]:
	var result: Array[int] = []
	if _ai._world == null:
		return result
	for unit: SkirmishUnitEntity in _ai._query_cache._own_hero_units():
		if unit.is_alive():
			result.append(unit.entity_id)
	return result


func _army_fighter_ids() -> Array[int]:
	var result: Array[int] = []
	if _ai._world == null:
		return result
	for unit: SkirmishUnitEntity in _ai._query_cache._own_fighter_units():
		if not unit.is_alive():
			continue
		if (
			unit.definition != null and unit.definition.can_convert
			and _ai._world.is_priest_channeling(unit.entity_id)
		):
			continue
		result.append(unit.entity_id)
	return result


func _should_commit_hero_to_attack(army_ids: Array[int] = []) -> bool:
	if _ai._world == null or _hero_unit_ids().is_empty():
		return false
	for hero_id: int in _hero_unit_ids():
		var hero_unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(hero_id)
		if _hero_needs_emergency(hero_unit):
			return false
	var escorts: int = 0
	if army_ids.is_empty():
		escorts = _army_fighter_ids().size()
	else:
		# Callers pass _army_fighter_ids()/_run_attack_step fighters, which are
		# already living non-worker non-naval non-hero land units; avoid one
		# world lookup per fighter just to recount the same filtered list.
		escorts = army_ids.size()
	var home_threatened: bool = _find_hero_defense_target(get_hero_defense_post_position()) != null
	return _ai.is_hero_release_allowed(_ai._elapsed, _ai._own_age_order(), escorts, home_threatened)


func get_hero_defense_post_position() -> Vector3:
	if _ai._world == null:
		return Vector3.ZERO
	var town_center: BuildingEntity = _ai._get_own_town_center()
	if town_center != null:
		return town_center.position + _hero_defense_offset(town_center.position)
	var fallback: BuildingEntity = null
	var own_buildings: Array[BuildingEntity] = _ai._own_buildings()
	for building: BuildingEntity in own_buildings:
		if not building.is_constructed() or building.definition == null:
			continue
		if (
			_ai.HERO_DEFENSE_POST_BUILDING_IDS.has(building.definition.building_id)
			or _ai._is_tiered_production_building(building.definition.building_id)
		):
			fallback = building
			break
	if fallback == null:
		for building: BuildingEntity in own_buildings:
			if building.is_constructed() and building.definition != null:
				fallback = building
				break
	if fallback != null:
		return fallback.position + _ai.HERO_DEFENSE_POST_OFFSET
	return _ai._get_own_town_center_position() + _ai.HERO_DEFENSE_POST_OFFSET


## Shared-island bases sit close enough that the fixed offset can point the
## hero post at a neighbouring base's contested workers, starting an early
## fight. On those layouts place the post radially outward from the map centre
## (toward the coast, away from every ring neighbour) when it is walkable.
func _hero_defense_offset(town_center_position: Vector3) -> Vector3:
	var fallback: Vector3 = _ai.HERO_DEFENSE_POST_OFFSET
	if _ai._world == null or not _ai._colony_planner.is_island_map():
		return fallback
	var home: int = _ai._naval_crossing.home_island()
	if not _ai._naval_crossing._hostile_islands().has(home):
		return fallback
	var bounds: Rect2 = _ai._world.get_bounds()
	var map_center: Vector2 = bounds.position + bounds.size * 0.5
	var outward := Vector2(
		town_center_position.x - map_center.x,
		town_center_position.z - map_center.y
	)
	if outward.length_squared() <= 0.01:
		return fallback
	outward = outward.normalized()
	for angle_offset: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1]:
		var rotated: Vector2 = outward.rotated(angle_offset)
		var candidate := Vector3(
			town_center_position.x + rotated.x * fallback.length(),
			0.0,
			town_center_position.z + rotated.y * fallback.length()
		)
		if _ai._world.is_water_position(candidate.x, candidate.z, 0.0):
			continue
		if _ai._world.is_position_blocked_for_unit(
			candidate.x, candidate.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		):
			continue
		candidate.y = _ai._world.get_land_ground_y(candidate.x, candidate.z)
		return candidate - town_center_position
	return fallback


func _hero_defended_points(post: Vector3) -> Array[Vector3]:
	var points: Array[Vector3] = [post]
	if _ai._world == null:
		return points
	for building: BuildingEntity in _ai._own_buildings():
		if building.is_constructed() and building.definition != null:
			points.append(building.position)
	return points


func _find_hero_defense_target(post: Vector3) -> SkirmishUnitEntity:
	if _ai._world == null:
		return null
	var hero_ids: Array[int] = _hero_unit_ids()
	if hero_ids.is_empty():
		return null
	var hostiles: Array[int] = _ai._hostile_player_ids()
	if hostiles.is_empty():
		return null
	# Cramped shared-island opening (island8): neighbours' task-force boarders
	# must walk past other bases/heroes on their way to the coast. Keep heroes
	# at their post without explicit attack orders until Castle age so early
	# border traffic is not turned into a one-sided hero slaughter.
	if (
		_ai._colony_planner.is_island_map()
		and _ai._own_age_order() <= 2
		and _ai._naval_crossing._hostile_islands().has(_ai._naval_crossing.home_island())
	):
		return null
	# Shares the decision pipeline's threat scan cooldown: repeated hero/defense
	# requests inside the minimum interval reuse the cached evaluation instead
	# of running another full world scan.
	var evaluation: Dictionary = _ai._evaluate_home_threat()
	var hotspots: Array = evaluation.get("hotspots", []) as Array
	if hotspots.is_empty():
		return null
	var defended_points: Array[Vector3] = _hero_defended_points(post)
	var hero: SkirmishUnitEntity = _ai._world.get_unit_by_id(hero_ids[0])
	var origin: Vector3 = hero.position if hero != null else post
	var best: SkirmishUnitEntity = null
	var best_distance: float = INF
	var hotspot_skip_radius: float = (
		_ai.HERO_DEFENSE_LEASH_RADIUS + _ai.HERO_DEFENSE_THREAT_RADIUS * 2.0
	)
	for hotspot_raw: Variant in hotspots:
		if not (hotspot_raw is Dictionary):
			continue
		var hotspot: Dictionary = hotspot_raw as Dictionary
		var hotspot_position: Vector3 = hotspot.get("position", Vector3.ZERO) as Vector3
		# Cluster members lie within two hotspot radii of the cluster centroid;
		# a centroid beyond leash + 2r cannot contain an enemy inside the leash.
		if _ai._planar_distance(hotspot_position, post) > hotspot_skip_radius:
			continue
		var enemy_ids: Array = hotspot.get("enemy_ids", []) as Array
		for raw_id: Variant in enemy_ids:
			var enemy: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
			if enemy == null or not enemy.is_alive() or enemy.is_naval():
				continue
			if enemy.is_worker() and (
				_ai._own_age_order() < 2
				or (
					_ai._colony_planner.is_island_map()
					and _ai._own_age_order() <= 2
					and _ai._naval_crossing._hostile_islands().has(
						_ai._naval_crossing.home_island()
					)
				)
			):
				continue
			if not hostiles.has(enemy.owner_player_id):
				continue
			# AI seats have no fog grids; living hostiles are always observable.
			if _ai._planar_distance(enemy.position, post) > _ai.HERO_DEFENSE_LEASH_RADIUS:
				continue
			var near_home: bool = false
			for point: Vector3 in defended_points:
				if _ai._planar_distance(enemy.position, point) <= _ai.HERO_DEFENSE_THREAT_RADIUS:
					near_home = true
					break
			if not near_home:
				continue
			var distance: float = _ai._planar_distance(enemy.position, origin)
			if (
				best == null or distance < best_distance - 0.0001
				or (absf(distance - best_distance) <= 0.0001 and enemy.entity_id < best.entity_id)
			):
				best = enemy
				best_distance = distance
	return best


func _assign_hero_defense(hero_ids: Array[int] = []) -> void:
	if _ai._world == null:
		return
	if hero_ids.is_empty():
		hero_ids = _hero_unit_ids()
	if hero_ids.is_empty():
		return
	var post: Vector3 = get_hero_defense_post_position()
	var target: SkirmishUnitEntity = _find_hero_defense_target(post)
	var target_id: int = target.entity_id if target != null else 0
	for hero_id: int in hero_ids:
		var hero: SkirmishUnitEntity = _ai._world.get_unit_by_id(hero_id)
		if hero == null or not hero.is_alive() or not _ai._is_hero_unit(hero):
			continue
		if _hero_needs_emergency(hero):
			if _ai._planar_distance(hero.position, post) > _ai.HERO_DEFENSE_HOLD_RADIUS:
				if not (
					hero.get_task() == SkirmishUnitEntity.TASK_MOVE
					and _ai._planar_distance(hero.get_move_target(), post) <= _ai.HERO_DEFENSE_HOLD_RADIUS
				):
					_ai._order_gate().request_move([hero_id] as Array[int], post, "hero_emergency")
			elif hero.get_task() == SkirmishUnitEntity.TASK_ATTACK:
				_ai._order_gate().request_stop([hero_id] as Array[int])
			continue
		var can_engage: bool = (
			target != null
			and _ai._planar_distance(hero.position, post) <= _ai.HERO_DEFENSE_LEASH_RADIUS
			and _ai._planar_distance(target.position, post) <= _ai.HERO_DEFENSE_LEASH_RADIUS
		)
		if can_engage:
			if hero.get_task() == SkirmishUnitEntity.TASK_ATTACK and hero.get_task_target_id() == target_id:
				continue
			var attack_ids: Array[int] = [hero_id]
			if _ai._order_gate().request_attack(attack_ids, target_id):
				continue
		var distance_to_post: float = _ai._planar_distance(hero.position, post)
		if distance_to_post > _ai.HERO_DEFENSE_HOLD_RADIUS:
			if (
				hero.get_task() == SkirmishUnitEntity.TASK_MOVE
				and _ai._planar_distance(hero.get_move_target(), post) <= _ai.HERO_DEFENSE_HOLD_RADIUS
			):
				continue
			var move_ids: Array[int] = [hero_id]
			_ai._order_gate().request_move(move_ids, post, "hero_post")
		elif hero.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			# No live incursion inside the perimeter: drop any stale chase.
			var stop_ids: Array[int] = [hero_id]
			_ai._order_gate().request_stop(stop_ids)


func _update_hero_behavior() -> void:
	if _ai._world == null:
		return
	var hero_ids: Array[int] = _hero_unit_ids()
	if hero_ids.is_empty():
		return
	# Low-health hero auto reaction: cast Mend Allies when available (gated by
	# profile trigger chance) or retreat to the defence post/home.
	if _try_hero_emergency(hero_ids):
		return
	# Safe nearby relic sites take priority for one decision: the hero walks
	# in, channels the relic, then resumes its normal posture next tick.
	if _try_ai_hero_relic_pickup(hero_ids):
		return
	if _ai._naval_crossing_needed:
		# Heroes cannot board transports: they guard home during crossings.
		_assign_hero_defense(hero_ids)
		return
	var army_ids: Array[int] = _army_fighter_ids()
	if not _should_commit_hero_to_attack(army_ids):
		_assign_hero_defense(hero_ids)
		return
	for hero_id: int in hero_ids:
		if not _hero_should_stay_with_army(hero_id, army_ids):
			_order_hero_regroup(hero_id, army_ids)


func _try_ai_hero_relic_pickup(hero_ids: Array[int]) -> bool:
	if _ai._world == null or not _ai._world.has_method("get_relic_pickups"):
		return false
	var raw_pickups: Variant = _ai._world.get_relic_pickups()
	if not (raw_pickups is Array) or (raw_pickups as Array).is_empty():
		return false
	if _find_hero_defense_target(get_hero_defense_post_position()) != null:
		return false
	for hero_id: int in hero_ids:
		var hero: SkirmishUnitEntity = _ai._world.get_unit_by_id(hero_id)
		if hero == null or not hero.is_alive() or not _ai._is_hero_unit(hero):
			continue
		if hero.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			continue
		if _ai._world.has_method("is_unit_auto_attacking") and _ai._world.is_unit_auto_attacking(hero.entity_id):
			continue
		var best_position: Vector3 = Vector3.INF
		var best_distance: float = INF
		var best_id: int = 0
		for raw: Variant in raw_pickups as Array:
			if not (raw is Dictionary):
				continue
			var pickup: Dictionary = raw as Dictionary
			var position: Variant = pickup.get("position", null)
			if not (position is Vector3):
				continue
			var pickup_pos: Vector3 = position as Vector3
			if not _ai._query_cache._on_home_island(pickup_pos):
				continue
			var distance: float = _ai._planar_distance(hero.position, pickup_pos)
			if distance > HeroRpgRules.AI_RELIC_SEEK_RADIUS:
				continue
			var pickup_id: int = int(pickup.get("entity_id", 0))
			if best_id == 0 or distance < best_distance - 0.0001 \
					or (absf(distance - best_distance) <= 0.0001 and pickup_id < best_id):
				best_id = pickup_id
				best_distance = distance
				best_position = pickup_pos
		if best_id == 0 or not best_position.is_finite():
			continue
		if best_distance <= HeroRpgRules.PICKUP_RADIUS:
			return true
		if hero.get_task() == SkirmishUnitEntity.TASK_MOVE \
				and _ai._planar_distance(hero.get_move_target(), best_position) <= 1.0:
			return true
		_ai._order_gate().request_move([hero_id] as Array[int], best_position, "hero_relic")
		return true
	return false


func _hero_has_escort(hero_id: int, army_ids: Array[int]) -> bool:
	if _ai._world == null or army_ids.is_empty():
		return false
	var hero: SkirmishUnitEntity = _ai._world.get_unit_by_id(hero_id)
	if hero == null or not hero.is_alive():
		return false
	var centroid: Vector3 = _ai._fighters_centroid(army_ids)
	if not centroid.is_finite():
		return false
	if _ai._planar_distance(hero.position, centroid) > _ai.HERO_ESCORT_JOIN_RADIUS:
		return false
	return not _hero_is_ahead_of_army(hero.position, centroid)


func _hero_should_stay_with_army(hero_id: int, army_ids: Array[int]) -> bool:
	if _ai._world == null or army_ids.is_empty():
		return false
	var hero: SkirmishUnitEntity = _ai._world.get_unit_by_id(hero_id)
	if hero == null or not hero.is_alive():
		return false
	var centroid: Vector3 = _ai._fighters_centroid(army_ids)
	if _ai._planar_distance(hero.position, centroid) > _ai.HERO_ESCORT_LEASH_RADIUS:
		return false
	return not _hero_is_ahead_of_army(hero.position, centroid)


func _hero_is_ahead_of_army(hero_position: Vector3, army_centroid: Vector3) -> bool:
	if _ai._world == null or _ai._attack_last_target_id <= 0:
		return false
	var target: Node3D = _ai._world.get_entity_by_id(_ai._attack_last_target_id)
	if target == null or not is_instance_valid(target):
		return false
	var hero_distance: float = _ai._planar_distance(hero_position, target.position)
	var army_distance: float = _ai._planar_distance(army_centroid, target.position)
	return army_distance - hero_distance > _ai.HERO_AHEAD_MARGIN


func _order_hero_regroup(hero_id: int, army_ids: Array[int]) -> void:
	if _ai._world == null:
		return
	var hero: SkirmishUnitEntity = _ai._world.get_unit_by_id(hero_id)
	if hero == null or not hero.is_alive():
		return
	var destination: Vector3 = get_hero_defense_post_position()
	if not army_ids.is_empty():
		var centroid: Vector3 = _ai._fighters_centroid(army_ids)
		if centroid.is_finite() and centroid != Vector3.ZERO:
			destination = centroid
	var move_ids: Array[int] = [hero_id]
	_ai._order_gate().request_move(move_ids, destination, "hero_regroup")

func _hero_has_relic() -> bool:
	if _ai._world == null or not _ai._world.has_method("get_hero_relic"):
		return false
	var raw: Variant = _ai._world.call("get_hero_relic", _ai._player_id)
	if not (raw is Dictionary):
		return false
	var view: Dictionary = raw as Dictionary
	return int(view.get("slots_used", 0)) > 0 or String(view.get("relic_id", "")).strip_edges() != ""


func _hero_needs_emergency(hero: SkirmishUnitEntity) -> bool:
	if hero == null or not hero.is_alive():
		return false
	var max_health: float = maxf(hero.get_max_health(), 1.0)
	var health_ratio: float = hero.get_health() / max_health
	return AiTacticsRules.should_hero_emergency(health_ratio, _hero_has_relic())


## Returns true when an emergency Mend/Retreat order was issued this decision.
func _try_hero_emergency(hero_ids: Array[int]) -> bool:
	if _ai._world == null or hero_ids.is_empty():
		return false
	var has_relic: bool = _hero_has_relic()
	var chance: float = AiDifficultyRules.hero_skill_trigger_chance(
		_ai._profile, _ai.get_runtime_config()
	)
	var post: Vector3 = get_hero_defense_post_position()
	for hero_id: int in hero_ids:
		var hero: SkirmishUnitEntity = _ai._world.get_unit_by_id(hero_id)
		if hero == null or not hero.is_alive():
			continue
		var max_health: float = maxf(hero.get_max_health(), 1.0)
		var health_ratio: float = hero.get_health() / max_health
		if not AiTacticsRules.should_hero_emergency(health_ratio, has_relic):
			continue
		if chance > 0.0 and _ai._variety.unit_roll() <= chance:
			var mend_result: Dictionary = _try_cast_hero_skill(HeroSkillRules.ABILITY_MEND_ALLIES)
			if bool(mend_result.get("ok", false)):
				return true
		if _ai._planar_distance(hero.position, post) > _ai.HERO_DEFENSE_HOLD_RADIUS:
			if (
				hero.get_task() == SkirmishUnitEntity.TASK_MOVE
				and _ai._planar_distance(hero.get_move_target(), post) <= _ai.HERO_DEFENSE_HOLD_RADIUS
			):
				return true
			_ai._order_gate().request_move([hero_id] as Array[int], post, "hero_emergency")
			return true
		if hero.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			_ai._order_gate().request_stop([hero_id] as Array[int])
			return true
	return false


func _try_cast_hero_skill(ability_id: StringName) -> Dictionary:
	if _ai._world == null or not _ai._world.has_method("request_hero_skill"):
		return {"ok": false}
	var can_result: Dictionary = {}
	if _ai._world.has_method("can_use_hero_skill"):
		var raw_can: Variant = _ai._world.call("can_use_hero_skill", _ai._player_id, ability_id)
		if raw_can is Dictionary:
			can_result = raw_can as Dictionary
			if not bool(can_result.get("ok", false)):
				return can_result
		elif raw_can is bool and not bool(raw_can):
			return {"ok": false}
	var raw_result: Variant = _ai._world.call("request_hero_skill", _ai._player_id, ability_id)
	if raw_result is Dictionary:
		return raw_result as Dictionary
	return {"ok": bool(raw_result)}
