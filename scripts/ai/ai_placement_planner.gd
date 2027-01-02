class_name AiPlacementPlanner
extends RefCounted
## Placement search behavior extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")

var _ai: SkirmishAiController = null
## Scratch buffer reused by the shared resource-index broadphase.
var _resource_query_buffer: Array[ResourceNodeEntity] = []
## building_id/scan key -> simulated time before which a failed search is not
## retried.
const FAILED_RETRY_SECONDS: float = 2.5
## Maximum placement candidates evaluated per scan/tick (bounds live AI spike).
const MAX_CANDIDATES_PER_SCAN: int = 28
## Minimum simulated seconds between repeated placement scan requests for the
## same key (guards same-decision/catch-up duplicates; failures use the longer
## FAILED_RETRY_SECONDS backoff).
const SCAN_COOLDOWN_SECONDS: float = 0.5
## Cached water/aura placement revalidation scan cooldown: between scans the
## cached spot is trusted and the final request_build still validates fully.
const VALIDATE_COOLDOWN_SECONDS: float = 2.0
var _failed_until: Dictionary = {}
## Per-building scan starting cursor so a failed 28-candidate scan resumes at
## the next ring/angle on the following attempt instead of retrying the same
## blocked candidates forever.
var _scan_cursor: Dictionary = {}


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _find_placement(building_id: StringName) -> Vector3:
	if _ai._placement_cache.has(building_id):
		var cached: Vector3 = _ai._placement_cache[building_id] as Vector3
		# Aura and water placements depend on live world context, so a cached
		# hit must still be valid before it is reused.
		if _cached_placement_is_valid(building_id, cached):
			return cached
		_ai._placement_cache.erase(building_id)
	var failed_key: String = String(building_id)
	# Impossible spots are re-probed only every FAILED_RETRY_SECONDS of
	# simulated time (a failed ring scan is the most expensive search).
	if float(_failed_until.get(failed_key, -1.0)) > _ai._elapsed:
		return Vector3(INF, 0.0, 0.0)
	# Repeated placement scan requests are also rate-limited by the shared
	# minimum-interval scan gate so they cannot rescan inside the cooldown.
	var scan_key: String = "placement:%s" % failed_key
	if not _ai._scan_gate().try_begin(scan_key, _ai._elapsed, SCAN_COOLDOWN_SECONDS):
		return Vector3(INF, 0.0, 0.0)
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	var found: Vector3 = _find_placement_uncached(building_id)
	if not is_finite(found.x) and not _scan_cursor.has(building_id):
		# A partial 28-candidate scan resumes on the next decision without
		# paying the full failure cooldown; only an exhausted cycle backs off.
		_failed_until[failed_key] = _ai._elapsed + FAILED_RETRY_SECONDS
	if prof != null:
		prof.lap(&"placement.found" if is_finite(found.x) else &"placement.failed", t)
	# Cache valid spots across decisions; impossible spots are re-probed so
	# later map/resource changes can open space. Failed request_build retries
	# erase stale finite entries.
	if is_finite(found.x):
		_ai._placement_cache[building_id] = found
	return found


func _cached_placement_is_valid(building_id: StringName, cached: Vector3) -> bool:
	if not is_finite(cached.x) or _ai._world == null:
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(building_id)
	if definition == null:
		return false
	if _placement_is_rejected(building_id, cached, definition):
		return false
	if building_id == _ai.FIELD_BUILDING_ID:
		return _cached_field_placement_in_live_aura(cached, definition)
	if definition.requires_field_aura():
		return _cached_income_placement_in_live_aura(cached, definition)
	if definition.requires_water:
		return _cached_water_placement_is_valid(cached, definition)
	return true


func _cached_field_placement_in_live_aura(
	cached: Vector3, definition: BuildingDefinition
) -> bool:
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, cached)
	for building: BuildingEntity in _ai._own_buildings():
		if (
			building == null or not building.is_alive() or not building.is_constructed()
			or building.definition == null or not building.definition.requires_field_aura()
		):
			continue
		if _snapped_within_aura(
			snapped, building.position, building.definition.income_field_aura_radius
		):
			return true
	return false


func _cached_income_placement_in_live_aura(
	cached: Vector3, definition: BuildingDefinition
) -> bool:
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, cached)
	var aura_radius: float = definition.income_field_aura_radius
	for building: BuildingEntity in _ai._own_buildings():
		if (
			building == null or not building.is_alive() or not building.is_constructed()
			or building.definition == null or not building.definition.is_field()
		):
			continue
		if _snapped_within_aura(snapped, building.position, aura_radius):
			return true
	return false


func _snapped_within_aura(snapped: Vector3, anchor: Vector3, aura_radius: float) -> bool:
	var max_distance: float = aura_radius - 0.1
	if max_distance < 0.0:
		return false
	var offset := Vector2(snapped.x - anchor.x, snapped.z - anchor.z)
	return offset.length_squared() <= max_distance * max_distance


func _cached_water_placement_is_valid(
	cached: Vector3, definition: BuildingDefinition
) -> bool:
	if not _ai._has_meaningful_naval_water() or _ai._world.get_map_definition() == null:
		return false
	var bounds: Rect2 = _ai._world.get_bounds()
	if not bounds.has_point(Vector2(cached.x, cached.z)):
		return false
	# Full can_place_building rescan of a cached water spot is throttled by the
	# scan gate; between validations the cached spot is trusted because the
	# atomic request_build revalidates authoritatively and clears the cache on
	# any failure.
	var validate_key: String = "validate:%s" % String(definition.building_id)
	if not _ai._scan_gate().try_begin(validate_key, _ai._elapsed, VALIDATE_COOLDOWN_SECONDS):
		return true
	var check: Dictionary = _ai._world.can_place_building(
		_ai._player_id, definition.building_id, cached, false, 0.0, true
	)
	if not bool(check.get("ok", false)):
		return false
	return _ai_placement_has_spacing(
		definition.building_id, cached, definition, _own_building_spacing_obbs()
	)


func _candidate_blocked_by_resources(definition: BuildingDefinition, candidate: Vector3) -> bool:
	if definition == null or definition.is_bridge or definition.is_ditch or definition.blocks_movement:
		return false
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, candidate)
	var obb: Dictionary = FootprintCollision.make_obb(
		Vector2(snapped.x, snapped.z), definition.footprint, 0.0
	)
	var broad: Rect2 = FootprintCollision.obb_bounds(obb).grow(
		SkirmishWorld.PLACEMENT_GAP + ResourceNodeEntity.DEFAULT_SELECTION_RADIUS
	)
	var nodes: Array[ResourceNodeEntity] = _resource_query_buffer
	if _ai._world.has_method("collect_resource_nodes_in_rect"):
		_ai._world.collect_resource_nodes_in_rect(broad, nodes, true)
	else:
		nodes.clear()
		nodes.append_array(_ai._resource_nodes())
	for node: ResourceNodeEntity in nodes:
		if node == null or not is_instance_valid(node):
			continue
		if not node.is_alive() or node.is_carried():
			continue
		var pos: Vector3 = node.position
		if (
			pos.x < broad.position.x or pos.x > broad.end.x
			or pos.z < broad.position.y or pos.z > broad.end.y
		):
			continue
		if FootprintCollision.circle_overlap(
			obb, Vector2(pos.x, pos.z), node.get_selection_radius(), SkirmishWorld.PLACEMENT_GAP
		):
			return true
	return false


func _find_placement_uncached(building_id: StringName) -> Vector3:
	var definition: BuildingDefinition = _ai._world.get_building_definition(building_id)
	var camp: BuildingEntity = _ai._get_own_town_center()
	if definition == null:
		return Vector3(INF, 0.0, 0.0)
	if camp == null and not is_finite(_ai._home_position.x):
		return Vector3(INF, 0.0, 0.0)
	# One capability check per search; final request_build revalidates fully.
	var capability: Dictionary = _ai._world.can_build_building(_ai._player_id, building_id, false)
	if not bool(capability.get("ok", false)):
		return Vector3(INF, 0.0, 0.0)
	if definition.requires_water:
		return _find_dock_placement(definition)
	if building_id == _ai.FIELD_BUILDING_ID:
		# Fields only pay Farm/Mill food inside an own Field aura: never fall
		# back to an out-of-aura ring (it would waste wood and retry forever).
		var has_field_aura_building: bool = false
		for aura_building: BuildingEntity in _ai._own_buildings():
			if (
				aura_building == null or not aura_building.is_alive()
				or not aura_building.is_constructed() or aura_building.definition == null
				or not aura_building.definition.requires_field_aura()
			):
				continue
			has_field_aura_building = true
			var field_spot: Vector3 = _find_placement_in_aura(
				aura_building.position, definition,
				aura_building.definition.income_field_aura_radius
			)
			if is_finite(field_spot.x):
				return field_spot
		if has_field_aura_building:
			return Vector3(INF, 0.0, 0.0)
	if definition.requires_field_aura():
		for field_building: BuildingEntity in _ai._own_buildings():
			if (
				field_building != null and field_building.is_alive() and field_building.is_constructed()
				and field_building.definition != null and field_building.definition.is_field()
			):
				var farm_spot: Vector3 = _find_placement_in_aura(
					field_building.position, definition, definition.income_field_aura_radius
				)
				if is_finite(farm_spot.x):
					return farm_spot
	var bounds: Rect2 = _ai._world.get_bounds()
	var center: Vector3 = camp.position if camp != null else _ai._home_position
	var center_radius: float = camp.get_footprint_radius() if camp != null else _ai._town_center_footprint_radius()
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	var start_step: int = (
		int(_ai._placement_rotation.get(building_id, 0)) + _ai._placement_angle_offset
	) % _ai.PLACEMENT_ANGLE_STEPS
	var ring_count: int = _ai.PLACEMENT_RADII.size()
	var angle_steps: int = _ai.PLACEMENT_ANGLE_STEPS
	var total_candidates: int = ring_count * angle_steps
	var cursor_key: String = String(building_id)
	var cursor: int = int(_scan_cursor.get(cursor_key, 0)) % maxi(total_candidates, 1)
	var evaluated: int = 0
	# Ring-major order (all angles on the nearest ring first) finds a legal
	# nearby spot inside the 28-candidate budget; failed scans resume from the
	# next candidate on the following attempt.
	for offset_index: int in range(total_candidates):
		var current_index: int = cursor + offset_index
		if current_index >= total_candidates:
			current_index -= total_candidates
		if evaluated >= MAX_CANDIDATES_PER_SCAN:
			_scan_cursor[cursor_key] = current_index % maxi(total_candidates, 1)
			return Vector3(INF, 0.0, 0.0)
		var ring_index: int = current_index / angle_steps
		var angle_offset: int = current_index % angle_steps
		var ring_extra2: float = _ai.PLACEMENT_RADII[ring_index]
		var radius2: float = center_radius + definition.get_footprint_radius() + ring_extra2
		var step: int = AiProgressionRules.rotated_angle_step(
			start_step, angle_offset, angle_steps
		)
		var angle2: float = TAU * float(step) / float(angle_steps)
		var candidate2 := Vector3(center.x + cos(angle2) * radius2, 0.0, center.z + sin(angle2) * radius2)
		if not bounds.has_point(Vector2(candidate2.x, candidate2.z)):
			continue
		evaluated += 1
		if _placement_is_rejected(building_id, candidate2, definition):
			continue
		if not _ai_placement_has_spacing(building_id, candidate2, definition, spacing_obbs):
			continue
		if _candidate_blocked_by_resources(definition, candidate2):
			continue
		var check: Dictionary = _ai._world.can_place_building(
			_ai._player_id, building_id, candidate2, false, 0.0, true
		)
		if not bool(check.get("ok", false)):
			continue
		_scan_cursor.erase(cursor_key)
		return candidate2
	_scan_cursor[cursor_key] = 0
	return Vector3(INF, 0.0, 0.0)


func _placement_is_rejected(
	building_id: StringName, candidate: Vector3, definition: BuildingDefinition
) -> bool:
	if definition == null:
		return false
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, candidate)
	return _ai._action_memory.is_placement_rejected(building_id, snapped, _ai._elapsed)


func _own_building_spacing_obbs() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for other: BuildingEntity in _ai._own_buildings():
		if other == null or not is_instance_valid(other) or not other.is_alive():
			continue
		if other.definition == null:
			continue
		var obb: Dictionary = FootprintCollision.make_building_obb(
			other.position, other.definition.footprint, other.get_yaw()
		)
		var half: Vector2 = obb["half"] as Vector2
		var c: float = absf(float(obb["cos"]))
		var s: float = absf(float(obb["sin"]))
		obb["aabb_extent"] = Vector2(half.x * c + half.y * s, half.x * s + half.y * c)
		result.append(obb)
	return result


func _ai_placement_has_spacing(
	building_id: StringName,
	candidate: Vector3,
	definition: BuildingDefinition,
	other_obbs: Array[Dictionary]
) -> bool:
	if definition == null or _ai._world == null:
		return true
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, candidate)
	var candidate_obb: Dictionary = FootprintCollision.make_obb(
		Vector2(snapped.x, snapped.z), definition.footprint, 0.0
	)
	var cand_half: Vector2 = candidate_obb["half"] as Vector2
	var cand_center: Vector2 = candidate_obb["center"] as Vector2
	var gap: float = _ai.AI_BUILDING_SPACING_GAP
	# World-axis AABB rejection with a 1.5x gap margin is a conservative
	# broadphase for the SAT gap test (no false rejections, no dict allocs).
	var margin: float = gap * 1.5
	for other_obb: Dictionary in other_obbs:
		var other_center: Vector2 = other_obb["center"] as Vector2
		var other_extent: Vector2 = other_obb["aabb_extent"] as Vector2
		if absf(cand_center.x - other_center.x) >= cand_half.x + other_extent.x + margin:
			continue
		if absf(cand_center.y - other_center.y) >= cand_half.y + other_extent.y + margin:
			continue
		if FootprintCollision.obb_overlap(candidate_obb, other_obb, gap):
			# Logging is unnecessary; deterministic rejection lets the ring search
			# try the next angle/radius.
			return false
	return true


func _first_own_field_aura_building() -> BuildingEntity:
	for building: BuildingEntity in _ai._own_buildings():
		if (
			building != null and building.is_alive() and building.is_constructed()
			and building.definition != null and building.definition.requires_field_aura()
		):
			return building
	return null


func _find_placement_in_aura(anchor: Vector3, definition: BuildingDefinition, aura_radius: float) -> Vector3:
	if definition == null or not is_finite(aura_radius):
		return Vector3(INF, 0.0, 0.0)
	# Failed aura scans get the same retry backoff as ring scans, and repeated
	# aura scan requests obey the shared minimum-interval scan cooldown.
	var scan_key: String = "aura:%s:%.1f,%.1f" % [
		String(definition.building_id), snappedf(anchor.x, 1.0), snappedf(anchor.z, 1.0),
	]
	if float(_failed_until.get(scan_key, -1.0)) > _ai._elapsed:
		return Vector3(INF, 0.0, 0.0)
	if not _ai._scan_gate().try_begin(scan_key, _ai._elapsed, SCAN_COOLDOWN_SECONDS):
		return Vector3(INF, 0.0, 0.0)
	var bounds: Rect2 = _ai._world.get_bounds()
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	# Center distance is what PassiveIncomeRules measures; keep a grid-snap
	# safety margin inside the aura while searching wider rings.
	var max_distance: float = aura_radius - _ai.FARM_FIELD_AURA_MARGIN
	var start_step: int = (
		int(_ai._placement_rotation.get(definition.building_id, 0)) + _ai._placement_angle_offset
	) % _ai.PLACEMENT_ANGLE_STEPS
	var aura_rings: Array[float] = [2.5, 3.2, 3.9, 4.6, 5.3, 6.0, 6.7]
	var total_aura: int = aura_rings.size() * _ai.PLACEMENT_ANGLE_STEPS
	var aura_cursor: int = int(_scan_cursor.get(scan_key, 0)) % maxi(total_aura, 1)
	var evaluated: int = 0
	var aura_index: int = 0
	for ring_distance: float in aura_rings:
		if ring_distance > max_distance:
			continue
		for offset: int in range(_ai.PLACEMENT_ANGLE_STEPS):
			var current_aura: int = aura_index
			aura_index += 1
			if current_aura < aura_cursor:
				continue
			if evaluated >= MAX_CANDIDATES_PER_SCAN:
				_scan_cursor[scan_key] = current_aura % maxi(total_aura, 1)
				return Vector3(INF, 0.0, 0.0)
			var step: int = AiProgressionRules.rotated_angle_step(
				start_step, offset, _ai.PLACEMENT_ANGLE_STEPS
			)
			var angle: float = TAU * float(step) / float(_ai.PLACEMENT_ANGLE_STEPS)
			var candidate := Vector3(
				anchor.x + cos(angle) * ring_distance, 0.0, anchor.z + sin(angle) * ring_distance
			)
			if not bounds.has_point(Vector2(candidate.x, candidate.z)):
				continue
			evaluated += 1
			if _placement_is_rejected(definition.building_id, candidate, definition):
				continue
			if not _ai_placement_has_spacing(definition.building_id, candidate, definition, spacing_obbs):
				continue
			if _candidate_blocked_by_resources(definition, candidate):
				continue
			var check: Dictionary = _ai._world.can_place_building(
				_ai._player_id, definition.building_id, candidate, false, 0.0, true
			)
			if not bool(check.get("ok", false)):
				continue
			var snapped: Vector3 = check.get("position", candidate) as Vector3
			if Vector2(snapped.x - anchor.x, snapped.z - anchor.z).length() > aura_radius - 0.1:
				continue
			_scan_cursor.erase(scan_key)
			return candidate
	_scan_cursor[scan_key] = 0
	_failed_until[scan_key] = _ai._elapsed + FAILED_RETRY_SECONDS
	return Vector3(INF, 0.0, 0.0)


## Finds a legal placement around an explicit world [param anchor] instead of
## the home Town Center (used by forward bases and detached expansion camps).
## Cost is bounded by [param max_checks] authoritative placement probes.
func find_placement_near(
	building_id: StringName,
	anchor: Vector3,
	rings: Array[float],
	angle_steps: int = 16,
	max_checks: int = 28,
	start_rotation: int = 0
) -> Vector3:
	if (
		_ai == null or _ai._world == null or building_id == &""
		or not anchor.is_finite() or rings.is_empty()
	):
		return Vector3(INF, 0.0, 0.0)
	var definition: BuildingDefinition = _ai._world.get_building_definition(building_id)
	if definition == null:
		return Vector3(INF, 0.0, 0.0)
	var capability: Dictionary = _ai._world.can_build_building(_ai._player_id, building_id, false)
	if not bool(capability.get("ok", false)):
		return Vector3(INF, 0.0, 0.0)
	var bounds: Rect2 = _ai._world.get_bounds().grow(-2.0)
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	var steps: int = maxi(angle_steps, 1)
	var valid_ring_count: int = 0
	for ring: float in rings:
		if is_finite(ring) and ring > 0.0:
			valid_ring_count += 1
	if valid_ring_count <= 0:
		return Vector3(INF, 0.0, 0.0)
	var total_candidates: int = valid_ring_count * steps
	var cursor: int = posmod(
		int(_ai._placement_rotation.get(building_id, 0))
		+ _ai._placement_angle_offset + start_rotation, total_candidates
	)
	var checked: int = 0
	var offset_index: int = 0
	while checked < max_checks and offset_index < total_candidates:
		var candidate_index: int = (cursor + offset_index) % total_candidates
		offset_index += 1
		var ring_index: int = candidate_index / steps
		var angle_index: int = candidate_index % steps
		var ring: float = 0.0
		var valid_index: int = 0
		for raw_ring: float in rings:
			if not is_finite(raw_ring) or raw_ring <= 0.0:
				continue
			if valid_index == ring_index:
				ring = raw_ring
				break
			valid_index += 1
		var angle: float = TAU * float(angle_index) / float(steps)
		var x: float = anchor.x + cos(angle) * ring
		var z: float = anchor.z + sin(angle) * ring
		if not bounds.has_point(Vector2(x, z)):
			continue
		checked += 1
		var candidate := Vector3(x, _ai._world.get_land_ground_y(x, z), z)
		if _placement_is_rejected(building_id, candidate, definition):
			continue
		if not _ai_placement_has_spacing(building_id, candidate, definition, spacing_obbs):
			continue
		var check: Dictionary = _ai._world.can_place_building(
			_ai._player_id, building_id, candidate, false, 0.0, true
		)
		if not bool(check.get("ok", false)):
			continue
		return check.get("position", candidate) as Vector3
	return Vector3(INF, 0.0, 0.0)


func _find_dock_placement(definition: BuildingDefinition) -> Vector3:
	if not _ai._has_meaningful_naval_water() or definition == null:
		return Vector3(INF, 0.0, 0.0)
	var map_definition: MapDefinition = _ai._world.get_map_definition()
	if map_definition == null:
		return Vector3(INF, 0.0, 0.0)
	var anchor := Vector2(_ai._home_position.x, _ai._home_position.z)
	var camp: BuildingEntity = _ai._get_own_town_center()
	if camp != null:
		anchor = Vector2(camp.position.x, camp.position.z)
	var candidates: Array[Vector2] = _dock_shore_candidates(map_definition)
	if candidates.is_empty():
		return Vector3(INF, 0.0, 0.0)
	var bounds: Rect2 = _ai._world.get_bounds()
	var map_center: Vector2 = bounds.position + bounds.size * 0.5
	var inward_targets: Array[Vector2] = [map_center]
	var hostile_islands: Dictionary = _ai._naval_crossing._hostile_islands()
	for raw_value: Variant in hostile_islands.values():
		var hostile_pos: Vector3 = raw_value as Vector3
		if hostile_pos.is_finite():
			inward_targets.append(Vector2(hostile_pos.x, hostile_pos.z))
	var task_island: int = _ai._naval_crossing._pick_task_force_island() \
		if _ai._naval_crossing.is_task_force_pending() else -1
	if task_island >= 0 and task_island < map_definition.land_centers.size():
		inward_targets.append(map_definition.land_centers[task_island])
	var scan_radius: float = AiNavalPriorityRules.dock_scan_radius()
	var near_limit_sq: float = scan_radius * scan_radius
	var near: Array[Vector2] = []
	var far: Array[Vector2] = []
	for candidate_vec: Vector2 in candidates:
		if candidate_vec.distance_squared_to(anchor) <= near_limit_sq:
			near.append(candidate_vec)
		else:
			far.append(candidate_vec)
	var sort_by_score: Callable = func(a: Vector2, b: Vector2) -> bool:
		var sa: float = _dock_candidate_score(a, anchor, map_definition, inward_targets)
		var sb: float = _dock_candidate_score(b, anchor, map_definition, inward_targets)
		if not is_equal_approx(sa, sb):
			return sa < sb
		return a.x < b.x if not is_equal_approx(a.x, b.x) else a.y < b.y
	near.sort_custom(sort_by_score)
	var sort_far_by_distance: Callable = func(a: Vector2, b: Vector2) -> bool:
		var da: float = a.distance_squared_to(anchor)
		var db: float = b.distance_squared_to(anchor)
		if not is_equal_approx(da, db):
			return da < db
		return a.x < b.x if not is_equal_approx(a.x, b.x) else a.y < b.y
	far.sort_custom(sort_far_by_distance)
	candidates = near
	candidates.append_array(far)
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	var dock_key: String = String(definition.building_id)
	var dock_cursor: int = int(_scan_cursor.get(dock_key, 0)) % maxi(candidates.size(), 1)
	var evaluated_dock: int = 0
	var dock_index: int = 0
	for candidate_vec: Vector2 in candidates:
		var current_dock: int = dock_index
		dock_index += 1
		if current_dock < dock_cursor:
			continue
		if evaluated_dock >= MAX_CANDIDATES_PER_SCAN:
			_scan_cursor[dock_key] = current_dock % maxi(candidates.size(), 1)
			return Vector3(INF, 0.0, 0.0)
		if not bounds.has_point(candidate_vec):
			continue
		evaluated_dock += 1
		var candidate := Vector3(candidate_vec.x, 0.0, candidate_vec.y)
		var check: Dictionary = _ai._world.can_place_building(
			_ai._player_id, definition.building_id, candidate, false, 0.0, true
		)
		if not bool(check.get("ok", false)):
			continue
		if not _ai_placement_has_spacing(definition.building_id, candidate, definition, spacing_obbs):
			continue
		_scan_cursor.erase(dock_key)
		return candidate
	_scan_cursor.erase(dock_key)
	return Vector3(INF, 0.0, 0.0)


## Tur 5 inward-facing shore bias: candidates whose coast normal points at the
## map centre or nearest enemy/target island get up to a +40 placement bonus,
## avoiding cramped outward bays where transports cannot sail cleanly.
func _dock_candidate_score(
	candidate: Vector2,
	anchor: Vector2,
	map_definition: MapDefinition,
	targets: Array[Vector2]
) -> float:
	var score: float = candidate.distance_to(anchor)
	if map_definition == null or map_definition.land_centers.is_empty():
		return score
	var island_index: int = AiTacticsRules.nearest_island_index(
		map_definition, Vector3(candidate.x, 0.0, candidate.y)
	)
	if island_index < 0 or island_index >= map_definition.land_centers.size():
		return score
	var island_center: Vector2 = map_definition.land_centers[island_index]
	var normal: Vector2 = candidate - island_center
	if normal.length_squared() <= 0.01:
		return score
	normal = normal.normalized()
	var best_alignment: float = 0.0
	for target: Vector2 in targets:
		var desired: Vector2 = target - island_center
		if desired.length_squared() <= 0.01:
			continue
		best_alignment = maxf(best_alignment, normal.dot(desired.normalized()))
	return score - 40.0 * maxf(best_alignment, 0.0)


func _dock_shore_candidates(map_definition: MapDefinition) -> Array[Vector2]:
	var candidates: Array[Vector2] = []
	var coast_steps: int = _ai.DOCK_SHORE_ANGLE_STEPS
	if map_definition.has_ocean():
		coast_steps = maxi(coast_steps, 32)
	for offset: float in _ai.DOCK_SHORE_RING_OFFSETS:
		if map_definition.water_radius > 0.0:
			for step: int in range(_ai.DOCK_SHORE_ANGLE_STEPS):
				var angle: float = TAU * float(step) / float(_ai.DOCK_SHORE_ANGLE_STEPS)
				var radius: float = TerrainShape.water_edge_radius(map_definition, angle) + offset
				candidates.append(
					map_definition.water_center + Vector2(cos(angle), sin(angle)) * radius
				)
		if map_definition.has_ponds():
			for pond_index: int in range(map_definition.extra_water_centers.size()):
				for step: int in range(_ai.DOCK_SHORE_ANGLE_STEPS):
					var angle: float = TAU * float(step) / float(_ai.DOCK_SHORE_ANGLE_STEPS)
					var radius: float = (
						TerrainShape.pond_edge_radius(map_definition, pond_index, angle) + offset
					)
					candidates.append(
						map_definition.extra_water_centers[pond_index]
						+ Vector2(cos(angle), sin(angle)) * radius
					)
		if map_definition.has_ocean():
			for land_index: int in range(map_definition.land_centers.size()):
				for step: int in range(coast_steps):
					var angle: float = TAU * float(step) / float(coast_steps)
					var coast: float = TerrainShape.land_edge_radius(map_definition, land_index, angle)
					var radius: float = coast - offset
					if radius <= 0.0:
						continue
					candidates.append(
						map_definition.land_centers[land_index]
						+ Vector2(cos(angle), sin(angle)) * radius
					)
	return candidates
