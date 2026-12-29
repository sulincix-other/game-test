class_name AiPlacementPlanner
extends RefCounted
## Placement search behavior extracted from [SkirmishAiController].
## Operates only on controller state/world queries and intent-only world
## requests; all decisions remain deterministic and server-authoritative.

var _ai: SkirmishAiController = null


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
	var found: Vector3 = _find_placement_uncached(building_id)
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
	var check: Dictionary = _ai._world.can_place_building(
		_ai._player_id, definition.building_id, cached, false, 0.0, true
	)
	if not bool(check.get("ok", false)):
		return false
	return _ai_placement_has_spacing(
		definition.building_id, cached, definition, _own_building_spacing_obbs()
	)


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
	var start_step: int = int(_ai._placement_rotation.get(building_id, 0)) % _ai.PLACEMENT_ANGLE_STEPS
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
			var check: Dictionary = _ai._world.can_place_building(
				_ai._player_id, building_id, candidate, false, 0.0, true
			)
			if not bool(check.get("ok", false)):
				continue
			if not _ai_placement_has_spacing(building_id, candidate, definition, spacing_obbs):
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
	var bounds: Rect2 = _ai._world.get_bounds()
	var spacing_obbs: Array[Dictionary] = _own_building_spacing_obbs()
	# Center distance is what PassiveIncomeRules measures; keep a grid-snap
	# safety margin inside the aura while searching wider rings.
	var max_distance: float = aura_radius - _ai.FARM_FIELD_AURA_MARGIN
	var start_step: int = int(_ai._placement_rotation.get(definition.building_id, 0)) % _ai.PLACEMENT_ANGLE_STEPS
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
			var check: Dictionary = _ai._world.can_place_building(
				_ai._player_id, definition.building_id, candidate, false, 0.0, true
			)
			if not bool(check.get("ok", false)):
				continue
			if not _ai_placement_has_spacing(definition.building_id, candidate, definition, spacing_obbs):
				continue
			var snapped: Vector3 = check.get("position", candidate) as Vector3
			if Vector2(snapped.x - anchor.x, snapped.z - anchor.z).length() > aura_radius - 0.1:
				continue
			return candidate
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
