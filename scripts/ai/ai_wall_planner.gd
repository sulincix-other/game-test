extends RefCounted
## Profile-driven threat-sector wall planner for one AI.
##
## Builds open-flank defensive wings in front of the home Town Center facing
## the nearest threat/map direction. A central corridor gap (2.8 m) stays open
## so workers and armies are never sealed inside, while short wing lines use
## the world's authoritative request_build_wall_line chain service. Turtle
## profiles start with Feudal wooden palisades and add a Castle stone layer;
## other profiles only fortify from Castle (or when the base is under attack).
## Stop-new-walls guardrails apply at the 10:00 late push / pure-combat reveal.

const WOODEN_WALL_ID: StringName = &"building.wooden_wall"
const STONE_WALL_ID: StringName = &"building.stone_wall"
const WING_SEGMENTS: int = 4
const MAX_SEGMENTS_PER_LINE: int = 4
const CENTER_GAP: float = 2.8
const WOODEN_LINE_DISTANCE: float = 11.5
const STONE_LINE_DISTANCE: float = 14.2
const HOME_WALL_RADIUS: float = 30.0
const PLACEMENT_ANGLE_STEPS: int = 16
const RETRY_SECONDS: float = 8.0
const LATE_STOP_SECONDS: float = 600.0
const WOODEN_MIN_WOOD_TURTLE: int = 24
const WOODEN_MIN_WOOD_OTHER: int = 90
const STONE_MIN_STONE_TURTLE: int = 20
const STONE_MIN_STONE_OTHER: int = 36
const WALL_BUILD_TOPICS: Array[StringName] = [&"building.watchtower"]

var _ai: SkirmishAiController = null
var _next_plan_time: float = 0.0
var _last_layer_attempt: Dictionary = {}
## Live-tick deferred line placement: candidate search runs in the train stage
## and the world request executes on the next scheduler STAGE_PLACE tick so
## wall validation + spawn never stacks into one AI decision spike.
var _queued_line: Dictionary = {}


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset() -> void:
	_next_plan_time = 0.0
	_last_layer_attempt.clear()
	_queued_line.clear()


func has_queued_line() -> bool:
	return not _queued_line.is_empty()


## Places the wall line chosen on the previous live tick. Returns true when
## the authoritative world request accepted at least one segment.
func flush_queued_line() -> bool:
	if _queued_line.is_empty():
		return false
	var order: Dictionary = _queued_line
	_queued_line = {}
	if _ai == null or _ai._world == null or not _ai._world.is_match_live():
		return false
	var result: Dictionary = _ai._world.request_build_wall_line(
		_ai._player_id, order["worker_ids"] as Array[int], order["building_id"] as StringName,
		order["positions"] as Array[Vector3], order["yaws"] as Array
	)
	_next_plan_time = _ai._elapsed + RETRY_SECONDS
	if not bool(result.get("ok", false)):
		return false
	if int(result.get("placed_count", 0)) <= 0:
		return false
	_ai._invalidate_world_cache()
	return true


## Attempts to place the next short wall wing line. Returns true when a line
## was submitted to the world.
func step() -> bool:
	if not _queued_line.is_empty():
		return false
	if not _can_plan():
		return false
	if _ai._elapsed < _next_plan_time:
		return false
	var max_segments: int = AiDoctrineRules.max_wall_segments_for_match(
		_ai.get_profile_id(), _ai._profile, _ai._world.get_active_player_count()
	)
	if max_segments <= 0:
		return false
	var counts: Dictionary = _count_home_walls()
	var wooden_count: int = int(counts.get("wooden", 0))
	var stone_count: int = int(counts.get("stone", 0))
	var total_count: int = wooden_count + stone_count
	if total_count >= max_segments:
		return false
	var wooden_cap: int = AiDoctrineRules.wall_wooden_cap(
		_ai.get_profile_id(), _ai._profile
	)
	var building_id: StringName = _choose_wall_tier(
		wooden_count, stone_count, max_segments, wooden_cap
	)
	if building_id == &"":
		return false
	var remaining: int = max_segments - total_count
	var chunk: int = mini(MAX_SEGMENTS_PER_LINE, remaining)
	var definition: BuildingDefinition = _ai._world.get_building_definition(building_id)
	if definition == null:
		return false
	var capability: Dictionary = _ai._world.can_build_building(
		_ai._player_id, building_id, false
	)
	if not bool(capability.get("ok", false)):
		return false
	if not _has_enough_reserve(building_id, definition, chunk):
		_next_plan_time = _ai._elapsed + 4.0
		return false
	var builder: SkirmishUnitEntity = _pick_wall_builder()
	if builder == null:
		return false
	var positions: Array[Vector3] = []
	var yaws: Array = []
	_build_wall_candidates(building_id, definition, chunk, positions, yaws)
	if positions.is_empty():
		_next_plan_time = _ai._elapsed + RETRY_SECONDS
		return false
	var chunk_cost: Dictionary = _scale_cost(definition.get_cost(), positions.size())
	if not _ai._can_afford_cost(chunk_cost, _ai._world.get_player_resources(_ai._player_id)):
		return false
	if not _ai._can_spend_preserving_age(chunk_cost):
		return false
	var worker_ids: Array[int] = [builder.entity_id]
	if _ai._order_gate().is_live_tick():
		_queued_line = {
			"building_id": building_id,
			"worker_ids": worker_ids,
			"positions": positions.duplicate(),
			"yaws": yaws.duplicate(),
		}
		_next_plan_time = _ai._elapsed + RETRY_SECONDS
		return true
	var result: Dictionary = _ai._world.request_build_wall_line(
		_ai._player_id, worker_ids, building_id, positions, yaws
	)
	_next_plan_time = _ai._elapsed + RETRY_SECONDS
	if not bool(result.get("ok", false)):
		return false
	var placed_count: int = int(result.get("placed_count", 0))
	if placed_count <= 0:
		return false
	_ai._invalidate_world_cache()
	return true


func _can_plan() -> bool:
	if _ai == null or _ai._world == null:
		return false
	if not _ai._world.is_match_started() or _ai._world.is_match_over():
		return false
	if _ai._get_own_town_center() == null:
		return false
	var stop_seconds: float = AiDoctrineRules.late_expansion_stop_seconds(
		_ai._world.get_active_player_count()
	)
	if _ai._elapsed >= stop_seconds:
		return false
	if _ai._world.has_method("is_pure_combat_reveal_active") \
			and bool(_ai._world.call("is_pure_combat_reveal_active")):
		return false
	if _ai._site_crisis_mode or _ai._colony_planner.is_saving_for_depot():
		return false
	if (
		_ai._construction_planner.has_queued_building()
		or _ai._forward_base_planner.has_queued_camp()
		or _ai._bridge_planner.has_queued_build()
	):
		return false
	if _ai._forward_base_planner.is_saving_for_camp():
		return false
	if _ai._construction_planner.is_naval_task_force_freeze():
		return false
	if _ai._is_saving_for_required_building():
		return false
	if _has_unfinished_wall():
		return false
	var start_age: int = AiDoctrineRules.wall_start_age_order(
		_ai.get_profile_id(), _ai._profile
	)
	if _ai._own_age_order() < start_age:
		return false
	# Rush only barricades during an actual home defense; other non-turtle
	# profiles fortify proactively at Castle.
	if _ai.get_profile_id() == AiDoctrineRules.PROFILE_RUSH and not _ai._home_defending:
		return false
	if _ai._own_age_order() < 3 and not _ai._home_defending:
		if start_age >= 3:
			return false
	return true


func _choose_wall_tier(
	wooden_count: int, stone_count: int, max_segments: int, wooden_cap: int
) -> StringName:
	var stone_ready: bool = false
	if _ai._own_age_order() >= 3:
		if _ai._world.is_building_unlocked(_ai._player_id, STONE_WALL_ID):
			var capability: Dictionary = _ai._world.can_build_building(
				_ai._player_id, STONE_WALL_ID, false
			)
			stone_ready = bool(capability.get("ok", false))
	if stone_ready and stone_count < max_segments and wooden_count >= wooden_cap:
		if (
			_ai.get_profile_id() == AiDoctrineRules.PROFILE_TURTLE
			and _ai._construction_planner._count_towers() < 2
		):
			return &""
		return STONE_WALL_ID
	if wooden_count < wooden_cap:
		return WOODEN_WALL_ID
	if stone_ready and stone_count < max_segments:
		return STONE_WALL_ID
	return &""


func _has_enough_reserve(
	building_id: StringName, definition: BuildingDefinition, chunk: int
) -> bool:
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var cost: Dictionary = _scale_cost(definition.get_cost(), chunk)
	if building_id == WOODEN_WALL_ID:
		var min_wood: int = (
			WOODEN_MIN_WOOD_TURTLE
			if _ai.get_profile_id() == AiDoctrineRules.PROFILE_TURTLE
			else WOODEN_MIN_WOOD_OTHER
		)
		if int(resources.get("wood", 0)) < maxi(min_wood, int(cost.get("wood", 0))):
			return false
	elif building_id == STONE_WALL_ID:
		var min_stone: int = (
			STONE_MIN_STONE_TURTLE
			if _ai.get_profile_id() == AiDoctrineRules.PROFILE_TURTLE
			else STONE_MIN_STONE_OTHER
		)
		if int(resources.get("stone", 0)) < maxi(min_stone, int(cost.get("stone", 0))):
			return false
	return _ai._can_afford_cost(cost, resources)


static func _scale_cost(cost: Dictionary, count: int) -> Dictionary:
	var scaled: Dictionary = {}
	for raw_key: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_key))
		var amount: int = int(cost[raw_key]) * count
		if amount > 0:
			scaled[kind] = amount
	return scaled


func _count_home_walls() -> Dictionary:
	var home: Vector3 = _ai._get_own_town_center_position()
	var wooden: int = 0
	var stone: int = 0
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.definition == null:
			continue
		if not WallLinePlanner.is_wall(building.definition):
			continue
		if _ai._planar_distance(building.position, home) > HOME_WALL_RADIUS:
			continue
		if building.definition.building_id == WOODEN_WALL_ID:
			wooden += 1
		else:
			stone += 1
	return {"wooden": wooden, "stone": stone}


func _has_unfinished_wall() -> bool:
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.definition == null:
			continue
		if not WallLinePlanner.is_wall(building.definition):
			continue
		if not building.is_constructed():
			return true
	return false


func _pick_wall_builder() -> SkirmishUnitEntity:
	var builder: SkirmishUnitEntity = null
	var generic: SkirmishUnitEntity = null
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if worker == null or not worker.is_alive() or not worker.is_worker():
			continue
		if _ai._forward_base_planner.is_locked_worker(worker.entity_id):
			continue
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD or task == SkirmishUnitEntity.TASK_REPAIR:
			continue
		if worker.get_specialization() == _ai.SPECIALIZATION_BUILDER:
			if builder == null:
				builder = worker
		elif generic == null and worker.get_specialization() == &"":
			generic = worker
	if builder != null:
		return builder
	if generic != null:
		return generic
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if worker == null or not worker.is_alive() or not worker.is_worker():
			continue
		if _ai._forward_base_planner.is_locked_worker(worker.entity_id):
			continue
		var task: StringName = worker.get_worker_task()
		if task != SkirmishUnitEntity.TASK_BUILD and task != SkirmishUnitEntity.TASK_REPAIR:
			return worker
	return null


func _wall_direction(home: Vector3, building_id: StringName) -> Vector3:
	var existing: Array[BuildingEntity] = []
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.definition == null:
			continue
		if building.definition.building_id != building_id:
			continue
		if _ai._planar_distance(building.position, home) > HOME_WALL_RADIUS:
			continue
		existing.append(building)
	if not existing.is_empty():
		var sum := Vector3.ZERO
		for building: BuildingEntity in existing:
			sum += building.position
		var avg: Vector3 = sum / float(existing.size())
		var dir: Vector3 = _planar_dir(home, avg)
		if dir.length_squared() > 0.0001:
			return dir.normalized()
	return _threat_direction(home)


func _threat_direction(home: Vector3) -> Vector3:
	if is_finite(_ai._last_defend_point.x):
		var defend_dir: Vector3 = _planar_dir(home, _ai._last_defend_point)
		if defend_dir.length_squared() > 4.0:
			return defend_dir.normalized()
	var nearest: Vector3 = Vector3.INF
	var nearest_distance: float = INF
	for hostile_id: int in _ai._hostile_player_ids():
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or not building.is_alive():
				continue
			var d: float = _ai._planar_distance(home, building.position)
			if d < nearest_distance:
				nearest_distance = d
				nearest = building.position
		if nearest.is_finite():
			continue
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if unit == null or not unit.is_alive():
				continue
			var d: float = _ai._planar_distance(home, unit.position)
			if d < nearest_distance:
				nearest_distance = d
				nearest = unit.position
	if nearest.is_finite():
		var dir: Vector3 = _planar_dir(home, nearest)
		if dir.length_squared() > 0.0001:
			return dir.normalized()
	var bounds: Rect2 = _ai._world.get_bounds()
	var center := Vector3(bounds.position.x + bounds.size.x * 0.5, 0.0, bounds.position.y + bounds.size.y * 0.5)
	var to_center: Vector3 = _planar_dir(home, center)
	if to_center.length_squared() > 0.0001:
		return to_center.normalized()
	return Vector3(1.0, 0.0, 0.0)


static func _planar_dir(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z)


func _build_wall_candidates(
	building_id: StringName,
	definition: BuildingDefinition,
	chunk: int,
	positions: Array[Vector3],
	yaws: Array
) -> void:
	if positions.size() >= chunk:
		return
	var home: Vector3 = _ai._get_own_town_center_position()
	var dir: Vector3 = _wall_direction(home, building_id)
	var tangent := Vector3(-dir.z, 0.0, dir.x)
	var line_distance: float = (
		WOODEN_LINE_DISTANCE if building_id == WOODEN_WALL_ID else STONE_LINE_DISTANCE
	)
	var front: Vector3 = home + dir * line_distance
	var spacing: float = WallLinePlanner.get_segment_spacing(definition)
	var first_offset: float = CENTER_GAP * 0.5 + spacing * 0.5
	var bounds: Rect2 = _ai._world.get_bounds().grow(-1.5)
	var yaw: float = WallLinePlanner.get_free_yaw_for_direction(Vector2(tangent.x, tangent.z))
	var existing_centers: Array[Vector3] = []
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.definition == null:
			continue
		if not WallLinePlanner.is_wall(building.definition):
			continue
		if _ai._planar_distance(building.position, home) > HOME_WALL_RADIUS:
			continue
		existing_centers.append(building.position)
	var skip_radius: float = spacing * 0.75
	for index: int in range(WING_SEGMENTS):
		for side: int in [-1, 1]:
			if positions.size() >= chunk:
				return
			var offset: float = first_offset + spacing * float(index)
			var raw := front + tangent * float(side) * offset
			if not bounds.has_point(Vector2(raw.x, raw.z)):
				continue
			var candidate := Vector3(
				raw.x, _ai._world.get_land_ground_y(raw.x, raw.z), raw.z
			)
			var too_close: bool = false
			for center: Vector3 in existing_centers:
				if _ai._planar_distance(center, candidate) < skip_radius:
					too_close = true
					break
			if too_close:
				continue
			var check: Dictionary = _ai._world.can_place_building(
				_ai._player_id, building_id, candidate, false, yaw, true
			)
			if not bool(check.get("ok", false)):
				continue
			var snapped: Vector3 = check.get("position", candidate) as Vector3
			if not is_finite(snapped.x):
				continue
			positions.append(snapped)
			yaws.append(float(check.get("yaw", yaw)))
