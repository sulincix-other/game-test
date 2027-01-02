class_name AiArmyRally
extends RefCounted
## Deterministic AI rally point and army gathering helper.
##
## Picks a safe land rally point near the home Town Center (toward the enemy),
## sets it as the rally point on every own land military production building
## through [method SkirmishWorld.request_set_rally_point] so newly trained
## soldiers walk there, and gathers idle/uncommitted home fighters into loose
## formation slots around that point instead of leaving them scattered at
## spawn points or piling on one spot.

const RALLY_DISTANCE: float = 6.0
const RALLY_MIN_TC_GAP: float = 3.0
const SLOT_ARRIVE_DISTANCE: float = 1.8
const SLOT_MOVE_SAME_DISTANCE: float = 1.2
const GATHER_EXCLUSION_SITE: float = 11.0
## Massive-battle scalability guard: normal armies are far below this cap;
## 1000v1000 stress fields would otherwise resolve/queue hundreds of rally
## geometry slots every attack step. Keeps deterministic id-order selection.
const MAX_GATHER_FIGHTERS: int = 64
const USED_SPOT_CELL: float = 0.85
const USED_SPOT_CELL_SQ: float = USED_SPOT_CELL * USED_SPOT_CELL
const RALLY_FACING: Vector3 = Vector3.FORWARD

var _ai: SkirmishAiController = null
var _rally_point: Vector3 = Vector3.INF
var _last_signature: String = ""


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset() -> void:
	_rally_point = Vector3.INF
	_last_signature = ""


func get_rally_point() -> Vector3:
	return _rally_point


## Refreshes the rally point and assigns it to constructed land military
## producers when it changed or a new producer appeared.
func update() -> void:
	if _ai == null or _ai._world == null:
		return
	var point: Vector3 = _ensure_rally_point()
	if not point.is_finite():
		return
	var producer_ids: Array[int] = _land_producer_ids()
	if producer_ids.is_empty():
		return
	var signature: String = "%.1f:%.1f:%.1f|%s" % [
		point.x, point.y, point.z, str(producer_ids)
	]
	if signature == _last_signature:
		return
	var changed: Array[int] = []
	for building_id: int in producer_ids:
		if (
			not _ai._world.has_rally_point(building_id)
			or _ai._planar_distance(_ai._world.get_rally_point(building_id), point) > 1.0
		):
			changed.append(building_id)
	if changed.is_empty():
		_last_signature = signature
		return
	var result: Dictionary = _ai._world.request_set_rally_point(
		_ai._player_id, changed, point
	)
	if bool(result.get("ok", false)):
		_last_signature = signature


## Orders idle/uncommitted fighters in [param fighter_ids] to loose formation
## slots around the rally point. Active attackers, boarders and site squads are
## left untouched. Returns the number of new move orders issued.
func gather_fighters(fighter_ids: Array[int]) -> int:
	if _ai == null or _ai._world == null or fighter_ids.is_empty():
		return 0
	var point: Vector3 = _ensure_rally_point()
	if not point.is_finite():
		return 0
	var site_active: bool = (
		_ai._site_target_site_id != &"" and _ai._site_target_position.is_finite()
	)
	var eligible: Array[int] = []
	for entity_id: int in fighter_ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive() or unit.is_naval() or unit.is_worker():
			continue
		if bool(unit.get_meta(&"is_hero", false)) or _ai._naval_crossing.is_boarding(entity_id):
			continue
		if unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			continue
		if site_active:
			var site_position: Vector3 = _ai._site_target_position
			if _ai._planar_distance(unit.position, site_position) <= GATHER_EXCLUSION_SITE:
				continue
			if (
				unit.get_task() == SkirmishUnitEntity.TASK_MOVE
				and _ai._planar_distance(unit.get_move_target(), site_position) <= 4.0
			):
				continue
		eligible.append(entity_id)
		if eligible.size() >= MAX_GATHER_FIGHTERS:
			# The cap keeps the first MAX_GATHER_FIGHTERS eligible ids in
			# fighter_ids order; stop scanning the rest of a 1000-army.
			break
	if eligible.is_empty():
		return 0
	eligible.sort()
	var slots: Dictionary = FormationRules.plan_slots(
		eligible, point, RALLY_FACING, FormationRules.LOOSE
	)
	var issued: int = 0
	var used_grid: Dictionary = {}
	var rally_rings: Array[Vector3] = []
	var rally_state: Dictionary = {"next": 0, "fallback_used": false, "rings_built": false}
	for entity_id: int in eligible:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		var target: Vector3 = slots.get(entity_id, point) as Vector3
		target = _resolve_gather_spot(target, point, used_grid, rally_rings, rally_state)
		if _ai._planar_distance(unit.position, target) <= SLOT_ARRIVE_DISTANCE:
			continue
		if (
			unit.get_task() == SkirmishUnitEntity.TASK_MOVE
			and _ai._planar_distance(unit.get_move_target(), target) <= SLOT_MOVE_SAME_DISTANCE
		):
			continue
		if _ai._order_gate().request_move([entity_id] as Array[int], target, "rally"):
			issued += 1
	return issued


func _resolve_gather_spot(
	preferred: Vector3, rally_point: Vector3, used_grid: Dictionary,
	rally_rings: Array[Vector3], rally_state: Dictionary
) -> Vector3:
	var base: Vector3 = preferred if preferred.is_finite() else rally_point
	var bounds: Rect2 = _ai._world.get_bounds()
	var ring_bounds: Rect2 = bounds.grow(2.2)
	var next_index: int = int(rally_state.get("next", 0))
	if (
		not ring_bounds.has_point(Vector2(base.x, base.z))
		and bool(rally_state.get("rings_built", false))
		and next_index >= rally_rings.size()
	):
		if not bool(rally_state.get("fallback_used", false)):
			if not _spot_used(rally_point, used_grid):
				_mark_used_spot(used_grid, rally_point)
			rally_state["fallback_used"] = true
		return rally_point
	# request_move -> _order_unit_move_with_route recomputes the authoritative
	# landing Y from x/z, so gather slots reuse the already-resolved rally
	# height instead of sampling terrain once per candidate slot. This avoids
	# ~64 get_land_ground_y calls per capped gather in large battles.
	if _candidate_ready(base, bounds, used_grid):
		_mark_used_spot(used_grid, base)
		return base
	if ring_bounds.has_point(Vector2(base.x, base.z)):
		var ring_radii: Array[float] = [0.9, 1.6, 2.2]
		var ring_steps: int = 6
		for radius: float in ring_radii:
			for step: int in range(ring_steps):
				var angle: float = TAU * float(step) / float(ring_steps)
				var candidate: Vector3 = base + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
				if _candidate_ready(candidate, bounds, used_grid):
					_mark_used_spot(used_grid, candidate)
					return candidate
	if not bool(rally_state.get("rings_built", false)):
		rally_rings.append_array(_build_rally_rings(rally_point))
		rally_state["rings_built"] = true
	while next_index < rally_rings.size():
		var rally_candidate: Vector3 = rally_rings[next_index]
		next_index += 1
		rally_state["next"] = next_index
		if not _spot_used(rally_candidate, used_grid):
			_mark_used_spot(used_grid, rally_candidate)
			return rally_candidate
	rally_state["next"] = next_index
	if not bool(rally_state.get("fallback_used", false)):
		if not _spot_used(rally_point, used_grid):
			_mark_used_spot(used_grid, rally_point)
		rally_state["fallback_used"] = true
	return rally_point


func _build_rally_rings(rally_point: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var bounds: Rect2 = _ai._world.get_bounds()
	var ring_radii: Array[float] = [0.9, 1.6, 2.2]
	for radius: float in ring_radii:
		for step: int in range(6):
			var angle: float = TAU * float(step) / 6.0
			var candidate: Vector3 = rally_point + Vector3(
				cos(angle) * radius, 0.0, sin(angle) * radius
			)
			if not bounds.has_point(Vector2(candidate.x, candidate.z)):
				continue
			if _ai._world.is_position_blocked_for_unit(
				candidate.x, candidate.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
			):
				continue
			result.append(candidate)
	return result


func _candidate_ready(candidate: Vector3, bounds: Rect2, used_grid: Dictionary) -> bool:
	if not bounds.has_point(Vector2(candidate.x, candidate.z)):
		return false
	if _spot_used(candidate, used_grid):
		return false
	return not _ai._world.is_position_blocked_for_unit(
		candidate.x, candidate.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
	)


func _spot_key(x: float, z: float) -> int:
	var cx: int = int(floor(x / USED_SPOT_CELL))
	var cz: int = int(floor(z / USED_SPOT_CELL))
	return (cx & 0xffff) | ((cz & 0xffff) << 16)


func _spot_used(candidate: Vector3, used_grid: Dictionary) -> bool:
	if used_grid.is_empty():
		return false
	var cx: int = int(floor(candidate.x / USED_SPOT_CELL))
	var cz: int = int(floor(candidate.z / USED_SPOT_CELL))
	for dz: int in range(-1, 2):
		var row: int = ((cz + dz) & 0xffff) << 16
		for dx: int in range(-1, 2):
			var bucket: Variant = used_grid.get(row | ((cx + dx) & 0xffff))
			if not (bucket is Array):
				continue
			for point: Vector3 in bucket as Array:
				var ddx: float = candidate.x - point.x
				var ddz: float = candidate.z - point.z
				if ddx * ddx + ddz * ddz < USED_SPOT_CELL_SQ:
					return true
	return false


func _mark_used_spot(used_grid: Dictionary, point: Vector3) -> void:
	var key: int = _spot_key(point.x, point.z)
	var bucket: Variant = used_grid.get(key)
	if not (bucket is Array):
		bucket = [] as Array[Vector3]
		used_grid[key] = bucket
	(bucket as Array).append(point)


func _ensure_rally_point() -> Vector3:
	if _rally_point.is_finite() and _rally_point_is_valid(_rally_point):
		return _rally_point
	_rally_point = Vector3.INF
	var town_center: BuildingEntity = _ai._get_own_town_center()
	if town_center == null:
		return Vector3.INF
	var center: Vector3 = town_center.position
	var direction: Vector2 = Vector2(1.0, 0.0)
	var enemy_target: Vector3 = _nearest_enemy_anchor()
	var bounds: Rect2 = _ai._world.get_bounds()
	var map_center: Vector2 = bounds.position + bounds.size * 0.5
	var shared_home_island: bool = (
		_ai._colony_planner.is_island_map()
		and _ai._naval_crossing._hostile_islands().has(
			_ai._naval_crossing.home_island()
		)
	)
	if shared_home_island:
		# island8 packs eight bases around the main island ~26 m apart with
		# contested resource nodes between neighbours. Any enemy-facing (or
		# neighbour-away) staging point sits inside auto-attack vision of
		# someone's workers and starts an early brawl before the naval task
		# force forms. Stage radially outward toward the coast instead.
		var outward := Vector2(center.x - map_center.x, center.z - map_center.y)
		if outward.length_squared() > 0.01:
			direction = outward.normalized()
	elif enemy_target.is_finite():
		var to_enemy := Vector2(enemy_target.x - center.x, enemy_target.z - center.z)
		if to_enemy.length_squared() > 0.01:
			direction = to_enemy.normalized()
	else:
		var to_center: Vector2 = map_center - Vector2(center.x, center.z)
		if to_center.length_squared() > 0.01:
			direction = to_center.normalized()
	var angles: Array[float] = [0.0, 0.45, -0.45, 0.9, -0.9, PI * 0.5, -PI * 0.5, PI]
	var distances: Array[float] = [RALLY_DISTANCE, RALLY_DISTANCE + 1.6, RALLY_DISTANCE - 1.2]
	for distance: float in distances:
		for angle_offset: float in angles:
			var rotated: Vector2 = direction.rotated(angle_offset)
			var candidate_xz: Vector2 = Vector2(center.x, center.z) + rotated * distance
			if not _rally_candidate_is_valid(town_center, candidate_xz):
				continue
			var resolved: Vector3 = _ai._world.resolve_reachable_destination(
				Vector2(center.x, center.z), candidate_xz, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
			)
			if not _rally_candidate_is_valid(town_center, Vector2(resolved.x, resolved.z)):
				continue
			_rally_point = Vector3(
				resolved.x, _ai._world.get_land_ground_y(resolved.x, resolved.z), resolved.z
			)
			return _rally_point
	return Vector3.INF


func _rally_candidate_is_valid(town_center: BuildingEntity, point_xz: Vector2) -> bool:
	var bounds: Rect2 = _ai._world.get_bounds()
	if not bounds.has_point(point_xz):
		return false
	if Vector2(point_xz.x - town_center.position.x, point_xz.y - town_center.position.z).length() < (
		town_center.get_footprint_radius() + RALLY_MIN_TC_GAP
	):
		return false
	if _ai._world.is_water_position(point_xz.x, point_xz.y, 0.0):
		return false
	if _ai._world.is_position_blocked_for_unit(
		point_xz.x, point_xz.y, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
	):
		return false
	if _ai._colony_planner.is_island_map() and not _ai._query_cache._on_home_island(
		Vector3(point_xz.x, 0.0, point_xz.y)
	):
		return false
	return true


func _rally_point_is_valid(point: Vector3) -> bool:
	if not point.is_finite():
		return false
	var bounds: Rect2 = _ai._world.get_bounds()
	if not bounds.has_point(Vector2(point.x, point.z)):
		return false
	if _ai._world.is_water_position(point.x, point.z, 0.0):
		return false
	if _ai._world.is_position_blocked_for_unit(
		point.x, point.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
	):
		return false
	if _ai._colony_planner.is_island_map() and not _ai._query_cache._on_home_island(point):
		return false
	return true


func _nearest_enemy_anchor() -> Vector3:
	var origin: Vector3 = _ai._get_own_town_center_position()
	var best: Vector3 = Vector3.INF
	var best_distance: float = INF
	for hostile_id: int in _ai._hostile_player_ids():
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or not building.is_alive() or building.definition == null:
				continue
			if building.definition.building_id != &"building.town_center":
				continue
			var distance: float = _ai._planar_distance(origin, building.position)
			if distance < best_distance:
				best_distance = distance
				best = building.position
	for hostile_id: int in _ai._hostile_player_ids():
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or not building.is_alive():
				continue
			var distance2: float = _ai._planar_distance(origin, building.position)
			if distance2 < best_distance:
				best_distance = distance2
				best = building.position
	return best


func _land_producer_ids() -> Array[int]:
	var result: Array[int] = []
	for building: BuildingEntity in _ai._own_buildings():
		if (
			building == null or not building.is_alive() or not building.is_constructed()
			or building.definition == null or building.definition.requires_water
		):
			continue
		if building.definition.building_id == &"building.town_center":
			continue
		var trains_land_combat: bool = false
		for unit_id: StringName in building.definition.trains:
			var unit_definition: UnitDefinition = _ai._world.get_unit_definition(unit_id)
			if (
				unit_definition != null and not unit_definition.is_naval()
				and not unit_definition.is_worker()
			):
				trains_land_combat = true
				break
		if trains_land_combat:
			result.append(building.entity_id)
	result.sort()
	return result
