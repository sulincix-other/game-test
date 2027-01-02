class_name AiBridgePlanner
extends RefCounted
## AI wooden-bridge crossing planner.
##
## Scans the straight corridor toward a hostile target for a short land-to-land
## water gap (river, lake edge, pond), plans a deterministic chain of wooden
## bridge segments across it and places them through the normal public
## request_build intent (server validates terrain, cost and footprints). Also
## handles maps where water is too small for meaningful naval play: bridges
## remain useful even when Docks/fleets are gated off.

const BRIDGE_ID: StringName = &"building.wooden_bridge"
const SEGMENT_SPACING: float = 2.0
const MAX_SEGMENTS: int = 8
const SAMPLE_STEP: float = 0.35
## Cap coarse scan samples per offset line; boundaries of the chosen water run
## are refined at SAMPLE_STEP so long cross-map scans stay bounded.
const MAX_SCAN_SAMPLES: int = 220
const MIN_WATER_SPAN: float = 1.0
const LINE_OFFSETS: Array[float] = [0.0, 1.8, -1.8, 3.6, -3.6]
const SCAN_COOLDOWN_SECONDS: float = 4.0
const RETRY_SECONDS: float = 25.0
const START_SECONDS: float = 20.0
const MIN_TARGET_DISTANCE: float = 14.0
const FORD_CLEARANCE: float = 1.0

var _ai: SkirmishAiController = null
var _next_scan_time: float = 0.0
var _active: Dictionary = {}
var _completed_count: int = 0
var _last_completed_time: float = -1.0
## Live-tick deferred placement (search in stage_build, spawn in STAGE_PLACE).
var _queued_placements: Array[Dictionary] = []
var _queued_crossing: Dictionary = {}
var _queued_builder_id: int = 0
## Last plan_crossing result for identical home/target geometry.
var _scan_cache_map: MapDefinition = null
var _scan_cache_from: Vector2 = Vector2.INF
var _scan_cache_to: Vector2 = Vector2.INF
var _scan_cache_crossing: Dictionary = {}


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset() -> void:
	_next_scan_time = 0.0
	_active = {}
	_completed_count = 0
	_last_completed_time = -1.0
	_queued_placements.clear()
	_queued_crossing = {}
	_queued_builder_id = 0
	_scan_cache_map = null
	_scan_cache_from = Vector2.INF
	_scan_cache_to = Vector2.INF
	_scan_cache_crossing = {}


func has_queued_build() -> bool:
	return not _queued_placements.is_empty()


## Places the bridge chain validated on the previous live tick.
func flush_queued_build() -> bool:
	if _queued_placements.is_empty():
		return false
	var placements: Array[Dictionary] = _queued_placements
	var crossing: Dictionary = _queued_crossing
	var builder_id: int = _queued_builder_id
	_queued_placements = [] as Array[Dictionary]
	_queued_crossing = {}
	_queued_builder_id = 0
	if _ai == null or _ai._world == null or not _ai._world.is_match_live():
		return false
	var placed: int = 0
	for placement: Dictionary in placements:
		var result: Dictionary = _ai._world.request_build(
			_ai._player_id, [builder_id], BRIDGE_ID,
			placement["position"] as Vector3, float(placement["yaw"])
		)
		if bool(result.get("ok", false)):
			placed += 1
	if placed == 0:
		_next_scan_time = _ai._elapsed + RETRY_SECONDS
		return false
	_active = crossing
	_active["placements"] = placements
	_ai._invalidate_world_cache()
	_ai._placement_cache.clear()
	return true


func get_pending_crossing() -> Dictionary:
	return _active
func get_completed_count() -> int:
	return _completed_count
func get_last_completed_time() -> float:
	return _last_completed_time


# --- Pure crossing geometry --------------------------------------------------

## Plans the best short water crossing between [param from_xz] and
## [param to_xz]. Returns {} when no bridgeable water gap exists. Result:
## {start: Vector2, end: Vector2, direction: Vector2, yaw: float, span: float,
##  segments: Array[{position: Vector3, yaw: float}]}.
static func plan_crossing(
	map_definition: MapDefinition, bounds: Rect2, from_xz: Vector2, to_xz: Vector2
) -> Dictionary:
	if map_definition == null or map_definition.has_ocean() or not map_definition.has_water():
		return {}
	if not from_xz.is_finite() or not to_xz.is_finite() or not bounds.has_point(from_xz):
		return {}
	if not bounds.has_point(to_xz):
		return {}
	var direct: Vector2 = to_xz - from_xz
	if direct.length() < MIN_TARGET_DISTANCE:
		return {}
	var direction: Vector2 = direct.normalized()
	var perpendicular := Vector2(-direction.y, direction.x)
	var best: Dictionary = {}
	var best_score: float = INF
	for offset: float in LINE_OFFSETS:
		var start: Vector2 = from_xz + perpendicular * offset
		var end: Vector2 = to_xz + perpendicular * offset
		if not bounds.has_point(start) or not bounds.has_point(end):
			continue
		var crossing: Dictionary = _scan_line(map_definition, start, end)
		if crossing.is_empty():
			continue
		var span: float = float(crossing.get("span", INF))
		var score: float = span + absf(offset) * 0.5 + float((crossing["segments"] as Array).size()) * 0.1
		if score < best_score:
			best_score = score
			best = crossing
	return best


static func _scan_line(
	map_definition: MapDefinition, start: Vector2, end: Vector2
) -> Dictionary:
	var delta: Vector2 = end - start
	var distance: float = delta.length()
	if distance < MIN_WATER_SPAN:
		return {}
	var direction: Vector2 = delta / distance
	var sample_count: int = maxi(int(ceil(minf(
		distance / SAMPLE_STEP, float(MAX_SCAN_SAMPLES)
	))), 1)
	var run_start: int = -1
	var best_start: int = -1
	var best_end: int = -1
	var best_span: float = INF
	var step: float = distance / float(maxi(sample_count, 1))
	for index: int in range(sample_count + 1):
		var point: Vector2 = start + direction * (float(index) * step)
		var water: bool = _is_blocking_water(map_definition, point) if index < sample_count else false
		if water and run_start < 0:
			run_start = index
		elif not water and run_start >= 0:
			var run_end: int = index - 1
			var run_span: float = float(run_end - run_start) * step
			if run_start > 0 and run_end < sample_count - 1 and run_span >= MIN_WATER_SPAN:
				if run_span <= (float(MAX_SEGMENTS) - 1.0) * SEGMENT_SPACING + 0.001:
					if run_span < best_span:
						best_span = run_span
						best_start = run_start
						best_end = run_end
			run_start = -1
	if best_start < 0:
		return {}
	var water_start: Vector2 = start + direction * (float(best_start) * step)
	var water_end: Vector2 = start + direction * (float(best_end) * step)
	if step > SAMPLE_STEP + 0.0001:
		# Refine coarse boundary samples at SAMPLE_STEP so bridge center spans
		# match the exact shoreline within the original precision.
		var dry_before: Vector2 = start + direction * (float(best_start - 1) * step)
		var wet_first: Vector2 = water_start
		var refine_count: int = maxi(int(ceil(step / SAMPLE_STEP)), 1)
		for refine: int in range(1, refine_count + 1):
			var t: float = float(refine) / float(refine_count)
			var probe: Vector2 = dry_before.lerp(wet_first, t)
			if _is_blocking_water(map_definition, probe):
				water_start = probe
				break
		var wet_last: Vector2 = water_end
		var dry_after: Vector2 = start + direction * (float(best_end + 1) * step)
		for refine2: int in range(1, refine_count + 1):
			var t2: float = float(refine2) / float(refine_count)
			var probe2: Vector2 = dry_after.lerp(wet_last, t2)
			if not _is_blocking_water(map_definition, probe2):
				water_end = wet_last.lerp(dry_after, float(refine2 - 1) / float(refine_count))
				break
	var midpoint: Vector2 = (water_start + water_end) * 0.5
	if _ford_near(map_definition, midpoint):
		return {}
	var segments: Array[Dictionary] = []
	var yaw: float = WallLinePlanner.get_free_yaw_for_direction(direction)
	var span: float = maxf(water_start.distance_to(water_end), SAMPLE_STEP)
	var count: int = 1
	if span > SEGMENT_SPACING:
		count = mini(int(ceil(span / SEGMENT_SPACING)) + 1, MAX_SEGMENTS)
	if span > (float(MAX_SEGMENTS) - 1.0) * SEGMENT_SPACING + 0.001:
		return {}
	for index: int in range(count):
		var t: float = 0.5 if count == 1 else float(index) / float(count - 1)
		var center: Vector2 = water_start.lerp(water_end, t)
		segments.append({
			"position": Vector3(center.x, 0.0, center.y),
			"yaw": yaw,
		})
	return {
		"start": water_start, "end": water_end, "direction": direction,
		"yaw": yaw, "span": span, "segments": segments,
	}


static func _sample_spacing(distance: float, sample_count: int) -> float:
	return distance / float(maxi(sample_count, 1))


static func _is_blocking_water(map_definition: MapDefinition, point: Vector2) -> bool:
	if not TerrainShape.is_water(map_definition, point.x, point.y, 0.0):
		return false
	return not TerrainShape.is_ford(map_definition, point.x, point.y)


static func _ford_near(map_definition: MapDefinition, point: Vector2) -> bool:
	var clearance: float = map_definition.ford_radius + FORD_CLEARANCE
	var clearance_sq: float = clearance * clearance
	for ford: Vector2 in map_definition.ford_points:
		if ford.distance_squared_to(point) <= clearance_sq:
			return true
	return false


# --- Runtime placement -------------------------------------------------------

## One decision step: finishes/validates an active crossing, or scans and
## places a new chain when affordable and no other site is unfinished.
func step() -> bool:
	if _ai == null or _ai._world == null:
		return false
	if not _queued_placements.is_empty():
		return false
	if not _active.is_empty():
		return _advance_active()
	if _ai._elapsed < START_SECONDS or _ai._elapsed < _next_scan_time:
		return false
	var map_definition: MapDefinition = _ai._world.get_map_definition()
	if map_definition == null or map_definition.has_ocean() or not map_definition.has_water():
		_next_scan_time = _ai._elapsed + SCAN_COOLDOWN_SECONDS
		return false
	if _ai._get_own_town_center() == null or _ai._count_fighters() < 1:
		_next_scan_time = _ai._elapsed + SCAN_COOLDOWN_SECONDS
		return false
	if (
		_ai._construction_planner.has_queued_building()
		or _ai._wall_planner.has_queued_line()
		or _ai._forward_base_planner.has_queued_camp()
		or _has_other_unfinished_building()
	):
		_next_scan_time = _ai._elapsed + SCAN_COOLDOWN_SECONDS
		return false
	var target_position: Vector3 = _pick_target_position()
	if not target_position.is_finite():
		return false
	var origin: Vector3 = _ai._get_own_town_center_position()
	var origin_xz := Vector2(origin.x, origin.z)
	var target_xz := Vector2(target_position.x, target_position.z)
	var crossing: Dictionary = {}
	if (
		_scan_cache_map == map_definition
		and _scan_cache_from.distance_squared_to(origin_xz) <= 1.0
		and _scan_cache_to.distance_squared_to(target_xz) <= 1.0
	):
		crossing = _scan_cache_crossing.duplicate(true)
	else:
		crossing = plan_crossing(
			map_definition, _ai._world.get_bounds(), origin_xz, target_xz
		)
		_scan_cache_map = map_definition
		_scan_cache_from = origin_xz
		_scan_cache_to = target_xz
		_scan_cache_crossing = crossing.duplicate(true)
	if crossing.is_empty():
		_next_scan_time = _ai._elapsed + SCAN_COOLDOWN_SECONDS
		return false
	_next_scan_time = _ai._elapsed + SCAN_COOLDOWN_SECONDS
	if _crossing_already_present(crossing):
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(BRIDGE_ID)
	if definition == null:
		return false
	var builder: SkirmishUnitEntity = _ai._construction_planner._pick_builder_worker()
	if builder == null:
		return false
	var segments: Array = crossing["segments"] as Array
	var total_cost: Dictionary = {}
	for raw_kind: Variant in definition.get_cost().keys():
		var kind: StringName = StringName(String(raw_kind))
		total_cost[kind] = int(definition.get_cost()[raw_kind]) * segments.size()
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if not _ai._can_afford_cost(total_cost, resources):
		return false
	var capability: Dictionary = _ai._world.can_build_building(_ai._player_id, BRIDGE_ID, false)
	if not bool(capability.get("ok", false)):
		return false
	var placements: Array[Dictionary] = []
	for raw_segment: Variant in segments:
		var segment: Dictionary = raw_segment as Dictionary
		var position: Vector3 = segment["position"] as Vector3
		var yaw: float = float(segment["yaw"])
		var check: Dictionary = _ai._world.can_place_building(
			_ai._player_id, BRIDGE_ID, position, false, yaw, true
		)
		if not bool(check.get("ok", false)):
			_next_scan_time = _ai._elapsed + RETRY_SECONDS
			return false
		placements.append({
			"position": check.get("position", position) as Vector3,
			"yaw": float(check.get("yaw", yaw)),
		})
	if _ai._order_gate().is_live_tick():
		_queued_placements = placements
		_queued_crossing = crossing
		_queued_builder_id = builder.entity_id
		_next_scan_time = _ai._elapsed + RETRY_SECONDS
		return true
	var placed: int = 0
	for placement: Dictionary in placements:
		var result: Dictionary = _ai._world.request_build(
			_ai._player_id, [builder.entity_id], BRIDGE_ID,
			placement["position"] as Vector3, float(placement["yaw"])
		)
		if bool(result.get("ok", false)):
			placed += 1
	if placed == 0:
		_next_scan_time = _ai._elapsed + RETRY_SECONDS
		return false
	_active = crossing
	_active["placements"] = placements
	_ai._invalidate_world_cache()
	_ai._placement_cache.clear()
	return true


func _advance_active() -> bool:
	var placements: Array = _active.get("placements", []) as Array
	var has_site: bool = false
	for building: BuildingEntity in _ai._own_buildings():
		if building != null and building.is_alive() and not building.is_constructed() \
				and building.definition != null and building.definition.is_bridge:
			has_site = true
			break
	if has_site:
		return false
	var complete: bool = true
	for raw_placement: Variant in placements:
		var position: Vector3 = (raw_placement as Dictionary)["position"] as Vector3
		if not _ai._world.is_position_on_bridge_deck(position.x, position.z, 0.2):
			complete = false
			break
	_active = {}
	if complete:
		_completed_count += 1
		_last_completed_time = _ai._elapsed
		return true
	_next_scan_time = _ai._elapsed + RETRY_SECONDS
	return false


func _has_other_unfinished_building() -> bool:
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.is_constructed():
			continue
		if building.definition != null and building.definition.is_bridge:
			continue
		return true
	return false


func _pick_target_position() -> Vector3:
	var origin: Vector3 = _ai._get_own_town_center_position()
	var best_tc: Vector3 = Vector3.INF
	var best_tc_distance: float = INF
	var best_building: Vector3 = Vector3.INF
	var best_building_distance: float = INF
	for hostile_id: int in _ai._hostile_player_ids():
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or not building.is_alive() or building.definition == null:
				continue
			var distance: float = _ai._planar_distance(origin, building.position)
			if building.definition.building_id == &"building.town_center":
				if distance < best_tc_distance:
					best_tc_distance = distance
					best_tc = building.position
			elif distance < best_building_distance:
				best_building_distance = distance
				best_building = building.position
	if best_tc.is_finite():
		return best_tc
	if best_building.is_finite():
		return best_building
	for hostile_id: int in _ai._hostile_player_ids():
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if unit != null and unit.is_alive() and not unit.is_naval() and not unit.is_worker():
				return unit.position
	return Vector3.INF


func _crossing_already_present(crossing: Dictionary) -> bool:
	var segments: Array = crossing["segments"] as Array
	var deck_hits: int = 0
	for raw_segment: Variant in segments:
		var position: Vector3 = (raw_segment as Dictionary)["position"] as Vector3
		if _ai._world.is_position_on_bridge_deck(position.x, position.z, 0.2):
			deck_hits += 1
	if deck_hits > 0:
		return true
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.definition == null:
			continue
		if not building.definition.is_bridge:
			continue
		for raw_segment: Variant in segments:
			var position: Vector3 = (raw_segment as Dictionary)["position"] as Vector3
			if _ai._planar_distance(building.position, position) <= SEGMENT_SPACING:
				return true
	return false
