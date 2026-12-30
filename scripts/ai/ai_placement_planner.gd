class_name AiPlacementPlanner
extends RefCounted
## Placement search behavior extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")

var _ai: SkirmishAiController = null
## Resource spatial hash for exact pre-rejection before full placement checks.
const _RESOURCE_CELL_SIZE: float = 4.0
var _resource_grid_time: float = -1.0
var _resource_grid: Dictionary = {}
var _resource_x: PackedFloat32Array = PackedFloat32Array()
var _resource_z: PackedFloat32Array = PackedFloat32Array()
var _resource_radius: PackedFloat32Array = PackedFloat32Array()
## building_id/scan key -> simulated time before which a failed search is not
## retried.
const FAILED_RETRY_SECONDS: float = 5.0
## Minimum simulated seconds between repeated placement scan requests for the
## same key (guards same-decision/catch-up duplicates; failures use the longer
## FAILED_RETRY_SECONDS backoff).
const SCAN_COOLDOWN_SECONDS: float = 0.5
## Cached water/aura placement revalidation scan cooldown: between scans the
## cached spot is trusted and the final request_build still validates fully.
const VALIDATE_COOLDOWN_SECONDS: float = 2.0
var _failed_until: Dictionary = {}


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
	if not is_finite(found.x):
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
			snapped, building.global_position, building.definition.income_field_aura_radius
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
		if _snapped_within_aura(snapped, building.global_position, aura_radius):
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
	if not _ai._world.has_water() or _ai._world.get_map_definition() == null:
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


func _ensure_resource_grid() -> void:
	var now: float = _ai._world._world_sim_time
	if _resource_grid_time == now:
		return
	_resource_grid_time = now
	_resource_grid.clear()
	_resource_x.clear()
	_resource_z.clear()
	_resource_radius.clear()
	var nodes: Array[ResourceNodeEntity] = _ai._resource_nodes()
	for node: ResourceNodeEntity in nodes:
		if node == null or not is_instance_valid(node) or not node.is_alive() or node.is_carried():
			continue
		var index: int = _resource_x.size()
		_resource_x.append(node.position.x)
		_resource_z.append(node.position.z)
		_resource_radius.append(node.get_selection_radius())
		var cx: int = floori(node.position.x / _RESOURCE_CELL_SIZE)
		var cz: int = floori(node.position.z / _RESOURCE_CELL_SIZE)
		var key: int = ((cx & 0xffff) << 16) | (cz & 0xffff)
		var bucket_variant: Variant = _resource_grid.get(key)
		var bucket: Array[int]
		if bucket_variant is Array:
			bucket = bucket_variant as Array[int]
		else:
			bucket = [] as Array[int]
			_resource_grid[key] = bucket
		bucket.append(index)


func _candidate_blocked_by_resources(definition: BuildingDefinition, candidate: Vector3) -> bool:
	if definition == null or definition.is_bridge or definition.is_ditch or definition.blocks_movement:
		return false
	_ensure_resource_grid()
	if _resource_x.is_empty():
		return false
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, candidate)
	var obb: Dictionary = FootprintCollision.make_obb(
		Vector2(snapped.x, snapped.z), definition.footprint, 0.0
	)
	var broad: Rect2 = FootprintCollision.obb_bounds(obb).grow(
		SkirmishWorld.PLACEMENT_GAP + ResourceNodeEntity.DEFAULT_SELECTION_RADIUS
	)
	var min_cx: int = floori(broad.position.x / _RESOURCE_CELL_SIZE)
	var max_cx: int = floori(broad.end.x / _RESOURCE_CELL_SIZE)
	var min_cz: int = floori(broad.position.y / _RESOURCE_CELL_SIZE)
	var max_cz: int = floori(broad.end.y / _RESOURCE_CELL_SIZE)
	for cz: int in range(min_cz, max_cz + 1):
		var z_bits: int = (cz & 0xffff) << 16
		for cx: int in range(min_cx, max_cx + 1):
			var bucket_variant: Variant = _resource_grid.get(z_bits | (cx & 0xffff))
			if not (bucket_variant is Array):
				continue
			for index: int in (bucket_variant as Array[int]):
				var px: float = _resource_x[index]
				var pz: float = _resource_z[index]
				if px < broad.position.x or px > broad.end.x or pz < broad.position.y or pz > broad.end.y:
					continue
				if FootprintCollision.circle_overlap(
					obb, Vector2(px, pz), _resource_radius[index], SkirmishWorld.PLACEMENT_GAP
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
				aura_building.global_position, definition,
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
					field_building.global_position, definition, definition.income_field_aura_radius
				)
				if is_finite(farm_spot.x):
					return farm_spot
	var bounds: Rect2 = _ai._world.get_bounds()
	var center: Vector3 = camp.global_position if camp != null else _ai._home_position
	var center_radius: float = camp.get_footprint_radius() if camp != null else _ai._town_center_footprint_radius()
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	var start_step: int = (
		int(_ai._placement_rotation.get(building_id, 0)) + _ai._placement_angle_offset
	) % _ai.PLACEMENT_ANGLE_STEPS
	for ring_extra: float in _ai.PLACEMENT_RADII:
		var radius: float = center_radius + definition.get_footprint_radius() + ring_extra
		for offset: int in range(_ai.PLACEMENT_ANGLE_STEPS):
			var step: int = AiProgressionRules.rotated_angle_step(
				start_step, offset, _ai.PLACEMENT_ANGLE_STEPS
			)
			var angle: float = TAU * float(step) / float(_ai.PLACEMENT_ANGLE_STEPS)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if not bounds.has_point(Vector2(candidate.x, candidate.z)):
				continue
			if _placement_is_rejected(building_id, candidate, definition):
				continue
			if _candidate_blocked_by_resources(definition, candidate):
				continue
			if not _ai_placement_has_spacing(building_id, candidate, definition, spacing_obbs):
				continue
			var check: Dictionary = _ai._world.can_place_building(
				_ai._player_id, building_id, candidate, false, 0.0, true
			)
			if not bool(check.get("ok", false)):
				continue
			return candidate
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
		result.append(FootprintCollision.make_building_obb(
			other.global_position, other.definition.footprint, other.get_yaw()
		))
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
	for other_obb: Dictionary in other_obbs:
		if FootprintCollision.obb_overlap(candidate_obb, other_obb, _ai.AI_BUILDING_SPACING_GAP):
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
	for ring_distance: float in [2.5, 3.2, 3.9, 4.6, 5.3, 6.0, 6.7]:
		if ring_distance > max_distance:
			continue
		for offset: int in range(_ai.PLACEMENT_ANGLE_STEPS):
			var step: int = AiProgressionRules.rotated_angle_step(
				start_step, offset, _ai.PLACEMENT_ANGLE_STEPS
			)
			var angle: float = TAU * float(step) / float(_ai.PLACEMENT_ANGLE_STEPS)
			var candidate := Vector3(
				anchor.x + cos(angle) * ring_distance, 0.0, anchor.z + sin(angle) * ring_distance
			)
			if not bounds.has_point(Vector2(candidate.x, candidate.z)):
				continue
			if _placement_is_rejected(definition.building_id, candidate, definition):
				continue
			if _candidate_blocked_by_resources(definition, candidate):
				continue
			if not _ai_placement_has_spacing(definition.building_id, candidate, definition, spacing_obbs):
				continue
			var check: Dictionary = _ai._world.can_place_building(
				_ai._player_id, definition.building_id, candidate, false, 0.0, true
			)
			if not bool(check.get("ok", false)):
				continue
			var snapped: Vector3 = check.get("position", candidate) as Vector3
			if Vector2(snapped.x - anchor.x, snapped.z - anchor.z).length() > aura_radius - 0.1:
				continue
			return candidate
	_failed_until[scan_key] = _ai._elapsed + FAILED_RETRY_SECONDS
	return Vector3(INF, 0.0, 0.0)


func _find_dock_placement(definition: BuildingDefinition) -> Vector3:
	if not _ai._world.has_water() or definition == null:
		return Vector3(INF, 0.0, 0.0)
	var map_definition: MapDefinition = _ai._world.get_map_definition()
	if map_definition == null:
		return Vector3(INF, 0.0, 0.0)
	var anchor := Vector2(_ai._home_position.x, _ai._home_position.z)
	var camp: BuildingEntity = _ai._get_own_town_center()
	if camp != null:
		anchor = Vector2(camp.global_position.x, camp.global_position.z)
	var candidates: Array[Vector2] = _dock_shore_candidates(map_definition)
	if candidates.is_empty():
		return Vector3(INF, 0.0, 0.0)
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		var da: float = a.distance_squared_to(anchor)
		var db: float = b.distance_squared_to(anchor)
		if not is_equal_approx(da, db):
			return da < db
		return a.x < b.x if not is_equal_approx(a.x, b.x) else a.y < b.y)
	var bounds: Rect2 = _ai._world.get_bounds()
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	for candidate_vec: Vector2 in candidates:
		if not bounds.has_point(candidate_vec):
			continue
		var candidate := Vector3(candidate_vec.x, 0.0, candidate_vec.y)
		var check: Dictionary = _ai._world.can_place_building(
			_ai._player_id, definition.building_id, candidate, false, 0.0, true
		)
		if not bool(check.get("ok", false)):
			continue
		if not _ai_placement_has_spacing(definition.building_id, candidate, definition, spacing_obbs):
			continue
		return candidate
	return Vector3(INF, 0.0, 0.0)


func _dock_shore_candidates(map_definition: MapDefinition) -> Array[Vector2]:
	var candidates: Array[Vector2] = []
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
				for step: int in range(_ai.DOCK_SHORE_ANGLE_STEPS):
					var angle: float = TAU * float(step) / float(_ai.DOCK_SHORE_ANGLE_STEPS)
					var coast: float = TerrainShape.land_edge_radius(map_definition, land_index, angle)
					var radius: float = coast - offset
					if radius <= 0.0:
						continue
					candidates.append(
						map_definition.land_centers[land_index]
						+ Vector2(cos(angle), sin(angle)) * radius
					)
	return candidates
